import { Router } from 'express';
import { VeriVoiceStore } from '../data/store.js';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { canAccessAdminConsole } from '../middleware/rbac.js';
import { AnalyticsService } from '../services/analyticsService.js';
import { ConnectorStatus } from '../types/models.js';

export function createAdminRouter(
  store: VeriVoiceStore,
  sessionManager: SessionManager,
  analytics: AnalyticsService,
): Router {
  const router = Router();
  const auth = requireAuth(sessionManager);

  const requireAdmin = (
    req: AuthenticatedRequest,
    res: import('express').Response,
    next: import('express').NextFunction,
  ) => {
    if (!canAccessAdminConsole(req.currentUser!)) {
      res.status(403).json({
        error: 'ADMIN_REQUIRED',
        message: 'Admin Console is restricted to Workspace IT Administrators.',
      });
      return;
    }
    next();
  };

  router.get('/overview', auth, requireAdmin, (_req, res) => {
    res.json({
      workspace: store.db.workspace,
      connectors: store.db.connectors,
      audit_logs: store.db.auditLogs.slice(0, 50),
      cogs: analytics.getCogsStatus(),
      analytics_summary: {
        total_events: store.analytics.length,
        recent_events: store.analytics.slice(0, 20),
      },
      users: store.db.users.map((u) => ({
        user_id: u.user_id,
        name: u.name,
        email: u.email,
        role: u.role,
        active: u.active,
        allowed_repos: u.allowed_repos,
      })),
    });
  });

  router.put('/connectors/:connectorId', auth, requireAdmin, (req: AuthenticatedRequest, res) => {
    const connector = store.db.connectors.find((c) => c.id === req.params.connectorId);
    if (!connector) {
      res.status(404).json({ error: 'Connector not found.' });
      return;
    }
    const { status } = req.body as { status?: ConnectorStatus['status'] };
    if (status) {
      connector.status = status;
      connector.last_sync_at = new Date().toISOString();
      analytics.recordAuditLog({
        user: req.currentUser!,
        category: 'AdminChange',
        summary: `Updated ${connector.name} connector status to ${status}`,
        sourcesAccessed: [connector.id],
        rbacStatus: 'Allowed',
        tokenCostEstimate: 0,
      });
    }
    res.json({ connector });
  });

  router.put('/retention', auth, requireAdmin, (req: AuthenticatedRequest, res) => {
    const { retention_days } = req.body as { retention_days?: 30 | 90 | 180 | 365 };
    if (!retention_days || ![30, 90, 180, 365].includes(retention_days)) {
      res.status(400).json({ error: 'retention_days must be 30, 90, 180, or 365.' });
      return;
    }
    store.db.workspace.retention_days = retention_days;
    analytics.recordAuditLog({
      user: req.currentUser!,
      category: 'AdminChange',
      summary: `Updated workspace retention policy to ${retention_days} days`,
      sourcesAccessed: [store.db.workspace.workspace_id],
      rbacStatus: 'Allowed',
      tokenCostEstimate: 0,
    });
    res.json({ workspace: store.db.workspace });
  });

  router.post('/users/:userId/revoke', auth, requireAdmin, (req: AuthenticatedRequest, res) => {
    const target = store.db.users.find((u) => u.user_id === req.params.userId);
    if (!target) {
      res.status(404).json({ error: 'User not found.' });
      return;
    }
    target.active = false;
    if (!store.db.revokedUserIds.includes(target.user_id)) {
      store.db.revokedUserIds.push(target.user_id);
    }
    sessionManager.revokeUserSessions(target.user_id);
    analytics.recordAuditLog({
      user: req.currentUser!,
      category: 'AdminChange',
      summary: `Revoked Corporate SSO access for ${target.email}`,
      sourcesAccessed: [target.user_id],
      rbacStatus: 'Allowed',
      tokenCostEstimate: 0,
    });
    res.json({ ok: true, user_id: target.user_id });
  });

  router.post('/users/:userId/restore', auth, requireAdmin, (req: AuthenticatedRequest, res) => {
    const target = store.db.users.find((u) => u.user_id === req.params.userId);
    if (!target) {
      res.status(404).json({ error: 'User not found.' });
      return;
    }
    target.active = true;
    store.db.revokedUserIds = store.db.revokedUserIds.filter((id) => id !== target.user_id);
    store.save();
    res.json({ ok: true, user_id: target.user_id });
  });

  return router;
}
