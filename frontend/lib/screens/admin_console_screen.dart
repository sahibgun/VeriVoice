import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';

class AdminConsoleScreen extends ConsumerWidget {
  const AdminConsoleScreen({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final overview = state.adminOverview;

    if (overview == null) {
      return Center(
        child: FilledButton(
          onPressed: notifier.loadAdminOverview,
          child: const Text('Load Admin Governance Console'),
        ),
      );
    }

    final cogs = overview['cogs'] as Map<String, dynamic>? ?? {};
    final logs = List<Map<String, dynamic>>.from(
      overview['audit_logs'] as List? ?? [],
    );
    final users = List<Map<String, dynamic>>.from(
      overview['users'] as List? ?? [],
    );

    return SingleChildScrollView(
      padding: const EdgeInsets.all(24),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Admin Connector & Governance Console',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Gemini Enterprise connector health, zero-leak RBAC audit logs, SSO lifecycle & pod AI COGS.',
                    style: TextStyle(
                      fontSize: 13,
                      color: VeriVoiceColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              IconButton(
                onPressed: notifier.loadAdminOverview,
                icon: const Icon(Icons.refresh),
              ),
            ],
          ),
          const SizedBox(height: 18),

          // Pod AI COGS Monitor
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
                    const Text(
                      'Pod AI COGS Budget Monitor',
                      style:
                          TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                    ),
                    Text(
                      '\$${cogs['monthlySpendUsd']} / \$${cogs['monthlyCapUsd']} (${cogs['utilizationPct']}%)',
                      style: monoCodeStyle.copyWith(
                        fontWeight: FontWeight.w700,
                        color: VeriVoiceColors.primaryContainer,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                LinearProgressIndicator(
                  value: ((cogs['utilizationPct'] as num? ?? 0) / 100)
                      .clamp(0.0, 1.0),
                  minHeight: 8,
                  borderRadius: BorderRadius.circular(999),
                ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Connector Health Controls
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
                const Text(
                  'Gemini Enterprise Connector Health',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                for (final c in state.connectors)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(c.name),
                    subtitle: Text('${c.provider} • ${c.indexedCount} items'),
                    trailing: DropdownButton<String>(
                      value: c.status,
                      items: const [
                        DropdownMenuItem(
                            value: 'Connected', child: Text('Connected')),
                        DropdownMenuItem(value: 'Synced', child: Text('Synced')),
                        DropdownMenuItem(
                            value: 'Degraded', child: Text('Degraded')),
                        DropdownMenuItem(
                            value: 'ReauthRequired',
                            child: Text('ReauthRequired')),
                      ],
                      onChanged: (v) {
                        if (v != null) {
                          notifier.updateConnectorStatus(c.id, v);
                        }
                      },
                    ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // SSO User Lifecycle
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
                const Text(
                  'Corporate SSO Users & Immediate Revocation',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 8),
                for (final u in users)
                  ListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text('${u['name']} (${u['role']})'),
                    subtitle: Text(
                      '${u['email']} • Repos: ${(u['allowed_repos'] as List).join(', ')}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    trailing: u['user_id'] == state.user?.userId
                        ? const Text('Current Admin')
                        : (u['active'] as bool? ?? true)
                            ? OutlinedButton(
                                onPressed: () => notifier
                                    .revokeUserSso(u['user_id'] as String),
                                child: const Text('Revoke SSO'),
                              )
                            : FilledButton(
                                onPressed: () => notifier
                                    .restoreUserSso(u['user_id'] as String),
                                child: const Text('Restore'),
                              ),
                  ),
              ],
            ),
          ),
          const SizedBox(height: 16),

          // Audit Log Table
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
                const Text(
                  'RBAC & Security Audit Logs',
                  style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                ),
                const SizedBox(height: 10),
                for (final log in logs.take(15))
                  Container(
                    padding: const EdgeInsets.symmetric(vertical: 8),
                    decoration: BoxDecoration(
                      border: Border(
                        bottom: BorderSide(
                          color: VeriVoiceColors.outlineVariant
                              .withValues(alpha: 0.25),
                        ),
                      ),
                    ),
                    child: Row(
                      children: [
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 6, vertical: 2),
                          decoration: BoxDecoration(
                            color: log['rbac_status'] == 'Blocked'
                                ? VeriVoiceColors.rose50
                                : VeriVoiceColors.emerald50,
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            log['rbac_status'] as String? ?? 'Allowed',
                            style: monoCodeStyle.copyWith(
                              fontSize: 10,
                              color: log['rbac_status'] == 'Blocked'
                                  ? VeriVoiceColors.rose700
                                  : VeriVoiceColors.emerald700,
                            ),
                          ),
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            '${log['user_email']} (${log['action_category']}): ${log['summary']}',
                            style: const TextStyle(fontSize: 12),
                          ),
                        ),
                        Text(
                          '\$${log['token_cost_estimate']}',
                          style: monoCodeStyle.copyWith(fontSize: 11),
                        ),
                      ],
                    ),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}
