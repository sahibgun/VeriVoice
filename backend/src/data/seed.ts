import {
  AuditLogEvent,
  ConnectorStatus,
  EmailThreadRecord,
  GeneratedReport,
  GitHubPrRecord,
  GitHubRepoFileRecord,
  JiraStoryRecord,
  PendingActionDraft,
  ProjectGlossary,
  SprintInfo,
  User,
  VerificationAudit,
  VoiceNoteMOM,
  Workspace,
} from '../types/models.js';

export interface VeriVoiceDatabase {
  workspace: Workspace;
  users: User[];
  revokedUserIds: string[];
  sprints: SprintInfo[];
  connectors: ConnectorStatus[];
  glossary: ProjectGlossary;
  stories: JiraStoryRecord[];
  prs: GitHubPrRecord[];
  repoFiles?: GitHubRepoFileRecord[];
  emails: EmailThreadRecord[];
  audits: VerificationAudit[];
  moms: VoiceNoteMOM[];
  drafts: PendingActionDraft[];
  reports: GeneratedReport[];
  auditLogs: AuditLogEvent[];
  monthlyCogsUsd: number;
}

export function createSeedDatabase(): VeriVoiceDatabase {
  const now = new Date().toISOString();

  const workspace: Workspace = {
    workspace_id: 'ws-main-001',
    org_name: 'VeriVoice Workspace',
    gemini_enterprise_project_id: 'ge-verivoice-default',
    rbac_mode: 'GeminiEnterpriseACL',
    retention_days: 180,
    created_at: now,
  };

  const users: User[] = [];

  const sprints: SprintInfo[] = [];

  const connectors: ConnectorStatus[] = [
    {
      id: 'jira',
      name: 'Jira Cloud',
      provider: 'Atlassian Cloud API v3 (OAuth 3LO)',
      status: 'Disconnected',
      rbac_mode: 'Gemini Enterprise ACL',
      last_sync_at: now,
      indexed_count: 0,
    },
    {
      id: 'github',
      name: 'GitHub Org',
      provider: 'GitHub Enterprise App (Read-Only Diffs)',
      status: 'Disconnected',
      rbac_mode: 'Repo ACL Inherited',
      last_sync_at: now,
      indexed_count: 0,
    },
    {
      id: 'email',
      name: 'Email Stream',
      provider: 'Gmail / Workspace API (Per-User Scoped)',
      status: 'Disconnected',
      rbac_mode: 'Strict Mailbox RBAC',
      last_sync_at: now,
      indexed_count: 0,
    },
  ];

  const glossary: ProjectGlossary = {
    glossary_id: 'gloss-main-01',
    workspace_id: 'ws-main-001',
    project_key: 'PROJ',
    terms: [],
    updated_at: now,
  };

  const stories: JiraStoryRecord[] = [];
  const prs: GitHubPrRecord[] = [];
  const repoFiles: GitHubRepoFileRecord[] = [];
  const emails: EmailThreadRecord[] = [];
  const audits: VerificationAudit[] = [];
  const moms: VoiceNoteMOM[] = [];
  const drafts: PendingActionDraft[] = [];
  const reports: GeneratedReport[] = [];
  const auditLogs: AuditLogEvent[] = [];

  return {
    workspace,
    users,
    revokedUserIds: [],
    sprints,
    connectors,
    glossary,
    stories,
    prs,
    repoFiles,
    emails,
    audits,
    moms,
    drafts,
    reports,
    auditLogs,
    monthlyCogsUsd: 0.0,
  };
}
