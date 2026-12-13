import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class VoiceConsoleBar extends ConsumerStatefulWidget {
  const VoiceConsoleBar({super.key});

  @override
  ConsumerState<VoiceConsoleBar> createState() => _VoiceConsoleBarState();
}

class _VoiceConsoleBarState extends ConsumerState<VoiceConsoleBar> {
  final TextEditingController _fallbackCtrl = TextEditingController();

  @override
  void dispose() {
    _fallbackCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final headsetConnected = state.user?.audioPrefs.headsetConnected ?? true;
    final autoMute = state.user?.audioPrefs.autoMuteWithoutHeadset ?? true;
    final privacyMuted = autoMute && !headsetConnected;

    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        if (state.isListening)
          Container(
            margin: const EdgeInsets.only(bottom: 8),
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: VeriVoiceColors.surfaceLowest,
              borderRadius: BorderRadius.circular(16),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.12),
                  blurRadius: 16,
                ),
              ],
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    const Icon(Icons.graphic_eq,
                        color: VeriVoiceColors.error, size: 20),
                    const SizedBox(width: 8),
                    const Expanded(
                      child: Text(
                        'Listening & Parsing (Release or Execute)...',
                        style: TextStyle(
                          fontWeight: FontWeight.w600,
                          fontSize: 13,
                        ),
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, size: 18),
                      onPressed: () =>
                          notifier.stopPushToTalkAndExecute(manualFallbackText: ''),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                TextField(
                  controller: _fallbackCtrl
                    ..text = state.liveTranscript.isNotEmpty
                        ? state.liveTranscript
                        : _fallbackCtrl.text,
                  decoration: InputDecoration(
                    hintText: state.audits.isNotEmpty
                        ? 'Speak or edit noisy-audio transcript (e.g. "Audit ${state.audits.first.jiraIssueKey}")...'
                        : 'Speak or edit noisy-audio transcript (e.g. "Check sprint status")...',
                    isDense: true,
                  ),
                ),
                const SizedBox(height: 8),
                Row(
                  mainAxisAlignment: MainAxisAlignment.end,
                  children: [
                    TextButton(
                      onPressed: () => notifier.stopPushToTalkAndExecute(
                          manualFallbackText: ''),
                      child: const Text('Cancel'),
                    ),
                    const SizedBox(width: 8),
                    FilledButton(
                      onPressed: () {
                        final defaultQuery = state.audits.isNotEmpty
                            ? 'Audit ${state.audits.first.jiraIssueKey}'
                            : (state.sprints.isNotEmpty
                                ? 'Audit ${state.sprints.first.name}'
                                : 'Check sprint status');
                        final txt = _fallbackCtrl.text.trim().isNotEmpty
                            ? _fallbackCtrl.text.trim()
                            : defaultQuery;
                        _fallbackCtrl.clear();
                        notifier.stopPushToTalkAndExecute(
                            manualFallbackText: txt);
                      },
                      child: const Text('Execute Command'),
                    ),
                  ],
                ),
              ],
            ),
          ),

        // Audio Feedback Live Pill
        Container(
          margin: const EdgeInsets.only(bottom: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 5),
          decoration: BoxDecoration(
            color: const Color(0xFF213145).withValues(alpha: 0.92),
            borderRadius: BorderRadius.circular(999),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              Container(
                width: 7,
                height: 7,
                decoration: BoxDecoration(
                  color: state.isListening
                      ? VeriVoiceColors.error
                      : VeriVoiceColors.primaryFixed,
                  shape: BoxShape.circle,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                privacyMuted
                    ? 'Auto-Muted (No Headset) • Silent Cards Active'
                    : 'Gemini Live active • Headset suppression on',
                style: monoCodeStyle.copyWith(
                  fontSize: 11,
                  color: const Color(0xFFEAF1FF),
                ),
              ),
            ],
          ),
        ),

        // Flanked Hands-Free Voice Console
        Container(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
          decoration: BoxDecoration(
            color: VeriVoiceColors.surfaceLowest.withValues(alpha: 0.96),
            borderRadius: BorderRadius.circular(999),
            border: Border.all(
              color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.5),
            ),
            boxShadow: [
              BoxShadow(
                color: Colors.black.withValues(alpha: 0.1),
                blurRadius: 16,
                offset: const Offset(0, 4),
              ),
            ],
          ),
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              // Left: Text Mode
              Semantics(
                button: true,
                label: 'Silent Text Mode',
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () => openSilentTextDialog(context, ref),
                  child: const SizedBox(
                    height: 48,
                    width: 78,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.keyboard_outlined,
                            size: 20, color: VeriVoiceColors.onSurfaceVariant),
                        Text(
                          'TEXT MODE',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: VeriVoiceColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Center: Primary Push-to-Talk Orb
              Semantics(
                button: true,
                label: 'Push to Talk Voice Query',
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    // Barge-in: if currently speaking, interrupt playback immediately and start listening
                    if (state.isSpeaking) {
                      notifier.interruptVoice();
                      notifier.startPushToTalk();
                      return;
                    }

                    if (state.isListening) {
                      final txt = _fallbackCtrl.text.trim().isNotEmpty
                          ? _fallbackCtrl.text.trim()
                          : null;
                      _fallbackCtrl.clear();
                      notifier.stopPushToTalkAndExecute(manualFallbackText: txt);
                    } else {
                      notifier.startPushToTalk();
                    }
                  },
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 150),
                    height: 52,
                    padding: const EdgeInsets.symmetric(horizontal: 20),
                    decoration: BoxDecoration(
                      color: state.isListening
                          ? VeriVoiceColors.error
                          : (state.isProcessing
                              ? VeriVoiceColors.secondary
                              : (state.isSpeaking
                                  ? VeriVoiceColors.amber800
                                  : VeriVoiceColors.primaryContainer)),
                      borderRadius: BorderRadius.circular(999),
                      boxShadow: [
                        BoxShadow(
                          color: (state.isListening
                                  ? VeriVoiceColors.error
                                  : (state.isSpeaking
                                      ? VeriVoiceColors.amber800
                                      : VeriVoiceColors.primaryContainer))
                              .withValues(alpha: 0.3),
                          blurRadius: 10,
                          offset: const Offset(0, 3),
                        ),
                      ],
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(
                          state.isListening
                              ? Icons.graphic_eq
                              : (state.isProcessing
                                  ? Icons.hourglass_top
                                  : (state.isSpeaking
                                      ? Icons.volume_up
                                      : Icons.mic)),
                          color: Colors.white,
                          size: 22,
                        ),
                        const SizedBox(width: 8),
                        Text(
                          state.isListening
                              ? 'LISTENING (TAP TO SEND)'
                              : (state.isProcessing
                                  ? 'THINKING...'
                                  : (state.isSpeaking
                                      ? 'SPEAKING (BARGE-IN)'
                                      : 'TAP TO SPEAK')),
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.3,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),

              // Right: Interrupt (Barge-In)
              Semantics(
                button: true,
                label: 'Interrupt Audio Barge-In',
                child: InkWell(
                  borderRadius: BorderRadius.circular(999),
                  onTap: () {
                    notifier.interruptVoice();
                    ScaffoldMessenger.of(context).showSnackBar(
                      const SnackBar(
                        content: Text('Audio playback halted (<250ms barge-in).'),
                        duration: Duration(seconds: 1),
                      ),
                    );
                  },
                  child: const SizedBox(
                    height: 48,
                    width: 78,
                    child: Column(
                      mainAxisAlignment: MainAxisAlignment.center,
                      children: [
                        Icon(Icons.stop_circle_outlined,
                            size: 20, color: VeriVoiceColors.error),
                        Text(
                          'INTERRUPT',
                          style: TextStyle(
                            fontSize: 9,
                            fontWeight: FontWeight.w700,
                            color: VeriVoiceColors.error,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

Future<void> openSilentTextDialog(BuildContext context, WidgetRef ref) async {
  final state = ref.read(verivoiceProvider);
  final firstKey = state.audits.firstOrNull?.jiraIssueKey;
  final firstSprint = state.sprints.firstOrNull?.name;
  final ctrl = TextEditingController();
  await showDialog<void>(
    context: context,
    builder: (ctx) => AlertDialog(
      title: const Text('Ask VeriVoice (Silent / Voice Command)'),
      content: SizedBox(
        width: 460,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            TextField(
              controller: ctrl,
              autofocus: true,
              decoration: InputDecoration(
                hintText: firstKey != null
                    ? 'e.g. "Audit $firstKey" or "Check sprint status"'
                    : 'e.g. "Check sprint status" or "Dictate post-call note"',
              ),
              onSubmitted: (val) {
                if (val.trim().isNotEmpty) {
                  Navigator.of(ctx).pop();
                  ref.read(verivoiceProvider.notifier).navigateTo(AppSection.voiceHub);
                  ref.read(verivoiceProvider.notifier).submitVoiceOrTextQuery(val);
                }
              },
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                if (firstKey != null)
                  ActionChip(
                    label: Text('Audit $firstKey'),
                    onPressed: () {
                      ctrl.text = 'Audit $firstKey';
                    },
                  ),
                if (firstSprint != null)
                  ActionChip(
                    label: Text('Audit $firstSprint'),
                    onPressed: () {
                      ctrl.text = 'Audit the checkout stories marked Done in $firstSprint';
                    },
                  )
                else
                  ActionChip(
                    label: const Text('Check Sprint Status'),
                    onPressed: () {
                      ctrl.text = 'What is the status of our active sprint?';
                    },
                  ),
                ActionChip(
                  label: const Text('Dictate Post-Call Note'),
                  onPressed: () {
                    ctrl.text = 'Stepped out of team sync. Action items recorded.';
                  },
                ),
              ],
            ),
          ],
        ),
      ),
      actions: [
        TextButton(
          onPressed: () => Navigator.of(ctx).pop(),
          child: const Text('Cancel'),
        ),
        FilledButton(
          onPressed: () {
            final q = ctrl.text.trim();
            if (q.isNotEmpty) {
              Navigator.of(ctx).pop();
              ref.read(verivoiceProvider.notifier).unlockAudioGesture();
              ref.read(verivoiceProvider.notifier).navigateTo(AppSection.voiceHub);
              ref.read(verivoiceProvider.notifier).submitVoiceOrTextQuery(q);
            }
          },
          child: const Text('Run Query'),
        ),
      ],
    ),
  );
}
