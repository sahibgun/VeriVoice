import { canPerformWriteAction } from '../middleware/rbac.js';
export class WriteExecutor {
    store;
    analytics;
    processedIdempotencyKeys = new Map();
    nextJiraNumber = 435;
    constructor(store, analytics) {
        this.store = store;
        this.analytics = analytics;
    }
    updateDraft(user, draftId, payloadPatch) {
        if (!canPerformWriteAction(user)) {
            throw new Error('View-Only role cannot edit action drafts.');
        }
        const draft = this.store.db.drafts.find((d) => d.draft_id === draftId);
        if (!draft) {
            throw new Error('Draft not found.');
        }
        if (draft.status === 'Executed') {
            throw new Error('Executed draft cannot be edited.');
        }
        if (draft.action_type === 'CreateJiraTicket') {
            const current = draft.payload_json;
            const patch = payloadPatch;
            const updated = {
                ...current,
                ...patch,
            };
            if (!updated.project?.trim() || !updated.issue_type?.trim() || !updated.summary?.trim()) {
                throw new Error('Jira draft requires Project, Issue Type, and Summary.');
            }
            draft.payload_json = updated;
            draft.priority_label = `${updated.priority} Priority`;
        }
        else {
            const current = draft.payload_json;
            const patch = payloadPatch;
            const updated = {
                ...current,
                ...patch,
                save_as_draft_only: true, // PRD v1.0 guardrail: emails strictly saved as drafts
            };
            if (!updated.subject?.trim()) {
                throw new Error('Email draft requires a Subject.');
            }
            if (!updated.recipients ||
                updated.recipients.length === 0 ||
                updated.recipients.some((r) => !/^[^\s@]+@[^\s@]+\.[^\s@]+$/.test(r.trim()))) {
                throw new Error('Email draft requires valid recipient email addresses.');
            }
            draft.payload_json = updated;
        }
        draft.updated_at = new Date().toISOString();
        this.store.save();
        return draft;
    }
    async approveAndPush(user, draftId, clientIdempotencyKey, simulateRateLimitFail = false) {
        if (!canPerformWriteAction(user)) {
            throw new Error('View-Only role cannot approve or push external writes.');
        }
        const draft = this.store.db.drafts.find((d) => d.draft_id === draftId);
        if (!draft) {
            throw new Error('Action draft not found.');
        }
        const idemKey = clientIdempotencyKey || draft.idempotency_key;
        const existing = this.processedIdempotencyKeys.get(idemKey);
        if (existing || draft.status === 'Executed') {
            return {
                draft: existing?.draft ?? draft,
                duplicatePrevented: true,
                externalRefUrl: existing?.externalRefUrl ?? draft.external_ref_url ?? '',
                message: 'Already executed (idempotency guard prevented duplicate write).',
            };
        }
        // Check Jira connector health if Jira write
        if (draft.action_type === 'CreateJiraTicket') {
            const jiraConnector = this.store.db.connectors.find((c) => c.id === 'jira');
            if (jiraConnector && jiraConnector.status === 'ReauthRequired') {
                draft.status = 'Failed';
                draft.error_message = 'Jira connection needs re-authentication. Draft saved locally.';
                draft.updated_at = new Date().toISOString();
                this.store.save();
                throw new Error(draft.error_message);
            }
        }
        if (simulateRateLimitFail) {
            draft.status = 'Failed';
            draft.error_message = 'Jira is temporarily busy (429). Your draft is saved.';
            draft.updated_at = new Date().toISOString();
            this.store.save();
            throw new Error(draft.error_message);
        }
        let externalRefUrl = '';
        let message = '';
        if (draft.action_type === 'CreateJiraTicket') {
            const payload = draft.payload_json;
            if (!payload.project?.trim() || !payload.issue_type?.trim() || !payload.summary?.trim()) {
                throw new Error('Jira draft requires Project, Issue Type, and Summary.');
            }
            const newKey = `${payload.project.toUpperCase()}-${this.nextJiraNumber++}`;
            externalRefUrl = `https://acme-fintech.atlassian.net/browse/${newKey}`;
            message = `Ticket ${newKey} created in Jira.`;
            // Also add to stories list so it's immediately visible in workspace
            this.store.db.stories.unshift({
                issue_key: newKey,
                sprint_id: 'sprint-14',
                project_key: payload.project.toUpperCase(),
                title: payload.summary,
                subtitle: payload.description.slice(0, 90),
                status: 'In Progress',
                assignee_name: payload.assignee || user.name,
                assignee_role: 'Assigned',
                assignee_initials: (payload.assignee || user.name)
                    .split(' ')
                    .map((p) => p[0])
                    .join('')
                    .slice(0, 2)
                    .toUpperCase(),
                acceptance_criteria: [
                    {
                        id: 'AC-1',
                        text: payload.description.slice(0, 140) || payload.summary,
                    },
                ],
                jira_url: externalRefUrl,
                updated_at: new Date().toISOString(),
                updated_ago_label: 'Just now',
            });
        }
        else {
            const payload = draft.payload_json;
            if (!payload.subject?.trim() || payload.recipients.length === 0) {
                throw new Error('Email draft requires valid recipients and subject.');
            }
            externalRefUrl = `https://mail.google.com/mail/u/0/#drafts/${draft.draft_id}`;
            message = 'Saved to Gmail Drafts (human-in-the-loop guardrail: not auto-sent).';
        }
        draft.status = 'Executed';
        draft.external_ref_url = externalRefUrl;
        draft.error_message = undefined;
        draft.updated_at = new Date().toISOString();
        this.store.save();
        const result = {
            draft,
            duplicatePrevented: false,
            externalRefUrl,
            message,
        };
        this.processedIdempotencyKeys.set(idemKey, result);
        this.analytics.track('write_action_approved', user.user_id, {
            action_type: draft.action_type,
            draft_id: draft.draft_id,
        });
        this.analytics.recordAuditLog({
            user,
            category: 'WritePush',
            summary: `${draft.action_type} approved: ${message}`,
            sourcesAccessed: [draft.draft_id, externalRefUrl],
            rbacStatus: 'Allowed',
            tokenCostEstimate: 0.001,
        });
        return result;
    }
    discardDraft(user, draftId) {
        if (!canPerformWriteAction(user)) {
            throw new Error('View-Only role cannot discard action drafts.');
        }
        const draft = this.store.db.drafts.find((d) => d.draft_id === draftId);
        if (!draft) {
            throw new Error('Draft not found.');
        }
        draft.status = 'Discarded';
        draft.discarded_at = new Date().toISOString();
        draft.updated_at = new Date().toISOString();
        this.store.save();
        this.analytics.track('write_action_discarded', user.user_id, {
            action_type: draft.action_type,
            draft_id: draft.draft_id,
        });
        return draft;
    }
    undoDiscard(user, draftId) {
        const draft = this.store.db.drafts.find((d) => d.draft_id === draftId);
        if (!draft || draft.status !== 'Discarded') {
            throw new Error('No discarded draft available to restore.');
        }
        draft.status = 'Pending';
        draft.discarded_at = undefined;
        draft.updated_at = new Date().toISOString();
        this.store.save();
        return draft;
    }
}
