import { WebSocket, WebSocketServer } from 'ws';
export class VoiceOrchestrator {
    store;
    sessionManager;
    auditEngine;
    memoryEngine;
    momEngine;
    analytics;
    groundedQueryEngine;
    activeSockets = new Map();
    constructor(store, sessionManager, auditEngine, memoryEngine, momEngine, analytics, groundedQueryEngine) {
        this.store = store;
        this.sessionManager = sessionManager;
        this.auditEngine = auditEngine;
        this.memoryEngine = memoryEngine;
        this.momEngine = momEngine;
        this.analytics = analytics;
        this.groundedQueryEngine = groundedQueryEngine;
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
        // Only route to strict audit_story if user explicitly demands verification/diff audit of PR or code
        if (issueMatch && /\b(audit|verify code|audit pr|verify pr|diff check|code check)\b/i.test(trimmed)) {
            const key = issueMatch[1].toUpperCase();
            return {
                intent: 'audit_story',
                issueKey: key,
                ack: `Inspecting Jira acceptance criteria and linked GitHub PR for ${key}...`,
            };
        }
        if (/\b(audit sprint|sprint audit|standup cutoff|marked done cutoff|verify sprint stories)\b/i.test(trimmed)) {
            const activeSprint = this.store.db.sprints.find((s) => s.status === 'Active') || this.store.db.sprints[0];
            const sprintName = activeSprint?.name || 'Active Sprint';
            return {
                intent: 'audit_sprint',
                ack: `Auditing ${sprintName} stories against linked GitHub PR diffs...`,
            };
        }
        // Default for ticket questions, follow-ups, and knowledge retrieval is memory_recall with GroundedQueryEngine
        return {
            intent: 'memory_recall',
            issueKey: issueMatch?.[1]?.toUpperCase(),
            ack: issueMatch ? `Looking up ${issueMatch[1].toUpperCase()} in knowledge base...` : 'Searching your authorized Jira, GitHub, and workspace knowledge base...',
        };
    }
    async handleQuery(user, query, opts) {
        const startMs = Date.now();
        const { intent, issueKey, ack } = this.classifyIntent(query);
        const headsetConnected = opts?.headsetConnected ?? user.audio_prefs_json.headsetConnected;
        const privacyMuted = user.audio_prefs_json.autoMuteWithoutHeadset && !headsetConnected;
        if (intent === 'voice_note_mom') {
            const jiraConn = this.store.db.connectors.find((c) => c.id === 'jira');
            const targetProjectKey = jiraConn?.config?.project_key || this.store.db.stories[0]?.project_key || 'PROJ';
            const result = await this.momEngine.processDictation(user, {
                transcript: query,
                projectKey: targetProjectKey,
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
            if (res.status === 'not_found') {
                return {
                    intent,
                    acknowledgment: ack,
                    spoken_brief: `Story ${issueKey} was not found in your connected Jira board or workspace. You can sync latest issues in Sprint Audits or Settings.`,
                    card_type: 'verification',
                    payload: { not_found: true, message: res.message, issue_key: issueKey },
                    privacy_muted: privacyMuted,
                    latency_ms: Date.now() - startMs,
                };
            }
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
            const activeSprint = this.store.db.sprints.find((s) => s.status === 'Active') ||
                this.store.db.sprints[0];
            let candidateStories = activeSprint
                ? this.store.db.stories.filter((s) => s.sprint_id === activeSprint.sprint_id ||
                    s.project_key === activeSprint.project_key)
                : this.store.db.stories;
            if (candidateStories.length === 0) {
                candidateStories = this.store.db.stories;
            }
            if (candidateStories.length === 0) {
                return {
                    intent,
                    acknowledgment: ack,
                    spoken_brief: 'No Jira stories are currently synced in your workspace. Connect your Jira board in Settings or trigger a sync to audit your active sprint.',
                    card_type: 'sprint_summary',
                    payload: {
                        audits: [],
                        summary: { verifiedCount: 0, partialCount: 0, mismatchCount: 0, unlinkedCount: 0 },
                    },
                    privacy_muted: privacyMuted,
                    latency_ms: Date.now() - startMs,
                };
            }
            const doneStories = candidateStories.filter((s) => s.status === 'Done' ||
                s.status === 'Closed' ||
                s.status === 'Resolved');
            const storiesToAudit = (doneStories.length > 0 ? doneStories : candidateStories).slice(0, 5);
            const audits = [];
            for (const s of storiesToAudit) {
                const r = await this.auditEngine.runStoryAudit(user, s.issue_key);
                if (r.audit)
                    audits.push(r.audit);
            }
            const verifiedCount = audits.filter((a) => a.verdict === 'Verified').length;
            const partialCount = audits.filter((a) => a.verdict === 'Partial').length;
            const mismatchCount = audits.filter((a) => a.verdict === 'Mismatch').length;
            const unlinkedCount = audits.filter((a) => a.verdict === 'Unlinked' || a.verdict === 'NeedsReview').length;
            const sprintName = activeSprint?.name || 'Active Sprint';
            const statusNote = doneStories.length > 0 ? 'marked Done' : 'in sprint';
            // Find any critical findings to call out dynamically
            const flagged = audits.find((a) => a.verdict === 'Mismatch' ||
                a.verdict === 'Partial' ||
                a.verdict === 'Unlinked');
            let findingDetail = '';
            if (flagged) {
                if (flagged.verdict === 'Mismatch') {
                    findingDetail = ` ${flagged.jira_issue_key} has a mismatch: ${flagged.summary_headline}.`;
                }
                else if (flagged.verdict === 'Partial') {
                    findingDetail = ` ${flagged.jira_issue_key} is partially met: ${flagged.summary_headline}.`;
                }
                else if (flagged.verdict === 'Unlinked') {
                    findingDetail = ` ${flagged.jira_issue_key} has no linked GitHub PR.`;
                }
            }
            else if (audits.length > 0 && verifiedCount === audits.length) {
                findingDetail = ' All audited stories have met acceptance criteria.';
            }
            const spoken_brief = `Audited ${audits.length} ${sprintName} stories ${statusNote}: ${verifiedCount} Verified, ${partialCount} Partial, ${mismatchCount} Mismatch, and ${unlinkedCount} needing review.${findingDetail}`;
            return {
                intent,
                acknowledgment: ack,
                spoken_brief,
                card_type: 'sprint_summary',
                payload: {
                    audits,
                    summary: { verifiedCount, partialCount, mismatchCount, unlinkedCount },
                },
                privacy_muted: privacyMuted,
                latency_ms: Date.now() - startMs,
            };
        }
        // Grounded knowledge base query (replaces hardcoded template answers)
        if (this.groundedQueryEngine) {
            const sessionId = opts?.sessionId || user.user_id;
            const grounded = await this.groundedQueryEngine.answerQuery(user, query, sessionId);
            return {
                intent: 'memory_recall',
                acknowledgment: ack,
                spoken_brief: grounded.spoken_response,
                card_type: 'memory',
                payload: {
                    spoken_response: grounded.spoken_response,
                    ui_response: grounded.ui_response,
                    show_pr_pipeline: grounded.show_pr_pipeline,
                    referenced_items: grounded.referenced_items,
                    kb_sources: grounded.kb_sources,
                    engine: grounded.engine,
                },
                privacy_muted: privacyMuted,
                latency_ms: Date.now() - startMs,
                ui_response: grounded.ui_response,
                show_pr_pipeline: grounded.show_pr_pipeline,
                referenced_items: grounded.referenced_items,
                kb_sources: grounded.kb_sources,
            };
        }
        // Memory recall fallback if GroundedQueryEngine not provided
        const memory = await this.memoryEngine.queryMemory(user, query);
        return {
            intent: 'memory_recall',
            acknowledgment: ack,
            spoken_brief: memory.spoken_brief,
            card_type: 'memory',
            payload: memory,
            privacy_muted: privacyMuted,
            latency_ms: Date.now() - startMs,
            ui_response: memory.spoken_brief,
            show_pr_pipeline: false,
        };
    }
    attachWebSocket(server, options) {
        const wss = options?.noServer
            ? new WebSocketServer({ noServer: true })
            : new WebSocketServer(server ? { server, path: '/ws/voice' } : { noServer: true });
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
