export function canAccessJiraProject(user, projectKey) {
    return user.allowed_projects.includes(projectKey);
}
export function canAccessGitHubRepo(user, repoFullName) {
    if (!repoFullName)
        return true;
    return user.allowed_repos.includes(repoFullName);
}
export function canAccessEmail(user, email) {
    const roleAllowed = email.allowed_roles.includes(user.role);
    const mailboxAllowed = user.role === 'Admin' ||
        user.allowed_mailboxes.includes(email.mailbox) ||
        email.recipients.includes(user.email);
    return roleAllowed && mailboxAllowed;
}
export function canAccessMom(user, mom) {
    if (user.role === 'Admin')
        return true;
    if (mom.visibility === 'Team')
        return mom.workspace_id === user.workspace_id;
    return mom.author_user_id === user.user_id;
}
export function canPerformWriteAction(user) {
    return user.role === 'PO' || user.role === 'PM' || user.role === 'PgM' || user.role === 'TPM';
}
export function canAccessAdminConsole(user) {
    return user.role === 'Admin';
}
export function canAccessStory(user, story) {
    return {
        jiraAllowed: canAccessJiraProject(user, story.project_key),
        repoAllowed: canAccessGitHubRepo(user, story.repo_full_name),
    };
}
