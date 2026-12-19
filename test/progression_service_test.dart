import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sefer/models/stamp_post.dart';
import 'package:sefer/services/progression_service.dart';

StampPost _post({
  required int id,
  required String subject,
  required String category,
  required DateTime createdAt,
  String condition = 'Fine',
  double rarityScore = 50.0,
  String rarityTier = 'Rare',
  bool isDuplicate = false,
  bool isPublic = true,
  int likeCount = 0,
  double? lat,
  double? lng,
}) {
  return StampPost(
    id: id,
    ink: const Color(0xFF1A1A1A),
    val: 25,
    subject: subject,
    category: category,
    condition: condition,
    rarityScore: rarityScore,
    rarityTier: rarityTier,
    isDuplicate: isDuplicate,
    isPublic: isPublic,
    likeCount: likeCount,
    lat: lat,
    lng: lng,
    createdAt: createdAt,
  );
}

void main() {
  final today = DateTime(2026, 12, 19, 10, 0);

  group('ProgressionService', () {
    test('empty collection starts at Newcomer with 0 score and 4 quests', () {
      final p = ProgressionService.instance.computeFromPosts(
        const [],
        now: today,
      );
      expect(p.totalScore, 0);
      expect(p.publicScore, 0);
      expect(p.tier.name, 'Newcomer');
      expect(p.tier.level, 1);
      expect(p.currentStreak, 0);
      expect(p.bestStreak, 0);
      expect(p.capturedToday, isFalse);
      expect(p.quests.length, 4);
      expect(p.unlockedCategories, 0);
      expect(p.unlockedBadgesCount, 0);
    });

    test('scores unique discovery, category unlock, quality, GPS, public, and likes', () {
      final p = ProgressionService.instance.computeFromPosts(
        [
          _post(
            id: 1,
            subject: 'Espresso',
            category: 'Food',
            condition: 'Mint', // +10
            rarityScore: 60.0, // +18
            lat: 12.97,
            lng: 77.59, // +5
            isPublic: true, // +10
            likeCount: 2, // +10
            createdAt: today,
          ),
        ],
        now: today,
      );
      // capture: 15 (base) + 20 (new subject) + 40 (new category) = 75
      // quality: 18 + 10 + 5 = 33
      // streak multiplier on day 1 = 1.0x -> 0 extra
      // social: 10 (public) + 10 (2 likes) = 20
      expect(p.breakdown.capturePoints, 75);
      expect(p.breakdown.qualityPoints, 33);
      expect(p.breakdown.streakAndQuestPoints, 0);
      expect(p.breakdown.socialPoints, 20);
      expect(p.totalScore, 128);
      expect(p.publicScore, 128);
      expect(p.capturedToday, isTrue);
      expect(p.currentStreak, 1);
      expect(p.unlockedCategories, 1);
      expect(
        p.badges.firstWhere((b) => b.id == 'first_stamp').unlocked,
        isTrue,
      );
      expect(
        p.badges.firstWhere((b) => b.id == 'rare_hunter').unlocked,
        isTrue,
      );
    });

    test('reduces duplicate copy reward to prevent spam farming', () {
      final p = ProgressionService.instance.computeFromPosts(
        [
          _post(
            id: 1,
            subject: 'Camera',
            category: 'Electronics',
            createdAt: today,
            isPublic: false,
            rarityScore: 50.0,
            condition: 'Fine',
          ),
          _post(
            id: 2,
            subject: 'Camera',
            category: 'Electronics',
            createdAt: today,
            isDuplicate: true,
            isPublic: false,
            rarityScore: 90.0,
            condition: 'Mint',
          ),
        ],
        now: today,
      );
      // Primary: 75 capture + 20 quality = 95
      // Duplicate: +5 capture only
      expect(p.breakdown.capturePoints, 80);
      expect(p.breakdown.qualityPoints, 20);
      expect(p.duplicatesCount, 1);
      expect(p.publicScore, 0);
    });

    test('private stamps count toward personal score but not publicScore', () {
      final p = ProgressionService.instance.computeFromPosts(
        [
          _post(
            id: 1,
            subject: 'Book',
            category: 'Books',
            isPublic: false,
            createdAt: today,
          ),
          _post(
            id: 2,
            subject: 'Guitar',
            category: 'Music',
            isPublic: true,
            createdAt: today,
          ),
        ],
        now: today,
      );
      expect(p.totalScore, greaterThan(p.publicScore));
      expect(p.publicScore, 15 + 20 + 40 + 15 + 5 + 10);
    });

    test('computes consecutive day streak and caps multiplier at 1.5x', () {
      final posts = List.generate(
        7,
        (i) => _post(
          id: i + 1,
          subject: 'Item $i',
          category: 'Home',
          createdAt: today.subtract(Duration(days: 6 - i)),
        ),
      );
      final p = ProgressionService.instance.computeFromPosts(posts, now: today);
      expect(p.currentStreak, 7);
      expect(p.bestStreak, 7);
      expect(p.streakMultiplier, 1.5);
      expect(p.breakdown.streakAndQuestPoints, greaterThan(0));
      expect(
        p.badges.firstWhere((b) => b.id == 'streak_3').unlocked,
        isTrue,
      );
      expect(
        p.badges.firstWhere((b) => b.id == 'streak_7').unlocked,
        isTrue,
      );
    });

    test('assigns correct category mastery tiers across thresholds', () {
      final posts = <StampPost>[
        // Food: 15 -> Master
        for (int i = 0; i < 15; i++)
          _post(id: 100 + i, subject: 'Food $i', category: 'Food', createdAt: today),
        // Music: 7 -> Gold
        for (int i = 0; i < 7; i++)
          _post(id: 200 + i, subject: 'Music $i', category: 'Music', createdAt: today),
        // Books: 3 -> Silver
        for (int i = 0; i < 3; i++)
          _post(id: 300 + i, subject: 'Book $i', category: 'Books', createdAt: today),
        // Toys: 1 -> Bronze
        _post(id: 400, subject: 'Toy 1', category: 'Toys', createdAt: today),
      ];
      final p = ProgressionService.instance.computeFromPosts(posts, now: today);
      expect(p.masteryFor('Food').tier, CategoryMasteryTier.master);
      expect(p.masteryFor('Music').tier, CategoryMasteryTier.gold);
      expect(p.masteryFor('Books').tier, CategoryMasteryTier.silver);
      expect(p.masteryFor('Toys').tier, CategoryMasteryTier.bronze);
      expect(p.masteryFor('Animals').tier, CategoryMasteryTier.locked);
      expect(p.masteredCategories, 1);
      expect(p.unlockedCategories, 4);
    });

    test('tierForScore resolves levels and max tier accurately', () {
      expect(ProgressionService.tierForScore(0).current.name, 'Newcomer');
      expect(ProgressionService.tierForScore(150).current.name, 'Scout');
      expect(ProgressionService.tierForScore(450).current.name, 'Traveler');
      expect(ProgressionService.tierForScore(1000).current.name, 'Archivist');
      expect(ProgressionService.tierForScore(2000).current.name, 'Curator');
      final max = ProgressionService.tierForScore(5000);
      expect(max.current.name, 'Grandmaster');
      expect(max.next, isNull);
      expect(max.progress, 1.0);
    });

    test('previewCapturePoints gives lower score for merge duplicate and respects public toggle', () {
      final base = ProgressionService.instance.computeFromPosts(
        const [],
        now: today,
      );
      final pubNew = ProgressionService.instance.previewCapturePoints(
        current: base,
        existingPosts: const [],
        subject: 'Watch',
        category: 'Jewelry',
        condition: 'Mint',
        rarityScore: 60.0,
        isPublic: true,
        isMergeDuplicate: false,
      );
      final privNew = ProgressionService.instance.previewCapturePoints(
        current: base,
        existingPosts: const [],
        subject: 'Watch',
        category: 'Jewelry',
        condition: 'Mint',
        rarityScore: 60.0,
        isPublic: false,
        isMergeDuplicate: false,
      );
      final dup = ProgressionService.instance.previewCapturePoints(
        current: base,
        existingPosts: const [],
        subject: 'Watch',
        category: 'Jewelry',
        condition: 'Mint',
        rarityScore: 60.0,
        isPublic: false,
        isMergeDuplicate: true,
      );
      expect(pubNew, greaterThan(privNew));
      expect(privNew, greaterThan(dup));
      expect(dup, 5);
    });
  });
}
