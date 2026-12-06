import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';
import '../widgets/citation_chip.dart';
import '../widgets/pipeline_stepper.dart';
import '../widgets/status_badges.dart';

class StoryDetailScreen extends ConsumerWidget {
  final String issueKey;

  const StoryDetailScreen({super.key, required this.issueKey});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final auditIndex = state.audits.indexWhere((a) => a.jiraIssueKey == issueKey);
    if (auditIndex < 0 && state.audits.isEmpty) {
      return Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              const Text('Story audit not found or no stories available.'),
              const SizedBox(height: 12),
              FilledButton(
                onPressed: notifier.closeStoryDetail,
                child: const Text('Back to Sprints'),
              ),
            ],
          ),
        ),
      );
    }
    final audit = auditIndex >= 0 ? state.audits[auditIndex] : state.audits.first;
    final isDesktop = MediaQuery.sizeOf(context).width >= 1024;
    final metCount =
        audit.acBreakdown.where((c) => c.status == 'Met').length;
    final total = audit.acBreakdown.isEmpty ? 1 : audit.acBreakdown.length;
    final pct = ((metCount / total) * 100).round();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Breadcrumb & Header
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      InkWell(
                        onTap: notifier.closeStoryDetail,
                        child: Text(
                          state.sprints.isNotEmpty
                              ? '← ${state.sprints.firstWhere((s) => s.sprintId == state.activeSprintId, orElse: () => state.sprints.first).name.split(':').first}'
                              : '← Sprint',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.w600,
                            color: VeriVoiceColors.primaryContainer,
                          ),
                        ),
                      ),
                      const Text('  /  ',
                          style: TextStyle(color: VeriVoiceColors.outline)),
                      Text(audit.jiraIssueKey, style: monoCodeStyle),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Wrap(
                    spacing: 10,
                    runSpacing: 6,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        '${audit.jiraIssueKey}: ${audit.storyTitle}',
                        style: const TextStyle(
                          fontSize: 22,
                          fontWeight: FontWeight.w700,
                          color: VeriVoiceColors.onSurface,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 10, vertical: 4),
                        decoration: BoxDecoration(
                          color: VeriVoiceColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            CircleAvatar(
                              radius: 10,
                              backgroundColor: VeriVoiceColors.primaryContainer,
                              child: Text(
                                audit.assigneeInitials,
                                style: const TextStyle(
                                    color: Colors.white, fontSize: 10),
                              ),
                            ),
                            const SizedBox(width: 6),
                            Text(
                              '${audit.assigneeName}, ${audit.assigneeRole}',
                              style: const TextStyle(fontSize: 12),
                            ),
                          ],
                        ),
                      ),
                      VerdictBadge(verdict: audit.verdict),
                    ],
                  ),
                ],
              ),
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  OutlinedButton.icon(
                    onPressed: state.isProcessing
                        ? null
                        : () => notifier.runAudit(audit.jiraIssueKey),
                    icon: state.isProcessing
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(strokeWidth: 2),
                          )
                        : const Icon(Icons.refresh, size: 18),
                    label: Text(
                      state.isProcessing ? 'Auditing...' : 'Re-Run Audit',
                    ),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.surfaceLowest,
                      borderRadius: BorderRadius.circular(8),
                      border: Border.all(
                          color: VeriVoiceColors.outlineVariant
                              .withValues(alpha: 0.5)),
                    ),
                    child: Row(
                      children: [
                        IconButton(
                          tooltip: 'Accurate audit',
                          onPressed: () =>
                              notifier.submitFeedback(audit.jiraIssueKey, 'Up'),
                          icon: Icon(
                            Icons.thumb_up_outlined,
                            size: 18,
                            color: audit.userFeedback == 'Up'
                                ? VeriVoiceColors.primaryContainer
                                : VeriVoiceColors.onSurfaceVariant,
                          ),
                        ),
                        IconButton(
                          tooltip: 'Flag discrepancy',
                          onPressed: () => _openDisputeDialog(
                            context,
                            ref,
                            audit.jiraIssueKey,
                          ),
                          icon: Icon(
                            Icons.thumb_down_outlined,
                            size: 18,
                            color: audit.userFeedback == 'Down'
                                ? VeriVoiceColors.error
                                : VeriVoiceColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Full-Width Horizontal Task Stage Stepper
          PipelineStepper(audit: audit),
          const SizedBox(height: 18),

          if (isDesktop)
            Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Expanded(
                  flex: 8,
                  child: _AcBreakdownPanel(audit: audit, pct: pct),
                ),
                const SizedBox(width: 20),
                Expanded(
                  flex: 4,
                  child: _RightDetailColumn(audit: audit),
                ),
              ],
            )
          else
            Column(
              children: [
                _AcBreakdownPanel(audit: audit, pct: pct),
                const SizedBox(height: 18),
                _RightDetailColumn(audit: audit),
              ],
            ),
        ],
      ),
    );
  }

  void _openDisputeDialog(
    BuildContext context,
    WidgetRef ref,
    String issueKey,
  ) {
    final reasons = [
      'Missing multi-repo context',
      'Misread AC',
      'Stale data',
    ];
    showDialog<void>(
      context: context,
      builder: (ctx) => SimpleDialog(
        title: const Text('Flag Audit Discrepancy'),
        children: [
          for (final r in reasons)
            SimpleDialogOption(
              onPressed: () {
                Navigator.of(ctx).pop();
                ref
                    .read(verivoiceProvider.notifier)
                    .submitFeedback(issueKey, 'Down', reasonTag: r);
                ScaffoldMessenger.of(context).showSnackBar(
                  SnackBar(content: Text('Feedback logged: $r')),
                );
              },
              child: Text(r),
            ),
        ],
      ),
    );
  }
}

class _AcBreakdownPanel extends StatelessWidget {
  final VerificationAudit audit;
  final int pct;

  const _AcBreakdownPanel({required this.audit, required this.pct});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.all(20),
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
            spacing: 12,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Acceptance Criteria Breakdown',
                    style: TextStyle(
                      fontSize: 18,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  const SizedBox(width: 10),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.surfaceContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$pct% Verified',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                ],
              ),
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                decoration: BoxDecoration(
                  color: VeriVoiceColors.surfaceLow,
                  borderRadius: BorderRadius.circular(8),
                ),
                child: Row(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    const Icon(Icons.info_outline,
                        size: 15, color: VeriVoiceColors.outline),
                    const SizedBox(width: 6),
                    Flexible(
                      child: Text(
                        audit.auditCaveat,
                        style: const TextStyle(
                          fontSize: 11,
                          color: VeriVoiceColors.onSurfaceVariant,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 16),
          for (final ac in audit.acBreakdown)
            Container(
              margin: const EdgeInsets.only(bottom: 12),
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: ac.status == 'Missing'
                    ? VeriVoiceColors.errorContainer.withValues(alpha: 0.35)
                    : VeriVoiceColors.surfaceLow.withValues(alpha: 0.6),
                borderRadius: BorderRadius.circular(12),
              ),
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: ac.status == 'Missing'
                        ? VeriVoiceColors.errorContainer
                        : VeriVoiceColors.tertiaryFixed,
                    child: Icon(
                      ac.status == 'Missing'
                          ? Icons.warning_amber_rounded
                          : Icons.check,
                      size: 16,
                      color: ac.status == 'Missing'
                          ? VeriVoiceColors.onErrorContainer
                          : VeriVoiceColors.onTertiaryFixed,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Expanded(
                              child: Text(
                                ac.title,
                                style: const TextStyle(
                                  fontSize: 14,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            AcStatusPill(status: ac.status),
                          ],
                        ),
                        const SizedBox(height: 6),
                        Text(
                          ac.explanation,
                          style: TextStyle(
                            fontSize: 13,
                            color: ac.status == 'Missing'
                                ? VeriVoiceColors.onErrorContainer
                                : VeriVoiceColors.onSurfaceVariant,
                          ),
                        ),
                        if (ac.codeRef != null || ac.prRef != null) ...[
                          const SizedBox(height: 8),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              if (ac.codeRef != null)
                                InkWell(
                                  onTap: () {
                                    if (ac.diffSnippet != null) {
                                      showDialog<void>(
                                        context: context,
                                        builder: (ctx) => AlertDialog(
                                          title: Text(ac.codeRef!),
                                          content: Container(
                                            padding: const EdgeInsets.all(12),
                                            color: const Color(0xFF0F172A),
                                            child: SelectableText(
                                              ac.diffSnippet!,
                                              style: monoCodeStyle.copyWith(
                                                color: Colors.white,
                                              ),
                                            ),
                                          ),
                                          actions: [
                                            TextButton(
                                              onPressed: () =>
                                                  Navigator.of(ctx).pop(),
                                              child: const Text('Close'),
                                            ),
                                          ],
                                        ),
                                      );
                                    }
                                  },
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                        horizontal: 8, vertical: 4),
                                    decoration: BoxDecoration(
                                      color: VeriVoiceColors.surfaceLowest,
                                      borderRadius: BorderRadius.circular(6),
                                      border: Border.all(
                                        color: VeriVoiceColors.outlineVariant
                                            .withValues(alpha: 0.4),
                                      ),
                                    ),
                                    child: Row(
                                      mainAxisSize: MainAxisSize.min,
                                      children: [
                                        Icon(
                                          Icons.code,
                                          size: 14,
                                          color: ac.status == 'Missing'
                                              ? VeriVoiceColors.error
                                              : VeriVoiceColors.primary,
                                        ),
                                        const SizedBox(width: 5),
                                        Text(
                                          ac.codeRef!,
                                          style: monoCodeStyle.copyWith(
                                              fontSize: 11),
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              if (ac.prRef != null)
                                Container(
                                  padding: const EdgeInsets.symmetric(
                                      horizontal: 8, vertical: 4),
                                  decoration: BoxDecoration(
                                    color: VeriVoiceColors.surfaceLowest,
                                    borderRadius: BorderRadius.circular(6),
                                  ),
                                  child: Text(
                                    ac.prRef!,
                                    style:
                                        monoCodeStyle.copyWith(fontSize: 11),
                                  ),
                                ),
                            ],
                          ),
                        ],
                      ],
                    ),
                  ),
                ],
              ),
            ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 8,
            children: [
              for (final c in audit.citations)
                CitationChip(citation: c, originScreen: 'story_detail'),
            ],
          ),
        ],
      ),
    );
  }
}

class _RightDetailColumn extends ConsumerWidget {
  final VerificationAudit audit;

  const _RightDetailColumn({required this.audit});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final notifier = ref.read(verivoiceProvider.notifier);

    return Column(
      children: [
        // Task Action Items
        Container(
          padding: const EdgeInsets.all(18),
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
              const Text(
                'Task Action Items',
                style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 12),
              SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: () async {
                    await notifier.dictateVoiceNote(
                      'Notify Tech Lead on ${audit.jiraIssueKey}: ${audit.plainEnglishSummary}. Send email follow-up.',
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Draft clarification note added to Pending Approvals queue.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.campaign_outlined, size: 18),
                  label: const Text('Draft Clarification Note for Tech Lead'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: FilledButton.tonalIcon(
                  onPressed: () async {
                    await notifier.dictateVoiceNote(
                      'Create follow-up subtask on ${audit.jiraIssueKey} for ${audit.assigneeName}: resolve missing acceptance criteria before UAT.',
                    );
                    if (context.mounted) {
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(
                          content: Text(
                              'Draft Jira subtask queued for Human Approval.'),
                        ),
                      );
                    }
                  },
                  icon: const Icon(Icons.add_task, size: 18),
                  label: const Text('Draft Follow-up Subtask in Jira'),
                ),
              ),
              const SizedBox(height: 8),
              SizedBox(
                width: double.infinity,
                child: OutlinedButton.icon(
                  onPressed: () {
                    final md = StringBuffer()
                      ..writeln('## ${audit.jiraIssueKey}: ${audit.storyTitle}')
                      ..writeln('**Verdict:** ${audit.verdict} (${audit.confidence} Confidence)')
                      ..writeln('\n${audit.plainEnglishSummary}\n')
                      ..writeln('### Acceptance Criteria')
                      ..writeAll(
                        audit.acBreakdown.map((ac) =>
                            '- [${ac.status}] ${ac.title} — ${ac.explanation}'),
                        '\n',
                      )
                      ..writeln()
                      ..writeln('\n> ${audit.auditCaveat}');
                    Clipboard.setData(ClipboardData(text: md.toString()));
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Copied Plain-English Brief as Markdown!'),
                      ),
                    );
                  },
                  icon: const Icon(Icons.content_copy, size: 18),
                  label: const Text('Copy Plain-English Brief as Markdown'),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 16),

        // Linked Decision History Timeline
        Container(
          padding: const EdgeInsets.all(18),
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
              const Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Linked Decision History',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  Icon(Icons.history, size: 18, color: VeriVoiceColors.outline),
                ],
              ),
              const SizedBox(height: 14),
              for (final entry in audit.decisionHistory)
                Padding(
                  padding: const EdgeInsets.only(bottom: 12),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Container(
                        margin: const EdgeInsets.only(top: 5),
                        width: 10,
                        height: 10,
                        decoration: BoxDecoration(
                          color: entry.statusColor == 'rose'
                              ? VeriVoiceColors.error
                              : entry.statusColor == 'emerald'
                                  ? VeriVoiceColors.emerald600
                                  : VeriVoiceColors.primaryContainer,
                          shape: BoxShape.circle,
                        ),
                      ),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Text(
                                    entry.title,
                                    style: const TextStyle(
                                      fontSize: 13,
                                      fontWeight: FontWeight.w600,
                                    ),
                                  ),
                                ),
                                Text(
                                  entry.timestamp,
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: VeriVoiceColors.outline,
                                  ),
                                ),
                              ],
                            ),
                            Text(
                              entry.subtitle,
                              style: const TextStyle(
                                fontSize: 12,
                                color: VeriVoiceColors.onSurfaceVariant,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}
