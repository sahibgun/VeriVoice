import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import { JiraConnector } from '../connectors/jiraConnector.js';
import { GitHubConnector } from '../connectors/githubConnector.js';
export function createConnectorsRouter(store, sessionManager, jiraConnector, githubConnector, gmailConnector, analytics) {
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
            // Auto-sync repository files alongside PRs if configured
            let repoFilesResult = null;
            try {
                repoFilesResult = await githubConnector.syncRepositoryFiles(targetRepo);
            }
            catch (fileErr) {
                console.warn(`[GitHubRoutes] Repo files sync warning:`, fileErr.message);
            }
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'Query',
                summary: `Synced ${syncResult.syncedCount} PRs and ${repoFilesResult?.syncedCount ?? 0} repo files from ${targetRepo}`,
                sourcesAccessed: ['github'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: `Synced ${syncResult.syncedCount} pull requests and ${repoFilesResult ? `${repoFilesResult.syncedCount} new/updated repository files` : 'cached files'} from ${targetRepo}.`,
                syncedCount: syncResult.syncedCount,
                linkedCount: syncResult.linkedCount,
                repoFullName: targetRepo,
                repoFilesResult,
                connector: store.db.connectors.find((c) => c.id === 'github'),
                prs: store.db.prs.filter((p) => p.repo_full_name === targetRepo),
                repoFiles: (store.db.repoFiles || []).filter((f) => f.repo_full_name === targetRepo),
            });
        }
        catch (err) {
            res.status(500).json({ error: 'SYNC_FAILED', message: err.message || 'Error syncing GitHub repository' });
        }
    });
    // POST /api/connectors/github/sync-files - dedicated endpoint to sync repository files
    router.post('/github/sync-files', auth, async (req, res) => {
        try {
            const { repoFullName, branch, maxFiles } = req.body;
            const targetRepo = repoFullName?.trim() || githubConnector.getConfig()?.defaultRepo;
            if (!targetRepo) {
                res.status(400).json({ error: 'Repository name (e.g. owner/repo) is required for file sync.' });
                return;
            }
            const syncResult = await githubConnector.syncRepositoryFiles(targetRepo, { branch, maxFiles });
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'Query',
                summary: `Indexed ${syncResult.syncedCount} source files (${syncResult.skippedCount} unchanged) from ${targetRepo}@${syncResult.branch}`,
                sourcesAccessed: ['github'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: syncResult.message,
                result: syncResult,
                connector: store.db.connectors.find((c) => c.id === 'github'),
                filesCount: (store.db.repoFiles || []).filter((f) => f.repo_full_name === targetRepo).length,
            });
        }
        catch (err) {
            res.status(500).json({ error: 'SYNC_FILES_FAILED', message: err.message || 'Error syncing repository files' });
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
    // ==================== GMAIL INTEGRATION ROUTES ====================
    // GET /api/connectors/gmail/auth-url - get Google OAuth URL
    router.get('/gmail/auth-url', auth, (req, res) => {
        try {
            const state = req.query.state || req.currentUser?.user_id;
            const customClientId = req.query.clientId;
            const customRedirectUri = req.query.redirectUri;
            if (customClientId) {
                gmailConnector.setConfig({ clientId: customClientId });
                store.saveSecrets({ gmail: { clientId: customClientId } });
            }
            const url = gmailConnector.getAuthUrl(state, customClientId, customRedirectUri);
            res.json({ ok: true, url });
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message });
        }
    });
    // POST /api/connectors/gmail/configure - save Client ID and Secret before initiating OAuth
    router.post('/gmail/configure', auth, (req, res) => {
        try {
            const { clientId, clientSecret, redirectUri } = req.body;
            if (!clientId?.trim() || !clientSecret?.trim()) {
                res.status(400).json({ ok: false, message: 'Both clientId and clientSecret are required.' });
                return;
            }
            gmailConnector.setConfig({
                clientId: clientId.trim(),
                clientSecret: clientSecret.trim(),
                redirectUri: redirectUri?.trim() || gmailConnector.getConfig().redirectUri,
            });
            store.saveSecrets({
                gmail: {
                    clientId: clientId.trim(),
                    clientSecret: clientSecret.trim(),
                    redirectUri: redirectUri?.trim() || gmailConnector.getConfig().redirectUri,
                },
            });
            res.json({ ok: true, message: 'Gmail OAuth credentials saved successfully.' });
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message });
        }
    });
    // GET /api/connectors/gmail/oauth/callback - handle Google OAuth code redirect
    router.get('/gmail/oauth/callback', async (req, res) => {
        const code = req.query.code;
        const error = req.query.error;
        if (error || !code) {
            res.status(400).send(`<html><body><h3>Gmail Authentication Failed: ${error || 'Missing code'}</h3><p>You can close this tab and try again.</p></body></html>`);
            return;
        }
        try {
            const tokenResult = await gmailConnector.exchangeCodeForTokens(code);
            // Persist in secrets store
            store.saveSecrets({
                gmail: {
                    accessToken: tokenResult.accessToken,
                    refreshToken: tokenResult.refreshToken,
                    tokenExpiry: Date.now() + (tokenResult.expiresIn - 60) * 1000,
                    userEmail: tokenResult.userEmail,
                },
            });
            const connector = store.db.connectors.find((c) => c.id === 'email');
            if (connector) {
                connector.status = 'Connected';
                connector.last_sync_at = new Date().toISOString();
                connector.config = {
                    ...connector.config,
                    has_token: true,
                    user_email: tokenResult.userEmail,
                };
            }
            store.save();
            res.send(`<html><body>
        <div style="font-family:sans-serif;padding:32px;text-align:center;">
          <h2>Gmail Connected Successfully!</h2>
          <p>Authenticated as <b>${tokenResult.userEmail || 'Google User'}</b>.</p>
          <p>You can close this window now and return to VeriVoice.</p>
          <script>
            if (window.opener) {
              window.opener.postMessage({ type: 'GMAIL_OAUTH_SUCCESS', email: '${tokenResult.userEmail || ''}' }, '*');
            }
            setTimeout(() => window.close(), 2500);
          </script>
        </div>
      </body></html>`);
        }
        catch (err) {
            res.status(500).send(`<html><body><h3>OAuth Exchange Error</h3><p>${err.message}</p></body></html>`);
        }
    });
    // POST /api/connectors/gmail/exchange - manual exchange code or token from web client
    router.post('/gmail/exchange', auth, async (req, res) => {
        try {
            const { code, clientId, clientSecret } = req.body;
            if (clientId && clientSecret) {
                gmailConnector.setConfig({ clientId, clientSecret });
                store.saveSecrets({
                    gmail: { clientId, clientSecret },
                });
            }
            if (!code) {
                res.status(400).json({ ok: false, message: 'Authorization code is required.' });
                return;
            }
            const tokenResult = await gmailConnector.exchangeCodeForTokens(code);
            store.saveSecrets({
                gmail: {
                    accessToken: tokenResult.accessToken,
                    refreshToken: tokenResult.refreshToken,
                    tokenExpiry: Date.now() + (tokenResult.expiresIn - 60) * 1000,
                    userEmail: tokenResult.userEmail,
                },
            });
            const connector = store.db.connectors.find((c) => c.id === 'email');
            if (connector) {
                connector.status = 'Connected';
                connector.last_sync_at = new Date().toISOString();
                connector.config = {
                    ...connector.config,
                    has_token: true,
                    user_email: tokenResult.userEmail,
                };
            }
            store.save();
            res.json({
                ok: true,
                userEmail: tokenResult.userEmail,
                connector,
            });
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message });
        }
    });
    // GET /api/connectors/gmail/labels - list available Gmail labels
    router.get('/gmail/labels', auth, async (_req, res) => {
        try {
            const labels = await gmailConnector.getLabels();
            const currentConfig = gmailConnector.getConfig();
            res.json({
                ok: true,
                labels,
                selectedLabelIds: currentConfig.selectedLabelIds || [],
                selectedLabelNames: currentConfig.selectedLabelNames || [],
            });
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message });
        }
    });
    // POST /api/connectors/gmail/configure-labels - save selected labels and trigger sync
    router.post('/gmail/configure-labels', auth, async (req, res) => {
        try {
            const { labelIds, labelNames } = req.body;
            gmailConnector.setConfig({
                selectedLabelIds: labelIds || [],
                selectedLabelNames: labelNames || [],
            });
            store.saveSecrets({
                gmail: {
                    selectedLabelIds: labelIds || [],
                    selectedLabelNames: labelNames || [],
                },
            });
            const connector = store.db.connectors.find((c) => c.id === 'email');
            if (connector) {
                connector.config = {
                    ...connector.config,
                    selected_label_ids: labelIds,
                    selected_label_names: labelNames,
                };
            }
            store.save();
            // Trigger sync immediately with new labels
            const syncResult = await gmailConnector.syncLabeledEmails(labelIds);
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'AdminChange',
                summary: `Updated Gmail sync labels (${(labelNames || labelIds).join(', ')}) - synced ${syncResult.syncedCount} emails`,
                sourcesAccessed: ['email'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: `Synced ${syncResult.syncedCount} emails under ${syncResult.labelsSynced.length} labels.`,
                syncedCount: syncResult.syncedCount,
                labelsSynced: syncResult.labelsSynced,
                connector: store.db.connectors.find((c) => c.id === 'email'),
            });
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message });
        }
    });
    // POST /api/connectors/gmail/sync - sync emails for already configured labels
    router.post('/gmail/sync', auth, async (req, res) => {
        try {
            const { labelIds } = req.body;
            const syncResult = await gmailConnector.syncLabeledEmails(labelIds);
            analytics.recordAuditLog({
                user: req.currentUser,
                category: 'Query',
                summary: `Synced ${syncResult.syncedCount} emails from Gmail labels`,
                sourcesAccessed: ['email'],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            res.json({
                ok: true,
                message: `Synced ${syncResult.syncedCount} emails across ${syncResult.labelsSynced.length} labels.`,
                syncedCount: syncResult.syncedCount,
                labelsSynced: syncResult.labelsSynced,
                connector: store.db.connectors.find((c) => c.id === 'email'),
                emails: syncResult.emails,
            });
        }
        catch (err) {
            res.status(500).json({ ok: false, message: err.message });
        }
    });
    // POST /api/connectors/gmail/disconnect - disconnect Gmail and clear credentials
    router.post('/gmail/disconnect', auth, (req, res) => {
        const connector = store.db.connectors.find((c) => c.id === 'email');
        if (connector) {
            connector.status = 'Disconnected';
            connector.indexed_count = 0;
            delete connector.config;
        }
        gmailConnector.setConfig({
            accessToken: '',
            refreshToken: '',
            tokenExpiry: 0,
            userEmail: '',
            selectedLabelIds: [],
            selectedLabelNames: [],
        });
        store.save();
        store.saveSecrets({
            gmail: {
                accessToken: '',
                refreshToken: '',
                tokenExpiry: 0,
                userEmail: '',
                selectedLabelIds: [],
                selectedLabelNames: [],
            },
        });
        analytics.recordAuditLog({
            user: req.currentUser,
            category: 'AdminChange',
            summary: 'Disconnected Gmail connector',
            sourcesAccessed: ['email'],
            rbacStatus: 'Allowed',
            tokenCostEstimate: 0,
        });
        res.json({ ok: true, connector });
    });
    return router;
}
