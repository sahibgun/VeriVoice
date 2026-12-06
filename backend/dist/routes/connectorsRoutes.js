import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import { JiraConnector } from '../connectors/jiraConnector.js';
import { GitHubConnector } from '../connectors/githubConnector.js';
export function createConnectorsRouter(store, sessionManager, jiraConnector, githubConnector, analytics) {
    const router = Router();
    const auth = requireAuth(sessionManager);
    // GET /api/connectors - list connectors and their current status
    router.get('/', auth, (_req, res) => {
        res.json({ connectors: store.db.connectors });
    });
    // POST /api/connectors/jira/test - test Jira credentials without saving
    router.post('/jira/test', auth, async (req, res) => {
        try {
            const { host, email, apiToken } = req.body;
            const testConfig = {
                host: host?.trim() || jiraConnector.getConfig()?.host,
                email: email?.trim() || jiraConnector.getConfig()?.email,
                apiToken: apiToken?.trim() || jiraConnector.getConfig()?.apiToken,
            };
            const testInstance = new JiraConnector(store, testConfig);
            const result = await testInstance.testConnection();
            res.json(result);
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message || 'Error testing Jira connection' });
        }
    });
    // POST /api/connectors/jira/configure - configure and save Jira credentials
    router.post('/jira/configure', auth, async (req, res) => {
        try {
            const { host, email, apiToken, projectKey } = req.body;
            if (!host || !email || !apiToken) {
                res.status(400).json({ error: 'host, email, and apiToken are required.' });
                return;
            }
            jiraConnector.setConfig({
                host: host.trim(),
                email: email.trim(),
                apiToken: apiToken.trim(),
                projectKey: projectKey?.trim() || 'PROJ',
            });
            // Test before finalizing
            const testResult = await jiraConnector.testConnection();
            if (!testResult.ok) {
                res.status(400).json({
                    error: 'JIRA_AUTH_FAILED',
                    message: testResult.message,
                });
                return;
            }
            // Persist credentials securely on backend so they survive restarts
            store.saveSecrets({
                jira: {
                    host: host.trim(),
                    email: email.trim(),
                    apiToken: apiToken.trim(),
                    projectKey: (projectKey || 'PROJ').toUpperCase().trim(),
                },
            });
            const connector = store.db.connectors.find((c) => c.id === 'jira');
            if (connector) {
                connector.status = 'Connected';
                connector.last_sync_at = new Date().toISOString();
                connector.config = {
                    host: host.trim(),
                    email: email.trim(),
                    project_key: (projectKey || 'PROJ').toUpperCase().trim(),
                    has_token: true,
                };
            }
            store.save();
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'AdminChange',
                summary: `Configured Jira Cloud connector for host ${host.trim()} (${testResult.user?.displayName || email})`,
                sourcesAccessed: ['jira'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: testResult.message,
                connector,
                user: testResult.user,
            });
        }
        catch (err) {
            res.status(500).json({ error: 'CONFIG_FAILED', message: err.message || 'Error configuring Jira' });
        }
    });
    // POST /api/connectors/jira/sync - sync active sprint and issues from Jira
    router.post('/jira/sync', auth, async (req, res) => {
        try {
            const { projectKey } = req.body;
            const syncResult = await jiraConnector.syncSprintAndIssues(projectKey);
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'Query',
                summary: `Synced ${syncResult.syncedStoriesCount} stories from Jira project ${syncResult.projectKey}`,
                sourcesAccessed: ['jira'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: `Synced ${syncResult.syncedStoriesCount} stories from Jira project ${syncResult.projectKey}.`,
                sprint: syncResult.sprint,
                syncedStoriesCount: syncResult.syncedStoriesCount,
                sprints: store.db.sprints,
                stories: store.db.stories.filter((s) => s.project_key === syncResult.projectKey),
                connector: store.db.connectors.find((c) => c.id === 'jira'),
            });
        }
        catch (err) {
            res.status(500).json({ error: 'SYNC_FAILED', message: err.message || 'Error syncing Jira project' });
        }
    });
    // POST /api/connectors/jira/disconnect - disconnect Jira
    router.post('/jira/disconnect', auth, (req, res) => {
        const connector = store.db.connectors.find((c) => c.id === 'jira');
        if (connector) {
            connector.status = 'Disconnected';
            connector.indexed_count = 0;
            delete connector.config;
        }
        jiraConnector.setConfig({ host: '', email: '', apiToken: '', projectKey: '' });
        store.save();
        store.saveSecrets({
            jira: {
                host: '',
                email: '',
                apiToken: '',
                projectKey: '',
            },
        });
        analytics.recordAuditLog({
            user: req.currentUser,
            category: 'AdminChange',
            summary: 'Disconnected Jira connector',
            sourcesAccessed: ['jira'],
            rbacStatus: 'Allowed',
            tokenCostEstimate: 0,
        });
        res.json({ ok: true, connector });
    });
    // POST /api/connectors/github/test - test GitHub token and optional repo without saving
    router.post('/github/test', auth, async (req, res) => {
        try {
            const { token, repoFullName } = req.body;
            const testInstance = new GitHubConnector(store, {
                token: token?.trim() || githubConnector.getConfig()?.token,
                defaultRepo: repoFullName?.trim() || githubConnector.getConfig()?.defaultRepo,
            });
            const result = await testInstance.testConnection(repoFullName);
            res.json(result);
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message || 'Error testing GitHub connection' });
        }
    });
    // GET /api/connectors/github/repos - list user accessible repositories
    router.get('/github/repos', auth, async (_req, res) => {
        try {
            const repos = await githubConnector.listUserRepositories();
            res.json({ repos });
        }
        catch (err) {
            res.status(500).json({ error: 'LIST_REPOS_FAILED', message: err.message });
        }
    });
    // POST /api/connectors/github/configure - configure and save GitHub token and target repo
    router.post('/github/configure', auth, async (req, res) => {
        try {
            const { token, repoFullName } = req.body;
            if (!token) {
                res.status(400).json({ error: 'Personal Access Token is required.' });
                return;
            }
            githubConnector.setConfig({
                token: token.trim(),
                defaultRepo: repoFullName?.trim(),
            });
            // Test before finalizing
            const testResult = await githubConnector.testConnection(repoFullName);
            if (!testResult.ok) {
                res.status(400).json({
                    error: 'GITHUB_AUTH_FAILED',
                    message: testResult.message,
                });
                return;
            }
            const connector = store.db.connectors.find((c) => c.id === 'github');
            if (connector) {
                connector.status = 'Connected';
                connector.last_sync_at = new Date().toISOString();
                connector.config = {
                    repo_full_name: repoFullName?.trim() || connector.config?.repo_full_name,
                    has_token: true,
                    user_login: testResult.user?.login,
                };
            }
            store.save();
            store.saveSecrets({
                github: {
                    token: token.trim(),
                    defaultRepo: repoFullName?.trim(),
                },
            });
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'AdminChange',
                summary: `Configured GitHub connector (@${testResult.user?.login || 'user'}) for repo ${repoFullName || 'all'}`,
                sourcesAccessed: ['github'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: testResult.message,
                connector,
                user: testResult.user,
                repo: testResult.repo,
            });
        }
        catch (err) {
            res.status(500).json({ error: 'CONFIG_FAILED', message: err.message || 'Error configuring GitHub' });
        }
    });
    // POST /api/connectors/github/sync - sync pull requests and diffs from repository
    router.post('/github/sync', auth, async (req, res) => {
        try {
            const { repoFullName } = req.body;
            const targetRepo = repoFullName?.trim() || githubConnector.getConfig()?.defaultRepo;
            if (!targetRepo) {
                res.status(400).json({ error: 'Repository name (e.g. owner/repo) is required for sync.' });
                return;
            }
            const syncResult = await githubConnector.syncPullRequests(targetRepo);
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'Query',
                summary: `Synced ${syncResult.syncedCount} PRs from ${targetRepo} (${syncResult.linkedCount} linked to Jira)`,
                sourcesAccessed: ['github'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: `Synced ${syncResult.syncedCount} pull requests from ${targetRepo} (${syncResult.linkedCount} auto-linked to Jira).`,
                syncedCount: syncResult.syncedCount,
                linkedCount: syncResult.linkedCount,
                repoFullName: targetRepo,
                connector: store.db.connectors.find((c) => c.id === 'github'),
                prs: store.db.prs.filter((p) => p.repo_full_name === targetRepo),
            });
        }
        catch (err) {
            res.status(500).json({ error: 'SYNC_FAILED', message: err.message || 'Error syncing GitHub repository' });
        }
    });
    // POST /api/connectors/github/disconnect - disconnect GitHub
    router.post('/github/disconnect', auth, (req, res) => {
        const connector = store.db.connectors.find((c) => c.id === 'github');
        if (connector) {
            connector.status = 'Disconnected';
            connector.indexed_count = 0;
            delete connector.config;
        }
        githubConnector.setConfig({ token: '', defaultRepo: '' });
        store.save();
        store.saveSecrets({
            github: {
                token: '',
                defaultRepo: '',
            },
        });
        analytics.recordAuditLog({
            user: req.currentUser,
            category: 'AdminChange',
            summary: 'Disconnected GitHub connector',
            sourcesAccessed: ['github'],
            rbacStatus: 'Allowed',
            tokenCostEstimate: 0,
        });
        res.json({ ok: true, connector });
    });
    return router;
}
