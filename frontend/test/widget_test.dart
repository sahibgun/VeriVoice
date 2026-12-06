import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:verivoice_app/core/models/models.dart';
import 'package:verivoice_app/core/state/verivoice_providers.dart';
import 'package:verivoice_app/core/theme/verivoice_theme.dart';
import 'package:verivoice_app/main.dart';
import 'package:verivoice_app/widgets/pipeline_stepper.dart';
import 'package:verivoice_app/widgets/status_badges.dart';

class _FakeController extends VeriVoiceController {
  @override
  VeriVoiceState build() {
    return VeriVoiceState(
      personas: const [
        SsoPersona(
          userId: 'u-po-1',
          name: 'Maya Lin',
          title: 'Senior Product Owner',
          email: 'maya.lin@acme-fintech.io',
          role: 'PM',
          active: true,
        ),
      ],
    );
  }

  @override
  Future<void> loadPersonas() async {}
}

void main() {
  testWidgets('Sign Up / Login screen renders Clean Brand Header and Sign Up inputs', (tester) async {
    await tester.pumpWidget(
      ProviderScope(
        overrides: [
          verivoiceProvider.overrideWith(_FakeController.new),
        ],
        child: const VeriVoiceApp(),
      ),
    );
    await tester.pumpAndSettle();

    expect(find.text('VeriVoice'), findsOneWidget);
    expect(find.text('Create Your Account'), findsOneWidget);
    expect(find.text('Personal or Work Email'), findsOneWidget);
    expect(find.text('Get Started with VeriVoice'), findsOneWidget);
  });

  testWidgets('VerdictBadge and PipelineStepper render accessible status labels', (tester) async {
    const audit = VerificationAudit(
      jiraIssueKey: 'PROJ-412',
      sprintId: 'sprint-14',
      storyTitle: 'Payment Retry Logic',
      storySubtitle: 'Stripe backoff',
      assigneeName: 'Sarah K.',
      assigneeRole: 'Senior Backend',
      assigneeInitials: 'SK',
      githubPrNumber: 412,
      verdict: 'Partial',
      rbacRestricted: false,
      summaryHeadline: 'Acceptance Gap Identified',
      plainEnglishSummary: 'Max-attempt fallback missing on 503.',
      spokenBrief: 'PROJ-412 is Partial.',
      acBreakdown: [
        AcCriterionResult(
          criterionId: 'AC-1',
          title: 'Exponential backoff',
          status: 'Met',
          explanation: 'Configured 2s/4s/8s.',
        ),
        AcCriterionResult(
          criterionId: 'AC-2',
          title: 'Max-attempt fallback',
          status: 'Missing',
          explanation: 'Loops infinitely on 503.',
        ),
      ],
      confidence: 'High',
      citations: [],
      decisionHistory: [],
      truncatedFilesCount: 0,
      auditCaveat: 'Audit based on linked PR #412 diff.',
      updatedAgoLabel: '24m ago',
    );

    await tester.pumpWidget(
      MaterialApp(
        theme: buildVeriVoiceTheme(),
        home: const Scaffold(
          body: Column(
            children: [
              VerdictBadge(verdict: 'Partial'),
              PipelineStepper(audit: audit),
            ],
          ),
        ),
      ),
    );

    expect(find.text('Partial'), findsOneWidget);
    expect(find.text('Scoped (Jira)'), findsOneWidget);
    expect(find.text('Code PR (#412)'), findsOneWidget);
    expect(find.text('Partial: 1/2 AC'), findsOneWidget);
    expect(find.text('Ready for UAT'), findsOneWidget);
  });
}
