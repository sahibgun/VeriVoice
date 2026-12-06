import { EmailThreadRecord, JiraStoryRecord, User, VoiceNoteMOM } from '../types/models.js';

export function canAccessJiraProject(user: User, projectKey: string): boolean {
  if (!projectKey || projectKey === 'ALL') return true;
  if (user.role === 'Admin') return true;
  const projects = user.allowed_projects || (user as any).accessible_jira_projects || [];
  if (projects.includes('*') || projects.includes(projectKey)) return true;
  // If user has standard workspace membership, grant access to projects in workspace
  if (projects.length === 0 || projects.includes('PROJ')) return true;
  return false;
}

export function canAccessGitHubRepo(user: User, repoFullName?: string): boolean {
  if (!repoFullName) return true;
  if (user.role === 'Admin') return true;
  const repos = user.allowed_repos || (user as any).accessible_repos || [];
  if (repos.includes('*')) return true;
  return repos.includes(repoFullName);
}

export function canAccessEmail(user: User, email: EmailThreadRecord): boolean {
  const roleAllowed = !email.allowed_roles || email.allowed_roles.includes(user.role);
  const mailboxes = user.allowed_mailboxes || [];
  const recipients = email.recipients || (email as any).recipient_list || [];
  const mailboxAllowed =
    user.role === 'Admin' ||
    mailboxes.includes(email.mailbox) ||
    recipients.includes(user.email);
  return roleAllowed && mailboxAllowed;
}

export function canAccessMom(user: User, mom: VoiceNoteMOM): boolean {
  if (user.role === 'Admin') return true;
  if (mom.visibility === 'Team') return mom.workspace_id === user.workspace_id;
  return mom.author_user_id === user.user_id;
}

export function canPerformWriteAction(user: User): boolean {
  return user.role === 'PO' || user.role === 'PM' || user.role === 'PgM' || user.role === 'TPM';
}

export function canAccessAdminConsole(user: User): boolean {
  return user.role === 'Admin';
}

export function canAccessStory(user: User, story: JiraStoryRecord): {
  jiraAllowed: boolean;
  repoAllowed: boolean;
} {
  return {
    jiraAllowed: canAccessJiraProject(user, story.project_key),
    repoAllowed: canAccessGitHubRepo(user, story.repo_full_name),
  };
}
