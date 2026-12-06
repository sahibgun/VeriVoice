import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class JiraConnectModal extends ConsumerStatefulWidget {
  final ConnectorStatus? jiraConnector;

  const JiraConnectModal({super.key, this.jiraConnector});

  @override
  ConsumerState<JiraConnectModal> createState() => _JiraConnectModalState();
}

class _JiraConnectModalState extends ConsumerState<JiraConnectModal> {
  final _formKey = GlobalKey<FormState>();
  late TextEditingController _hostCtrl;
  late TextEditingController _emailCtrl;
  late TextEditingController _tokenCtrl;
  late TextEditingController _projectKeyCtrl;

  bool _obscureToken = true;
  bool _testingConnection = false;
  bool _saving = false;
  bool _syncing = false;
  String? _statusMessage;
  bool _statusIsSuccess = false;

  @override
  void initState() {
    super.initState();
    final cfg = widget.jiraConnector?.config;
    _hostCtrl = TextEditingController(text: cfg?.host ?? '');
    _emailCtrl = TextEditingController(text: cfg?.email ?? '');
    _tokenCtrl = TextEditingController(text: cfg?.hasToken == true ? '••••••••••••••••' : '');
    _projectKeyCtrl = TextEditingController(text: cfg?.projectKey ?? 'PROJ');
  }

  @override
  void dispose() {
    _hostCtrl.dispose();
    _emailCtrl.dispose();
    _tokenCtrl.dispose();
    _projectKeyCtrl.dispose();
    super.dispose();
  }

  Future<void> _testConnection() async {
    if (_hostCtrl.text.trim().isEmpty || _emailCtrl.text.trim().isEmpty) {
      setState(() {
        _statusMessage = 'Please enter your Jira Domain and Email address.';
        _statusIsSuccess = false;
      });
      return;
    }

    setState(() {
      _testingConnection = true;
      _statusMessage = null;
    });

    final notifier = ref.read(verivoiceProvider.notifier);
    final isMasked = _tokenCtrl.text.trim().startsWith('•');
    final res = await notifier.testJiraConnection(
      host: _hostCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      apiToken: isMasked ? null : _tokenCtrl.text.trim(),
    );

    setState(() {
      _testingConnection = false;
      _statusIsSuccess = res['ok'] == true;
      _statusMessage = (res['message'] as String?) ??
          (res['ok'] == true ? 'Connection successful!' : 'Connection test failed.');
    });
  }

  Future<void> _saveAndSync() async {
    if (!_formKey.currentState!.validate()) return;

    final isMasked = _tokenCtrl.text.trim().startsWith('•');
    if (isMasked && widget.jiraConnector?.config?.hasToken != true) {
      setState(() {
        _statusMessage = 'Please provide an Atlassian API Token.';
        _statusIsSuccess = false;
      });
      return;
    }

    setState(() {
      _saving = true;
      _statusMessage = null;
    });

    final notifier = ref.read(verivoiceProvider.notifier);
    final configRes = await notifier.configureJira(
      host: _hostCtrl.text.trim(),
      email: _emailCtrl.text.trim(),
      apiToken: isMasked ? '' : _tokenCtrl.text.trim(),
      projectKey: _projectKeyCtrl.text.trim().toUpperCase(),
    );

    if (configRes['ok'] != true) {
      setState(() {
        _saving = false;
        _statusIsSuccess = false;
        _statusMessage = configRes['message'] ?? 'Failed to configure Jira.';
      });
      return;
    }

    setState(() {
      _saving = false;
      _syncing = true;
      _statusMessage = 'Credentials saved! Syncing sprints and issues...';
      _statusIsSuccess = true;
    });

    final syncRes = await notifier.syncJiraProject(_projectKeyCtrl.text.trim().toUpperCase());

    setState(() {
      _syncing = false;
      _statusIsSuccess = syncRes['ok'] == true;
      _statusMessage = syncRes['message'] ?? 'Sync finished.';
    });

    if (syncRes['ok'] == true) {
      await Future.delayed(const Duration(milliseconds: 1200));
      if (mounted) Navigator.of(context).pop(true);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isConnected = widget.jiraConnector?.status == 'Connected' ||
        widget.jiraConnector?.status == 'Synced';

    return Dialog(
      backgroundColor: VeriVoiceColors.surfaceLowest,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
      insetPadding: const EdgeInsets.symmetric(horizontal: 20, vertical: 24),
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 580),
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(28),
          child: Form(
            key: _formKey,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Container(
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: const Color(0xFF0052CC).withValues(alpha: 0.12),
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: const Icon(Icons.hub_outlined, color: Color(0xFF0052CC), size: 28),
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Connect Jira Cloud',
                            style: TextStyle(
                              fontSize: 20,
                              fontWeight: FontWeight.w700,
                              color: VeriVoiceColors.onSurface,
                            ),
                          ),
                          const SizedBox(height: 2),
                          Text(
                            isConnected
                                ? 'Connected & ready to sync sprints and stories'
                                : 'Link your Atlassian Jira Cloud workspace with API Token',
                            style: TextStyle(
                              fontSize: 13,
                              color: VeriVoiceColors.onSurfaceVariant,
                            ),
                          ),
                        ],
                      ),
                    ),
                    IconButton(
                      icon: const Icon(Icons.close, color: VeriVoiceColors.onSurfaceVariant),
                      onPressed: () => Navigator.of(context).pop(),
                    ),
                  ],
                ),
                const SizedBox(height: 22),

                // Helpful callout banner
                Container(
                  padding: const EdgeInsets.all(12),
                  decoration: BoxDecoration(
                    color: VeriVoiceColors.surfaceLow,
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(
                      color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
                    ),
                  ),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Icon(Icons.info_outline, size: 18, color: VeriVoiceColors.secondary),
                      const SizedBox(width: 10),
                      Expanded(
                        child: Text(
                          'You can generate an Atlassian API token at id.atlassian.com/manage-profile/security/api-tokens.',
                          style: TextStyle(
                            fontSize: 12.5,
                            color: VeriVoiceColors.onSurfaceVariant,
                            height: 1.35,
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(height: 20),

                // Host field
                const Text(
                  'Jira Host / Domain',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _hostCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. acme.atlassian.net',
                    prefixIcon: const Icon(Icons.language, size: 20),
                    filled: true,
                    fillColor: VeriVoiceColors.surfaceLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Jira host is required';
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Email field
                const Text(
                  'Atlassian Account Email',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _emailCtrl,
                  decoration: InputDecoration(
                    hintText: 'e.g. your-email@company.com',
                    prefixIcon: const Icon(Icons.alternate_email, size: 20),
                    filled: true,
                    fillColor: VeriVoiceColors.surfaceLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Email is required';
                    if (!v.contains('@')) return 'Enter a valid email address';
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // API Token field
                const Text(
                  'Atlassian API Token',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _tokenCtrl,
                  obscureText: _obscureToken,
                  decoration: InputDecoration(
                    hintText: 'Paste token here',
                    prefixIcon: const Icon(Icons.key, size: 20),
                    suffixIcon: IconButton(
                      icon: Icon(
                        _obscureToken ? Icons.visibility_outlined : Icons.visibility_off_outlined,
                        size: 20,
                      ),
                      onPressed: () => setState(() => _obscureToken = !_obscureToken),
                    ),
                    filled: true,
                    fillColor: VeriVoiceColors.surfaceLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'API token is required';
                    return null;
                  },
                ),
                const SizedBox(height: 16),

                // Project Key field
                const Text(
                  'Default Project Key / Board',
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 6),
                TextFormField(
                  controller: _projectKeyCtrl,
                  textCapitalization: TextCapitalization.characters,
                  decoration: InputDecoration(
                    hintText: 'e.g. PROJ, DEV, SCRUM',
                    prefixIcon: const Icon(Icons.folder_special_outlined, size: 20),
                    filled: true,
                    fillColor: VeriVoiceColors.surfaceLow,
                    border: OutlineInputBorder(
                      borderRadius: BorderRadius.circular(10),
                      borderSide: BorderSide.none,
                    ),
                  ),
                  validator: (v) {
                    if (v == null || v.trim().isEmpty) return 'Project Key is required';
                    return null;
                  },
                ),
                const SizedBox(height: 18),

                // Status feedback banner
                if (_statusMessage != null)
                  Container(
                    margin: const EdgeInsets.only(bottom: 16),
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: _statusIsSuccess
                          ? const Color(0xFF10B981).withValues(alpha: 0.12)
                          : const Color(0xFFEF4444).withValues(alpha: 0.12),
                      borderRadius: BorderRadius.circular(10),
                      border: Border.all(
                        color: _statusIsSuccess
                            ? const Color(0xFF10B981).withValues(alpha: 0.4)
                            : const Color(0xFFEF4444).withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      children: [
                        Icon(
                          _statusIsSuccess ? Icons.check_circle_outline : Icons.error_outline,
                          size: 20,
                          color: _statusIsSuccess ? const Color(0xFF10B981) : const Color(0xFFEF4444),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            _statusMessage!,
                            style: TextStyle(
                              fontSize: 13,
                              color: _statusIsSuccess ? const Color(0xFF047857) : const Color(0xFFB91C1C),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),

                // Action buttons
                Row(
                  children: [
                    OutlinedButton.icon(
                      onPressed: (_testingConnection || _saving || _syncing) ? null : _testConnection,
                      icon: _testingConnection
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(strokeWidth: 2),
                            )
                          : const Icon(Icons.network_check, size: 18),
                      label: Text(_testingConnection ? 'Testing...' : 'Test Connection'),
                      style: OutlinedButton.styleFrom(
                        padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                    const Spacer(),
                    if (isConnected) ...[
                      TextButton.icon(
                        onPressed: (_saving || _syncing)
                            ? null
                            : () async {
                                final confirm = await showDialog<bool>(
                                  context: context,
                                  builder: (ctx) => AlertDialog(
                                    title: const Text('Disconnect Jira?'),
                                    content: const Text(
                                        'This will remove stored credentials and stop syncing Jira stories.'),
                                    actions: [
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(false),
                                        child: const Text('Cancel'),
                                      ),
                                      TextButton(
                                        onPressed: () => Navigator.of(ctx).pop(true),
                                        child: const Text('Disconnect', style: TextStyle(color: Colors.red)),
                                      ),
                                    ],
                                  ),
                                );
                                if (confirm == true) {
                                  await ref.read(verivoiceProvider.notifier).disconnectJira();
                                  if (context.mounted) Navigator.of(context).pop();
                                }
                              },
                        icon: const Icon(Icons.link_off, size: 18, color: Colors.red),
                        label: const Text('Disconnect', style: TextStyle(color: Colors.red)),
                      ),
                      const SizedBox(width: 8),
                    ],
                    FilledButton.icon(
                      onPressed: (_saving || _syncing) ? null : _saveAndSync,
                      icon: (_saving || _syncing)
                          ? const SizedBox(
                              width: 16,
                              height: 16,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.sync, size: 18),
                      label: Text(
                        _syncing
                            ? 'Syncing...'
                            : _saving
                                ? 'Saving...'
                                : isConnected
                                    ? 'Sync Board'
                                    : 'Connect & Sync',
                      ),
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF0052CC),
                        padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 12),
                        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10)),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
