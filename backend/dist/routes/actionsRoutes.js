import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
export function createActionsRouter(store, sessionManager, writeExecutor) {
    const router = Router();
    const auth = requireAuth(sessionManager);
    router.get('/', auth, (req, res) => {
        const status = req.query.status;
        const drafts = store.db.drafts.filter((d) => {
            if (status && status !== 'all') {
                return d.status.toLowerCase() === status.toLowerCase();
            }
            return d.status !== 'Discarded';
        });
        res.json({
            pending_count: store.db.drafts.filter((d) => d.status === 'Pending').length,
            drafts,
        });
    });
    router.put('/:draftId', auth, (req, res) => {
        try {
            const updated = writeExecutor.updateDraft(req.currentUser, String(req.params.draftId), req.body);
            res.json({ draft: updated });
        }
        catch (err) {
            res.status(400).json({
                error: err instanceof Error ? err.message : 'Failed to update draft.',
            });
        }
    });
    router.post('/:draftId/approve', auth, async (req, res) => {
        try {
            const { idempotency_key, simulate_rate_limit } = req.body;
            const result = await writeExecutor.approveAndPush(req.currentUser, String(req.params.draftId), idempotency_key, Boolean(simulate_rate_limit));
            res.json(result);
        }
        catch (err) {
            res.status(400).json({
                error: err instanceof Error ? err.message : 'Write push failed.',
            });
        }
    });
    router.post('/:draftId/discard', auth, (req, res) => {
        try {
            const draft = writeExecutor.discardDraft(req.currentUser, String(req.params.draftId));
            res.json({ draft });
        }
        catch (err) {
            res.status(400).json({
                error: err instanceof Error ? err.message : 'Discard failed.',
            });
        }
    });
    router.post('/:draftId/undo', auth, (req, res) => {
        try {
            const draft = writeExecutor.undoDiscard(req.currentUser, String(req.params.draftId));
            res.json({ draft });
        }
        catch (err) {
            res.status(400).json({
                error: err instanceof Error ? err.message : 'Undo failed.',
            });
        }
    });
    return router;
}
