import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class OnboardingScreen extends ConsumerWidget {
  const OnboardingScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final user = state.user!;
    final prefs = user.audioPrefs;

    return Scaffold(
      backgroundColor: VeriVoiceColors.surface,
      body: Center(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(24),
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 620),
            child: Container(
              padding: const EdgeInsets.all(28),
              decoration: BoxDecoration(
                color: VeriVoiceColors.surfaceLowest,
                borderRadius: BorderRadius.circular(16),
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
                        'Inherited Trust & Audio Privacy',
                        style: TextStyle(
                          fontSize: 20,
                          fontWeight: FontWeight.w700,
                          color: VeriVoiceColors.onSurface,
                        ),
                      ),
                      TextButton(
                        onPressed: notifier.completeOnboarding,
                        child: const Text('Skip Setup'),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Signed in as ${user.name} (${user.role}). VeriVoice strictly scopes every query to your existing corporate permissions.',
                    style: const TextStyle(
                      fontSize: 13,
                      color: VeriVoiceColors.onSurfaceVariant,
                    ),
                  ),
                  const SizedBox(height: 18),
                  const Text(
                    'VERIFIED CONNECTOR SCOPES',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: VeriVoiceColors.outline,
                    ),
                  ),
                  const SizedBox(height: 10),
                  for (final c in state.connectors)
                    Container(
                      margin: const EdgeInsets.only(bottom: 8),
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: VeriVoiceColors.surfaceLow,
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            c.status == 'ReauthRequired'
                                ? Icons.warning_amber_rounded
                                : Icons.verified_user_outlined,
                            color: c.status == 'ReauthRequired'
                                ? VeriVoiceColors.amber800
                                : VeriVoiceColors.emerald700,
                          ),
                          const SizedBox(width: 12),
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  c.name,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                Text(
                                  '${c.provider} • ${c.rbacMode}',
                                  style: const TextStyle(
                                    fontSize: 11,
                                    color: VeriVoiceColors.onSurfaceVariant,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 8, vertical: 3),
                            decoration: BoxDecoration(
                              color: c.status == 'ReauthRequired'
                                  ? VeriVoiceColors.amber100
                                  : VeriVoiceColors.emerald50,
                              borderRadius: BorderRadius.circular(999),
                            ),
                            child: Text(
                              c.status,
                              style: TextStyle(
                                fontSize: 11,
                                fontWeight: FontWeight.w600,
                                color: c.status == 'ReauthRequired'
                                    ? VeriVoiceColors.amber800
                                    : VeriVoiceColors.emerald700,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  const SizedBox(height: 16),
                  const Text(
                    'OPEN-OFFICE & COMMUTE AUDIO PRIVACY',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: VeriVoiceColors.outline,
                    ),
                  ),
                  const SizedBox(height: 8),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Auto-Mute on Speaker without Headset',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Never play confidential project updates aloud unless earbuds/headset are connected.',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: prefs.autoMuteWithoutHeadset,
                    onChanged: (v) => notifier.updateAudioPrefs(
                      prefs.copyWith(autoMuteWithoutHeadset: v),
                    ),
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: const Text(
                      'Commute Mode (25s Pyramid Briefs)',
                      style:
                          TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                    ),
                    subtitle: const Text(
                      'Keep spoken summaries concise with glanceable traffic-light verification cards.',
                      style: TextStyle(fontSize: 12),
                    ),
                    value: prefs.commuteMode,
                    onChanged: (v) => notifier.updateAudioPrefs(
                      prefs.copyWith(commuteMode: v),
                    ),
                  ),
                  const SizedBox(height: 20),
                  SizedBox(
                    width: double.infinity,
                    child: FilledButton.icon(
                      onPressed: () {
                        notifier.completeOnboarding();
                        notifier.submitVoiceOrTextQuery(
                          'Audit PROJ-412',
                          inputMode: 'text',
                        );
                      },
                      icon: const Icon(Icons.graphic_eq),
                      label: const Text('Enter Workspace & Run First Audit'),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
