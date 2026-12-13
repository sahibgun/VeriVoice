process.env.NODE_ENV = 'test';
import assert from 'node:assert/strict';
import test from 'node:test';
import { WebSocket } from 'ws';
import { createVeriVoiceApp } from '../src/app.js';
import type { VeriVoiceStore } from '../src/data/store.js';

function seedLiveTestFixtures(store: VeriVoiceStore) {
  store.db.users = [
    {
      user_id: 'u-live-user',
      workspace_id: 'ws-main-001',
      email: 'alex.staff@acme-fintech.io',
      name: 'Alex Mercer',
      role: 'Staff Engineer',
      title: 'Staff Software Engineer',
      allowed_repos: ['acme/checkout-service'],
      allowed_projects: ['PROJ'],
      allowed_mailboxes: ['alex.staff@acme-fintech.io'],
      audio_prefs_json: {
        autoMuteWithoutHeadset: false,
        headsetConnected: true,
        readingSpeed: 1.0,
        voiceGender: 'neutral',
      },
      active: true,
    },
  ];

  store.db.stories = [
    {
      issue_key: 'PROJ-1402',
      sprint_id: 'sprint-14',
      project_key: 'PROJ',
      title: 'Decouple settlement transaction worker queue from synchronous checkout pipeline',
      subtitle: 'Move post-authorization settlement to asynchronous worker',
      status: 'In Progress',
      assignee_name: 'Sarah Jenkins',
      assignee_role: 'Senior Backend Engineer',
      assignee_initials: 'SJ',
      acceptance_criteria: [
        { id: 'AC-1', text: 'Checkout endpoint must respond < 200ms without waiting for settlement' },
        { id: 'AC-2', text: 'Settlement payload pushed to Kafka topic checkout.settlements.v1' },
      ],
      linked_pr_number: 512,
      repo_full_name: 'acme/checkout-service',
      jira_url: 'https://acme-jira.atlassian.net/browse/PROJ-1402',
      updated_at: new Date().toISOString(),
      updated_ago_label: '1h ago',
    },
  ];

  store.db.prs = [
    {
      pr_number: 512,
      repo_full_name: 'acme/checkout-service',
      title: 'refactor(settlement): async settlement event publisher',
      branch_name: 'feature/async-settlement',
      author: 'sarah.jenkins',
      merged: false,
      ci_status: 'passed',
      unresolved_comments: 1,
      review_comments: [
        {
          id: 'c-1',
          author: 'alex.staff',
          body: 'Check partition key to ensure FIFO order per merchant',
          path: 'src/events/publisher.ts',
          line: 45,
          created_at: new Date().toISOString(),
        },
      ],
      changed_files: [
        {
          filename: 'src/events/publisher.ts',
          is_generated: false,
          patch: '+ export async function publishSettlementEvent(event: SettlementEvent) {}',
        },
      ],
      pr_url: 'https://github.com/acme/checkout-service/pull/512',
      updated_at: new Date().toISOString(),
    },
  ];

  store.db.emails = [
    {
      email_id: 'em-stakeholder-99',
      mailbox: 'Executive Product Updates',
      subject: 'Holiday Launch Cutoff & Zero Downtime Mandate',
      sender: 'david.vp@acme-fintech.io',
      sender_name: 'David Vance',
      recipients: ['eng-leads@acme-fintech.io'],
      timestamp: new Date().toISOString(),
      project_key: 'PROJ',
      label_names: ['Stakeholder Requests', 'Executive Approvals'],
      body_summary: 'All asynchronous settlement pipelines must be verified with chaos failover tests before Nov 20 launch. Blocker: Ensure retry topics have dead-letter alerting.',
      allowed_roles: ['Staff Engineer', 'PM', 'Admin'],
      url: 'https://mail.google.com/mail/u/0/#inbox/em-stakeholder-99',
    },
  ];

  store.db.repoFiles = [
    {
      repo_full_name: 'acme/checkout-service',
      branch: 'main',
      path: 'src/events/publisher.ts',
      sha: 'abc123456789',
      size: 1420,
      content: `
import { KafkaProducer } from './kafka';
export class SettlementPublisher {
  async publish(event: any) {
    // Publishes settlement event to Kafka topic
    return KafkaProducer.send('checkout.settlements.v1', event);
  }
}
      `.trim(),
      chunks: ['export class SettlementPublisher { ... }'],
      github_url: 'https://github.com/acme/checkout-service/blob/main/src/events/publisher.ts',
      updated_at: new Date().toISOString(),
    },
  ];
}

async function startLiveTestServer() {
  const ctx = createVeriVoiceApp();
  seedLiveTestFixtures(ctx.store);
  await new Promise<void>((resolve) => {
    ctx.server.listen(0, '127.0.0.1', () => resolve());
  });
  const addr = ctx.server.address();
  const port = typeof addr === 'object' && addr ? addr.port : 0;
  return {
    ctx,
    baseUrl: `http://127.0.0.1:${port}`,
    wsLiveUrl: `ws://127.0.0.1:${port}/ws/live`,
  };
}

test('Gemini Live API: Mint ephemeral token and retrieve live configuration', async () => {
  const { ctx, baseUrl } = await startLiveTestServer();
  try {
    const loginRes = await fetch(`${baseUrl}/api/auth/sso-login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ user_id: 'u-live-user' }),
    });
    assert.equal(loginRes.status, 200);
    const { token } = (await loginRes.json()) as { token: string };

    // 1. Check live config
    const configRes = await fetch(`${baseUrl}/api/live/config`, {
      headers: { Authorization: `Bearer ${token}` },
    });
    assert.equal(configRes.status, 200);
    const configJson = (await configRes.json()) as any;
    assert.ok(configJson.model);
    assert.ok(Array.isArray(configJson.availableVoices));
    assert.equal(configJson.wsPath, '/ws/live');

    // 2. Mint token for direct browser WebSocket
    const tokenRes = await fetch(`${baseUrl}/api/live/token`, {
      method: 'POST',
      headers: {
        Authorization: `Bearer ${token}`,
        'Content-Type': 'application/json',
      },
      body: JSON.stringify({ voice: 'Aoede' }),
    });
    assert.equal(tokenRes.status, 200);
    const tokenJson = (await tokenRes.json()) as any;
    assert.ok(tokenJson.token);
    assert.equal(tokenJson.voice, 'Aoede');
    assert.equal(tokenJson.wsUrl, '/ws/live');
  } finally {
    ctx.server.close();
  }
});

test('Gemini Live Tools: get_jira_stories, get_recent_commits_and_prs, get_stakeholder_emails, inspect_codebase', async () => {
  const { ctx, baseUrl } = await startLiveTestServer();
  try {
    const loginRes = await fetch(`${baseUrl}/api/auth/sso-login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ user_id: 'u-live-user' }),
    });
    const { token } = (await loginRes.json()) as { token: string };

    // Use GeminiLiveToolsService via app context
    const tools = (ctx as any).geminiLiveService.liveTools || (ctx as any).liveTools;

    // 1. Jira Stories
    const jiraRes = await (ctx as any).geminiLiveService['liveTools'].executeTool('get_jira_stories', {
      key: 'PROJ-1402',
    });
    assert.ok(jiraRes.output.stories.length > 0);
    assert.equal(jiraRes.referencedItem?.type, 'jira');
    assert.equal(jiraRes.referencedItem?.key, 'PROJ-1402');

    // 2. Recent Commits & PRs
    const gitRes = await (ctx as any).geminiLiveService['liveTools'].executeTool('get_recent_commits_and_prs', {
      limit: 5,
    });
    assert.ok(gitRes.output.commits.length > 0 || gitRes.output.recent_prs.length > 0);
    assert.ok(gitRes.referencedItem);

    // 3. Stakeholder Emails
    const emailRes = await (ctx as any).geminiLiveService['liveTools'].executeTool('get_stakeholder_emails', {
      query: 'settlement',
    });
    assert.ok(emailRes.output.emails.length > 0);
    assert.equal(emailRes.referencedItem?.type, 'email');

    // 4. Inspect Codebase (specific file and repo tree)
    const codeRes = await (ctx as any).geminiLiveService['liveTools'].executeTool('inspect_codebase', {
      file_path: 'src/events/publisher.ts',
    });
    assert.ok(codeRes.output.content.includes('SettlementPublisher'));
    assert.equal(codeRes.referencedItem?.type, 'code_file');

    const treeRes = await (ctx as any).geminiLiveService['liveTools'].executeTool('inspect_codebase', {
      query: 'architecture tree',
    });
    assert.ok(treeRes.output.file_list.length > 0);
    assert.equal(treeRes.referencedItem?.type, 'repo_tree');
  } finally {
    ctx.server.close();
  }
});

test('Assisted Live WebSocket: Connection, Tool Calling with Referenced Context, and Barge-In', async () => {
  const { ctx, baseUrl, wsLiveUrl } = await startLiveTestServer();
  try {
    const loginRes = await fetch(`${baseUrl}/api/auth/sso-login`, {
      method: 'POST',
      headers: { 'Content-Type': 'application/json' },
      body: JSON.stringify({ user_id: 'u-live-user' }),
    });
    const { token } = (await loginRes.json()) as { token: string };

    const ws = new WebSocket(`${wsLiveUrl}?token=${token}&voice=Aoede`);
    const receivedMessages: any[] = [];

    ws.on('message', (raw) => {
      receivedMessages.push(JSON.parse(raw.toString()));
    });

    await new Promise<void>((resolve, reject) => {
      ws.on('open', resolve);
      ws.on('error', reject);
    });

    // 1. Verify connected and ready handshake
    let isConnected = false;
    for (let i = 0; i < 30; i++) {
      if (receivedMessages.some((m) => m.type === 'connected' || m.type === 'ready')) {
        isConnected = true;
        break;
      }
      await new Promise((r) => setTimeout(r, 100));
    }
    assert.ok(isConnected, 'Expected connected/ready handshake from Live session');

    // 2. Send text query in Assisted Live session
    ws.send(
      JSON.stringify({
        type: 'text_query',
        text: 'How does the settlement pipeline work in our codebase for PROJ-1402?',
      }),
    );

    // Wait for tool execution and context reference
    let gotReferencedContext = false;
    for (let i = 0; i < 30; i++) {
      if (receivedMessages.some((m) => m.type === 'context_referenced')) {
        gotReferencedContext = true;
        break;
      }
      await new Promise((r) => setTimeout(r, 150));
    }
    assert.ok(gotReferencedContext, 'Expected context_referenced event for companion drawer');

    // 3. Test Barge-in
    ws.send(JSON.stringify({ type: 'interrupt' }));
    await new Promise((r) => setTimeout(r, 100));
    assert.ok(receivedMessages.some((m) => m.type === 'interrupted'));

    ws.close();
  } finally {
    ctx.server.close();
  }
});
