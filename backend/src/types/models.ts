export type UserRole = 'PO' | 'PM' | 'PgM' | 'TPM' | 'Executive' | 'Admin';

export type VerdictType =
  | 'Verified'
  | 'Partial'
  | 'Mismatch'
  | 'Unlinked'
  | 'NeedsReview';

export type AcCriterionStatus = 'Met' | 'Partial' | 'Missing' | 'Unclear';
export type ConfidenceLevel = 'High' | 'Medium' | 'Low';
export type FeedbackRating = 'Up' | 'Down' | null;
export type SourceType = 'jira' | 'github' | 'email' | 'mom';
export type DraftActionType = 'CreateJiraTicket' | 'SendEmailDraft';
export type DraftStatus =
  | 'Pending'
  | 'Approved'
  | 'Executed'
  | 'Discarded'
  | 'Failed';
export type AudienceType = 'Executive' | 'Client' | 'Sprint';
export type AuditActionCategory =
  | 'Query'
  | 'Audit'
  | 'WritePush'
  | 'AdminChange';

export interface AudioPrefs {
  commuteMode: boolean;
  autoMuteWithoutHeadset: boolean;
  headsetConnected: boolean;
  silentTextDefault: boolean;
  bargeInSensitivity: 'low' | 'medium' | 'high';
}

export interface Workspace {
  workspace_id: string;
  org_name: string;
  gemini_enterprise_project_id: string;
  rbac_mode: 'GeminiEnterpriseACL' | 'StrictScoped';
  retention_days: 30 | 90 | 180 | 365;
  created_at: string;
}

export interface User {
  user_id: string;
  workspace_id: string;
  sso_subject_id: string;
  name: string;
  title: string;
  email: string;
  role: UserRole;
  allowed_projects: string[];
  allowed_repos: string[];
  allowed_mailboxes: string[];
  audio_prefs_json: AudioPrefs;
  active: boolean;
}

export interface ProjectGlossary {
  glossary_id: string;
  workspace_id: string;
  project_key: string;
  terms: string[];
  updated_at: string;
}

export interface Citation {
  source_type: SourceType;
  id: string;
  title: string;
  url: string;
  timestamp: string;
  snippet?: string;
}

export interface AcCriterionResult {
  criterion_id: string;
  title: string;
  status: AcCriterionStatus;
  explanation: string;
  code_ref?: string;
  pr_ref?: string;
  diff_snippet?: string;
}

export interface DecisionHistoryEntry {
  title: string;
  subtitle: string;
  timestamp: string;
  source_type: SourceType;
  status_color: 'emerald' | 'amber' | 'rose' | 'indigo' | 'slate';
  source_url: string;
}

export interface VerificationAudit {
  audit_id: string;
  workspace_id: string;
  requested_by_user_id: string;
  jira_issue_key: string;
  sprint_id: string;
  story_title: string;
  story_subtitle: string;
  assignee_name: string;
  assignee_role: string;
  assignee_initials: string;
  github_pr_urls: string[];
  github_pr_number?: number;
  verdict: VerdictType;
  summary_headline: string;
  plain_english_summary: string;
  spoken_brief: string;
  ac_breakdown_json: AcCriterionResult[];
  confidence: ConfidenceLevel;
  citations_json: Citation[];
  decision_history: DecisionHistoryEntry[];
  truncated_files_count: number;
  skipped_files: string[];
  audit_caveat: string;
  user_feedback: FeedbackRating;
  feedback_reason_tag?: string;
  updated_ago_label: string;
  created_at: string;
}

export interface VoiceNoteMOM {
  mom_id: string;
  workspace_id: string;
  author_user_id: string;
  project_key?: string;
  title: string;
  raw_transcript: string;
  structured_markdown: string;
  decisions: string[];
  risks: string[];
  action_items: string[];
  visibility: 'Private' | 'Team';
  created_at: string;
}

export interface JiraDraftPayload {
  project: string;
  issue_type: string;
  summary: string;
  description: string;
  assignee: string;
  priority: 'High' | 'Medium' | 'Low';
  linked_issue_key?: string;
}

export interface EmailDraftPayload {
  recipients: string[];
  subject: string;
  body: string;
  save_as_draft_only: boolean;
  thread_subject?: string;
}

export interface PendingActionDraft {
  draft_id: string;
  mom_id?: string;
  user_id: string;
  action_type: DraftActionType;
  badge_label: string;
  priority_label: string;
  source_label: string;
  payload_json: JiraDraftPayload | EmailDraftPayload;
  status: DraftStatus;
  idempotency_key: string;
  external_ref_url?: string;
  error_message?: string;
  discarded_at?: string;
  updated_at: string;
}

export interface GeneratedReport {
  report_id: string;
  workspace_id: string;
  author_user_id: string;
  project_key: string;
  sprint_id: string;
  audience_type: AudienceType;
  date_range: { start: string; end: string };
  title: string;
  markdown_content: string;
  citations_json: Citation[];
  created_at: string;
}

export interface AuditLogEvent {
  log_id: string;
  workspace_id: string;
  user_id: string;
  user_email: string;
  user_role: UserRole;
  action_category: AuditActionCategory;
  summary: string;
  sources_accessed: string[];
  rbac_status: 'Allowed' | 'Blocked';
  token_cost_estimate: number;
  timestamp: string;
}

export interface GitHubRepoFileRecord {
  repo_full_name: string;
  branch: string;
  path: string;
  sha: string;
  size: number;
  content: string;
  chunks: string[];
  github_url: string;
  updated_at: string;
}

export interface AnalyticsEvent {
  event_id: string;
  event_name:
    | 'auth_sso_completed'
    | 'auth_signup_completed'
    | 'voice_session_started'
    | 'voice_barge_in_triggered'
    | 'pr_audit_completed'
    | 'citation_link_clicked'
    | 'audit_feedback_submitted'
    | 'mom_draft_generated'
    | 'write_action_approved'
    | 'write_action_discarded'
    | 'report_exported'
    | 'error_encountered';
  user_id: string;
  properties: Record<string, unknown>;
  timestamp: string;
}

export interface JiraStoryRecord {
  issue_key: string;
  sprint_id: string;
  project_key: string;
  title: string;
  subtitle: string;
  description?: string;
  priority?: string;
  issue_type?: string;
  status: 'Done' | 'Ready for QA' | 'In Progress' | 'To Do' | 'Closed' | 'Resolved' | string;
  assignee_name: string;
  assignee_role: string;
  assignee_initials: string;
  comments?: Array<{ author: string; body: string; created: string }>;
  acceptance_criteria: Array<{ id: string; text: string }>;
  linked_pr_number?: number;
  repo_full_name?: string;
  jira_url: string;
  updated_at: string;
  updated_ago_label: string;
}

export interface GitHubPrRecord {
  pr_number: number;
  repo_full_name: string;
  title: string;
  branch_name: string;
  author: string;
  merged: boolean;
  ci_status: 'passed' | 'failed' | 'pending';
  unresolved_comments: number;
  review_comments: Array<{
    author: string;
    body: string;
    file?: string;
    id?: string;
    path?: string;
    line?: number;
    created_at?: string;
  }>;
  changed_files: Array<{
    filename: string;
    is_generated: boolean;
    patch: string;
  }>;
  pr_url: string;
  updated_at: string;
}

export interface EmailThreadRecord {
  email_id: string;
  mailbox: string;
  subject: string;
  sender: string;
  recipients: string[];
  timestamp: string;
  project_key: string;
  body_summary: string;
  body_full?: string;
  thread_id?: string;
  label_ids?: string[];
  label_names?: string[];
  is_scope_alert?: boolean;
  allowed_roles: UserRole[];
  url: string;
}

export interface GmailLabelItem {
  id: string;
  name: string;
  type: 'system' | 'user';
  messagesTotal?: number;
  messagesUnread?: number;
}

export interface ConnectorStatus {
  id: 'jira' | 'github' | 'email';
  name: string;
  provider: string;
  status: 'Connected' | 'Synced' | 'Degraded' | 'ReauthRequired' | 'Disconnected';
  rbac_mode: string;
  last_sync_at: string;
  indexed_count: number;
  config?: {
    host?: string;
    email?: string;
    project_key?: string;
    has_token?: boolean;
    repo_full_name?: string;
    user_login?: string;
    selected_label_ids?: string[];
    selected_label_names?: string[];
    user_email?: string;
    indexed_prs_count?: number;
    indexed_files_count?: number;
    selected_branch?: string;
  };
}

export interface SprintInfo {
  sprint_id: string;
  name: string;
  initiative: string;
  project_key: string;
  date_range_label: string;
  status: 'Active' | 'Completed';
  total_stories: number;
  verified_pct: number;
}
