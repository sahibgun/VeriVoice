import 'dart:async';
import 'dart:convert';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:web_socket_channel/web_socket_channel.dart';
import '../api/api_client.dart';
import '../api/voice_platform_bridge.dart';
import '../models/models.dart';

final apiClientProvider = Provider<VeriVoiceApiClient>((ref) {
  return VeriVoiceApiClient();
});

final voiceBridgeProvider = Provider<VoicePlatformBridge>((ref) {
  return VoicePlatformBridge();
});

enum AppSection {
  voiceHub,
  tasksAndAudits,
  projectMemory,
  notesAndReports,
  settings,
  adminConsole,
}

class LiveTranscriptEntry {
  final String id;
  final String role; // 'user' | 'model' | 'system'
  final String text;
  final DateTime timestamp;

  const LiveTranscriptEntry({
    required this.id,
    required this.role,
    required this.text,
    required this.timestamp,
  });
}

class LiveReferencedItem {
  final String id;
  final String type; // 'jira' | 'commit' | 'pr' | 'email' | 'code_file' | 'repo_tree'
  final String title;
  final String? subtitle;
  final String? key;
  final String? url;
  final Map<String, dynamic> metadata;
  final DateTime timestamp;

  const LiveReferencedItem({
    required this.id,
    required this.type,
    required this.title,
    this.subtitle,
    this.key,
    this.url,
    this.metadata = const {},
    required this.timestamp,
  });

  factory LiveReferencedItem.fromJson(Map<String, dynamic> json) {
    return LiveReferencedItem(
      id: json['id'] as String? ?? 'ref-${DateTime.now().millisecondsSinceEpoch}',
      type: json['type'] as String? ?? 'generic',
      title: json['title'] as String? ?? '',
      subtitle: json['subtitle'] as String?,
      key: json['key'] as String?,
      url: json['url'] as String?,
      metadata: Map<String, dynamic>.from(json['metadata'] as Map? ?? {}),
      timestamp: DateTime.now(),
    );
  }
}

class VoiceCardEntry {
  final String id;
  final String userPrompt;
  final String intent;
  final String spokenBrief;
  final String cardType;
  final bool privacyMuted;
  final int latencyMs;
  final Map<String, dynamic> payload;
  final DateTime createdAt;
  final String? uiResponse;
  final bool showPrPipeline;
  final List<String> referencedItems;
  final List<Map<String, dynamic>> kbSources;

  const VoiceCardEntry({
    required this.id,
    required this.userPrompt,
    required this.intent,
    required this.spokenBrief,
    required this.cardType,
    required this.privacyMuted,
    required this.latencyMs,
    required this.payload,
    required this.createdAt,
    this.uiResponse,
    this.showPrPipeline = false,
    this.referencedItems = const [],
    this.kbSources = const [],
  });
}

class VeriVoiceState {
  final bool loading;
  final String? errorBanner;
  final bool sessionExpired;
  final List<SsoPersona> personas;
  final UserProfile? user;
  final bool onboardingCompleted;
  final List<ConnectorStatus> connectors;
  final List<SprintInfo> sprints;
  final String activeSprintId;
  final String auditStatusFilter;
  final Map<String, int> auditCounts;
  final List<VerificationAudit> audits;
  final String? selectedStoryKey;
  final AppSection activeSection;
  final List<PendingActionDraft> drafts;
  final int pendingActionsCount;
  final Set<String> inFlightDraftIds;
  final List<VoiceNoteMom> moms;
  final List<GeneratedReportModel> reports;
  final List<MemoryTimelineItem> timeline;
  final MemoryQueryResultModel? memoryResult;
  final List<String> glossaryTerms;
  final Map<String, dynamic>? adminOverview;

  // Voice Hub live session state
  final bool isListening;
  final bool isProcessing;
  final bool isSpeaking;
  final String? liveAcknowledgment;
  final String liveTranscript;
  final String? activePlayingAudioId;
  final List<VoiceCardEntry> voiceCards;

  // Assisted Gemini Live session state
  final bool isLiveSessionActive;
  final String liveSessionStatus; // 'idle', 'connecting', 'ready', 'listening', 'thinking', 'speaking'
  final String liveSessionVoice;
  final String? liveToolCallingName;
  final List<LiveTranscriptEntry> liveTranscripts;
  final List<LiveReferencedItem> liveReferencedItems;
  final bool isLiveMicMuted;
  final String? liveModelName;
  final double liveMicLevel;
  final String? liveErrorMessage;
  final int liveChunksSent;
  final int liveServerMsgsCount;

  const VeriVoiceState({
    this.loading = false,
    this.errorBanner,
    this.sessionExpired = false,
    this.personas = const [],
    this.user,
    this.onboardingCompleted = false,
    this.connectors = const [],
    this.sprints = const [],
    this.activeSprintId = 'sprint-14',
    this.auditStatusFilter = 'all',
    this.auditCounts = const {},
    this.audits = const [],
    this.selectedStoryKey,
    this.activeSection = AppSection.tasksAndAudits,
    this.drafts = const [],
    this.pendingActionsCount = 0,
    this.inFlightDraftIds = const {},
    this.moms = const [],
    this.reports = const [],
    this.timeline = const [],
    this.memoryResult,
    this.glossaryTerms = const [],
    this.adminOverview,
    this.isListening = false,
    this.isProcessing = false,
    this.isSpeaking = false,
    this.liveAcknowledgment,
    this.liveTranscript = '',
    this.activePlayingAudioId,
    this.voiceCards = const [],
    this.isLiveSessionActive = false,
    this.liveSessionStatus = 'idle',
    this.liveSessionVoice = 'Aoede',
    this.liveToolCallingName,
    this.liveTranscripts = const [],
    this.liveReferencedItems = const [],
    this.isLiveMicMuted = false,
    this.liveModelName,
    this.liveMicLevel = 0.0,
    this.liveErrorMessage,
    this.liveChunksSent = 0,
    this.liveServerMsgsCount = 0,
  });

  VeriVoiceState copyWith({
    bool? loading,
    String? errorBanner,
    bool clearError = false,
    bool? sessionExpired,
    List<SsoPersona>? personas,
    UserProfile? user,
    bool clearUser = false,
    bool? onboardingCompleted,
    List<ConnectorStatus>? connectors,
    List<SprintInfo>? sprints,
    String? activeSprintId,
    String? auditStatusFilter,
    Map<String, int>? auditCounts,
    List<VerificationAudit>? audits,
    String? selectedStoryKey,
    bool clearSelectedStory = false,
    AppSection? activeSection,
    List<PendingActionDraft>? drafts,
    int? pendingActionsCount,
    Set<String>? inFlightDraftIds,
    List<VoiceNoteMom>? moms,
    List<GeneratedReportModel>? reports,
    List<MemoryTimelineItem>? timeline,
    MemoryQueryResultModel? memoryResult,
    bool clearMemoryResult = false,
    List<String>? glossaryTerms,
    Map<String, dynamic>? adminOverview,
    bool? isListening,
    bool? isProcessing,
    bool? isSpeaking,
    String? liveAcknowledgment,
    bool clearLiveAck = false,
    String? liveTranscript,
    String? activePlayingAudioId,
    bool clearPlayingAudio = false,
    List<VoiceCardEntry>? voiceCards,
    bool? isLiveSessionActive,
    String? liveSessionStatus,
    String? liveSessionVoice,
    String? liveToolCallingName,
    bool clearLiveToolCalling = false,
    List<LiveTranscriptEntry>? liveTranscripts,
    List<LiveReferencedItem>? liveReferencedItems,
    bool? isLiveMicMuted,
    String? liveModelName,
    double? liveMicLevel,
    String? liveErrorMessage,
    bool clearLiveError = false,
    int? liveChunksSent,
    int? liveServerMsgsCount,
    bool resetLiveCounters = false,
  }) {
    return VeriVoiceState(
      loading: loading ?? this.loading,
      errorBanner: clearError ? null : (errorBanner ?? this.errorBanner),
      sessionExpired: sessionExpired ?? this.sessionExpired,
      personas: personas ?? this.personas,
      user: clearUser ? null : (user ?? this.user),
      onboardingCompleted: onboardingCompleted ?? this.onboardingCompleted,
      connectors: connectors ?? this.connectors,
      sprints: sprints ?? this.sprints,
      activeSprintId: activeSprintId ?? this.activeSprintId,
      auditStatusFilter: auditStatusFilter ?? this.auditStatusFilter,
      auditCounts: auditCounts ?? this.auditCounts,
      audits: audits ?? this.audits,
      selectedStoryKey: clearSelectedStory
          ? null
          : (selectedStoryKey ?? this.selectedStoryKey),
      activeSection: activeSection ?? this.activeSection,
      drafts: drafts ?? this.drafts,
      pendingActionsCount: pendingActionsCount ?? this.pendingActionsCount,
      inFlightDraftIds: inFlightDraftIds ?? this.inFlightDraftIds,
      moms: moms ?? this.moms,
      reports: reports ?? this.reports,
      timeline: timeline ?? this.timeline,
      memoryResult:
          clearMemoryResult ? null : (memoryResult ?? this.memoryResult),
      glossaryTerms: glossaryTerms ?? this.glossaryTerms,
      adminOverview: adminOverview ?? this.adminOverview,
      isListening: isListening ?? this.isListening,
      isProcessing: isProcessing ?? this.isProcessing,
      isSpeaking: isSpeaking ?? this.isSpeaking,
      liveAcknowledgment: clearLiveAck
          ? null
          : (liveAcknowledgment ?? this.liveAcknowledgment),
      liveTranscript: liveTranscript ?? this.liveTranscript,
      activePlayingAudioId: clearPlayingAudio
          ? null
          : (activePlayingAudioId ?? this.activePlayingAudioId),
      voiceCards: voiceCards ?? this.voiceCards,
      isLiveSessionActive: isLiveSessionActive ?? this.isLiveSessionActive,
      liveSessionStatus: liveSessionStatus ?? this.liveSessionStatus,
      liveSessionVoice: liveSessionVoice ?? this.liveSessionVoice,
      liveToolCallingName: clearLiveToolCalling ? null : (liveToolCallingName ?? this.liveToolCallingName),
      liveTranscripts: liveTranscripts ?? this.liveTranscripts,
      liveReferencedItems: liveReferencedItems ?? this.liveReferencedItems,
      isLiveMicMuted: isLiveMicMuted ?? this.isLiveMicMuted,
      liveModelName: liveModelName ?? this.liveModelName,
      liveMicLevel: liveMicLevel ?? this.liveMicLevel,
      liveErrorMessage: clearLiveError ? null : (liveErrorMessage ?? this.liveErrorMessage),
      liveChunksSent: resetLiveCounters ? 0 : (liveChunksSent ?? this.liveChunksSent),
      liveServerMsgsCount: resetLiveCounters ? 0 : (liveServerMsgsCount ?? this.liveServerMsgsCount),
    );
  }
}

class VeriVoiceController extends Notifier<VeriVoiceState> {
  WebSocketChannel? _wsChannel;
  StreamSubscription? _wsSub;
  WebSocketChannel? _liveWsChannel;
  StreamSubscription? _liveWsSub;
  bool _isLiveSetupComplete = false;
  String _pendingVoicePrompt = '';

  VeriVoiceApiClient get _api => ref.read(apiClientProvider);
  VoicePlatformBridge get _voice => ref.read(voiceBridgeProvider);

  @override
  VeriVoiceState build() {
    ref.onDispose(() {
      _wsSub?.cancel();
      _wsChannel?.sink.close();
      _liveWsSub?.cancel();
      _liveWsChannel?.sink.close();
      _voice.stopLiveAudioStream();
      _voice.interruptLivePlayback();
    });
    Future.microtask(loadPersonas);
    return const VeriVoiceState();
  }

  Future<void> loadPersonas() async {
    try {
      final res = await _api.get('/api/auth/personas');
      final list = ((res['personas'] as List?) ?? [])
          .map((e) => SsoPersona.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(personas: list, clearError: true);
    } catch (e) {
      state = state.copyWith(
        errorBanner:
            'Backend server unreachable (${_api.baseUrl}). Start backend to connect live.',
      );
    }
  }

  Future<bool> signInWithSso({String? userId, String? email}) async {
    state = state.copyWith(loading: true, clearError: true, sessionExpired: false);
    try {
      final res = await _api.post('/api/auth/sso-login', {
        'user_id': ?userId,
        'email': ?email,
      });
      _api.token = res['token'] as String;
      final user = UserProfile.fromJson(res['user'] as Map<String, dynamic>);
      final connectors = ((res['connectors'] as List?) ?? [])
          .map((e) => ConnectorStatus.fromJson(e as Map<String, dynamic>))
          .toList();

      state = state.copyWith(
        loading: false,
        user: user,
        connectors: connectors,
        onboardingCompleted: false,
        activeSection: user.role == 'Admin'
            ? AppSection.adminConsole
            : AppSection.tasksAndAudits,
      );
      _connectVoiceSocket();
      await refreshWorkspaceData();

      // Startup Jira Auto-Sync check: if Jira connector is connected, trigger background sync
      final jiraConn = connectors.where((c) => c.id == 'jira').firstOrNull;
      if (jiraConn != null && (jiraConn.status == 'Connected' || jiraConn.status == 'Synced')) {
        syncJiraProject().ignore();
      }

      return true;
    } on ApiException catch (e) {
      state = state.copyWith(loading: false, errorBanner: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(loading: false, errorBanner: e.toString());
      return false;
    }
  }

  Future<bool> signUp({
    required String email,
    String? name,
    String? role,
    String? title,
  }) async {
    state = state.copyWith(loading: true, clearError: true, sessionExpired: false);
    try {
      final res = await _api.post('/api/auth/signup', {
        'email': email,
        'name': ?name,
        'role': ?role,
        'title': ?title,
      });
      _api.token = res['token'] as String;
      final user = UserProfile.fromJson(res['user'] as Map<String, dynamic>);
      final connectors = ((res['connectors'] as List?) ?? [])
          .map((e) => ConnectorStatus.fromJson(e as Map<String, dynamic>))
          .toList();

      state = state.copyWith(
        loading: false,
        user: user,
        connectors: connectors,
        onboardingCompleted: false,
        activeSection: user.role == 'Admin'
            ? AppSection.adminConsole
            : AppSection.tasksAndAudits,
      );
      _connectVoiceSocket();
      await refreshWorkspaceData();

      // Startup Jira Auto-Sync check: if Jira connector is connected, trigger background sync
      final jiraConn = connectors.where((c) => c.id == 'jira').firstOrNull;
      if (jiraConn != null && (jiraConn.status == 'Connected' || jiraConn.status == 'Synced')) {
        syncJiraProject().ignore();
      }

      return true;
    } on ApiException catch (e) {
      state = state.copyWith(loading: false, errorBanner: e.message);
      return false;
    } catch (e) {
      state = state.copyWith(loading: false, errorBanner: e.toString());
      return false;
    }
  }

  void completeOnboarding() {
    state = state.copyWith(onboardingCompleted: true);
  }

  Future<void> signOut() async {
    try {
      await _api.post('/api/auth/logout');
    } catch (_) {}
    _wsSub?.cancel();
    _wsChannel?.sink.close();
    _api.token = null;
    state = VeriVoiceState(personas: state.personas);
  }

  void navigateTo(AppSection section, {String? storyKey}) {
    state = state.copyWith(
      activeSection: section,
      selectedStoryKey: storyKey,
      clearSelectedStory: storyKey == null,
    );
    if (section == AppSection.adminConsole && state.user?.role == 'Admin') {
      loadAdminOverview();
    }
  }

  void openStoryDetail(String issueKey) {
    state = state.copyWith(
      activeSection: AppSection.tasksAndAudits,
      selectedStoryKey: issueKey,
    );
  }

  void closeStoryDetail() {
    state = state.copyWith(clearSelectedStory: true);
  }

  Future<void> refreshWorkspaceData() async {
    if (state.user == null) return;
    try {
      // First fetch sprints to know the current active sprint ID if changed
      final sprintsRes = await _api.get('/api/sprints');
      final sprints = ((sprintsRes['sprints'] as List?) ?? [])
          .map((e) => SprintInfo.fromJson(e as Map<String, dynamic>))
          .toList();

      // Resolve effective sprintId: if current activeSprintId is missing or default sprint-14 and we have sprints, use first
      String effectiveSprintId = state.activeSprintId;
      if (sprints.isNotEmpty) {
        final matches = sprints.any((s) => s.sprintId == effectiveSprintId);
        if (!matches) {
          effectiveSprintId = sprints.first.sprintId;
        }
      }

      final results = await Future.wait([
        _api.get('/api/sprints/$effectiveSprintId/audits'),
        _api.get('/api/actions'),
        _api.get('/api/notes/moms'),
        _api.get('/api/reports'),
        _api.get('/api/memory/timeline'),
        _api.get('/api/settings/glossary'),
      ]);

      final auditsRes = results[0];
      final audits = ((auditsRes['audits'] as List?) ?? [])
          .map((e) => VerificationAudit.fromJson(e as Map<String, dynamic>))
          .toList();
      final countsRaw = (auditsRes['counts'] as Map<String, dynamic>?) ?? {};
      final counts = countsRaw.map((k, v) => MapEntry(k, (v as num).toInt()));

      final actionsRes = results[1];
      final drafts = ((actionsRes['drafts'] as List?) ?? [])
          .map((e) => PendingActionDraft.fromJson(e as Map<String, dynamic>))
          .toList();
      final pendingCount = actionsRes['pending_count'] as int? ?? 0;

      final moms = ((results[2]['moms'] as List?) ?? [])
          .map((e) => VoiceNoteMom.fromJson(e as Map<String, dynamic>))
          .toList();
      final reports = ((results[3]['reports'] as List?) ?? [])
          .map((e) => GeneratedReportModel.fromJson(e as Map<String, dynamic>))
          .toList();
      final timeline = ((results[4]['items'] as List?) ?? [])
          .map((e) => MemoryTimelineItem.fromJson(e as Map<String, dynamic>))
          .toList();
      final glossaryMap =
          results[5]['glossary'] as Map<String, dynamic>? ?? {};
      final terms = List<String>.from(glossaryMap['terms'] ?? []);

      state = state.copyWith(
        sprints: sprints,
        activeSprintId: effectiveSprintId,
        audits: audits,
        auditCounts: counts,
        drafts: drafts,
        pendingActionsCount: pendingCount,
        moms: moms,
        reports: reports,
        timeline: timeline,
        glossaryTerms: terms,
      );
    } on ApiException catch (e) {
      if (e.statusCode == 401) {
        state = state.copyWith(sessionExpired: true, errorBanner: e.message);
      } else {
        state = state.copyWith(errorBanner: e.message);
      }
    }
  }

  Future<void> selectSprint(String sprintId) async {
    state = state.copyWith(activeSprintId: sprintId);
    await refreshWorkspaceData();
  }

  void setAuditFilter(String filter) {
    state = state.copyWith(auditStatusFilter: filter);
  }

  Future<Map<String, dynamic>> runAudit(
    String issueKey, {
    int? prNumber,
  }) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/audits/run', {
        'issue_key': issueKey,
        'pr_number': ?prNumber,
      });
      await refreshWorkspaceData();
      state = state.copyWith(isProcessing: false);
      return res;
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return {'status': 'error', 'message': e.message};
    }
  }

  Future<void> submitFeedback(
    String issueKey,
    String rating, {
    String? reasonTag,
  }) async {
    try {
      await _api.post('/api/audits/$issueKey/feedback', {
        'rating': rating,
        'reason_tag': ?reasonTag,
      });
      await refreshWorkspaceData();
    } catch (e) {
      state = state.copyWith(errorBanner: e.toString());
    }
  }

  Future<List<Map<String, dynamic>>> searchUnlinkedPrs(String query) async {
    final res = await _api.get('/api/prs/search?q=${Uri.encodeComponent(query)}');
    return List<Map<String, dynamic>>.from(res['prs'] ?? []);
  }

  // --- Voice & Live WebSocket + Barge-In ---

  void _connectVoiceSocket() {
    _wsSub?.cancel();
    _wsChannel?.sink.close();
    try {
      _wsChannel = _api.connectVoiceSocket();
      _wsSub = _wsChannel!.stream.listen(
        (raw) {
          final msg = jsonDecode(raw as String) as Map<String, dynamic>;
          final type = msg['type'] as String?;
          if (type == 'ack') {
            state = state.copyWith(
              liveAcknowledgment: msg['acknowledgment'] as String?,
              isProcessing: true,
            );
          } else if (type == 'result') {
            _handleVoiceResult(
              _pendingVoicePrompt.isNotEmpty
                  ? _pendingVoicePrompt
                  : (msg['intent'] as String? ?? 'Voice Query'),
              msg,
            );
          } else if (type == 'interrupted') {
            state = state.copyWith(
              isProcessing: false,
              isSpeaking: false,
              clearLiveAck: true,
            );
          } else if (type == 'session_revoked') {
            state = state.copyWith(
              sessionExpired: true,
              errorBanner: msg['message'] as String?,
            );
          }
        },
        onError: (_) {},
      );
    } catch (_) {}
  }

  Future<void> startPushToTalk() async {
    // Barge-in: if currently speaking, interrupt playback immediately
    if (state.isSpeaking) {
      await interruptVoice();
    }

    state = state.copyWith(
      isListening: true,
      liveTranscript: '',
      clearError: true,
    );

    final ok = await _voice.startListening(
      onListeningStarted: () {
        state = state.copyWith(isListening: true);
      },
      onTranscript: (liveText, isFinal) {
        state = state.copyWith(liveTranscript: liveText);
      },
      onFinalTranscript: (finalText) {
        // Automatically submit final speech transcript to Grounded Knowledge Base
        state = state.copyWith(isListening: false);
        if (finalText.trim().isNotEmpty) {
          submitVoiceOrTextQuery(finalText.trim(), inputMode: 'voice');
        }
      },
      onError: (errMsg) {
        state = state.copyWith(
          isListening: false,
          errorBanner: errMsg,
        );
      },
      onListeningEnded: () {
        state = state.copyWith(isListening: false);
      },
    );

    if (!ok && state.isListening) {
      state = state.copyWith(isListening: false);
    }
  }

  Future<void> stopPushToTalkAndExecute({String? manualFallbackText}) async {
    await _voice.stopListening();
    final text = (manualFallbackText ?? state.liveTranscript).trim();
    state = state.copyWith(isListening: false);
    if (text.isNotEmpty) {
      await submitVoiceOrTextQuery(text, inputMode: 'voice');
    }
  }

  Future<void> interruptVoice() async {
    await _voice.stopSpeaking();
    try {
      _wsChannel?.sink.add(jsonEncode({'type': 'interrupt'}));
    } catch (_) {}
    state = state.copyWith(
      isSpeaking: false,
      isProcessing: false,
      clearPlayingAudio: true,
      clearLiveAck: true,
    );
  }

  Future<void> submitVoiceOrTextQuery(
    String query, {
    String inputMode = 'text',
  }) async {
    if (query.trim().isEmpty) return;
    _pendingVoicePrompt = query.trim();
    state = state.copyWith(
      isProcessing: true,
      liveAcknowledgment: 'Analyzing across Jira, GitHub & Email...',
      clearError: true,
    );

    final headsetConnected = state.user?.audioPrefs.headsetConnected ?? true;

    try {
      // Use REST fallback when WS not ready or for immediate deterministic response
      final res = await _api.post('/api/voice/query', {
        'query': query.trim(),
        'input_mode': inputMode,
        'headset_connected': headsetConnected,
      });
      _handleVoiceResult(query.trim(), res);
      await refreshWorkspaceData();
    } on ApiException catch (e) {
      state = state.copyWith(
        isProcessing: false,
        clearLiveAck: true,
        errorBanner: e.message,
      );
    }
  }

  void _handleVoiceResult(String prompt, Map<String, dynamic> msg) {
    final brief = msg['spoken_brief'] as String? ?? '';
    final privacyMuted = msg['privacy_muted'] as bool? ?? false;
    final uiResp = msg['ui_response'] as String? ??
        (msg['payload'] is Map ? (msg['payload']['ui_response'] as String?) : null);
    final showPr = msg['show_pr_pipeline'] as bool? ??
        (msg['payload'] is Map ? (msg['payload']['show_pr_pipeline'] as bool?) : null) ??
        (msg['card_type'] == 'verification');
    final refItems = List<String>.from(
      (msg['referenced_items'] as List?) ??
          (msg['payload'] is Map ? (msg['payload']['referenced_items'] as List?) : null) ??
          [],
    );
    final kbSrcs = List<Map<String, dynamic>>.from(
      (msg['kb_sources'] as List?) ??
          (msg['payload'] is Map ? (msg['payload']['kb_sources'] as List?) : null) ??
          [],
    );

    final entry = VoiceCardEntry(
      id: 'vc-${DateTime.now().millisecondsSinceEpoch}',
      userPrompt: prompt,
      intent: msg['intent'] as String? ?? 'memory_recall',
      spokenBrief: brief,
      cardType: msg['card_type'] as String? ?? 'memory',
      privacyMuted: privacyMuted,
      latencyMs: (msg['latency_ms'] as num?)?.toInt() ?? 120,
      payload: Map<String, dynamic>.from((msg['payload'] as Map?) ?? {}),
      createdAt: DateTime.now(),
      uiResponse: uiResp,
      showPrPipeline: showPr,
      referencedItems: refItems,
      kbSources: kbSrcs,
    );

    state = state.copyWith(
      isProcessing: false,
      clearLiveAck: true,
      voiceCards: [entry, ...state.voiceCards],
    );

    // Eyes-Free + Headset-Aware Privacy Routing (US-005)
    if (!privacyMuted && brief.isNotEmpty) {
      playAudioBrief(entry.id, brief);
    }
  }

  void unlockAudioGesture() {
    _voice.unlockAudioContext();
  }

  Future<void> playAudioBrief(String id, String text) async {
    if (state.activePlayingAudioId == id && state.isSpeaking) {
      await _voice.stopSpeaking();
      state = state.copyWith(isSpeaking: false, clearPlayingAudio: true);
      return;
    }
    state = state.copyWith(isSpeaking: true, activePlayingAudioId: id);
    final success = await _voice.speak(
      text,
      onDone: () {
        state = state.copyWith(isSpeaking: false, clearPlayingAudio: true);
      },
    );
    if (!success && state.isSpeaking) {
      state = state.copyWith(isSpeaking: false, clearPlayingAudio: true);
    }
  }

  // ==================== ASSISTED GEMINI LIVE CONVERSATIONAL MODE ====================

  Future<void> startAssistedLiveSession({String? voice}) async {
    // Guard against duplicate session starts if already connecting
    if (state.isLiveSessionActive && state.liveSessionStatus == 'connecting' && _liveWsChannel != null) {
      return;
    }

    // 1. Immediately unlock browser AudioContext within user gesture
    _voice.unlockAudioContext();

    // 2. Stop any active push-to-talk speech or TTS
    await interruptVoice();

    final chosenVoice = voice ?? state.liveSessionVoice;
    _isLiveSetupComplete = false;

    state = state.copyWith(
      isLiveSessionActive: true,
      liveSessionStatus: 'connecting',
      liveSessionVoice: chosenVoice,
      liveMicLevel: 0.0,
      resetLiveCounters: true,
      clearLiveError: true,
      clearError: true,
      liveTranscripts: [
        LiveTranscriptEntry(
          id: 'sys-${DateTime.now().millisecondsSinceEpoch}',
          role: 'system',
          text: 'Connecting to Gemini Live ($chosenVoice)...',
          timestamp: DateTime.now(),
        ),
      ],
    );

    // 3. Connect Live WebSocket
    _liveWsSub?.cancel();
    _liveWsChannel?.sink.close();

    try {
      _liveWsChannel = _api.connectLiveSocket(voice: chosenVoice);

      // Listen for speaker playback state changes
      _voice.setLiveSpeakingListener((isSpeaking) {
        if (state.isLiveSessionActive) {
          if (!isSpeaking && state.liveSessionStatus == 'speaking') {
            state = state.copyWith(liveSessionStatus: 'listening');
          }
        }
      });

      _liveWsSub = _liveWsChannel!.stream.listen(
        (raw) {
          try {
            final msg = jsonDecode(raw as String) as Map<String, dynamic>;
            final type = msg['type'] as String?;
            final nextServerCount = state.liveServerMsgsCount + 1;

            if (type == 'connected') {
              final modelName = msg['model'] as String? ?? 'gemini-3.8-live';
              state = state.copyWith(
                liveSessionStatus: 'connecting',
                liveModelName: modelName,
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'setup_complete' || (type == 'ready' && !_isLiveSetupComplete)) {
              if (_isLiveSetupComplete) return;
              _isLiveSetupComplete = true;
              final modelName = (msg['model'] as String?) ?? state.liveModelName ?? 'gemini-3.8-live';
              final voiceName = (msg['voice'] as String?) ?? state.liveSessionVoice;
              final list = List<LiveTranscriptEntry>.from(state.liveTranscripts);
              list.add(LiveTranscriptEntry(
                id: 'sys-${DateTime.now().millisecondsSinceEpoch}',
                role: 'system',
                text: 'Gemini Live connected ($modelName, $voiceName). Speak anytime!',
                timestamp: DateTime.now(),
              ));
              state = state.copyWith(
                liveSessionStatus: 'listening',
                liveModelName: modelName,
                liveTranscripts: list,
                clearLiveError: true,
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'upstream_closed') {
              final code = msg['code'];
              final reason = msg['reason'] as String? ?? '';
              _isLiveSetupComplete = false;
              state = state.copyWith(
                liveSessionStatus: 'error',
                liveErrorMessage: 'Gemini Live closed (Code: $code${reason.isNotEmpty ? ': $reason' : ''})',
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'upstream_error') {
              final errorMsg = msg['message'] as String? ?? 'Upstream error';
              _isLiveSetupComplete = false;
              state = state.copyWith(
                liveSessionStatus: 'error',
                liveErrorMessage: 'Gemini Live error: $errorMsg',
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'error') {
              final errorMsg = msg['message'] as String? ?? 'Live error';
              _isLiveSetupComplete = false;
              state = state.copyWith(
                liveSessionStatus: 'error',
                liveErrorMessage: errorMsg,
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'audio') {
              final data = msg['data'] as String?;
              if (data != null && data.isNotEmpty) {
                _voice.playLivePcmChunk(data);
                state = state.copyWith(
                  liveSessionStatus: 'speaking',
                  liveServerMsgsCount: nextServerCount,
                );
              }
            } else if (type == 'model_transcript') {
              final text = (msg['text'] as String? ?? '').trim();
              if (text.isNotEmpty) {
                final list = List<LiveTranscriptEntry>.from(state.liveTranscripts);
                // If last item is model turn, append or update
                if (list.isNotEmpty && list.last.role == 'model') {
                  final last = list.removeLast();
                  list.add(LiveTranscriptEntry(
                    id: last.id,
                    role: 'model',
                    text: '${last.text} $text'.trim(),
                    timestamp: DateTime.now(),
                  ));
                } else {
                  list.add(LiveTranscriptEntry(
                    id: 'mod-${DateTime.now().millisecondsSinceEpoch}',
                    role: 'model',
                    text: text,
                    timestamp: DateTime.now(),
                  ));
                }
                state = state.copyWith(
                  liveTranscripts: list,
                  liveServerMsgsCount: nextServerCount,
                );
              }
            } else if (type == 'user_transcript_confirmed') {
              final text = (msg['text'] as String? ?? '').trim();
              if (text.isNotEmpty) {
                final list = List<LiveTranscriptEntry>.from(state.liveTranscripts);
                if (list.isNotEmpty && list.last.role == 'user') {
                  final last = list.removeLast();
                  list.add(LiveTranscriptEntry(
                    id: last.id,
                    role: 'user',
                    text: '${last.text} $text'.trim(),
                    timestamp: DateTime.now(),
                  ));
                } else {
                  list.add(LiveTranscriptEntry(
                    id: 'usr-${DateTime.now().millisecondsSinceEpoch}',
                    role: 'user',
                    text: text,
                    timestamp: DateTime.now(),
                  ));
                }
                state = state.copyWith(
                  liveTranscripts: list,
                  liveServerMsgsCount: nextServerCount,
                );
              }
            } else if (type == 'tool_calling') {
              final tool = msg['tool'] as String?;
              state = state.copyWith(
                liveSessionStatus: 'thinking',
                liveToolCallingName: tool,
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'context_referenced') {
              final itemJson = msg['item'] as Map<String, dynamic>?;
              if (itemJson != null) {
                final item = LiveReferencedItem.fromJson(itemJson);
                final existing = state.liveReferencedItems;
                final alreadyExists = existing.any((e) =>
                    (e.key != null && e.key == item.key) ||
                    (e.title.isNotEmpty && e.title == item.title));
                if (!alreadyExists) {
                  state = state.copyWith(
                    liveReferencedItems: [item, ...existing],
                    liveServerMsgsCount: nextServerCount,
                  );
                }
              }
            } else if (type == 'interrupted') {
              _voice.interruptLivePlayback();
              state = state.copyWith(
                liveSessionStatus: 'listening',
                clearLiveToolCalling: true,
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'turn_complete') {
              state = state.copyWith(
                liveSessionStatus: 'listening',
                clearLiveToolCalling: true,
                liveServerMsgsCount: nextServerCount,
              );
            } else if (type == 'session_revoked') {
              stopAssistedLiveSession();
              state = state.copyWith(
                sessionExpired: true,
                errorBanner: msg['message'] as String? ?? 'SSO Session Revoked',
                liveServerMsgsCount: nextServerCount,
              );
            }
          } catch (_) {}
        },
        onError: (err) {
          _isLiveSetupComplete = false;
          state = state.copyWith(
            liveErrorMessage: 'Live session connection error: $err',
            liveSessionStatus: 'error',
          );
        },
        onDone: () {
          _isLiveSetupComplete = false;
          final code = _liveWsChannel?.closeCode;
          final reason = _liveWsChannel?.closeReason;
          if (state.isLiveSessionActive && state.liveSessionStatus != 'idle') {
            if (code != null && code != 1000 && code != 1005) {
              state = state.copyWith(
                liveSessionStatus: 'error',
                liveErrorMessage:
                    'Connection closed (Code: $code${reason != null && reason.isNotEmpty ? ': $reason' : ''})',
              );
            } else if (state.liveSessionStatus == 'connecting') {
              state = state.copyWith(
                liveSessionStatus: 'error',
                liveErrorMessage:
                    'Connection closed during handshake (Code: ${code ?? 'unknown'})',
              );
            } else {
              stopAssistedLiveSession();
            }
          }
        },
      );

      // 4. Start 16kHz continuous PCM microphone streaming
      await _voice.startLiveAudioStream(
        onAudioChunk: (base64Chunk) {
          if (!_isLiveSetupComplete || !state.isLiveSessionActive || state.isLiveMicMuted) return;
          try {
            _liveWsChannel?.sink.add(jsonEncode({
              'type': 'audio_chunk',
              'data': base64Chunk,
            }));
            state = state.copyWith(liveChunksSent: state.liveChunksSent + 1);
          } catch (_) {}
        },
        onVolumeLevel: (level) {
          if (state.isLiveSessionActive) {
            state = state.copyWith(liveMicLevel: level);
          }
        },
        onError: (err) {
          state = state.copyWith(
            liveErrorMessage: 'Microphone stream error: $err',
            liveSessionStatus: 'error',
          );
        },
      );
    } catch (e) {
      _isLiveSetupComplete = false;
      state = state.copyWith(
        liveErrorMessage: 'Failed to start Live session: $e',
        liveSessionStatus: 'error',
      );
    }
  }

  Future<void> stopAssistedLiveSession() async {
    _isLiveSetupComplete = false;
    try {
      _liveWsChannel?.sink.add(jsonEncode({'type': 'audio_stream_end'}));
    } catch (_) {}
    await _voice.stopLiveAudioStream();
    _voice.interruptLivePlayback();
    _liveWsSub?.cancel();
    _liveWsSub = null;
    try {
      _liveWsChannel?.sink.close();
    } catch (_) {}
    _liveWsChannel = null;

    state = state.copyWith(
      isLiveSessionActive: false,
      liveSessionStatus: 'idle',
      liveMicLevel: 0.0,
      clearLiveToolCalling: true,
    );
  }

  void toggleLiveMicMute() {
    final newMute = !state.isLiveMicMuted;
    state = state.copyWith(isLiveMicMuted: newMute);
    if (newMute) {
      try {
        _liveWsChannel?.sink.add(jsonEncode({'type': 'audio_stream_end'}));
      } catch (_) {}
    }
  }

  void setLiveSessionVoice(String voice) {
    state = state.copyWith(liveSessionVoice: voice);
  }

  void interruptLiveSession() {
    _voice.interruptLivePlayback();
    try {
      _liveWsChannel?.sink.add(jsonEncode({'type': 'interrupt'}));
    } catch (_) {}
    state = state.copyWith(
      liveSessionStatus: 'listening',
      clearLiveToolCalling: true,
    );
  }

  void sendLiveTextMessage(String text) {
    if (text.trim().isEmpty) return;
    try {
      _liveWsChannel?.sink.add(jsonEncode({
        'type': 'text_query',
        'text': text.trim(),
      }));
      final list = List<LiveTranscriptEntry>.from(state.liveTranscripts);
      list.add(LiveTranscriptEntry(
        id: 'usr-${DateTime.now().millisecondsSinceEpoch}',
        role: 'user',
        text: text.trim(),
        timestamp: DateTime.now(),
      ));
      state = state.copyWith(
        liveTranscripts: list,
        liveSessionStatus: 'thinking',
      );
    } catch (_) {}
  }

  void clearLiveReferencedContext() {
    state = state.copyWith(liveReferencedItems: const []);
  }

  // --- Human-in-the-Loop Actions (US-007, US-008) ---

  Future<String?> approveDraft(
    PendingActionDraft draft, {
    bool simulateRateLimit = false,
  }) async {
    if (state.inFlightDraftIds.contains(draft.draftId)) return null;
    state = state.copyWith(
      inFlightDraftIds: {...state.inFlightDraftIds, draft.draftId},
      clearError: true,
    );
    try {
      final res = await _api.post('/api/actions/${draft.draftId}/approve', {
        'idempotency_key': draft.idempotencyKey,
        'simulate_rate_limit': simulateRateLimit,
      });
      await refreshWorkspaceData();
      return res['message'] as String? ?? 'Executed.';
    } on ApiException catch (e) {
      state = state.copyWith(errorBanner: e.message);
      await refreshWorkspaceData();
      return null;
    } finally {
      final nextSet = {...state.inFlightDraftIds}..remove(draft.draftId);
      state = state.copyWith(inFlightDraftIds: nextSet);
    }
  }

  Future<bool> updateDraft(
    String draftId,
    Map<String, dynamic> payloadPatch,
  ) async {
    try {
      await _api.put('/api/actions/$draftId', payloadPatch);
      await refreshWorkspaceData();
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(errorBanner: e.message);
      return false;
    }
  }

  Future<bool> discardDraft(String draftId) async {
    try {
      await _api.post('/api/actions/$draftId/discard');
      await refreshWorkspaceData();
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(errorBanner: e.message);
      return false;
    }
  }

  Future<void> undoDiscard(String draftId) async {
    try {
      await _api.post('/api/actions/$draftId/undo');
      await refreshWorkspaceData();
    } catch (_) {}
  }

  // --- Dictation / MOMs / Memory / Reports ---

  Future<bool> dictateVoiceNote(
    String transcript, {
    String visibility = 'Team',
  }) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      await _api.post('/api/notes/dictate', {
        'transcript': transcript,
        'project_key': 'PROJ',
        'visibility': visibility,
      });
      await refreshWorkspaceData();
      state = state.copyWith(isProcessing: false);
      return true;
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return false;
    }
  }

  Future<void> queryMemory(
    String question, {
    String sourceFilter = 'all',
  }) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/memory/query', {
        'question': question,
        'source_filter': sourceFilter,
      });
      state = state.copyWith(
        isProcessing: false,
        memoryResult: MemoryQueryResultModel.fromJson(res),
      );
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
    }
  }

  Future<void> filterTimeline({String source = 'all', String q = ''}) async {
    try {
      final res = await _api.get(
        '/api/memory/timeline?source=$source&q=${Uri.encodeComponent(q)}',
      );
      final items = ((res['items'] as List?) ?? [])
          .map((e) => MemoryTimelineItem.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(timeline: items);
    } catch (_) {}
  }

  Future<GeneratedReportModel?> generateReport(String audienceType) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/reports/generate', {
        'sprint_id': state.activeSprintId,
        'audience_type': audienceType,
        'project_key': 'PROJ',
      });
      final report =
          GeneratedReportModel.fromJson(res['report'] as Map<String, dynamic>);
      await refreshWorkspaceData();
      state = state.copyWith(isProcessing: false);
      return report;
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return null;
    }
  }

  Future<void> updateReportMarkdown(String reportId, String markdown) async {
    try {
      await _api.put('/api/reports/$reportId', {'markdown_content': markdown});
      await refreshWorkspaceData();
    } catch (_) {}
  }

  // --- Settings & Admin ---

  Future<void> updateAudioPrefs(AudioPrefs prefs) async {
    if (state.user == null) return;
    try {
      await _api.put('/api/settings/audio-prefs', prefs.toJson());
      final u = state.user!;
      state = state.copyWith(
        user: UserProfile(
          userId: u.userId,
          workspaceId: u.workspaceId,
          name: u.name,
          title: u.title,
          email: u.email,
          role: u.role,
          allowedProjects: u.allowedProjects,
          allowedRepos: u.allowedRepos,
          audioPrefs: prefs,
        ),
      );
    } catch (_) {}
  }

  Future<void> updateGlossary(List<String> terms) async {
    try {
      final res = await _api.put('/api/settings/glossary', {'terms': terms});
      final map = res['glossary'] as Map<String, dynamic>;
      state = state.copyWith(glossaryTerms: List<String>.from(map['terms'] ?? []));
    } on ApiException catch (e) {
      state = state.copyWith(errorBanner: e.message);
    }
  }

  Future<void> loadAdminOverview() async {
    try {
      final res = await _api.get('/api/admin/overview');
      final connectors = ((res['connectors'] as List?) ?? [])
          .map((e) => ConnectorStatus.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(adminOverview: res, connectors: connectors);
    } on ApiException catch (e) {
      state = state.copyWith(errorBanner: e.message);
    }
  }

  Future<void> fetchConnectors() async {
    try {
      final res = await _api.get('/api/connectors');
      final connectors = ((res['connectors'] as List?) ?? [])
          .map((e) => ConnectorStatus.fromJson(e as Map<String, dynamic>))
          .toList();
      state = state.copyWith(connectors: connectors);
    } catch (_) {}
  }

  Future<Map<String, dynamic>> testJiraConnection({
    String? host,
    String? email,
    String? apiToken,
  }) async {
    try {
      final res = await _api.post('/api/connectors/jira/test', {
        if (host != null) 'host': host,
        if (email != null) 'email': email,
        if (apiToken != null) 'apiToken': apiToken,
      });
      return res;
    } on ApiException catch (e) {
      return {'ok': false, 'message': e.message};
    } catch (e) {
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> configureJira({
    required String host,
    required String email,
    required String apiToken,
    String? projectKey,
  }) async {
    try {
      final res = await _api.post('/api/connectors/jira/configure', {
        'host': host,
        'email': email,
        'apiToken': apiToken,
        'projectKey': projectKey ?? 'PROJ',
      });
      await fetchConnectors();
      return {'ok': true, 'message': res['message'] ?? 'Configured successfully'};
    } on ApiException catch (e) {
      return {'ok': false, 'message': e.message};
    } catch (e) {
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> syncJiraProject([String? projectKey]) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/connectors/jira/sync', {
        if (projectKey != null) 'projectKey': projectKey,
      });
      await refreshWorkspaceData();
      await fetchConnectors();
      state = state.copyWith(isProcessing: false);
      return {'ok': true, 'message': res['message'] ?? 'Synced successfully', 'data': res};
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return {'ok': false, 'message': e.message};
    } catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.toString());
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<void> disconnectJira() async {
    try {
      await _api.post('/api/connectors/jira/disconnect');
      await fetchConnectors();
      await refreshWorkspaceData();
    } catch (_) {}
  }

  Future<Map<String, dynamic>> testGitHubConnection({
    String? token,
    String? repoFullName,
  }) async {
    try {
      final res = await _api.post('/api/connectors/github/test', {
        if (token != null) 'token': token,
        if (repoFullName != null) 'repoFullName': repoFullName,
      });
      return {
        'ok': res['ok'] ?? false,
        'message': res['message'] ?? '',
        'user': res['user'],
        'repo': res['repo'],
      };
    } on ApiException catch (e) {
      return {'ok': false, 'message': e.message};
    } catch (e) {
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> configureGitHubConnection({
    required String token,
    String? repoFullName,
  }) async {
    try {
      final res = await _api.post('/api/connectors/github/configure', {
        'token': token,
        if (repoFullName != null) 'repoFullName': repoFullName,
      });
      await fetchConnectors();
      return {'ok': true, 'message': res['message'] ?? 'Configured successfully', 'user': res['user']};
    } on ApiException catch (e) {
      return {'ok': false, 'message': e.message};
    } catch (e) {
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<List<Map<String, dynamic>>> fetchGitHubRepos() async {
    try {
      final res = await _api.get('/api/connectors/github/repos');
      final list = (res['repos'] as List?)?.cast<Map<String, dynamic>>() ?? [];
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>> syncGitHubRepo([String? repoFullName]) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/connectors/github/sync', {
        if (repoFullName != null) 'repoFullName': repoFullName,
      });
      await refreshWorkspaceData();
      await fetchConnectors();
      state = state.copyWith(isProcessing: false);
      return {'ok': true, 'message': res['message'] ?? 'Synced successfully', 'data': res};
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return {'ok': false, 'message': e.message};
    } catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.toString());
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> syncGitHubFiles([String? repoFullName, String? branch]) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/connectors/github/sync-files', {
        if (repoFullName != null) 'repoFullName': repoFullName,
        if (branch != null) 'branch': branch,
      });
      await refreshWorkspaceData();
      await fetchConnectors();
      state = state.copyWith(isProcessing: false);
      return {'ok': true, 'message': res['message'] ?? 'Synced files successfully', 'data': res};
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return {'ok': false, 'message': e.message};
    } catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.toString());
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<void> disconnectGitHub() async {
    try {
      await _api.post('/api/connectors/github/disconnect');
      await fetchConnectors();
      await refreshWorkspaceData();
    } catch (_) {}
  }

  // ==================== GMAIL CONNECTOR ACTIONS ====================

  Future<String?> getGmailAuthUrl({String? clientId, String? redirectUri}) async {
    try {
      final queryParams = <String, String>{};
      if (clientId != null && clientId.trim().isNotEmpty) {
        queryParams['clientId'] = clientId.trim();
      }
      if (redirectUri != null && redirectUri.trim().isNotEmpty) {
        queryParams['redirectUri'] = redirectUri.trim();
      }
      final queryString = queryParams.isNotEmpty
          ? '?${queryParams.entries.map((e) => '${Uri.encodeComponent(e.key)}=${Uri.encodeComponent(e.value)}').join('&')}'
          : '';
      final res = await _api.get('/api/connectors/gmail/auth-url$queryString');
      return res['url'] as String?;
    } catch (e) {
      state = state.copyWith(errorBanner: e.toString());
      return null;
    }
  }

  Future<Map<String, dynamic>> saveGmailConfig({
    required String clientId,
    required String clientSecret,
    String? redirectUri,
  }) async {
    try {
      final res = await _api.post('/api/connectors/gmail/configure', {
        'clientId': clientId.trim(),
        'clientSecret': clientSecret.trim(),
        if (redirectUri != null && redirectUri.trim().isNotEmpty) 'redirectUri': redirectUri.trim(),
      });
      return {'ok': true, 'message': res['message'] ?? 'Saved successfully'};
    } on ApiException catch (e) {
      return {'ok': false, 'message': e.message};
    } catch (e) {
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> exchangeGmailCode(String code, {String? clientId, String? clientSecret}) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/connectors/gmail/exchange', {
        'code': code.trim(),
        if (clientId != null && clientId.trim().isNotEmpty) 'clientId': clientId.trim(),
        if (clientSecret != null && clientSecret.trim().isNotEmpty) 'clientSecret': clientSecret.trim(),
      });
      await fetchConnectors();
      state = state.copyWith(isProcessing: false);
      return {'ok': true, 'userEmail': res['userEmail']};
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return {'ok': false, 'message': e.message};
    } catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.toString());
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<List<GmailLabelModel>> fetchGmailLabels() async {
    try {
      final res = await _api.get('/api/connectors/gmail/labels');
      final list = ((res['labels'] as List?) ?? [])
          .map((e) => GmailLabelModel.fromJson(e as Map<String, dynamic>))
          .toList();
      return list;
    } catch (_) {
      return [];
    }
  }

  Future<Map<String, dynamic>> configureGmailLabels({
    required List<String> labelIds,
    List<String>? labelNames,
  }) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/connectors/gmail/configure-labels', {
        'labelIds': labelIds,
        'labelNames': labelNames ?? labelIds,
      });
      await fetchConnectors();
      await refreshWorkspaceData();
      state = state.copyWith(isProcessing: false);
      return {'ok': true, 'message': res['message'] ?? 'Labels configured and synced.'};
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return {'ok': false, 'message': e.message};
    } catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.toString());
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<Map<String, dynamic>> syncGmail([List<String>? labelIds]) async {
    state = state.copyWith(isProcessing: true, clearError: true);
    try {
      final res = await _api.post('/api/connectors/gmail/sync', {
        if (labelIds != null) 'labelIds': labelIds,
      });
      await refreshWorkspaceData();
      await fetchConnectors();
      state = state.copyWith(isProcessing: false);
      return {'ok': true, 'message': res['message'] ?? 'Gmail synced successfully'};
    } on ApiException catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.message);
      return {'ok': false, 'message': e.message};
    } catch (e) {
      state = state.copyWith(isProcessing: false, errorBanner: e.toString());
      return {'ok': false, 'message': e.toString()};
    }
  }

  Future<void> disconnectGmail() async {
    try {
      await _api.post('/api/connectors/gmail/disconnect');
      await fetchConnectors();
      await refreshWorkspaceData();
    } catch (_) {}
  }

  Future<void> updateConnectorStatus(String id, String status) async {
    try {
      await _api.put('/api/admin/connectors/$id', {'status': status});
      await loadAdminOverview();
    } catch (_) {}
  }

  Future<void> revokeUserSso(String userId) async {
    try {
      await _api.post('/api/admin/users/$userId/revoke');
      await loadAdminOverview();
    } catch (_) {}
  }

  Future<void> restoreUserSso(String userId) async {
    try {
      await _api.post('/api/admin/users/$userId/restore');
      await loadAdminOverview();
    } catch (_) {}
  }

  Future<void> trackCitationClick(
    String sourceType,
    String originScreen,
    String id,
  ) async {
    try {
      await _api.post('/api/analytics/citation-click', {
        'source_type': sourceType,
        'origin_screen': originScreen,
        'id': id,
      });
    } catch (_) {}
  }
}

final verivoiceProvider =
    NotifierProvider<VeriVoiceController, VeriVoiceState>(
  VeriVoiceController.new,
);
