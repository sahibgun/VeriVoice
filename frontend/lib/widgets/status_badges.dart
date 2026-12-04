import 'package:flutter/material.dart';
import '../core/theme/verivoice_theme.dart';

class VerdictBadge extends StatelessWidget {
  final String verdict;
  final bool compact;

  const VerdictBadge({
    super.key,
    required this.verdict,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon, label) = switch (verdict) {
      'Verified' => (
          VeriVoiceColors.emerald50,
          VeriVoiceColors.emerald700,
          Icons.verified_outlined,
          'Verified',
        ),
      'Partial' => (
          VeriVoiceColors.amber50,
          VeriVoiceColors.amber800,
          Icons.warning_amber_rounded,
          'Partial',
        ),
      'Mismatch' => (
          VeriVoiceColors.rose50,
          VeriVoiceColors.rose700,
          Icons.error_outline,
          'Mismatch',
        ),
      'Unlinked' => (
          VeriVoiceColors.surfaceContainer,
          VeriVoiceColors.secondary,
          Icons.link_off,
          'Unlinked PR',
        ),
      _ => (
          VeriVoiceColors.surfaceContainer,
          VeriVoiceColors.onSurfaceVariant,
          Icons.help_outline,
          'Needs Review',
        ),
    };

    return Semantics(
      label: 'Verification status: $label',
      child: Container(
        padding: EdgeInsets.symmetric(
          horizontal: compact ? 8 : 10,
          vertical: compact ? 3 : 5,
        ),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
          border: Border.all(color: fg.withValues(alpha: 0.28)),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: compact ? 14 : 16, color: fg),
            const SizedBox(width: 5),
            Text(
              label,
              style: TextStyle(
                color: fg,
                fontSize: compact ? 11 : 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class AcStatusPill extends StatelessWidget {
  final String status;

  const AcStatusPill({super.key, required this.status});

  @override
  Widget build(BuildContext context) {
    final (bg, fg, icon) = switch (status) {
      'Met' => (
          VeriVoiceColors.tertiaryFixed,
          VeriVoiceColors.onTertiaryFixed,
          Icons.check_circle_outline,
        ),
      'Missing' => (
          VeriVoiceColors.errorContainer,
          VeriVoiceColors.onErrorContainer,
          Icons.warning_amber_rounded,
        ),
      'Partial' => (
          VeriVoiceColors.amber100,
          VeriVoiceColors.amber800,
          Icons.timelapse,
        ),
      _ => (
          VeriVoiceColors.surfaceContainer,
          VeriVoiceColors.onSurfaceVariant,
          Icons.help_outline,
        ),
    };

    return Semantics(
      label: 'Acceptance criterion status: $status',
      child: Container(
        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
        decoration: BoxDecoration(
          color: bg,
          borderRadius: BorderRadius.circular(999),
        ),
        child: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(icon, size: 13, color: fg),
            const SizedBox(width: 4),
            Text(
              status,
              style: TextStyle(
                color: fg,
                fontSize: 11,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
