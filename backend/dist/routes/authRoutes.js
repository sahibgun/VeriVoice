import { Router } from 'express';
import { randomUUID } from 'node:crypto';
import { requireAuth } from '../middleware/auth.js';
export function createAuthRouter(store, sessionManager, analytics) {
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
        const { email, user_id } = req.body;
        const user = store.db.users.find((u) => (user_id && u.user_id === user_id) ||
            (email && u.email.toLowerCase() === email.toLowerCase()));
        if (!user) {
            res.status(403).json({
                error: 'SSO_UNPROVISIONED',
                message: 'Your corporate identity is not provisioned for VeriVoice. Contact your Workspace IT Admin.',
            });
            return;
        }
        if (!user.active || store.db.revokedUserIds.includes(user.user_id)) {
            res.status(403).json({
                error: 'SSO_REVOKED',
                message: 'Your SSO access has been deactivated. Contact your Workspace IT Admin.',
            });
            return;
        }
        const session = sessionManager.createSession(user);
        analytics.track('auth_sso_completed', user.user_id, {
            workspace_id: user.workspace_id,
            role: user.role,
            connectors_active_count: store.db.connectors.filter((c) => c.status === 'Connected' || c.status === 'Synced').length,
        });
        res.json({
            token: session.token,
            expires_at: session.expires_at,
            user,
            workspace: store.db.workspace,
            connectors: store.db.connectors,
        });
    });
    // Public: Sign-up with personal or organization email
    router.post('/signup', (req, res) => {
        const { email, name, title, role } = req.body;
        if (!email || !email.includes('@') || !email.includes('.')) {
            res.status(400).json({
                error: 'INVALID_EMAIL',
                message: 'A valid email address (personal or corporate) is required.',
            });
            return;
        }
        const trimmedEmail = email.trim().toLowerCase();
        const existingUser = store.db.users.find((u) => u.email.toLowerCase() === trimmedEmail);
        if (existingUser) {
            res.status(409).json({
                error: 'EMAIL_ALREADY_EXISTS',
                message: 'An account with this email address already exists. Please log in.',
            });
            return;
        }
        const assignedRole = role && ['PO', 'PM', 'PgM', 'TPM', 'Executive', 'Admin'].includes(role)
            ? role
            : 'PM';
        const userId = `u-user-${randomUUID().slice(0, 8)}`;
        const displayName = (name && name.trim().length > 0)
            ? name.trim()
            : trimmedEmail.split('@')[0];
        const newUser = {
            user_id: userId,
            workspace_id: store.db.workspace.workspace_id,
            sso_subject_id: `email-auth-${trimmedEmail}`,
            name: displayName,
            title: title?.trim() || 'Product Manager',
            email: trimmedEmail,
            role: assignedRole,
            allowed_projects: ['PROJ'],
            allowed_repos: ['acme/checkout-service', 'acme/billing-api'],
            allowed_mailboxes: [trimmedEmail],
            audio_prefs_json: {
                commuteMode: false,
                autoMuteWithoutHeadset: true,
                headsetConnected: false,
                silentTextDefault: false,
                bargeInSensitivity: 'medium',
            },
            active: true,
        };
        store.db.users.push(newUser);
        store.save();
        const session = sessionManager.createSession(newUser);
        analytics.track('auth_signup_completed', newUser.user_id, {
            workspace_id: newUser.workspace_id,
            role: newUser.role,
            email_domain: trimmedEmail.split('@')[1],
        });
        res.status(201).json({
            token: session.token,
            expires_at: session.expires_at,
            user: newUser,
            workspace: store.db.workspace,
            connectors: store.db.connectors,
        });
    });
    router.get('/me', requireAuth(sessionManager), (req, res) => {
        res.json({
            user: req.currentUser,
            workspace: store.db.workspace,
            connectors: store.db.connectors,
        });
    });
    router.post('/logout', requireAuth(sessionManager), (req, res) => {
        if (req.ssoToken) {
            sessionManager.revokeToken(req.ssoToken);
        }
        res.json({ ok: true });
    });
    return router;
}
