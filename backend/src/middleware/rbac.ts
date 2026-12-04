import { EmailThreadRecord, JiraStoryRecord, User, VoiceNoteMOM } from '../types/models.js';

export function canAccessJiraProject(user: User, projectKey: string): boolean {
  return user.allowed_projects.includes(projectKey);
}

export function canAccessGitHubRepo(user: User, repoFullName?: string): boolean {
  if (!repoFullName) return true;
  return user.allowed_repos.includes(repoFullName);
}

export function canAccessEmail(user: User, email: EmailThreadRecord): boolean {
  const roleAllowed = email.allowed_roles.includes(user.role);
  const mailboxAllowed =
    user.role === 'Admin' ||
    user.allowed_mailboxes.includes(email.mailbox) ||
    email.recipients.includes(user.email);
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
