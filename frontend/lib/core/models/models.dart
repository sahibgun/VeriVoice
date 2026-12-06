class AudioPrefs {
  final bool commuteMode;
  final bool autoMuteWithoutHeadset;
  final bool headsetConnected;
  final bool silentTextDefault;
  final String bargeInSensitivity;

  const AudioPrefs({
    required this.commuteMode,
    required this.autoMuteWithoutHeadset,
    required this.headsetConnected,
    required this.silentTextDefault,
    required this.bargeInSensitivity,
  });

  factory AudioPrefs.fromJson(Map<String, dynamic> json) {
    return AudioPrefs(
      commuteMode: json['commuteMode'] as bool? ?? false,
      autoMuteWithoutHeadset: json['autoMuteWithoutHeadset'] as bool? ?? true,
      headsetConnected: json['headsetConnected'] as bool? ?? true,
      silentTextDefault: json['silentTextDefault'] as bool? ?? false,
      bargeInSensitivity: json['bargeInSensitivity'] as String? ?? 'medium',
    );
  }

  Map<String, dynamic> toJson() => {
        'commuteMode': commuteMode,
        'autoMuteWithoutHeadset': autoMuteWithoutHeadset,
        'headsetConnected': headsetConnected,
        'silentTextDefault': silentTextDefault,
        'bargeInSensitivity': bargeInSensitivity,
      };

  AudioPrefs copyWith({
    bool? commuteMode,
    bool? autoMuteWithoutHeadset,
    bool? headsetConnected,
    bool? silentTextDefault,
    String? bargeInSensitivity,
  }) {
    return AudioPrefs(
      commuteMode: commuteMode ?? this.commuteMode,
      autoMuteWithoutHeadset:
          autoMuteWithoutHeadset ?? this.autoMuteWithoutHeadset,
      headsetConnected: headsetConnected ?? this.headsetConnected,
      silentTextDefault: silentTextDefault ?? this.silentTextDefault,
      bargeInSensitivity: bargeInSensitivity ?? this.bargeInSensitivity,
    );
  }
}

class SsoPersona {
  final String userId;
  final String name;
  final String title;
  final String email;
  final String role;
  final bool active;

  const SsoPersona({
    required this.userId,
    required this.name,
    required this.title,
    required this.email,
    required this.role,
    required this.active,
  });

  factory SsoPersona.fromJson(Map<String, dynamic> json) => SsoPersona(
        userId: json['user_id'] as String,
        name: json['name'] as String,
        title: json['title'] as String? ?? '',
        email: json['email'] as String,
        role: json['role'] as String,
        active: json['active'] as bool? ?? true,
      );
}

class UserProfile {
  final String userId;
  final String workspaceId;
  final String name;
  final String title;
  final String email;
  final String role;
  final List<String> allowedProjects;
  final List<String> allowedRepos;
  final AudioPrefs audioPrefs;

  const UserProfile({
    required this.userId,
    required this.workspaceId,
    required this.name,
    required this.title,
    required this.email,
    required this.role,
    required this.allowedProjects,
    required this.allowedRepos,
    required this.audioPrefs,
  });

  factory UserProfile.fromJson(Map<String, dynamic> json) => UserProfile(
        userId: json['user_id'] as String,
        workspaceId: json['workspace_id'] as String? ?? 'ws-acme-001',
        name: json['name'] as String,
        title: json['title'] as String? ?? '',
        email: json['email'] as String,
        role: json['role'] as String,
        allowedProjects: List<String>.from(json['allowed_projects'] ?? []),
        allowedRepos: List<String>.from(json['allowed_repos'] ?? []),
        audioPrefs: AudioPrefs.fromJson(
          (json['audio_prefs_json'] as Map<String, dynamic>?) ?? {},
        ),
      );
}

class ConnectorConfig {
  final String? host;
  final String? email;
  final String? projectKey;
  final bool hasToken;
  final String? repoFullName;
  final String? userLogin;
  final List<String> selectedLabelIds;
  final List<String> selectedLabelNames;
  final String? userEmail;
  final int? indexedPrsCount;
  final int? indexedFilesCount;
  final String? selectedBranch;

  const ConnectorConfig({
    this.host,
    this.email,
    this.projectKey,
    this.hasToken = false,
    this.repoFullName,
    this.userLogin,
    this.selectedLabelIds = const [],
    this.selectedLabelNames = const [],
    this.userEmail,
    this.indexedPrsCount,
    this.indexedFilesCount,
    this.selectedBranch,
  });

  factory ConnectorConfig.fromJson(Map<String, dynamic> json) =>
      ConnectorConfig(
        host: json['host'] as String?,
        email: json['email'] as String?,
        projectKey: json['project_key'] as String?,
        hasToken: json['has_token'] as bool? ?? false,
        repoFullName: json['repo_full_name'] as String?,
        userLogin: json['user_login'] as String?,
        selectedLabelIds: List<String>.from(json['selected_label_ids'] ?? []),
        selectedLabelNames: List<String>.from(json['selected_label_names'] ?? []),
        userEmail: json['user_email'] as String?,
        indexedPrsCount: json['indexed_prs_count'] as int?,
        indexedFilesCount: json['indexed_files_count'] as int?,
        selectedBranch: json['selected_branch'] as String?,
      );
}

class GmailLabelModel {
  final String id;
  final String name;
  final String type;
  final int? messagesTotal;
  final int? messagesUnread;

  const GmailLabelModel({
    required this.id,
    required this.name,
    required this.type,
    this.messagesTotal,
    this.messagesUnread,
  });

  factory GmailLabelModel.fromJson(Map<String, dynamic> json) => GmailLabelModel(
        id: json['id'] as String,
        name: json['name'] as String,
        type: json['type'] as String? ?? 'user',
        messagesTotal: json['messagesTotal'] as int?,
        messagesUnread: json['messagesUnread'] as int?,
      );
}

class ConnectorStatus {
  final String id;
  final String name;
  final String provider;
  final String status;
  final String rbacMode;
  final int indexedCount;
  final String? lastSyncAt;
  final ConnectorConfig? config;

  const ConnectorStatus({
    required this.id,
    required this.name,
    required this.provider,
    required this.status,
    required this.rbacMode,
    required this.indexedCount,
    this.lastSyncAt,
    this.config,
  });

  factory ConnectorStatus.fromJson(Map<String, dynamic> json) =>
      ConnectorStatus(
        id: json['id'] as String,
        name: json['name'] as String,
        provider: json['provider'] as String? ?? '',
        status: json['status'] as String,
        rbacMode: json['rbac_mode'] as String? ?? '',
        indexedCount: json['indexed_count'] as int? ?? 0,
        lastSyncAt: json['last_sync_at'] as String?,
        config: json['config'] != null
            ? ConnectorConfig.fromJson(json['config'] as Map<String, dynamic>)
            : null,
      );
}

class SprintInfo {
  final String sprintId;
  final String name;
  final String initiative;
  final String projectKey;
  final String dateRangeLabel;
  final String status;
  final int verifiedPct;

  const SprintInfo({
    required this.sprintId,
    required this.name,
    required this.initiative,
    required this.projectKey,
    required this.dateRangeLabel,
    required this.status,
    required this.verifiedPct,
  });

  factory SprintInfo.fromJson(Map<String, dynamic> json) => SprintInfo(
        sprintId: json['sprint_id'] as String,
        name: json['name'] as String,
        initiative: json['initiative'] as String? ?? '',
        projectKey: json['project_key'] as String? ?? 'PROJ',
        dateRangeLabel: json['date_range_label'] as String? ?? '',
        status: json['status'] as String? ?? 'Active',
        verifiedPct: json['verified_pct'] as int? ?? 86,
      );
}

class CitationModel {
  final String sourceType;
  final String id;
  final String title;
  final String url;
  final String timestamp;
  final String? snippet;

  const CitationModel({
    required this.sourceType,
    required this.id,
    required this.title,
    required this.url,
    required this.timestamp,
    this.snippet,
  });

  factory CitationModel.fromJson(Map<String, dynamic> json) => CitationModel(
        sourceType: json['source_type'] as String? ?? 'jira',
        id: json['id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        url: json['url'] as String? ?? '',
        timestamp: json['timestamp'] as String? ?? '',
        snippet: json['snippet'] as String?,
      );
}

class AcCriterionResult {
  final String criterionId;
  final String title;
  final String status;
  final String explanation;
  final String? codeRef;
  final String? prRef;
  final String? diffSnippet;

  const AcCriterionResult({
    required this.criterionId,
    required this.title,
    required this.status,
    required this.explanation,
    this.codeRef,
    this.prRef,
    this.diffSnippet,
  });

  factory AcCriterionResult.fromJson(Map<String, dynamic> json) =>
      AcCriterionResult(
        criterionId: json['criterion_id'] as String? ?? '',
        title: json['title'] as String? ?? '',
        status: json['status'] as String? ?? 'Unclear',
        explanation: json['explanation'] as String? ?? '',
        codeRef: json['code_ref'] as String?,
        prRef: json['pr_ref'] as String?,
        diffSnippet: json['diff_snippet'] as String?,
      );
}

class DecisionHistoryEntry {
  final String title;
  final String subtitle;
  final String timestamp;
  final String sourceType;
  final String statusColor;
  final String sourceUrl;

  const DecisionHistoryEntry({
    required this.title,
    required this.subtitle,
    required this.timestamp,
    required this.sourceType,
    required this.statusColor,
    required this.sourceUrl,
  });

  factory DecisionHistoryEntry.fromJson(Map<String, dynamic> json) =>
      DecisionHistoryEntry(
        title: json['title'] as String? ?? '',
        subtitle: json['subtitle'] as String? ?? '',
        timestamp: json['timestamp'] as String? ?? '',
        sourceType: json['source_type'] as String? ?? 'jira',
        statusColor: json['status_color'] as String? ?? 'slate',
        sourceUrl: json['source_url'] as String? ?? '',
      );
}

class VerificationAudit {
  final String jiraIssueKey;
  final String sprintId;
  final String storyTitle;
  final String storySubtitle;
  final String assigneeName;
  final String assigneeRole;
  final String assigneeInitials;
  final int? githubPrNumber;
  final String verdict;
  final bool rbacRestricted;
  final String summaryHeadline;
  final String plainEnglishSummary;
  final String spokenBrief;
  final List<AcCriterionResult> acBreakdown;
  final String confidence;
  final List<CitationModel> citations;
  final List<DecisionHistoryEntry> decisionHistory;
  final int truncatedFilesCount;
  final String auditCaveat;
  final String? userFeedback;
  final String updatedAgoLabel;

  const VerificationAudit({
    required this.jiraIssueKey,
    required this.sprintId,
    required this.storyTitle,
    required this.storySubtitle,
    required this.assigneeName,
    required this.assigneeRole,
    required this.assigneeInitials,
    this.githubPrNumber,
    required this.verdict,
    required this.rbacRestricted,
    required this.summaryHeadline,
    required this.plainEnglishSummary,
    required this.spokenBrief,
    required this.acBreakdown,
    required this.confidence,
    required this.citations,
    required this.decisionHistory,
    required this.truncatedFilesCount,
    required this.auditCaveat,
    this.userFeedback,
    required this.updatedAgoLabel,
  });

  factory VerificationAudit.fromJson(Map<String, dynamic> json) =>
      VerificationAudit(
        jiraIssueKey: json['jira_issue_key'] as String? ?? '',
        sprintId: json['sprint_id'] as String? ?? 'sprint-14',
        storyTitle: json['story_title'] as String? ?? '',
        storySubtitle: json['story_subtitle'] as String? ?? '',
        assigneeName: json['assignee_name'] as String? ?? '',
        assigneeRole: json['assignee_role'] as String? ?? '',
        assigneeInitials: json['assignee_initials'] as String? ?? '??',
        githubPrNumber: json['github_pr_number'] as int?,
        verdict: json['verdict'] as String? ?? 'NeedsReview',
        rbacRestricted: json['rbac_restricted'] as bool? ?? false,
        summaryHeadline: json['summary_headline'] as String? ?? '',
        plainEnglishSummary: json['plain_english_summary'] as String? ?? '',
        spokenBrief: json['spoken_brief'] as String? ?? '',
        acBreakdown: ((json['ac_breakdown_json'] as List?) ?? [])
            .map((e) => AcCriterionResult.fromJson(e as Map<String, dynamic>))
            .toList(),
        confidence: json['confidence'] as String? ?? 'Medium',
        citations: ((json['citations_json'] as List?) ?? [])
            .map((e) => CitationModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        decisionHistory: ((json['decision_history'] as List?) ?? [])
            .map(
                (e) => DecisionHistoryEntry.fromJson(e as Map<String, dynamic>))
            .toList(),
        truncatedFilesCount: json['truncated_files_count'] as int? ?? 0,
        auditCaveat: json['audit_caveat'] as String? ??
            'Audit based on linked PR diff; verify cross-repo dependencies during QA.',
        userFeedback: json['user_feedback'] as String?,
        updatedAgoLabel: json['updated_ago_label'] as String? ?? 'Recently',
      );
}

class PendingActionDraft {
  final String draftId;
  final String actionType;
  final String badgeLabel;
  final String priorityLabel;
  final String sourceLabel;
  final Map<String, dynamic> payload;
  final String status;
  final String idempotencyKey;
  final String? externalRefUrl;
  final String? errorMessage;

  const PendingActionDraft({
    required this.draftId,
    required this.actionType,
    required this.badgeLabel,
    required this.priorityLabel,
    required this.sourceLabel,
    required this.payload,
    required this.status,
    required this.idempotencyKey,
    this.externalRefUrl,
    this.errorMessage,
  });

  factory PendingActionDraft.fromJson(Map<String, dynamic> json) =>
      PendingActionDraft(
        draftId: json['draft_id'] as String,
        actionType: json['action_type'] as String,
        badgeLabel: json['badge_label'] as String? ?? 'Draft',
        priorityLabel: json['priority_label'] as String? ?? 'Medium',
        sourceLabel: json['source_label'] as String? ?? '',
        payload: Map<String, dynamic>.from(
          (json['payload_json'] as Map?) ?? {},
        ),
        status: json['status'] as String? ?? 'Pending',
        idempotencyKey: json['idempotency_key'] as String? ?? '',
        externalRefUrl: json['external_ref_url'] as String?,
        errorMessage: json['error_message'] as String?,
      );

  String get displayTitle {
    if (actionType == 'CreateJiraTicket') {
      return payload['summary'] as String? ?? 'Draft Jira Ticket';
    }
    return payload['subject'] as String? ?? 'Email Draft';
  }
}

class VoiceNoteMom {
  final String momId;
  final String title;
  final String rawTranscript;
  final String structuredMarkdown;
  final List<String> decisions;
  final List<String> risks;
  final List<String> actionItems;
  final String visibility;
  final String createdAt;

  const VoiceNoteMom({
    required this.momId,
    required this.title,
    required this.rawTranscript,
    required this.structuredMarkdown,
    required this.decisions,
    required this.risks,
    required this.actionItems,
    required this.visibility,
    required this.createdAt,
  });

  factory VoiceNoteMom.fromJson(Map<String, dynamic> json) => VoiceNoteMom(
        momId: json['mom_id'] as String,
        title: json['title'] as String,
        rawTranscript: json['raw_transcript'] as String? ?? '',
        structuredMarkdown: json['structured_markdown'] as String? ?? '',
        decisions: List<String>.from(json['decisions'] ?? []),
        risks: List<String>.from(json['risks'] ?? []),
        actionItems: List<String>.from(json['action_items'] ?? []),
        visibility: json['visibility'] as String? ?? 'Team',
        createdAt: json['created_at'] as String? ?? '',
      );
}

class GeneratedReportModel {
  final String reportId;
  final String audienceType;
  final String title;
  final String markdownContent;
  final List<CitationModel> citations;
  final String createdAt;

  const GeneratedReportModel({
    required this.reportId,
    required this.audienceType,
    required this.title,
    required this.markdownContent,
    required this.citations,
    required this.createdAt,
  });

  factory GeneratedReportModel.fromJson(Map<String, dynamic> json) =>
      GeneratedReportModel(
        reportId: json['report_id'] as String,
        audienceType: json['audience_type'] as String? ?? 'Executive',
        title: json['title'] as String? ?? '',
        markdownContent: json['markdown_content'] as String? ?? '',
        citations: ((json['citations_json'] as List?) ?? [])
            .map((e) => CitationModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        createdAt: json['created_at'] as String? ?? '',
      );
}

class MemoryTimelineItem {
  final String id;
  final String sourceType;
  final String title;
  final String summary;
  final String timestamp;
  final String url;
  final String authorOrSender;

  const MemoryTimelineItem({
    required this.id,
    required this.sourceType,
    required this.title,
    required this.summary,
    required this.timestamp,
    required this.url,
    required this.authorOrSender,
  });

  factory MemoryTimelineItem.fromJson(Map<String, dynamic> json) =>
      MemoryTimelineItem(
        id: json['id'] as String? ?? '',
        sourceType: json['source_type'] as String? ?? 'jira',
        title: json['title'] as String? ?? '',
        summary: json['summary'] as String? ?? '',
        timestamp: json['timestamp'] as String? ?? '',
        url: json['url'] as String? ?? '',
        authorOrSender: json['author_or_sender'] as String? ?? '',
      );
}

class MemoryQueryResultModel {
  final String answer;
  final String spokenBrief;
  final List<CitationModel> citations;
  final int strippedUngroundedCount;
  final bool emptyState;
  final String engine;

  const MemoryQueryResultModel({
    required this.answer,
    required this.spokenBrief,
    required this.citations,
    required this.strippedUngroundedCount,
    required this.emptyState,
    required this.engine,
  });

  factory MemoryQueryResultModel.fromJson(Map<String, dynamic> json) =>
      MemoryQueryResultModel(
        answer: json['answer'] as String? ?? '',
        spokenBrief: json['spoken_brief'] as String? ?? '',
        citations: ((json['citations'] as List?) ?? [])
            .map((e) => CitationModel.fromJson(e as Map<String, dynamic>))
            .toList(),
        strippedUngroundedCount:
            json['stripped_ungrounded_count'] as int? ?? 0,
        emptyState: json['empty_state'] as bool? ?? false,
        engine: json['engine'] as String? ?? 'grounded-deterministic',
      );
}
