import 'package:flutter/material.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class AssistedLiveCompanionDrawer extends StatefulWidget {
  final VeriVoiceState state;
  final VeriVoiceController notifier;

  const AssistedLiveCompanionDrawer({
    super.key,
    required this.state,
    required this.notifier,
  });

  @override
  State<AssistedLiveCompanionDrawer> createState() =>
      _AssistedLiveCompanionDrawerState();
}

class _AssistedLiveCompanionDrawerState
    extends State<AssistedLiveCompanionDrawer> with SingleTickerProviderStateMixin {
  final ScrollController _transcriptScrollCtrl = ScrollController();
  final TextEditingController _silentMsgCtrl = TextEditingController();
  late AnimationController _animCtrl;

  @override
  void initState() {
    super.initState();
    _animCtrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1400),
    )..repeat(reverse: true);
  }

  @override
  void didUpdateWidget(covariant AssistedLiveCompanionDrawer oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.state.liveTranscripts.length !=
        oldWidget.state.liveTranscripts.length) {
      _scrollToBottom();
    }
  }

  void _scrollToBottom() {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (_transcriptScrollCtrl.hasClients) {
        _transcriptScrollCtrl.animateTo(
          _transcriptScrollCtrl.position.maxScrollExtent,
          duration: const Duration(milliseconds: 250),
          curve: Curves.easeOut,
        );
      }
    });
  }

  @override
  void dispose() {
    _animCtrl.dispose();
    _transcriptScrollCtrl.dispose();
    _silentMsgCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = widget.state;
    final notifier = widget.notifier;
    final isDesktop = MediaQuery.sizeOf(context).width >= 1024;

    return Container(
      margin: const EdgeInsets.only(bottom: 20),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLowest,
        borderRadius: BorderRadius.circular(16),
        border: Border.all(
          color: const Color(0xFF6366F1).withValues(alpha: 0.35),
          width: 1.5,
        ),
        boxShadow: [
          BoxShadow(
            color: const Color(0xFF6366F1).withValues(alpha: 0.08),
            blurRadius: 24,
            offset: const Offset(0, 8),
          ),
        ],
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // 1. Live Session Top Control & Visualizer Bar
          _buildLiveHeader(state, notifier),

          // Diagnostic Error Banner if Live WebSocket fails or disconnects
          if (state.liveErrorMessage != null || state.liveSessionStatus == 'error') ...[
            _buildErrorBanner(state, notifier),
          ],

          const Divider(height: 1, color: VeriVoiceColors.outlineVariant),

          // 2. Main Live Body (Split View on Desktop, Stacked on Mobile)
          if (isDesktop)
            SizedBox(
              height: 480,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  // Left: Live Scrolling Transcript + Silent Composer
                  Expanded(
                    flex: 6,
                    child: _buildTranscriptSection(state, notifier),
                  ),

                  const VerticalDivider(
                    width: 1,
                    color: VeriVoiceColors.outlineVariant,
                  ),

                  // Right: Referenced Context Companion Panel
                  Expanded(
                    flex: 4,
                    child: _buildReferencedContextPanel(state, notifier),
                  ),
                ],
              ),
            )
          else ...[
            // Mobile: Stacked views
            SizedBox(
              height: 340,
              child: _buildTranscriptSection(state, notifier),
            ),
            const Divider(height: 1, color: VeriVoiceColors.outlineVariant),
            SizedBox(
              height: 280,
              child: _buildReferencedContextPanel(state, notifier),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildLiveHeader(VeriVoiceState state, VeriVoiceController notifier) {
    Color statusColor;
    IconData statusIcon;
    String statusTitle;
    String statusSubtitle;

    switch (state.liveSessionStatus) {
      case 'speaking':
        statusColor = const Color(0xFF4F46E5); // Indigo
        statusIcon = Icons.graphic_eq_rounded;
        statusTitle = 'Gemini Live Speaking';
        statusSubtitle = 'Natural audio stream (${state.liveSessionVoice})';
        break;
      case 'thinking':
        statusColor = const Color(0xFF8B5CF6); // Purple
        statusIcon = Icons.psychology_rounded;
        statusTitle = state.liveToolCallingName != null
            ? 'Grounding: ${state.liveToolCallingName}()'
            : 'Analyzing Project Context...';
        statusSubtitle = 'Staff Engineer reasoning over repo, Jira & emails';
        break;
      case 'connecting':
        statusColor = const Color(0xFFD97706); // Amber
        statusIcon = Icons.sync_rounded;
        statusTitle = 'Connecting to Gemini Live...';
        statusSubtitle = 'Establishing bidirectional audio WebSocket';
        break;
      case 'error':
        statusColor = VeriVoiceColors.error;
        statusIcon = Icons.error_outline_rounded;
        statusTitle = 'Live Session Error';
        statusSubtitle = state.liveErrorMessage ?? 'WebSocket disconnected';
        break;
      case 'listening':
        statusColor = state.isLiveMicMuted
            ? VeriVoiceColors.error
            : const Color(0xFF10B981); // Emerald
        statusIcon = state.isLiveMicMuted
            ? Icons.mic_off_rounded
            : Icons.hearing_rounded;
        statusTitle = state.isLiveMicMuted
            ? 'Microphone Muted'
            : 'Live • Listening (Speak Anytime)';
        statusSubtitle = 'Continuous 16kHz audio stream • Instant barge-in ready';
        break;
      case 'ready':
      default:
        statusColor = const Color(0xFFD97706); // Amber
        statusIcon = Icons.sync_rounded;
        statusTitle = 'Connecting to Gemini Live...';
        statusSubtitle = 'Establishing bidirectional audio WebSocket';
        break;
    }

    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 14),
      decoration: BoxDecoration(
        color: statusColor.withValues(alpha: 0.05),
        borderRadius: const BorderRadius.vertical(top: Radius.circular(16)),
      ),
      child: Wrap(
        alignment: WrapAlignment.spaceBetween,
        crossAxisAlignment: WrapCrossAlignment.center,
        spacing: 12,
        runSpacing: 10,
        children: [
          // Live Animated Status Indicator
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              AnimatedBuilder(
                animation: _animCtrl,
                builder: (context, child) {
                  final scale = state.liveSessionStatus == 'speaking' ||
                          state.liveSessionStatus == 'listening'
                      ? 1.0 + (_animCtrl.value * 0.18)
                      : 1.0;
                  return Transform.scale(
                    scale: scale,
                    child: Container(
                      width: 40,
                      height: 40,
                      decoration: BoxDecoration(
                        color: statusColor.withValues(alpha: 0.18),
                        shape: BoxShape.circle,
                        border: Border.all(color: statusColor, width: 2),
                      ),
                      child: Icon(statusIcon, color: statusColor, size: 22),
                    ),
                  );
                },
              ),
              const SizedBox(width: 12),
              Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Text(
                        statusTitle,
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w700,
                          color: statusColor,
                        ),
                      ),
                      if (state.liveSessionStatus == 'listening' && !state.isLiveMicMuted) ...[
                        const SizedBox(width: 8),
                        _buildMicVolumeIndicator(state.liveMicLevel),
                      ],
                      const SizedBox(width: 8),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 6, vertical: 2),
                        decoration: BoxDecoration(
                          color: VeriVoiceColors.surfaceContainer,
                          borderRadius: BorderRadius.circular(4),
                        ),
                        child: Text(
                          state.liveModelName ?? 'gemini-3.8-live',
                          style: monoCodeStyle.copyWith(
                            fontSize: 10,
                            color: VeriVoiceColors.onSurfaceVariant,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ),
                      if (state.liveChunksSent > 0 || state.liveServerMsgsCount > 0) ...[
                        const SizedBox(width: 6),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: VeriVoiceColors.surfaceContainer,
                            borderRadius: BorderRadius.circular(4),
                            border: Border.all(
                                color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.5)),
                          ),
                          child: Text(
                            'Chunks: ${state.liveChunksSent} | Server: ${state.liveServerMsgsCount}',
                            style: monoCodeStyle.copyWith(
                              fontSize: 10,
                              color: VeriVoiceColors.primary,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                      ],
                    ],
                  ),
                  const SizedBox(height: 2),
                  Text(
                    statusSubtitle,
                    style: TextStyle(
                      fontSize: 11,
                      color: VeriVoiceColors.onSurfaceVariant.withValues(alpha: 0.8),
                    ),
                  ),
                ],
              ),
            ],
          ),

          // Action Controls: Voice selector, Mute, Barge-In, End Call
          Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              // Voice selector dropdown
              Container(
                height: 36,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(
                  color: VeriVoiceColors.surfaceLow,
                  borderRadius: BorderRadius.circular(8),
                  border: Border.all(color: VeriVoiceColors.outlineVariant),
                ),
                child: DropdownButtonHideUnderline(
                  child: DropdownButton<String>(
                    value: state.liveSessionVoice,
                    icon: const Icon(Icons.arrow_drop_down, size: 18),
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: VeriVoiceColors.onSurface,
                    ),
                    items: const [
                      DropdownMenuItem(
                        value: 'Aoede',
                        child: Text('Aoede (Warm Colleague)'),
                      ),
                      DropdownMenuItem(
                        value: 'Kore',
                        child: Text('Kore (Staff Lead)'),
                      ),
                    ],
                    onChanged: (newVoice) {
                      if (newVoice != null && newVoice != state.liveSessionVoice) {
                        notifier.setLiveSessionVoice(newVoice);
                        notifier.startAssistedLiveSession(voice: newVoice);
                      }
                    },
                  ),
                ),
              ),
              const SizedBox(width: 8),

              // Mic Mute / Unmute Button
              IconButton.filledTonal(
                tooltip: state.isLiveMicMuted ? 'Unmute Mic' : 'Mute Mic',
                style: IconButton.styleFrom(
                  backgroundColor: state.isLiveMicMuted
                      ? VeriVoiceColors.errorContainer
                      : VeriVoiceColors.surfaceLow,
                  foregroundColor: state.isLiveMicMuted
                      ? VeriVoiceColors.error
                      : VeriVoiceColors.onSurface,
                ),
                onPressed: notifier.toggleLiveMicMute,
                icon: Icon(
                  state.isLiveMicMuted
                      ? Icons.mic_off_rounded
                      : Icons.mic_rounded,
                  size: 18,
                ),
              ),
              const SizedBox(width: 6),

              // Instant Barge-In / Interrupt Button
              IconButton.filledTonal(
                tooltip: 'Interrupt AI (Barge-In)',
                style: IconButton.styleFrom(
                  backgroundColor: VeriVoiceColors.surfaceLow,
                  foregroundColor: VeriVoiceColors.error,
                ),
                onPressed: notifier.interruptLiveSession,
                icon: const Icon(Icons.stop_circle_outlined, size: 20),
              ),
              const SizedBox(width: 8),

              // End Live Call Button
              FilledButton.icon(
                style: FilledButton.styleFrom(
                  backgroundColor: VeriVoiceColors.error,
                  foregroundColor: Colors.white,
                  padding:
                      const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                ),
                onPressed: notifier.stopAssistedLiveSession,
                icon: const Icon(Icons.call_end, size: 16),
                label: const Text(
                  'End Call',
                  style: TextStyle(fontWeight: FontWeight.w600, fontSize: 13),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }

  Widget _buildMicVolumeIndicator(double level) {
    final clamped = level.clamp(0.0, 1.0);
    return Tooltip(
      message: 'Mic Volume: ${(clamped * 100).toInt()}%',
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: List.generate(5, (i) {
          final threshold = (i + 1) * 0.18;
          final active = clamped >= threshold * 0.4;
          final height = 6.0 + (i * 2.5);
          return Container(
            margin: const EdgeInsets.symmetric(horizontal: 1.2),
            width: 3,
            height: height,
            decoration: BoxDecoration(
              color: active
                  ? const Color(0xFF10B981)
                  : VeriVoiceColors.onSurfaceVariant.withValues(alpha: 0.25),
              borderRadius: BorderRadius.circular(2),
            ),
          );
        }),
      ),
    );
  }

  Widget _buildErrorBanner(VeriVoiceState state, VeriVoiceController notifier) {
    final message = state.liveErrorMessage ?? 'Gemini Live encountered an error.';
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 12),
      decoration: BoxDecoration(
        color: VeriVoiceColors.errorContainer.withValues(alpha: 0.85),
      ),
      child: Row(
        children: [
          const Icon(
            Icons.warning_amber_rounded,
            color: VeriVoiceColors.error,
            size: 20,
          ),
          const SizedBox(width: 12),
          Expanded(
            child: SelectableText(
              message,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: VeriVoiceColors.onErrorContainer,
              ),
            ),
          ),
          const SizedBox(width: 8),
          FilledButton.tonalIcon(
            onPressed: () => notifier.startAssistedLiveSession(voice: state.liveSessionVoice),
            icon: const Icon(Icons.refresh_rounded, size: 15),
            label: const Text('Retry', style: TextStyle(fontSize: 12, fontWeight: FontWeight.bold)),
            style: FilledButton.styleFrom(
              backgroundColor: Colors.white,
              foregroundColor: VeriVoiceColors.error,
              padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
              minimumSize: Size.zero,
              tapTargetSize: MaterialTapTargetSize.shrinkWrap,
            ),
          ),
        ],
      ),
    );
  }

  Widget _buildTranscriptSection(
      VeriVoiceState state, VeriVoiceController notifier) {
    return Column(
      children: [
        // Live transcript message list
        Expanded(
          child: state.liveTranscripts.isEmpty
              ? Center(
                  child: Column(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Icon(
                        Icons.record_voice_over_outlined,
                        size: 40,
                        color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.8),
                      ),
                      const SizedBox(height: 10),
                      const Text(
                        'Assisted Gemini Live is active.',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w600,
                          color: VeriVoiceColors.onSurface,
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'Speak aloud to discuss Jira stories, commits, emails, or codebase flow.\nInterruption and barge-in are active in real time.',
                        textAlign: TextAlign.center,
                        style: TextStyle(
                          fontSize: 12,
                          color: VeriVoiceColors.onSurfaceVariant.withValues(alpha: 0.8),
                        ),
                      ),
                    ],
                  ),
                )
              : ListView.builder(
                  controller: _transcriptScrollCtrl,
                  padding: const EdgeInsets.all(16),
                  itemCount: state.liveTranscripts.length,
                  itemBuilder: (context, idx) {
                    final entry = state.liveTranscripts[idx];
                    return _buildTranscriptBubble(entry);
                  },
                ),
        ),

        const Divider(height: 1, color: VeriVoiceColors.outlineVariant),

        // Silent Message Injection Input
        Padding(
          padding: const EdgeInsets.all(10),
          child: Row(
            children: [
              Expanded(
                child: TextField(
                  controller: _silentMsgCtrl,
                  decoration: InputDecoration(
                    isDense: true,
                    contentPadding: const EdgeInsets.symmetric(
                        horizontal: 14, vertical: 10),
                    hintText:
                        'Type a silent question while talking (e.g. "Trace auth token flow")...',
                    hintStyle: const TextStyle(fontSize: 12),
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(20),
                      borderSide: const BorderSide(
                        color: VeriVoiceColors.outlineVariant,
                      ),
                    ),
                  ),
                  onSubmitted: (text) {
                    if (text.trim().isNotEmpty) {
                      notifier.sendLiveTextMessage(text);
                      _silentMsgCtrl.clear();
                    }
                  },
                ),
              ),
              const SizedBox(width: 8),
              IconButton.filled(
                onPressed: () {
                  if (_silentMsgCtrl.text.trim().isNotEmpty) {
                    notifier.sendLiveTextMessage(_silentMsgCtrl.text);
                    _silentMsgCtrl.clear();
                  }
                },
                icon: const Icon(Icons.send_rounded, size: 16),
              ),
            ],
          ),
        ),
      ],
    );
  }

  Widget _buildTranscriptBubble(LiveTranscriptEntry entry) {
    if (entry.role == 'system') {
      return Center(
        child: Container(
          margin: const EdgeInsets.symmetric(vertical: 6),
          padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 4),
          decoration: BoxDecoration(
            color: VeriVoiceColors.surfaceContainer,
            borderRadius: BorderRadius.circular(12),
          ),
          child: Text(
            entry.text,
            style: const TextStyle(
              fontSize: 11,
              fontStyle: FontStyle.italic,
              color: VeriVoiceColors.onSurfaceVariant,
            ),
          ),
        ),
      );
    }

    final isUser = entry.role == 'user';

    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.start,
        mainAxisAlignment:
            isUser ? MainAxisAlignment.end : MainAxisAlignment.start,
        children: [
          if (!isUser) ...[
            CircleAvatar(
              radius: 14,
              backgroundColor: const Color(0xFF4F46E5).withValues(alpha: 0.15),
              child: const Icon(
                Icons.auto_awesome,
                size: 14,
                color: Color(0xFF4F46E5),
              ),
            ),
            const SizedBox(width: 8),
          ],
          Flexible(
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
              decoration: BoxDecoration(
                color: isUser
                    ? VeriVoiceColors.primaryFixed
                    : VeriVoiceColors.surfaceLowest,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: isUser
                      ? VeriVoiceColors.primaryFixed
                      : VeriVoiceColors.outlineVariant.withValues(alpha: 0.6),
                ),
              ),
              child: Column(
                crossAxisAlignment:
                    isUser ? CrossAxisAlignment.end : CrossAxisAlignment.start,
                children: [
                  Text(
                    isUser ? 'You' : 'Gemini Live (Staff Lead)',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      color: isUser
                          ? VeriVoiceColors.onPrimaryFixed
                          : const Color(0xFF4F46E5),
                    ),
                  ),
                  const SizedBox(height: 4),
                  SelectableText(
                    entry.text,
                    style: TextStyle(
                      fontSize: 13,
                      height: 1.35,
                      color: isUser
                          ? VeriVoiceColors.onPrimaryFixed
                          : VeriVoiceColors.onSurface,
                    ),
                  ),
                ],
              ),
            ),
          ),
          if (isUser) ...[
            const SizedBox(width: 8),
            const CircleAvatar(
              radius: 14,
              backgroundColor: VeriVoiceColors.primaryContainer,
              child: Icon(Icons.person, size: 14, color: Colors.white),
            ),
          ],
        ],
      ),
    );
  }

  Widget _buildReferencedContextPanel(
      VeriVoiceState state, VeriVoiceController notifier) {
    return Container(
      color: VeriVoiceColors.surfaceLow.withValues(alpha: 0.5),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          // Header
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
            child: Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  children: [
                    const Icon(
                      Icons.auto_awesome_motion_rounded,
                      size: 16,
                      color: Color(0xFF4F46E5),
                    ),
                    const SizedBox(width: 6),
                    const Text(
                      'Referenced Context',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: VeriVoiceColors.onSurface,
                      ),
                    ),
                    const SizedBox(width: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                          horizontal: 6, vertical: 2),
                      decoration: BoxDecoration(
                        color: const Color(0xFF4F46E5),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        '${state.liveReferencedItems.length}',
                        style: const TextStyle(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: Colors.white,
                        ),
                      ),
                    ),
                  ],
                ),
                if (state.liveReferencedItems.isNotEmpty)
                  TextButton(
                    onPressed: notifier.clearLiveReferencedContext,
                    style: TextButton.styleFrom(
                      padding: const EdgeInsets.symmetric(horizontal: 8),
                      visualDensity: VisualDensity.compact,
                    ),
                    child: const Text('Clear', style: TextStyle(fontSize: 11)),
                  ),
              ],
            ),
          ),

          const Divider(height: 1, color: VeriVoiceColors.outlineVariant),

          // Cards list
          Expanded(
            child: state.liveReferencedItems.isEmpty
                ? Center(
                    child: Padding(
                      padding: const EdgeInsets.all(20),
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Icon(
                            Icons.fact_check_outlined,
                            size: 32,
                            color: VeriVoiceColors.outlineVariant,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'No project items pulled yet',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: VeriVoiceColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'When the agent inspects Jira tickets, GitHub commits, stakeholder emails, or codebase files, clickable cards will appear here in real time.',
                            textAlign: TextAlign.center,
                            style: TextStyle(
                              fontSize: 11,
                              color: VeriVoiceColors.onSurfaceVariant
                                  .withValues(alpha: 0.8),
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                : ListView.separated(
                    padding: const EdgeInsets.all(12),
                    itemCount: state.liveReferencedItems.length,
                    separatorBuilder: (_, _) => const SizedBox(height: 10),
                    itemBuilder: (context, idx) {
                      final item = state.liveReferencedItems[idx];
                      return _buildReferencedItemCard(item, notifier);
                    },
                  ),
          ),
        ],
      ),
    );
  }

  Widget _buildReferencedItemCard(
      LiveReferencedItem item, VeriVoiceController notifier) {
    IconData itemIcon;
    Color iconColor;
    String badgeLabel;

    switch (item.type) {
      case 'jira':
        itemIcon = Icons.task_alt_rounded;
        iconColor = const Color(0xFF0052CC); // Jira Blue
        badgeLabel = 'JIRA STORY';
        break;
      case 'commit':
        itemIcon = Icons.commit_rounded;
        iconColor = const Color(0xFF24292F); // GitHub Dark
        badgeLabel = 'GIT COMMIT';
        break;
      case 'pr':
        itemIcon = Icons.merge_type_rounded;
        iconColor = const Color(0xFF8250DF); // GitHub PR Purple
        badgeLabel = 'PULL REQUEST';
        break;
      case 'email':
        itemIcon = Icons.email_outlined;
        iconColor = const Color(0xFFEA4335); // Gmail Red
        badgeLabel = 'STAKEHOLDER EMAIL';
        break;
      case 'code_file':
        itemIcon = Icons.code_rounded;
        iconColor = const Color(0xFF059669); // Emerald Code
        badgeLabel = 'CODEBASE FILE';
        break;
      case 'repo_tree':
      default:
        itemIcon = Icons.account_tree_outlined;
        iconColor = const Color(0xFF4F46E5);
        badgeLabel = 'REPO STRUCTURE';
        break;
    }

    return Container(
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLowest,
        borderRadius: BorderRadius.circular(12),
        border: Border.all(
          color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.6),
        ),
        boxShadow: [
          BoxShadow(
            color: Colors.black.withValues(alpha: 0.02),
            blurRadius: 6,
            offset: const Offset(0, 2),
          ),
        ],
      ),
      child: Material(
        color: Colors.transparent,
        borderRadius: BorderRadius.circular(12),
        child: InkWell(
          borderRadius: BorderRadius.circular(12),
          onTap: () {
            if (item.type == 'jira' && item.key != null) {
              notifier.openStoryDetail(item.key!);
            }
          },
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                // Top Tag + Timestamp
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        Icon(itemIcon, size: 14, color: iconColor),
                        const SizedBox(width: 5),
                        Text(
                          badgeLabel,
                          style: TextStyle(
                            fontSize: 10,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                            color: iconColor,
                          ),
                        ),
                        if (item.key != null) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                                horizontal: 5, vertical: 1),
                            decoration: BoxDecoration(
                              color: VeriVoiceColors.surfaceContainer,
                              borderRadius: BorderRadius.circular(4),
                            ),
                            child: Text(
                              item.key!,
                              style: monoCodeStyle.copyWith(
                                fontSize: 10,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const Icon(
                      Icons.arrow_outward_rounded,
                      size: 14,
                      color: VeriVoiceColors.outline,
                    ),
                  ],
                ),
                const SizedBox(height: 6),

                // Title
                Text(
                  item.title,
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: VeriVoiceColors.onSurface,
                  ),
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                ),

                // Subtitle / Snippet
                if (item.subtitle != null && item.subtitle!.isNotEmpty) ...[
                  const SizedBox(height: 4),
                  Text(
                    item.subtitle!,
                    style: TextStyle(
                      fontSize: 11,
                      color: VeriVoiceColors.onSurfaceVariant
                          .withValues(alpha: 0.85),
                    ),
                    maxLines: 3,
                    overflow: TextOverflow.ellipsis,
                  ),
                ],
              ],
            ),
          ),
        ),
      ),
    );
  }
}
