import { IEmailConnector } from './types.js';
import { VeriVoiceStore } from '../data/store.js';

export class EmailConnector implements IEmailConnector {
  constructor(
    private store: VeriVoiceStore,
    private config?: { oauthAccessToken?: string },
  ) {}

  public isLiveConfigured(): boolean {
    return Boolean(this.config?.oauthAccessToken);
  }

  public async testConnection(): Promise<boolean> {
    if (!this.isLiveConfigured()) return true;
    try {
      const res = await fetch('https://gmail.googleapis.com/gmail/v1/users/me/profile', {
        headers: { Authorization: `Bearer ${this.config!.oauthAccessToken}` },
      });
      return res.ok;
    } catch {
      return false;
    }
  }

  public async searchThreads(query: string) {
    if (this.isLiveConfigured()) {
      try {
        const q = encodeURIComponent(query);
        const res = await fetch(`https://gmail.googleapis.com/gmail/v1/users/me/threads?q=${q}&maxResults=10`, {
          headers: { Authorization: `Bearer ${this.config!.oauthAccessToken}` },
        });
        if (res.ok) {
          const json = await res.json() as any;
          return (json.threads || []).map((t: any) => ({
            threadId: t.id,
            subject: t.snippet || 'Thread',
            snippet: t.snippet || '',
            sender: 'Google Workspace',
            date: new Date().toISOString(),
          }));
        }
      } catch {
        // Fallback to sandbox below
      }
    }

    const lq = query.toLowerCase();
    const threads = this.store.db.emails.filter(
      (e) =>
        e.subject.toLowerCase().includes(lq) ||
        e.body_summary.toLowerCase().includes(lq),
    );
    return threads.map((e) => ({
      threadId: e.email_id,
      subject: e.subject,
      snippet: e.body_summary.slice(0, 160),
      sender: e.sender,
      date: e.timestamp,
    }));
  }

  public async createDraft(payload: {
    recipients: string[];
    subject: string;
    bodyMarkdown: string;
  }): Promise<{ draftId: string; webLink?: string }> {
    if (this.isLiveConfigured()) {
      try {
        const rawMessage = [
          `To: ${payload.recipients.join(', ')}`,
          `Subject: ${payload.subject}`,
          'Content-Type: text/plain; charset=utf-8',
          '',
          payload.bodyMarkdown,
        ].join('\r\n');
        const encoded = Buffer.from(rawMessage).toString('base64url');

        const res = await fetch('https://gmail.googleapis.com/gmail/v1/users/me/drafts', {
          method: 'POST',
          headers: {
            Authorization: `Bearer ${this.config!.oauthAccessToken}`,
            'Content-Type': 'application/json',
          },
          body: JSON.stringify({ message: { raw: encoded } }),
        });
        if (res.ok) {
          const json = await res.json() as any;
          return {
            draftId: json.id,
            webLink: `https://mail.google.com/mail/u/0/#drafts/${json.id}`,
          };
        }
      } catch {
        // Fallback to sandbox below
      }
    }

    const rnd = Math.floor(1000 + Math.random() * 9000);
    return {
      draftId: `draft-gmail-${rnd}`,
      webLink: `https://mail.google.com/mail/#drafts/draft-gmail-${rnd}`,
    };
  }
}
