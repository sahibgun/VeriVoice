import 'package:flutter/material.dart';
import '../core/models/models.dart';
import '../core/theme/verivoice_theme.dart';

class PipelineStepper extends StatelessWidget {
  final VerificationAudit audit;

  const PipelineStepper({super.key, required this.audit});

  @override
  Widget build(BuildContext context) {
    final metCount =
        audit.acBreakdown.where((c) => c.status == 'Met').length;
    final totalCount = audit.acBreakdown.length;
    final hasPr = audit.githubPrNumber != null;

    final step2State = audit.verdict == 'Mismatch'
        ? _StepState.error
        : hasPr
            ? _StepState.done
            : _StepState.pending;

    final step3State = switch (audit.verdict) {
      'Verified' => _StepState.done,
      'Partial' => _StepState.warning,
      'Mismatch' => _StepState.blocked,
      _ => _StepState.pending,
    };

    final step4State =
        audit.verdict == 'Verified' ? _StepState.doneStrong : _StepState.pending;

    final step2Label = audit.verdict == 'Mismatch'
        ? 'Mismatch / Blocker'
        : hasPr
            ? 'Code PR (#${audit.githubPrNumber})'
            : 'No Linked PR';

    final step3Label = switch (audit.verdict) {
      'Verified' => 'AI Verified',
      'Partial' => 'Partial: $metCount/$totalCount AC',
      'Mismatch' => 'Blocked',
      'Unlinked' => 'Unlinked PR',
      _ => 'Needs Review',
    };

    final step4Label = audit.verdict == 'Verified'
        ? 'Verified: $metCount/$totalCount AC'
        : 'Ready for UAT';

    return Container(
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLow.withValues(alpha: 0.7),
        borderRadius: BorderRadius.circular(10),
      ),
      child: LayoutBuilder(
        builder: (context, constraints) {
          final isNarrow = constraints.maxWidth < 560;
          final steps = [
            _StepBox(
              stepNumber: 'Step 01',
              title: 'Scoped (Jira)',
              state: _StepState.done,
            ),
            _StepBox(
              stepNumber: 'Step 02',
              title: step2Label,
              state: step2State,
            ),
            _StepBox(
              stepNumber: 'Step 03',
              title: step3Label,
              state: step3State,
            ),
            _StepBox(
              stepNumber: 'Step 04',
              title: step4Label,
              state: step4State,
            ),
          ];

          if (isNarrow) {
            return Column(
              children: [
                Row(
                  children: [
                    Expanded(child: steps[0]),
                    const SizedBox(width: 6),
                    Expanded(child: steps[1]),
                  ],
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(child: steps[2]),
                    const SizedBox(width: 6),
                    Expanded(child: steps[3]),
                  ],
                ),
              ],
            );
          }

          return Row(
            children: [
              for (var i = 0; i < steps.length; i++) ...[
                Expanded(child: steps[i]),
                if (i < steps.length - 1) const SizedBox(width: 8),
              ],
            ],
          );
        },
      ),
    );
  }
}

enum _StepState { done, doneStrong, warning, error, blocked, pending }

class _StepBox extends StatelessWidget {
  final String stepNumber;
  final String title;
  final _StepState state;

  const _StepBox({
    required this.stepNumber,
    required this.title,
    required this.state,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (state) {
      _StepState.done => (
          VeriVoiceColors.emerald50,
          VeriVoiceColors.emerald700,
          Icons.check_circle,
        ),
      _StepState.doneStrong => (
          VeriVoiceColors.emerald100,
          VeriVoiceColors.emerald900,
          Icons.verified,
        ),
      _StepState.warning => (
          VeriVoiceColors.amber50,
          VeriVoiceColors.amber800,
          Icons.warning_amber_rounded,
        ),
      _StepState.error => (
          VeriVoiceColors.rose50,
          VeriVoiceColors.rose700,
          Icons.error,
        ),
      _StepState.blocked => (
          VeriVoiceColors.surfaceContainer,
          VeriVoiceColors.outline,
          Icons.block,
        ),
      _StepState.pending => (
          VeriVoiceColors.surfaceContainer,
          VeriVoiceColors.outline,
          Icons.radio_button_unchecked,
        ),
    };

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
      decoration: BoxDecoration(
        color: bg,
        borderRadius: BorderRadius.circular(8),
      ),
      child: Row(
        children: [
          Icon(icon, size: 18, color: fg),
          const SizedBox(width: 8),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  stepNumber.toUpperCase(),
                  style: TextStyle(
                    fontSize: 10,
                    fontWeight: FontWeight.w700,
                    color: fg,
                  ),
                ),
                Text(
                  title,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: state == _StepState.pending || state == _StepState.blocked
                        ? VeriVoiceColors.outline
                        : VeriVoiceColors.onSurface,
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
