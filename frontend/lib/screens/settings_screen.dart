import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class SettingsScreen extends ConsumerStatefulWidget {
  const SettingsScreen({super.key});

  @override
  ConsumerState<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends ConsumerState<SettingsScreen> {
  final TextEditingController _termCtrl = TextEditingController();

  @override
  void dispose() {
    _termCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final user = state.user!;
    final prefs = user.audioPrefs;

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 760),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Settings & Audio Preferences',
              style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
            ),
            const SizedBox(height: 16),

            // Voice & Audio Preferences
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
                    'Voice & Open-Office Privacy',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Commute Mode (25s Pyramid Briefs)'),
                    subtitle: const Text(
                        'Optimizes spoken responses for earbuds & noisy environments.'),
                    value: prefs.commuteMode,
                    onChanged: (v) => notifier.updateAudioPrefs(
                      prefs.copyWith(commuteMode: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Auto-Mute on Speaker without Headset'),
                    subtitle: const Text(
                        'Automatically switches spoken output to silent text cards when headset is disconnected.'),
                    value: prefs.autoMuteWithoutHeadset,
                    onChanged: (v) => notifier.updateAudioPrefs(
                      prefs.copyWith(autoMuteWithoutHeadset: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text('Headset / Earbuds Connected'),
                    subtitle: const Text(
                        'Toggle to verify speaker privacy auto-mute behavior.'),
                    value: prefs.headsetConnected,
                    onChanged: (v) => notifier.updateAudioPrefs(
                      prefs.copyWith(headsetConnected: v),
                    ),
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Project Glossary Biasing (FR-010, max 100 terms)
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
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Project Glossary Biasing (FR-010)',
                        style: TextStyle(
                            fontSize: 16, fontWeight: FontWeight.w600),
                      ),
                      Text(
                        '${state.glossaryTerms.length} / 100 terms',
                        style: monoCodeStyle,
                      ),
                    ],
                  ),
                  const SizedBox(height: 4),
                  const Text(
                    'Domain acronyms, Jira keys, and teammate names injected into voice sessions for noisy-audio accuracy.',
                    style: TextStyle(
                        fontSize: 12, color: VeriVoiceColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 12),
                  Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _termCtrl,
                          decoration: const InputDecoration(
                            hintText: 'Add glossary term (e.g. PROJ-450, PCI-DSS)...',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton(
                        onPressed: user.role == 'Executive'
                            ? null
                            : () {
                                final t = _termCtrl.text.trim();
                                if (t.isNotEmpty) {
                                  notifier.updateGlossary(
                                    [...state.glossaryTerms, t],
                                  );
                                  _termCtrl.clear();
                                }
                              },
                        child: const Text('Add Term'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 12),
                  Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final term in state.glossaryTerms)
                        Chip(
                          label: Text(term, style: monoCodeStyle),
                          onDeleted: user.role == 'Executive'
                              ? null
                              : () {
                                  notifier.updateGlossary(
                                    state.glossaryTerms
                                        .where((x) => x != term)
                                        .toList(),
                                  );
                                },
                        ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Account & Data Governance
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
                  Text(
                    'Account: ${user.name} (${user.role}) • ${user.email}',
                    style: const TextStyle(
                        fontSize: 14, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    children: [
                      OutlinedButton.icon(
                        onPressed: () async {
                          final data = await ref
                              .read(apiClientProvider)
                              .get('/api/settings/export');
                          await Clipboard.setData(
                            ClipboardData(
                              text: const JsonEncoder.withIndent('  ')
                                  .convert(data),
                            ),
                          );
                          if (context.mounted) {
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                content: Text(
                                    'Workspace data JSON copied to clipboard.'),
                              ),
                            );
                          }
                        },
                        icon: const Icon(Icons.download, size: 17),
                        label: const Text('Export Workspace JSON'),
                      ),
                      FilledButton.tonalIcon(
                        onPressed: notifier.signOut,
                        icon: const Icon(Icons.logout, size: 17),
                        label: const Text('Sign Out SSO'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
