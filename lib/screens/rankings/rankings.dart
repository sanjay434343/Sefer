import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../services/cloud_stamp_service.dart';
import '../../services/progression_service.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/sefer_ui/sefer_ui.dart';
import '../profile_collections/profile_collections.dart';

class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key});

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> {
  int _tab = 0; // 0 = Leaderboard, 1 = Tiers & Quests

  @override
  void initState() {
    super.initState();
    CloudStampService.instance.fetchLeaderboard();
  }

  Future<void> _refresh() async {
    await ProgressionService.instance.refresh();
    await CloudStampService.instance.syncMyProgression(
      ProgressionService.instance.progress.value,
    );
    await CloudStampService.instance.fetchLeaderboard(forceRefresh: true);
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: kSeferPaper,
      appBar: AppBar(
        backgroundColor: kSeferPaper,
        foregroundColor: kSeferInk,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Rankings',
          style: TextStyle(
            fontFamily: 'serif',
            fontStyle: FontStyle.italic,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        actions: [
          IconButton(
            icon: const Icon(Icons.refresh_rounded, size: 21),
            onPressed: _refresh,
          ),
        ],
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: kSeferLine),
        ),
      ),
      body: ValueListenableBuilder<CollectorProgress>(
        valueListenable: ProgressionService.instance.progress,
        builder: (context, prog, _) {
          return ValueListenableBuilder<List<LeaderboardEntry>>(
            valueListenable: CloudStampService.instance.leaderboard,
            builder: (context, entries, _) {
              final selfEntry = entries.where((e) => e.isSelf).firstOrNull;
              final aheadEntry = (selfEntry != null && selfEntry.rank > 1)
                  ? entries
                        .where((e) => e.rank == selfEntry.rank - 1)
                        .firstOrNull
                  : null;

              return RefreshIndicator(
                color: const Color(0xFFFFB347),
                backgroundColor: Colors.white,
                onRefresh: _refresh,
                child: ListView(
                  padding: const EdgeInsets.only(bottom: 40),
                  children: [
                    _YourPositionCard(
                      progress: prog,
                      selfEntry: selfEntry,
                      aheadEntry: aheadEntry,
                      onCapture: () => context.push('/stamp-cam'),
                    ),
                    Row(
                      children: [
                        for (final t in [(0, 'Leaderboard'), (1, 'Tiers & Quests')])
                          Expanded(
                            child: InkWell(
                              onTap: () {
                                HapticFeedback.selectionClick();
                                setState(() => _tab = t.$1);
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  vertical: 13,
                                ),
                                alignment: Alignment.center,
                                decoration: BoxDecoration(
                                  color: _tab == t.$1
                                      ? kSeferInk
                                      : Colors.white,
                                  border: Border(
                                    left: t.$1 == 1
                                        ? const BorderSide(color: kSeferLine)
                                        : BorderSide.none,
                                    bottom: const BorderSide(color: kSeferLine),
                                  ),
                                ),
                                child: Text(
                                  t.$2,
                                  style: TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w600,
                                    letterSpacing: 0.3,
                                    color: _tab == t.$1
                                        ? Colors.white
                                        : kSeferInk.withValues(alpha: 0.65),
                                  ),
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                    if (_tab == 0)
                      _buildLeaderboardTab(entries)
                    else
                      _buildTiersAndQuestsTab(prog),
                  ],
                ),
              );
            },
          );
        },
      ),
    );
  }

  Widget _buildLeaderboardTab(List<LeaderboardEntry> entries) {
    return ValueListenableBuilder<bool>(
      valueListenable: CloudStampService.instance.isLoadingLeaderboard,
      builder: (context, loading, _) {
        if (loading && entries.isEmpty) {
          return const Padding(
            padding: EdgeInsets.symmetric(vertical: 48),
            child: Center(
              child: CircularProgressIndicator(color: kSeferInk),
            ),
          );
        }
        if (entries.isEmpty) {
          return Padding(
            padding: const EdgeInsets.all(28),
            child: Container(
              padding: const EdgeInsets.all(20),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: kSeferLine),
              ),
              child: Column(
                children: [
                  const Text(
                    'No public rankings yet',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontStyle: FontStyle.italic,
                      fontSize: 18,
                      color: kSeferInk,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text(
                    'Publish a stamp in Review to appear on the global board.',
                    textAlign: TextAlign.center,
                    style: TextStyle(
                      fontSize: 12.5,
                      color: kSeferInk.withValues(alpha: 0.6),
                    ),
                  ),
                ],
              ),
            ),
          );
        }
        return Column(
          children: [
            for (final e in entries)
              _LeaderboardRow(
                entry: e,
                onTap: () => context.push(
                  '/profile-collections',
                  extra: ProfileCollectionsArgs(
                    name: e.name,
                    username: e.username,
                    isSelf: e.isSelf,
                    userId: e.userId,
                  ),
                ),
              ),
          ],
        );
      },
    );
  }

  Widget _buildTiersAndQuestsTab(CollectorProgress prog) {
    const scoreRules = [
      ('Unique Stamp Capture', '+15 pts'),
      ('First-time Subject Discovery', '+20 pts'),
      ('First-time Category Unlock', '+40 pts'),
      ('Rarity & Condition Quality', 'up to +45 pts'),
      ('Public Share (Explore)', '+10 pts'),
      ('Like Received', '+5 pts'),
      ('Daily Streak Multiplier', '1.0x – 1.5x'),
      ('Duplicate Copy', '+5 pts'),
    ];

    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          child: const Text(
            'Active Capture Quests',
            style: TextStyle(
              fontFamily: 'serif',
              fontStyle: FontStyle.italic,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: kSeferInk,
            ),
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: kSeferLine)),
          ),
          child: Column(
            children: [
              for (final q in prog.quests)
                QuestTileRow(
                  quest: q,
                  onCapture: q.completed
                      ? null
                      : () => context.push('/stamp-cam'),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          child: const Text(
            'Passport Tiers',
            style: TextStyle(
              fontFamily: 'serif',
              fontStyle: FontStyle.italic,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: kSeferInk,
            ),
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: kSeferLine)),
          ),
          child: Column(
            children: [
              for (final t in kPassportTiers)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 12,
                  ),
                  decoration: BoxDecoration(
                    color: prog.tier.level == t.level
                        ? t.accent.withValues(alpha: 0.08)
                        : Colors.white,
                    border: const Border(bottom: BorderSide(color: kSeferLine)),
                  ),
                  child: Row(
                    children: [
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        color: prog.tier.level == t.level
                            ? t.accent
                            : kSeferPaper,
                        child: Text(
                          '${t.level}',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 12,
                            fontWeight: FontWeight.w800,
                            color: prog.tier.level == t.level
                                ? Colors.white
                                : kSeferInk,
                          ),
                        ),
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              t.name,
                              style: const TextStyle(
                                fontSize: 13.5,
                                fontWeight: FontWeight.w700,
                                color: kSeferInk,
                              ),
                            ),
                            Text(
                              t.tagline,
                              style: TextStyle(
                                fontSize: 11.5,
                                color: kSeferInk.withValues(alpha: 0.58),
                              ),
                            ),
                          ],
                        ),
                      ),
                      Text(
                        '${t.minScore}+ pts',
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: kSeferInk,
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
          child: const Text(
            'How Score Works',
            style: TextStyle(
              fontFamily: 'serif',
              fontStyle: FontStyle.italic,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: kSeferInk,
            ),
          ),
        ),
        Container(
          decoration: const BoxDecoration(
            color: Colors.white,
            border: Border(top: BorderSide(color: kSeferLine)),
          ),
          child: Column(
            children: [
              for (final r in scoreRules)
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 16,
                    vertical: 10,
                  ),
                  decoration: const BoxDecoration(
                    border: Border(bottom: BorderSide(color: kSeferLine)),
                  ),
                  child: Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        r.$1,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: kSeferInk,
                        ),
                      ),
                      Text(
                        r.$2,
                        style: const TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF2E7D4F),
                        ),
                      ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ],
    );
  }
}

class _YourPositionCard extends StatelessWidget {
  final CollectorProgress progress;
  final LeaderboardEntry? selfEntry;
  final LeaderboardEntry? aheadEntry;
  final VoidCallback onCapture;

  const _YourPositionCard({
    required this.progress,
    required this.selfEntry,
    required this.aheadEntry,
    required this.onCapture,
  });

  @override
  Widget build(BuildContext context) {
    final gap = aheadEntry != null
        ? (aheadEntry!.score - selfEntry!.score + 1).clamp(1, 999999)
        : null;

    return Container(
      padding: const EdgeInsets.all(18),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: kSeferLine)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 10,
                ),
                color: kSeferInk,
                child: Column(
                  children: [
                    Text(
                      'POSITION',
                      style: TextStyle(
                        fontSize: 8.5,
                        letterSpacing: 1.4,
                        fontWeight: FontWeight.w700,
                        color: Colors.white.withValues(alpha: 0.7),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      selfEntry != null ? '#${selfEntry!.rank}' : '--',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 22,
                        fontWeight: FontWeight.w800,
                        color: Color(0xFFFFB347),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 14),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      '${progress.tier.name} · ${progress.totalScore} pts',
                      style: const TextStyle(
                        fontFamily: 'serif',
                        fontStyle: FontStyle.italic,
                        fontSize: 18,
                        fontWeight: FontWeight.w700,
                        color: kSeferInk,
                      ),
                    ),
                    const SizedBox(height: 3),
                    Text(
                      selfEntry == null
                          ? 'Publish a stamp to claim your global rank'
                          : (gap != null
                                ? '+$gap public pts to pass #${aheadEntry!.rank} (${aheadEntry!.name})'
                                : 'Leading the global board (${selfEntry!.score} public pts)'),
                      style: TextStyle(
                        fontSize: 12,
                        color: kSeferInk.withValues(alpha: 0.65),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            children: [
              Expanded(
                child: Text(
                  'Public Score: ${progress.publicScore} pts · Streak: ${progress.currentStreak}d',
                  style: TextStyle(
                    fontSize: 11.5,
                    fontWeight: FontWeight.w600,
                    color: kSeferInk.withValues(alpha: 0.6),
                  ),
                ),
              ),
              GestureDetector(
                onTap: onCapture,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 12,
                    vertical: 7,
                  ),
                  color: kSeferInk,
                  child: const Text(
                    '+ Capture',
                    style: TextStyle(
                      fontSize: 11.5,
                      fontWeight: FontWeight.w600,
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _LeaderboardRow extends StatelessWidget {
  final LeaderboardEntry entry;
  final VoidCallback onTap;

  const _LeaderboardRow({required this.entry, required this.onTap});

  @override
  Widget build(BuildContext context) {
    final initial = entry.name.isNotEmpty
        ? entry.name[0].toUpperCase()
        : (entry.username.isNotEmpty ? entry.username[0].toUpperCase() : 'S');
    final medalColor = switch (entry.rank) {
      1 => const Color(0xFFD97706),
      2 => const Color(0xFF5D6B78),
      3 => const Color(0xFFA97142),
      _ => kSeferInk.withValues(alpha: 0.55),
    };

    return Material(
      color: entry.isSelf
          ? const Color(0xFFFFB347).withValues(alpha: 0.10)
          : Colors.white,
      child: InkWell(
        onTap: onTap,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
          decoration: const BoxDecoration(
            border: Border(bottom: BorderSide(color: kSeferLine)),
          ),
          child: Row(
            children: [
              SizedBox(
                width: 34,
                child: Text(
                  '#${entry.rank}',
                  style: TextStyle(
                    fontFamily: 'monospace',
                    fontSize: entry.rank <= 3 ? 15 : 13,
                    fontWeight: FontWeight.w800,
                    color: medalColor,
                  ),
                ),
              ),
              SeferAvatar(
                avatar: entry.avatar,
                initial: initial,
                size: 40,
                fontSize: 17,
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        Flexible(
                          child: Text(
                            entry.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 14,
                              fontWeight: FontWeight.w700,
                              color: kSeferInk,
                            ),
                          ),
                        ),
                        if (entry.isSelf) ...[
                          const SizedBox(width: 6),
                          Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 6,
                              vertical: 2,
                            ),
                            color: kSeferInk,
                            child: const Text(
                              'YOU',
                              style: TextStyle(
                                fontSize: 9,
                                letterSpacing: 1,
                                fontWeight: FontWeight.w700,
                                color: Colors.white,
                              ),
                            ),
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 2),
                    Text(
                      '${entry.tier} · ${entry.stampCount} stamps${entry.streakDays > 0 ? ' · ${entry.streakDays}d' : ''}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 11.5,
                        color: kSeferInk.withValues(alpha: 0.58),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              Column(
                crossAxisAlignment: CrossAxisAlignment.end,
                children: [
                  Text(
                    '${entry.score}',
                    style: const TextStyle(
                      fontFamily: 'monospace',
                      fontSize: 15,
                      fontWeight: FontWeight.w800,
                      color: kSeferInk,
                    ),
                  ),
                  Text(
                    'PTS',
                    style: TextStyle(
                      fontSize: 9,
                      letterSpacing: 1.1,
                      fontWeight: FontWeight.w600,
                      color: kSeferInk.withValues(alpha: 0.45),
                    ),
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
