import { Router } from 'express';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { VoiceOrchestrator } from '../services/voiceOrchestrator.js';

export function createVoiceRouter(
  sessionManager: SessionManager,
  orchestrator: VoiceOrchestrator,
): Router {
  const router = Router();
  const auth = requireAuth(sessionManager);

  // Text/Voice HTTP fallback (when Gemini Live WebSocket is unavailable or in Silent Text Mode)
  router.post('/query', auth, async (req: AuthenticatedRequest, res) => {
    const { query, input_mode, headset_connected } = req.body as {
      query?: string;
      input_mode?: 'voice' | 'text';
      headset_connected?: boolean;
    };
    if (!query?.trim()) {
      res.status(400).json({ error: 'query is required.' });
      return;
    }
    try {
      const response = await orchestrator.handleQuery(req.currentUser!, query, {
        inputMode: input_mode ?? 'text',
        headsetConnected: headset_connected,
      });
      res.json(response);
    } catch (err) {
      res.status(400).json({
        error: err instanceof Error ? err.message : 'Voice query failed.',
      });
    }
  });

  return router;
}
