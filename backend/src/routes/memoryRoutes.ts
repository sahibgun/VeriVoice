import { Router } from 'express';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { MemoryEngine } from '../services/memoryEngine.js';
import { SourceType } from '../types/models.js';

export function createMemoryRouter(
  sessionManager: SessionManager,
  memoryEngine: MemoryEngine,
): Router {
  const router = Router();
  const auth = requireAuth(sessionManager);

  router.get('/timeline', auth, (req: AuthenticatedRequest, res) => {
    const source = (req.query.source as SourceType | 'all') || 'all';
    const search = (req.query.q as string) || '';
    const items = memoryEngine.getTimeline(req.currentUser!, { source, search });
    res.json({ items });
  });

  router.post('/query', auth, async (req: AuthenticatedRequest, res) => {
    const { question, source_filter } = req.body as {
      question?: string;
      source_filter?: SourceType | 'all';
    };
    if (!question?.trim()) {
      res.status(400).json({ error: 'question is required.' });
      return;
    }
    const result = await memoryEngine.queryMemory(
      req.currentUser!,
      question.trim(),
      source_filter,
    );
    res.json(result);
  });

  return router;
}
