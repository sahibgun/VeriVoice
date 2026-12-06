export class KnowledgeBaseService {
    store;
    sessionMemories = new Map();
    constructor(store) {
        this.store = store;
    }
    /**
     * Normalizes spoken references like "proj one", "project 1", "proj 412" -> "PROJ-1", "PROJ-412"
     */
    normalizeQuery(text) {
        let normalized = text;
        const detectedKeys = [];
        // Pattern 1: e.g. "proj one", "proj two", "proj three"
        const numberWords = {
            one: '1',
            two: '2',
            three: '3',
            four: '4',
            five: '5',
            six: '6',
            seven: '7',
            eight: '8',
            nine: '9',
            ten: '10',
        };
        for (const [word, digit] of Object.entries(numberWords)) {
            const reg = new RegExp(`\\b([a-zA-Z]{2,8})\\s+${word}\\b`, 'gi');
            normalized = normalized.replace(reg, (_m, prefix) => `${prefix.toUpperCase()}-${digit}`);
        }
        // Pattern 2: e.g. "project 12" or "proj 12" -> "PROJ-12"
        normalized = normalized.replace(/\bproject\s+(\d+)\b/gi, (_m, num) => {
            const defaultProj = this.store.db.stories[0]?.project_key || 'PROJ';
            return `${defaultProj}-${num}`;
        });
        normalized = normalized.replace(/\b([a-zA-Z]{2,8})\s+(\d+)\b/gi, (_m, prefix, num) => {
            return `${prefix.toUpperCase()}-${num}`;
        });
        // Extract any standard key patterns e.g. PROJ-123
        const keyMatches = normalized.match(/\b[A-Z]{2,8}-\d+\b/gi);
        if (keyMatches) {
            for (const k of keyMatches) {
                const upper = k.toUpperCase();
                if (!detectedKeys.includes(upper)) {
                    detectedKeys.push(upper);
                }
            }
        }
        return { normalized, detectedKeys };
    }
    /**
     * Retrieves conversation history for this session (up to last 10 turns)
     */
    getSessionHistory(sessionId) {
        return this.sessionMemories.get(sessionId) || [];
    }
    /**
     * Adds a turn to session memory, pruning to max 10 turns
     */
    recordTurn(sessionId, turn) {
        const list = this.sessionMemories.get(sessionId) || [];
        list.push(turn);
        if (list.length > 10) {
            list.splice(0, list.length - 10);
        }
        this.sessionMemories.set(sessionId, list);
    }
    /**
     * Resolves the primary topic or ticket from recent conversation memory
     */
    getLatestReferencedKey(sessionId) {
        const history = this.getSessionHistory(sessionId);
        for (let i = history.length - 1; i >= 0; i--) {
            const keys = history[i].referencedKeys;
            if (keys && keys.length > 0) {
                return keys[0];
            }
        }
        return undefined;
    }
    /**
     * Searches the entire unified knowledge base (Jira, GitHub PRs, Notes, Emails)
     */
    searchKB(user, query, opts) {
        const includeGithub = opts?.includeGithub !== false;
        const limit = opts?.limit || 8;
        const records = [];
        const lowerQuery = query.toLowerCase();
        const queryTokens = lowerQuery
            .split(/\s+/)
            .map((t) => t.trim().replace(/[^a-z0-9-]/g, ''))
            .filter((t) => t.length > 1);
        // 1. Index and score Jira Stories
        for (const s of this.store.db.stories) {
            const commentsText = (s.comments || []).map((c) => `${c.author}: ${c.body}`).join('\n');
            const acText = (s.acceptance_criteria || []).map((a) => a.text).join('\n');
            const fullText = `${s.issue_key} ${s.title} ${s.subtitle} ${s.description || ''} ${s.status} ${s.assignee_name} ${s.priority || ''} ${commentsText} ${acText}`;
            let score = 0;
            if (opts?.explicitKeys?.includes(s.issue_key.toUpperCase())) {
                score += 100;
            }
            if (lowerQuery.includes(s.issue_key.toLowerCase())) {
                score += 50;
            }
            for (const tok of queryTokens) {
                if (fullText.toLowerCase().includes(tok))
                    score += 5;
            }
            if (score > 0) {
                records.push({
                    id: `jira-${s.issue_key}`,
                    sourceType: 'jira',
                    key: s.issue_key,
                    title: `[${s.issue_key}] ${s.title}`,
                    summary: `Status: ${s.status} | Assignee: ${s.assignee_name} | Priority: ${s.priority || 'Medium'}`,
                    content: `Issue Key: ${s.issue_key}\nSummary: ${s.title}\nStatus: ${s.status}\nAssignee: ${s.assignee_name} (${s.assignee_role})\nPriority: ${s.priority || 'Medium'}\nType: ${s.issue_type || 'Story'}\nDescription: ${s.description || s.subtitle}\nAcceptance Criteria:\n${acText || 'None'}\nRecent Comments:\n${commentsText || 'No comments'}\nJira URL: ${s.jira_url}`,
                    url: s.jira_url,
                    updatedAt: s.updated_at,
                    metadata: {
                        score,
                        status: s.status,
                        assignee: s.assignee_name,
                        comments: s.comments || [],
                        linkedPrNumber: s.linked_pr_number,
                    },
                });
            }
        }
        // 2. Index and score GitHub PRs (only if not restricted by negative constraints)
        if (includeGithub) {
            for (const pr of this.store.db.prs) {
                const commentsText = (pr.review_comments || []).map((c) => `${c.author}: ${c.body}`).join('\n');
                const filesText = (pr.changed_files || []).map((f) => f.filename).join(' ');
                const fullText = `PR #${pr.pr_number} ${pr.title} ${pr.branch_name} ${pr.author} ${pr.repo_full_name} ${filesText} ${commentsText}`;
                let score = 0;
                if (opts?.explicitKeys?.some((k) => fullText.toUpperCase().includes(k))) {
                    score += 30;
                }
                for (const tok of queryTokens) {
                    if (fullText.toLowerCase().includes(tok))
                        score += 4;
                }
                if (score > 0) {
                    records.push({
                        id: `github-pr-${pr.pr_number}`,
                        sourceType: 'github',
                        key: `PR #${pr.pr_number}`,
                        title: `GitHub PR #${pr.pr_number}: ${pr.title}`,
                        summary: `Repo: ${pr.repo_full_name} | Branch: ${pr.branch_name} | State: ${pr.merged ? 'Merged' : 'Open'} | Author: ${pr.author}`,
                        content: `PR Number: #${pr.pr_number}\nRepository: ${pr.repo_full_name}\nTitle: ${pr.title}\nBranch: ${pr.branch_name}\nAuthor: ${pr.author}\nStatus: ${pr.merged ? 'Merged' : 'Open'}\nCI Status: ${pr.ci_status}\nFiles (${pr.changed_files.length}): ${filesText.slice(0, 300)}\nReview Comments:\n${commentsText || 'None'}\nURL: ${pr.pr_url}`,
                        url: pr.pr_url,
                        updatedAt: pr.updated_at,
                        metadata: { score, repo: pr.repo_full_name, prNumber: pr.pr_number },
                    });
                }
            }
            // 2b. Index and score Synced GitHub Repository Source Files & Architecture
            const repoFiles = this.store.db.repoFiles || [];
            if (repoFiles.length > 0) {
                // Check if query is asking for repository structure / file tree / architecture
                const isStructureQuery = lowerQuery.includes('file tree') ||
                    lowerQuery.includes('repo structure') ||
                    lowerQuery.includes('codebase structure') ||
                    lowerQuery.includes('directory structure') ||
                    lowerQuery.includes('project files') ||
                    lowerQuery.includes('list of files') ||
                    lowerQuery.includes('architecture');
                if (isStructureQuery) {
                    const fileTreeList = repoFiles.map((f) => `- ${f.path} (${f.size} bytes)`).join('\n');
                    const sampleRepo = repoFiles[0]?.repo_full_name || 'Repository';
                    const sampleBranch = repoFiles[0]?.branch || 'main';
                    records.push({
                        id: 'github-repo-structure',
                        sourceType: 'github_file',
                        key: 'Repository Structure',
                        title: `Repository Structure: ${sampleRepo} (${sampleBranch})`,
                        summary: `Total indexed files: ${repoFiles.length} in ${sampleRepo}`,
                        content: `Repository Structure Overview (${sampleRepo} @ ${sampleBranch}):\nTotal Files Indexed: ${repoFiles.length}\n\nFile Tree:\n${fileTreeList.slice(0, 8000)}`,
                        url: `https://github.com/${sampleRepo}/tree/${sampleBranch}`,
                        updatedAt: repoFiles[0]?.updated_at || new Date().toISOString(),
                        metadata: { score: 95, repo: sampleRepo, branch: sampleBranch, totalFiles: repoFiles.length },
                    });
                }
                for (const file of repoFiles) {
                    const pathSegments = file.path.toLowerCase().split(/[/.]/);
                    const fullText = `${file.path} ${file.repo_full_name} ${file.branch} ${file.content.slice(0, 2000)}`;
                    let score = 0;
                    // Direct file path match
                    if (lowerQuery.includes(file.path.toLowerCase())) {
                        score += 80;
                    }
                    for (const seg of pathSegments) {
                        if (seg.length > 2 && lowerQuery.includes(seg)) {
                            score += 15;
                        }
                    }
                    for (const tok of queryTokens) {
                        if (file.path.toLowerCase().includes(tok))
                            score += 10;
                        if (file.content.toLowerCase().includes(tok))
                            score += 3;
                    }
                    if (score > 0) {
                        // Find most relevant chunk or default to top
                        let bestChunk = file.chunks[0] || file.content.slice(0, 1500);
                        for (const ch of file.chunks) {
                            if (queryTokens.some((tok) => ch.toLowerCase().includes(tok))) {
                                bestChunk = ch;
                                break;
                            }
                        }
                        records.push({
                            id: `github-file-${file.path}`,
                            sourceType: 'github_file',
                            key: file.path,
                            title: `File: ${file.path}`,
                            summary: `Repo: ${file.repo_full_name} | Branch: ${file.branch} | Size: ${file.size} bytes`,
                            content: `Repository File: ${file.path}\nRepository: ${file.repo_full_name} (${file.branch})\nURL: ${file.github_url}\n\n${bestChunk}`,
                            url: file.github_url,
                            updatedAt: file.updated_at,
                            metadata: {
                                score,
                                repo: file.repo_full_name,
                                branch: file.branch,
                                path: file.path,
                                sha: file.sha,
                                size: file.size,
                            },
                        });
                    }
                }
            }
        }
        // 3. Index and score Project Emails & Notes (including label-synced Gmail)
        for (const email of this.store.db.emails) {
            const labelText = (email.label_names || []).join(' ');
            const fullText = `${email.subject} ${email.sender} ${email.mailbox} ${labelText} ${email.body_summary} ${email.body_full || ''} ${email.project_key}`;
            let score = 0;
            if (opts?.explicitKeys?.some((k) => fullText.toUpperCase().includes(k))) {
                score += 25;
            }
            for (const tok of queryTokens) {
                if (fullText.toLowerCase().includes(tok))
                    score += 4;
            }
            if (score > 0) {
                records.push({
                    id: `email-${email.email_id}`,
                    sourceType: 'email',
                    key: email.thread_id ? `Thread ${email.thread_id.slice(0, 8)}` : `Email ${email.email_id.slice(0, 8)}`,
                    title: `Email: ${email.subject}`,
                    summary: `Mailbox/Labels: ${email.mailbox} ${labelText ? `[${labelText}]` : ''} | From: ${email.sender} | Date: ${email.timestamp}`,
                    content: `Subject: ${email.subject}\nFrom: ${email.sender}\nTo: ${email.recipients.join(', ')}\nMailbox/Labels: ${email.mailbox} ${labelText ? `(${labelText})` : ''}\nDate: ${email.timestamp}\nProject Key: ${email.project_key}\nSummary: ${email.body_summary}\nBody:\n${email.body_full || email.body_summary}\nGmail URL: ${email.url}`,
                    url: email.url,
                    updatedAt: email.timestamp,
                    metadata: {
                        score,
                        threadId: email.thread_id,
                        labelNames: email.label_names || [email.mailbox],
                        sender: email.sender,
                    },
                });
            }
        }
        // Sort by score descending and take limit
        records.sort((a, b) => (b.metadata.score || 0) - (a.metadata.score || 0));
        return records.slice(0, limit);
    }
}
