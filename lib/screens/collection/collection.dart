import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
import '../../services/progression_service.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/stamp_reveal/stamp_reveal.dart';
import '../../widget/textured_stamp/textured_stamp.dart';

class CollectionScreen extends StatefulWidget {
  const CollectionScreen({super.key});

  @override
  State<CollectionScreen> createState() => _CollectionScreenState();
}

class _CollectionScreenState extends State<CollectionScreen> {
  Map<String, int> _counts = {};
  Map<String, List<Map<String, dynamic>>> _grouped = {};

  static const _bgColor = Color(0xFFF7F6F2);
  static const _inkColor = Color(0xFF1A1A1A);
  static const _borderColor = Color(0xFFE0DDD5);

  static const _categories = [
    (
      id: 'All',
      title: 'All',
      icon: Icons.grid_view_rounded,
      accent: Color(0xFF1A1A1A),
    ),
    (
      id: 'Electronics',
      title: 'Electronics',
      icon: Icons.devices_rounded,
      accent: Color(0xFF2D6A9F),
    ),
    (
      id: 'Clothing',
      title: 'Clothing',
      icon: Icons.checkroom_rounded,
      accent: Color(0xFFC04851),
    ),
    (
      id: 'Food',
      title: 'Food',
      icon: Icons.restaurant_rounded,
      accent: Color(0xFFB35C2E),
    ),
    (
      id: 'Home',
      title: 'Home',
      icon: Icons.home_rounded,
      accent: Color(0xFF3A7D7C),
    ),
    (
      id: 'Health',
      title: 'Health',
      icon: Icons.favorite_border_rounded,
      accent: Color(0xFF2E7D4F),
    ),
    (
      id: 'Beauty',
      title: 'Beauty',
      icon: Icons.spa_rounded,
      accent: Color(0xFF9E4770),
    ),
    (
      id: 'Sports',
      title: 'Sports',
      icon: Icons.sports_basketball_rounded,
      accent: Color(0xFFD96B27),
    ),
    (
      id: 'Vehicles',
      title: 'Vehicles',
      icon: Icons.directions_car_rounded,
      accent: Color(0xFF3B5998),
    ),
    (
      id: 'Toys',
      title: 'Toys',
      icon: Icons.toys_rounded,
      accent: Color(0xFF8C6D23),
    ),
    (
      id: 'Tools',
      title: 'Tools',
      icon: Icons.build_rounded,
      accent: Color(0xFF5A6570),
    ),
    (
      id: 'Books',
      title: 'Books',
      icon: Icons.menu_book_rounded,
      accent: Color(0xFF7B4BA2),
    ),
    (
      id: 'Animals',
      title: 'Animals',
      icon: Icons.pets_rounded,
      accent: Color(0xFF4F7A4F),
    ),
    (
      id: 'Land',
      title: 'Land',
      icon: Icons.landscape_rounded,
      accent: Color(0xFF2E7D4F),
    ),
    (
      id: 'Office',
      title: 'Office',
      icon: Icons.work_outline_rounded,
      accent: Color(0xFF4A5568),
    ),
    (
      id: 'Jewelry',
      title: 'Jewelry',
      icon: Icons.diamond_outlined,
      accent: Color(0xFF9C7A3C),
    ),
    (
      id: 'Music',
      title: 'Music',
      icon: Icons.music_note_rounded,
      accent: Color(0xFF805AD5),
    ),
  ];

  @override
  void initState() {
    super.initState();
    _loadCounts();
    StampStore.posts.addListener(_onPostsChanged);
  }

  void _onPostsChanged() {
    _loadCounts();
  }

  @override
  void dispose() {
    StampStore.posts.removeListener(_onPostsChanged);
    super.dispose();
  }

  Future<void> _loadCounts() async {
    final all = await StampDb.instance.getCollectionPage(
      filter: 'All',
      limit: 1000,
    );
    final nextCounts = <String, int>{};
    final nextGrouped = <String, List<Map<String, dynamic>>>{};
    for (final cat in _categories) {
      nextCounts[cat.id] = 0;
      nextGrouped[cat.id] = [];
    }
    nextCounts['All'] = all.length;
    nextGrouped['All'] = List<Map<String, dynamic>>.from(all);
    for (final r in all) {
      final storedCat = (r['category'] ?? '').toString();
      final catId = kCollectionCategories.contains(storedCat)
          ? storedCat
          : inferCategoryFromDescription(
              '${r['subject'] ?? ''} ${r['raw_description'] ?? ''}',
            );
      nextGrouped[catId]?.add(r);
      nextCounts[catId] = (nextCounts[catId] ?? 0) + 1;
    }
    if (mounted) {
      setState(() {
        _counts = nextCounts;
        _grouped = nextGrouped;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        foregroundColor: _inkColor,
        elevation: 0,
        title: const Text(
          'Collection',
          style: TextStyle(fontFamily: 'serif', fontStyle: FontStyle.italic),
        ),
        actions: [
          IconButton(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedSearch01,
              color: _inkColor,
              size: 22,
            ),
            onPressed: () => context.push('/search'),
          ),
          IconButton(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedAnalytics01,
              color: _inkColor,
              size: 22,
            ),
            onPressed: () => context.push('/stats'),
          ),
        ],
      ),
      body: ValueListenableBuilder<CollectorProgress>(
        valueListenable: ProgressionService.instance.progress,
        builder: (context, prog, _) {
          final quest = prog.primaryQuest;
          return Column(
            children: [
              // Editorial Atlas Mastery Header
              Container(
                padding: const EdgeInsets.fromLTRB(16, 12, 16, 12),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(color: _borderColor),
                    bottom: BorderSide(color: _borderColor),
                  ),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        Text(
                          '${prog.unlockedCategories} / ${kCollectionCategories.length} Categories Unlocked',
                          style: const TextStyle(
                            color: _inkColor,
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                        Text(
                          '${prog.masteredCategories} Mastered',
                          style: TextStyle(
                            fontFamily: 'monospace',
                            fontSize: 11,
                            fontWeight: FontWeight.w600,
                            color: _inkColor.withValues(alpha: 0.58),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 7),
                    LinearProgressIndicator(
                      value: (prog.unlockedCategories /
                              kCollectionCategories.length)
                          .clamp(0.0, 1.0),
                      minHeight: 4,
                      backgroundColor: _bgColor,
                      color: const Color(0xFF2E7D4F),
                    ),
                    if (quest != null && !quest.completed) ...[
                      const SizedBox(height: 10),
                      Row(
                        children: [
                          Expanded(
                            child: Text(
                              'Quest: ${quest.title} (+${quest.points} pts)',
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontSize: 11.5,
                                fontWeight: FontWeight.w600,
                                color: _inkColor.withValues(alpha: 0.72),
                              ),
                            ),
                          ),
                          const SizedBox(width: 8),
                          GestureDetector(
                            onTap: () => context.push('/stamp-cam'),
                            child: Container(
                              padding: const EdgeInsets.symmetric(
                                horizontal: 10,
                                vertical: 5,
                              ),
                              color: _inkColor,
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
                      ),
                    ],
                  ],
                ),
              ),
              Expanded(
                child: GridView.builder(
                  padding: const EdgeInsets.only(bottom: 108),
                  gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                    crossAxisCount: 2,
                    crossAxisSpacing: 0,
                    mainAxisSpacing: 0,
                    childAspectRatio: 0.80,
                  ),
                  itemCount: _categories.length,
                  itemBuilder: (context, i) {
                    final cat = _categories[i];
                    final isLeft = i.isEven;
                    final count = _counts[cat.id] ?? 0;
                    final mastery = cat.id == 'All'
                        ? null
                        : prog.masteryFor(cat.id);
                    final masteryColor = mastery == null
                        ? _inkColor
                        : categoryMasteryColor(mastery.tier);

                    return StampReveal(
                      index: i,
                      child: InkWell(
                        onTap: () => context.push(
                          '/collection/${cat.id}',
                          extra: cat.title,
                        ),
                        child: Container(
                          padding: const EdgeInsets.fromLTRB(16, 14, 16, 12),
                          decoration: BoxDecoration(
                            border: Border(
                              top: BorderSide.none,
                              right: isLeft
                                  ? const BorderSide(color: _borderColor)
                                  : BorderSide.none,
                              bottom: const BorderSide(color: _borderColor),
                            ),
                          ),
                          child: Column(
                            mainAxisAlignment: MainAxisAlignment.center,
                            children: [
                              _FolderPocket(
                                index: i,
                                icon: cat.icon,
                                accent: cat.accent,
                                stamps: _grouped[cat.id] ?? const [],
                              ),
                              const SizedBox(height: 12),
                              Row(
                                mainAxisAlignment: MainAxisAlignment.center,
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  Flexible(
                                    child: Text(
                                      cat.title,
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: const TextStyle(
                                        color: _inkColor,
                                        fontSize: 13.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                  const SizedBox(width: 6),
                                  Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 6,
                                      vertical: 2,
                                    ),
                                    decoration: BoxDecoration(
                                      color: const Color(0xFFEAE7DF),
                                      borderRadius: BorderRadius.circular(6),
                                    ),
                                    child: Text(
                                      '$count',
                                      style: TextStyle(
                                        color: _inkColor.withValues(alpha: 0.7),
                                        fontSize: 11,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                              if (mastery != null) ...[
                                const SizedBox(height: 8),
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Container(
                                      padding: const EdgeInsets.symmetric(
                                        horizontal: 5,
                                        vertical: 1.5,
                                      ),
                                      decoration: BoxDecoration(
                                        color: masteryColor.withValues(
                                          alpha: 0.12,
                                        ),
                                        border: Border.all(
                                          color: masteryColor.withValues(
                                            alpha: 0.4,
                                          ),
                                        ),
                                      ),
                                      child: Text(
                                        mastery.tierLabel.toUpperCase(),
                                        style: TextStyle(
                                          fontSize: 8.5,
                                          letterSpacing: 0.8,
                                          fontWeight: FontWeight.w700,
                                          color: masteryColor,
                                        ),
                                      ),
                                    ),
                                    Text(
                                      mastery.tier == CategoryMasteryTier.master
                                          ? 'MAX'
                                          : '${mastery.count}/${mastery.nextTarget}',
                                      style: TextStyle(
                                        fontFamily: 'monospace',
                                        fontSize: 9.5,
                                        color: _inkColor.withValues(alpha: 0.5),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 4),
                                LinearProgressIndicator(
                                  value: mastery.progressToNext,
                                  minHeight: 3,
                                  backgroundColor: const Color(0xFFEAE7DF),
                                  color: masteryColor,
                                ),
                              ],
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _FolderPocket extends StatelessWidget {
  final int index;
  final IconData icon;
  final Color accent;
  final List<Map<String, dynamic>> stamps;

  const _FolderPocket({
    required this.index,
    required this.icon,
    required this.accent,
    required this.stamps,
  });

  Widget _peekStamp(Map<String, dynamic> row) {
    return TexturedStamp(
      width: 52,
      height: 62,
      imagePath: row['image_path'] as String?,
      title: '',
      subtitle: '',
      year: '',
      styleId: row['style_id'] as String?,
      textureId: row['texture_id'] as String?,
      compact: true,
    );
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 118,
      height: 102,
      child: Stack(
        clipBehavior: Clip.none,
        alignment: Alignment.bottomCenter,
        children: [
          if (stamps.isNotEmpty)
            Positioned(
              top: 2,
              left: 14,
              child: StampReveal(
                index: index,
                extraDelayMs: 90,
                beginScale: 0.80,
                curve: Curves.easeOutBack,
                child: Transform.rotate(
                  angle: -0.09,
                  child: _peekStamp(stamps[0]),
                ),
              ),
            ),
          if (stamps.length > 1)
            Positioned(
              top: 0,
              right: 16,
              child: StampReveal(
                index: index,
                extraDelayMs: 140,
                beginScale: 0.80,
                curve: Curves.easeOutBack,
                child: Transform.rotate(
                  angle: 0.08,
                  child: _peekStamp(stamps[1]),
                ),
              ),
            ),
          Container(
            width: 112,
            height: 76,
            decoration: BoxDecoration(
              gradient: const LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [Color(0xFFEBE9E4), Color(0xFFDFDDD7)],
              ),
              borderRadius: BorderRadius.circular(16),
              border: Border.all(color: Colors.white, width: 1.2),
              boxShadow: [
                BoxShadow(
                  color: Colors.black.withValues(alpha: 0.06),
                  blurRadius: 8,
                  offset: const Offset(0, 3),
                ),
              ],
            ),
            child: Stack(
              children: [
                Positioned(
                  right: 10,
                  bottom: 10,
                  child: Container(
                    width: 28,
                    height: 28,
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(8),
                      boxShadow: [
                        BoxShadow(
                          color: Colors.black.withValues(alpha: 0.08),
                          blurRadius: 4,
                          offset: const Offset(0, 1),
                        ),
                      ],
                    ),
                    child: Icon(icon, color: accent, size: 17),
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
