import { v4 as uuidv4 } from 'uuid';
import { VeriVoiceStore } from '../data/store.js';
import { canPerformWriteAction } from '../middleware/rbac.js';
import {
  EmailDraftPayload,
  JiraDraftPayload,
  PendingActionDraft,
  User,
  VoiceNoteMOM,
} from '../types/models.js';
import { AnalyticsService } from './analyticsService.js';
import { GeminiClientService } from './geminiClient.js';

export interface DictationResult {
  mom: VoiceNoteMOM;
  drafts: PendingActionDraft[];
  engine: string;
}

export class MomEngine {
  constructor(
    private store: VeriVoiceStore,
    private gemini: GeminiClientService,
    private analytics: AnalyticsService,
  ) {}

  public async processDictation(
    user: User,
    opts: {
      transcript: string;
      projectKey?: string;
      visibility?: 'Private' | 'Team';
      audioDurationSec?: number;
    },
  ): Promise<DictationResult> {
    if (!canPerformWriteAction(user)) {
      throw new Error('Your role has View-Only access and cannot create MOMs or drafts.');
    }

    const glossaryTerms = this.store.db.glossary.terms.slice(0, 100);
    const projectKey = opts.projectKey || 'PROJ';

    const aiRes = await this.gemini.generateJson<{
      title: string;
      decisions: string[];
      risks: string[];
      action_items: string[];
      jira_drafts: Array<{
        summary: string;
        description: string;
        assignee: string;
        priority: 'High' | 'Medium' | 'Low';
        issue_type: string;
        linked_issue_key?: string;
      }>;
      email_drafts: Array<{
        recipients: string[];
        subject: string;
        body: string;
      }>;
    }>({
      model: 'flash',
      systemInstruction: `You are VeriVoice's Voice Note Structuring & Action Extraction Agent.
Project Glossary Bias Terms: ${glossaryTerms.join(', ')}.
Rules:
1. Convert unstructured spoken dictation into a structured MOM (decisions, risks, action_items).
2. Extract actionable Jira tickets and follow-up email drafts. All email drafts MUST be marked for Save-as-Draft only.
3. Return strict JSON.`,
      prompt: `Dictated Voice Note:\n"""\n${opts.transcript}\n"""`,
      fallback: () => this.deterministicExtract(opts.transcript, projectKey),
    });

    const data = aiRes.data;
    const momId = `mom-${uuidv4().slice(0, 6)}`;
    const now = new Date().toISOString();

    const decisions = Array.isArray(data?.decisions) ? data.decisions : [];
    const risks = Array.isArray(data?.risks) ? data.risks : [];
    const actionItems = Array.isArray(data?.action_items) ? data.action_items : [];
    const jiraDrafts = Array.isArray(data?.jira_drafts) ? data.jira_drafts : [];
    const emailDrafts = Array.isArray(data?.email_drafts) ? data.email_drafts : [];

    const structuredMarkdown = [
      '### Context',
      `Voice note captured by ${user.name} (${user.role}).`,
      '',
      '### Key Decisions',
      ...(decisions.length > 0
        ? decisions.map((d) => `- ${d}`)
        : ['- No formal decisions recorded.']),
      '',
      '### Risks',
      ...(risks.length > 0 ? risks.map((r) => `- ${r}`) : ['- None flagged.']),
      '',
      '### Action Items',
      ...(actionItems.length > 0
        ? actionItems.map((a) => `- ${a}`)
        : ['- Follow-up review pending.']),
    ].join('\n');

    const mom: VoiceNoteMOM = {
      mom_id: momId,
      workspace_id: user.workspace_id,
      author_user_id: user.user_id,
      project_key: projectKey,
      title: data?.title || `Voice Note MOM (${new Date().toLocaleTimeString()})`,
      raw_transcript: opts.transcript,
      structured_markdown: structuredMarkdown,
      decisions,
      risks,
      action_items: actionItems,
      visibility: opts.visibility || 'Team',
      created_at: now,
    };

    this.store.db.moms.unshift(mom);

    const createdDrafts: PendingActionDraft[] = [];

    for (const jd of jiraDrafts) {
      const payload: JiraDraftPayload = {
        project: projectKey,
        issue_type: jd.issue_type || 'Task',
        summary: jd.summary,
        description: jd.description,
        assignee: jd.assignee || 'Unassigned',
        priority: jd.priority || 'Medium',
        linked_issue_key: jd.linked_issue_key,
      };
      const draft: PendingActionDraft = {
        draft_id: `draft-${uuidv4().slice(0, 8)}`,
        mom_id: momId,
        user_id: user.user_id,
        action_type: 'CreateJiraTicket',
        badge_label: 'Draft Jira Ticket',
        priority_label: `${payload.priority} Priority`,
        source_label: `Extracted from Voice Note (just now) • ${mom.title}`,
        payload_json: payload,
        status: 'Pending',
        idempotency_key: uuidv4(),
        updated_at: now,
      };
      this.store.db.drafts.unshift(draft);
      createdDrafts.push(draft);
    }

    for (const ed of emailDrafts) {
      const recipients = Array.isArray(ed.recipients) && ed.recipients.length > 0
        ? ed.recipients
        : ['david.m@acme-fintech.io'];
      const payload: EmailDraftPayload = {
        recipients,
        subject: ed.subject || 'Follow-up',
        body: ed.body || '',
        save_as_draft_only: true,
      };
      const draft: PendingActionDraft = {
        draft_id: `draft-${uuidv4().slice(0, 8)}`,
        mom_id: momId,
        user_id: user.user_id,
        action_type: 'SendEmailDraft',
        badge_label: 'Email Draft',
        priority_label: 'Needs Review',
        source_label: `Tagged: Save to Gmail Draft • ${mom.title}`,
        payload_json: payload,
        status: 'Pending',
        idempotency_key: uuidv4(),
        updated_at: now,
      };
      this.store.db.drafts.unshift(draft);
      createdDrafts.push(draft);
    }

    this.store.save();

    this.analytics.track('mom_draft_generated', user.user_id, {
      audio_duration_sec: opts.audioDurationSec ?? 30,
      extracted_tasks_count: createdDrafts.length,
    });
    this.analytics.recordAuditLog({
      user,
      category: 'Query',
      summary: `Structured Voice MOM "${mom.title}" with ${createdDrafts.length} pending approval drafts`,
      sourcesAccessed: [momId],
      rbacStatus: 'Allowed',
      tokenCostEstimate: aiRes.estimatedCostUsd,
    });

    return {
      mom,
      drafts: createdDrafts,
      engine: aiRes.engine,
    };
  }

  private deterministicExtract(transcript: string, projectKey: string) {
    const sentences = transcript
      .split(/[.!?]+/)
      .map((s) => s.trim())
      .filter((s) => s.length > 4);

    const issueMatch = transcript.match(/\b([A-Z]{2,8}-\d+)\b/i);
    const linkedKey = issueMatch ? issueMatch[1].toUpperCase() : undefined;

    const decisions = sentences.filter((s) =>
      /\b(decided|agreed|approved|confirm|keep|retain)\b/i.test(s),
    );
    const risks = sentences.filter((s) =>
      /\b(risk|blocker|blocked|missing|issue|delay|unmerged|fail)\b/i.test(s),
    );
    const actionSentences = sentences.filter((s) =>
      /\b(add|create|update|fix|send|email|notify|follow|tag|ticket|check)\b/i.test(s),
    );

    const jiraDrafts = (actionSentences.length > 0 ? actionSentences : sentences.slice(0, 1))
      .filter((s) => !/\b(email|gmail|mail)\b/i.test(s))
      .slice(0, 2)
      .map((s) => ({
        summary: s.length > 85 ? `${s.slice(0, 82)}...` : s,
        description: `Extracted from voice dictation:\n"${s}"\n\nFull Context:\n${transcript}`,
        assignee: /\bsarah\b/i.test(s)
          ? 'Sarah K.'
          : /\bdavid\b/i.test(s)
            ? 'David M.'
            : /\balex\b/i.test(s)
              ? 'Alex R.'
              : 'Unassigned',
        priority: /\b(urgent|high|critical|blocker|uat|friday)\b/i.test(s)
          ? ('High' as const)
          : ('Medium' as const),
        issue_type: linkedKey ? 'Sub-task' : 'Story',
        linked_issue_key: linkedKey,
      }));

    if (jiraDrafts.length === 0) {
      jiraDrafts.push({
        summary: `Follow up on ${linkedKey || projectKey} action items`,
        description: transcript,
        assignee: 'Unassigned',
        priority: 'Medium',
        issue_type: 'Task',
        linked_issue_key: linkedKey,
      });
    }

    const needsEmail = /\b(email|gmail|client|tech lead|notify|send)\b/i.test(transcript);
    const emailDrafts = needsEmail
      ? [
          {
            recipients: ['david.m@acme-fintech.io'],
            subject: linkedKey
              ? `Action & Alignment Follow-up: ${linkedKey}`
              : `Post-Meeting Follow-up (${projectKey})`,
            body: `Hi Team,\n\nHere are the key takeaways from my voice note:\n\n${sentences.map((s) => `- ${s}`).join('\n')}\n\nPlease confirm next steps.\n`,
          },
        ]
      : [];

    return {
      title: linkedKey
        ? `Post-Call Sync Notes (${linkedKey})`
        : 'Post-Call Voice Capture MOM',
      decisions: decisions.length > 0 ? decisions : sentences.slice(0, 1),
      risks,
      action_items: actionSentences.length > 0 ? actionSentences : [jiraDrafts[0].summary],
      jira_drafts: jiraDrafts,
      email_drafts: emailDrafts,
    };
  }
}
