import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../services/progression_service.dart';
import '../sefer_ui/sefer_ui.dart';

const _amber = Color(0xFFFFB347);

/// Returns a consistent accent color for a [CategoryMasteryTier].
Color categoryMasteryColor(CategoryMasteryTier tier) {
  return switch (tier) {
    CategoryMasteryTier.locked => kSeferInk.withValues(alpha: 0.35),
    CategoryMasteryTier.bronze => const Color(0xFFA97142),
    CategoryMasteryTier.silver => const Color(0xFF5D6B78),
    CategoryMasteryTier.gold => const Color(0xFFD48B17),
    CategoryMasteryTier.master => const Color(0xFF2E7D4F),
  };
}

/// Editorial Passport summary card displaying Rank Position, Tier, Score bar, and Streak.
class PassportRankBanner extends StatelessWidget {
  final CollectorProgress progress;
  final int? globalRank;
  final bool isSelf;
  final VoidCallback? onTapRank;
  final VoidCallback? onTapCapture;

  const PassportRankBanner({
    super.key,
    required this.progress,
    this.globalRank,
    this.isSelf = true,
    this.onTapRank,
    this.onTapCapture,
  });

  @override
  Widget build(BuildContext context) {
    final tier = progress.tier;
    final next = progress.nextTier;
    final rankLabel = globalRank != null ? '#$globalRank' : 'UNRANKED';

    return Container(
      padding: const EdgeInsets.fromLTRB(18, 14, 18, 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: kSeferLine)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Expanded(
                child: Wrap(
                  spacing: 8,
                  runSpacing: 6,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 9,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: tier.accent.withValues(alpha: 0.12),
                        border: Border.all(
                          color: tier.accent.withValues(alpha: 0.5),
                        ),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          Container(
                            width: 7,
                            height: 7,
                            decoration: BoxDecoration(
                              color: tier.accent,
                              shape: BoxShape.circle,
                            ),
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'LV.${tier.level} · ${tier.name.toUpperCase()}',
                            style: TextStyle(
                              fontSize: 10,
                              letterSpacing: 1.1,
                              fontWeight: FontWeight.w700,
                              color: tier.accent,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (progress.currentStreak > 0)
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 8,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: _amber.withValues(alpha: 0.16),
                          border: Border.all(
                            color: _amber.withValues(alpha: 0.55),
                          ),
                        ),
                        child: Text(
                          '${progress.currentStreak}d streak · ${progress.streakMultiplier.toStringAsFixed(1)}x',
                          style: const TextStyle(
                            fontSize: 10.5,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF8C5300),
                          ),
                        ),
                      ),
                  ],
                ),
              ),
              const SizedBox(width: 10),
              GestureDetector(
                onTap: onTapRank,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 11,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: globalRank != null ? kSeferInk : kSeferPaper,
                    border: Border.all(
                      color: globalRank != null ? kSeferInk : kSeferLine,
                    ),
                  ),
                  child: Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      Text(
                        rankLabel,
                        style: TextStyle(
                          fontFamily: 'monospace',
                          fontSize: 11.5,
                          fontWeight: FontWeight.w700,
                          color: globalRank != null
                              ? Colors.white
                              : kSeferInk.withValues(alpha: 0.65),
                        ),
                      ),
                      if (onTapRank != null) ...[
                        const SizedBox(width: 4),
                        Icon(
                          Icons.leaderboard_outlined,
                          size: 13,
                          color: globalRank != null
                              ? _amber
                              : kSeferInk.withValues(alpha: 0.55),
                        ),
                      ],
                    ],
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          Row(
            crossAxisAlignment: CrossAxisAlignment.baseline,
            textBaseline: TextBaseline.alphabetic,
            children: [
              Text(
                '${progress.totalScore}',
                style: const TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: kSeferInk,
                ),
              ),
              const SizedBox(width: 4),
              Text(
                'PTS',
                style: TextStyle(
                  fontSize: 10.5,
                  letterSpacing: 1.2,
                  fontWeight: FontWeight.w700,
                  color: kSeferInk.withValues(alpha: 0.5),
                ),
              ),
              const Spacer(),
              Text(
                next != null
                    ? '+${progress.pointsToNextTier} to ${next.name}'
                    : 'Max Tier Reached',
                style: TextStyle(
                  fontSize: 11.5,
                  fontWeight: FontWeight.w600,
                  color: kSeferInk.withValues(alpha: 0.6),
                ),
              ),
            ],
          ),
          const SizedBox(height: 7),
          ClipRRect(
            borderRadius: BorderRadius.zero,
            child: LinearProgressIndicator(
              value: progress.tierProgress,
              minHeight: 5,
              backgroundColor: kSeferPaper,
              color: tier.accent,
            ),
          ),
          if (isSelf && !progress.capturedToday && onTapCapture != null) ...[
            const SizedBox(height: 10),
            GestureDetector(
              onTap: onTapCapture,
              child: Row(
                children: [
                  Icon(
                    Icons.add_a_photo_outlined,
                    size: 13.5,
                    color: progress.currentStreak > 0
                        ? const Color(0xFFB35C2E)
                        : kSeferInk.withValues(alpha: 0.65),
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      progress.currentStreak > 0
                          ? 'Capture a stamp today to extend your ${progress.currentStreak}-day streak'
                          : 'Capture a stamp today to start a daily streak (+25 quest pts)',
                      style: TextStyle(
                        fontSize: 11.5,
                        fontWeight: FontWeight.w600,
                        color: progress.currentStreak > 0
                            ? const Color(0xFFB35C2E)
                            : kSeferInk.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                  Icon(
                    Icons.arrow_forward_rounded,
                    size: 14,
                    color: kSeferInk.withValues(alpha: 0.45),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Full Passport view shared across [ProfileScreen] and [ProfileCollectionsScreen].
class PassportDetailView extends StatelessWidget {
  final CollectorProgress progress;
  final int? globalRank;
  final bool isSelf;
  final VoidCallback? onOpenRankings;
  final VoidCallback? onCapturePressed;
  final bool shrinkWrap;

  const PassportDetailView({
    super.key,
    required this.progress,
    this.globalRank,
    this.isSelf = true,
    this.onOpenRankings,
    this.onCapturePressed,
    this.shrinkWrap = true,
  });

  @override
  Widget build(BuildContext context) {
    final b = progress.breakdown;
    final breakdownCells = [
      ('CAPTURES & UNIQUES', '+${b.capturePoints}'),
      ('RARITY & QUALITY', '+${b.qualityPoints}'),
      ('STREAK & QUESTS', '+${b.streakAndQuestPoints}'),
      ('SHARES & LIKES', '+${b.socialPoints}'),
    ];

    final children = <Widget>[
      _sectionHeader(
        title: 'Score Breakdown',
        trailing: onOpenRankings != null
            ? GestureDetector(
                onTap: onOpenRankings,
                child: Text(
                  globalRank != null ? 'Rank #$globalRank →' : 'Rankings →',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w700,
                    color: kSeferInk,
                  ),
                ),
              )
            : null,
      ),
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
            Row(
              children: [
                Expanded(child: _breakdownCell(breakdownCells[0], right: true)),
                Expanded(child: _breakdownCell(breakdownCells[1], right: false)),
              ],
            ),
            const Divider(height: 1, color: kSeferLine),
            Row(
              children: [
                Expanded(child: _breakdownCell(breakdownCells[2], right: true)),
                Expanded(child: _breakdownCell(breakdownCells[3], right: false)),
              ],
            ),
          ],
        ),
      ),

      if (isSelf) ...[
        _sectionHeader(
          title: 'Active Quests',
          trailing: Text(
            '${progress.quests.where((q) => q.completed).length}/${progress.quests.length} Done',
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w600,
              color: kSeferInk.withValues(alpha: 0.6),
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
              for (final q in progress.quests)
                QuestTileRow(
                  quest: q,
                  onCapture: q.completed ? null : onCapturePressed,
                ),
            ],
          ),
        ),
      ],

      _sectionHeader(
        title: 'Milestone Seals',
        trailing: Text(
          '${progress.unlockedBadgesCount}/${progress.badges.length} Earned',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: kSeferInk.withValues(alpha: 0.6),
          ),
        ),
      ),
      GridView.builder(
        padding: EdgeInsets.zero,
        shrinkWrap: true,
        physics: const NeverScrollableScrollPhysics(),
        itemCount: progress.badges.length,
        gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
          crossAxisCount: 2,
          childAspectRatio: 1.55,
        ),
        itemBuilder: (context, i) {
          final badge = progress.badges[i];
          final isLeft = i.isEven;
          return Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: badge.unlocked
                  ? Colors.white
                  : kSeferPaper.withValues(alpha: 0.7),
              border: Border(
                top: i < 2
                    ? const BorderSide(color: kSeferLine)
                    : BorderSide.none,
                right: isLeft
                    ? const BorderSide(color: kSeferLine)
                    : BorderSide.none,
                bottom: const BorderSide(color: kSeferLine),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Icon(
                      badge.icon,
                      size: 20,
                      color: badge.unlocked
                          ? const Color(0xFFD97706)
                          : kSeferInk.withValues(alpha: 0.3),
                    ),
                    Text(
                      badge.unlocked
                          ? 'EARNED'
                          : '${badge.current}/${badge.target}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        fontWeight: FontWeight.w700,
                        color: badge.unlocked
                            ? const Color(0xFF2E7D4F)
                            : kSeferInk.withValues(alpha: 0.45),
                      ),
                    ),
                  ],
                ),
                Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      badge.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w700,
                        color: badge.unlocked
                            ? kSeferInk
                            : kSeferInk.withValues(alpha: 0.55),
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      badge.description,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(
                        fontSize: 10.5,
                        color: kSeferInk.withValues(alpha: 0.5),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          );
        },
      ),

      _sectionHeader(
        title: 'Atlas Mastery',
        trailing: Text(
          '${progress.unlockedCategories}/16 Unlocked',
          style: TextStyle(
            fontSize: 11.5,
            fontWeight: FontWeight.w600,
            color: kSeferInk.withValues(alpha: 0.6),
          ),
        ),
      ),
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
            for (int i = 0; i < progress.categories.length; i += 2)
              Column(
                children: [
                  if (i > 0) const Divider(height: 1, color: kSeferLine),
                  Row(
                    children: [
                      Expanded(
                        child: _masteryRowCell(
                          progress.categories[i],
                          rightBorder: true,
                        ),
                      ),
                      Expanded(
                        child: i + 1 < progress.categories.length
                            ? _masteryRowCell(
                                progress.categories[i + 1],
                                rightBorder: false,
                              )
                            : const SizedBox(),
                      ),
                    ],
                  ),
                ],
              ),
          ],
        ),
      ),
    ];

    if (shrinkWrap) {
      return Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: 108),
      children: children,
    );
  }

  Widget _sectionHeader({required String title, Widget? trailing}) {
    return Padding(
      padding: const EdgeInsets.fromLTRB(18, 18, 18, 8),
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          Text(
            title,
            style: const TextStyle(
              fontFamily: 'serif',
              fontStyle: FontStyle.italic,
              fontSize: 16,
              fontWeight: FontWeight.w700,
              color: kSeferInk,
            ),
          ),
          ?trailing,
        ],
      ),
    );
  }

  Widget _breakdownCell((String, String) item, {required bool right}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 14),
      decoration: BoxDecoration(
        border: right
            ? const Border(right: BorderSide(color: kSeferLine))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            item.$1,
            style: TextStyle(
              fontSize: 9.5,
              letterSpacing: 1.1,
              fontWeight: FontWeight.w600,
              color: kSeferInk.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 4),
          Text(
            item.$2,
            style: const TextStyle(
              fontFamily: 'monospace',
              fontSize: 17,
              fontWeight: FontWeight.w700,
              color: kSeferInk,
            ),
          ),
        ],
      ),
    );
  }

  Widget _masteryRowCell(CategoryMastery m, {required bool rightBorder}) {
    final accent = categoryMasteryColor(m.tier);
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 11),
      decoration: BoxDecoration(
        border: rightBorder
            ? const Border(right: BorderSide(color: kSeferLine))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Expanded(
                child: Text(
                  m.category,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(
                    fontSize: 12.5,
                    fontWeight: FontWeight.w600,
                    color: kSeferInk,
                  ),
                ),
              ),
              Text(
                m.tierLabel.toUpperCase(),
                style: TextStyle(
                  fontSize: 9,
                  letterSpacing: 0.9,
                  fontWeight: FontWeight.w700,
                  color: accent,
                ),
              ),
            ],
          ),
          const SizedBox(height: 6),
          Row(
            children: [
              Expanded(
                child: LinearProgressIndicator(
                  value: m.progressToNext,
                  minHeight: 3.5,
                  backgroundColor: kSeferPaper,
                  color: accent,
                ),
              ),
              const SizedBox(width: 8),
              Text(
                m.tier == CategoryMasteryTier.master
                    ? '${m.count}'
                    : '${m.count}/${m.nextTarget}',
                style: TextStyle(
                  fontFamily: 'monospace',
                  fontSize: 10,
                  color: kSeferInk.withValues(alpha: 0.55),
                ),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

/// Reusable row representing an active daily or weekly capture quest.
class QuestTileRow extends StatelessWidget {
  final CollectorQuest quest;
  final VoidCallback? onCapture;

  const QuestTileRow({super.key, required this.quest, this.onCapture});

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 12),
      decoration: const BoxDecoration(
        border: Border(bottom: BorderSide(color: kSeferLine)),
      ),
      child: Row(
        children: [
          Container(
            width: 34,
            height: 34,
            alignment: Alignment.center,
            decoration: BoxDecoration(
              color: quest.completed
                  ? const Color(0xFF2E7D4F).withValues(alpha: 0.12)
                  : kSeferPaper,
              border: Border.all(
                color: quest.completed
                    ? const Color(0xFF2E7D4F).withValues(alpha: 0.4)
                    : kSeferLine,
              ),
            ),
            child: Icon(
              quest.completed
                  ? Icons.check_rounded
                  : (quest.isWeekly
                        ? Icons.auto_awesome_outlined
                        : Icons.flag_outlined),
              size: 17,
              color: quest.completed
                  ? const Color(0xFF2E7D4F)
                  : kSeferInk,
            ),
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
                        quest.title,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          fontSize: 13.5,
                          fontWeight: FontWeight.w600,
                          color: kSeferInk,
                        ),
                      ),
                    ),
                    const SizedBox(width: 6),
                    Text(
                      '+${quest.points}',
                      style: const TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFFB35C2E),
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  quest.subtitle,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    fontSize: 11.5,
                    color: kSeferInk.withValues(alpha: 0.58),
                  ),
                ),
                const SizedBox(height: 6),
                Row(
                  children: [
                    Expanded(
                      child: LinearProgressIndicator(
                        value: quest.progress,
                        minHeight: 3.5,
                        backgroundColor: kSeferPaper,
                        color: quest.completed
                            ? const Color(0xFF2E7D4F)
                            : kSeferInk,
                      ),
                    ),
                    const SizedBox(width: 8),
                    Text(
                      '${quest.current}/${quest.target}',
                      style: TextStyle(
                        fontFamily: 'monospace',
                        fontSize: 10,
                        color: kSeferInk.withValues(alpha: 0.55),
                      ),
                    ),
                  ],
                ),
              ],
            ),
          ),
          if (!quest.completed && onCapture != null) ...[
            const SizedBox(width: 10),
            GestureDetector(
              onTap: onCapture,
              child: Container(
                padding: const EdgeInsets.symmetric(
                  horizontal: 10,
                  vertical: 7,
                ),
                color: kSeferInk,
                child: const Text(
                  'Capture',
                  style: TextStyle(
                    fontSize: 11,
                    fontWeight: FontWeight.w600,
                    color: Colors.white,
                  ),
                ),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

/// Compact editorial strip at the top of [HomeScreen] linking to Rankings & StampCam.
class EditorialRankStrip extends StatelessWidget {
  final CollectorProgress progress;
  final int? globalRank;
  final VoidCallback onTapRank;
  final VoidCallback onTapQuest;

  const EditorialRankStrip({
    super.key,
    required this.progress,
    this.globalRank,
    required this.onTapRank,
    required this.onTapQuest,
  });

  @override
  Widget build(BuildContext context) {
    final quest = progress.primaryQuest;
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: kSeferLine),
          bottom: BorderSide(color: kSeferLine),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              flex: 5,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTapRank();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 7,
                          vertical: 4,
                        ),
                        color: kSeferInk,
                        child: Text(
                          globalRank != null ? '#$globalRank' : 'LV.${progress.tier.level}',
                          style: const TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w700,
                            color: Colors.white,
                          ),
                        ),
                      ),
                      const SizedBox(width: 9),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              '${progress.totalScore} pts · ${progress.tier.name}',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: kSeferInk,
                              ),
                            ),
                            Text(
                              progress.currentStreak > 0
                                  ? '${progress.currentStreak}d streak · ${progress.streakMultiplier.toStringAsFixed(1)}x'
                                  : 'Tap for Rankings',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 10.5,
                                color: kSeferInk.withValues(alpha: 0.55),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
            Container(width: 1, color: kSeferLine),
            Expanded(
              flex: 6,
              child: InkWell(
                onTap: () {
                  HapticFeedback.selectionClick();
                  onTapQuest();
                },
                child: Padding(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 14,
                    vertical: 10,
                  ),
                  child: Row(
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.center,
                          children: [
                            Text(
                              quest == null
                                  ? 'Capture a stamp'
                                  : (quest.completed
                                        ? 'Daily Goal Complete ✓'
                                        : '${quest.title} (+${quest.points})'),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w600,
                                color: quest?.completed == true
                                    ? const Color(0xFF2E7D4F)
                                    : kSeferInk,
                              ),
                            ),
                            const SizedBox(height: 4),
                            LinearProgressIndicator(
                              value: quest?.progress ?? 0,
                              minHeight: 3,
                              backgroundColor: kSeferPaper,
                              color: quest?.completed == true
                                  ? const Color(0xFF2E7D4F)
                                  : _amber,
                            ),
                          ],
                        ),
                      ),
                      const SizedBox(width: 8),
                      Container(
                        width: 28,
                        height: 28,
                        alignment: Alignment.center,
                        decoration: BoxDecoration(
                          color: kSeferPaper,
                          border: Border.all(color: kSeferLine),
                        ),
                        child: const Icon(
                          Icons.add_a_photo_outlined,
                          size: 14,
                          color: kSeferInk,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

/// 3-cell editorial streak header shown on [CalendarScreen].
class StreakBanner extends StatelessWidget {
  final CollectorProgress progress;
  final VoidCallback onCapture;

  const StreakBanner({
    super.key,
    required this.progress,
    required this.onCapture,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(
          top: BorderSide(color: kSeferLine),
        ),
      ),
      child: IntrinsicHeight(
        child: Row(
          children: [
            Expanded(
              child: _cell(
                label: 'STREAK',
                value: '${progress.currentStreak}d',
                sub: '${progress.streakMultiplier.toStringAsFixed(1)}x bonus',
                rightBorder: true,
              ),
            ),
            Expanded(
              child: _cell(
                label: 'BEST',
                value: '${progress.bestStreak}d',
                sub: '${progress.unlockedBadgesCount} seals',
                rightBorder: true,
              ),
            ),
            Expanded(
              child: InkWell(
                onTap: progress.capturedToday ? null : onCapture,
                child: _cell(
                  label: 'TODAY',
                  value: progress.capturedToday ? 'Done ✓' : 'Capture',
                  sub: progress.capturedToday ? 'Chain safe' : '+25 quest',
                  valueColor: progress.capturedToday
                      ? const Color(0xFF2E7D4F)
                      : const Color(0xFFB35C2E),
                  rightBorder: false,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _cell({
    required String label,
    required String value,
    required String sub,
    Color valueColor = kSeferInk,
    required bool rightBorder,
  }) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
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
              letterSpacing: 1.2,
              fontWeight: FontWeight.w600,
              color: kSeferInk.withValues(alpha: 0.5),
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            style: TextStyle(
              fontFamily: 'monospace',
              fontSize: 15,
              fontWeight: FontWeight.w800,
              color: valueColor,
            ),
          ),
          Text(
            sub,
            style: TextStyle(
              fontSize: 10.5,
              color: kSeferInk.withValues(alpha: 0.55),
            ),
          ),
        ],
      ),
    );
  }
}

/// Shows the animated post-capture score reward sheet in [ReviewScreen] and returns
/// `'capture'` if the user taps "Capture Another", or `'home'` otherwise.
Future<String> showCaptureRewardSheet(
  BuildContext context,
  CaptureRewardResult result,
) async {
  final choice = await showModalBottomSheet<String>(
    context: context,
    isDismissible: false,
    enableDrag: false,
    isScrollControlled: true,
    backgroundColor: kSeferPaper,
    shape: const RoundedRectangleBorder(borderRadius: BorderRadius.zero),
    builder: (ctx) => _CaptureRewardSheet(result: result),
  );
  return choice ?? 'home';
}

class _CaptureRewardSheet extends StatelessWidget {
  final CaptureRewardResult result;

  const _CaptureRewardSheet({required this.result});

  @override
  Widget build(BuildContext context) {
    final after = result.after;
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(20, 20, 20, 20),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                Text(
                  result.leveledUp ? 'TIER PROMOTION' : 'STAMP MINTED',
                  style: TextStyle(
                    fontSize: 10.5,
                    letterSpacing: 1.5,
                    fontWeight: FontWeight.w700,
                    color: result.leveledUp
                        ? const Color(0xFFB35C2E)
                        : kSeferInk.withValues(alpha: 0.55),
                  ),
                ),
                if (after.currentStreak > 0)
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    color: _amber.withValues(alpha: 0.2),
                    child: Text(
                      '${after.currentStreak}d streak · ${after.streakMultiplier.toStringAsFixed(1)}x',
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: Color(0xFF8C5300),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 8),
            TweenAnimationBuilder<int>(
              tween: IntTween(begin: 0, end: result.pointsGained),
              duration: const Duration(milliseconds: 650),
              curve: Curves.easeOutCubic,
              builder: (context, val, _) => Text(
                '+$val pts',
                style: const TextStyle(
                  fontFamily: 'serif',
                  fontStyle: FontStyle.italic,
                  fontSize: 38,
                  fontWeight: FontWeight.w700,
                  color: kSeferInk,
                  height: 1.05,
                ),
              ),
            ),
            const SizedBox(height: 14),
            if (result.breakdownItems.isNotEmpty)
              Container(
                decoration: BoxDecoration(
                  color: Colors.white,
                  border: Border.all(color: kSeferLine),
                ),
                child: Column(
                  children: [
                    for (int i = 0; i < result.breakdownItems.length; i++) ...[
                      if (i > 0) const Divider(height: 1, color: kSeferLine),
                      Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 14,
                          vertical: 9,
                        ),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              result.breakdownItems[i].label,
                              style: const TextStyle(
                                fontSize: 12.5,
                                color: kSeferInk,
                              ),
                            ),
                            Text(
                              '+${result.breakdownItems[i].points}',
                              style: const TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 12.5,
                                fontWeight: FontWeight.w700,
                                color: Color(0xFF2E7D4F),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ],
                  ],
                ),
              ),
            if (result.newlyCompletedQuests.isNotEmpty ||
                result.newlyUnlockedBadges.isNotEmpty ||
                result.leveledUp) ...[
              const SizedBox(height: 12),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  if (result.leveledUp)
                    _highlightPill(
                      Icons.military_tech_outlined,
                      'Promoted to ${after.tier.name}',
                      after.tier.accent,
                    ),
                  for (final q in result.newlyCompletedQuests)
                    _highlightPill(
                      Icons.check_circle_outline_rounded,
                      'Quest: ${q.title}',
                      const Color(0xFF2E7D4F),
                    ),
                  for (final b in result.newlyUnlockedBadges)
                    _highlightPill(
                      b.icon,
                      'Seal: ${b.title}',
                      const Color(0xFFD97706),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 14),
            Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: kSeferLine),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      Text(
                        '${after.tier.name} · ${after.totalScore} pts',
                        style: const TextStyle(
                          fontSize: 12.5,
                          fontWeight: FontWeight.w700,
                          color: kSeferInk,
                        ),
                      ),
                      Text(
                        after.nextTier != null
                            ? '${after.pointsToNextTier} to ${after.nextTier!.name}'
                            : 'Max Tier',
                        style: TextStyle(
                          fontSize: 11,
                          color: kSeferInk.withValues(alpha: 0.6),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  LinearProgressIndicator(
                    value: after.tierProgress,
                    minHeight: 5,
                    backgroundColor: kSeferPaper,
                    color: after.tier.accent,
                  ),
                ],
              ),
            ),
            const SizedBox(height: 16),
            Row(
              children: [
                Expanded(
                  child: OutlinedButton(
                    style: OutlinedButton.styleFrom(
                      foregroundColor: kSeferInk,
                      side: const BorderSide(color: kSeferLine),
                      backgroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    onPressed: () => Navigator.of(context).pop('home'),
                    child: const Text(
                      'Done',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  flex: 2,
                  child: FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: kSeferInk,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 14),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      Navigator.of(context).pop('capture');
                    },
                    icon: const Icon(Icons.add_a_photo_outlined, size: 17),
                    label: const Text(
                      'Capture Another',
                      style: TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _highlightPill(IconData icon, String text, Color accent) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
      decoration: BoxDecoration(
        color: accent.withValues(alpha: 0.12),
        border: Border.all(color: accent.withValues(alpha: 0.5)),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: accent),
          const SizedBox(width: 6),
          Text(
            text,
            style: TextStyle(
              fontSize: 11.5,
              fontWeight: FontWeight.w700,
              color: accent,
            ),
          ),
        ],
      ),
    );
  }
}
