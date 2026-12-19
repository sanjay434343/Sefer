import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
import '../../services/progression_service.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/stamp_grid/stamp_grid.dart';

class CollectionDetailScreen extends StatefulWidget {
  final String filter;
  final String title;

  const CollectionDetailScreen({
    super.key,
    required this.filter,
    required this.title,
  });

  @override
  State<CollectionDetailScreen> createState() => _CollectionDetailScreenState();
}

class _CollectionDetailScreenState extends State<CollectionDetailScreen> {
  List<Map<String, dynamic>> _rows = [];
  bool _loading = true;

  static const _bgColor = Color(0xFFF7F6F2);
  static const _inkColor = Color(0xFF1A1A1A);
  static const _borderColor = Color(0xFFE0DDD5);

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    late final List<Map<String, dynamic>> rows;
    if (kCollectionCategories.contains(widget.filter)) {
      final all = await StampDb.instance.getCollectionPage(
        filter: 'All',
        limit: 1000,
      );
      rows = all.where((r) {
        final storedCat = (r['category'] ?? '').toString();
        final catId = kCollectionCategories.contains(storedCat)
            ? storedCat
            : inferCategoryFromDescription(
                '${r['subject'] ?? ''} ${r['raw_description'] ?? ''}',
              );
        return catId == widget.filter;
      }).toList();
    } else {
      rows = await StampDb.instance.getCollectionPage(
        filter: widget.filter,
        limit: 50,
      );
    }
    if (mounted) {
      setState(() {
        _rows = rows;
        _loading = false;
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: SafeArea(
        bottom: false,
        child: Column(
          children: [
            // Top bar with floating circular back button + category title
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
              child: Row(
                children: [
                  GestureDetector(
                    onTap: () => context.pop(),
                    child: Container(
                      width: 42,
                      height: 42,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: _borderColor),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.06),
                            blurRadius: 8,
                            offset: const Offset(0, 2),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.arrow_back_rounded,
                        color: _inkColor,
                        size: 20,
                      ),
                    ),
                  ),
                  const SizedBox(width: 14),
                  Expanded(
                    child: Text(
                      widget.title,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(
                        color: _inkColor,
                        fontFamily: 'serif',
                        fontStyle: FontStyle.italic,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  GestureDetector(
                    onTap: () => context.push('/stamp-cam'),
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 8,
                      ),
                      color: _inkColor,
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          const Icon(
                            Icons.add_a_photo_outlined,
                            color: Colors.white,
                            size: 14,
                          ),
                          const SizedBox(width: 6),
                          Text(
                            'Capture',
                            style: const TextStyle(
                              color: Colors.white,
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),

            if (kCollectionCategories.contains(widget.filter))
              ValueListenableBuilder<CollectorProgress>(
                valueListenable: ProgressionService.instance.progress,
                builder: (context, prog, _) {
                  final mastery = prog.masteryFor(widget.filter);
                  final accent = categoryMasteryColor(mastery.tier);
                  return Container(
                    padding: const EdgeInsets.fromLTRB(16, 10, 16, 12),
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
                              '${mastery.tierLabel.toUpperCase()} MASTERY',
                              style: TextStyle(
                                fontSize: 10,
                                letterSpacing: 1.2,
                                fontWeight: FontWeight.w700,
                                color: accent,
                              ),
                            ),
                            Text(
                              mastery.nextTierLabel != null
                                  ? '${mastery.count}/${mastery.nextTarget} to ${mastery.nextTierLabel}'
                                  : '${mastery.count} collected · Mastered',
                              style: TextStyle(
                                fontFamily: 'monospace',
                                fontSize: 11,
                                color: _inkColor.withValues(alpha: 0.6),
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 6),
                        LinearProgressIndicator(
                          value: mastery.progressToNext,
                          minHeight: 4,
                          backgroundColor: _bgColor,
                          color: accent,
                        ),
                      ],
                    ),
                  );
                },
              ),

            // Home-style 2-column hairline stamp grid
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _rows.isEmpty
                      ? Center(
                          child: Padding(
                            padding: const EdgeInsets.all(24),
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                const Text(
                                  'No matching stamps yet',
                                  style: TextStyle(
                                    color: _inkColor,
                                    fontFamily: 'serif',
                                    fontStyle: FontStyle.italic,
                                    fontSize: 18,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                FilledButton.icon(
                                  style: FilledButton.styleFrom(
                                    backgroundColor: _inkColor,
                                    foregroundColor: Colors.white,
                                    shape: const RoundedRectangleBorder(
                                      borderRadius: BorderRadius.zero,
                                    ),
                                  ),
                                  onPressed: () => context.push('/stamp-cam'),
                                  icon: const Icon(
                                    Icons.add_a_photo_outlined,
                                    size: 16,
                                  ),
                                  label: Text('Capture ${widget.title}'),
                                ),
                              ],
                            ),
                          ),
                        )
                      : GridView.builder(
                          padding: const EdgeInsets.only(bottom: 32),
                          gridDelegate: kStampGridDelegate,
                          itemCount: _rows.length,
                          itemBuilder: (context, i) {
                            final r = _rows[i];
                            final stampId = r['stamp_id'] as int;
                            final subject = (r['subject'] ?? '').toString();
                            final year = (r['year'] ?? '').toString();
                            final country =
                                (r['country'] ?? 'Unknown').toString();
                            final denom =
                                (r['denomination'] ?? r['postage_val'] ?? '')
                                    .toString();
                            final title = subject.isNotEmpty
                                ? '$subject${year.isNotEmpty ? ' ($year)' : ''}'
                                : 'Stamp #$stampId';

                            return StampGridCard(
                              index: i,
                              title: title,
                              imagePath: r['image_path'] as String?,
                              stampTitle: subject.isNotEmpty
                                  ? subject
                                  : 'Stamp #$stampId',
                              country: country,
                              year: year,
                              secondary: denom,
                              styleId: r['style_id'] as String?,
                              textureId: r['texture_id'] as String?,
                              onTap: () =>
                                  context.push('/stamp/$stampId', extra: r),
                            );
                          },
                        ),
            ),
          ],
        ),
      ),
    );
  }
}
