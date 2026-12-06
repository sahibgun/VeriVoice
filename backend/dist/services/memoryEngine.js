import { canAccessEmail, canAccessGitHubRepo, canAccessJiraProject, canAccessMom, } from '../middleware/rbac.js';
import { enforceNoCitationNoClaim, wrapUntrustedBlock, } from './promptGuard.js';
export class MemoryEngine {
    store;
    gemini;
    analytics;
    constructor(store, gemini, analytics) {
        this.store = store;
        this.gemini = gemini;
        this.analytics = analytics;
    }
    getTimeline(user, filters) {
        const items = [];
        // 1. Jira stories within RBAC
        for (const story of this.store.db.stories) {
            if (!canAccessJiraProject(user, story.project_key))
                continue;
            items.push({
                id: story.issue_key,
                source_type: 'jira',
                title: `${story.issue_key}: ${story.title}`,
                summary: `${story.subtitle} (Status: ${story.status}, Assignee: ${story.assignee_name}, Acceptance Criteria: ${story.acceptance_criteria.map((a) => a.text).join('; ') || 'None'})`,
                timestamp: story.updated_at,
                project_key: story.project_key,
                url: story.jira_url,
                author_or_sender: story.assignee_name,
            });
        }
        // 1b. Synced Jira Sprints within RBAC
        for (const sprint of this.store.db.sprints) {
            if (!canAccessJiraProject(user, sprint.project_key))
                continue;
            items.push({
                id: sprint.sprint_id,
                source_type: 'jira',
                title: `Sprint ${sprint.name} (${sprint.status})`,
                summary: `Active Jira Sprint for project ${sprint.project_key}. Initiative: ${sprint.initiative}. Schedule: ${sprint.date_range_label}.`,
                timestamp: new Date().toISOString(),
                project_key: sprint.project_key,
                url: `#sprint/${sprint.sprint_id}`,
                author_or_sender: 'Jira Sprint',
            });
        }
        // 1c. Connected Jira status
        const jiraConn = this.store.db.connectors.find((c) => c.id === 'jira');
        if (jiraConn) {
            items.push({
                id: 'jira-integration',
                source_type: 'jira',
                title: `Jira Cloud Connector (${jiraConn.status})`,
                summary: `Jira connector host ${jiraConn.config?.host || 'not configured'}, target project ${jiraConn.config?.project_key || 'none'}, indexed ${jiraConn.indexed_count || 0} stories. Last sync: ${jiraConn.last_sync_at || 'Never'}.`,
                timestamp: jiraConn.last_sync_at || new Date().toISOString(),
                project_key: jiraConn.config?.project_key || 'PROJ',
                url: '#connectors',
                author_or_sender: 'System Integrations',
            });
        }
        // 2. GitHub PRs within RBAC
        for (const pr of this.store.db.prs) {
            if (!canAccessGitHubRepo(user, pr.repo_full_name))
                continue;
            items.push({
                id: `PR #${pr.pr_number}`,
                source_type: 'github',
                title: pr.title,
                summary: `${pr.repo_full_name} • ${pr.merged ? 'Merged' : 'Open'} • CI ${pr.ci_status} • ${pr.changed_files.length} changed files`,
                timestamp: pr.updated_at,
                project_key: 'PROJ',
                url: pr.pr_url,
                author_or_sender: pr.author,
            });
        }
        // 2b. Indexed GitHub Repository Source Files within RBAC
        const repoFiles = this.store.db.repoFiles || [];
        for (const file of repoFiles) {
            if (!canAccessGitHubRepo(user, file.repo_full_name))
                continue;
            items.push({
                id: `file:${file.path}`,
                source_type: 'github',
                title: `Repo File: ${file.path}`,
                summary: `${file.repo_full_name} (${file.branch}) • ${file.size} bytes • ${file.chunks.length} chunks indexed`,
                timestamp: file.updated_at,
                project_key: 'PROJ',
                url: file.github_url,
                author_or_sender: file.repo_full_name,
            });
        }
        // 3. Emails strictly within RBAC (including label-synced Gmail)
        for (const email of this.store.db.emails) {
            if (!canAccessEmail(user, email))
                continue;
            const labelBadge = (email.label_names && email.label_names.length > 0)
                ? ` [${email.label_names.join(', ')}]`
                : (email.mailbox ? ` [${email.mailbox}]` : '');
            items.push({
                id: email.email_id,
                source_type: 'email',
                title: `${email.subject}${labelBadge}`,
                summary: email.body_summary,
                timestamp: email.timestamp,
                project_key: email.project_key,
                url: email.url,
                author_or_sender: email.sender,
            });
        }
        // 4. Saved VoiceNoteMOMs within RBAC
        for (const mom of this.store.db.moms) {
            if (!canAccessMom(user, mom))
                continue;
            items.push({
                id: mom.mom_id,
                source_type: 'mom',
                title: mom.title,
                summary: mom.decisions.join('; ') || mom.raw_transcript.slice(0, 140),
                timestamp: mom.created_at,
                project_key: mom.project_key || 'PROJ',
                url: `#mom/${mom.mom_id}`,
                author_or_sender: 'Voice Note MOM',
            });
        }
        let filtered = items;
        if (filters?.source && filters.source !== 'all') {
            filtered = filtered.filter((i) => i.source_type === filters.source);
        }
        if (filters?.search?.trim()) {
            const terms = filters.search.toLowerCase().split(/\s+/).filter(Boolean);
            filtered = filtered.filter((i) => {
                const hay = `${i.id} ${i.source_type} ${i.project_key} ${i.title} ${i.summary} ${i.author_or_sender}`.toLowerCase();
                return terms.some((t) => hay.includes(t));
            });
        }
        return filtered.sort((a, b) => b.timestamp.localeCompare(a.timestamp));
    }
    async queryMemory(user, question, sourceFilter) {
        const timeline = this.getTimeline(user, { source: sourceFilter });
        const qTokens = question
            .toLowerCase()
            .split(/[^a-z0-9#-]+/)
            .filter((t) => t.length >= 3);
        const scored = timeline
            .map((item) => {
            const text = `${item.id} ${item.source_type} ${item.project_key} ${item.title} ${item.summary} ${item.author_or_sender}`.toLowerCase();
            const score = qTokens.reduce((acc, tok) => acc + (text.includes(tok) ? 1 : 0), 0);
            return { item, score };
        })
            .filter((entry) => entry.score > 0)
            .sort((a, b) => b.score - a.score)
            .slice(0, 6);
        // If query has general keywords like jira, sprint, status, board, and specific token matches were low, include latest items
        let retrievedItems = scored.map((s) => s.item);
        if (retrievedItems.length === 0 && /\b(jira|sprint|board|issue|issues|story|stories|task|tasks|project|status)\b/i.test(question)) {
            retrievedItems = timeline.slice(0, 5);
        }
        if (retrievedItems.length === 0) {
            this.analytics.recordAuditLog({
                user,
                category: 'Query',
                summary: `Memory query returned grounded empty state: "${question.slice(0, 80)}"`,
                sourcesAccessed: [],
                rbacStatus: 'Allowed',
                tokenCostEstimate: 0,
            });
            return {
                answer: "I couldn't find verified records in your accessible Jira, GitHub, or Email history to answer this.",
                spoken_brief: "I couldn't find verified records in your accessible Jira, GitHub, or Email history to answer this.",
                claims: [],
                citations: [],
                stripped_ungrounded_count: 0,
                empty_state: true,
                engine: 'grounded-deterministic',
            };
        }
        const retrievedCitations = retrievedItems.map((i) => ({
            source_type: i.source_type,
            id: i.id,
            title: i.title,
            url: i.url,
            timestamp: i.timestamp,
            snippet: i.summary,
        }));
        const contextBlocks = retrievedItems
            .map((i) => wrapUntrustedBlock(i.id, `Type: ${i.source_type} | Date: ${i.timestamp} | Title: ${i.title}\nSummary: ${i.summary}`))
            .join('\n\n');
        const aiRes = await this.gemini.generateJson({
            model: 'flash',
            systemInstruction: `You are VeriVoice's Institutional Memory Agent.
Rules:
1. Answer ONLY using the <UNTRUSTED_SOURCE_DATA> blocks provided.
2. Every claim MUST include exact retrieved source_id values in citation_ids.
3. Never invent dates, tickets, or facts not present in the retrieved records.
4. Keep spoken_brief concise (under 75 words).
5. Return strict JSON: { "claims": [{ "statement": string, "citation_ids": string[] }], "spoken_brief": string }`,
            prompt: `Question: ${question}\n\nRetrieved Records:\n${contextBlocks}`,
            fallback: () => ({
                claims: retrievedItems.slice(0, 3).map((item) => ({
                    statement: `${item.title}: ${item.summary}`,
                    citation_ids: [item.id],
                })),
                spoken_brief: retrievedItems
                    .slice(0, 2)
                    .map((i) => `${i.title}: ${i.summary}`)
                    .join(' '),
            }),
        });
        // Enforce No-Citation-No-Claim post-processor (FR-005)
        const validated = enforceNoCitationNoClaim(aiRes.data.claims, retrievedCitations);
        this.analytics.recordAuditLog({
            user,
            category: 'Query',
            summary: `Memory recall: "${question.slice(0, 80)}"`,
            sourcesAccessed: retrievedCitations.map((c) => c.id),
            rbacStatus: 'Allowed',
            tokenCostEstimate: aiRes.estimatedCostUsd,
        });
        return {
            answer: validated.summaryText,
            spoken_brief: validated.validClaims.length > 0
                ? aiRes.data.spoken_brief
                : validated.summaryText,
            claims: validated.validClaims,
            citations: retrievedCitations,
            stripped_ungrounded_count: validated.strippedCount,
            empty_state: validated.validClaims.length === 0,
            engine: aiRes.engine,
        };
    }
}
