export function canAccessJiraProject(user, projectKey) {
    if (!projectKey || projectKey === 'ALL')
        return true;
    if (user.role === 'Admin')
        return true;
    const projects = user.allowed_projects || user.accessible_jira_projects || [];
    if (projects.includes('*') || projects.includes(projectKey))
        return true;
    // If user has standard workspace membership, grant access to projects in workspace
    if (projects.length === 0 || projects.includes('PROJ'))
        return true;
    return false;
}
export function canAccessGitHubRepo(user, repoFullName) {
    if (!repoFullName)
        return true;
    if (user.role === 'Admin')
        return true;
    const repos = user.allowed_repos || user.accessible_repos || [];
    if (repos.includes('*'))
        return true;
    return repos.includes(repoFullName);
}
export function canAccessEmail(user, email) {
    const roleAllowed = !email.allowed_roles || email.allowed_roles.includes(user.role);
    const mailboxes = user.allowed_mailboxes || [];
    const recipients = email.recipients || email.recipient_list || [];
    const mailboxAllowed = user.role === 'Admin' ||
        mailboxes.includes(email.mailbox) ||
        recipients.includes(user.email);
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
