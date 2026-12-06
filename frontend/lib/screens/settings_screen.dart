import 'dart:convert';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';
import 'jira_connect_modal.dart';
import 'github_connect_modal.dart';
import 'gmail_connect_modal.dart';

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

            // Jira Cloud Connector Integration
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
                      Row(
                        children: [
                          const Icon(Icons.hub_outlined, color: Color(0xFF0052CC), size: 22),
                          const SizedBox(width: 10),
                          const Text(
                            'Jira Cloud Integration',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      Builder(builder: (context) {
                        final jira = state.connectors.cast<ConnectorStatus?>().firstWhere(
                              (c) => c?.id == 'jira',
                              orElse: () => null,
                            );
                        final isConn = jira?.status == 'Connected' || jira?.status == 'Synced';
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isConn
                                ? const Color(0xFF10B981).withValues(alpha: 0.12)
                                : Colors.grey.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isConn ? 'Connected (${jira?.indexedCount ?? 0} stories)' : 'Disconnected',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isConn ? const Color(0xFF047857) : Colors.grey[700],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Connect your Atlassian Jira Cloud workspace to sync sprints, stories, and acceptance criteria in real-time.',
                    style: TextStyle(fontSize: 12.5, color: VeriVoiceColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () {
                          final jira = state.connectors.cast<ConnectorStatus?>().firstWhere(
                                (c) => c?.id == 'jira',
                                orElse: () => null,
                              );
                          showDialog<bool>(
                            context: context,
                            builder: (_) => JiraConnectModal(jiraConnector: jira),
                          );
                        },
                        icon: const Icon(Icons.settings_input_composite, size: 16),
                        label: const Text('Configure Jira Connection'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF0052CC),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      Builder(builder: (context) {
                        final jira = state.connectors.cast<ConnectorStatus?>().firstWhere(
                              (c) => c?.id == 'jira',
                              orElse: () => null,
                            );
                        final isConn = jira?.status == 'Connected' || jira?.status == 'Synced';
                        if (!isConn) return const SizedBox.shrink();
                        return OutlinedButton.icon(
                          onPressed: () async {
                            final res = await notifier.syncJiraProject();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(res['message'] ?? 'Sync complete'),
                                  backgroundColor: res['ok'] == true ? const Color(0xFF10B981) : Colors.red,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.sync, size: 16),
                          label: const Text('Sync Now'),
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        );
                      }),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // GitHub Repository Connector Integration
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
                      const Row(
                        children: [
                          Icon(Icons.code, color: Color(0xFF24292F), size: 22),
                          SizedBox(width: 10),
                          Text(
                            'GitHub Repository Integration',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      Builder(builder: (context) {
                        final gh = state.connectors.cast<ConnectorStatus?>().firstWhere(
                              (c) => c?.id == 'github',
                              orElse: () => null,
                            );
                        final isConn = gh?.status == 'Connected' || gh?.status == 'Synced';
                        final prCount = gh?.config?.indexedPrsCount ?? gh?.indexedCount ?? 0;
                        final fileCount = gh?.config?.indexedFilesCount ?? 0;
                        final countLabel = fileCount > 0 ? '$prCount PRs • $fileCount Files' : '$prCount PRs';
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isConn
                                ? const Color(0xFF10B981).withValues(alpha: 0.12)
                                : Colors.grey.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isConn ? 'Connected ($countLabel)' : 'Disconnected',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isConn ? const Color(0xFF047857) : Colors.grey[700],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Connect your GitHub repository to pull live Pull Requests, commit diffs, review comments, and codebase repository files for real-time grounded voice query and AC audits.',
                    style: TextStyle(fontSize: 12.5, color: VeriVoiceColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () {
                          final gh = state.connectors.cast<ConnectorStatus?>().firstWhere(
                                (c) => c?.id == 'github',
                                orElse: () => null,
                              );
                          showDialog<bool>(
                            context: context,
                            builder: (_) => GitHubConnectModal(githubConnector: gh),
                          );
                        },
                        icon: const Icon(Icons.settings_input_composite, size: 16),
                        label: const Text('Configure GitHub Connection'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF24292F),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      Builder(builder: (context) {
                        final gh = state.connectors.cast<ConnectorStatus?>().firstWhere(
                              (c) => c?.id == 'github',
                              orElse: () => null,
                            );
                        final isConn = gh?.status == 'Connected' || gh?.status == 'Synced';
                        if (!isConn) return const SizedBox.shrink();
                        return Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            OutlinedButton.icon(
                              onPressed: () async {
                                final res = await notifier.syncGitHubRepo();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(res['message'] ?? 'Sync complete'),
                                      backgroundColor: res['ok'] == true ? const Color(0xFF10B981) : Colors.red,
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.sync, size: 16),
                              label: const Text('Sync PRs & Files'),
                              style: OutlinedButton.styleFrom(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                            const SizedBox(width: 8),
                            OutlinedButton.icon(
                              onPressed: () async {
                                final res = await notifier.syncGitHubFiles();
                                if (context.mounted) {
                                  ScaffoldMessenger.of(context).showSnackBar(
                                    SnackBar(
                                      content: Text(res['message'] ?? 'Files synced'),
                                      backgroundColor: res['ok'] == true ? const Color(0xFF10B981) : Colors.red,
                                    ),
                                  );
                                }
                              },
                              icon: const Icon(Icons.folder_copy_outlined, size: 16),
                              label: const Text('Sync Repo Code'),
                              style: OutlinedButton.styleFrom(
                                shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                              ),
                            ),
                          ],
                        );
                      }),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),

            // Email Stream / Gmail Integration Section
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
                      const Row(
                        children: [
                          Icon(Icons.mark_email_read_outlined, color: Color(0xFFEA4335), size: 22),
                          SizedBox(width: 10),
                          Text(
                            'Gmail & Email Stream Integration',
                            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      Builder(builder: (context) {
                        final emailConn = state.connectors.cast<ConnectorStatus?>().firstWhere(
                              (c) => c?.id == 'email',
                              orElse: () => null,
                            );
                        final isConn = emailConn?.status == 'Connected' || emailConn?.status == 'Synced';
                        return Container(
                          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                          decoration: BoxDecoration(
                            color: isConn
                                ? const Color(0xFF10B981).withValues(alpha: 0.12)
                                : Colors.grey.withValues(alpha: 0.12),
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            isConn ? 'Connected (${emailConn?.indexedCount ?? 0} Emails)' : 'Disconnected',
                            style: TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: isConn ? const Color(0xFF047857) : Colors.grey[700],
                            ),
                          ),
                        );
                      }),
                    ],
                  ),
                  const SizedBox(height: 6),
                  const Text(
                    'Select specific Gmail labels to clean and sync into the Unified Knowledge Base, Project Memory, and Voice Hub.',
                    style: TextStyle(fontSize: 12.5, color: VeriVoiceColors.onSurfaceVariant),
                  ),
                  const SizedBox(height: 14),
                  Wrap(
                    spacing: 10,
                    runSpacing: 8,
                    children: [
                      FilledButton.icon(
                        onPressed: () {
                          final emailConn = state.connectors.cast<ConnectorStatus?>().firstWhere(
                                (c) => c?.id == 'email',
                                orElse: () => null,
                              );
                          showDialog<bool>(
                            context: context,
                            builder: (_) => GmailConnectModal(emailConnector: emailConn),
                          );
                        },
                        icon: const Icon(Icons.label_outline, size: 16),
                        label: const Text('Manage Gmail Labels & OAuth'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFEA4335),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                      Builder(builder: (context) {
                        final emailConn = state.connectors.cast<ConnectorStatus?>().firstWhere(
                              (c) => c?.id == 'email',
                              orElse: () => null,
                            );
                        final isConn = emailConn?.status == 'Connected' || emailConn?.status == 'Synced';
                        if (!isConn) return const SizedBox.shrink();
                        return OutlinedButton.icon(
                          onPressed: () async {
                            final res = await notifier.syncGmail();
                            if (context.mounted) {
                              ScaffoldMessenger.of(context).showSnackBar(
                                SnackBar(
                                  content: Text(res['message'] ?? 'Gmail sync complete'),
                                  backgroundColor: res['ok'] == true ? const Color(0xFF10B981) : Colors.red,
                                ),
                              );
                            }
                          },
                          icon: const Icon(Icons.sync, size: 16),
                          label: const Text('Sync Labeled Emails Now'),
                          style: OutlinedButton.styleFrom(
                            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                          ),
                        );
                      }),
                    ],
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
