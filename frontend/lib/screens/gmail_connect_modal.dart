import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class GmailConnectModal extends ConsumerStatefulWidget {
  final ConnectorStatus? emailConnector;

  const GmailConnectModal({super.key, this.emailConnector});

  @override
  ConsumerState<GmailConnectModal> createState() => _GmailConnectModalState();
}

class _GmailConnectModalState extends ConsumerState<GmailConnectModal> {
  final TextEditingController _clientIdCtrl = TextEditingController();
  final TextEditingController _clientSecretCtrl = TextEditingController();
  final TextEditingController _authCodeCtrl = TextEditingController();

  List<GmailLabelModel> _labels = [];
  final Set<String> _selectedLabelIds = {};
  bool _isLoadingLabels = false;
  bool _isExchanging = false;
  bool _isSaving = false;
  String? _statusMessage;
  bool _isSuccess = false;

  @override
  void initState() {
    super.initState();
    final config = widget.emailConnector?.config;
    if (config != null) {
      _selectedLabelIds.addAll(config.selectedLabelIds);
    }
    _loadLabels();
  }

  @override
  void dispose() {
    _clientIdCtrl.dispose();
    _clientSecretCtrl.dispose();
    _authCodeCtrl.dispose();
    super.dispose();
  }

  Future<void> _loadLabels() async {
    setState(() => _isLoadingLabels = true);
    final notifier = ref.read(verivoiceProvider.notifier);
    final labels = await notifier.fetchGmailLabels();
    if (mounted) {
      setState(() {
        _labels = labels;
        _isLoadingLabels = false;
        // If no labels selected yet, default select user labels or common ones
        if (_selectedLabelIds.isEmpty && labels.isNotEmpty) {
          final userLabels = labels.where((l) => l.type == 'user').map((l) => l.id);
          _selectedLabelIds.addAll(userLabels);
        }
      });
    }
  }

  Future<void> _handleAuthorizeGoogle() async {
    final notifier = ref.read(verivoiceProvider.notifier);
    final customId = _clientIdCtrl.text.trim();
    final url = await notifier.getGmailAuthUrl(
      clientId: customId.isNotEmpty ? customId : null,
    );
    if (url != null && mounted) {
      showDialog(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Text('Connect Gmail Account'),
          content: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'Open this Google OAuth Authorization URL in your browser to sign in and grant readonly access:',
                style: TextStyle(fontSize: 13),
              ),
              const SizedBox(height: 10),
              SelectableText(
                url,
                style: const TextStyle(fontSize: 12, color: Color(0xFF0052CC)),
              ),
              const SizedBox(height: 14),
              const Text(
                'After signing in, paste the authorization code below if you are not automatically redirected:',
                style: TextStyle(fontSize: 12.5),
              ),
              const SizedBox(height: 8),
              TextField(
                controller: _authCodeCtrl,
                decoration: const InputDecoration(
                  labelText: 'Authorization Code',
                  hintText: '4/0AeanS...',
                  isDense: true,
                ),
              ),
            ],
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                Navigator.pop(ctx);
                final code = _authCodeCtrl.text.trim();
                if (code.isNotEmpty) {
                  await _exchangeCode(code);
                }
              },
              child: const Text('Complete Authorization'),
            ),
          ],
        ),
      );
    } else if (mounted) {
      setState(() {
        _isSuccess = false;
        _statusMessage = 'Could not get OAuth URL. Please ensure GMAIL_CLIENT_ID is configured or enter it via "Configure Client ID / Secret".';
      });
    }
  }

  Future<void> _exchangeCode(String code) async {
    setState(() {
      _isExchanging = true;
      _statusMessage = 'Exchanging token with Google...';
    });

    final notifier = ref.read(verivoiceProvider.notifier);
    final res = await notifier.exchangeGmailCode(
      code,
      clientId: _clientIdCtrl.text.trim().isNotEmpty ? _clientIdCtrl.text.trim() : null,
      clientSecret: _clientSecretCtrl.text.trim().isNotEmpty ? _clientSecretCtrl.text.trim() : null,
    );

    if (mounted) {
      setState(() {
        _isExchanging = false;
        if (res['ok'] == true) {
          _isSuccess = true;
          _statusMessage = 'Connected as ${res['userEmail'] ?? 'Google User'}!';
        } else {
          _isSuccess = false;
          _statusMessage = res['message'] ?? 'Authentication failed.';
        }
      });
      await _loadLabels();
    }
  }

  Future<void> _handleSaveAndSync() async {
    if (_selectedLabelIds.isEmpty) {
      setState(() {
        _statusMessage = 'Please select at least one Gmail label to sync.';
        _isSuccess = false;
      });
      return;
    }

    setState(() {
      _isSaving = true;
      _statusMessage = 'Syncing labeled emails into Knowledge Base & Project Memory...';
    });

    final labelNames = _labels
        .where((l) => _selectedLabelIds.contains(l.id))
        .map((l) => l.name)
        .toList();

    final notifier = ref.read(verivoiceProvider.notifier);
    final res = await notifier.configureGmailLabels(
      labelIds: _selectedLabelIds.toList(),
      labelNames: labelNames,
    );

    if (mounted) {
      setState(() {
        _isSaving = false;
        _isSuccess = res['ok'] == true;
        _statusMessage = res['message'] ?? 'Labels saved and synced.';
      });

      if (res['ok'] == true) {
        Future.delayed(const Duration(milliseconds: 1400), () {
          if (mounted) Navigator.pop(context, true);
        });
      }
    }
  }

  Future<void> _handleDisconnect() async {
    final notifier = ref.read(verivoiceProvider.notifier);
    await notifier.disconnectGmail();
    if (mounted) {
      Navigator.pop(context, true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final conn = widget.emailConnector;
    final isConnected = conn?.status == 'Connected' || conn?.status == 'Synced';

    return Dialog(
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580, maxHeight: 680),
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              // Header
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.all(8),
                        decoration: BoxDecoration(
                          color: const Color(0xFFEA4335).withValues(alpha: 0.12),
                          borderRadius: BorderRadius.circular(10),
                        ),
                        child: const Icon(Icons.email_outlined, color: Color(0xFFEA4335), size: 24),
                      ),
                      const SizedBox(width: 12),
                      Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Gmail Email Stream Sync',
                            style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700),
                          ),
                          Text(
                            isConnected
                                ? 'Connected: ${conn?.config?.userEmail ?? 'Authorized'} • Last Sync: ${conn?.lastSyncAt ?? 'Active'}'
                                : 'Read-only label indexing for Project Memory & Voice Hub',
                            style: TextStyle(fontSize: 12, color: Colors.grey[600]),
                          ),
                        ],
                      ),
                    ],
                  ),
                  IconButton(
                    onPressed: () => Navigator.pop(context),
                    icon: const Icon(Icons.close),
                  ),
                ],
              ),
              const Divider(height: 24),

              // Status Banner
              if (_statusMessage != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  margin: const EdgeInsets.only(bottom: 14),
                  decoration: BoxDecoration(
                    color: _isSuccess
                        ? const Color(0xFF10B981).withValues(alpha: 0.12)
                        : Colors.red.withValues(alpha: 0.12),
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Row(
                    children: [
                      Icon(
                        _isSuccess ? Icons.check_circle : Icons.info_outline,
                        size: 16,
                        color: _isSuccess ? const Color(0xFF047857) : Colors.red[800],
                      ),
                      const SizedBox(width: 8),
                      Expanded(
                        child: Text(
                          _statusMessage!,
                          style: TextStyle(
                            fontSize: 12.5,
                            color: _isSuccess ? const Color(0xFF047857) : Colors.red[900],
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

              // OAuth Sign-in or Account Info
              if (!isConnected)
                Container(
                  padding: const EdgeInsets.all(14),
                  decoration: BoxDecoration(
                    color: VeriVoiceColors.surfaceLow,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        '1. Authenticate with Google',
                        style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
                      ),
                      const SizedBox(height: 4),
                      const Text(
                        'Uses official read-only scope (https://www.googleapis.com/auth/gmail.readonly). Tokens are securely persisted in backend secrets.',
                        style: TextStyle(fontSize: 12, color: VeriVoiceColors.onSurfaceVariant),
                      ),
                      const SizedBox(height: 12),
                      Row(
                        children: [
                          FilledButton.icon(
                            onPressed: _isExchanging ? null : _handleAuthorizeGoogle,
                            icon: const Icon(Icons.account_circle, size: 16),
                            label: const Text('Sign in with Google'),
                            style: FilledButton.styleFrom(
                              backgroundColor: const Color(0xFF4285F4),
                              shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                            ),
                          ),
                          const SizedBox(width: 10),
                          OutlinedButton(
                            onPressed: () {
                              showDialog(
                                context: context,
                                builder: (ctx) => AlertDialog(
                                  title: const Text('Google OAuth Client Credentials'),
                                  content: Column(
                                    mainAxisSize: MainAxisSize.min,
                                    crossAxisAlignment: CrossAxisAlignment.start,
                                    children: [
                                      const Text(
                                        'Provide your Google Cloud OAuth 2.0 Web Client credentials. These will be saved to your VeriVoice backend:',
                                        style: TextStyle(fontSize: 12.5),
                                      ),
                                      const SizedBox(height: 12),
                                      TextField(
                                        controller: _clientIdCtrl,
                                        decoration: const InputDecoration(
                                          labelText: 'GMAIL_CLIENT_ID',
                                          hintText: 'xxxx.apps.googleusercontent.com',
                                          isDense: true,
                                        ),
                                      ),
                                      const SizedBox(height: 10),
                                      TextField(
                                        controller: _clientSecretCtrl,
                                        obscureText: true,
                                        decoration: const InputDecoration(
                                          labelText: 'GMAIL_CLIENT_SECRET',
                                          hintText: 'GOCSPX-xxxx',
                                          isDense: true,
                                        ),
                                      ),
                                    ],
                                  ),
                                  actions: [
                                    TextButton(
                                      onPressed: () => Navigator.pop(ctx),
                                      child: const Text('Cancel'),
                                    ),
                                    FilledButton(
                                      onPressed: () async {
                                        final cid = _clientIdCtrl.text.trim();
                                        final csec = _clientSecretCtrl.text.trim();
                                        if (cid.isNotEmpty && csec.isNotEmpty) {
                                          final notifier = ref.read(verivoiceProvider.notifier);
                                          final saveRes = await notifier.saveGmailConfig(
                                            clientId: cid,
                                            clientSecret: csec,
                                          );
                                          if (ctx.mounted) Navigator.pop(ctx);
                                          if (mounted) {
                                            setState(() {
                                              _isSuccess = saveRes['ok'] == true;
                                              _statusMessage = saveRes['message'] ?? 'Credentials saved.';
                                            });
                                          }
                                        } else {
                                          if (ctx.mounted) Navigator.pop(ctx);
                                        }
                                      },
                                      child: const Text('Save Credentials'),
                                    ),
                                  ],
                                ),
                              );
                            },
                            child: const Text('Configure Client ID / Secret'),
                          ),
                        ],
                      ),
                    ],
                  ),
                )
              else
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
                  decoration: BoxDecoration(
                    color: const Color(0xFF10B981).withValues(alpha: 0.08),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: const Color(0xFF10B981).withValues(alpha: 0.3)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Row(
                        children: [
                          const Icon(Icons.verified, color: Color(0xFF10B981), size: 18),
                          const SizedBox(width: 8),
                          Text(
                            'Gmail Account: ${conn?.config?.userEmail ?? 'Connected'}',
                            style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                          ),
                        ],
                      ),
                      TextButton(
                        onPressed: _handleDisconnect,
                        style: TextButton.styleFrom(foregroundColor: Colors.red),
                        child: const Text('Disconnect'),
                      ),
                    ],
                  ),
                ),

              const SizedBox(height: 14),

              // Label Checklist
              const Text(
                '2. Select Gmail Labels to Index',
                style: TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600),
              ),
              const SizedBox(height: 4),
              const Text(
                'Only emails under these labels are cleaned, indexed, and made searchable in Voice Hub and Project Memory.',
                style: TextStyle(fontSize: 12, color: VeriVoiceColors.onSurfaceVariant),
              ),
              const SizedBox(height: 8),

              Expanded(
                child: _isLoadingLabels
                    ? const Center(child: CircularProgressIndicator())
                    : _labels.isEmpty
                        ? const Center(child: Text('No labels found or not yet connected.'))
                        : Container(
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.withValues(alpha: 0.3)),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: ListView.separated(
                              itemCount: _labels.length,
                              separatorBuilder: (_, _) => const Divider(height: 1),
                              itemBuilder: (context, idx) {
                                final label = _labels[idx];
                                final isSelected = _selectedLabelIds.contains(label.id);
                                return CheckboxListTile(
                                  dense: true,
                                  value: isSelected,
                                  title: Row(
                                    children: [
                                      Icon(
                                        label.type == 'user' ? Icons.label_outline : Icons.inbox,
                                        size: 16,
                                        color: label.type == 'user'
                                            ? const Color(0xFF0052CC)
                                            : Colors.grey[700],
                                      ),
                                      const SizedBox(width: 8),
                                      Text(
                                        label.name,
                                        style: TextStyle(
                                          fontWeight: label.type == 'user'
                                              ? FontWeight.w600
                                              : FontWeight.normal,
                                        ),
                                      ),
                                    ],
                                  ),
                                  subtitle: label.messagesTotal != null
                                      ? Text('${label.messagesTotal} messages')
                                      : null,
                                  secondary: label.type == 'user'
                                      ? Container(
                                          padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 2),
                                          decoration: BoxDecoration(
                                            color: const Color(0xFF0052CC).withValues(alpha: 0.1),
                                            borderRadius: BorderRadius.circular(4),
                                          ),
                                          child: const Text(
                                            'User Label',
                                            style: TextStyle(fontSize: 10, color: Color(0xFF0052CC)),
                                          ),
                                        )
                                      : null,
                                  onChanged: (val) {
                                    setState(() {
                                      if (val == true) {
                                        _selectedLabelIds.add(label.id);
                                      } else {
                                        _selectedLabelIds.remove(label.id);
                                      }
                                    });
                                  },
                                );
                              },
                            ),
                          ),
              ),

              const SizedBox(height: 14),

              // Bottom Actions
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    '${_selectedLabelIds.length} label(s) selected',
                    style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w500),
                  ),
                  Row(
                    children: [
                      OutlinedButton(
                        onPressed: () => Navigator.pop(context),
                        child: const Text('Cancel'),
                      ),
                      const SizedBox(width: 10),
                      FilledButton.icon(
                        onPressed: _isSaving ? null : _handleSaveAndSync,
                        icon: _isSaving
                            ? const SizedBox(
                                width: 14,
                                height: 14,
                                child: CircularProgressIndicator(strokeWidth: 2, color: Colors.white),
                              )
                            : const Icon(Icons.sync, size: 16),
                        label: Text(_isSaving ? 'Syncing...' : 'Save & Sync Now'),
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFFEA4335),
                          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8)),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}
