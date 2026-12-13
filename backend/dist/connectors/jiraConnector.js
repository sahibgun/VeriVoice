/**
 * Safely converts any Jira field value (string, Atlassian Document Format JSON object,
 * array, or null/undefined) into a clean plain text string.
 */
export function adfToPlainText(value) {
    if (value == null) {
        return '';
    }
    if (typeof value === 'string') {
        return value;
    }
    if (typeof value === 'number' || typeof value === 'boolean') {
        return String(value);
    }
    if (Array.isArray(value)) {
        return value
            .map((item) => adfToPlainText(item))
            .filter((s) => s.length > 0)
            .join('\n');
    }
    if (typeof value === 'object') {
        // If it's a leaf text node
        if (value.type === 'text' && typeof value.text === 'string') {
            return value.text;
        }
        // Hard break / rule
        if (value.type === 'hardBreak' || value.type === 'rule') {
            return '\n';
        }
        // Block-level nodes whose child contents should be joined with newline
        const blockTypes = new Set([
            'doc',
            'paragraph',
            'heading',
            'listItem',
            'bulletList',
            'orderedList',
            'taskItem',
            'taskList',
            'blockquote',
            'tableRow',
            'codeBlock',
        ]);
        if (Array.isArray(value.content)) {
            const isBlock = blockTypes.has(value.type);
            const childTexts = value.content.map((child) => adfToPlainText(child));
            return isBlock
                ? childTexts.filter((s) => s.length > 0).join('\n')
                : childTexts.join('');
        }
        // In case there's a text property directly on custom object
        if (typeof value.text === 'string') {
            return value.text;
        }
        if (typeof value.value === 'string') {
            return value.value;
        }
        return '';
    }
    return '';
}
export class JiraConnector {
    store;
    config;
    constructor(store, config) {
        this.store = store;
        this.config = config;
    }
    setConfig(newConfig) {
        this.config = { ...this.config, ...newConfig };
    }
    getConfig() {
        return this.config;
    }
    isLiveConfigured() {
        return Boolean(this.config?.host && this.config?.email && this.config?.apiToken);
    }
    cleanHost(host) {
        return host.replace(/^https?:\/\//i, '').replace(/\/.*$/, '').trim();
    }
    getAuthHeader() {
        return Buffer.from(`${this.config.email.trim()}:${this.config.apiToken.trim()}`).toString('base64');
    }
    async testConnection() {
        if (!this.isLiveConfigured()) {
            return { ok: false, message: 'Jira host, email, and API token are required.' };
        }
        try {
            const host = this.cleanHost(this.config.host);
            const auth = this.getAuthHeader();
            const res = await fetch(`https://${host}/rest/api/3/myself`, {
                headers: {
                    Authorization: `Basic ${auth}`,
                    Accept: 'application/json',
                },
            });
            if (res.ok) {
                const data = await res.json();
                return {
                    ok: true,
                    message: `Connected successfully to Jira Cloud as ${data.displayName || data.emailAddress || 'User'}.`,
                    user: {
                        displayName: data.displayName || 'Jira User',
                        emailAddress: data.emailAddress || this.config.email,
                    },
                };
            }
            if (res.status === 401 || res.status === 403) {
                return { ok: false, message: 'Invalid Jira credentials. Check your email and API token.' };
            }
            return { ok: false, message: `Jira returned HTTP ${res.status}: ${res.statusText}` };
        }
        catch (err) {
            return { ok: false, message: `Connection failed: ${err.message || String(err)}` };
        }
    }
    async syncSprintAndIssues(projectKey) {
        const targetProject = (projectKey || this.config?.projectKey || 'PROJ').toUpperCase().trim();
        if (!this.isLiveConfigured()) {
            throw new Error('Jira is not configured with host, email, and API token.');
        }
        const host = this.cleanHost(this.config.host);
        const auth = this.getAuthHeader();
        // 1. Fetch issues for this project via new /rest/api/3/search/jql endpoint (CHANGE-2046)
        // - Bounded query: project filter and recent updates fallback
        // - Explicit fields requested: summary, description, status, assignee, updated, customfield_10016, customfield_10020
        // - Cursor-based pagination: nextPageToken & isLast
        const fieldsToFetch = [
            'summary',
            'description',
            'status',
            'assignee',
            'priority',
            'issuetype',
            'updated',
            'comment',
            'customfield_10016',
            'customfield_10020',
        ].join(',');
        const boundedJql = `project = "${targetProject}" ORDER BY updated DESC`;
        const issues = [];
        let nextPageToken = undefined;
        let isLast = false;
        const maxPages = 5; // safety bound for synchronization batches
        let pageCount = 0;
        while (!isLast && pageCount < maxPages) {
            pageCount++;
            const queryParams = new URLSearchParams({
                jql: boundedJql,
                maxResults: '50',
                fields: fieldsToFetch,
            });
            if (nextPageToken) {
                queryParams.set('nextPageToken', nextPageToken);
            }
            const searchUrl = `https://${host}/rest/api/3/search/jql?${queryParams.toString()}`;
            const res = await fetch(searchUrl, {
                headers: {
                    Authorization: `Basic ${auth}`,
                    Accept: 'application/json',
                },
            });
            if (!res.ok) {
                const errorText = await res.text();
                throw new Error(`Jira JQL search failed (HTTP ${res.status}): ${errorText}`);
            }
            const searchData = (await res.json());
            if (Array.isArray(searchData.issues)) {
                issues.push(...searchData.issues);
            }
            isLast = searchData.isLast === true || !searchData.nextPageToken;
            nextPageToken = searchData.nextPageToken;
        }
        const now = new Date().toISOString();
        // Determine or construct active sprint
        let activeSprintName = `${targetProject} Active Sprint`;
        let sprintId = `sprint-${targetProject.toLowerCase()}-active`;
        // Try finding sprint name from customfield_10020 (standard Jira Agile sprint field)
        for (const issue of issues) {
            const sprintField = issue.fields.customfield_10020;
            if (Array.isArray(sprintField) && sprintField.length > 0) {
                const activeItem = sprintField.find((s) => s.state === 'active') || sprintField[0];
                if (activeItem?.name) {
                    activeSprintName = activeItem.name;
                    sprintId = `sprint-jira-${activeItem.id || targetProject.toLowerCase()}`;
                    break;
                }
            }
        }
        const sprint = {
            sprint_id: sprintId,
            name: activeSprintName,
            initiative: `${targetProject} Core Delivery`,
            project_key: targetProject,
            date_range_label: 'Current Active Sprint',
            status: 'Active',
            total_stories: issues.length,
            verified_pct: 0,
        };
        // Replace or add sprint in store
        const existingSprintIndex = this.store.db.sprints.findIndex((s) => s.sprint_id === sprintId || s.project_key === targetProject);
        if (existingSprintIndex >= 0) {
            this.store.db.sprints[existingSprintIndex] = sprint;
        }
        else {
            this.store.db.sprints.unshift(sprint);
        }
        // Convert issues to JiraStoryRecords
        const syncedStories = issues.map((issue) => {
            const f = issue.fields;
            const summary = (typeof f.summary === 'string' ? f.summary : adfToPlainText(f.summary)) || issue.key;
            const descText = adfToPlainText(f.description);
            // Extract acceptance criteria from customfield_10016 or description
            const rawAc = adfToPlainText(f.customfield_10016) || descText || '';
            const lines = rawAc
                .split('\n')
                .map((l) => l.trim())
                .filter((l) => l.length > 0 && !l.startsWith('#') && !l.toLowerCase().startsWith('acceptance criteria'));
            const acceptanceCriteria = (lines.length > 0 ? lines : [summary]).slice(0, 6).map((line, idx) => ({
                id: `ac-${issue.key.toLowerCase()}-${idx + 1}`,
                text: line.replace(/^[-*•\d.)\s]+/, '').trim() || line,
            }));
            const assigneeName = f.assignee?.displayName || 'Unassigned';
            const initials = assigneeName
                .split(' ')
                .map((w) => w[0])
                .join('')
                .toUpperCase()
                .slice(0, 2) || 'UN';
            const statusCategory = f.status?.statusCategory?.key || '';
            let mappedStatus = 'In Progress';
            if (statusCategory === 'done' || f.status?.name?.toLowerCase().includes('done')) {
                mappedStatus = 'Done';
            }
            else if (f.status?.name?.toLowerCase().includes('qa') || f.status?.name?.toLowerCase().includes('review')) {
                mappedStatus = 'Ready for QA';
            }
            // Parse comments
            const rawComments = f.comment?.comments || [];
            const parsedComments = Array.isArray(rawComments)
                ? rawComments.map((c) => {
                    const bodyText = adfToPlainText(c.body);
                    return {
                        author: c.author?.displayName || 'Teammate',
                        body: bodyText,
                        created: c.created || '',
                    };
                })
                : [];
            return {
                issue_key: issue.key,
                sprint_id: sprintId,
                project_key: targetProject,
                title: summary,
                subtitle: descText.slice(0, 100) || `Imported from Jira project ${targetProject}`,
                description: descText,
                priority: f.priority?.name || 'Medium',
                issue_type: f.issuetype?.name || 'Story',
                status: mappedStatus,
                assignee_name: assigneeName,
                assignee_role: 'Contributor',
                assignee_initials: initials,
                comments: parsedComments,
                acceptance_criteria: acceptanceCriteria,
                jira_url: `https://${host}/browse/${issue.key}`,
                updated_at: f.updated || now,
                updated_ago_label: 'Just now',
            };
        });
        // Merge into store: remove old stories for this project and insert freshly fetched
        this.store.db.stories = [
            ...syncedStories,
            ...this.store.db.stories.filter((s) => s.project_key !== targetProject),
        ];
        // Update Jira connector status
        const connector = this.store.db.connectors.find((c) => c.id === 'jira');
        if (connector) {
            connector.status = 'Synced';
            connector.last_sync_at = now;
            connector.indexed_count = syncedStories.length;
            connector.config = {
                host,
                email: this.config.email,
                project_key: targetProject,
                has_token: true,
            };
        }
        this.store.save();
        return {
            sprint,
            syncedStoriesCount: syncedStories.length,
            projectKey: targetProject,
        };
    }
    async getStory(issueKey) {
        if (this.isLiveConfigured()) {
            try {
                const host = this.cleanHost(this.config.host);
                const auth = this.getAuthHeader();
                const res = await fetch(`https://${host}/rest/api/3/issue/${issueKey}`, {
                    headers: { Authorization: `Basic ${auth}`, Accept: 'application/json' },
                });
                if (res.ok) {
                    const json = await res.json();
                    const fields = json.fields || {};
                    const summary = (typeof fields.summary === 'string' ? fields.summary : adfToPlainText(fields.summary)) || '';
                    const descText = adfToPlainText(fields.description);
                    const rawAc = adfToPlainText(fields.customfield_10016) || descText || '';
                    const lines = rawAc
                        .split('\n')
                        .map((l) => l.trim())
                        .filter((l) => l.length > 0 && !l.toLowerCase().startsWith('acceptance criteria'));
                    return {
                        issueKey: json.key,
                        summary,
                        description: descText,
                        status: fields.status?.name || 'Open',
                        acceptanceCriteria: lines.length > 0 ? lines : ['No AC specified.'],
                        linkedPrUrls: [],
                        assignee: {
                            name: fields.assignee?.displayName || 'Unassigned',
                            email: fields.assignee?.emailAddress || '',
                        },
                    };
                }
            }
            catch {
                // Fallback to local store below
            }
        }
        const story = this.store.db.stories.find((s) => s.issue_key.toUpperCase() === issueKey.toUpperCase());
        if (!story)
            return null;
        return {
            issueKey: story.issue_key,
            summary: story.title,
            description: story.acceptance_criteria.map((a) => a.text).join('\n'),
            status: story.status,
            acceptanceCriteria: story.acceptance_criteria.map((a) => a.text),
            linkedPrUrls: story.linked_pr_number ? [`https://github.com/${story.repo_full_name}/pull/${story.linked_pr_number}`] : [],
            assignee: {
                name: story.assignee_name,
                email: `${story.assignee_name.toLowerCase().replace(/[^a-z]/g, '')}@example.com`,
            },
        };
    }
    async createTicket(payload) {
        if (this.isLiveConfigured()) {
            try {
                const host = this.cleanHost(this.config.host);
                const auth = this.getAuthHeader();
                const body = {
                    fields: {
                        project: { key: payload.projectKey.toUpperCase() },
                        summary: payload.summary,
                        description: {
                            type: 'doc',
                            version: 1,
                            content: [{ type: 'paragraph', content: [{ type: 'text', text: payload.description }] }],
                        },
                        issuetype: { name: payload.issueType || 'Task' },
                    },
                };
                const res = await fetch(`https://${host}/rest/api/3/issue`, {
                    method: 'POST',
                    headers: {
                        Authorization: `Basic ${auth}`,
                        'Content-Type': 'application/json',
                        Accept: 'application/json',
                    },
                    body: JSON.stringify(body),
                });
                if (res.ok) {
                    const json = await res.json();
                    return {
                        ticketKey: json.key,
                        webUrl: `https://${host}/browse/${json.key}`,
                    };
                }
            }
            catch {
                // Fall back to local ID generation
            }
        }
        const rnd = Math.floor(100 + Math.random() * 900);
        const ticketKey = `${payload.projectKey.toUpperCase()}-${rnd}`;
        return {
            ticketKey,
            webUrl: `https://jira.internal/browse/${ticketKey}`,
        };
    }
}
