export class GroundedQueryEngine {
    kb;
    gemini;
    constructor(kb, gemini) {
        this.kb = kb;
        this.gemini = gemini;
    }
    async answerQuery(user, rawQuery, sessionId = 'default-session') {
        const startMs = Date.now();
        // 1. Normalize spoken query (e.g. "proj one" or "project 1" -> "PROJ-1")
        const { normalized, detectedKeys } = this.kb.normalizeQuery(rawQuery);
        // 2. Resolve implicit references using session conversation memory
        let effectiveKeys = [...detectedKeys];
        if (effectiveKeys.length === 0) {
            const priorKey = this.kb.getLatestReferencedKey(sessionId);
            if (priorKey) {
                effectiveKeys.push(priorKey);
            }
        }
        // 3. Detect negative constraints (e.g. "not about github", "don't mention pr")
        const lowerQ = normalized.toLowerCase();
        const hasNegativeGithub = /\b(not about github|no github|don't mention github|omit pr|no prs|without pr)\b/i.test(lowerQ);
        const explicitlyAsksGithubOrPr = !hasNegativeGithub &&
            /\b(pr|pull request|diff|github|commit|merged|branch|pipeline|deployment|deploy)\b/i.test(lowerQ);
        // 4. Retrieve knowledge base context
        const kbRecords = this.kb.searchKB(user, normalized, {
            explicitKeys: effectiveKeys,
            includeGithub: !hasNegativeGithub,
            limit: 6,
        });
        // 5. Retrieve recent conversation turns (last 10 turns)
        const recentTurns = this.kb.getSessionHistory(sessionId);
        const turnsContext = recentTurns
            .map((t) => `${t.role.toUpperCase()}: ${t.text}`)
            .join('\n');
        // 6. Build grounding prompt
        const kbContext = kbRecords
            .map((r, idx) => `[Source ${idx + 1}: ${r.title} (${r.sourceType})]\n${r.content}`)
            .join('\n\n---\n\n');
        const systemInstruction = `You are VeriVoice, an enterprise voice assistant answering questions for software delivery teams.
CRITICAL GROUNDING RULES:
1. Answer strictly and ONLY using the provided Knowledge Base and Recent Conversation Memory.
2. If the user's question asks for information that is NOT in the knowledge base or memory, explicitly state what is missing instead of guessing or assuming.
3. NEVER fall back to hardcoded templates such as "No GitHub PR is linked to PROJ-..." unless the user specifically asked for GitHub PR links and none exist in the KB.
4. Respect negative constraints: If the user says not to mention GitHub, PRs, or code, completely omit GitHub/PR details.
5. Provide:
   - "spoken_response": 2-4 concise, natural, conversational sentences suitable for text-to-speech voice playback. NO markdown, NO asterisks, NO URLs, and NO raw JSON.
   - "ui_response": Full, detailed answer formatted cleanly with any relevant bullet points or field breakdowns from the knowledge base.
   - "show_pr_pipeline": Set to TRUE ONLY if the user explicitly asked about PRs, GitHub, code diffs, or full pipeline deployment status. Otherwise set to FALSE.
   - "referenced_items": Array of Jira issue keys or PR references mentioned (e.g. ["PROJ-1"]).
Return strictly JSON matching:
{
  "spoken_response": string,
  "ui_response": string,
  "show_pr_pipeline": boolean,
  "referenced_items": string[]
}`;
        const prompt = `Knowledge Base Context:
${kbContext || 'No records found matching query.'}

Recent Conversation Memory:
${turnsContext || 'No prior turns.'}

User Query:
"${normalized}"`;
        // 7. Execute with LLM / fallback
        const fallbackFn = () => {
            // Deterministic grounded response when Gemini API key is not configured or fails
            if (kbRecords.length === 0) {
                const notFoundText = effectiveKeys.length > 0
                    ? `I checked our system memory for ${effectiveKeys.join(', ')}, but no matching Jira tickets or records were found in the connected workspace.`
                    : `I could not find any verified records in the knowledge base matching "${normalized}". Please check your connected Jira and GitHub integrations.`;
                return {
                    spoken_response: notFoundText,
                    ui_response: notFoundText,
                    show_pr_pipeline: false,
                    referenced_items: effectiveKeys,
                };
            }
            const top = kbRecords[0];
            const referenced = top.key ? [top.key] : effectiveKeys;
            if (top.sourceType === 'jira') {
                const status = top.metadata.status || 'In Progress';
                const assignee = top.metadata.assignee || 'Unassigned';
                const comments = (top.metadata.comments || []);
                const latestComment = comments.length > 0 ? comments[comments.length - 1] : null;
                let spoken = `${top.title} is currently ${status} and assigned to ${assignee}.`;
                if (latestComment && lowerQ.includes('comment')) {
                    spoken = `The latest comment on ${top.key} from ${latestComment.author} states: ${latestComment.body}`;
                }
                else if (lowerQ.includes('assignee') || lowerQ.includes('who is assigned')) {
                    spoken = `${top.key} is assigned to ${assignee}.`;
                }
                else if (lowerQ.includes('status')) {
                    spoken = `${top.key} status is currently ${status}.`;
                }
                let ui = `### ${top.title}\n- **Status**: ${status}\n- **Assignee**: ${assignee}\n- **Summary**: ${top.summary}\n\n${top.content}`;
                return {
                    spoken_response: spoken,
                    ui_response: ui,
                    show_pr_pipeline: explicitlyAsksGithubOrPr,
                    referenced_items: referenced,
                };
            }
            return {
                spoken_response: `${top.title}: ${top.summary}`,
                ui_response: top.content,
                show_pr_pipeline: explicitlyAsksGithubOrPr,
                referenced_items: referenced,
            };
        };
        const genRes = await this.gemini.generateJson({
            model: 'flash',
            systemInstruction,
            prompt,
            fallback: fallbackFn,
        });
        const parsed = genRes.data;
        // Enforce negative constraints on show_pr_pipeline
        let showPr = parsed.show_pr_pipeline ?? explicitlyAsksGithubOrPr;
        if (hasNegativeGithub) {
            showPr = false;
        }
        // 8. Record turn in session memory
        this.kb.recordTurn(sessionId, {
            role: 'user',
            text: normalized,
            timestamp: new Date().toISOString(),
        });
        this.kb.recordTurn(sessionId, {
            role: 'assistant',
            text: parsed.ui_response,
            spokenText: parsed.spoken_response,
            referencedKeys: parsed.referenced_items,
            timestamp: new Date().toISOString(),
        });
        return {
            spoken_response: parsed.spoken_response,
            ui_response: parsed.ui_response,
            show_pr_pipeline: showPr,
            referenced_items: parsed.referenced_items || [],
            kb_sources: kbRecords.map((r) => ({
                id: r.id,
                title: r.title,
                sourceType: r.sourceType,
                url: r.url,
            })),
            engine: genRes.engine,
            latency_ms: Date.now() - startMs,
        };
    }
}
