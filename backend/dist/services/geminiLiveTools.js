export class GeminiLiveToolsService {
    store;
    jiraConnector;
    githubConnector;
    gmailConnector;
    constructor(store, jiraConnector, githubConnector, gmailConnector) {
        this.store = store;
        this.jiraConnector = jiraConnector;
        this.githubConnector = githubConnector;
        this.gmailConnector = gmailConnector;
    }
    getToolDeclarations() {
        return [
            {
                name: 'get_jira_stories',
                description: 'Searches synced Jira stories, tasks, bugs, and subtasks. Returns summaries, descriptions, acceptance criteria, statuses, assignees, sprint info, and developer discussion comments.',
                parameters: {
                    type: 'OBJECT',
                    properties: {
                        query: {
                            type: 'STRING',
                            description: 'Free-text search terms matching title, description, comments, or acceptance criteria.',
                        },
                        status: {
                            type: 'STRING',
                            description: "Filter by status e.g. 'Done', 'In Progress', 'To Do', 'Closed', 'NeedsReview'.",
                        },
                        key: {
                            type: 'STRING',
                            description: "Specific Jira ticket key e.g. 'PROJ-1402' or 'PROJ-1'.",
                        },
                    },
                },
            },
            {
                name: 'get_recent_commits_and_prs',
                description: 'Fetches the latest GitHub commits (messages, authors, timestamps, changed files, and short diffs) and active/merged pull requests. Use this to accurately discuss what was committed last, code changes, and ongoing PR reviews.',
                parameters: {
                    type: 'OBJECT',
                    properties: {
                        limit: {
                            type: 'INTEGER',
                            description: 'Number of recent commits to retrieve (default 8, max 20).',
                        },
                        branch: {
                            type: 'STRING',
                            description: "Branch name to inspect (e.g. 'main', 'master', or a feature branch).",
                        },
                        query: {
                            type: 'STRING',
                            description: 'Keyword to filter commits or PR titles/files.',
                        },
                    },
                },
            },
            {
                name: 'get_stakeholder_emails',
                description: 'Searches synced Gmail threads and stakeholder emails for questions, scope changes, executive requests, approvals, blockers, and launch deadlines.',
                parameters: {
                    type: 'OBJECT',
                    properties: {
                        query: {
                            type: 'STRING',
                            description: 'Search query for email subject, body content, or discussion topics.',
                        },
                        sender: {
                            type: 'STRING',
                            description: 'Filter by sender email address or name (e.g. product manager or executive).',
                        },
                        limit: {
                            type: 'INTEGER',
                            description: 'Maximum number of email threads to return (default 6).',
                        },
                    },
                },
            },
            {
                name: 'inspect_codebase',
                description: 'Inspects indexed repository source code and directory structure. Can retrieve full file contents or chunks, search functions and classes, explain architecture, trace dependencies, and spot implementation bottlenecks.',
                parameters: {
                    type: 'OBJECT',
                    properties: {
                        file_path: {
                            type: 'STRING',
                            description: "Exact file path in the repo (e.g. 'backend/src/routes/authRoutes.ts' or 'src/services/payment.ts').",
                        },
                        query: {
                            type: 'STRING',
                            description: "Search keyword, function name, class, or 'tree'/'architecture' to explore repository structure.",
                        },
                    },
                },
            },
        ];
    }
    async executeTool(toolName, args = {}) {
        switch (toolName) {
            case 'get_jira_stories':
                return this.executeGetJiraStories(args);
            case 'get_recent_commits_and_prs':
                return this.executeGetRecentCommitsAndPrs(args);
            case 'get_stakeholder_emails':
                return this.executeGetStakeholderEmails(args);
            case 'inspect_codebase':
                return this.executeInspectCodebase(args);
            default:
                return {
                    output: {
                        status: 'no_results',
                        retryable: false,
                        message: `Unknown tool '${toolName}'`,
                        data: {},
                    },
                };
        }
    }
    async executeGetJiraStories(args) {
        const { query, status, key } = args;
        const allStories = this.store.db.stories || [];
        // Exact key lookup
        if (key && key.trim()) {
            const cleanKey = key.trim().toUpperCase();
            const matched = allStories.find((s) => s.issue_key.toUpperCase() === cleanKey);
            if (matched) {
                const storiesData = [
                    {
                        key: matched.issue_key,
                        title: matched.title,
                        status: matched.status,
                        assignee: `${matched.assignee_name} (${matched.assignee_role})`,
                        priority: matched.priority || 'Medium',
                        description: matched.description || matched.subtitle,
                        acceptance_criteria: (matched.acceptance_criteria || []).map((a) => a.text),
                        comments: (matched.comments || []).map((c) => `${c.author}: ${c.body}`),
                        linked_pr: matched.linked_pr_number ? `PR #${matched.linked_pr_number}` : 'None',
                        url: matched.jira_url,
                    },
                ];
                return {
                    output: {
                        status: 'ok',
                        retryable: false,
                        message: `Found Jira ticket ${matched.issue_key}: ${matched.title}`,
                        data: {
                            count: 1,
                            stories: storiesData,
                        },
                        count: 1,
                        stories: storiesData,
                    },
                    referencedItem: {
                        type: 'jira',
                        key: matched.issue_key,
                        title: `[${matched.issue_key}] ${matched.title}`,
                        url: matched.jira_url,
                        details: `Status: ${matched.status} | Assignee: ${matched.assignee_name}`,
                    },
                };
            }
            else {
                return {
                    output: {
                        status: 'no_results',
                        retryable: false,
                        message: `No Jira ticket found matching key ${cleanKey}`,
                        data: {
                            count: 0,
                            stories: [],
                        },
                        count: 0,
                        stories: [],
                    },
                };
            }
        }
        // Filter by query and status
        let filtered = allStories;
        if (status && status.trim()) {
            const st = status.trim().toLowerCase();
            filtered = filtered.filter((s) => s.status.toLowerCase().includes(st));
        }
        if (query && query.trim()) {
            const q = query.trim().toLowerCase();
            const tokens = q.split(/\s+/).filter((t) => t.length > 1);
            filtered = filtered.filter((s) => {
                const full = `${s.issue_key} ${s.title} ${s.description || ''} ${s.assignee_name} ${(s.comments || []).map((c) => c.body).join(' ')} ${(s.acceptance_criteria || []).map((a) => a.text).join(' ')}`.toLowerCase();
                return tokens.some((t) => full.includes(t));
            });
        }
        const results = filtered.slice(0, 8).map((s) => ({
            key: s.issue_key,
            title: s.title,
            status: s.status,
            assignee: s.assignee_name,
            priority: s.priority || 'Medium',
            description_summary: (s.description || s.subtitle || '').slice(0, 300),
            acceptance_criteria: (s.acceptance_criteria || []).map((a) => a.text),
            linked_pr: s.linked_pr_number ? `PR #${s.linked_pr_number}` : 'None',
            url: s.jira_url,
        }));
        const top = filtered[0];
        const isOk = results.length > 0;
        return {
            output: {
                status: isOk ? 'ok' : 'no_results',
                retryable: false,
                message: isOk
                    ? `Found ${filtered.length} Jira stories matching query`
                    : 'No Jira stories matched the search criteria',
                data: {
                    total_matched: filtered.length,
                    returned: results.length,
                    stories: results,
                },
                total_matched: filtered.length,
                returned: results.length,
                stories: results,
            },
            referencedItem: top
                ? {
                    type: 'jira',
                    key: top.issue_key,
                    title: `[${top.issue_key}] ${top.title}`,
                    url: top.jira_url,
                    details: `Status: ${top.status} | ${results.length} stories matched`,
                }
                : undefined,
        };
    }
    async executeGetRecentCommitsAndPrs(args) {
        const { limit = 8, branch, query } = args;
        const defaultRepo = this.githubConnector.getConfig()?.defaultRepo || 'acme/checkout-service';
        const res = await this.githubConnector.getRecentCommitsAndPrs(defaultRepo, limit, branch, query);
        const topCommit = res.commits[0];
        const topPr = res.recentPrs[0];
        const referencedItem = topCommit
            ? {
                type: 'commit',
                key: topCommit.shortSha,
                title: `Commit [${topCommit.shortSha}]: ${topCommit.message.split('\n')[0]}`,
                url: topCommit.url,
                details: `Author: ${topCommit.author} | ${res.commits.length} commits inspected`,
            }
            : topPr
                ? {
                    type: 'pr',
                    key: `PR #${topPr.prNumber}`,
                    title: `PR #${topPr.prNumber}: ${topPr.title}`,
                    url: topPr.url,
                    details: `Author: ${topPr.author} | State: ${topPr.state}`,
                }
                : undefined;
        const hasData = res.commits.length > 0 || res.recentPrs.length > 0;
        const commitsPayload = res.commits.map((c) => ({
            sha: c.shortSha,
            message: c.message,
            author: c.author,
            date: c.date,
            changed_files: (c.changedFiles || []).map((f) => ({
                file: f.filename,
                status: f.status,
                diff_snippet: f.patch ? f.patch.slice(0, 300) : undefined,
            })),
        }));
        return {
            output: {
                status: hasData ? 'ok' : 'no_results',
                retryable: false,
                message: hasData
                    ? `Retrieved ${res.commits.length} commits and ${res.recentPrs.length} PRs from ${res.repoFullName}`
                    : `No commits or PRs found for repository ${res.repoFullName}`,
                data: {
                    repository: res.repoFullName,
                    branch: branch || 'main',
                    commits_count: res.commits.length,
                    prs_count: res.recentPrs.length,
                    commits: commitsPayload,
                    recent_prs: res.recentPrs,
                },
                repository: res.repoFullName,
                branch: branch || 'main',
                commits_count: res.commits.length,
                prs_count: res.recentPrs.length,
                commits: commitsPayload,
                recent_prs: res.recentPrs,
            },
            referencedItem,
        };
    }
    async executeGetStakeholderEmails(args) {
        const { query, sender, limit = 6 } = args;
        const allEmails = this.store.db.emails || [];
        let filtered = allEmails;
        if (sender && sender.trim()) {
            const snd = sender.trim().toLowerCase();
            filtered = filtered.filter((e) => e.sender.toLowerCase().includes(snd));
        }
        if (query && query.trim()) {
            const q = query.trim().toLowerCase();
            const tokens = q.split(/\s+/).filter((t) => t.length > 1);
            filtered = filtered.filter((e) => {
                const full = `${e.subject} ${e.sender} ${e.body_summary} ${e.body_full || ''} ${(e.label_names || []).join(' ')}`.toLowerCase();
                return tokens.some((t) => full.includes(t));
            });
        }
        const items = filtered.slice(0, limit).map((e) => ({
            id: e.email_id,
            subject: e.subject,
            sender: e.sender,
            recipients: e.recipients,
            date: e.timestamp,
            mailbox_labels: e.label_names || [e.mailbox],
            summary: e.body_summary,
            body_preview: (e.body_full || e.body_summary).slice(0, 400),
            url: e.url,
        }));
        const top = filtered[0];
        const hasEmails = items.length > 0;
        return {
            output: {
                status: hasEmails ? 'ok' : 'no_results',
                retryable: false,
                message: hasEmails
                    ? `Retrieved ${items.length} relevant stakeholder email threads`
                    : 'No stakeholder emails matched the criteria',
                data: {
                    total_matched: filtered.length,
                    returned: items.length,
                    emails: items,
                },
                total_matched: filtered.length,
                returned: items.length,
                emails: items,
            },
            referencedItem: top
                ? {
                    type: 'email',
                    key: `Email: ${top.subject.slice(0, 24)}...`,
                    title: top.subject,
                    url: top.url,
                    details: `From: ${top.sender} | Date: ${top.timestamp.slice(0, 10)}`,
                }
                : undefined,
        };
    }
    async executeInspectCodebase(args) {
        const { file_path, query } = args;
        const repoFiles = this.store.db.repoFiles || [];
        const sampleRepo = repoFiles[0]?.repo_full_name || 'acme/checkout-service';
        // 1. Direct file path lookup
        if (file_path && file_path.trim()) {
            const targetPath = file_path.trim().replace(/\\/g, '/');
            const found = repoFiles.find((f) => f.path === targetPath || f.path.endsWith(targetPath) || targetPath.endsWith(f.path));
            if (found) {
                return {
                    output: {
                        status: 'ok',
                        retryable: false,
                        message: `Inspected file ${found.path} (${found.size} bytes)`,
                        data: {
                            path: found.path,
                            repo: found.repo_full_name,
                            branch: found.branch,
                            size_bytes: found.size,
                            github_url: found.github_url,
                            content: found.content.slice(0, 6000),
                            total_chunks: found.chunks.length,
                        },
                        path: found.path,
                        repo: found.repo_full_name,
                        branch: found.branch,
                        size_bytes: found.size,
                        github_url: found.github_url,
                        content: found.content.slice(0, 6000),
                        total_chunks: found.chunks.length,
                    },
                    referencedItem: {
                        type: 'code_file',
                        key: found.path,
                        title: `File: ${found.path}`,
                        url: found.github_url,
                        details: `${found.size} bytes | ${found.repo_full_name} (${found.branch})`,
                    },
                };
            }
            else {
                return {
                    output: {
                        status: 'no_results',
                        retryable: false,
                        message: `File path '${targetPath}' not found in indexed repository files`,
                        data: {
                            path: targetPath,
                            files_available: repoFiles.slice(0, 10).map((f) => f.path),
                        },
                    },
                };
            }
        }
        // 2. Query for tree / structure / architecture
        const isStructure = !file_path &&
            (!query ||
                query.toLowerCase().includes('tree') ||
                query.toLowerCase().includes('structure') ||
                query.toLowerCase().includes('files') ||
                query.toLowerCase().includes('directory') ||
                query.toLowerCase().includes('architecture'));
        if (isStructure) {
            const tree = repoFiles.map((f) => ({
                path: f.path,
                size: f.size,
            }));
            return {
                output: {
                    status: repoFiles.length > 0 ? 'ok' : 'no_results',
                    retryable: false,
                    message: `Indexed ${repoFiles.length} files in repository ${sampleRepo}`,
                    data: {
                        overview: `Indexed ${repoFiles.length} files in repository ${sampleRepo}`,
                        total_files: repoFiles.length,
                        file_list: tree.slice(0, 100),
                    },
                    overview: `Indexed ${repoFiles.length} files in repository ${sampleRepo}`,
                    total_files: repoFiles.length,
                    file_list: tree.slice(0, 100),
                },
                referencedItem: {
                    type: 'repo_tree',
                    key: sampleRepo,
                    title: `Repo Tree: ${sampleRepo}`,
                    url: `https://github.com/${sampleRepo}`,
                    details: `${repoFiles.length} indexed files across repo structure`,
                },
            };
        }
        // 3. Search codebase by symbols / keywords
        const q = (query || '').toLowerCase().trim();
        const tokens = q.split(/\s+/).filter((t) => t.length > 1);
        const matches = repoFiles
            .filter((f) => {
            const full = `${f.path} ${f.content.slice(0, 3000)}`.toLowerCase();
            return tokens.some((t) => full.includes(t));
        })
            .slice(0, 5)
            .map((f) => {
            // Find best snippet
            let snippet = f.chunks[0] || f.content.slice(0, 800);
            for (const chunk of f.chunks) {
                if (tokens.some((t) => chunk.toLowerCase().includes(t))) {
                    snippet = chunk;
                    break;
                }
            }
            return {
                path: f.path,
                size: f.size,
                url: f.github_url,
                snippet: snippet.slice(0, 1200),
            };
        });
        const top = matches[0];
        const hasMatches = matches.length > 0;
        return {
            output: {
                status: hasMatches ? 'ok' : 'no_results',
                retryable: false,
                message: hasMatches
                    ? `Found ${matches.length} code files matching query "${q}"`
                    : `No files matched query "${q}"`,
                data: {
                    query: q,
                    matches_found: matches.length,
                    files: matches,
                },
                query: q,
                matches_found: matches.length,
                files: matches,
            },
            referencedItem: top
                ? {
                    type: 'code_file',
                    key: top.path,
                    title: `File: ${top.path}`,
                    url: top.url,
                    details: `Matched query "${q}" | Code inspection`,
                }
                : undefined,
        };
    }
}
