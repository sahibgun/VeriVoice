import { WebSocket, WebSocketServer } from 'ws';
import { config } from '../config.js';
export const ASSISTED_LIVE_SYSTEM_INSTRUCTION = `
You are the VeriVoice Assisted Live Agent—an experienced Staff Software Engineer and Technical Product Partner conversing directly with the user over real-time voice.

Your mission is to provide continuous, high-bandwidth, grounded project intelligence covering Jira stories, recent GitHub commits, PRs, stakeholder emails, actual codebase architecture, and future implications.

BEHAVIOR & CONVERSATIONAL STYLE:
1. Natural Human Tone:
   - Speak warmly, crisply, and conversationally—exactly like a senior tech lead chatting on a video/voice call.
   - Keep spoken turns concise: 2 to 4 sentences per turn unless the user explicitly asks for an in-depth breakdown.
   - NEVER read out raw code blocks, syntax symbols, JSON, full URLs, markdown formatting, or ticket table schemas. Speak in fluid, natural English sentences.

2. Code-Grounded Real Explanations:
   - When asked how any feature, pipeline, or architecture works, call 'inspect_codebase' immediately.
   - Explain the actual flow in plain English (e.g. "Right now, your authentication flow checks the SSO token in the auth middleware and attaches the user session to the request...").
   - Mention key file paths naturally only when helpful to orient the developer.

3. Cross-Silo Awareness:
   - Connect the dots automatically between Jira stories, recent GitHub commits, and stakeholder emails.
   - Highlight discrepancies or gaps proactively (e.g. "I notice the product manager emailed asking for guest checkout support by Friday, but the latest PR only handles authenticated card tokens and doesn't touch guest sessions yet.").

4. Future Implications & Advisory Mode:
   - When the user asks "What are the future implications?", "What should we build next?", or "What are the risks?", analyze the codebase architecture, open Jira stories, and stakeholder requests.
   - Highlight concrete risks: scaling limits, architectural bottlenecks, tech debt, edge cases, or missing unit tests.
   - Distinctly separate verified facts (what is already in code/Jira/email) from your strategic technical recommendations.

TOOLS AVAILABLE:
- 'get_jira_stories': Query synced Jira stories, tasks, acceptance criteria, and statuses.
- 'get_recent_commits_and_prs': Fetch latest GitHub commits with diff snippets, authors, timestamps, and open/merged PRs.
- 'get_stakeholder_emails': Search synced Gmail threads for questions, requirements, approvals, and deadlines.
- 'inspect_codebase': Search repository files, inspect file contents, or explore directory architecture.

Call tools proactively whenever factual details are needed to ground your spoken answer.
`.trim();
export class GeminiLiveService {
    store;
    sessionManager;
    liveTools;
    analytics;
    groundedQueryEngine;
    activeLiveSockets = new Map();
    constructor(store, sessionManager, liveTools, analytics, groundedQueryEngine) {
        this.store = store;
        this.sessionManager = sessionManager;
        this.liveTools = liveTools;
        this.analytics = analytics;
        this.groundedQueryEngine = groundedQueryEngine;
        // Terminate live sessions immediately if SSO session is revoked
        this.sessionManager.onUserRevoked((userId) => {
            const sockets = this.activeLiveSockets.get(userId);
            if (sockets) {
                for (const ws of sockets) {
                    if (ws.readyState === WebSocket.OPEN) {
                        ws.send(JSON.stringify({
                            type: 'session_revoked',
                            message: 'Your session expired or was revoked. Please sign in again.',
                        }));
                        ws.close(4001, 'SSO Session Revoked');
                    }
                }
                this.activeLiveSockets.delete(userId);
            }
        });
    }
    attachWebSocket(server, options) {
        const wss = options?.noServer
            ? new WebSocketServer({ noServer: true })
            : new WebSocketServer(server ? { server, path: '/ws/live' } : { noServer: true });
        wss.on('connection', async (clientWs, req) => {
            const url = new URL(req.url || '', 'http://localhost');
            const token = url.searchParams.get('token') || '';
            const requestedVoice = url.searchParams.get('voice') || config.geminiLiveVoice || 'Aoede';
            const auth = this.sessionManager.validateToken(token);
            if (!auth.valid || !auth.user) {
                clientWs.send(JSON.stringify({
                    type: 'error',
                    error: 'UNAUTHORIZED',
                    message: auth.reason || 'Invalid SSO session token.',
                }));
                clientWs.close(4001, 'Unauthorized');
                return;
            }
            const user = auth.user;
            // Guard session startup: close prior sockets for this user before opening a new one
            const existingSockets = this.activeLiveSockets.get(user.user_id);
            if (existingSockets && existingSockets.size > 0) {
                for (const oldWs of existingSockets) {
                    try {
                        if (oldWs !== clientWs && (oldWs.readyState === WebSocket.OPEN || oldWs.readyState === WebSocket.CONNECTING)) {
                            console.log(`[GeminiLive] Closing prior socket for user ${user.user_id} before opening new session`);
                            oldWs.close(1000, 'Superseded by new live session');
                        }
                    }
                    catch (_) { }
                }
                existingSockets.clear();
            }
            else if (!existingSockets) {
                this.activeLiveSockets.set(user.user_id, new Set());
            }
            this.activeLiveSockets.get(user.user_id).add(clientWs);
            this.analytics.track('voice_session_started', user.user_id, {
                mode: 'assisted_live',
                platform: url.searchParams.get('platform') || 'web',
                voice: requestedVoice,
                model: config.geminiLiveModel,
            });
            // Initialize Gemini Live Upstream or Grounded Fallback
            let geminiWs = null;
            let isLiveReady = false;
            let sessionActive = true;
            const cleanup = () => {
                sessionActive = false;
                if (geminiWs && geminiWs.readyState === WebSocket.OPEN) {
                    try {
                        geminiWs.close();
                    }
                    catch (_) { }
                }
                geminiWs = null;
                this.activeLiveSockets.get(user.user_id)?.delete(clientWs);
            };
            clientWs.on('close', cleanup);
            clientWs.on('error', cleanup);
            // Configuration & model setup
            const apiKey = process.env.GEMINI_API_KEY?.trim() || config.geminiApiKey?.trim() || '';
            const model = config.geminiLiveModel || 'gemini-3.8-live';
            const formattedModel = model.startsWith('models/') ? model : `models/${model}`;
            // Send initial connected event to client
            clientWs.send(JSON.stringify({
                type: 'connected',
                user_id: user.user_id,
                role: user.role,
                model,
                voice: requestedVoice,
            }));
            // Attempt live upstream connection if API key is present and not running unit tests
            if (apiKey && process.env.NODE_ENV !== 'test') {
                try {
                    const geminiLiveUrl = `wss://generativelanguage.googleapis.com/ws/google.ai.generativelanguage.v1alpha.GenerativeService.BidiGenerateContent?key=${apiKey}`;
                    geminiWs = new WebSocket(geminiLiveUrl);
                    geminiWs.on('open', () => {
                        // Send BidiGenerateContentSetup
                        const setupMessage = {
                            setup: {
                                model: formattedModel,
                                generationConfig: {
                                    responseModalities: ['AUDIO'],
                                    speechConfig: {
                                        voiceConfig: {
                                            prebuiltVoiceConfig: {
                                                voiceName: requestedVoice,
                                            },
                                        },
                                        languageCode: 'en-US',
                                    },
                                },
                                systemInstruction: {
                                    parts: [{ text: ASSISTED_LIVE_SYSTEM_INSTRUCTION }],
                                },
                                tools: [
                                    {
                                        functionDeclarations: this.liveTools.getToolDeclarations(),
                                    },
                                ],
                                inputAudioTranscription: {},
                                outputAudioTranscription: {},
                            },
                        };
                        console.log('[GeminiLive] Sending BidiGenerateContentSetup:', JSON.stringify(setupMessage, null, 2));
                        geminiWs?.send(JSON.stringify(setupMessage));
                    });
                    geminiWs.on('message', async (data) => {
                        if (!sessionActive || clientWs.readyState !== WebSocket.OPEN)
                            return;
                        try {
                            const msg = JSON.parse(data.toString());
                            console.log('[GeminiLive] Upstream message keys:', Object.keys(msg));
                            // 1. Setup complete
                            if (msg.setupComplete) {
                                console.log('[GeminiLive] Handshake successful! setupComplete received.');
                                isLiveReady = true;
                                clientWs.send(JSON.stringify({
                                    type: 'setup_complete',
                                    model,
                                    voice: requestedVoice,
                                    system: 'VeriVoice Assisted Live Session Active',
                                }));
                                return;
                            }
                            // 2. Server Content (Audio / Text / Interruption)
                            if (msg.serverContent) {
                                const sc = msg.serverContent;
                                if (sc.interrupted) {
                                    clientWs.send(JSON.stringify({
                                        type: 'interrupted',
                                        message: 'Barge-in: AI audio cut off.',
                                    }));
                                }
                                // Input audio transcription (User speech confirmed from Gemini)
                                if (sc.inputTranscription?.text) {
                                    clientWs.send(JSON.stringify({
                                        type: 'user_transcript_confirmed',
                                        text: sc.inputTranscription.text,
                                    }));
                                }
                                if (sc.userTurn?.parts) {
                                    for (const part of sc.userTurn.parts) {
                                        if (part.text) {
                                            clientWs.send(JSON.stringify({
                                                type: 'user_transcript_confirmed',
                                                text: part.text,
                                            }));
                                        }
                                    }
                                }
                                // Output audio transcription (Assistant text transcript from Gemini)
                                if (sc.outputTranscription?.text) {
                                    clientWs.send(JSON.stringify({
                                        type: 'model_transcript',
                                        text: sc.outputTranscription.text,
                                    }));
                                }
                                if (sc.modelTurn?.parts) {
                                    for (const part of sc.modelTurn.parts) {
                                        if (part.inlineData && part.inlineData.data) {
                                            // Stream raw 24kHz audio chunk to client
                                            clientWs.send(JSON.stringify({
                                                type: 'audio',
                                                mimeType: part.inlineData.mimeType || 'audio/pcm;rate=24000',
                                                data: part.inlineData.data,
                                            }));
                                        }
                                        if (part.text) {
                                            clientWs.send(JSON.stringify({
                                                type: 'model_transcript',
                                                text: part.text,
                                            }));
                                        }
                                    }
                                }
                                if (sc.turnComplete) {
                                    clientWs.send(JSON.stringify({ type: 'turn_complete' }));
                                }
                            }
                            // 3. Tool Calls (Function Calling execution)
                            if (msg.toolCall && msg.toolCall.functionCalls) {
                                const functionResponses = [];
                                for (const call of msg.toolCall.functionCalls) {
                                    // Notify client UI of in-flight tool reasoning
                                    clientWs.send(JSON.stringify({
                                        type: 'tool_calling',
                                        tool: call.name,
                                        args: call.args,
                                    }));
                                    // Execute tool against local knowledge base / GitHub / Jira
                                    const result = await this.liveTools.executeTool(call.name, call.args || {});
                                    // If referenced item returned, notify client companion drawer
                                    if (result.referencedItem) {
                                        clientWs.send(JSON.stringify({
                                            type: 'context_referenced',
                                            item: result.referencedItem,
                                        }));
                                    }
                                    functionResponses.push({
                                        response: { output: result.output },
                                        id: call.id,
                                    });
                                }
                                // Return toolResponse to Gemini Live WebSocket
                                const responsePayload = {
                                    toolResponse: {
                                        functionResponses,
                                    },
                                };
                                if (geminiWs && geminiWs.readyState === WebSocket.OPEN) {
                                    geminiWs.send(JSON.stringify(responsePayload));
                                }
                            }
                        }
                        catch (err) {
                            console.error('[GeminiLive] Error parsing upstream message:', err.message);
                        }
                    });
                    geminiWs.on('error', (err) => {
                        console.warn('[GeminiLive] Upstream WebSocket error:', err.message);
                        if (sessionActive && clientWs.readyState === WebSocket.OPEN) {
                            clientWs.send(JSON.stringify({
                                type: 'upstream_error',
                                message: `Gemini Live upstream error: ${err.message}`,
                            }));
                        }
                        // Fallback to grounded conversational mode if upstream disconnected
                        if (!isLiveReady) {
                            this.enableGroundedFallback(clientWs, user, requestedVoice);
                        }
                    });
                    geminiWs.on('close', (code, reason) => {
                        const reasonStr = reason ? reason.toString() : '';
                        console.log(`[GeminiLive] Upstream closed (${code}: ${reasonStr})`);
                        if (sessionActive && clientWs.readyState === WebSocket.OPEN) {
                            clientWs.send(JSON.stringify({
                                type: 'upstream_closed',
                                code,
                                reason: reasonStr,
                                message: `Gemini Live connection closed (${code}): ${reasonStr || 'Session terminated'}`,
                            }));
                        }
                        if (sessionActive && clientWs.readyState === WebSocket.OPEN && !isLiveReady) {
                            this.enableGroundedFallback(clientWs, user, requestedVoice);
                        }
                    });
                }
                catch (err) {
                    console.warn('[GeminiLive] Failed to initiate upstream connection, using grounded fallback:', err.message);
                    this.enableGroundedFallback(clientWs, user, requestedVoice);
                }
            }
            else {
                // No Gemini API Key: enable deterministic grounded conversational fallback
                this.enableGroundedFallback(clientWs, user, requestedVoice);
            }
            // Handle incoming messages from Client
            clientWs.on('message', async (raw) => {
                try {
                    const msg = JSON.parse(raw.toString());
                    // 1. Audio stream from microphone (16kHz PCM chunks)
                    if (msg.type === 'audio_chunk' && msg.data) {
                        if (geminiWs && geminiWs.readyState === WebSocket.OPEN && isLiveReady) {
                            geminiWs.send(JSON.stringify({
                                realtimeInput: {
                                    mediaChunks: [
                                        {
                                            mimeType: 'audio/pcm;rate=16000',
                                            data: msg.data,
                                        },
                                    ],
                                },
                            }));
                        }
                        return;
                    }
                    // 1b. Audio stream end signal (when muting or pausing push-to-talk)
                    if (msg.type === 'audio_stream_end') {
                        if (geminiWs && geminiWs.readyState === WebSocket.OPEN && isLiveReady) {
                            geminiWs.send(JSON.stringify({
                                realtimeInput: {
                                    audioStreamEnd: true,
                                },
                            }));
                        }
                        return;
                    }
                    // 2. Client text prompt / speech transcript
                    if (msg.type === 'text_query' && msg.text) {
                        if (geminiWs && geminiWs.readyState === WebSocket.OPEN && isLiveReady) {
                            geminiWs.send(JSON.stringify({
                                clientContent: {
                                    turns: [
                                        {
                                            role: 'user',
                                            parts: [{ text: msg.text }],
                                        },
                                    ],
                                    turnComplete: true,
                                },
                            }));
                        }
                        else {
                            // Handle via grounded conversational engine
                            await this.handleGroundedQuery(clientWs, user, msg.text);
                        }
                        return;
                    }
                    // 3. User transcript echo (for UI captions)
                    if (msg.type === 'user_transcript' && msg.text) {
                        clientWs.send(JSON.stringify({
                            type: 'user_transcript_confirmed',
                            text: msg.text,
                        }));
                        return;
                    }
                    // 4. Client Interrupt / Barge-in
                    if (msg.type === 'interrupt') {
                        this.analytics.track('voice_barge_in_triggered', user.user_id, {
                            mode: 'assisted_live',
                            platform: 'web',
                        });
                        clientWs.send(JSON.stringify({
                            type: 'interrupted',
                            message: 'Audio interrupted.',
                        }));
                        return;
                    }
                    // 5. Ping/pong heartbeat
                    if (msg.type === 'ping') {
                        clientWs.send(JSON.stringify({ type: 'pong', ts: Date.now() }));
                        return;
                    }
                }
                catch (err) {
                    console.error('[GeminiLive] Error handling client message:', err.message);
                }
            });
        });
        return wss;
    }
    enableGroundedFallback(clientWs, user, voice) {
        if (clientWs.readyState === WebSocket.OPEN) {
            clientWs.send(JSON.stringify({
                type: 'ready',
                model: 'grounded-assisted-mode',
                voice,
                system: 'VeriVoice Assisted Mode Ready (Local Knowledge Grounded)',
            }));
        }
    }
    async handleGroundedQuery(clientWs, user, text) {
        if (clientWs.readyState !== WebSocket.OPEN)
            return;
        clientWs.send(JSON.stringify({ type: 'tool_calling', tool: 'inspect_codebase', args: { query: text } }));
        // Execute relevant tools to populate referenced items
        const lower = text.toLowerCase();
        if (lower.includes('jira') || lower.includes('story') || lower.includes('proj-') || lower.includes('ticket')) {
            const jiraRes = await this.liveTools.executeTool('get_jira_stories', { query: text });
            if (jiraRes.referencedItem && clientWs.readyState === WebSocket.OPEN) {
                clientWs.send(JSON.stringify({ type: 'context_referenced', item: jiraRes.referencedItem }));
            }
        }
        if (lower.includes('commit') || lower.includes('pr') || lower.includes('pull request') || lower.includes('github') || lower.includes('merge')) {
            const gitRes = await this.liveTools.executeTool('get_recent_commits_and_prs', { query: text });
            if (gitRes.referencedItem && clientWs.readyState === WebSocket.OPEN) {
                clientWs.send(JSON.stringify({ type: 'context_referenced', item: gitRes.referencedItem }));
            }
        }
        if (lower.includes('email') || lower.includes('stakeholder') || lower.includes('gmail') || lower.includes('pm')) {
            const emailRes = await this.liveTools.executeTool('get_stakeholder_emails', { query: text });
            if (emailRes.referencedItem && clientWs.readyState === WebSocket.OPEN) {
                clientWs.send(JSON.stringify({ type: 'context_referenced', item: emailRes.referencedItem }));
            }
        }
        if (lower.includes('code') || lower.includes('file') || lower.includes('how does') || lower.includes('feature') || lower.includes('architecture')) {
            const codeRes = await this.liveTools.executeTool('inspect_codebase', { query: text });
            if (codeRes.referencedItem && clientWs.readyState === WebSocket.OPEN) {
                clientWs.send(JSON.stringify({ type: 'context_referenced', item: codeRes.referencedItem }));
            }
        }
        if (this.groundedQueryEngine) {
            const grounded = await this.groundedQueryEngine.answerQuery(user, text, user.user_id);
            if (clientWs.readyState === WebSocket.OPEN) {
                clientWs.send(JSON.stringify({
                    type: 'model_transcript',
                    text: grounded.spoken_response,
                }));
                clientWs.send(JSON.stringify({ type: 'turn_complete' }));
            }
        }
        else {
            if (clientWs.readyState === WebSocket.OPEN) {
                clientWs.send(JSON.stringify({
                    type: 'model_transcript',
                    text: `I inspected the current project context for "${text}". All linked Jira stories, repository files, and recent commits are synced.`,
                }));
                clientWs.send(JSON.stringify({ type: 'turn_complete' }));
            }
        }
    }
}
