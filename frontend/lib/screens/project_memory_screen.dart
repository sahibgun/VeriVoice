import 'package:flutter/material.dart';
import 'package:flutter_riverpod/flutter_riverpod.dart';
import 'package:url_launcher/url_launcher.dart';
import '../core/state/verivoice_providers.dart';
import '../core/theme/verivoice_theme.dart';
import '../widgets/citation_chip.dart';

class ProjectMemoryScreen extends ConsumerStatefulWidget {
  const ProjectMemoryScreen({super.key});

  @override
  ConsumerState<ProjectMemoryScreen> createState() =>
      _ProjectMemoryScreenState();
}

class _ProjectMemoryScreenState extends ConsumerState<ProjectMemoryScreen> {
  final TextEditingController _queryCtrl = TextEditingController();
  String _sourceFilter = 'all';

  @override
  void dispose() {
    _queryCtrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final state = ref.watch(verivoiceProvider);
    final notifier = ref.read(verivoiceProvider.notifier);
    final isDesktop = MediaQuery.sizeOf(context).width >= 1024;

    return SingleChildScrollView(
      padding: EdgeInsets.all(isDesktop ? 24 : 16),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          const Text(
            'Project Memory & Decision Graph',
            style: TextStyle(fontSize: 22, fontWeight: FontWeight.w700),
          ),
          const SizedBox(height: 4),
          const Text(
            'Ask historical "why" questions across Jira, GitHub, Email, and saved MOMs. Every factual claim is strictly grounded with source citations.',
            style: TextStyle(
                fontSize: 13, color: VeriVoiceColors.onSurfaceVariant),
          ),
          const SizedBox(height: 16),

          // Semantic Search Bar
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
                  children: [
                    Expanded(
                      child: TextField(
                        controller: _queryCtrl,
                        decoration: const InputDecoration(
                          hintText:
                              'Ask e.g. "Why did we migrate from RabbitMQ to Kafka?" or "When did FinTechCorp approve retry SLA?"',
                          prefixIcon: Icon(Icons.psychology_outlined),
                        ),
                        onSubmitted: (val) {
                          if (val.trim().isNotEmpty) {
                            notifier.queryMemory(val,
                                sourceFilter: _sourceFilter);
                          }
                        },
                      ),
                    ),
                    const SizedBox(width: 10),
                    FilledButton.icon(
                      onPressed: state.isProcessing
                          ? null
                          : () {
                              if (_queryCtrl.text.trim().isNotEmpty) {
                                notifier.queryMemory(
                                  _queryCtrl.text,
                                  sourceFilter: _sourceFilter,
                                );
                              }
                            },
                      icon: const Icon(Icons.search, size: 18),
                      label: const Text('Recall'),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  children: [
                    for (final entry in const [
                      ('all', 'All Sources'),
                      ('jira', 'Jira'),
                      ('github', 'GitHub'),
                      ('email', 'Email'),
                      ('mom', 'MOMs'),
                    ])
                      ChoiceChip(
                        label: Text(entry.$2),
                        selected: _sourceFilter == entry.$1,
                        onSelected: (_) {
                          setState(() => _sourceFilter = entry.$1);
                          notifier.filterTimeline(source: entry.$1);
                        },
                      ),
                  ],
                ),
              ],
            ),
          ),

          if (state.memoryResult != null) ...[
            const SizedBox(height: 16),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(18),
              decoration: BoxDecoration(
                color: state.memoryResult!.emptyState
                    ? VeriVoiceColors.surfaceLow
                    : VeriVoiceColors.surfaceLowest,
                borderRadius: BorderRadius.circular(14),
                border: Border.all(
                  color: VeriVoiceColors.primaryContainer.withValues(alpha: 0.3),
                ),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      const Text(
                        'Citation-Backed Recall',
                        style: TextStyle(
                            fontSize: 15, fontWeight: FontWeight.w700),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                            horizontal: 8, vertical: 3),
                        decoration: BoxDecoration(
                          color: VeriVoiceColors.emerald50,
                          borderRadius: BorderRadius.circular(999),
                        ),
                        child: Text(
                          'No-Citation-No-Claim Active',
                          style: monoCodeStyle.copyWith(
                            fontSize: 10,
                            color: VeriVoiceColors.emerald700,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 10),
                  Text(
                    state.memoryResult!.answer,
                    style: const TextStyle(fontSize: 14, height: 1.5),
                  ),
                  if (state.memoryResult!.citations.isNotEmpty) ...[
                    const SizedBox(height: 12),
                    Wrap(
                      spacing: 8,
                      runSpacing: 8,
                      children: [
                        for (final c in state.memoryResult!.citations)
                          CitationChip(
                              citation: c, originScreen: 'project_memory'),
                      ],
                    ),
                  ],
                ],
              ),
            ),
          ],

          const SizedBox(height: 20),
          const Text(
            'Chronological Decision Feed',
            style: TextStyle(fontSize: 16, fontWeight: FontWeight.w600),
          ),
          const SizedBox(height: 10),
          for (final item in state.timeline)
            InkWell(
              onTap: item.url.isNotEmpty && item.url.startsWith('http')
                  ? () async {
                      final uri = Uri.tryParse(item.url);
                      if (uri != null) {
                        await launchUrl(uri, mode: LaunchMode.externalApplication);
                      }
                    }
                  : null,
              borderRadius: BorderRadius.circular(12),
              child: Container(
                margin: const EdgeInsets.only(bottom: 10),
                padding: const EdgeInsets.all(14),
                decoration: BoxDecoration(
                  color: VeriVoiceColors.surfaceLowest,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: VeriVoiceColors.outlineVariant.withValues(alpha: 0.45),
                  ),
                ),
                child: Row(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Container(
                      padding:
                          const EdgeInsets.symmetric(horizontal: 8, vertical: 4),
                      decoration: BoxDecoration(
                        color: VeriVoiceColors.surfaceContainer,
                        borderRadius: BorderRadius.circular(6),
                      ),
                      child: Text(
                        item.sourceType.toUpperCase(),
                        style: monoCodeStyle.copyWith(
                          fontSize: 10,
                          fontWeight: FontWeight.w700,
                          color: VeriVoiceColors.primaryContainer,
                        ),
                      ),
                    ),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Expanded(
                                child: Text(
                                  item.title,
                                  style: const TextStyle(
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                              Text(
                                item.timestamp.length >= 10
                                    ? item.timestamp.substring(0, 10)
                                    : item.timestamp,
                                style: monoCodeStyle.copyWith(
                                  fontSize: 11,
                                  color: VeriVoiceColors.outline,
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 4),
                          Text(
                            item.summary,
                            style: const TextStyle(
                              fontSize: 13,
                              color: VeriVoiceColors.onSurfaceVariant,
                            ),
                          ),
                          const SizedBox(height: 4),
                          Row(
                            mainAxisAlignment: MainAxisAlignment.spaceBetween,
                            children: [
                              Text(
                                'Source: ${item.id} • ${item.authorOrSender}',
                                style: const TextStyle(
                                    fontSize: 11, color: VeriVoiceColors.outline),
                              ),
                              if (item.url.isNotEmpty && item.url.startsWith('http'))
                                Row(
                                  children: [
                                    Text(
                                      'Open in GitHub',
                                      style: TextStyle(
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                        color: VeriVoiceColors.primaryContainer,
                                      ),
                                    ),
                                    const SizedBox(width: 4),
                                    Icon(
                                      Icons.open_in_new,
                                      size: 12,
                                      color: VeriVoiceColors.primaryContainer,
                                    ),
                                  ],
                                ),
                            ],
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
