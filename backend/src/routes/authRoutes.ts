import { Router } from 'express';
import { VeriVoiceStore } from '../data/store.js';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { AnalyticsService } from '../services/analyticsService.js';

export function createAuthRouter(
  store: VeriVoiceStore,
  sessionManager: SessionManager,
  analytics: AnalyticsService,
): Router {
  const router = Router();

  // Public: list SSO personas for demo corporate SSO picker
  router.get('/personas', (_req, res) => {
    const personas = store.db.users.map((u) => ({
      user_id: u.user_id,
      name: u.name,
      title: u.title,
      email: u.email,
      role: u.role,
      active: u.active,
    }));
    res.json({ personas });
  });

  // Enterprise SSO Login (SC-01)
  router.post('/sso-login', (req, res) => {
    const { email, user_id } = req.body as { email?: string; user_id?: string };
    const user = store.db.users.find(
      (u) =>
        (user_id && u.user_id === user_id) ||
        (email && u.email.toLowerCase() === email.toLowerCase()),
    );

    if (!user) {
      res.status(403).json({
        error: 'SSO_UNPROVISIONED',
        message:
          'Your corporate identity is not provisioned for VeriVoice. Contact your Workspace IT Admin.',
      });
      return;
    }

    if (!user.active || store.db.revokedUserIds.includes(user.user_id)) {
      res.status(403).json({
        error: 'SSO_REVOKED',
        message:
          'Your SSO access has been deactivated. Contact your Workspace IT Admin.',
      });
      return;
    }

    const session = sessionManager.createSession(user);
    analytics.track('auth_sso_completed', user.user_id, {
      workspace_id: user.workspace_id,
      role: user.role,
      connectors_active_count: store.db.connectors.filter(
        (c) => c.status === 'Connected' || c.status === 'Synced',
      ).length,
    });

    res.json({
      token: session.token,
      expires_at: session.expires_at,
      user,
      workspace: store.db.workspace,
      connectors: store.db.connectors,
    });
  });

  router.get('/me', requireAuth(sessionManager), (req: AuthenticatedRequest, res) => {
    res.json({
      user: req.currentUser,
      workspace: store.db.workspace,
      connectors: store.db.connectors,
    });
  });

  router.post('/logout', requireAuth(sessionManager), (req: AuthenticatedRequest, res) => {
    if (req.ssoToken) {
      sessionManager.revokeToken(req.ssoToken);
    }
    res.json({ ok: true });
  });

  return router;
}
