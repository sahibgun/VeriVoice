import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';
import 'voice_console_bar.dart';

class VeriVoiceShell extends ConsumerStatefulWidget {
  final Widget child;

  const VeriVoiceShell({super.key, required this.child});

  @override
  ConsumerState<VeriVoiceShell> createState() => _VeriVoiceShellState();
}

class _VeriVoiceShellState extends ConsumerState<VeriVoiceShell> {
  final TextEditingController _topSearchCtrl = TextEditingController();

  @override
  void dispose() {
    _topSearchCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final width = MediaQuery.sizeOf(context).width;
    final isDesktop = width >= 1024;
    final user = state.user!;
    final isAdmin = user.role == 'Admin';
    final headsetOn = user.audioPrefs.headsetConnected;
    final autoMute = user.audioPrefs.autoMuteWithoutHeadset;

    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyK, meta: true): () =>
            openSilentTextDialog(context, ref),
        const SingleActivator(LogicalKeyboardKey.keyK, control: true): () =>
            openSilentTextDialog(context, ref),
        const SingleActivator(LogicalKeyboardKey.space, alt: true): () {
          if (state.isListening) {
            notifier.stopPushToTalkAndExecute();
          } else {
            notifier.startPushToTalk();
          }
        },
      },
      child: Focus(
        autofocus: true,
        child: Scaffold(
          backgroundColor: VeriVoiceColors.surface,
          body: isDesktop
              ? Row(
                  children: [
                    _DesktopSidebar(
                      user: user,
                      connectors: state.connectors,
                      activeSection: state.activeSection,
                      pendingCount: state.pendingActionsCount,
                      isAdmin: isAdmin,
                      onSelect: (s) => notifier.navigateTo(s),
                    ),
                    Expanded(
                      child: Column(
                        children: [
                          _DesktopTopBar(
                            user: user,
                            activeSprintName: state.sprints.isNotEmpty
                                ? state.sprints
                                    .firstWhere(
                                      (s) => s.sprintId == state.activeSprintId,
                                      orElse: () => state.sprints.first,
                                    )
                                    .name
                                : 'Active Sprint',
                            searchController: _topSearchCtrl,
                            onSearchSubmit: (q) {
                              if (q.trim().isNotEmpty) {
                                notifier.navigateTo(AppSection.voiceHub);
                                notifier.submitVoiceOrTextQuery(q);
                                _topSearchCtrl.clear();
                              }
                            },
                            onSignOut: () => notifier.signOut(),
                            onOpenSettings: () =>
                                notifier.navigateTo(AppSection.settings),
                          ),
                          if (state.errorBanner != null)
                            _ErrorStrip(message: state.errorBanner!),
                          if (state.liveAcknowledgment != null)
                            _LiveAckStrip(ack: state.liveAcknowledgment!),
                          Expanded(child: widget.child),
                        ],
                      ),
                    ),
                  ],
                )
              : Stack(
                  children: [
                    Column(
                      children: [
                        _MobileTopBar(
                          headsetConnected: headsetOn,
                          autoMute: autoMute,
                          sprintName: state.sprints.isNotEmpty
                              ? state.sprints
                                  .firstWhere(
                                    (s) => s.sprintId == state.activeSprintId,
                                    orElse: () => state.sprints.first,
                                  )
                                  .name
                                  .split(':')
                                  .first
                              : 'Active Sprint',
                          onOpenSettings: () =>
                              notifier.navigateTo(AppSection.settings),
                          onSignOut: () => notifier.signOut(),
                        ),
                        if (state.errorBanner != null)
                          _ErrorStrip(message: state.errorBanner!),
                        if (state.liveAcknowledgment != null)
                          _LiveAckStrip(ack: state.liveAcknowledgment!),
                        Expanded(
                          child: Padding(
                            padding: EdgeInsets.only(
                              bottom: state.activeSection == AppSection.voiceHub
                                  ? 100
                                  : 0,
                            ),
                            child: widget.child,
                          ),
                        ),
                      ],
                    ),
                    if (state.activeSection == AppSection.voiceHub)
                      Positioned(
                        left: 12,
                        right: 12,
                        bottom: 10,
                        child: Center(
                          child: ConstrainedBox(
                            constraints: const BoxConstraints(maxWidth: 460),
                            child: const VoiceConsoleBar(),
                          ),
                        ),
                      ),
                  ],
                ),
          bottomNavigationBar: isDesktop
              ? null
              : _MobileBottomNav(
                  activeSection: state.activeSection,
                  pendingCount: state.pendingActionsCount,
                  onSelect: (s) => notifier.navigateTo(s),
                ),
        ),
      ),
    );
  }
}

class _DesktopSidebar extends StatelessWidget {
  final UserProfile user;
  final List<ConnectorStatus> connectors;
  final AppSection activeSection;
  final int pendingCount;
  final bool isAdmin;
  final void Function(AppSection) onSelect;

  const _DesktopSidebar({
    required this.user,
    required this.connectors,
    required this.activeSection,
    required this.pendingCount,
    required this.isAdmin,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      width: 224,
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLowest,
        border: Border(
          right: BorderSide(
            color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      child: Column(
        children: [
          // Brand Header
          Container(
            height: 56,
            padding: const EdgeInsets.symmetric(horizontal: 14),
            decoration: BoxDecoration(
              border: Border(
                bottom: BorderSide(
                  color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.25),
                ),
              ),
            ),
            child: Row(
              children: [
                Container(
                  width: 30,
                  height: 30,
                  decoration: BoxDecoration(
                    color: VeriVoiceColors.primaryContainer,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: const Icon(
                    Icons.graphic_eq,
                    color: Colors.white,
                    size: 18,
                  ),
                ),
                const SizedBox(width: 10),
                const Expanded(
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'VeriVoice',
                        style: TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w700,
                          color: VeriVoiceColors.onSurface,
                        ),
                      ),
                      Text(
                        'Decision Intelligence',
                        style: TextStyle(
                          fontSize: 10,
                          color: VeriVoiceColors.onSurfaceVariant,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Workspace Navigation
          Expanded(
            child: ListView(
              padding: const EdgeInsets.all(10),
              children: [
                const Padding(
                  padding: EdgeInsets.symmetric(horizontal: 8, vertical: 6),
                  child: Text(
                    'WORKSPACE',
                    style: TextStyle(
                      fontSize: 10,
                      fontWeight: FontWeight.w700,
                      letterSpacing: 0.8,
                      color: VeriVoiceColors.outline,
                    ),
                  ),
                ),
                _NavTile(
                  icon: Icons.graphic_eq,
                  label: 'Voice Hub',
                  selected: activeSection == AppSection.voiceHub,
                  onTap: () => onSelect(AppSection.voiceHub),
                ),
                _NavTile(
                  icon: Icons.fact_check_outlined,
                  label: 'Tasks & Audits',
                  selected: activeSection == AppSection.tasksAndAudits,
                  onTap: () => onSelect(AppSection.tasksAndAudits),
                ),
                _NavTile(
                  icon: Icons.psychology_outlined,
                  label: 'Project Memory',
                  selected: activeSection == AppSection.projectMemory,
                  onTap: () => onSelect(AppSection.projectMemory),
                ),
                _NavTile(
                  icon: Icons.task_alt_outlined,
                  label: 'Notes & Reports',
                  badgeCount: pendingCount,
                  selected: activeSection == AppSection.notesAndReports,
                  onTap: () => onSelect(AppSection.notesAndReports),
                ),
                _NavTile(
                  icon: Icons.settings_outlined,
                  label: 'Settings',
                  selected: activeSection == AppSection.settings,
                  onTap: () => onSelect(AppSection.settings),
                ),
                if (isAdmin) ...[
                  const Divider(height: 20),
                  _NavTile(
                    icon: Icons.admin_panel_settings_outlined,
                    label: 'Admin Console',
                    selected: activeSection == AppSection.adminConsole,
                    onTap: () => onSelect(AppSection.adminConsole),
                  ),
                ],
              ],
            ),
          ),

          // Connected Silos Footer
          Container(
            padding: const EdgeInsets.all(12),
            decoration: BoxDecoration(
              color: VeriVoiceColors.surfaceLow.withValues(alpha: 0.6),
              border: Border(
                top: BorderSide(
                  color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.25),
                ),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Text(
                      'CONNECTED SILOS',
                      style: TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: VeriVoiceColors.outline,
                        letterSpacing: 0.6,
                      ),
                    ),
                    CircleAvatar(
                      radius: 3.5,
                      backgroundColor: VeriVoiceColors.emerald600,
                    ),
                  ],
                ),
                const SizedBox(height: 8),
                for (final c in connectors)
                  Container(
                    margin: const EdgeInsets.only(bottom: 6),
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 5),
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.surfaceLowest,
                      borderRadius: BorderRadius.circular(6),
                      border: Border.all(
                        color: VeriVoiceColors.outlineVariant
                            .withValues(alpha: 0.4),
                      ),
                    ),
                    child: Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          c.name,
                          style: const TextStyle(
                            fontSize: 11,
                            fontWeight: FontWeight.w500,
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 5, vertical: 1),
                          decoration: BoxDecoration(
                            color: c.status == 'Disconnected'
                                ? Colors.grey.withValues(alpha: 0.15)
                                : (c.status == 'ReauthRequired'
                                    ? VeriVoiceColors.rose50
                                    : VeriVoiceColors.emerald50),
                            borderRadius: BorderRadius.circular(4),
                          ),
                          child: Text(
                            c.status,
                            style: monoCodeStyle.copyWith(
                              fontSize: 10,
                              color: c.status == 'Disconnected'
                                  ? Colors.grey[700]
                                  : (c.status == 'ReauthRequired'
                                      ? VeriVoiceColors.rose700
                                      : VeriVoiceColors.emerald700),
                            ),
                          ),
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

class _NavTile extends StatelessWidget {
  final IconData icon;
  final String label;
  final bool selected;
  final int badgeCount;
  final VoidCallback onTap;

  const _NavTile({
    required this.icon,
    required this.label,
    required this.selected,
    this.badgeCount = 0,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 3),
      child: Material(
        color: selected ? VeriVoiceColors.primaryContainer : Colors.transparent,
        borderRadius: BorderRadius.circular(8),
        child: InkWell(
          borderRadius: BorderRadius.circular(8),
          onTap: onTap,
          child: Container(
            constraints: const BoxConstraints(minHeight: 42),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
            child: Row(
              children: [
                Icon(
                  icon,
                  size: 18,
                  color: selected
                      ? Colors.white
                      : VeriVoiceColors.onSurfaceVariant,
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Text(
                    label,
                    overflow: TextOverflow.ellipsis,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
                      color: selected
                          ? Colors.white
                          : VeriVoiceColors.onSurfaceVariant,
                    ),
                  ),
                ),
                if (badgeCount > 0)
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                    decoration: BoxDecoration(
                      color: selected
                          ? Colors.white.withValues(alpha: 0.25)
                          : VeriVoiceColors.primaryContainer,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      '$badgeCount',
                      style: const TextStyle(
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: Colors.white,
                      ),
                    ),
                  ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _DesktopTopBar extends StatelessWidget {
  final UserProfile user;
  final String activeSprintName;
  final TextEditingController searchController;
  final void Function(String) onSearchSubmit;
  final VoidCallback onSignOut;
  final VoidCallback onOpenSettings;

  const _DesktopTopBar({
    required this.user,
    required this.activeSprintName,
    required this.searchController,
    required this.onSearchSubmit,
    required this.onSignOut,
    required this.onOpenSettings,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      height: 56,
      padding: const EdgeInsets.symmetric(horizontal: 20),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surfaceLowest.withValues(alpha: 0.94),
        border: Border(
          bottom: BorderSide(
            color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.4),
          ),
        ),
      ),
      child: Row(
        children: [
          const Icon(Icons.view_kanban_outlined,
              size: 18, color: VeriVoiceColors.outline),
          const SizedBox(width: 8),
          Text(
            activeSprintName,
            style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w600,
                color: VeriVoiceColors.onSurface),
          ),
          const SizedBox(width: 14),
          Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(
              color: VeriVoiceColors.emerald50,
              borderRadius: BorderRadius.circular(999),
              border: Border.all(
                  color: VeriVoiceColors.emerald600.withValues(alpha: 0.3)),
            ),
            child: const Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                CircleAvatar(
                    radius: 3, backgroundColor: VeriVoiceColors.emerald600),
                SizedBox(width: 5),
                Text(
                  'RBAC Active',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: VeriVoiceColors.emerald700,
                  ),
                ),
              ],
            ),
          ),
          const Spacer(),
          // Global Search / Voice Command Bar
          SizedBox(
            width: 310,
            height: 36,
            child: TextField(
              controller: searchController,
              onSubmitted: onSearchSubmit,
              style: const TextStyle(fontSize: 13),
              decoration: InputDecoration(
                hintText: 'Search decisions or ask voice agent...',
                hintStyle: const TextStyle(
                    fontSize: 12, color: VeriVoiceColors.outline),
                prefixIcon: const Icon(Icons.mic_none,
                    size: 18, color: VeriVoiceColors.outline),
                suffixIcon: Container(
                  margin: const EdgeInsets.all(6),
                  padding: const EdgeInsets.symmetric(horizontal: 5),
                  decoration: BoxDecoration(
                    color: VeriVoiceColors.surfaceLowest,
                    border: Border.all(color: VeriVoiceColors.outlineVariant),
                    borderRadius: BorderRadius.circular(4),
                  ),
                  alignment: Alignment.center,
                  width: 34,
                  child: Text('⌘K',
                      style: monoCodeStyle.copyWith(
                          fontSize: 10, color: VeriVoiceColors.outline)),
                ),
                filled: true,
                fillColor: VeriVoiceColors.surfaceLow,
                contentPadding: const EdgeInsets.symmetric(vertical: 0),
              ),
            ),
          ),
          const SizedBox(width: 12),
          PopupMenuButton<String>(
            tooltip: '${user.name} (${user.role})',
            onSelected: (value) {
              if (value == 'settings') onOpenSettings();
              if (value == 'logout') onSignOut();
            },
            itemBuilder: (_) => [
              PopupMenuItem(
                enabled: false,
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(user.name,
                        style: const TextStyle(
                            fontWeight: FontWeight.w600,
                            color: VeriVoiceColors.onSurface)),
                    Text('${user.role} • ${user.email}',
                        style: const TextStyle(fontSize: 11)),
                  ],
                ),
              ),
              const PopupMenuDivider(),
              const PopupMenuItem(value: 'settings', child: Text('Settings')),
              const PopupMenuItem(value: 'logout', child: Text('Sign Out SSO')),
            ],
            child: Container(
              padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
              decoration: BoxDecoration(
                color: VeriVoiceColors.surfaceLow,
                borderRadius: BorderRadius.circular(999),
              ),
              child: Row(
                children: [
                  CircleAvatar(
                    radius: 14,
                    backgroundColor: VeriVoiceColors.primaryContainer,
                    child: Text(
                      user.name.substring(0, 1),
                      style: const TextStyle(
                          color: Colors.white,
                          fontSize: 12,
                          fontWeight: FontWeight.w700),
                    ),
                  ),
                  const SizedBox(width: 6),
                  Text(
                    user.role,
                    style: const TextStyle(
                        fontSize: 12, fontWeight: FontWeight.w600),
                  ),
                  const Icon(Icons.expand_more, size: 16),
                ],
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MobileTopBar extends StatelessWidget {
  final String sprintName;
  final bool headsetConnected;
  final bool autoMute;
  final VoidCallback onOpenSettings;
  final VoidCallback onSignOut;

  const _MobileTopBar({
    required this.sprintName,
    required this.headsetConnected,
    required this.autoMute,
    required this.onOpenSettings,
    required this.onSignOut,
  });

  @override
  Widget build(BuildContext context) {
    final privacyMuted = autoMute && !headsetConnected;
    return Container(
      height: 60,
      padding: const EdgeInsets.symmetric(horizontal: 16),
      decoration: BoxDecoration(
        color: VeriVoiceColors.surface.withValues(alpha: 0.94),
        border: Border(
          bottom: BorderSide(
            color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.35),
          ),
        ),
      ),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Column(
            mainAxisAlignment: MainAxisAlignment.center,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              const Text(
                'PROJECT',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: VeriVoiceColors.onSurfaceVariant,
                ),
              ),
              Text(
                sprintName,
                style: const TextStyle(
                  fontSize: 15,
                  fontWeight: FontWeight.w600,
                  color: VeriVoiceColors.onSurface,
                ),
              ),
            ],
          ),
          Row(
            children: [
              Container(
                padding:
                    const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
                decoration: BoxDecoration(
                  color: privacyMuted
                      ? VeriVoiceColors.amber50
                      : VeriVoiceColors.secondaryContainer,
                  borderRadius: BorderRadius.circular(999),
                ),
                child: Row(
                  children: [
                    Icon(
                      privacyMuted ? Icons.volume_off : Icons.headset_mic,
                      size: 14,
                      color: privacyMuted
                          ? VeriVoiceColors.amber800
                          : VeriVoiceColors.primaryContainer,
                    ),
                    const SizedBox(width: 4),
                    Text(
                      privacyMuted ? 'Auto-Muted' : 'Headset On',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: privacyMuted
                            ? VeriVoiceColors.amber800
                            : VeriVoiceColors.onSecondaryContainer,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 6),
              PopupMenuButton<String>(
                icon: const CircleAvatar(
                  radius: 15,
                  backgroundColor: VeriVoiceColors.primaryContainer,
                  child: Icon(Icons.person, size: 17, color: Colors.white),
                ),
                onSelected: (v) {
                  if (v == 'settings') onOpenSettings();
                  if (v == 'logout') onSignOut();
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'settings', child: Text('Settings')),
                  PopupMenuItem(value: 'logout', child: Text('Sign Out')),
                ],
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MobileBottomNav extends StatelessWidget {
  final AppSection activeSection;
  final int pendingCount;
  final void Function(AppSection) onSelect;

  const _MobileBottomNav({
    required this.activeSection,
    required this.pendingCount,
    required this.onSelect,
  });

  @override
  Widget build(BuildContext context) {
    final idx = switch (activeSection) {
      AppSection.voiceHub => 0,
      AppSection.tasksAndAudits => 1,
      AppSection.projectMemory => 2,
      AppSection.notesAndReports => 3,
      _ => 1,
    };

    return NavigationBar(
      selectedIndex: idx,
      backgroundColor: VeriVoiceColors.surfaceLowest,
      indicatorColor: VeriVoiceColors.primaryFixed,
      onDestinationSelected: (i) {
        switch (i) {
          case 0:
            onSelect(AppSection.voiceHub);
          case 1:
            onSelect(AppSection.tasksAndAudits);
          case 2:
            onSelect(AppSection.projectMemory);
          case 3:
            onSelect(AppSection.notesAndReports);
        }
      },
      destinations: [
        const NavigationDestination(
          icon: Icon(Icons.graphic_eq),
          label: 'Voice',
        ),
        const NavigationDestination(
          icon: Icon(Icons.checklist),
          label: 'Tasks',
        ),
        const NavigationDestination(
          icon: Icon(Icons.psychology_outlined),
          label: 'Memory',
        ),
        NavigationDestination(
          icon: Badge(
            isLabelVisible: pendingCount > 0,
            label: Text('$pendingCount'),
            child: const Icon(Icons.bolt),
          ),
          label: 'Actions',
        ),
      ],
    );
  }
}

class _ErrorStrip extends StatelessWidget {
  final String message;

  const _ErrorStrip({required this.message});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: VeriVoiceColors.errorContainer,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const Icon(Icons.error_outline,
              size: 18, color: VeriVoiceColors.onErrorContainer),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              message,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w500,
                color: VeriVoiceColors.onErrorContainer,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _LiveAckStrip extends StatelessWidget {
  final String ack;

  const _LiveAckStrip({required this.ack});

  @override
  Widget build(BuildContext context) {
    return Container(
      width: double.infinity,
      color: VeriVoiceColors.primaryFixed,
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 8),
      child: Row(
        children: [
          const SizedBox(
            width: 14,
            height: 14,
            child: CircularProgressIndicator(strokeWidth: 2),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: Text(
              ack,
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.w600,
                color: VeriVoiceColors.onPrimaryFixed,
              ),
            ),
          ),
        ],
      ),
    );
  }
}
