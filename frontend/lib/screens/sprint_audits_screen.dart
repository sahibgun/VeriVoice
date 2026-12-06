import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';
import '../widgets/action_draft_card.dart';
import '../widgets/citation_chip.dart';
import '../widgets/pipeline_stepper.dart';
import '../widgets/status_badges.dart';
import '../widgets/voice_console_bar.dart';
import 'jira_connect_modal.dart';

class SprintAuditsScreen extends ConsumerWidget {
  const SprintAuditsScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 1120;

    final activeSprint = state.sprints.isNotEmpty
        ? state.sprints.firstWhere(
            (s) => s.sprintId == state.activeSprintId,
            orElse: () => state.sprints.first,
          )
        : const SprintInfo(
            sprintId: 'no-active-sprint',
            name: 'No Active Sprint',
            initiative: 'Connect Jira or run a voice check to get started',
            projectKey: 'PROJ',
            dateRangeLabel: 'Current',
            status: 'Active',
            verifiedPct: 0,
          );

    final filteredAudits = state.audits.where((a) {
      final f = state.auditStatusFilter;
      if (f == 'all') return true;
      if (f == 'needs_attention') {
        return a.verdict == 'Mismatch' ||
            a.verdict == 'Partial' ||
            a.verdict == 'Unlinked';
      }
      return a.verdict.toLowerCase() == f.toLowerCase();
    }).toList();

    final pendingDrafts =
        state.drafts.where((d) => d.status != 'Discarded').toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: isDesktop
          ? Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Column 1: Main Center Workspace (~68%)
                Expanded(
                  flex: 8,
                  child: Column(
                    children: [
                      _SprintHeaderCard(
                        sprint: activeSprint,
                        sprints: state.sprints,
                        counts: state.auditCounts,
                        activeFilter: state.auditStatusFilter,
                        jiraConnector: state.connectors.cast<ConnectorStatus?>().firstWhere(
                              (c) => c?.id == 'jira',
                              orElse: () => null,
                            ),
                        onSelectSprint: notifier.selectSprint,
                        onFilterChange: notifier.setAuditFilter,
                        onPushToTalk: () => openSilentTextDialog(context, ref),
                        onOpenJiraConnect: () => _openJiraModal(context, state),
                      ),
                      const SizedBox(height: 18),
                      if (filteredAudits.isEmpty)
                        Container(
                          width: double.infinity,
                          padding: const EdgeInsets.all(32),
                          decoration: BoxDecoration(
                            color: VeriVoiceColors.surfaceLowest,
                            borderRadius: BorderRadius.circular(14),
                            border: Border.all(
                              color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
                            ),
                          ),
                          child: Column(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              Icon(
                                Icons.checklist_rounded,
                                size: 48,
                                color: VeriVoiceColors.outline.withValues(alpha: 0.6),
                              ),
                              const SizedBox(height: 12),
                              const Text(
                                'No Sprint Stories Yet',
                                style: TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                  color: VeriVoiceColors.onSurface,
                                ),
                              ),
                              const SizedBox(height: 6),
                              const Text(
                                'Your workspace is ready. Dictate a voice note, link Jira/GitHub, or search memory to begin auditing stories.',
                                textAlign: TextAlign.center,
                                style: TextStyle(
                                  fontSize: 13,
                                  color: VeriVoiceColors.onSurfaceVariant,
                                ),
                              ),
                              const SizedBox(height: 14),
                              FilledButton.icon(
                                onPressed: () => _openJiraModal(context, state),
                                icon: const Icon(Icons.hub_outlined, size: 18),
                                label: const Text('Connect Jira Board'),
                                style: FilledButton.styleFrom(
                                  backgroundColor: const Color(0xFF0052CC),
                                  padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
                                  shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                                ),
                              ),
                            ],
                          ),
                        )
                      else
                        for (final audit in filteredAudits)
                          Padding(
                            padding: const EdgeInsets.only(bottom: 16),
                            child: _StoryAuditCard(
                              audit: audit,
                              onOpenDetail: () =>
                                  notifier.openStoryDetail(audit.jiraIssueKey),
                              onRunAudit: () =>
                                  notifier.runAudit(audit.jiraIssueKey),
                              onSearchUnlinkedPrs: () => _openUnlinkedPrSearch(
                                context,
                                ref,
                                audit,
                              ),
                            ),
                          ),
                      const SizedBox(height: 6),
                      const _LiveSystemFooter(),
                    ],
                  ),
                ),
                const SizedBox(width: 24),
                // Column 2: Right Sticky Action Items Sidebar (~32%)
                Expanded(
                  flex: 4,
                  child: _ActionItemsSidebar(
                    drafts: pendingDrafts,
                    pendingCount: state.pendingActionsCount,
                  ),
                ),
              ],
            )
          : Column(
              children: [
                _SprintHeaderCard(
                  sprint: activeSprint,
                  sprints: state.sprints,
                  counts: state.auditCounts,
                  activeFilter: state.auditStatusFilter,
                  jiraConnector: state.connectors.cast<ConnectorStatus?>().firstWhere(
                        (c) => c?.id == 'jira',
                        orElse: () => null,
                      ),
                  onSelectSprint: notifier.selectSprint,
                  onFilterChange: notifier.setAuditFilter,
                  onPushToTalk: () => openSilentTextDialog(context, ref),
                  onOpenJiraConnect: () => _openJiraModal(context, state),
                ),
                const SizedBox(height: 16),
                if (filteredAudits.isEmpty)
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(28),
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.surfaceLowest,
                      borderRadius: BorderRadius.circular(14),
                      border: Border.all(
                        color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
                      ),
                    ),
                    child: Column(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          Icons.checklist_rounded,
                          size: 40,
                          color: VeriVoiceColors.outline.withValues(alpha: 0.6),
                        ),
                        const SizedBox(height: 10),
                        const Text(
                          'No Sprint Stories Yet',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w600,
                            color: VeriVoiceColors.onSurface,
                          ),
                        ),
                        const SizedBox(height: 4),
                        const Text(
                          'Dictate a voice note, link Jira/GitHub, or search memory to begin auditing stories.',
                          textAlign: TextAlign.center,
                          style: TextStyle(
                            fontSize: 12,
                            color: VeriVoiceColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  for (final audit in filteredAudits)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 14),
                      child: _StoryAuditCard(
                        audit: audit,
                        onOpenDetail: () =>
                            notifier.openStoryDetail(audit.jiraIssueKey),
                        onRunAudit: () => notifier.runAudit(audit.jiraIssueKey),
                        onSearchUnlinkedPrs: () =>
                            _openUnlinkedPrSearch(context, ref, audit),
                      ),
                    ),
                const SizedBox(height: 8),
                const _LiveSystemFooter(),
              ],
            ),
    );
  }

  void _openJiraModal(BuildContext context, VeriVoiceState state) {
    final jira = state.connectors.cast<ConnectorStatus?>().firstWhere(
          (c) => c?.id == 'jira',
          orElse: () => null,
        );
    showDialog<bool>(
      context: context,
      builder: (_) => JiraConnectModal(jiraConnector: jira),
    );
  }

  Future<void> _openUnlinkedPrSearch(
    BuildContext context,
    WidgetRef ref,
    VerificationAudit audit,
  ) async {
    final notifier = ref.read(verivoiceProvider.notifier);
    final matches = await notifier.searchUnlinkedPrs(audit.storyTitle);
    if (!context.mounted) return;

    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: Text('Search Unlinked PRs for ${audit.jiraIssueKey}'),
        content: SizedBox(
          width: 440,
          child: matches.isEmpty
              ? const Text(
                  'No matching recent unlinked PRs found in your accessible repositories.',
                )
              : Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    for (final pr in matches)
                      ListTile(
                        leading: const Icon(Icons.commit),
                        title: Text(pr['title'] as String? ?? ''),
                        subtitle: Text(
                          'PR #${pr['pr_number']} • ${pr['repo_full_name']}',
                          style: monoCodeStyle,
                        ),
                        trailing: FilledButton(
                          onPressed: () {
                            Navigator.of(ctx).pop();
                            notifier.runAudit(
                              audit.jiraIssueKey,
                              prNumber: pr['pr_number'] as int,
                            );
                          },
                          child: const Text('Link & Audit'),
                        ),
                      ),
                  ],
                ),
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(),
            child: const Text('Close'),
          ),
        ],
      ),
    );
  }
}

class _SprintHeaderCard extends StatelessWidget {
  final SprintInfo sprint;
  final List<SprintInfo> sprints;
  final Map<String, int> counts;
  final String activeFilter;
  final ConnectorStatus? jiraConnector;
  final void Function(String) onSelectSprint;
  final void Function(String) onFilterChange;
  final VoidCallback onPushToTalk;
  final VoidCallback onOpenJiraConnect;

  const _SprintHeaderCard({
    required this.sprint,
    required this.sprints,
    required this.counts,
    required this.activeFilter,
    this.jiraConnector,
    required this.onSelectSprint,
    required this.onFilterChange,
    required this.onPushToTalk,
    required this.onOpenJiraConnect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.45),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 10,
            runSpacing: 10,
            crossAxisAlignment: WrapCrossAlignment.center,
            alignment: WrapAlignment.spaceBetween,
            children: [
              Wrap(
                spacing: 8,
                runSpacing: 8,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Text(
                    sprint.name,
                    style: const TextStyle(
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                      color: VeriVoiceColors.onSurface,
                      letterSpacing: -0.4,
                    ),
                  ),
                  if (sprints.length > 1)
                    PopupMenuButton<String>(
                      onSelected: onSelectSprint,
                      itemBuilder: (_) => [
                        for (final s in sprints)
                          PopupMenuItem(
                            value: s.sprintId,
                            child: Text('${s.name} (${s.status})'),
                          ),
                      ],
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 4),
                        decoration: BoxDecoration(
                          color: VeriVoiceColors.surfaceLow,
                          borderRadius: BorderRadius.circular(6),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Text(
                              sprint.status,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                            const Icon(Icons.expand_more, size: 16),
                          ],
                        ),
                      ),
                    ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.emerald50,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const CircleAvatar(
                          radius: 3.5,
                          backgroundColor: VeriVoiceColors.emerald600,
                        ),
                        const SizedBox(width: 6),
                        Text(
                          '${sprint.verifiedPct}% Verified',
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: VeriVoiceColors.emerald700,
                          ),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.surfaceContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        const Icon(Icons.calendar_today, size: 12),
                        const SizedBox(width: 5),
                        Text(
                          sprint.dateRangeLabel,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    OutlinedButton.icon(
                      onPressed: onOpenJiraConnect,
                      icon: Icon(
                        Icons.hub_outlined,
                        size: 16,
                        color: (jiraConnector?.status == 'Connected' || jiraConnector?.status == 'Synced')
                            ? const Color(0xFF10B981)
                            : const Color(0xFF0052CC),
                      ),
                      label: Text(
                        (jiraConnector?.status == 'Connected' || jiraConnector?.status == 'Synced')
                            ? 'Jira Connected'
                            : 'Connect Jira',
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w600,
                          color: (jiraConnector?.status == 'Connected' || jiraConnector?.status == 'Synced')
                              ? const Color(0xFF047857)
                              : const Color(0xFF0052CC),
                        ),
                      ),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
                        side: BorderSide(
                          color: (jiraConnector?.status == 'Connected' || jiraConnector?.status == 'Synced')
                              ? const Color(0xFF10B981).withValues(alpha: 0.5)
                              : const Color(0xFF0052CC).withValues(alpha: 0.4),
                        ),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                      ),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.icon(
                      onPressed: onPushToTalk,
                      style: FilledButton.styleFrom(
                        backgroundColor: VeriVoiceColors.primaryContainer,
                        padding:
                            const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                      ),
                      icon: const Icon(Icons.mic, size: 18),
                      label: const Text('Push-to-Talk Voice Query (⌥ Space)'),
                    ),
                  ],
                ),
            ],
          ),
          const SizedBox(height: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            decoration: BoxDecoration(
              color: VeriVoiceColors.surfaceLow.withValues(alpha: 0.7),
              borderRadius: BorderRadius.circular(10),
            ),
            child: Wrap(
              spacing: 8,
              runSpacing: 8,
              crossAxisAlignment: WrapCrossAlignment.center,
              alignment: WrapAlignment.spaceBetween,
              children: [
                Wrap(
                  spacing: 6,
                  runSpacing: 6,
                  children: [
                    _FilterChipBtn(
                      label: 'All (${counts['all'] ?? 0})',
                      selected: activeFilter == 'all',
                      onTap: () => onFilterChange('all'),
                    ),
                    _FilterChipBtn(
                      label: 'Needs Attention (${counts['needs_attention'] ?? 0})',
                      selected: activeFilter == 'needs_attention',
                      onTap: () => onFilterChange('needs_attention'),
                    ),
                    _FilterChipBtn(
                      label: 'Partial (${counts['partial'] ?? 0})',
                      selected: activeFilter == 'partial',
                      onTap: () => onFilterChange('partial'),
                    ),
                    _FilterChipBtn(
                      label: 'Verified (${counts['verified'] ?? 0})',
                      selected: activeFilter == 'verified',
                      onTap: () => onFilterChange('verified'),
                    ),
                    _FilterChipBtn(
                      label: 'Unlinked (${counts['unlinked'] ?? 0})',
                      selected: activeFilter == 'unlinked',
                      onTap: () => onFilterChange('unlinked'),
                    ),
                  ],
                ),
                Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.sync,
                        size: 15, color: VeriVoiceColors.tertiary),
                    const SizedBox(width: 5),
                    const Text(
                      'Automated Git ↔ Jira Cross-Scan:',
                      style: TextStyle(fontSize: 11),
                    ),
                    const SizedBox(width: 5),
                    Text(
                      'Live',
                      style: monoCodeStyle.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: VeriVoiceColors.primaryContainer,
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _FilterChipBtn extends StatelessWidget {
  final String label;
  final bool selected;
  final VoidCallback onTap;

  const _FilterChipBtn({
    required this.label,
    required this.selected,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return InkWell(
      borderRadius: BorderRadius.circular(6),
      onTap: onTap,
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
        decoration: BoxDecoration(
          color: selected
              ? VeriVoiceColors.primaryContainer
              : VeriVoiceColors.surfaceContainer,
          borderRadius: BorderRadius.circular(6),
        ),
        child: Text(
          label,
          style: TextStyle(
            fontSize: 11,
            fontWeight: FontWeight.w600,
            color: selected ? Colors.white : VeriVoiceColors.onSurfaceVariant,
          ),
        ),
      ),
    );
  }
}

class _StoryAuditCard extends StatelessWidget {
  final VerificationAudit audit;
  final VoidCallback onOpenDetail;
  final VoidCallback onRunAudit;
  final VoidCallback onSearchUnlinkedPrs;

  const _StoryAuditCard({
    required this.audit,
    required this.onOpenDetail,
    required this.onRunAudit,
    required this.onSearchUnlinkedPrs,
  });

  @override
  Widget build(BuildContext context) {
    final (calloutBg, calloutFg, calloutIcon) = switch (audit.verdict) {
      'Verified' => (
          VeriVoiceColors.emerald50,
          VeriVoiceColors.emerald900,
          Icons.verified_user_outlined,
        ),
      'Partial' => (
          VeriVoiceColors.amber50,
          VeriVoiceColors.amber950,
          Icons.report_problem_outlined,
        ),
      'Mismatch' => (
          VeriVoiceColors.rose50,
          VeriVoiceColors.rose900,
          Icons.error_outline,
        ),
      _ => (
          VeriVoiceColors.surfaceLow,
          VeriVoiceColors.onSurface,
          Icons.info_outline,
        ),
    };

    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLowest,
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 8,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Header
          Row(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Wrap(
                      spacing: 8,
                      crossAxisAlignment: WrapCrossAlignment.center,
                      children: [
                        Text(
                          audit.jiraIssueKey,
                          style: monoCodeStyle.copyWith(
                            fontWeight: FontWeight.w700,
                            color: VeriVoiceColors.primary,
                          ),
                        ),
                        Text(
                          audit.storyTitle,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w600,
                            color: VeriVoiceColors.onSurface,
                          ),
                        ),
                        VerdictBadge(verdict: audit.verdict, compact: true),
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      audit.storySubtitle,
                      style: const TextStyle(
                        fontSize: 13,
                        color: VeriVoiceColors.onSurfaceVariant,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.surfaceLow,
                      borderRadius: BorderRadius.circular(6),
                    ),
                    child: Text(
                      '${audit.assigneeName} (${audit.assigneeRole})',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  const SizedBox(height: 4),
                  Text(
                    audit.updatedAgoLabel,
                    style: const TextStyle(
                      fontSize: 11,
                      color: VeriVoiceColors.outline,
                    ),
                  ),
                ],
              ),
            ],
          ),

          if (!audit.rbacRestricted) ...[
            const SizedBox(height: 12),
            PipelineStepper(audit: audit),
          ],

          const SizedBox(height: 12),
          Container(
            width: double.infinity,
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: calloutBg,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Icon(calloutIcon, size: 19, color: calloutFg),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        audit.summaryHeadline,
                        style: TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.w700,
                          color: calloutFg,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        audit.plainEnglishSummary,
                        style: TextStyle(
                          fontSize: 13,
                          color: calloutFg,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          const SizedBox(height: 12),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  for (final c in audit.citations)
                    CitationChip(citation: c, originScreen: 'sprint_audits'),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (audit.verdict == 'Unlinked')
                    FilledButton.tonalIcon(
                      onPressed: onSearchUnlinkedPrs,
                      icon: const Icon(Icons.search, size: 16),
                      label: const Text('Search Recent PRs'),
                    )
                  else if (!audit.rbacRestricted) ...[
                    OutlinedButton.icon(
                      onPressed: onRunAudit,
                      icon: const Icon(Icons.refresh, size: 16),
                      label: const Text('Audit'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton.tonalIcon(
                      onPressed: onOpenDetail,
                      icon: const Icon(Icons.visibility_outlined, size: 16),
                      label: const Text('View Proof Trace'),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _ActionItemsSidebar extends StatelessWidget {
  final List<PendingActionDraft> drafts;
  final int pendingCount;

  const _ActionItemsSidebar({
    required this.drafts,
    required this.pendingCount,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLow.withValues(alpha: 0.75),
        borderRadius: BorderRadius.circular(14),
        border: Border.all(
          color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
        ),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              const Text(
                'Action Items',
                style: TextStyle(
                  fontSize: 16,
                  fontWeight: FontWeight.w600,
                ),
              ),
              const SizedBox(width: 8),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 2),
                decoration: BoxDecoration(
                  color: VeriVoiceColors.rose600,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  '$pendingCount',
                  style: const TextStyle(
                    color: Colors.white,
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 4),
          const Text(
            'Extracted from voice notes, emails & git diffs',
            style: TextStyle(
              fontSize: 12,
              color: VeriVoiceColors.onSurfaceVariant,
            ),
          ),
          const SizedBox(height: 14),
          if (drafts.isEmpty)
            const Padding(
              padding: EdgeInsets.symmetric(vertical: 20),
              child: Text(
                'All caught up! Dictate a voice note to extract new action items.',
                style: TextStyle(
                  fontSize: 12,
                  color: VeriVoiceColors.onSurfaceVariant,
                ),
              ),
            )
          else
            for (final d in drafts)
              Padding(
                padding: const EdgeInsets.only(bottom: 12),
                child: ActionDraftCard(draft: d),
              ),
        ],
      ),
    );
  }
}

class _LiveSystemFooter extends StatelessWidget {
  const _LiveSystemFooter();

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLow,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Wrap(
        spacing: 12,
        runSpacing: 8,
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        children: [
          const Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(Icons.record_voice_over,
                  size: 18, color: VeriVoiceColors.primary),
              SizedBox(width: 8),
              Flexible(
                child: Text(
                  'VeriVoice AI continuously aligned with Jira acceptance criteria and GitHub PR diffs.',
                  style: TextStyle(
                    fontSize: 12,
                    color: VeriVoiceColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: VeriVoiceColors.emerald50,
                  borderRadius: BorderRadius.circular(6),
                ),
                child: const Text(
                  'Engine: Gemini Live + Pro ADK',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: VeriVoiceColors.emerald700,
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}
