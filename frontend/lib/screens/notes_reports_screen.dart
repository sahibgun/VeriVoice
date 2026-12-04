import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:pdf/pdf.dart';
import 'package:pdf/widgets.dart' as pw;
import 'package:printing/printing.dart';
import '../core/models/models.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';
import '../widgets/action_draft_card.dart';
import '../widgets/citation_chip.dart';

class NotesReportsScreen extends ConsumerStatefulWidget {
  const NotesReportsScreen({super.key});

  @override
  ConsumerState<NotesReportsScreen> createState() => _NotesReportsScreenState();
}

class _NotesReportsScreenState extends ConsumerState<NotesReportsScreen> {
  int _tabIndex = 0;
  String _selectedAudience = 'Executive';
  final TextEditingController _reportEditorCtrl = TextEditingController();
  String? _editingReportId;

  @override
  void dispose() {
    _reportEditorCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final isDesktop = MediaQuery.sizeOf(context).width >= 1024;
    final drafts = state.drafts.where((d) => d.status != 'Discarded').toList();

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Wrap(
            spacing: 12,
            runSpacing: 12,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              const Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(
                    'Notes, Approvals & Reports Hub',
                    style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
                  ),
                  Text(
                    'Review AI-extracted action drafts, manage structured MOMs, and export cited stakeholder reports.',
                    style: TextStyle(
                      fontSize: 13,
                      color: VeriVoiceColors.onSurfaceVariant,
                    ),
                  ),
                ],
              ),
              FilledButton.icon(
                onPressed: state.user?.role == 'Executive'
                    ? null
                    : () => _openDictationModal(context, ref),
                icon: const Icon(Icons.mic, size: 18),
                label: const Text('Dictate Voice Note → MOM'),
              ),
            ],
          ),
          const SizedBox(height: 16),

          SegmentedButton<int>(
            segments: [
              ButtonSegment(
                value: 0,
                icon: const Icon(Icons.bolt, size: 16),
                label: Text('Pending Approvals (${state.pendingActionsCount})'),
              ),
              ButtonSegment(
                value: 1,
                icon: const Icon(Icons.description_outlined, size: 16),
                label: Text('Saved MOMs (${state.moms.length})'),
              ),
              ButtonSegment(
                value: 2,
                icon: const Icon(Icons.summarize_outlined, size: 16),
                label: Text('Status Reports (${state.reports.length})'),
              ),
            ],
            selected: {_tabIndex},
            onSelectionChanged: (s) => setState(() => _tabIndex = s.first),
          ),
          const SizedBox(height: 18),

          if (_tabIndex == 0) ...[
            if (drafts.isEmpty)
              const Text('No pending action drafts.')
            else
              Wrap(
                spacing: 16,
                runSpacing: 16,
                children: [
                  for (final d in drafts)
                    SizedBox(
                      width: isDesktop ? 380 : double.infinity,
                      child: ActionDraftCard(draft: d),
                    ),
                ],
              ),
          ] else if (_tabIndex == 1) ...[
            for (final mom in state.moms)
              Container(
                margin: const EdgeInsets.only(bottom: 14),
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: VeriVoiceColors.surfaceLowest,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(
                    color:
                        VeriVoiceColors.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Expanded(
                          child: Text(
                            mom.title,
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ),
                        Container(
                          padding: const EdgeInsets.symmetric(
                              horizontal: 8, vertical: 3),
                          decoration: BoxDecoration(
                            color: VeriVoiceColors.surfaceContainer,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            mom.visibility,
                            style: const TextStyle(
                                fontSize: 11, fontWeight: FontWeight.w600),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),
                    SelectableText(
                      mom.structuredMarkdown,
                      style: const TextStyle(fontSize: 13, height: 1.5),
                    ),
                    const SizedBox(height: 10),
                    Row(
                      mainAxisAlignment: MainAxisAlignment.end,
                      children: [
                        TextButton.icon(
                          onPressed: () {
                            Clipboard.setData(
                              ClipboardData(text: mom.structuredMarkdown),
                            );
                            ScaffoldMessenger.of(context).showSnackBar(
                              const SnackBar(
                                  content: Text('MOM copied as Markdown.')),
                            );
                          },
                          icon: const Icon(Icons.copy, size: 16),
                          label: const Text('Copy Markdown'),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
          ] else ...[
            // SC-08: Report Builder & Preview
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
                    'Generate Multi-Audience Report',
                    style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 10,
                    runSpacing: 10,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      for (final aud in const ['Executive', 'Client', 'Sprint'])
                        ChoiceChip(
                          label: Text(aud),
                          selected: _selectedAudience == aud,
                          onSelected: (_) =>
                              setState(() => _selectedAudience = aud),
                        ),
                      FilledButton.icon(
                        onPressed: state.isProcessing
                            ? null
                            : () async {
                                final rep = await notifier
                                    .generateReport(_selectedAudience);
                                if (rep != null) {
                                  setState(() {
                                    _editingReportId = rep.reportId;
                                    _reportEditorCtrl.text =
                                        rep.markdownContent;
                                  });
                                }
                              },
                        icon: const Icon(Icons.auto_awesome, size: 17),
                        label: const Text('Generate Cited Report'),
                      ),
                    ],
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            for (final rep in state.reports)
              _ReportCard(
                report: rep,
                isEditing: _editingReportId == rep.reportId,
                editorCtrl: _reportEditorCtrl,
                onStartEdit: () {
                  setState(() {
                    _editingReportId = rep.reportId;
                    _reportEditorCtrl.text = rep.markdownContent;
                  });
                },
                onSaveEdit: () async {
                  await notifier.updateReportMarkdown(
                    rep.reportId,
                    _reportEditorCtrl.text,
                  );
                  setState(() => _editingReportId = null);
                },
                onExportPdf: () => _exportReportPdf(rep),
              ),
          ],
        ],
      ),
    );
  }

  Future<void> _exportReportPdf(GeneratedReportModel rep) async {
    final doc = pw.Document();
    doc.addPage(
      pw.MultiPage(
        pageFormat: PdfPageFormat.a4,
        build: (_) => [
          pw.Header(
            level: 0,
            child: pw.Text(
              rep.title,
              style: pw.TextStyle(fontSize: 18, fontWeight: pw.FontWeight.bold),
            ),
          ),
          pw.Text(
            'Audience: ${rep.audienceType} • Generated: ${rep.createdAt.substring(0, 10)}',
            style: const pw.TextStyle(fontSize: 10, color: PdfColors.grey700),
          ),
          pw.SizedBox(height: 12),
          pw.Paragraph(text: rep.markdownContent),
          pw.SizedBox(height: 12),
          pw.Text(
            'Verified Source Citations:',
            style: pw.TextStyle(fontSize: 12, fontWeight: pw.FontWeight.bold),
          ),
          for (final c in rep.citations)
            pw.Bullet(text: '${c.title}: ${c.url}'),
        ],
      ),
    );

    await Printing.layoutPdf(
      name: '${rep.reportId}.pdf',
      onLayout: (_) async => doc.save(),
    );
  }

  void _openDictationModal(BuildContext context, WidgetRef ref) {
    final ctrl = TextEditingController();
    String visibility = 'Team';

    showDialog<void>(
      context: context,
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setModal) => AlertDialog(
          title: const Text('Post-Meeting Voice Note Dictation'),
          content: SizedBox(
            width: 480,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  'Speak or paste unstructured meeting notes. VeriVoice structures a MOM and extracts draft Jira tickets + Gmail drafts for your approval.',
                  style: TextStyle(fontSize: 12),
                ),
                const SizedBox(height: 12),
                TextField(
                  controller: ctrl,
                  maxLines: 5,
                  decoration: const InputDecoration(
                    hintText:
                        'e.g. "Stepped out of FinTechCorp sync. Agreed to add 503 circuit breaker to PROJ-412 before Friday UAT and email David about PR 418."',
                  ),
                ),
                const SizedBox(height: 12),
                DropdownButtonFormField<String>(
                  initialValue: visibility,
                  decoration: const InputDecoration(labelText: 'MOM Visibility'),
                  items: const [
                    DropdownMenuItem(value: 'Team', child: Text('Team Space')),
                    DropdownMenuItem(value: 'Private', child: Text('Private')),
                  ],
                  onChanged: (v) {
                    if (v != null) setModal(() => visibility = v);
                  },
                ),
              ],
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.of(ctx).pop(),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () async {
                if (ctrl.text.trim().isEmpty) return;
                Navigator.of(ctx).pop();
                await ref.read(verivoiceProvider.notifier).dictateVoiceNote(
                      ctrl.text.trim(),
                      visibility: visibility,
                    );
              },
              child: const Text('Extract MOM & Drafts'),
            ),
          ],
        ),
      ),
    );
  }
}

class _ReportCard extends StatelessWidget {
  final GeneratedReportModel report;
  final bool isEditing;
  final TextEditingController editorCtrl;
  final VoidCallback onStartEdit;
  final VoidCallback onSaveEdit;
  final VoidCallback onExportPdf;

  const _ReportCard({
    required this.report,
    required this.isEditing,
    required this.editorCtrl,
    required this.onStartEdit,
    required this.onSaveEdit,
    required this.onExportPdf,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      margin: const EdgeInsets.only(bottom: 16),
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
          Wrap(
            spacing: 10,
            runSpacing: 8,
            alignment: WrapAlignment.spaceBetween,
            crossAxisAlignment: WrapCrossAlignment.center,
            children: [
              Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Text(
                    report.title,
                    style: const TextStyle(
                        fontSize: 16, fontWeight: FontWeight.w600),
                  ),
                  const SizedBox(width: 8),
                  Container(
                    padding:
                        const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                    decoration: BoxDecoration(
                      color: VeriVoiceColors.primaryFixed,
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: Text(
                      report.audienceType,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w600,
                        color: VeriVoiceColors.onPrimaryFixed,
                      ),
                    ),
                  ),
                ],
              ),
              Wrap(
                spacing: 8,
                children: [
                  OutlinedButton.icon(
                    onPressed: isEditing ? onSaveEdit : onStartEdit,
                    icon: Icon(isEditing ? Icons.save : Icons.edit, size: 16),
                    label: Text(isEditing ? 'Save Markdown' : 'Edit'),
                  ),
                  OutlinedButton.icon(
                    onPressed: () {
                      Clipboard.setData(
                        ClipboardData(text: report.markdownContent),
                      );
                      ScaffoldMessenger.of(context).showSnackBar(
                        const SnackBar(content: Text('Copied Markdown!')),
                      );
                    },
                    icon: const Icon(Icons.copy, size: 16),
                    label: const Text('Copy MD'),
                  ),
                  FilledButton.icon(
                    onPressed: onExportPdf,
                    icon: const Icon(Icons.picture_as_pdf, size: 16),
                    label: const Text('Export PDF'),
                  ),
                ],
              ),
            ],
          ),
          const SizedBox(height: 12),
          if (isEditing)
            TextField(
              controller: editorCtrl,
              maxLines: 10,
              style: monoCodeStyle,
            )
          else
            SelectableText(
              report.markdownContent,
              style: const TextStyle(fontSize: 13, height: 1.5),
            ),
          if (report.citations.isNotEmpty) ...[
            const SizedBox(height: 12),
            Wrap(
              spacing: 8,
              runSpacing: 8,
              children: [
                for (final c in report.citations)
                  CitationChip(citation: c, originScreen: 'report_preview'),
              ],
            ),
          ],
        ],
      ),
    );
  }
}
