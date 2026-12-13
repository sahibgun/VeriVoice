import http from 'node:http';
import fs from 'node:fs';
import path from 'node:path';
import cors from 'cors';
import express from 'express';
import { config } from './config.js';
import { VeriVoiceStore } from './data/store.js';
import { SessionManager } from './middleware/auth.js';
import { createActionsRouter } from './routes/actionsRoutes.js';
import { createAdminRouter } from './routes/adminRoutes.js';
import { createAuthRouter } from './routes/authRoutes.js';
import { createMemoryRouter } from './routes/memoryRoutes.js';
import { createNotesRouter } from './routes/notesRoutes.js';
import { createReportsRouter } from './routes/reportsRoutes.js';
import { createSettingsRouter } from './routes/settingsRoutes.js';
import { createSprintRouter } from './routes/sprintRoutes.js';
import { createVoiceRouter } from './routes/voiceRoutes.js';
import { createConnectorsRouter } from './routes/connectorsRoutes.js';
import { createLiveRouter } from './routes/liveRoutes.js';
import { JiraConnector } from './connectors/jiraConnector.js';
import { GitHubConnector } from './connectors/githubConnector.js';
import { GmailConnector } from './connectors/gmailConnector.js';
import { AnalyticsService } from './services/analyticsService.js';
import { AuditEngine } from './services/auditEngine.js';
import { GeminiClientService } from './services/geminiClient.js';
import { MemoryEngine } from './services/memoryEngine.js';
import { MomEngine } from './services/momEngine.js';
import { ReportGenerator } from './services/reportGenerator.js';
import { VoiceOrchestrator } from './services/voiceOrchestrator.js';
import { WriteExecutor } from './services/writeExecutor.js';
import { KnowledgeBaseService } from './services/knowledgeBaseService.js';
import { GroundedQueryEngine } from './services/groundedQueryEngine.js';
import { GeminiLiveToolsService } from './services/geminiLiveTools.js';
import { GeminiLiveService } from './services/geminiLiveService.js';
export function createVeriVoiceApp(persistPath) {
    const store = new VeriVoiceStore(persistPath);
    const sessionManager = new SessionManager(store);
    const gemini = new GeminiClientService();
    const analytics = new AnalyticsService(store);
    // Load any persisted secrets from store.secrets (survives restarts)
    const savedJira = store.secrets['jira'];
    const savedGitHub = store.secrets['github'];
    const savedGmail = store.secrets['gmail'];
    // Initialize JiraConnector with environment defaults or persisted secrets
    const jiraConnector = new JiraConnector(store, {
        host: config.jiraHost || savedJira?.host,
        email: config.jiraEmail || savedJira?.email,
        apiToken: config.jiraApiToken || savedJira?.apiToken,
        projectKey: config.jiraProjectKey || savedJira?.projectKey,
    });
    // Initialize GitHubConnector with environment defaults or persisted secrets
    const githubConnector = new GitHubConnector(store, {
        token: config.githubToken || savedGitHub?.token,
        defaultRepo: config.githubRepo || savedGitHub?.defaultRepo,
    });
    // Initialize GmailConnector with OAuth config & persisted credentials
    const gmailConnector = new GmailConnector(store, {
        clientId: config.gmailClientId || savedGmail?.clientId,
        clientSecret: config.gmailClientSecret || savedGmail?.clientSecret,
        redirectUri: config.gmailRedirectUri,
        accessToken: savedGmail?.accessToken,
        refreshToken: savedGmail?.refreshToken,
        tokenExpiry: savedGmail?.tokenExpiry,
        userEmail: savedGmail?.userEmail,
        selectedLabelIds: savedGmail?.selectedLabelIds || [],
        selectedLabelNames: savedGmail?.selectedLabelNames || [],
    });
    // If credentials are configured, ensure connector state reflects Connected
    if (jiraConnector.isLiveConfigured()) {
        const conn = store.db.connectors.find((c) => c.id === 'jira');
        if (conn) {
            if (conn.status === 'Disconnected') {
                conn.status = 'Connected';
            }
            conn.config = {
                host: jiraConnector.getConfig()?.host,
                email: jiraConnector.getConfig()?.email,
                project_key: jiraConnector.getConfig()?.projectKey || 'PROJ',
                has_token: true,
            };
        }
        // Auto-sync in background on startup if live configured
        jiraConnector.syncSprintAndIssues().catch((err) => {
            console.warn('[Startup] Background Jira sync on launch deferred or failed:', err.message);
        });
    }
    if (githubConnector.isLiveConfigured()) {
        const ghConn = store.db.connectors.find((c) => c.id === 'github');
        const defaultRepo = githubConnector.getConfig()?.defaultRepo || config.githubRepo;
        if (ghConn) {
            if (ghConn.status === 'Disconnected') {
                ghConn.status = 'Connected';
            }
            ghConn.config = {
                repo_full_name: defaultRepo,
                has_token: true,
                indexed_prs_count: store.db.prs.filter((p) => p.repo_full_name === defaultRepo).length,
                indexed_files_count: (store.db.repoFiles || []).filter((f) => f.repo_full_name === defaultRepo).length,
            };
        }
        // Auto-sync PRs and repo files in background on launch if repo is configured
        if (defaultRepo) {
            Promise.all([
                githubConnector.syncPullRequests(defaultRepo).catch((e) => console.warn('[Startup] Background GitHub PR sync failed:', e.message)),
                githubConnector.syncRepositoryFiles(defaultRepo).catch((e) => console.warn('[Startup] Background GitHub repo file sync failed:', e.message)),
            ]).catch((err) => {
                console.warn('[Startup] Background GitHub sync error:', err.message);
            });
        }
    }
    if (gmailConnector.isLiveConfigured()) {
        const emailConn = store.db.connectors.find((c) => c.id === 'email');
        if (emailConn) {
            if (emailConn.status === 'Disconnected') {
                emailConn.status = 'Connected';
            }
            emailConn.config = {
                has_token: true,
                user_email: gmailConnector.getConfig().userEmail || emailConn.config?.user_email,
                selected_label_ids: gmailConnector.getConfig().selectedLabelIds || emailConn.config?.selected_label_ids,
                selected_label_names: gmailConnector.getConfig().selectedLabelNames || emailConn.config?.selected_label_names,
            };
        }
        // Auto-sync in background on startup if labels exist
        if ((gmailConnector.getConfig().selectedLabelIds || []).length > 0) {
            gmailConnector.syncLabeledEmails().catch((err) => {
                console.warn('[Startup] Background Gmail sync on launch deferred or failed:', err.message);
            });
        }
    }
    const auditEngine = new AuditEngine(store, gemini, analytics, jiraConnector, githubConnector);
    const memoryEngine = new MemoryEngine(store, gemini, analytics);
    const momEngine = new MomEngine(store, gemini, analytics);
    const writeExecutor = new WriteExecutor(store, analytics);
    const reportGenerator = new ReportGenerator(store, gemini, analytics);
    const kbService = new KnowledgeBaseService(store);
    const groundedQueryEngine = new GroundedQueryEngine(kbService, gemini);
    const liveTools = new GeminiLiveToolsService(store, jiraConnector, githubConnector, gmailConnector);
    const geminiLiveService = new GeminiLiveService(store, sessionManager, liveTools, analytics, groundedQueryEngine);
    const voiceOrchestrator = new VoiceOrchestrator(store, sessionManager, auditEngine, memoryEngine, momEngine, analytics, groundedQueryEngine);
    const app = express();
    app.use(cors({ origin: config.corsOrigin }));
    app.use(express.json({ limit: '4mb' }));
    app.get('/health', (_req, res) => {
        res.json({
            status: 'ok',
            service: 'verivoice-agent-backend',
            gemini_live_configured: gemini.isLiveEnabled(),
            engine: gemini.isLiveEnabled() ? 'gemini-enterprise-adk' : 'grounded-deterministic',
            timestamp: new Date().toISOString(),
        });
    });
    app.use('/api/auth', createAuthRouter(store, sessionManager, analytics));
    app.use('/api', createSprintRouter(store, sessionManager, auditEngine, analytics));
    app.use('/api/memory', createMemoryRouter(sessionManager, memoryEngine));
    app.use('/api/notes', createNotesRouter(store, sessionManager, momEngine));
    app.use('/api/actions', createActionsRouter(store, sessionManager, writeExecutor));
    app.use('/api/connectors', createConnectorsRouter(store, sessionManager, jiraConnector, githubConnector, gmailConnector, analytics));
    app.use('/api/reports', createReportsRouter(store, sessionManager, reportGenerator));
    app.use('/api/settings', createSettingsRouter(store, sessionManager));
    app.use('/api/admin', createAdminRouter(store, sessionManager, analytics));
    app.use('/api/voice', createVoiceRouter(sessionManager, voiceOrchestrator));
    app.use('/api/live', createLiveRouter(sessionManager));
    // Serve static Flutter Web frontend if available (e.g. Docker container / Cloud Run)
    const publicDir = path.resolve(process.cwd(), 'public');
    if (fs.existsSync(publicDir)) {
        app.use(express.static(publicDir));
        app.get('*', (req, res, next) => {
            if (req.path.startsWith('/api') || req.path.startsWith('/ws')) {
                return next();
            }
            res.sendFile(path.join(publicDir, 'index.html'));
        });
    }
    else {
        app.get('/', (_req, res) => {
            res.json({
                name: 'VeriVoice Agent Backend API',
                status: 'online',
                version: '1.0.0',
                endpoints: {
                    health: '/health',
                    auth: '/api/auth/sso-login',
                    sprints: '/api/sprints/sprint-14',
                    memory: '/api/memory/query',
                    voiceWs: '/ws/voice'
                },
                frontendNotice: 'To use the UI dashboard, run the Flutter frontend: flutter run -d chrome'
            });
        });
    }
    const server = http.createServer(app);
    const voiceWss = voiceOrchestrator.attachWebSocket(undefined, { noServer: true });
    const liveWss = geminiLiveService.attachWebSocket(undefined, { noServer: true });
    server.on('upgrade', (req, socket, head) => {
        const url = new URL(req.url || '', 'http://localhost');
        if (url.pathname === '/ws/voice') {
            voiceWss.handleUpgrade(req, socket, head, (ws) => {
                voiceWss.emit('connection', ws, req);
            });
        }
        else if (url.pathname === '/ws/live') {
            liveWss.handleUpgrade(req, socket, head, (ws) => {
                liveWss.emit('connection', ws, req);
            });
        }
        else {
            socket.destroy();
        }
    });
    return { app, server, store, sessionManager, voiceOrchestrator, geminiLiveService };
}
