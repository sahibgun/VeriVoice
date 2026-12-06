export class GitHubConnector {
    store;
    config;
    constructor(store, config) {
        this.store = store;
        this.config = config;
    }
    isLiveConfigured() {
        return Boolean(this.config?.token);
    }
    getConfig() {
        return this.config;
    }
    setConfig(cfg) {
        this.config = {
            ...this.config,
            ...cfg,
            apiBaseUrl: cfg.apiBaseUrl?.trim() || this.config?.apiBaseUrl || 'https://api.github.com',
        };
    }
    getHeaders() {
        return {
            Authorization: `Bearer ${this.config?.token?.trim()}`,
            Accept: 'application/vnd.github.v3+json',
            'User-Agent': 'VeriVoice-Enterprise-Agent',
        };
    }
    async testConnection(repoFullName) {
        if (!this.isLiveConfigured()) {
            return {
                ok: true,
                message: 'Sandbox GitHub Mode Active (No live PAT configured).',
            };
        }
        try {
            const base = this.config?.apiBaseUrl || 'https://api.github.com';
            const userRes = await fetch(`${base}/user`, { headers: this.getHeaders() });
            if (!userRes.ok) {
                if (userRes.status === 401) {
                    return { ok: false, message: 'Invalid GitHub Personal Access Token (HTTP 401 Unauthorized).' };
                }
                return { ok: false, message: `GitHub API error: HTTP ${userRes.status} ${userRes.statusText}` };
            }
            const userJson = (await userRes.json());
            const user = {
                login: userJson.login,
                name: userJson.name || userJson.login,
                avatarUrl: userJson.avatar_url,
            };
            const targetRepo = repoFullName?.trim() || this.config?.defaultRepo?.trim();
            let repo;
            if (targetRepo) {
                const repoRes = await fetch(`${base}/repos/${targetRepo}`, { headers: this.getHeaders() });
                if (repoRes.ok) {
                    const repoJson = (await repoRes.json());
                    repo = {
                        fullName: repoJson.full_name,
                        private: repoJson.private,
                        defaultBranch: repoJson.default_branch,
                    };
                }
                else if (repoRes.status === 404) {
                    return {
                        ok: false,
                        message: `Repository "${targetRepo}" not found or token lacks access (HTTP 404).`,
                        user,
                    };
                }
                else {
                    return {
                        ok: false,
                        message: `Could not verify repository "${targetRepo}" (HTTP ${repoRes.status}).`,
                        user,
                    };
                }
            }
            return {
                ok: true,
                message: repo
                    ? `Successfully connected to GitHub as @${user.login} with access to ${repo.fullName}.`
                    : `Successfully authenticated with GitHub as @${user.login}.`,
                user,
                repo,
            };
        }
        catch (err) {
            return { ok: false, message: err.message || 'Network error reaching GitHub API.' };
        }
    }
    async listUserRepositories() {
        if (!this.isLiveConfigured()) {
            return [
                { fullName: 'acme/checkout-service', private: true, defaultBranch: 'main', description: 'Acme Checkout Service' },
                { fullName: 'acme/security-vault-core', private: true, defaultBranch: 'main', description: 'Acme Vault' },
            ];
        }
        try {
            const base = this.config?.apiBaseUrl || 'https://api.github.com';
            const res = await fetch(`${base}/user/repos?sort=pushed&per_page=50&affiliation=owner,collaborator,organization_member`, {
                headers: this.getHeaders(),
            });
            if (!res.ok)
                return [];
            const list = (await res.json());
            return list.map((r) => ({
                fullName: r.full_name,
                private: r.private,
                defaultBranch: r.default_branch,
                description: r.description || undefined,
            }));
        }
        catch {
            return [];
        }
    }
    async syncPullRequests(repoFullName) {
        const targetRepo = repoFullName.trim();
        if (!targetRepo) {
            throw new Error('Repository name (owner/repo) is required for sync.');
        }
        if (!this.isLiveConfigured()) {
            const sandboxPrs = this.store.db.prs.filter((p) => p.repo_full_name === targetRepo);
            return {
                ok: true,
                syncedCount: sandboxPrs.length,
                linkedCount: sandboxPrs.length,
                repoFullName: targetRepo,
                prs: sandboxPrs,
            };
        }
        const base = this.config?.apiBaseUrl || 'https://api.github.com';
        const pullsRes = await fetch(`${base}/repos/${targetRepo}/pulls?state=all&per_page=30&sort=updated&direction=desc`, {
            headers: this.getHeaders(),
        });
        if (!pullsRes.ok) {
            throw new Error(`Failed to fetch pull requests for ${targetRepo}: HTTP ${pullsRes.status} ${pullsRes.statusText}`);
        }
        const rawPulls = (await pullsRes.json());
        const syncedPrs = [];
        let linkedCount = 0;
        for (const raw of rawPulls) {
            const prNumber = raw.number;
            let changedFiles = [];
            try {
                const filesRes = await fetch(`${base}/repos/${targetRepo}/pulls/${prNumber}/files?per_page=100`, {
                    headers: this.getHeaders(),
                });
                if (filesRes.ok) {
                    const filesJson = (await filesRes.json());
                    changedFiles = filesJson.map((f) => {
                        const isGenerated = f.filename.endsWith('.lock') ||
                            f.filename.endsWith('.min.js') ||
                            f.filename.endsWith('.pb.go') ||
                            f.filename.endsWith('_pb.d.ts') ||
                            f.filename.includes('generated/') ||
                            f.filename.includes('dist/');
                        return {
                            filename: f.filename,
                            is_generated: isGenerated,
                            patch: f.patch || (isGenerated ? '// GENERATED/BINARY FILE' : ''),
                        };
                    });
                }
            }
            catch {
                // Fallback with empty files if error
            }
            // Fetch review comments
            let reviewComments = [];
            try {
                const commentsRes = await fetch(`${base}/repos/${targetRepo}/pulls/${prNumber}/comments?per_page=20`, {
                    headers: this.getHeaders(),
                });
                if (commentsRes.ok) {
                    const commentsJson = (await commentsRes.json());
                    reviewComments = commentsJson.map((c) => ({
                        id: String(c.id),
                        author: c.user?.login || 'unknown',
                        body: c.body || '',
                        path: c.path || '',
                        line: c.line || c.original_line || 0,
                        created_at: c.created_at,
                    }));
                }
            }
            catch {
                // Keep empty comments
            }
            const prRecord = {
                pr_number: prNumber,
                repo_full_name: targetRepo,
                title: raw.title || `PR #${prNumber}`,
                branch_name: raw.head?.ref || `branch-${prNumber}`,
                author: raw.user?.login || 'unknown',
                merged: Boolean(raw.merged_at),
                ci_status: raw.state === 'closed' ? (raw.merged_at ? 'passed' : 'failed') : 'passed',
                unresolved_comments: reviewComments.length,
                review_comments: reviewComments,
                changed_files: changedFiles,
                pr_url: raw.html_url || `https://github.com/${targetRepo}/pull/${prNumber}`,
                updated_at: raw.updated_at || new Date().toISOString(),
            };
            syncedPrs.push(prRecord);
            // Auto-match with stories in store.db.stories
            // Look for project key pattern or exact issue key in title, branch name, or body
            for (const story of this.store.db.stories) {
                const issueKey = story.issue_key.toUpperCase();
                const fullHaystack = `${prRecord.title} ${prRecord.branch_name} ${raw.body || ''}`.toUpperCase();
                if (fullHaystack.includes(issueKey)) {
                    story.linked_pr_number = prRecord.pr_number;
                    story.repo_full_name = targetRepo;
                    linkedCount++;
                }
            }
        }
        // Upsert into store.db.prs (replace existing PRs for this repo or append)
        const otherPrs = this.store.db.prs.filter((p) => p.repo_full_name !== targetRepo);
        this.store.db.prs = [...otherPrs, ...syncedPrs];
        // Update connector status
        const ghConn = this.store.db.connectors.find((c) => c.id === 'github');
        if (ghConn) {
            ghConn.status = 'Connected';
            ghConn.last_sync_at = new Date().toISOString();
            ghConn.indexed_count = syncedPrs.length;
            ghConn.config = {
                ...ghConn.config,
                repo_full_name: targetRepo,
                has_token: true,
            };
        }
        this.store.save();
        return {
            ok: true,
            syncedCount: syncedPrs.length,
            linkedCount,
            repoFullName: targetRepo,
            prs: syncedPrs,
        };
    }
    async getPullRequest(repoFullName, prNumber) {
        if (this.isLiveConfigured()) {
            try {
                const base = this.config?.apiBaseUrl || 'https://api.github.com';
                const headers = this.getHeaders();
                const prRes = await fetch(`${base}/repos/${repoFullName}/pulls/${prNumber}`, { headers });
                if (prRes.ok) {
                    const prJson = (await prRes.json());
                    const filesRes = await fetch(`${base}/repos/${repoFullName}/pulls/${prNumber}/files?per_page=100`, { headers });
                    const files = filesRes.ok ? (await filesRes.json()) : [];
                    const diffLines = [];
                    const skippedFiles = [];
                    let truncatedFilesCount = 0;
                    for (const f of files) {
                        if (f.filename.endsWith('.lock') || f.filename.endsWith('.min.js') || (f.patch && f.patch.length > 5000)) {
                            skippedFiles.push(f.filename);
                            truncatedFilesCount++;
                        }
                        else if (f.patch) {
                            diffLines.push(`--- ${f.filename}\n+++ ${f.filename}\n${f.patch}`);
                        }
                    }
                    return {
                        prNumber,
                        title: prJson.title || '',
                        author: prJson.user?.login || 'unknown',
                        state: prJson.state,
                        changedFilesCount: files.length,
                        diffSnippet: diffLines.join('\n\n').slice(0, 24000),
                        truncatedFilesCount,
                        skippedFiles,
                        comments: [],
                    };
                }
            }
            catch {
                // Fallback to local store below
            }
        }
        const pr = this.store.db.prs.find((p) => p.repo_full_name === repoFullName && p.pr_number === prNumber);
        if (!pr)
            return null;
        const diffSnippet = pr.changed_files
            .filter((f) => !f.is_generated)
            .map((f) => `--- ${f.filename}\n+++ ${f.filename}\n${f.patch}`)
            .join('\n\n');
        const skipped = pr.changed_files.filter((f) => f.is_generated).map((f) => f.filename);
        return {
            prNumber: pr.pr_number,
            title: pr.title,
            author: pr.author,
            state: pr.merged ? 'merged' : 'open',
            changedFilesCount: pr.changed_files.length,
            diffSnippet,
            truncatedFilesCount: skipped.length,
            skippedFiles: skipped,
            comments: pr.review_comments.map((c) => ({
                author: c.author,
                body: c.body,
                createdAt: pr.updated_at,
            })),
        };
    }
    async searchPrsForIssue(repoFullName, issueKey) {
        if (this.isLiveConfigured()) {
            try {
                const base = this.config?.apiBaseUrl || 'https://api.github.com';
                const headers = this.getHeaders();
                const query = encodeURIComponent(`repo:${repoFullName} ${issueKey} type:pr`);
                const res = await fetch(`${base}/search/issues?q=${query}`, { headers });
                if (res.ok) {
                    const json = (await res.json());
                    return (json.items || []).map((item) => ({
                        prNumber: item.number,
                        title: item.title,
                        webUrl: item.html_url,
                    }));
                }
            }
            catch {
                // Fallback to local store below
            }
        }
        const unlinked = this.store.db.prs.filter((p) => p.repo_full_name === repoFullName &&
            (p.title.includes(issueKey) || p.branch_name.includes(issueKey)));
        return unlinked.map((p) => ({
            prNumber: p.pr_number,
            title: p.title,
            webUrl: `https://github.com/${p.repo_full_name}/pull/${p.pr_number}`,
        }));
    }
}
