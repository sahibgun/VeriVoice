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
    // --- Repository Files Sync (Git Trees API + Smart Filtering + SHA Diff) ---
    static isIgnoredPath(filePath) {
        const normalized = filePath.replace(/\\/g, '/');
        const segments = normalized.split('/');
        // 1. Ignore directories
        const ignoredDirs = new Set([
            'node_modules',
            '.git',
            'build',
            'dist',
            '.dart_tool',
            '.next',
            'vendor',
            'coverage',
            '__pycache__',
            '.venv',
            'venv',
            '.gradle',
            '.idea',
            '.vscode',
        ]);
        for (const part of segments.slice(0, -1)) {
            if (ignoredDirs.has(part.toLowerCase()))
                return true;
        }
        const filename = segments[segments.length - 1].toLowerCase();
        // 2. Ignore lockfiles & minified bundles
        const ignoredFiles = new Set([
            'package-lock.json',
            'yarn.lock',
            'pnpm-lock.yaml',
            'pubspec.lock',
            'composer.lock',
            'gemfile.lock',
            'cargo.lock',
            'poetry.lock',
        ]);
        if (ignoredFiles.has(filename))
            return true;
        if (filename.endsWith('.min.js') ||
            filename.endsWith('.min.css') ||
            filename.endsWith('.map') ||
            filename.endsWith('.bundle.js')) {
            return true;
        }
        // 3. Ignore binary assets & media
        const binaryExts = [
            '.png', '.jpg', '.jpeg', '.gif', '.svg', '.ico', '.webp', '.bmp', '.tiff',
            '.mp4', '.mp3', '.wav', '.ogg', '.mov', '.avi',
            '.woff', '.woff2', '.ttf', '.eot', '.otf',
            '.zip', '.tar', '.gz', '.tgz', '.rar', '.7z',
            '.pdf', '.exe', '.dll', '.so', '.dylib', '.bin', '.iso', '.dmg',
            '.jar', '.war', '.class', '.pyc',
        ];
        for (const ext of binaryExts) {
            if (filename.endsWith(ext))
                return true;
        }
        return false;
    }
    static chunkFileContent(filePath, content, chunkSize = 1800, overlap = 200) {
        if (!content || !content.trim())
            return [];
        if (content.length <= chunkSize) {
            return [`File: ${filePath}\n\n${content}`];
        }
        const chunks = [];
        const lines = content.split('\n');
        let currentChunk = `File: ${filePath}\n\n`;
        for (const line of lines) {
            if (currentChunk.length + line.length + 1 > chunkSize) {
                chunks.push(currentChunk.trim());
                // Start next chunk with file header and overlap if possible
                const overlapText = currentChunk.slice(-overlap);
                currentChunk = `File: ${filePath} (continued)\n...${overlapText}\n${line}\n`;
            }
            else {
                currentChunk += line + '\n';
            }
        }
        if (currentChunk.trim().length > 0) {
            chunks.push(currentChunk.trim());
        }
        return chunks;
    }
    async syncRepositoryFiles(repoFullName, options) {
        const targetRepo = repoFullName.trim();
        if (!targetRepo) {
            throw new Error('Repository name is required for repo file sync.');
        }
        if (!this.isLiveConfigured()) {
            // Sandbox fallback
            const existing = (this.store.db.repoFiles || []).filter((f) => f.repo_full_name === targetRepo);
            return {
                ok: true,
                syncedCount: existing.length,
                skippedCount: 0,
                deletedCount: 0,
                branch: 'main',
                repoFullName: targetRepo,
                message: 'Sandbox mode active. Preserved existing cached repo files.',
            };
        }
        const base = this.config?.apiBaseUrl || 'https://api.github.com';
        const headers = this.getHeaders();
        // 1. Determine branch (user-specified -> config default -> repo default_branch -> 'main')
        let resolvedBranch = options?.branch?.trim() || this.config?.defaultBranch?.trim();
        if (!resolvedBranch) {
            try {
                const repoRes = await fetch(`${base}/repos/${targetRepo}`, { headers });
                if (repoRes.ok) {
                    const repoData = (await repoRes.json());
                    resolvedBranch = repoData.default_branch || 'main';
                }
                else {
                    resolvedBranch = 'main';
                }
            }
            catch {
                resolvedBranch = 'main';
            }
        }
        const branch = resolvedBranch || 'main';
        // 2. Fetch full repository tree recursively in one call
        const treeRes = await fetch(`${base}/repos/${targetRepo}/git/trees/${encodeURIComponent(branch)}?recursive=1`, {
            headers,
        });
        if (!treeRes.ok) {
            throw new Error(`Failed to fetch Git tree for ${targetRepo}@${branch}: HTTP ${treeRes.status} ${treeRes.statusText}`);
        }
        const treeJson = (await treeRes.json());
        if (!Array.isArray(treeJson.tree)) {
            throw new Error(`Invalid Git tree response for ${targetRepo}@${branch}`);
        }
        // 3. Smart file filtering & Size guardrails (max 200 KB = 204,800 bytes)
        const validBlobs = treeJson.tree.filter((entry) => {
            if (entry.type !== 'blob')
                return false;
            if (typeof entry.size === 'number' && entry.size > 204800)
                return false;
            if (GitHubConnector.isIgnoredPath(entry.path))
                return false;
            return true;
        });
        // Limit maximum files to index per sync to prevent rate limit exhaustion (default 150)
        const maxFiles = options?.maxFiles || 150;
        const filesToConsider = validBlobs.slice(0, maxFiles);
        // 4. SHA-based differential sync
        if (!this.store.db.repoFiles) {
            this.store.db.repoFiles = [];
        }
        const existingFiles = this.store.db.repoFiles.filter((f) => f.repo_full_name === targetRepo);
        const existingMap = new Map();
        for (const f of existingFiles) {
            existingMap.set(f.path, f);
        }
        const incomingPaths = new Set(filesToConsider.map((f) => f.path));
        // Files deleted from the repo
        const deletedPaths = [];
        for (const existingPath of existingMap.keys()) {
            if (!incomingPaths.has(existingPath)) {
                deletedPaths.push(existingPath);
            }
        }
        // Identify files that need content download (new or changed SHA)
        const filesToFetch = [];
        let skippedCount = 0;
        for (const entry of filesToConsider) {
            const stored = existingMap.get(entry.path);
            if (stored && stored.sha === entry.sha && stored.content) {
                skippedCount++;
            }
            else {
                filesToFetch.push(entry);
            }
        }
        // 5. Download content with concurrency pool (max 5 parallel requests)
        const concurrency = 5;
        const fetchedRecords = [];
        const nowIso = new Date().toISOString();
        for (let i = 0; i < filesToFetch.length; i += concurrency) {
            const batch = filesToFetch.slice(i, i + concurrency);
            const batchResults = await Promise.all(batch.map(async (entry) => {
                try {
                    // Fetch blob by SHA
                    const blobRes = await fetch(`${base}/repos/${targetRepo}/git/blobs/${entry.sha}`, {
                        headers,
                    });
                    if (!blobRes.ok) {
                        console.warn(`[GitHubConnector] Blob fetch failed for ${entry.path}: HTTP ${blobRes.status}`);
                        return null;
                    }
                    const blobData = (await blobRes.json());
                    let textContent = '';
                    if (blobData.encoding === 'base64') {
                        try {
                            textContent = Buffer.from(blobData.content.replace(/\n/g, ''), 'base64').toString('utf-8');
                        }
                        catch {
                            textContent = '';
                        }
                    }
                    else {
                        textContent = blobData.content || '';
                    }
                    // Chunk content
                    const chunks = GitHubConnector.chunkFileContent(entry.path, textContent);
                    const githubUrl = `https://github.com/${targetRepo}/blob/${branch}/${entry.path}`;
                    const record = {
                        repo_full_name: targetRepo,
                        branch,
                        path: entry.path,
                        sha: entry.sha,
                        size: blobData.size || entry.size || textContent.length,
                        content: textContent,
                        chunks,
                        github_url: githubUrl,
                        updated_at: nowIso,
                    };
                    return record;
                }
                catch (fetchErr) {
                    console.error(`[GitHubConnector] Error processing ${entry.path}:`, fetchErr.message);
                    return null;
                }
            }));
            for (const rec of batchResults) {
                if (rec)
                    fetchedRecords.push(rec);
            }
        }
        // 6. Update database store (preserve unchanged, add fetched, purge deleted)
        const updatedFileList = [];
        // Keep unchanged existing records that were not deleted
        for (const existing of existingFiles) {
            if (!deletedPaths.includes(existing.path) && !fetchedRecords.some((f) => f.path === existing.path)) {
                updatedFileList.push(existing);
            }
        }
        // Add freshly fetched / updated records
        updatedFileList.push(...fetchedRecords);
        // Replace repo files in store
        this.store.db.repoFiles = [
            ...this.store.db.repoFiles.filter((f) => f.repo_full_name !== targetRepo),
            ...updatedFileList,
        ];
        // Update connector status
        const ghConn = this.store.db.connectors.find((c) => c.id === 'github');
        const prCount = this.store.db.prs.filter((p) => p.repo_full_name === targetRepo).length;
        const fileCount = updatedFileList.length;
        if (ghConn) {
            ghConn.status = 'Synced';
            ghConn.last_sync_at = nowIso;
            ghConn.indexed_count = prCount + fileCount;
            if (!ghConn.config)
                ghConn.config = {};
            ghConn.config.repo_full_name = targetRepo;
            ghConn.config.indexed_prs_count = prCount;
            ghConn.config.indexed_files_count = fileCount;
            ghConn.config.selected_branch = branch;
        }
        this.store.save();
        return {
            ok: true,
            syncedCount: fetchedRecords.length,
            skippedCount,
            deletedCount: deletedPaths.length,
            branch,
            repoFullName: targetRepo,
            message: `Indexed ${fetchedRecords.length} new/updated files (${skippedCount} unchanged, ${deletedPaths.length} deleted). Total indexed files: ${fileCount}.`,
        };
    }
}
