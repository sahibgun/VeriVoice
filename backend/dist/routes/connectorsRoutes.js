import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import { JiraConnector } from '../connectors/jiraConnector.js';
export function createConnectorsRouter(store, sessionManager, jiraConnector, analytics) {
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
    return router;
}
