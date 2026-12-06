export interface ExternalSyncStatus {
  service: 'jira' | 'github' | 'email';
  healthy: boolean;
  message?: string;
  lastSyncAt?: string;
}

export interface IJiraConnector {
  testConnection(): Promise<{ ok: boolean; message: string; user?: { displayName: string; emailAddress: string } } | boolean>;
  getStory(issueKey: string): Promise<{
    issueKey: string;
    summary: string;
    description: string;
    status: string;
    acceptanceCriteria: string[];
    linkedPrUrls: string[];
    assignee: { name: string; email: string };
  } | null>;
  createTicket(payload: {
    projectKey: string;
    issueType: string;
    summary: string;
    description: string;
    priority?: string;
    assigneeEmail?: string;
  }): Promise<{ ticketKey: string; webUrl: string }>;
}

export interface IGitHubConnector {
  testConnection(repoFullName?: string): Promise<{ ok: boolean; message: string; user?: { login: string; name?: string; avatarUrl?: string }; repo?: { fullName: string; private: boolean; defaultBranch: string } }>;
  getPullRequest(repoFullName: string, prNumber: number): Promise<{
    prNumber: number;
    title: string;
    author: string;
    state: 'open' | 'closed' | 'merged';
    changedFilesCount: number;
    diffSnippet: string;
    truncatedFilesCount: number;
    skippedFiles: string[];
    comments: Array<{ author: string; body: string; createdAt: string }>;
  } | null>;
  searchPrsForIssue(repoFullName: string, issueKey: string): Promise<Array<{
    prNumber: number;
    title: string;
    webUrl: string;
  }>>;
}

export interface IEmailConnector {
  testConnection(): Promise<boolean>;
  searchThreads(query: string): Promise<Array<{
    threadId: string;
    subject: string;
    snippet: string;
    sender: string;
    date: string;
  }>>;
  createDraft(payload: {
    recipients: string[];
    subject: string;
    bodyMarkdown: string;
  }): Promise<{ draftId: string; webLink?: string }>;
}
