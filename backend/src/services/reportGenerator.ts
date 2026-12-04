import { v4 as uuidv4 } from 'uuid';
import { VeriVoiceStore } from '../data/store.js';
import { canAccessStory } from '../middleware/rbac.js';
import {
  AudienceType,
  Citation,
  GeneratedReport,
  User,
} from '../types/models.js';
import { AnalyticsService } from './analyticsService.js';
import { GeminiClientService } from './geminiClient.js';

export class ReportGenerator {
  constructor(
    private store: VeriVoiceStore,
    private gemini: GeminiClientService,
    private analytics: AnalyticsService,
  ) {}

  public async generateReport(
    user: User,
    opts: {
      sprintId: string;
      audienceType: AudienceType;
      projectKey?: string;
    },
  ): Promise<GeneratedReport> {
    const sprint =
      this.store.db.sprints.find((s) => s.sprint_id === opts.sprintId) ||
      this.store.db.sprints[0];

    const accessibleAudits = this.store.db.audits.filter((audit) => {
      const story = this.store.db.stories.find(
        (s) => s.issue_key === audit.jira_issue_key,
      );
      if (!story) return false;
      const access = canAccessStory(user, story);
      return access.jiraAllowed && access.repoAllowed;
    });

    const citations: Citation[] = [];
    for (const audit of accessibleAudits) {
      for (const c of audit.citations_json) {
        if (!citations.some((existing) => existing.id === c.id)) {
          citations.push(c);
        }
      }
    }

    const aiRes = await this.gemini.generateJson<{
      title: string;
      markdown_content: string;
    }>({
      model: 'flash',
      systemInstruction: `You are VeriVoice's Multi-Audience Status Report Generator.
Rules:
1. Compile ONLY verified facts from the provided audits and MOMs.
2. Include exact citation links [ID](url) for every status claim.
3. Tailor tone strictly for audience_type: ${opts.audienceType} (Executive = business risk & milestones; Client = plain-English progress & delivery assurance; Sprint = technical blockers & AC checklist gaps).
4. Never score individual developers.
5. Return JSON: { "title": string, "markdown_content": string }`,
      prompt: JSON.stringify({
        sprint: sprint.name,
        date_range: sprint.date_range_label,
        audience: opts.audienceType,
        audits: accessibleAudits.map((a) => ({
          key: a.jira_issue_key,
          title: a.story_title,
          verdict: a.verdict,
          summary: a.plain_english_summary,
          citations: a.citations_json,
        })),
        recent_moms: this.store.db.moms.slice(0, 2).map((m) => ({
          title: m.title,
          decisions: m.decisions,
        })),
      }),
      fallback: () =>
        this.deterministicReport(sprint.name, sprint.date_range_label, opts.audienceType, accessibleAudits),
    });

    const report: GeneratedReport = {
      report_id: `rep-${uuidv4().slice(0, 8)}`,
      workspace_id: user.workspace_id,
      author_user_id: user.user_id,
      project_key: opts.projectKey || sprint.project_key,
      sprint_id: sprint.sprint_id,
      audience_type: opts.audienceType,
      date_range: { start: '2026-10-14', end: '2026-10-28' },
      title: aiRes.data.title,
      markdown_content: aiRes.data.markdown_content,
      citations_json: citations,
      created_at: new Date().toISOString(),
    };

    this.store.db.reports.unshift(report);
    this.store.save();

    this.analytics.track('report_exported', user.user_id, {
      audience_type: opts.audienceType,
      export_format: 'markdown',
    });
    this.analytics.recordAuditLog({
      user,
      category: 'Query',
      summary: `Generated ${opts.audienceType} report for ${sprint.name}`,
      sourcesAccessed: citations.map((c) => c.id),
      rbacStatus: 'Allowed',
      tokenCostEstimate: aiRes.estimatedCostUsd,
    });

    return report;
  }

  private deterministicReport(
    sprintName: string,
    dateRange: string,
    audience: AudienceType,
    audits: VeriVoiceStore['db']['audits'],
  ) {
    const verified = audits.filter((a) => a.verdict === 'Verified');
    const attention = audits.filter((a) => a.verdict !== 'Verified');

    const title = `${sprintName} — ${audience} Brief`;
    const header =
      audience === 'Executive'
        ? `# ${title}\n*Period: ${dateRange} | Audience: Executive Steering*`
        : audience === 'Client'
          ? `# ${title}\n*Period: ${dateRange} | Audience: Client Delivery Update*`
          : `# ${title}\n*Period: ${dateRange} | Audience: Engineering & QA Alignment*`;

    const lines = [
      header,
      '',
      `## Verification Overview`,
      `- **Verified Stories**: ${verified.length}`,
      `- **Stories Requiring Attention Before UAT**: ${attention.length}`,
      '',
      '## Verified Deliverables',
      ...verified.map(
        (a) =>
          `- **${a.jira_issue_key} (${a.story_title})**: ${a.plain_english_summary} (${a.citations_json.map((c) => `[${c.id}](${c.url})`).join(', ')})`,
      ),
      '',
      '## Pre-UAT Alignment Gaps',
      ...(attention.length > 0
        ? attention.map(
            (a) =>
              `- **${a.jira_issue_key} (${a.story_title}) — ${a.verdict}**: ${a.plain_english_summary} (${a.citations_json.map((c) => `[${c.id}](${c.url})`).join(', ')})`,
          )
        : ['- No open requirement mismatches detected.']),
      '',
      '> *Note: All evaluations are strictly grounded in accessible Jira acceptance criteria, linked GitHub PR diffs, and approved client emails.*',
    ];

    return {
      title,
      markdown_content: lines.join('\n'),
    };
  }
}
