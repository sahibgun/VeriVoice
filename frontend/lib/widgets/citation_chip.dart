import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class CitationChip extends ConsumerWidget {
  final CitationModel citation;
  final String originScreen;

  const CitationChip({
    super.key,
    required this.citation,
    required this.originScreen,
  });

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final (icon, iconColor) = switch (citation.sourceType) {
      'jira' => (Icons.view_kanban_outlined, const Color(0xFF2563EB)),
      'github' => (Icons.commit, VeriVoiceColors.onSurface),
      'email' => (Icons.mail_outline, VeriVoiceColors.secondary),
      _ => (Icons.record_voice_over_outlined, VeriVoiceColors.primaryContainer),
    };

    return Semantics(
      button: true,
      label: 'Open citation ${citation.title}',
      child: InkWell(
        borderRadius: BorderRadius.circular(6),
        onTap: () async {
          ref.read(verivoiceProvider.notifier).trackCitationClick(
                citation.sourceType,
                originScreen,
                citation.id,
              );
          final uri = Uri.tryParse(citation.url);
          if (uri != null &&
              (uri.scheme == 'https' || uri.scheme == 'http')) {
            await launchUrl(uri, mode: LaunchMode.externalApplication);
          }
          if (context.mounted) {
            ScaffoldMessenger.of(context).showSnackBar(
              SnackBar(
                content: Text('Citation verified: ${citation.title} (${citation.url})'),
                duration: const Duration(seconds: 2),
              ),
            );
          }
        },
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(
            color: VeriVoiceColors.surfaceContainer,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(
              color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
            ),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(icon, size: 14, color: iconColor),
              const SizedBox(width: 6),
              Text(
                citation.title,
                style: monoCodeStyle.copyWith(
                  fontSize: 11,
                  color: VeriVoiceColors.onSurface,
                ),
              ),
              const SizedBox(width: 4),
              const Icon(
                Icons.open_in_new,
                size: 12,
                color: VeriVoiceColors.outline,
              ),
            ],
          ),
        ),
      ),
    );
  }
}
