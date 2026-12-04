export class JiraConnector {
    store;
    config;
    constructor(store, config) {
        this.store = store;
        this.config = config;
    }
    isLiveConfigured() {
        return Boolean(this.config?.host && this.config?.email && this.config?.apiToken);
    }
    async testConnection() {
        if (!this.isLiveConfigured())
            return true;
        try {
            const auth = Buffer.from(`${this.config.email}:${this.config.apiToken}`).toString('base64');
            const res = await fetch(`https://${this.config.host}/rest/api/3/myself`, {
                headers: { Authorization: `Basic ${auth}`, Accept: 'application/json' },
            });
            return res.ok;
        }
        catch {
            return false;
        }
    }
    async getStory(issueKey) {
        if (this.isLiveConfigured()) {
            try {
                const auth = Buffer.from(`${this.config.email}:${this.config.apiToken}`).toString('base64');
                const res = await fetch(`https://${this.config.host}/rest/api/3/issue/${issueKey}`, {
                    headers: { Authorization: `Basic ${auth}`, Accept: 'application/json' },
                });
                if (res.ok) {
                    const json = await res.json();
                    const fields = json.fields || {};
                    const acText = fields.customfield_10016 || fields.description || '';
                    const lines = acText.split('\n').filter((l) => l.trim().length > 0);
                    return {
                        issueKey: json.key,
                        summary: fields.summary || '',
                        description: typeof fields.description === 'string' ? fields.description : '',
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
                // Fallback to sandbox below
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
                email: `${story.assignee_name.toLowerCase().replace(/[^a-z]/g, '')}@acme-fintech.io`,
            },
        };
    }
    async createTicket(payload) {
        if (this.isLiveConfigured()) {
            try {
                const auth = Buffer.from(`${this.config.email}:${this.config.apiToken}`).toString('base64');
                const body = {
                    fields: {
                        project: { key: payload.projectKey },
                        summary: payload.summary,
                        description: {
                            type: 'doc',
                            version: 1,
                            content: [{ type: 'paragraph', content: [{ type: 'text', text: payload.description }] }],
                        },
                        issuetype: { name: payload.issueType || 'Task' },
                    },
                };
                const res = await fetch(`https://${this.config.host}/rest/api/3/issue`, {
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
                        webUrl: `https://${this.config.host}/browse/${json.key}`,
                    };
                }
            }
            catch {
                // Fall back to sandbox generation
            }
        }
        const rnd = Math.floor(100 + Math.random() * 900);
        const ticketKey = `${payload.projectKey}-${rnd}`;
        return {
            ticketKey,
            webUrl: `https://jira.acme-corp.internal/browse/${ticketKey}`,
        };
    }
}
