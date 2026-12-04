import { Router } from 'express';
import { VeriVoiceStore } from '../data/store.js';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { canAccessMom } from '../middleware/rbac.js';
import { MomEngine } from '../services/momEngine.js';

export function createNotesRouter(
  store: VeriVoiceStore,
  sessionManager: SessionManager,
  momEngine: MomEngine,
): Router {
  const router = Router();
  const auth = requireAuth(sessionManager);

  router.get('/moms', auth, (req: AuthenticatedRequest, res) => {
    const user = req.currentUser!;
    const moms = store.db.moms.filter((m) => canAccessMom(user, m));
    res.json({ moms });
  });

  router.post('/dictate', auth, async (req: AuthenticatedRequest, res) => {
    try {
      const { transcript, project_key, visibility, audio_duration_sec } = req.body as {
        transcript?: string;
        project_key?: string;
        visibility?: 'Private' | 'Team';
        audio_duration_sec?: number;
      };
      if (!transcript?.trim()) {
        res.status(400).json({ error: 'transcript is required.' });
        return;
      }
      const result = await momEngine.processDictation(req.currentUser!, {
        transcript: transcript.trim(),
        projectKey: project_key,
        visibility,
        audioDurationSec: audio_duration_sec,
      });
      res.json(result);
    } catch (err) {
      res.status(403).json({
        error: err instanceof Error ? err.message : 'Unable to process voice note.',
      });
    }
  });

  router.put('/moms/:momId', auth, (req: AuthenticatedRequest, res) => {
    const mom = store.db.moms.find((m) => m.mom_id === req.params.momId);
    if (!mom || !canAccessMom(req.currentUser!, mom)) {
      res.status(404).json({ error: 'MOM not found.' });
      return;
    }
    const { title, structured_markdown, visibility } = req.body as {
      title?: string;
      structured_markdown?: string;
      visibility?: 'Private' | 'Team';
    };
    if (title) mom.title = title;
    if (structured_markdown) mom.structured_markdown = structured_markdown;
    if (visibility) mom.visibility = visibility;
    store.save();
    res.json({ mom });
  });

  router.delete('/moms/:momId', auth, (req: AuthenticatedRequest, res) => {
    const idx = store.db.moms.findIndex((m) => m.mom_id === req.params.momId);
    if (idx < 0) {
      res.status(404).json({ error: 'MOM not found.' });
      return;
    }
    const mom = store.db.moms[idx];
    if (
      req.currentUser!.role !== 'Admin' &&
      mom.author_user_id !== req.currentUser!.user_id
    ) {
      res.status(403).json({ error: 'You can only delete your own MOMs.' });
      return;
    }
    store.db.moms.splice(idx, 1);
    store.save();
    res.json({ ok: true });
  });

  return router;
}
