import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class GitHubConnectModal extends ConsumerStatefulWidget {
  final ConnectorStatus? githubConnector;

  const GitHubConnectModal({super.key, this.githubConnector});

  @override
  ConsumerState<GitHubConnectModal> createState() => _GitHubConnectModalState();
}

class _GitHubConnectModalState extends ConsumerState<GitHubConnectModal> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _tokenCtrl;
  late TextEditingController _repoCtrl;

  bool _obscureToken = true;
  bool _testingConnection = false;
  bool _saving = false;
  bool _syncing = false;
  String? _statusMessage;
  bool _statusIsSuccess = false;
  String? _authenticatedUser;

  @override
  void initState() {
    super.initState();
    final cfg = widget.githubConnector?.config;
    _tokenCtrl = TextEditingController(text: cfg?.hasToken == true ? '••••••••••••••••' : '');
    _repoCtrl = TextEditingController(text: cfg?.host ?? ''); // host or repo_full_name
    _authenticatedUser = null;
  }

  @override
  void dispose() {
    _tokenCtrl.dispose();
    _repoCtrl.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    final tokenText = _tokenCtrl.text.trim();
    final isMasked = tokenText.contains('•••');

    if (tokenText.isEmpty) {
      setState(() {
        _statusMessage = 'Personal Access Token is required to test connection.';
        _statusIsSuccess = false;
      });
      return;
    }

    setState(() {
      _testingConnection = true;
      _statusMessage = null;
    });

    final notifier = ref.read(verivoiceProvider.notifier);
    final res = await notifier.testGitHubConnection(
      token: isMasked ? null : tokenText,
      repoFullName: _repoCtrl.text.trim().isNotEmpty ? _repoCtrl.text.trim() : null,
    );

    if (mounted) {
      setState(() {
        _testingConnection = false;
        _statusIsSuccess = res['ok'] == true;
        _statusMessage = res['message'];
        if (res['user'] != null && res['user']['login'] != null) {
          _authenticatedUser = res['user']['login'] as String;
        }
      });
    }
  }

  Future<void> _saveAndSync() async {
    if (!_formKey.currentState!.validate()) return;

    final tokenText = _tokenCtrl.text.trim();
    final isMasked = tokenText.contains('•••');
    if (isMasked && widget.githubConnector?.config?.hasToken != true) {
      setState(() {
        _statusMessage = 'Please enter your GitHub Personal Access Token.';
        _statusIsSuccess = false;
      });
      return;
    }

    setState(() {
      _saving = true;
      _statusMessage = null;
    });

    final notifier = ref.read(verivoiceProvider.notifier);
    final repoName = _repoCtrl.text.trim();

    if (!isMasked) {
      final configRes = await notifier.configureGitHubConnection(
        token: tokenText,
        repoFullName: repoName.isNotEmpty ? repoName : null,
      );

      if (configRes['ok'] != true) {
        if (mounted) {
          setState(() {
            _saving = false;
            _statusIsSuccess = false;
            _statusMessage = configRes['message'] ?? 'Failed to configure GitHub.';
          });
        }
        return;
      }
    }

    setState(() {
      _saving = false;
      _syncing = true;
    });

    final syncRes = await notifier.syncGitHubRepo(repoName.isNotEmpty ? repoName : null);

    if (mounted) {
      setState(() {
        _syncing = false;
        _statusIsSuccess = syncRes['ok'] == true;
        _statusMessage = syncRes['message'] ?? 'Sync finished.';
      });

      if (syncRes['ok'] == true) {
        await Future.delayed(const Duration(milliseconds: 1200));
        if (mounted) {
          Navigator.of(context).pop(true);
        }
      }
    }
  }

  Future<void> _disconnect() async {
    final confirm = await showDialog<bool>(
      context: context,
      builder: (ctx) => AlertDialog(
        title: const Text('Disconnect GitHub?'),
        content: const Text(
          'This will disconnect VeriVoice from your GitHub repository. Synced PR diffs and commit records will be cleared.',
        ),
        actions: [
          TextButton(
            onPressed: () => Navigator.of(ctx).pop(false),
            child: const Text('Cancel'),
          ),
          FilledButton(
            style: FilledButton.styleFrom(backgroundColor: VeriVoiceColors.error),
            onPressed: () => Navigator.of(ctx).pop(true),
            child: const Text('Disconnect'),
          ),
        ],
      ),
    );

    if (confirm == true && mounted) {
      await ref.read(verivoiceProvider.notifier).disconnectGitHub();
      if (mounted) {
        Navigator.of(context).pop(true);
      }
    }
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = widget.githubConnector?.status == 'Connected' ||
        widget.githubConnector?.status == 'Synced';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 520),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Form(
            key: _formKey,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          Container(
                            padding: const EdgeInsets.all(8),
                            decoration: BoxDecoration(
                              color: const Color(0xFF24292F).withValues(alpha: 0.1),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: const Icon(
                              Icons.code,
                              color: Color(0xFF24292F),
                              size: 24,
                            ),
                          ),
                          const SizedBox(width: 12),
                          Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Connect GitHub Repository',
                                style: TextStyle(
                                  fontSize: 18,
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              Text(
                                isConnected
                                    ? 'Status: Connected (${widget.githubConnector?.indexedCount ?? 0} PRs indexed)'
                                    : 'Status: Disconnected',
                                style: TextStyle(
                                  fontSize: 12,
                                  color: isConnected
                                      ? const Color(0xFF047857)
                                      : VeriVoiceColors.onSurfaceVariant,
                                  fontWeight: isConnected ? FontWeight.w600 : FontWeight.normal,
                                ),
                              ),
                            ],
                          ),
                        ],
                      ),
                      IconButton(
                        icon: const Icon(Icons.close),
                        onPressed: () => Navigator.of(context).pop(),
                      ),
                    ],
                  ),
                  const SizedBox(height: 16),
                  const Text(
                    'Connect a GitHub repository to automatically sync Pull Requests, code diffs, and review comments for real-time PR-to-AC acceptance audits.',
                    style: TextStyle(
                      fontSize: 13,
                      color: VeriVoiceColors.onSurfaceVariant,
                      height: 1.4,
                    ),
                  ),
                  const SizedBox(height: 20),

                  // GitHub PAT Field
                  TextFormField(
                    controller: _tokenCtrl,
                    obscureText: _obscureToken,
                    decoration: InputDecoration(
                      labelText: 'Personal Access Token (PAT)',
                      hintText: 'ghp_... or github_pat_...',
                      prefixIcon: const Icon(Icons.key_outlined),
                      suffixIcon: IconButton(
                        icon: Icon(_obscureToken ? Icons.visibility : Icons.visibility_off),
                        onPressed: () => setState(() => _obscureToken = !_obscureToken),
                      ),
                      helperText: 'Classic token with "repo" scope or fine-grained token with Pull Requests (Read).',
                    ),
                    validator: (v) {
                      if (v == null || v.trim().isEmpty) {
                        return 'Personal Access Token is required.';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 16),

                  // Target Repository Field
                  TextFormField(
                    controller: _repoCtrl,
                    decoration: const InputDecoration(
                      labelText: 'Repository Full Name',
                      hintText: 'e.g. sahibguns/VeriVoice or owner/repo',
                      prefixIcon: Icon(Icons.folder_outlined),
                      helperText: 'GitHub repository in owner/repo format.',
                    ),
                    validator: (v) {
                      if (v != null && v.trim().isNotEmpty && !v.contains('/')) {
                        return 'Must be in "owner/repo" format (e.g. acme/checkout-service).';
                      }
                      return null;
                    },
                  ),

                  if (_authenticatedUser != null) ...[
                    const SizedBox(height: 12),
                    Container(
                      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                      decoration: BoxDecoration(
                        color: const Color(0xFF10B981).withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(Icons.check_circle, size: 14, color: Color(0xFF047857)),
                          const SizedBox(width: 6),
                          Text(
                            'Authenticated as @$_authenticatedUser',
                            style: const TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: Color(0xFF047857)),
                          ),
                        ],
                      ),
                    ),
                  ],

                  if (_statusMessage != null) ...[
                    const SizedBox(height: 14),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _statusIsSuccess
                            ? const Color(0xFF10B981).withValues(alpha: 0.1)
                            : VeriVoiceColors.error.withValues(alpha: 0.1),
                        borderRadius: BorderRadius.circular(8),
                        border: Border.all(
                          color: _statusIsSuccess ? const Color(0xFF10B981) : VeriVoiceColors.error,
                        ),
                      ),
                      child: Row(
                        children: [
                          Icon(
                            _statusIsSuccess ? Icons.check_circle : Icons.error_outline,
                            size: 18,
                            color: _statusIsSuccess ? const Color(0xFF047857) : VeriVoiceColors.error,
                          ),
                          const SizedBox(width: 8),
                          Expanded(
                            child: Text(
                              _statusMessage!,
                              style: TextStyle(
                                fontSize: 12.5,
                                color: _statusIsSuccess ? const Color(0xFF047857) : VeriVoiceColors.error,
                                fontWeight: FontWeight.w500,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],

                  const SizedBox(height: 24),
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      if (isConnected)
                        TextButton.icon(
                          onPressed: _testingConnection || _saving || _syncing ? null : _disconnect,
                          icon: const Icon(Icons.link_off, size: 16, color: VeriVoiceColors.error),
                          label: const Text('Disconnect', style: TextStyle(color: VeriVoiceColors.error)),
                        )
                      else
                        const SizedBox.shrink(),
                      Row(
                        children: [
                          OutlinedButton(
                            onPressed: _testingConnection || _saving || _syncing ? null : _testConnection,
                            child: _testingConnection
                                ? const SizedBox(
                                    width: 14,
                                    height: 14,
                                    child: CircularProgressIndicator(strokeWidth: 2),
                                  )
                                : const Text('Test Connection'),
                          ),
                          const SizedBox(width: 8),
                          FilledButton(
                            style: FilledButton.styleFrom(backgroundColor: const Color(0xFF24292F)),
                            onPressed: _testingConnection || _saving || _syncing ? null : _saveAndSync,
                            child: _saving || _syncing
                                ? Row(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      const SizedBox(
                                        width: 14,
                                        height: 14,
                                        child: CircularProgressIndicator(
                                          strokeWidth: 2,
                                          color: Colors.white,
                                        ),
                                      ),
                                      const SizedBox(width: 8),
                                      Text(_saving ? 'Saving...' : 'Syncing PRs...'),
                                    ],
                                  )
                                : const Text('Save & Sync'),
                          ),
                        ],
                      ),
                    ],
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
