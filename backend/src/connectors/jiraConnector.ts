import { IJiraConnector } from './types.js';
import { VeriVoiceStore } from '../data/store.js';

export class JiraConnector implements IJiraConnector {
  constructor(
    private store: VeriVoiceStore,
    private config?: { host?: string; email?: string; apiToken?: string },
  ) {}

  public isLiveConfigured(): boolean {
    return Boolean(this.config?.host && this.config?.email && this.config?.apiToken);
  }

  public async testConnection(): Promise<boolean> {
    if (!this.isLiveConfigured()) return true;
    try {
      const auth = Buffer.from(`${this.config!.email}:${this.config!.apiToken}`).toString('base64');
      const res = await fetch(`https://${this.config!.host}/rest/api/3/myself`, {
        headers: { Authorization: `Basic ${auth}`, Accept: 'application/json' },
      });
      return res.ok;
    } catch {
      return false;
    }
  }

  public async getStory(issueKey: string) {
    if (this.isLiveConfigured()) {
      try {
        const auth = Buffer.from(`${this.config!.email}:${this.config!.apiToken}`).toString('base64');
        const res = await fetch(`https://${this.config!.host}/rest/api/3/issue/${issueKey}`, {
          headers: { Authorization: `Basic ${auth}`, Accept: 'application/json' },
        });
        if (res.ok) {
          const json = await res.json() as any;
          const fields = json.fields || {};
          const acText: string = fields.customfield_10016 || fields.description || '';
          const lines = acText.split('\n').filter((l: string) => l.trim().length > 0);
          return {
            issueKey: json.key,
            summary: fields.summary || '',
            description: typeof fields.description === 'string' ? fields.description : '',
            status: fields.status?.name || 'Open',
            acceptanceCriteria: lines.length > 0 ? lines : ['No AC specified.'],
            linkedPrUrls: [],
            assignee: {
              name: fields.assignee?.displayName || 'Unassigned',
              email: fields.assignee?.emailAddress || '',
            },
          };
        }
      } catch {
        // Fallback to sandbox below
      }
    }

    const story = this.store.db.stories.find((s) => s.issue_key.toUpperCase() === issueKey.toUpperCase());
    if (!story) return null;

    return {
      issueKey: story.issue_key,
      summary: story.title,
      description: story.acceptance_criteria.map((a) => a.text).join('\n'),
      status: story.status,
      acceptanceCriteria: story.acceptance_criteria.map((a) => a.text),
      linkedPrUrls: story.linked_pr_number ? [`https://github.com/${story.repo_full_name}/pull/${story.linked_pr_number}`] : [],
      assignee: {
        name: story.assignee_name,
        email: `${story.assignee_name.toLowerCase().replace(/[^a-z]/g, '')}@acme-fintech.io`,
      },
    };
  }

  public async createTicket(payload: {
    projectKey: string;
    issueType: string;
    summary: string;
    description: string;
    priority?: string;
    assigneeEmail?: string;
  }): Promise<{ ticketKey: string; webUrl: string }> {
    if (this.isLiveConfigured()) {
      try {
        const auth = Buffer.from(`${this.config!.email}:${this.config!.apiToken}`).toString('base64');
        const body = {
          fields: {
            project: { key: payload.projectKey },
            summary: payload.summary,
            description: {
              type: 'doc',
              version: 1,
              content: [{ type: 'paragraph', content: [{ type: 'text', text: payload.description }] }],
            },
            issuetype: { name: payload.issueType || 'Task' },
          },
        };
        const res = await fetch(`https://${this.config!.host}/rest/api/3/issue`, {
          method: 'POST',
          headers: {
            Authorization: `Basic ${auth}`,
            'Content-Type': 'application/json',
            Accept: 'application/json',
          },
          body: JSON.stringify(body),
        });
        if (res.ok) {
          const json = await res.json() as any;
          return {
            ticketKey: json.key,
            webUrl: `https://${this.config!.host}/browse/${json.key}`,
          };
        }
      } catch {
        // Fall back to sandbox generation
      }
    }

    const rnd = Math.floor(100 + Math.random() * 900);
    const ticketKey = `${payload.projectKey}-${rnd}`;
    return {
      ticketKey,
      webUrl: `https://jira.acme-corp.internal/browse/${ticketKey}`,
    };
  }
}
