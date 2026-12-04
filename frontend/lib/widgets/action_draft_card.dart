import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class ActionDraftCard extends ConsumerWidget {
  final PendingActionDraft draft;
  final bool compact;

  const ActionDraftCard({
    super.key,
    required this.draft,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verivoiceProvider);
    final isInFlight = state.inFlightDraftIds.contains(draft.draftId);
    final isExecuted = draft.status == 'Executed';
    final isFailed = draft.status == 'Failed';
    final isViewer = state.user?.role == 'Executive';

    final (badgeBg, badgeFg) = switch (draft.badgeLabel) {
      'Draft Jira Ticket' => (
          VeriVoiceColors.primary,
          VeriVoiceColors.onPrimary,
        ),
      'Email Draft' => (
          const Color(0xFFE0F2FE),
          const Color(0xFF075985),
        ),
      'Scope Alert' => (
          VeriVoiceColors.amber100,
          VeriVoiceColors.amber950,
        ),
      _ => (
          const Color(0xFFF3E8FF),
          const Color(0xFF6B21A8),
        ),
    };

    final (prioBg, prioFg) = switch (draft.priorityLabel) {
      'High Priority' => (VeriVoiceColors.rose50, VeriVoiceColors.rose700),
      'Needs Review' => (VeriVoiceColors.amber50, VeriVoiceColors.amber800),
      _ => (VeriVoiceColors.surfaceContainer, VeriVoiceColors.secondary),
    };

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLowest,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(
          color: isExecuted
              ? VeriVoiceColors.emerald600.withValues(alpha: 0.4)
              : isFailed
                  ? VeriVoiceColors.error.withValues(alpha: 0.5)
                  : VeriVoiceColors.outlineVariant.withValues(alpha: 0.45),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.03),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisSize: MainAxisSize.min,
        children: [
          // Badges Row
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: badgeBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  draft.badgeLabel,
                  style: TextStyle(
                    color: badgeFg,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
              Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(
                  color: isExecuted ? VeriVoiceColors.emerald50 : prioBg,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Text(
                  isExecuted ? 'Executed' : draft.priorityLabel,
                  style: TextStyle(
                    color: isExecuted ? VeriVoiceColors.emerald700 : prioFg,
                    fontSize: 10,
                    fontWeight: FontWeight.w600,
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            draft.displayTitle,
            maxLines: 2,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              fontSize: 13,
              fontWeight: FontWeight.w600,
              color: VeriVoiceColors.onSurface,
            ),
          ),
          const SizedBox(height: 4),
          Row(
            children: [
              Icon(
                draft.actionType == 'SendEmailDraft'
                    ? Icons.mark_email_unread_outlined
                    : Icons.mic_none,
                size: 14,
                color: VeriVoiceColors.tertiary,
              ),
              const SizedBox(width: 5),
              Expanded(
                child: Text(
                  draft.sourceLabel,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 11,
                    color: VeriVoiceColors.onSurfaceVariant,
                  ),
                ),
              ),
            ],
          ),
          if (isFailed && draft.errorMessage != null) ...[
            const SizedBox(height: 6),
            Text(
              draft.errorMessage!,
              style: const TextStyle(fontSize: 11, color: VeriVoiceColors.error),
            ),
          ],
          if (isExecuted && draft.externalRefUrl != null) ...[
            const SizedBox(height: 6),
            Text(
              'Synced: ${draft.externalRefUrl}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: monoCodeStyle.copyWith(
                fontSize: 11,
                color: VeriVoiceColors.emerald700,
              ),
            ),
          ],
          if (!isExecuted) ...[
            const SizedBox(height: 10),
            // Human-in-the-loop Banner (PRD Section 27)
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: VeriVoiceColors.surfaceLow,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                children: [
                  Icon(Icons.verified_user_outlined,
                      size: 13, color: VeriVoiceColors.primaryContainer),
                  SizedBox(width: 5),
                  Expanded(
                    child: Text(
                      'Human Approval Required before external write',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w500,
                        color: VeriVoiceColors.onSurfaceVariant,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                Expanded(
                  child: FilledButton.icon(
                    onPressed: (isInFlight || isViewer)
                        ? null
                        : () async {
                            final msg = await ref
                                .read(verivoiceProvider.notifier)
                                .approveDraft(draft);
                            if (context.mounted && msg != null) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(content: Text(msg)),
                              );
                            }
                          },
                    style: FilledButton.styleFrom(
                      backgroundColor: VeriVoiceColors.primaryContainer,
                      minimumSize: const Size(48, 40),
                      padding: const EdgeInsets.symmetric(horizontal: 10),
                      shape: RoundedRectangleBorder(
                        borderRadius: BorderRadius.circular(6),
                      ),
                    ),
                    icon: isInFlight
                        ? const SizedBox(
                            width: 14,
                            height: 14,
                            child: CircularProgressIndicator(
                              strokeWidth: 2,
                              color: Colors.white,
                            ),
                          )
                        : Icon(
                            draft.actionType == 'SendEmailDraft'
                                ? Icons.save_outlined
                                : Icons.send_outlined,
                            size: 15,
                          ),
                    label: Text(
                      isFailed
                          ? 'Retry Push'
                          : draft.actionType == 'SendEmailDraft'
                              ? 'Save Draft'
                              : draft.badgeLabel == 'Scope Alert'
                                  ? 'Create Story'
                                  : 'Push to Jira',
                      style: const TextStyle(fontSize: 12),
                    ),
                  ),
                ),
                const SizedBox(width: 6),
                TextButton(
                  onPressed: isViewer
                      ? null
                      : () => _openEditModal(context, ref, draft),
                  style: TextButton.styleFrom(
                    minimumSize: const Size(44, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Edit', style: TextStyle(fontSize: 12)),
                ),
                TextButton(
                  onPressed: isViewer
                      ? null
                      : () async {
                          final ok = await ref
                              .read(verivoiceProvider.notifier)
                              .discardDraft(draft.draftId);
                          if (context.mounted && ok) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              SnackBar(
                                duration: const Duration(seconds: 5),
                                content: const Text('Draft discarded.'),
                                action: SnackBarAction(
                                  label: 'Undo',
                                  onPressed: () {
                                    ref
                                        .read(verivoiceProvider.notifier)
                                        .undoDiscard(draft.draftId);
                                  },
                                ),
                              ),
                            );
                          }
                        },
                  style: TextButton.styleFrom(
                    foregroundColor: VeriVoiceColors.outline,
                    minimumSize: const Size(44, 40),
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                  ),
                  child: const Text('Dismiss', style: TextStyle(fontSize: 12)),
                ),
              ],
            ),
          ],
        ],
      ),
    );
  }

  void _openEditModal(
    BuildContext context,
    WidgetRef ref,
    PendingActionDraft draft,
  ) {
    final isJira = draft.actionType == 'CreateJiraTicket';
    final summaryCtrl = TextEditingController(
      text: isJira
          ? (draft.payload['summary'] as String? ?? '')
          : (draft.payload['subject'] as String? ?? ''),
    );
    final bodyCtrl = TextEditingController(
      text: isJira
          ? (draft.payload['description'] as String? ?? '')
          : (draft.payload['body'] as String? ?? ''),
    );
    final assigneeOrRecipientsCtrl = TextEditingController(
      text: isJira
          ? (draft.payload['assignee'] as String? ?? '')
          : ((draft.payload['recipients'] as List?)?.join(', ') ?? ''),
    );
    String priority = (draft.payload['priority'] as String?) ?? 'Medium';

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModalState) => AlertDialog(
          title: Text(isJira ? 'Edit Draft Jira Ticket' : 'Edit Gmail Draft'),
          content: SizedBox(
            width: 460,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  TextField(
                    controller: summaryCtrl,
                    decoration: InputDecoration(
                      labelText: isJira ? 'Summary *' : 'Subject *',
                    ),
                  ),
                  const SizedBox(height: 12),
                  TextField(
                    controller: assigneeOrRecipientsCtrl,
                    decoration: InputDecoration(
                      labelText:
                          isJira ? 'Assignee' : 'Recipients (comma-separated) *',
                    ),
                  ),
                  if (isJira) ...[
                    const SizedBox(height: 12),
                    DropdownButtonFormField<String>(
                      initialValue: priority,
                      decoration: const InputDecoration(labelText: 'Priority'),
                      items: const ['High', 'Medium', 'Low']
                          .map((p) => DropdownMenuItem(value: p, child: Text(p)))
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setModalState(() => priority = v);
                      },
                    ),
                  ],
                  const SizedBox(height: 12),
                  TextField(
                    controller: bodyCtrl,
                    maxLines: 5,
                    decoration: InputDecoration(
                      labelText: isJira ? 'Description' : 'Email Body',
                    ),
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                final patch = isJira
                    ? {
                        'summary': summaryCtrl.text.trim(),
                        'description': bodyCtrl.text.trim(),
                        'assignee': assigneeOrRecipientsCtrl.text.trim(),
                        'priority': priority,
                      }
                    : {
                        'subject': summaryCtrl.text.trim(),
                        'body': bodyCtrl.text.trim(),
                        'recipients': assigneeOrRecipientsCtrl.text
                            .split(',')
                            .map((s) => s.trim())
                            .where((s) => s.isNotEmpty)
                            .toList(),
                      };
                final ok = await ref
                    .read(verivoiceProvider.notifier)
                    .updateDraft(draft.draftId, patch);
                if (ctx.mounted && ok) {
                  Navigator.of(ctx).pop();
                }
              },
              child: const Text('Save Changes'),
            ),
          ],
        ),
      ),
    );
  }
}
