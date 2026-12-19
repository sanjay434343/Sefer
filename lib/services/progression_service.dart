import 'dart:math' as math;

import 'package:flutter/material.dart';

import '../db/stamp_db.dart';
import '../models/stamp_post.dart';
import 'rarity_service.dart';

/// Collector passport rank tiers ordered from lowest to highest threshold.
class PassportTier {
  final int level;
  final String name;
  final int minScore;
  final Color accent;
  final String tagline;

  const PassportTier({
    required this.level,
    required this.name,
    required this.minScore,
    required this.accent,
    required this.tagline,
  });
}

const List<PassportTier> kPassportTiers = [
  PassportTier(
    level: 1,
    name: 'Newcomer',
    minScore: 0,
    accent: Color(0xFF6B6964),
    tagline: 'Freshly issued passport',
  ),
  PassportTier(
    level: 2,
    name: 'Scout',
    minScore: 150,
    accent: Color(0xFF2E7D4F),
    tagline: 'Spotting everyday wonders',
  ),
  PassportTier(
    level: 3,
    name: 'Traveler',
    minScore: 450,
    accent: Color(0xFF2D6A9F),
    tagline: 'Building a wide visual atlas',
  ),
  PassportTier(
    level: 4,
    name: 'Archivist',
    minScore: 1000,
    accent: Color(0xFF7B4BA2),
    tagline: 'Preserving rare & varied finds',
  ),
  PassportTier(
    level: 5,
    name: 'Curator',
    minScore: 2000,
    accent: Color(0xFFB35C2E),
    tagline: 'Master of curated sets',
  ),
  PassportTier(
    level: 6,
    name: 'Grandmaster',
    minScore: 4000,
    accent: Color(0xFFD97706),
    tagline: 'Top-tier Sefer philatelist',
  ),
];

enum CategoryMasteryTier { locked, bronze, silver, gold, master }

/// Mastery progress for one of the 16 [kCollectionCategories] folders.
class CategoryMastery {
  final String category;
  final int count;
  final CategoryMasteryTier tier;
  final int nextTarget;
  final String? nextTierLabel;

  const CategoryMastery({
    required this.category,
    required this.count,
    required this.tier,
    required this.nextTarget,
    this.nextTierLabel,
  });

  String get tierLabel => switch (tier) {
    CategoryMasteryTier.locked => 'Empty',
    CategoryMasteryTier.bronze => 'Bronze',
    CategoryMasteryTier.silver => 'Silver',
    CategoryMasteryTier.gold => 'Gold',
    CategoryMasteryTier.master => 'Master',
  };

  double get progressToNext {
    if (tier == CategoryMasteryTier.master) return 1.0;
    final prevTarget = switch (tier) {
      CategoryMasteryTier.locked => 0,
      CategoryMasteryTier.bronze => 1,
      CategoryMasteryTier.silver => 3,
      CategoryMasteryTier.gold => 7,
      CategoryMasteryTier.master => 15,
    };
    final span = math.max(1, nextTarget - prevTarget);
    return ((count - prevTarget) / span).clamp(0.0, 1.0);
  }
}

/// Philatelic milestone badge earned through captures, streaks, and discovery.
class CollectorBadge {
  final String id;
  final String title;
  final String description;
  final IconData icon;
  final int current;
  final int target;
  final bool unlocked;

  const CollectorBadge({
    required this.id,
    required this.title,
    required this.description,
    required this.icon,
    required this.current,
    required this.target,
    required this.unlocked,
  });
}

/// Active daily or weekly capture mission.
class CollectorQuest {
  final String id;
  final String periodKey;
  final String title;
  final String subtitle;
  final int points;
  final int current;
  final int target;
  final bool isWeekly;
  final String? targetCategory;

  const CollectorQuest({
    required this.id,
    required this.periodKey,
    required this.title,
    required this.subtitle,
    required this.points,
    required this.current,
    required this.target,
    this.isWeekly = false,
    this.targetCategory,
  });

  bool get completed => current >= target;
  double get progress => (current / math.max(1, target)).clamp(0.0, 1.0);
}

/// Itemized score breakdown adding up to [total].
class ScoreBreakdown {
  final int capturePoints;
  final int qualityPoints;
  final int streakAndQuestPoints;
  final int socialPoints;

  const ScoreBreakdown({
    required this.capturePoints,
    required this.qualityPoints,
    required this.streakAndQuestPoints,
    required this.socialPoints,
  });

  int get total =>
      capturePoints + qualityPoints + streakAndQuestPoints + socialPoints;
}

/// Complete snapshot of a collector's progression, mastery, streaks, and quests.
class CollectorProgress {
  final int totalScore;
  final int publicScore;
  final ScoreBreakdown breakdown;
  final PassportTier tier;
  final PassportTier? nextTier;
  final double tierProgress;
  final int totalStamps;
  final int uniqueCount;
  final int duplicatesCount;
  final int totalLikes;
  final int unlockedCategories;
  final int masteredCategories;
  final int currentStreak;
  final int bestStreak;
  final bool capturedToday;
  final List<CategoryMastery> categories;
  final List<CollectorBadge> badges;
  final List<CollectorQuest> quests;

  const CollectorProgress({
    required this.totalScore,
    required this.publicScore,
    required this.breakdown,
    required this.tier,
    required this.nextTier,
    required this.tierProgress,
    required this.totalStamps,
    required this.uniqueCount,
    required this.duplicatesCount,
    required this.totalLikes,
    required this.unlockedCategories,
    required this.masteredCategories,
    required this.currentStreak,
    required this.bestStreak,
    required this.capturedToday,
    required this.categories,
    required this.badges,
    required this.quests,
  });

  int get unlockedBadgesCount => badges.where((b) => b.unlocked).length;

  double get streakMultiplier =>
      1.0 + 0.1 * math.min(math.max(0, currentStreak - 1), 5);

  int get pointsToNextTier =>
      nextTier == null ? 0 : math.max(0, nextTier!.minScore - totalScore);

  CategoryMastery masteryFor(String category) {
    return categories.firstWhere(
      (c) => c.category == category,
      orElse: () => CategoryMastery(
        category: category,
        count: 0,
        tier: CategoryMasteryTier.locked,
        nextTarget: 1,
        nextTierLabel: 'Bronze',
      ),
    );
  }

  /// Picks the highest-priority incomplete quest (preferring daily category hunts).
  CollectorQuest? get primaryQuest {
    final incomplete = quests.where((q) => !q.completed).toList();
    if (incomplete.isEmpty) return quests.isNotEmpty ? quests.first : null;
    for (final q in incomplete) {
      if (q.targetCategory != null) return q;
    }
    return incomplete.first;
  }

  static CollectorProgress empty() => ProgressionService.instance.computeFromPosts(
    const [],
  );
}

/// Reward summary shown immediately after minting/saving a stamp.
class CaptureRewardResult {
  final int pointsGained;
  final CollectorProgress before;
  final CollectorProgress after;
  final List<CollectorBadge> newlyUnlockedBadges;
  final List<CollectorQuest> newlyCompletedQuests;
  final bool leveledUp;
  final List<({String label, int points})> breakdownItems;

  const CaptureRewardResult({
    required this.pointsGained,
    required this.before,
    required this.after,
    required this.newlyUnlockedBadges,
    required this.newlyCompletedQuests,
    required this.leveledUp,
    required this.breakdownItems,
  });
}

/// Central scoring, streak, mastery, badge, and quest engine for Sefer.
class ProgressionService {
  ProgressionService._();
  static final ProgressionService instance = ProgressionService._();

  final ValueNotifier<CollectorProgress> progress =
      ValueNotifier<CollectorProgress>(
        _computeInternal(const []),
      );

  /// Recomputes progression from [StampStore.posts] and local claimed quests,
  /// auto-claiming any completed daily/weekly quests.
  Future<CollectorProgress> refresh() async {
    final posts = StampStore.posts.value;
    final claimedIds = await StampDb.instance.getClaimedQuestIds();
    var snapshot = computeFromPosts(posts, claimedQuestIds: claimedIds);

    bool newlyClaimed = false;
    for (final q in snapshot.quests) {
      if (q.completed && !claimedIds.contains(q.id)) {
        await StampDb.instance.claimQuest(
          questId: q.id,
          periodKey: q.periodKey,
          title: q.title,
          points: q.points,
        );
        newlyClaimed = true;
      }
    }

    final questPts = await StampDb.instance.getTotalClaimedQuestPoints();
    final updatedClaimed =
        newlyClaimed ? await StampDb.instance.getClaimedQuestIds() : claimedIds;
    snapshot = computeFromPosts(
      posts,
      questBonusPoints: questPts,
      claimedQuestIds: updatedClaimed,
    );
    progress.value = snapshot;
    return snapshot;
  }

  /// Evaluates rewards right after saving a stamp, claiming finished quests
  /// and returning itemized gains for the celebration sheet.
  Future<CaptureRewardResult> evaluateAfterSave(
    CollectorProgress before,
  ) async {
    final beforeBadges = {
      for (final b in before.badges)
        if (b.unlocked) b.id,
    };
    final beforeCompletedQuests = {
      for (final q in before.quests)
        if (q.completed) q.id,
    };

    final after = await refresh();

    final newBadges = after.badges
        .where((b) => b.unlocked && !beforeBadges.contains(b.id))
        .toList();
    final newQuests = after.quests
        .where((q) => q.completed && !beforeCompletedQuests.contains(q.id))
        .toList();
    final delta = math.max(0, after.totalScore - before.totalScore);

    final items = <({String label, int points})>[];
    final capDiff = after.breakdown.capturePoints - before.breakdown.capturePoints;
    final qualDiff =
        after.breakdown.qualityPoints - before.breakdown.qualityPoints;
    final streakQuestDiff =
        after.breakdown.streakAndQuestPoints -
        before.breakdown.streakAndQuestPoints;
    final socialDiff = after.breakdown.socialPoints - before.breakdown.socialPoints;

    if (capDiff > 0) items.add((label: 'Capture & Discovery', points: capDiff));
    if (qualDiff > 0) items.add((label: 'Rarity & Condition', points: qualDiff));
    if (streakQuestDiff > 0) {
      items.add((label: 'Streak & Quests', points: streakQuestDiff));
    }
    if (socialDiff > 0) items.add((label: 'Public Share', points: socialDiff));

    return CaptureRewardResult(
      pointsGained: delta,
      before: before,
      after: after,
      newlyUnlockedBadges: newBadges,
      newlyCompletedQuests: newQuests,
      leveledUp: after.tier.level > before.tier.level,
      breakdownItems: items,
    );
  }

  /// Estimates points a stamp will award on [ReviewScreen] before saving.
  int previewCapturePoints({
    required CollectorProgress current,
    required List<StampPost> existingPosts,
    required String subject,
    required String category,
    required String condition,
    required double rarityScore,
    required bool isPublic,
    required bool isMergeDuplicate,
  }) {
    if (isMergeDuplicate) {
      return 5 + (isPublic ? 10 : 0);
    }
    int pts = 15; // base capture

    final normSubject = subject.trim().toLowerCase();
    final hasSubject = normSubject.isNotEmpty &&
        existingPosts.any((p) => p.subject.trim().toLowerCase() == normSubject);
    if (!hasSubject) pts += 20;

    final catMastery = current.masteryFor(category);
    if (catMastery.count == 0) pts += 40;

    final quality =
        (rarityScore * 0.30).round().clamp(0, 35) + _conditionBonus(condition);
    pts += quality;

    final nextStreak = current.capturedToday
        ? math.max(1, current.currentStreak)
        : current.currentStreak + 1;
    final mult = 1.0 + 0.1 * math.min(math.max(0, nextStreak - 1), 5);
    final withStreak = (pts * mult).round();

    int bonus = isPublic ? 10 : 0;
    for (final q in current.quests) {
      if (q.completed) continue;
      if (q.targetCategory == category) {
        bonus += q.points;
      } else if (q.id.startsWith('daily_capture_')) {
        bonus += q.points;
      } else if (isPublic && q.id.startsWith('daily_public_')) {
        bonus += q.points;
      }
    }
    return withStreak + bonus;
  }

  /// Pure deterministic calculation usable for both local and public collectors.
  CollectorProgress computeFromPosts(
    List<StampPost> posts, {
    int questBonusPoints = 0,
    Set<String> claimedQuestIds = const {},
    bool publicOnly = false,
    DateTime? now,
  }) {
    return _computeInternal(
      posts,
      questBonusPoints: questBonusPoints,
      claimedQuestIds: claimedQuestIds,
      publicOnly: publicOnly,
      now: now,
    );
  }

  static CollectorProgress _computeInternal(
    List<StampPost> inputPosts, {
    int questBonusPoints = 0,
    Set<String> claimedQuestIds = const {},
    bool publicOnly = false,
    DateTime? now,
  }) {
    final clock = now ?? DateTime.now();
    final filtered = publicOnly
        ? inputPosts.where((p) => p.isPublic).toList()
        : List<StampPost>.from(inputPosts);
    filtered.sort((a, b) => a.createdAt.compareTo(b.createdAt));

    final streakStats = _computeStreaks(filtered, clock);

    final seenSubjects = <String>{};
    final unlockedCategories = <String>{};
    final catCounts = <String, int>{for (final c in kCollectionCategories) c: 0};

    int capturePoints = 0;
    int qualityPoints = 0;
    int streakMultBonus = 0;
    int socialPoints = 0;

    int publicCapturePoints = 0;
    int publicQualityPoints = 0;
    int publicStreakBonus = 0;
    int publicSocialPoints = 0;
    final publicSubjects = <String>{};
    final publicCats = <String>{};

    int duplicatesCount = 0;
    int totalLikes = 0;
    int rareCount = 0;

    for (final p in filtered) {
      totalLikes += p.likeCount;
      final cat = p.resolvedCategory;
      catCounts[cat] = (catCounts[cat] ?? 0) + 1;

      final normSubj = p.subject.trim().toLowerCase();
      final subjKey = normSubj.isNotEmpty ? normSubj : '__id_${p.id}';
      final dayKey = _dayDate(p.createdAt);
      final dayStreak = streakStats.dayStreakMap[dayKey] ?? 1;
      final mult = 1.0 + 0.1 * math.min(math.max(0, dayStreak - 1), 5);

      if (p.isDuplicate) {
        duplicatesCount++;
        capturePoints += 5;
        if (p.isPublic) publicCapturePoints += 5;
        continue;
      }

      int baseCap = 15;
      if (seenSubjects.add(subjKey)) baseCap += 20;
      if (unlockedCategories.add(cat)) baseCap += 40;

      final effectiveRarity = p.rarityScore > 0
          ? p.rarityScore
          : RarityService.compute(
              issueYear: int.tryParse(p.year),
              condition: p.condition,
            ).score;
      if (effectiveRarity >= 50.0 ||
          p.rarityTier == 'Rare' ||
          p.rarityTier == 'Very rare') {
        rareCount++;
      }

      final qual = (effectiveRarity * 0.30).round().clamp(0, 35) +
          _conditionBonus(p.condition) +
          ((p.lat != null && p.lng != null) ? 5 : 0);

      final extraFromStreak = ((baseCap + qual) * (mult - 1.0)).round();
      final shareAndLikes = (p.isPublic ? 10 : 0) + p.likeCount * 5;

      capturePoints += baseCap;
      qualityPoints += qual;
      streakMultBonus += extraFromStreak;
      socialPoints += shareAndLikes;

      if (p.isPublic) {
        int pubBase = 15;
        if (publicSubjects.add(subjKey)) pubBase += 20;
        if (publicCats.add(cat)) pubBase += 40;
        final pubExtraStreak = ((pubBase + qual) * (mult - 1.0)).round();
        publicCapturePoints += pubBase;
        publicQualityPoints += qual;
        publicStreakBonus += pubExtraStreak;
        publicSocialPoints += 10 + p.likeCount * 5;
      }
    }

    final breakdown = ScoreBreakdown(
      capturePoints: capturePoints,
      qualityPoints: qualityPoints,
      streakAndQuestPoints: streakMultBonus + questBonusPoints,
      socialPoints: socialPoints,
    );
    final totalScore = breakdown.total;
    final publicScore = publicCapturePoints +
        publicQualityPoints +
        publicStreakBonus +
        publicSocialPoints;

    final tierInfo = tierForScore(totalScore);

    final categories = kCollectionCategories.map((c) {
      final count = catCounts[c] ?? 0;
      return _masteryFor(c, count);
    }).toList();
    final unlockedCount = categories.where((c) => c.count > 0).length;
    final masteredCount = categories
        .where((c) => c.tier == CategoryMasteryTier.master)
        .length;

    final badges = _buildBadges(
      totalStamps: filtered.length,
      bestStreak: streakStats.bestStreak,
      rareCount: rareCount,
      unlockedCategories: unlockedCount,
      totalLikes: totalLikes,
    );

    final quests = _buildQuests(
      posts: filtered,
      now: clock,
      claimedQuestIds: claimedQuestIds,
    );

    return CollectorProgress(
      totalScore: totalScore,
      publicScore: publicScore,
      breakdown: breakdown,
      tier: tierInfo.current,
      nextTier: tierInfo.next,
      tierProgress: tierInfo.progress,
      totalStamps: filtered.length,
      uniqueCount: seenSubjects.length,
      duplicatesCount: duplicatesCount,
      totalLikes: totalLikes,
      unlockedCategories: unlockedCount,
      masteredCategories: masteredCount,
      currentStreak: streakStats.currentStreak,
      bestStreak: streakStats.bestStreak,
      capturedToday: streakStats.capturedToday,
      categories: categories,
      badges: badges,
      quests: quests,
    );
  }

  /// Resolves the active [PassportTier], next tier, and 0..1 progress bar value.
  static ({PassportTier current, PassportTier? next, double progress})
  tierForScore(int score) {
    PassportTier current = kPassportTiers.first;
    PassportTier? next;
    for (int i = 0; i < kPassportTiers.length; i++) {
      if (score >= kPassportTiers[i].minScore) {
        current = kPassportTiers[i];
        next = i + 1 < kPassportTiers.length ? kPassportTiers[i + 1] : null;
      }
    }
    if (next == null) {
      return (current: current, next: null, progress: 1.0);
    }
    final span = math.max(1, next.minScore - current.minScore);
    final prog = ((score - current.minScore) / span).clamp(0.0, 1.0);
    return (current: current, next: next, progress: prog);
  }

  static int _conditionBonus(String condition) {
    switch (condition.trim().toLowerCase()) {
      case 'mint':
        return 10;
      case 'fine':
      case 'lightly used':
        return 5;
      case 'used':
        return 2;
      default:
        return 3;
    }
  }

  static CategoryMastery _masteryFor(String category, int count) {
    if (count >= 15) {
      return CategoryMastery(
        category: category,
        count: count,
        tier: CategoryMasteryTier.master,
        nextTarget: 15,
      );
    }
    if (count >= 7) {
      return CategoryMastery(
        category: category,
        count: count,
        tier: CategoryMasteryTier.gold,
        nextTarget: 15,
        nextTierLabel: 'Master',
      );
    }
    if (count >= 3) {
      return CategoryMastery(
        category: category,
        count: count,
        tier: CategoryMasteryTier.silver,
        nextTarget: 7,
        nextTierLabel: 'Gold',
      );
    }
    if (count >= 1) {
      return CategoryMastery(
        category: category,
        count: count,
        tier: CategoryMasteryTier.bronze,
        nextTarget: 3,
        nextTierLabel: 'Silver',
      );
    }
    return CategoryMastery(
      category: category,
      count: 0,
      tier: CategoryMasteryTier.locked,
      nextTarget: 1,
      nextTierLabel: 'Bronze',
    );
  }

  static DateTime _dayDate(DateTime dt) => DateTime(dt.year, dt.month, dt.day);

  static ({
    int currentStreak,
    int bestStreak,
    bool capturedToday,
    Map<DateTime, int> dayStreakMap,
  })
  _computeStreaks(List<StampPost> posts, DateTime now) {
    if (posts.isEmpty) {
      return (
        currentStreak: 0,
        bestStreak: 0,
        capturedToday: false,
        dayStreakMap: const {},
      );
    }

    final distinctDays = posts.map((p) => _dayDate(p.createdAt)).toSet().toList()
      ..sort();
    final dayStreakMap = <DateTime, int>{};

    int run = 0;
    int best = 0;
    DateTime? prev;
    for (final day in distinctDays) {
      if (prev != null && day.difference(prev).inDays == 1) {
        run++;
      } else {
        run = 1;
      }
      dayStreakMap[day] = run;
      if (run > best) best = run;
      prev = day;
    }

    final today = _dayDate(now);
    final yesterday = today.subtract(const Duration(days: 1));
    final daySet = distinctDays.toSet();
    final capturedToday = daySet.contains(today);

    int current = 0;
    DateTime cursor = capturedToday ? today : yesterday;
    while (daySet.contains(cursor)) {
      current++;
      cursor = cursor.subtract(const Duration(days: 1));
    }

    return (
      currentStreak: current,
      bestStreak: best,
      capturedToday: capturedToday,
      dayStreakMap: dayStreakMap,
    );
  }

  static List<CollectorBadge> _buildBadges({
    required int totalStamps,
    required int bestStreak,
    required int rareCount,
    required int unlockedCategories,
    required int totalLikes,
  }) {
    final defs = [
      (
        id: 'first_stamp',
        title: 'First Issue',
        desc: 'Mint your very first stamp',
        icon: Icons.verified_outlined,
        cur: totalStamps,
        target: 1,
      ),
      (
        id: 'shutterbug',
        title: 'Shutterbug',
        desc: 'Collect 10 stamps',
        icon: Icons.camera_alt_outlined,
        cur: totalStamps,
        target: 10,
      ),
      (
        id: 'archivist_25',
        title: 'Archivist',
        desc: 'Collect 25 stamps',
        icon: Icons.inventory_2_outlined,
        cur: totalStamps,
        target: 25,
      ),
      (
        id: 'grand_vault',
        title: 'Grand Vault',
        desc: 'Collect 50 stamps',
        icon: Icons.account_balance_outlined,
        cur: totalStamps,
        target: 50,
      ),
      (
        id: 'streak_3',
        title: 'Streak Spark',
        desc: 'Capture 3 days in a row',
        icon: Icons.local_fire_department_outlined,
        cur: bestStreak,
        target: 3,
      ),
      (
        id: 'streak_7',
        title: 'Weekly Flame',
        desc: 'Capture 7 days in a row',
        icon: Icons.whatshot_outlined,
        cur: bestStreak,
        target: 7,
      ),
      (
        id: 'rare_hunter',
        title: 'Rare Hunter',
        desc: 'Mint a Rare or Very Rare stamp',
        icon: Icons.auto_awesome_outlined,
        cur: rareCount,
        target: 1,
      ),
      (
        id: 'half_atlas',
        title: 'Half Atlas',
        desc: 'Unlock 8 of 16 categories',
        icon: Icons.grid_view_rounded,
        cur: unlockedCategories,
        target: 8,
      ),
      (
        id: 'full_atlas',
        title: 'Full Atlas',
        desc: 'Unlock all 16 categories',
        icon: Icons.public_rounded,
        cur: unlockedCategories,
        target: 16,
      ),
      (
        id: 'crowd_favorite',
        title: 'Beloved',
        desc: 'Earn 10 likes from collectors',
        icon: Icons.favorite_border_rounded,
        cur: totalLikes,
        target: 10,
      ),
    ];

    return defs
        .map(
          (d) => CollectorBadge(
            id: d.id,
            title: d.title,
            description: d.desc,
            icon: d.icon,
            current: d.cur.clamp(0, d.target),
            target: d.target,
            unlocked: d.cur >= d.target,
          ),
        )
        .toList();
  }

  static List<CollectorQuest> _buildQuests({
    required List<StampPost> posts,
    required DateTime now,
    required Set<String> claimedQuestIds,
  }) {
    final today = _dayDate(now);
    final dayKey =
        '${today.year}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

    // Keep today's target category stable all day based on pre-today counts.
    final priorCounts = <String, int>{for (final c in kCollectionCategories) c: 0};
    final todayPosts = <StampPost>[];
    for (final p in posts) {
      if (_dayDate(p.createdAt) == today) {
        todayPosts.add(p);
      } else {
        final c = p.resolvedCategory;
        priorCounts[c] = (priorCounts[c] ?? 0) + 1;
      }
    }

    final emptyBeforeToday = kCollectionCategories
        .where((c) => (priorCounts[c] ?? 0) == 0)
        .toList();
    final catPool = emptyBeforeToday.isNotEmpty
        ? emptyBeforeToday
        : (List<String>.from(kCollectionCategories)
            ..sort(
              (a, b) => (priorCounts[a] ?? 0).compareTo(priorCounts[b] ?? 0),
            ))
            .take(4)
            .toList();

    final daySeed = today.year * 372 + today.month * 31 + today.day;
    final targetCat = catPool[daySeed % catPool.length];
    final isEmptyCat = (priorCounts[targetCat] ?? 0) == 0;

    final todayCatHits = todayPosts
        .where((p) => p.resolvedCategory == targetCat)
        .length;
    final todayPublicHits = todayPosts.where((p) => p.isPublic).length;

    // Weekly variety quest (Monday start)
    final weekStart = today.subtract(Duration(days: today.weekday - 1));
    final weekKey =
        '${weekStart.year}-${weekStart.month.toString().padLeft(2, '0')}-${weekStart.day.toString().padLeft(2, '0')}';
    final weekCats = posts
        .where((p) => !_dayDate(p.createdAt).isBefore(weekStart))
        .map((p) => p.resolvedCategory)
        .toSet()
        .length;

    final dailyCapId = 'daily_capture_$dayKey';
    final dailyCatId = 'daily_cat_${dayKey}_$targetCat';
    final dailyPubId = 'daily_public_$dayKey';
    final weeklyId = 'weekly_variety_$weekKey';

    return [
      CollectorQuest(
        id: dailyCapId,
        periodKey: dayKey,
        title: 'Daily Shutter',
        subtitle: 'Capture 1 new stamp today',
        points: 25,
        current: claimedQuestIds.contains(dailyCapId)
            ? 1
            : todayPosts.length.clamp(0, 1),
        target: 1,
      ),
      CollectorQuest(
        id: dailyCatId,
        periodKey: dayKey,
        title: isEmptyCat ? 'Unlock $targetCat' : 'Hunt: $targetCat',
        subtitle: isEmptyCat
            ? 'Fill your empty $targetCat folder'
            : 'Capture a $targetCat stamp today',
        points: 45,
        current: claimedQuestIds.contains(dailyCatId)
            ? 1
            : todayCatHits.clamp(0, 1),
        target: 1,
        targetCategory: targetCat,
      ),
      CollectorQuest(
        id: dailyPubId,
        periodKey: dayKey,
        title: 'Explore Showcase',
        subtitle: 'Share 1 public stamp to Explore',
        points: 25,
        current: claimedQuestIds.contains(dailyPubId)
            ? 1
            : todayPublicHits.clamp(0, 1),
        target: 1,
      ),
      CollectorQuest(
        id: weeklyId,
        periodKey: weekKey,
        title: 'Weekly Atlas',
        subtitle: 'Collect across 3 categories this week',
        points: 60,
        current: claimedQuestIds.contains(weeklyId)
            ? 3
            : weekCats.clamp(0, 3),
        target: 3,
        isWeekly: true,
      ),
    ];
  }
}
