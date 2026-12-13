import { Router } from 'express';
import { AuthenticatedRequest, requireAuth, SessionManager } from '../middleware/auth.js';
import { config } from '../config.js';
import { GoogleGenAI } from '@google/genai';

export function createLiveRouter(sessionManager: SessionManager): Router {
  const router = Router();
  const auth = requireAuth(sessionManager);

  /**
   * GET /api/live/config
   * Returns available Gemini Live configuration (default model, voice, active state)
   */
  router.get('/config', auth, (req: AuthenticatedRequest, res) => {
    const apiKey = process.env.GEMINI_API_KEY?.trim() || config.geminiApiKey?.trim();
    res.json({
      model: config.geminiLiveModel,
      defaultVoice: config.geminiLiveVoice || 'Aoede',
      availableVoices: ['Aoede', 'Kore', 'Fenrir', 'Puck', 'Charon'],
      isLiveConfigured: Boolean(apiKey),
      wsPath: '/ws/live',
    });
  });

  /**
   * POST /api/live/token
   * Mints an ephemeral session token for Gemini Live interaction without exposing GEMINI_API_KEY.
   */
  router.post('/token', auth, async (req: AuthenticatedRequest, res) => {
    const user = req.currentUser!;
    const requestedVoice = (req.body?.voice as string) || config.geminiLiveVoice || 'Aoede';
    const apiKey = process.env.GEMINI_API_KEY?.trim() || config.geminiApiKey?.trim();

    if (!apiKey) {
      res.status(503).json({
        error: 'MISSING_API_KEY',
        message: 'GEMINI_API_KEY is not configured on the backend server.',
      });
      return;
    }

    try {
      let googleAuthToken: string | undefined = undefined;

      // Attempt to mint ephemeral token via @google/genai if available
      if (config.geminiApiKey) {
        try {
          const ai = new GoogleGenAI({ apiKey: config.geminiApiKey });
          if ((ai as any).authTokens && typeof (ai as any).authTokens.create === 'function') {
            const tokenRes = await (ai as any).authTokens.create({
              config: {
                uses: 1,
                expireTime: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
              },
            });
            if (tokenRes && tokenRes.name) {
              googleAuthToken = tokenRes.name;
            }
          }
        } catch (e: any) {
          // Log and continue with secure backend proxy token
          console.log('[LiveRouter] Native ephemeral token minting skipped/unsupported:', e.message);
        }
      }

      // Mint short-lived VeriVoice session token for WebSocket connection
      const ephemeralSessionToken = sessionManager.createSession(user);

      res.json({
        token: ephemeralSessionToken,
        googleAuthToken,
        model: config.geminiLiveModel,
        voice: requestedVoice,
        wsUrl: '/ws/live',
        expiresInSeconds: 1800,
      });
    } catch (err: any) {
      res.status(500).json({
        error: err.message || 'Failed to mint Live session token',
      });
    }
  });

  return router;
}
