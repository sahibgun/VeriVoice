import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';
import '../widgets/action_draft_card.dart';
import '../widgets/assisted_live_companion_drawer.dart';
import '../widgets/citation_chip.dart';
import '../widgets/pipeline_stepper.dart';
import '../widgets/status_badges.dart';

class VoiceHubScreen extends ConsumerStatefulWidget {
  const VoiceHubScreen({super.key});

  @override
  ConsumerState<VoiceHubScreen> createState() => _VoiceHubScreenState();
}

class _VoiceHubScreenState extends ConsumerState<VoiceHubScreen> {
  final TextEditingController _inputCtrl = TextEditingController();

  @override
  void dispose() {
    _inputCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final isDesktop = MediaQuery.sizeOf(context).width >= 1024;
    final pendingDrafts =
        state.drafts.where((d) => d.status == 'Pending').toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          // Top Ambient Live Metric Strip (matching Mobile Stitch design)
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Row(
                children: [
                  CircleAvatar(
                    radius: 4,
                    backgroundColor: VeriVoiceColors.primaryContainer,
                  ),
                  SizedBox(width: 8),
                  Text(
                    'CONTINUOUS ENGINE',
                    style: TextStyle(
                      fontSize: 11,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.6,
                      color: VeriVoiceColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              Row(
                children: [
                  Icon(
                    state.connectors.any((c) => c.status == 'connected')
                        ? Icons.sync
                        : Icons.sync_disabled,
                    size: 14,
                    color: state.connectors.any((c) => c.status == 'connected')
                        ? VeriVoiceColors.primaryContainer
                        : VeriVoiceColors.outline,
                  ),
                  const SizedBox(width: 5),
                  Text(
                    state.connectors.any((c) => c.status == 'connected')
                        ? 'Jira Cloud in sync'
                        : 'Connect Jira to sync',
                    style: monoCodeStyle.copyWith(
                      fontSize: 11,
                      color: VeriVoiceColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 16),

          // Desktop Command Input + Push-to-Talk Bar
          Container(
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
                Row(
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _inputCtrl,
                        decoration: InputDecoration(
                          hintText: state.audits.isNotEmpty
                              ? 'Ask by voice or silent text (e.g. "Audit ${state.audits.first.jiraIssueKey}", "What\'s blocking sprint cutoff?", or dictate a meeting note)...'
                              : 'Ask by voice or silent text (e.g. "Audit active sprint", "Check sprint status", or dictate a meeting note)...',
                          prefixIcon: const Icon(Icons.record_voice_over_outlined),
                        ),
                        onSubmitted: (val) {
                          if (val.trim().isNotEmpty) {
                            notifier.unlockAudioGesture();
                            notifier.submitVoiceOrTextQuery(val);
                            _inputCtrl.clear();
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: state.isProcessing
                          ? null
                          : () {
                              if (_inputCtrl.text.trim().isNotEmpty) {
                                notifier.unlockAudioGesture();
                                notifier.submitVoiceOrTextQuery(_inputCtrl.text);
                                _inputCtrl.clear();
                              }
                            },
                      icon: const Icon(Icons.send, size: 16),
                      label: const Text('Ask'),
                    ),
                    if (isDesktop) ...[
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          if (state.isListening) {
                            notifier.stopPushToTalkAndExecute(
                              manualFallbackText: _inputCtrl.text.trim().isNotEmpty
                                  ? _inputCtrl.text.trim()
                                  : null,
                            );
                            _inputCtrl.clear();
                          } else {
                            notifier.startPushToTalk();
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: state.isListening
                              ? VeriVoiceColors.error
                              : VeriVoiceColors.primaryFixed,
                          foregroundColor: state.isListening
                              ? Colors.white
                              : VeriVoiceColors.onPrimaryFixed,
                        ),
                        icon: Icon(
                          state.isListening ? Icons.graphic_eq : Icons.mic,
                          size: 18,
                        ),
                        label: Text(
                          state.isListening ? 'Listening (Tap to Send)' : 'Push to Talk',
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.icon(
                        onPressed: () {
                          if (state.isLiveSessionActive) {
                            notifier.stopAssistedLiveSession();
                          } else {
                            notifier.startAssistedLiveSession();
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: state.isLiveSessionActive
                              ? VeriVoiceColors.error
                              : const Color(0xFF4F46E5),
                          foregroundColor: Colors.white,
                        ),
                        icon: Icon(
                          state.isLiveSessionActive
                              ? Icons.call_end
                              : Icons.stream_rounded,
                          size: 18,
                        ),
                        label: Text(
                          state.isLiveSessionActive
                              ? 'End Live Session'
                              : 'Start Assisted Live Session',
                        ),
                      ),
                      if (state.isSpeaking || state.isProcessing) ...[
                        const SizedBox(width: 8),
                        IconButton(
                          tooltip: 'Interrupt (Barge-In)',
                          onPressed: notifier.interruptVoice,
                          icon: const Icon(Icons.stop_circle,
                              color: VeriVoiceColors.error),
                        ),
                      ],
                    ],
                  ],
                ),
                if (!isDesktop) ...[
                  const SizedBox(height: 10),
                  Row(
                    children: [
                      Expanded(
                        child: FilledButton.icon(
                          onPressed: () {
                            if (state.isLiveSessionActive) {
                              notifier.stopAssistedLiveSession();
                            } else {
                              notifier.startAssistedLiveSession();
                            }
                          },
                          style: FilledButton.styleFrom(
                            backgroundColor: state.isLiveSessionActive
                                ? VeriVoiceColors.error
                                : const Color(0xFF4F46E5),
                            foregroundColor: Colors.white,
                          ),
                          icon: Icon(
                            state.isLiveSessionActive
                                ? Icons.call_end
                                : Icons.stream_rounded,
                            size: 16,
                          ),
                          label: Text(
                            state.isLiveSessionActive
                                ? 'End Live Session'
                                : 'Assisted Live Session',
                          ),
                        ),
                      ),
                      const SizedBox(width: 8),
                      FilledButton.tonalIcon(
                        onPressed: () {
                          if (state.isListening) {
                            notifier.stopPushToTalkAndExecute();
                          } else {
                            notifier.startPushToTalk();
                          }
                        },
                        style: FilledButton.styleFrom(
                          backgroundColor: state.isListening
                              ? VeriVoiceColors.error
                              : VeriVoiceColors.primaryFixed,
                          foregroundColor: state.isListening
                              ? Colors.white
                              : VeriVoiceColors.onPrimaryFixed,
                        ),
                        icon: Icon(
                          state.isListening ? Icons.graphic_eq : Icons.mic,
                          size: 16,
                        ),
                        label: Text(state.isListening ? 'Stop' : 'Push to Talk'),
                      ),
                    ],
                  ),
                ],
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (state.sprints.isNotEmpty)
                      _QuickPromptChip(
                        label: 'Audit ${state.sprints.first.name}',
                        onTap: () {
                          notifier.unlockAudioGesture();
                          notifier.submitVoiceOrTextQuery(
                            'Audit the checkout stories marked Done in ${state.sprints.first.name}',
                          );
                        },
                      )
                    else
                      _QuickPromptChip(
                        label: 'Check Sprint Status',
                        onTap: () {
                          notifier.unlockAudioGesture();
                          notifier.submitVoiceOrTextQuery(
                            'What is the status of our active sprint?',
                          );
                        },
                      ),
                    if (state.audits.isNotEmpty) ...[
                      _QuickPromptChip(
                        label: 'What\'s blocking ${state.audits.first.jiraIssueKey}?',
                        onTap: () {
                          notifier.unlockAudioGesture();
                          notifier.submitVoiceOrTextQuery(
                            "What's blocking ${state.audits.first.jiraIssueKey} before sprint cutoff?",
                          );
                        },
                      ),
                      if (state.audits.length > 1)
                        _QuickPromptChip(
                          label: 'Audit ${state.audits[1].jiraIssueKey}',
                          onTap: () {
                            notifier.unlockAudioGesture();
                            notifier.submitVoiceOrTextQuery(
                              'Audit ${state.audits[1].jiraIssueKey}',
                            );
                          },
                        ),
                    ],
                    _QuickPromptChip(
                      label: 'Dictate Post-Call Note',
                      onTap: () {
                        notifier.unlockAudioGesture();
                        notifier.submitVoiceOrTextQuery(
                          state.audits.isNotEmpty
                              ? 'Stepped out of team sync. Agreed to review ${state.audits.first.jiraIssueKey} before Friday demo.'
                              : 'Stepped out of client sync. Discussed sprint commitments and deliverables.',
                        );
                      },
                    ),
                  ],
                ),
              ],
            ),
          ),

          const SizedBox(height: 20),

          // Assisted Gemini Live Companion Drawer (Active Continuous Session)
          if (state.isLiveSessionActive) ...[
            AssistedLiveCompanionDrawer(
              state: state,
              notifier: notifier,
            ),
          ],

          // Mobile Horizontal Snap-Scroll Pending Action Items (matching Stitch Mobile Design)
          if (!isDesktop && pendingDrafts.isNotEmpty) ...[
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Text(
                      'Pending Action Items',
                      style: TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 7, vertical: 2),
                      decoration: BoxDecoration(
                        color: VeriVoiceColors.primaryContainer,
                        borderRadius: BorderRadius.circular(999),
                      ),
                      child: Text(
                        '${pendingDrafts.length}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                    ),
                  ],
                ),
                TextButton(
                  onPressed: () =>
                      notifier.navigateTo(AppSection.notesAndReports),
                  child: const Text('See all ›'),
                ),
              ],
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 210,
              child: ListView.separated(
                scrollDirection: Axis.horizontal,
                itemCount: pendingDrafts.length,
                separatorBuilder: (_, _) => const SizedBox(width: 10),
                itemBuilder: (context, idx) => SizedBox(
                  width: 310,
                  child: ActionDraftCard(draft: pendingDrafts[idx], compact: true),
                ),
              ),
            ),
            const SizedBox(height: 20),
          ],

          // Latest Voice Audit Card (Default Glanceable Card + History)
          if (state.voiceCards.isEmpty && state.audits.isNotEmpty)
            _DefaultGlanceableVoiceAuditCard(
              audit: state.audits.first,
              isPlaying: state.activePlayingAudioId == 'default-proof' &&
                  state.isSpeaking,
              onToggleAudio: () => notifier.playAudioBrief(
                'default-proof',
                state.audits.first.spokenBrief,
              ),
              onOpenDetail: () =>
                  notifier.openStoryDetail(state.audits.first.jiraIssueKey),
            ),

          for (final card in state.voiceCards)
            Padding(
              padding: const EdgeInsets.only(bottom: 16),
              child: _VoiceResponseCard(
                entry: card,
                isPlaying:
                    state.activePlayingAudioId == card.id && state.isSpeaking,
                onToggleAudio: () =>
                    notifier.playAudioBrief(card.id, card.spokenBrief),
                onOpenStory: (key) => notifier.openStoryDetail(key),
              ),
            ),
        ],
      ),
    );
  }
}

class _QuickPromptChip extends StatelessWidget {
  final String label;
  final VoidCallback onTap;

  const _QuickPromptChip({required this.label, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return ActionChip(
      backgroundColor: VeriVoiceColors.surfaceLow,
      side: BorderSide(
        color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
      ),
      label: Text(
        label,
        style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w500),
      ),
      onPressed: onTap,
    );
  }
}

class _DefaultGlanceableVoiceAuditCard extends StatelessWidget {
  final VerificationAudit audit;
  final bool isPlaying;
  final VoidCallback onToggleAudio;
  final VoidCallback onOpenDetail;

  const _DefaultGlanceableVoiceAuditCard({
    required this.audit,
    required this.isPlaying,
    required this.onToggleAudio,
    required this.onOpenDetail,
  });

  @override
  Widget build(BuildContext context) {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.start,
      children: [
        Row(
          mainAxisAlignment: MainAxisAlignment.spaceBetween,
          children: [
            const Row(
              children: [
                Icon(Icons.graphic_eq,
                    size: 18, color: VeriVoiceColors.primaryContainer),
                SizedBox(width: 6),
                Text(
                  'LATEST VOICE AUDIT • 4M AGO',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w700,
                    letterSpacing: 0.6,
                    color: VeriVoiceColors.onSurfaceVariant,
                  ),
                ),
              ],
            ),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
              decoration: BoxDecoration(
                color: VeriVoiceColors.surfaceContainer,
                borderRadius: BorderRadius.circular(4),
              ),
              child: Text(
                'Confidence: ${audit.confidence}',
                style: monoCodeStyle.copyWith(fontSize: 11),
              ),
            ),
          ],
        ),
        const SizedBox(height: 8),
        Container(
          width: double.infinity,
          padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
          decoration: BoxDecoration(
            color: VeriVoiceColors.surfaceLow,
            borderRadius: BorderRadius.circular(10),
          ),
          child: Row(
            children: [
              const Icon(Icons.record_voice_over,
                  size: 18, color: VeriVoiceColors.primaryContainer),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  '“Audit ${audit.jiraIssueKey}: ${audit.storyTitle}”',
                  style: const TextStyle(fontSize: 14, fontStyle: FontStyle.italic),
                ),
              ),
            ],
          ),
        ),
        const SizedBox(height: 10),
        Container(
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
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Container(
                              padding: const EdgeInsets.symmetric(
                                  horizontal: 6, vertical: 2),
                              decoration: BoxDecoration(
                                color: VeriVoiceColors.primaryFixed,
                                borderRadius: BorderRadius.circular(4),
                              ),
                              child: Text(
                                audit.jiraIssueKey,
                                style: monoCodeStyle.copyWith(
                                  color: VeriVoiceColors.primaryContainer,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                audit.storyTitle,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w600,
                                ),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          audit.storySubtitle,
                          style: const TextStyle(
                            fontSize: 12,
                            color: VeriVoiceColors.onSurfaceVariant,
                          ),
                        ),
                      ],
                    ),
                  ),
                  VerdictBadge(verdict: audit.verdict),
                ],
              ),
              const SizedBox(height: 12),
              PipelineStepper(audit: audit),
              const SizedBox(height: 12),
              Container(
                padding: const EdgeInsets.all(12),
                decoration: BoxDecoration(
                  color: VeriVoiceColors.errorContainer.withValues(alpha: 0.45),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Icon(Icons.sync_problem,
                            size: 17, color: VeriVoiceColors.onErrorContainer),
                        const SizedBox(width: 6),
                        Text(
                          audit.summaryHeadline,
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: VeriVoiceColors.onErrorContainer,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 4),
                    Text(
                      audit.plainEnglishSummary,
                      style: const TextStyle(fontSize: 13),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final c in audit.citations)
                    CitationChip(citation: c, originScreen: 'voice_hub'),
                  ActionChip(
                    avatar: Icon(
                      isPlaying ? Icons.pause : Icons.play_arrow,
                      size: 16,
                      color: VeriVoiceColors.primaryContainer,
                    ),
                    backgroundColor: isPlaying
                        ? VeriVoiceColors.primaryFixed
                        : VeriVoiceColors.secondaryContainer,
                    label: Text(
                      isPlaying ? 'Playing Brief...' : 'Audio Proof (14s)',
                      style: const TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                    onPressed: onToggleAudio,
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Align(
                alignment: Alignment.centerRight,
                child: TextButton(
                  onPressed: onOpenDetail,
                  child: const Text('View AC Breakdown & Diff Patch →'),
                ),
              ),
            ],
          ),
        ),
      ],
    );
  }
}

class _VoiceResponseCard extends StatelessWidget {
  final VoiceCardEntry entry;
  final bool isPlaying;
  final VoidCallback onToggleAudio;
  final void Function(String issueKey) onOpenStory;

  const _VoiceResponseCard({
    required this.entry,
    required this.isPlaying,
    required this.onToggleAudio,
    required this.onOpenStory,
  });

  @override
  Widget build(BuildContext context) {
    final auditMap = entry.payload['audit'] as Map<String, dynamic>?;
    final audit =
        auditMap != null ? VerificationAudit.fromJson(auditMap) : null;
    final citationsRaw = (entry.payload['citations'] as List?) ?? [];
    final citations = citationsRaw
        .map((e) => CitationModel.fromJson(e as Map<String, dynamic>))
        .toList();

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
          // Spoken Prompt Header
          Container(
            width: double.infinity,
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
            decoration: BoxDecoration(
              color: VeriVoiceColors.surfaceLow,
              borderRadius: BorderRadius.circular(8),
            ),
            child: Row(
              children: [
                const Icon(Icons.record_voice_over,
                    size: 16, color: VeriVoiceColors.primaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    '“${entry.userPrompt}”',
                    style: const TextStyle(
                        fontSize: 13, fontStyle: FontStyle.italic),
                  ),
                ),
                Text(
                  '${entry.latencyMs}ms',
                  style: monoCodeStyle.copyWith(
                      fontSize: 10, color: VeriVoiceColors.outline),
                ),
              ],
            ),
          ),
          const SizedBox(height: 12),

          if (entry.privacyMuted)
            Container(
              margin: const EdgeInsets.only(bottom: 10),
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
              decoration: BoxDecoration(
                color: VeriVoiceColors.amber50,
                borderRadius: BorderRadius.circular(6),
              ),
              child: const Row(
                children: [
                  Icon(Icons.volume_off,
                      size: 15, color: VeriVoiceColors.amber800),
                  SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      'Headset disconnected — Auto-Muted to silent text card. Tap Play Audio if desired.',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w500,
                        color: VeriVoiceColors.amber800,
                      ),
                    ),
                  ),
                ],
              ),
            ),

          // Spoken brief (voice-optimized text)
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: VeriVoiceColors.surfaceLow,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Icon(Icons.volume_up,
                    size: 18, color: VeriVoiceColors.primaryContainer),
                const SizedBox(width: 8),
                Expanded(
                  child: Text(
                    entry.spokenBrief,
                    style: const TextStyle(
                      fontSize: 14,
                      fontWeight: FontWeight.w500,
                      height: 1.45,
                      color: VeriVoiceColors.onSurface,
                    ),
                  ),
                ),
              ],
            ),
          ),

          // Detailed UI response if different or present
          if (entry.uiResponse != null && entry.uiResponse != entry.spokenBrief) ...[
            const SizedBox(height: 10),
            Container(
              padding: const EdgeInsets.all(12),
              decoration: BoxDecoration(
                color: VeriVoiceColors.surfaceLowest,
                borderRadius: BorderRadius.circular(10),
                border: Border.all(
                  color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  const Row(
                    children: [
                      Icon(Icons.notes, size: 15, color: VeriVoiceColors.outline),
                      SizedBox(width: 6),
                      Text(
                        'KNOWLEDGE BASE DETAILS',
                        style: TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          letterSpacing: 0.5,
                          color: VeriVoiceColors.outline,
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 6),
                  Text(
                    entry.uiResponse!,
                    style: const TextStyle(
                      fontSize: 13,
                      height: 1.4,
                      color: VeriVoiceColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
            ),
          ],

          // Referenced Jira tickets / KB items badges
          if (entry.referencedItems.isNotEmpty || entry.kbSources.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                for (final item in entry.referencedItems)
                  ActionChip(
                    avatar: const Icon(Icons.link, size: 14, color: VeriVoiceColors.primaryContainer),
                    backgroundColor: VeriVoiceColors.primaryFixed,
                    label: Text(
                      item,
                      style: monoCodeStyle.copyWith(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: VeriVoiceColors.primaryContainer,
                      ),
                    ),
                    onPressed: () => onOpenStory(item),
                  ),
                for (final src in entry.kbSources)
                  if (!entry.referencedItems.contains(src['id']) && !entry.referencedItems.contains(src['key']))
                    Chip(
                      avatar: const Icon(Icons.source, size: 14, color: VeriVoiceColors.outline),
                      backgroundColor: VeriVoiceColors.surfaceContainer,
                      label: Text(
                        src['title'] ?? src['id'] ?? 'Source',
                        style: const TextStyle(fontSize: 11),
                      ),
                    ),
              ],
            ),
          ],

          // PR Pipeline stepper ONLY when showPrPipeline is true AND audit is present
          if (entry.showPrPipeline && audit != null) ...[
            const SizedBox(height: 12),
            PipelineStepper(audit: audit),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                VerdictBadge(verdict: audit.verdict),
                for (final c in audit.citations)
                  CitationChip(citation: c, originScreen: 'voice_hub'),
              ],
            ),
            const SizedBox(height: 8),
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(
                onPressed: () => onOpenStory(audit.jiraIssueKey),
                child: Text('Open ${audit.jiraIssueKey} Detail →'),
              ),
            ),
          ] else if (citations.isNotEmpty) ...[
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in citations)
                  CitationChip(citation: c, originScreen: 'voice_hub'),
              ],
            ),
          ],

          const SizedBox(height: 8),
          ActionChip(
            avatar: Icon(
              isPlaying ? Icons.pause : Icons.play_arrow,
              size: 16,
              color: VeriVoiceColors.primaryContainer,
            ),
            backgroundColor: isPlaying
                ? VeriVoiceColors.primaryFixed
                : VeriVoiceColors.secondaryContainer,
            label: Text(
              isPlaying ? 'Pause Audio' : 'Play Audio Brief',
              style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600),
            ),
            onPressed: onToggleAudio,
          ),
        ],
      ),
    );
  }
}
