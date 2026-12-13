import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import { config } from '../config.js';
import { GoogleGenAI } from '@google/genai';
export function createLiveRouter(sessionManager) {
    const router = Router();
    const auth = requireAuth(sessionManager);
    /**
     * GET /api/live/config
     * Returns available Gemini Live configuration (default model, voice, active state)
     */
    router.get('/config', auth, (req, res) => {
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
    router.post('/token', auth, async (req, res) => {
        const user = req.currentUser;
        const requestedVoice = req.body?.voice || config.geminiLiveVoice || 'Aoede';
        const apiKey = process.env.GEMINI_API_KEY?.trim() || config.geminiApiKey?.trim();
        if (!apiKey) {
            res.status(503).json({
                error: 'MISSING_API_KEY',
                message: 'GEMINI_API_KEY is not configured on the backend server.',
            });
            return;
        }
        try {
            let googleAuthToken = undefined;
            // Attempt to mint ephemeral token via @google/genai if available
            if (config.geminiApiKey) {
                try {
                    const ai = new GoogleGenAI({ apiKey: config.geminiApiKey });
                    if (ai.authTokens && typeof ai.authTokens.create === 'function') {
                        const tokenRes = await ai.authTokens.create({
                            config: {
                                uses: 1,
                                expireTime: new Date(Date.now() + 30 * 60 * 1000).toISOString(),
                            },
                        });
                        if (tokenRes && tokenRes.name) {
                            googleAuthToken = tokenRes.name;
                        }
                    }
                }
                catch (e) {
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
        }
        catch (err) {
            res.status(500).json({
                error: err.message || 'Failed to mint Live session token',
            });
        }
    });
    return router;
}
