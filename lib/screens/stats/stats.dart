import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../db/stamp_db.dart';
import '../../services/cloud_stamp_service.dart';
import '../../services/progression_service.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/sefer_ui/sefer_ui.dart';

class StatsScreen extends StatefulWidget {
  const StatsScreen({super.key});

  @override
  State<StatsScreen> createState() => _StatsScreenState();
}

class _StatsScreenState extends State<StatsScreen> {
  Map<String, dynamic>? _stats;

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    await ProgressionService.instance.refresh();
    final s = await StampDb.instance.getStats();
    if (mounted) setState(() => _stats = s);
  }

  @override
  Widget build(BuildContext context) {
    final s = _stats;
    return Scaffold(
      backgroundColor: kSeferPaper,
      appBar: AppBar(
        backgroundColor: kSeferPaper,
        foregroundColor: kSeferInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Collection Stats',
          style: TextStyle(
            fontFamily: 'serif',
            fontStyle: FontStyle.italic,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: kSeferLine),
        ),
      ),
      body: s == null
          ? const Center(child: CircularProgressIndicator(color: kSeferInk))
          : ValueListenableBuilder<CollectorProgress>(
              valueListenable: ProgressionService.instance.progress,
              builder: (context, prog, _) {
                final b = prog.breakdown;
                final tiers = (s['tiers'] as List?) ?? const [];
                final countries = (s['countries'] as List?) ?? const [];

                return ListView(
                  padding: const EdgeInsets.only(bottom: 36),
                  children: [
                    ValueListenableBuilder<int?>(
                      valueListenable: CloudStampService.instance.myGlobalRank,
                      builder: (context, rank, _) => PassportRankBanner(
                        progress: prog,
                        globalRank: rank,
                        isSelf: true,
                        onTapRank: () => context.push('/rankings'),
                        onTapCapture: () => context.push('/stamp-cam'),
                      ),
                    ),
                    // Key collection counters
                    Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(bottom: BorderSide(color: kSeferLine)),
                      ),
                      child: Row(
                        children: [
                          Expanded(
                            child: _statCell(
                              'TOTAL STAMPS',
                              '${s['total']}',
                              rightBorder: true,
                            ),
                          ),
                          Expanded(
                            child: _statCell(
                              'DUPLICATES',
                              '${s['duplicates']}',
                              rightBorder: true,
                            ),
                          ),
                          Expanded(
                            child: _statCell(
                              'CATEGORIES',
                              '${prog.unlockedCategories}/16',
                              rightBorder: false,
                            ),
                          ),
                        ],
                      ),
                    ),

                    _sectionHeader('Score Breakdown'),
                    Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          top: BorderSide(color: kSeferLine),
                          bottom: BorderSide(color: kSeferLine),
                        ),
                      ),
                      child: Column(
                        children: [
                          _metricRow('Captures & Discovery', '+${b.capturePoints} pts'),
                          const Divider(height: 1, color: kSeferLine),
                          _metricRow('Rarity & Condition', '+${b.qualityPoints} pts'),
                          const Divider(height: 1, color: kSeferLine),
                          _metricRow(
                            'Streak & Quests',
                            '+${b.streakAndQuestPoints} pts',
                          ),
                          const Divider(height: 1, color: kSeferLine),
                          _metricRow('Public Share & Likes', '+${b.socialPoints} pts'),
                        ],
                      ),
                    ),

                    _sectionHeader('Rarity Distribution'),
                    Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          top: BorderSide(color: kSeferLine),
                          bottom: BorderSide(color: kSeferLine),
                        ),
                      ),
                      child: tiers.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'No rarity data yet.',
                                style: TextStyle(fontSize: 13, color: Colors.black54),
                              ),
                            )
                          : Column(
                              children: [
                                for (int i = 0; i < tiers.length; i++) ...[
                                  if (i > 0)
                                    const Divider(height: 1, color: kSeferLine),
                                  _metricRow(
                                    '${tiers[i]['tier']}',
                                    '${tiers[i]['cnt']}',
                                  ),
                                ],
                              ],
                            ),
                    ),

                    _sectionHeader('Top Countries'),
                    Container(
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          top: BorderSide(color: kSeferLine),
                          bottom: BorderSide(color: kSeferLine),
                        ),
                      ),
                      child: countries.isEmpty
                          ? const Padding(
                              padding: EdgeInsets.all(16),
                              child: Text(
                                'No country data yet.',
                                style: TextStyle(fontSize: 13, color: Colors.black54),
                              ),
                            )
                          : Column(
                              children: [
                                for (int i = 0; i < countries.length; i++) ...[
                                  if (i > 0)
                                    const Divider(height: 1, color: kSeferLine),
                                  _metricRow(
                                    '${countries[i]['country']}',
                                    '${countries[i]['cnt']}',
                                  ),
                                ],
                              ],
                            ),
                    ),
                  ],
                );
              },
            ),
    );
  }

  Widget _sectionHeader(String title) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Text(
        title,
        style: const TextStyle(
          fontFamily: 'serif',
          fontStyle: FontStyle.italic,
          fontSize: 16,
          fontWeight: FontWeight.w700,
          color: kSeferInk,
        ),
      ),
    );
  }

  Widget _statCell(String label, String value, {required bool rightBorder}) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 14, horizontal: 12),
      decoration: BoxDecoration(
        border: rightBorder
            ? const Border(right: BorderSide(color: kSeferLine))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              fontSize: 9.5,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
              color: kSeferInk.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 18,
              fontWeight: FontWeight.w800,
              color: kSeferInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _metricRow(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Expanded(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                fontSize: 13.5,
                fontWeight: FontWeight.w500,
                color: kSeferInk,
              ),
            ),
          ),
          Text(
            value,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 13,
              fontWeight: FontWeight.w700,
              color: Color(0xFFB35C2E),
            ),
          ),
        ],
      ),
    );
  }
}
