import { v4 as uuidv4 } from 'uuid';
import { config } from '../config.js';
import { VeriVoiceStore } from '../data/store.js';
import {
  AnalyticsEvent,
  AuditActionCategory,
  AuditLogEvent,
  User,
} from '../types/models.js';

export class AnalyticsService {
  constructor(private store: VeriVoiceStore) {}

  public track(
    eventName: AnalyticsEvent['event_name'],
    userId: string,
    properties: Record<string, unknown> = {},
  ): AnalyticsEvent {
    const evt: AnalyticsEvent = {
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

  public recordAuditLog(opts: {
    user: User;
    category: AuditActionCategory;
    summary: string;
    sourcesAccessed: string[];
    rbacStatus: 'Allowed' | 'Blocked';
    tokenCostEstimate: number;
  }): AuditLogEvent {
    const log: AuditLogEvent = {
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
    this.store.db.monthlyCogsUsd = Number(
      (this.store.db.monthlyCogsUsd + opts.tokenCostEstimate).toFixed(4),
    );
    this.store.save();
    return log;
  }

  public getCogsStatus(): {
    monthlySpendUsd: number;
    monthlyCapUsd: number;
    utilizationPct: number;
    softAlertTriggered: boolean;
    hardCapReached: boolean;
  } {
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
