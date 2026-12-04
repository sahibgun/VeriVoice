import { IGitHubConnector } from './types.js';
import { VeriVoiceStore } from '../data/store.js';

export class GitHubConnector implements IGitHubConnector {
  constructor(
    private store: VeriVoiceStore,
    private config?: { token?: string; apiBaseUrl?: string },
  ) {}

  public isLiveConfigured(): boolean {
    return Boolean(this.config?.token);
  }

  public async testConnection(): Promise<boolean> {
    if (!this.isLiveConfigured()) return true;
    try {
      const base = this.config?.apiBaseUrl || 'https://api.github.com';
      const res = await fetch(`${base}/user`, {
        headers: {
          Authorization: `Bearer ${this.config!.token}`,
          Accept: 'application/vnd.github.v3+json',
          'User-Agent': 'VeriVoice-Enterprise-Agent',
        },
      });
      return res.ok;
    } catch {
      return false;
    }
  }

  public async getPullRequest(repoFullName: string, prNumber: number) {
    if (this.isLiveConfigured()) {
      try {
        const base = this.config?.apiBaseUrl || 'https://api.github.com';
        const headers = {
          Authorization: `Bearer ${this.config!.token}`,
          Accept: 'application/vnd.github.v3+json',
          'User-Agent': 'VeriVoice-Enterprise-Agent',
        };
        const prRes = await fetch(`${base}/repos/${repoFullName}/pulls/${prNumber}`, { headers });
        if (prRes.ok) {
          const prJson = await prRes.json() as any;
          const filesRes = await fetch(`${base}/repos/${repoFullName}/pulls/${prNumber}/files`, { headers });
          const files = filesRes.ok ? await filesRes.json() as any[] : [];

          const diffLines: string[] = [];
          const skippedFiles: string[] = [];
          let truncatedFilesCount = 0;

          for (const f of files) {
            if (f.filename.endsWith('.lock') || f.filename.endsWith('.min.js') || (f.patch && f.patch.length > 5000)) {
              skippedFiles.push(f.filename);
              truncatedFilesCount++;
            } else if (f.patch) {
              diffLines.push(`--- ${f.filename}\n+++ ${f.filename}\n${f.patch}`);
            }
          }

          return {
            prNumber,
            title: prJson.title || '',
            author: prJson.user?.login || 'unknown',
            state: prJson.state as 'open' | 'closed' | 'merged',
            changedFilesCount: files.length,
            diffSnippet: diffLines.join('\n\n').slice(0, 24000),
            truncatedFilesCount,
            skippedFiles,
            comments: [],
          };
        }
      } catch {
        // Fallback to sandbox below
      }
    }

    const pr = this.store.db.prs.find((p) => p.repo_full_name === repoFullName && p.pr_number === prNumber);
    if (!pr) return null;

    const diffSnippet = pr.changed_files
      .filter((f) => !f.is_generated)
      .map((f) => `--- ${f.filename}\n+++ ${f.filename}\n${f.patch}`)
      .join('\n\n');

    const skipped = pr.changed_files.filter((f) => f.is_generated).map((f) => f.filename);

    return {
      prNumber: pr.pr_number,
      title: pr.title,
      author: pr.author,
      state: pr.merged ? ('merged' as const) : ('open' as const),
      changedFilesCount: pr.changed_files.length,
      diffSnippet,
      truncatedFilesCount: skipped.length,
      skippedFiles: skipped,
      comments: pr.review_comments.map((c) => ({
        author: c.author,
        body: c.body,
        createdAt: pr.updated_at,
      })),
    };
  }

  public async searchPrsForIssue(repoFullName: string, issueKey: string) {
    if (this.isLiveConfigured()) {
      try {
        const base = this.config?.apiBaseUrl || 'https://api.github.com';
        const headers = {
          Authorization: `Bearer ${this.config!.token}`,
          Accept: 'application/vnd.github.v3+json',
          'User-Agent': 'VeriVoice-Enterprise-Agent',
        };
        const query = encodeURIComponent(`repo:${repoFullName} ${issueKey} type:pr`);
        const res = await fetch(`${base}/search/issues?q=${query}`, { headers });
        if (res.ok) {
          const json = await res.json() as any;
          return (json.items || []).map((item: any) => ({
            prNumber: item.number,
            title: item.title,
            webUrl: item.html_url,
          }));
        }
      } catch {
        // Fallback to sandbox below
      }
    }

    const unlinked = this.store.db.prs.filter(
      (p) =>
        p.repo_full_name === repoFullName &&
        (p.title.includes(issueKey) || p.branch_name.includes(issueKey)),
    );
    return unlinked.map((p) => ({
      prNumber: p.pr_number,
      title: p.title,
      webUrl: `https://github.com/${p.repo_full_name}/pull/${p.pr_number}`,
    }));
  }
}
