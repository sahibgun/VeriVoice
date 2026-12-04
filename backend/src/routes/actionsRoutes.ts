import { Router } from 'express';
import { VeriVoiceStore } from '../data/store.js';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { WriteExecutor } from '../services/writeExecutor.js';

export function createActionsRouter(
  store: VeriVoiceStore,
  sessionManager: SessionManager,
  writeExecutor: WriteExecutor,
): Router {
  const router = Router();
  const auth = requireAuth(sessionManager);

  router.get('/', auth, (req: AuthenticatedRequest, res) => {
    const status = req.query.status as string | undefined;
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

  router.put('/:draftId', auth, (req: AuthenticatedRequest, res) => {
    try {
      const updated = writeExecutor.updateDraft(
        req.currentUser!,
        String(req.params.draftId),
        req.body,
      );
      res.json({ draft: updated });
    } catch (err) {
      res.status(400).json({
        error: err instanceof Error ? err.message : 'Failed to update draft.',
      });
    }
  });

  router.post('/:draftId/approve', auth, async (req: AuthenticatedRequest, res) => {
    try {
      const { idempotency_key, simulate_rate_limit } = req.body as {
        idempotency_key?: string;
        simulate_rate_limit?: boolean;
      };
      const result = await writeExecutor.approveAndPush(
        req.currentUser!,
        String(req.params.draftId),
        idempotency_key,
        Boolean(simulate_rate_limit),
      );
      res.json(result);
    } catch (err) {
      res.status(400).json({
        error: err instanceof Error ? err.message : 'Write push failed.',
      });
    }
  });

  router.post('/:draftId/discard', auth, (req: AuthenticatedRequest, res) => {
    try {
      const draft = writeExecutor.discardDraft(req.currentUser!, String(req.params.draftId));
      res.json({ draft });
    } catch (err) {
      res.status(400).json({
        error: err instanceof Error ? err.message : 'Discard failed.',
      });
    }
  });

  router.post('/:draftId/undo', auth, (req: AuthenticatedRequest, res) => {
    try {
      const draft = writeExecutor.undoDiscard(req.currentUser!, String(req.params.draftId));
      res.json({ draft });
    } catch (err) {
      res.status(400).json({
        error: err instanceof Error ? err.message : 'Undo failed.',
      });
    }
  });

  return router;
}
