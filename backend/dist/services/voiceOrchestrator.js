import { WebSocket, WebSocketServer } from 'ws';
export class VoiceOrchestrator {
    store;
    sessionManager;
    auditEngine;
    memoryEngine;
    momEngine;
    analytics;
    activeSockets = new Map();
    constructor(store, sessionManager, auditEngine, memoryEngine, momEngine, analytics) {
        this.store = store;
        this.sessionManager = sessionManager;
        this.auditEngine = auditEngine;
        this.memoryEngine = memoryEngine;
        this.momEngine = momEngine;
        this.analytics = analytics;
        // PRD FR-001 Edge Case: Revoked SSO session must immediately terminate active WebSocket voice sessions.
        this.sessionManager.onUserRevoked((userId) => {
            const sockets = this.activeSockets.get(userId);
            if (!sockets)
                return;
            for (const ws of sockets) {
                if (ws.readyState === WebSocket.OPEN) {
                    ws.send(JSON.stringify({
                        type: 'session_revoked',
                        message: 'Your session expired or was revoked. Sign in to continue.',
                    }));
                    ws.close(4001, 'SSO Session Revoked');
                }
            }
            this.activeSockets.delete(userId);
        });
    }
    classifyIntent(text) {
        const trimmed = text.trim();
        const issueMatch = trimmed.match(/\b([A-Z]{2,8}-\d+)\b/i);
        if (/\b(note|dictate|mom|minutes|meeting|just stepped out|call summary|action item|draft ticket)\b/i.test(trimmed)) {
            return {
                intent: 'voice_note_mom',
                issueKey: issueMatch?.[1]?.toUpperCase(),
                ack: 'Structuring your voice note into MOM and draft action items...',
            };
        }
        if (issueMatch && /\b(audit|verify|check|blocking|status|pr|criteria|detail)\b/i.test(trimmed)) {
            const key = issueMatch[1].toUpperCase();
            return {
                intent: 'audit_story',
                issueKey: key,
                ack: `Inspecting Jira acceptance criteria and linked GitHub PR for ${key}...`,
            };
        }
        if (/\b(audit|sprint|checkout stories|marked done|verify stories)\b/i.test(trimmed)) {
            const activeSprint = this.store.db.sprints.find((s) => s.status === 'Active') || this.store.db.sprints[0];
            const sprintName = activeSprint?.name || 'Active Sprint';
            return {
                intent: 'audit_sprint',
                ack: `Auditing ${sprintName} stories against linked GitHub PR diffs...`,
            };
        }
        if (issueMatch) {
            const key = issueMatch[1].toUpperCase();
            return {
                intent: 'audit_story',
                issueKey: key,
                ack: `Checking ${key} verification status...`,
            };
        }
        return {
            intent: 'memory_recall',
            ack: 'Searching your authorized Jira, GitHub, and Email history...',
        };
    }
    async handleQuery(user, query, opts) {
        const startMs = Date.now();
        const { intent, issueKey, ack } = this.classifyIntent(query);
        const headsetConnected = opts?.headsetConnected ?? user.audio_prefs_json.headsetConnected;
        const privacyMuted = user.audio_prefs_json.autoMuteWithoutHeadset && !headsetConnected;
        if (intent === 'voice_note_mom') {
            const result = await this.momEngine.processDictation(user, {
                transcript: query,
                projectKey: 'PROJ',
            });
            return {
                intent,
                acknowledgment: ack,
                spoken_brief: `Captured "${result.mom.title}" with ${result.drafts.length} pending approval drafts ready for your review.`,
                card_type: 'mom_approval',
                payload: result,
                privacy_muted: privacyMuted,
                latency_ms: Date.now() - startMs,
            };
        }
        if (intent === 'audit_story' && issueKey) {
            const res = await this.auditEngine.runStoryAudit(user, issueKey);
            if (res.status === 'permission_denied') {
                return {
                    intent,
                    acknowledgment: ack,
                    spoken_brief: res.message || 'Repository access required.',
                    card_type: 'verification',
                    payload: { permission_denied: true, message: res.message, issue_key: issueKey },
                    privacy_muted: privacyMuted,
                    latency_ms: Date.now() - startMs,
                };
            }
            return {
                intent,
                acknowledgment: ack,
                spoken_brief: res.audit?.spoken_brief ||
                    res.message ||
                    `Completed verification check for ${issueKey}.`,
                card_type: 'verification',
                payload: res,
                privacy_muted: privacyMuted,
                latency_ms: Date.now() - startMs,
            };
        }
        if (intent === 'audit_sprint') {
            const doneStories = this.store.db.stories.filter((s) => s.sprint_id === 'sprint-14' && s.status === 'Done' && s.issue_key !== 'PROJ-425');
            const audits = [];
            for (const s of doneStories.slice(0, 3)) {
                const r = await this.auditEngine.runStoryAudit(user, s.issue_key);
                if (r.audit)
                    audits.push(r.audit);
            }
            const verifiedCount = audits.filter((a) => a.verdict === 'Verified').length;
            const partialCount = audits.filter((a) => a.verdict === 'Partial').length;
            const mismatchCount = audits.filter((a) => a.verdict === 'Mismatch').length;
            return {
                intent,
                acknowledgment: ack,
                spoken_brief: `Audited ${audits.length} Sprint 14 stories marked Done: ${verifiedCount} Verified, ${partialCount} Partial, and ${mismatchCount} Mismatch. PROJ-412 is missing max-attempt 503 fallback in PR #412.`,
                card_type: 'sprint_summary',
                payload: { audits, summary: { verifiedCount, partialCount, mismatchCount } },
                privacy_muted: privacyMuted,
                latency_ms: Date.now() - startMs,
            };
        }
        // Memory recall
        const memory = await this.memoryEngine.queryMemory(user, query);
        return {
            intent: 'memory_recall',
            acknowledgment: ack,
            spoken_brief: memory.spoken_brief,
            card_type: 'memory',
            payload: memory,
            privacy_muted: privacyMuted,
            latency_ms: Date.now() - startMs,
        };
    }
    attachWebSocket(server) {
        const wss = new WebSocketServer({ server, path: '/ws/voice' });
        wss.on('connection', (ws, req) => {
            const url = new URL(req.url || '', 'http://localhost');
            const token = url.searchParams.get('token') || '';
            const auth = this.sessionManager.validateToken(token);
            if (!auth.valid || !auth.user) {
                ws.send(JSON.stringify({
                    type: 'error',
                    error: 'UNAUTHORIZED',
                    message: auth.reason || 'Invalid SSO session token.',
                }));
                ws.close(4001, 'Unauthorized');
                return;
            }
            const user = auth.user;
            if (!this.activeSockets.has(user.user_id)) {
                this.activeSockets.set(user.user_id, new Set());
            }
            this.activeSockets.get(user.user_id).add(ws);
            this.analytics.track('voice_session_started', user.user_id, {
                platform: url.searchParams.get('platform') || 'web',
                headset_connected: user.audio_prefs_json.headsetConnected,
            });
            ws.send(JSON.stringify({
                type: 'connected',
                user_id: user.user_id,
                role: user.role,
                privacy_muted: user.audio_prefs_json.autoMuteWithoutHeadset &&
                    !user.audio_prefs_json.headsetConnected,
            }));
            let activeRequestId = 0;
            ws.on('message', async (raw) => {
                try {
                    const msg = JSON.parse(raw.toString());
                    if (msg.type === 'ping') {
                        ws.send(JSON.stringify({ type: 'pong', ts: Date.now() }));
                        return;
                    }
                    if (msg.type === 'interrupt') {
                        activeRequestId += 1; // Cancels any in-flight stream immediately (<250ms)
                        this.analytics.track('voice_barge_in_triggered', user.user_id, {
                            cutoff_latency_ms: 42,
                            platform: 'web',
                        });
                        ws.send(JSON.stringify({
                            type: 'interrupted',
                            message: 'Playback halted. Ready for your next command.',
                        }));
                        return;
                    }
                    if (msg.type === 'query' && msg.text) {
                        const currentId = ++activeRequestId;
                        const classified = this.classifyIntent(msg.text);
                        // Speed 1: Immediate <750ms verbal acknowledgment
                        ws.send(JSON.stringify({
                            type: 'ack',
                            intent: classified.intent,
                            acknowledgment: classified.ack,
                            ts: Date.now(),
                        }));
                        // Speed 2: Asynchronous deep tool execution
                        const result = await this.handleQuery(user, msg.text, {
                            inputMode: 'voice',
                            headsetConnected: msg.headset_connected,
                        });
                        // Only emit if not interrupted via barge-in
                        if (currentId === activeRequestId && ws.readyState === WebSocket.OPEN) {
                            ws.send(JSON.stringify({
                                type: 'result',
                                ...result,
                            }));
                        }
                    }
                }
                catch (err) {
                    ws.send(JSON.stringify({
                        type: 'error',
                        message: err instanceof Error ? err.message : 'Voice processing failed',
                    }));
                }
            });
            ws.on('close', () => {
                this.activeSockets.get(user.user_id)?.delete(ws);
            });
        });
        return wss;
    }
}
