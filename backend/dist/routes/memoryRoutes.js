import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
export function createMemoryRouter(sessionManager, memoryEngine) {
    const router = Router();
    const auth = requireAuth(sessionManager);
    router.get('/timeline', auth, (req, res) => {
        const source = req.query.source || 'all';
        const search = req.query.q || '';
        const items = memoryEngine.getTimeline(req.currentUser, { source, search });
        res.json({ items });
    });
    router.post('/query', auth, async (req, res) => {
        const { question, source_filter } = req.body;
        if (!question?.trim()) {
            res.status(400).json({ error: 'question is required.' });
            return;
        }
        const result = await memoryEngine.queryMemory(req.currentUser, question.trim(), source_filter);
        res.json(result);
    });
    return router;
}
