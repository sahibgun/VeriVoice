import { Router } from 'express';
import { config } from '../config.js';
import { requireAuth } from '../middleware/auth.js';
export function createSettingsRouter(store, sessionManager) {
    const router = Router();
    const auth = requireAuth(sessionManager);
    router.put('/audio-prefs', auth, (req, res) => {
        const user = req.currentUser;
        const patch = req.body;
        user.audio_prefs_json = {
            ...user.audio_prefs_json,
            ...patch,
        };
        store.save();
        res.json({ audio_prefs_json: user.audio_prefs_json });
    });
    router.get('/glossary', auth, (_req, res) => {
        res.json({ glossary: store.db.glossary });
    });
    router.put('/glossary', auth, (req, res) => {
        const user = req.currentUser;
        if (user.role === 'Executive') {
            res.status(403).json({ error: 'Viewers cannot modify the project glossary.' });
            return;
        }
        const { terms } = req.body;
        if (!Array.isArray(terms)) {
            res.status(400).json({ error: 'terms array is required.' });
            return;
        }
        const cleaned = Array.from(new Set(terms.map((t) => t.trim()).filter(Boolean))).slice(0, config.maxGlossaryTerms);
        store.db.glossary.terms = cleaned;
        store.db.glossary.updated_at = new Date().toISOString();
        store.save();
        res.json({ glossary: store.db.glossary });
    });
    router.get('/export', auth, (req, res) => {
        const user = req.currentUser;
        res.json({
            exported_at: new Date().toISOString(),
            workspace: store.db.workspace.org_name,
            user: { email: user.email, role: user.role },
            moms: store.db.moms.filter((m) => m.author_user_id === user.user_id || m.visibility === 'Team'),
            audits: store.db.audits,
            reports: store.db.reports,
        });
    });
    return router;
}
