import { v4 as uuidv4 } from 'uuid';
import { config } from '../config.js';
export class AnalyticsService {
    store;
    constructor(store) {
        this.store = store;
    }
    track(eventName, userId, properties = {}) {
        const evt = {
            event_id: uuidv4(),
            event_name: eventName,
            user_id: userId,
            properties,
            timestamp: new Date().toISOString(),
        };
        this.store.analytics.unshift(evt);
        if (this.store.analytics.length > 500) {
            this.store.analytics.length = 500;
        }
        return evt;
    }
    recordAuditLog(opts) {
        const log = {
            log_id: `log-${uuidv4().slice(0, 8)}`,
            workspace_id: opts.user.workspace_id,
            user_id: opts.user.user_id,
            user_email: opts.user.email,
            user_role: opts.user.role,
            action_category: opts.category,
            summary: opts.summary,
            sources_accessed: opts.sourcesAccessed,
            rbac_status: opts.rbacStatus,
            token_cost_estimate: Number(opts.tokenCostEstimate.toFixed(4)),
            timestamp: new Date().toISOString(),
        };
        this.store.db.auditLogs.unshift(log);
        this.store.db.monthlyCogsUsd = Number((this.store.db.monthlyCogsUsd + opts.tokenCostEstimate).toFixed(4));
        this.store.save();
        return log;
    }
    getCogsStatus() {
        const spend = this.store.db.monthlyCogsUsd;
        const cap = config.podMonthlyCogsCapUsd;
        const utilizationPct = Number(((spend / cap) * 100).toFixed(1));
        return {
            monthlySpendUsd: spend,
            monthlyCapUsd: cap,
            utilizationPct,
            softAlertTriggered: utilizationPct >= 80,
            hardCapReached: spend >= cap,
        };
    }
}
