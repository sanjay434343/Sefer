import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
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
                  Text(
                    widget.title,
                    style: const TextStyle(
                      color: _inkColor,
                      fontFamily: 'serif',
                      fontStyle: FontStyle.italic,
                      fontSize: 22,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ],
              ),
            ),

            // Home-style 2-column hairline stamp grid
            Expanded(
              child: _loading
                  ? const Center(child: CircularProgressIndicator())
                  : _rows.isEmpty
                      ? const Center(
                          child: Text(
                            'No matching stamps',
                            style: TextStyle(color: _inkColor),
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
