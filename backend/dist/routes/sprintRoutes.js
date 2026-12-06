import { Router } from 'express';
import { requireAuth } from '../middleware/auth.js';
import { canAccessStory } from '../middleware/rbac.js';
export function createSprintRouter(store, sessionManager, auditEngine, analytics) {
    const router = Router();
    const auth = requireAuth(sessionManager);
    router.get('/sprints', auth, (_req, res) => {
        res.json({ sprints: store.db.sprints });
    });
    router.get('/sprints/:sprintId/audits', auth, (req, res) => {
        const user = req.currentUser;
        const { sprintId } = req.params;
        const statusFilter = req.query.status;
        // Match stories belonging to this sprint ID or whose project matches the sprint
        const sprintObj = store.db.sprints.find((s) => s.sprint_id === sprintId);
        let stories = store.db.stories.filter((s) => s.sprint_id === sprintId);
        // If no stories match the sprint_id directly, fallback to matching the project_key of the sprint,
        // or all stories in the user's workspace if there are stories present
        if (stories.length === 0 && sprintObj?.project_key) {
            stories = store.db.stories.filter((s) => s.project_key === sprintObj.project_key);
        }
        if (stories.length === 0 && store.db.stories.length > 0) {
            // General fallback so synced items are never dropped by a mismatched sprint ID
            stories = store.db.stories;
        }
        const items = stories.map((story) => {
            const access = canAccessStory(user, story);
            const existingAudit = store.db.audits.find((a) => a.jira_issue_key === story.issue_key);
            if (!access.repoAllowed) {
                return {
                    jira_issue_key: story.issue_key,
                    sprint_id: story.sprint_id,
                    story_title: story.title,
                    story_subtitle: story.subtitle,
                    assignee_name: story.assignee_name,
                    assignee_role: story.assignee_role,
                    assignee_initials: story.assignee_initials,
                    verdict: 'NeedsReview',
                    rbac_restricted: true,
                    summary_headline: 'Repository Permission Required',
                    plain_english_summary: `You don't have access to the linked repository (${story.repo_full_name}) for this story.`,
                    ac_breakdown_json: [],
                    citations_json: [
                        {
                            source_type: 'jira',
                            id: story.issue_key,
                            title: `Jira ${story.issue_key}`,
                            url: story.jira_url,
                            timestamp: story.updated_at,
                        },
                    ],
                    updated_ago_label: story.updated_ago_label,
                };
            }
            if (existingAudit) {
                return { ...existingAudit, rbac_restricted: false };
            }
            return {
                audit_id: `pending-${story.issue_key.toLowerCase()}`,
                jira_issue_key: story.issue_key,
                sprint_id: story.sprint_id,
                story_title: story.title,
                story_subtitle: story.subtitle,
                assignee_name: story.assignee_name,
                assignee_role: story.assignee_role,
                assignee_initials: story.assignee_initials,
                github_pr_number: story.linked_pr_number,
                verdict: story.linked_pr_number ? 'NeedsReview' : 'Unlinked',
                rbac_restricted: false,
                summary_headline: story.linked_pr_number
                    ? 'Ready for Verification Audit'
                    : 'Unlinked GitHub PR',
                plain_english_summary: story.linked_pr_number
                    ? `PR #${story.linked_pr_number} linked. Tap Re-Run Audit to inspect diffs against ${story.acceptance_criteria.length} acceptance criteria.`
                    : `No GitHub PR is linked to ${story.issue_key} yet (last Jira update ${story.updated_ago_label}).`,
                ac_breakdown_json: story.acceptance_criteria.map((ac) => ({
                    criterion_id: ac.id,
                    title: ac.text,
                    status: 'Unclear',
                    explanation: 'Pending PR audit run.',
                })),
                citations_json: [
                    {
                        source_type: 'jira',
                        id: story.issue_key,
                        title: `Jira ${story.issue_key}`,
                        url: story.jira_url,
                        timestamp: story.updated_at,
                    },
                ],
                decision_history: [],
                updated_ago_label: story.updated_ago_label,
            };
        });
        const counts = {
            all: items.length,
            needs_attention: items.filter((i) => i.verdict === 'Mismatch' || i.verdict === 'Partial' || i.verdict === 'Unlinked').length,
            partial: items.filter((i) => i.verdict === 'Partial').length,
            verified: items.filter((i) => i.verdict === 'Verified').length,
            mismatch: items.filter((i) => i.verdict === 'Mismatch').length,
            unlinked: items.filter((i) => i.verdict === 'Unlinked').length,
        };
        const filtered = !statusFilter || statusFilter === 'all'
            ? items
            : statusFilter === 'needs_attention'
                ? items.filter((i) => i.verdict === 'Mismatch' ||
                    i.verdict === 'Partial' ||
                    i.verdict === 'Unlinked')
                : items.filter((i) => i.verdict.toLowerCase() === statusFilter.toLowerCase());
        res.json({ sprint_id: sprintId, counts, audits: filtered });
    });
    router.post('/audits/run', auth, async (req, res) => {
        const { issue_key, pr_number } = req.body;
        if (!issue_key) {
            res.status(400).json({ error: 'issue_key is required.' });
            return;
        }
        const result = await auditEngine.runStoryAudit(req.currentUser, issue_key, pr_number);
        if (result.status === 'permission_denied') {
            res.status(403).json(result);
            return;
        }
        if (result.status === 'not_found') {
            res.status(404).json(result);
            return;
        }
        res.json(result);
    });
    router.post('/audits/:issueKey/feedback', auth, (req, res) => {
        const issueKey = String(req.params.issueKey);
        const { rating, reason_tag } = req.body;
        const audit = store.db.audits.find((a) => a.jira_issue_key.toUpperCase() === issueKey.toUpperCase());
        if (!audit) {
            res.status(404).json({ error: 'Audit not found.' });
            return;
        }
        audit.user_feedback = rating ?? null;
        audit.feedback_reason_tag = reason_tag;
        store.save();
        analytics.track('audit_feedback_submitted', req.currentUser.user_id, {
            rating,
            reason_tag,
            verdict: audit.verdict,
            issue_key: audit.jira_issue_key,
        });
        res.json({ audit });
    });
    router.get('/prs/search', auth, (req, res) => {
        const q = req.query.q || '';
        const matches = auditEngine.searchUnlinkedPrs(req.currentUser, q);
        res.json({ prs: matches });
    });
    router.post('/analytics/citation-click', auth, (req, res) => {
        const { source_type, origin_screen, id } = req.body;
        analytics.track('citation_link_clicked', req.currentUser.user_id, {
            source_type,
            origin_screen,
            id,
        });
        res.json({ ok: true });
    });
    return router;
}
