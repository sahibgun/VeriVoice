import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'core/state/verivoice_providers.dart';
import 'core/theme/verivoice_theme.dart';
import 'screens/admin_console_screen.dart';
import 'screens/notes_reports_screen.dart';
import 'screens/onboarding_screen.dart';
import 'screens/project_memory_screen.dart';
import 'screens/settings_screen.dart';
import 'screens/sprint_audits_screen.dart';
import 'screens/sso_login_screen.dart';
import 'screens/story_detail_screen.dart';
import 'screens/voice_hub_screen.dart';
import 'widgets/verivoice_shell.dart';

void main() {
  runApp(const ProviderScope(child: VeriVoiceApp()));
}

class VeriVoiceApp extends ConsumerWidget {
  const VeriVoiceApp({super.key});

  @override
  Widget build(BuildContext context, WidgetRef ref) {
    final state = ref.watch(verivoiceProvider);

    Widget home;
    if (state.user == null || state.sessionExpired) {
      home = const SsoLoginScreen();
    } else if (!state.onboardingCompleted) {
      home = const OnboardingScreen();
    } else {
      final Widget content = switch (state.activeSection) {
        AppSection.voiceHub => const VoiceHubScreen(),
        AppSection.tasksAndAudits => state.selectedStoryKey != null
            ? StoryDetailScreen(issueKey: state.selectedStoryKey!)
            : const SprintAuditsScreen(),
        AppSection.projectMemory => const ProjectMemoryScreen(),
        AppSection.notesAndReports => const NotesReportsScreen(),
        AppSection.settings => const SettingsScreen(),
        AppSection.adminConsole => const AdminConsoleScreen(),
      };
      home = VeriVoiceShell(child: content);
    }

    return MaterialApp(
      title: 'VeriVoice — Enterprise Knowledge & Decision Agent',
      debugShowCheckedModeBanner: false,
      theme: buildVeriVoiceTheme(),
      home: home,
    );
  }
}