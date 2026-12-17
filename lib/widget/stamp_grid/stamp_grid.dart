import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../sefer_ui/sefer_ui.dart';
import '../stamp_reveal/stamp_reveal.dart';
import '../textured_stamp/textured_stamp.dart';

const kStampGridDelegate = SliverGridDelegateWithFixedCrossAxisCount(
  crossAxisCount: 2,
  crossAxisSpacing: 0,
  mainAxisSpacing: 0,
  childAspectRatio: 0.70,
);

/// Pressable 2-column editorial stamp grid cell shared across Home, Search,
/// Map, Calendar, and Collection Detail.
class StampGridCard extends StatefulWidget {
  final int index;
  final String title;
  final String? imagePath;
  final String stampTitle;
  final String country;
  final String year;
  final String secondary;
  final String? styleId;
  final String? textureId;
  final String bottomLabel;
  final Color? backgroundColor;
  final bool? liked;
  final int likeCount;
  final VoidCallback onTap;
  final VoidCallback? onDoubleTap;
  final VoidCallback? onLikeTap;

  const StampGridCard({
    super.key,
    required this.index,
    required this.title,
    this.imagePath,
    required this.stampTitle,
    required this.country,
    required this.year,
    required this.secondary,
    this.styleId,
    this.textureId,
    this.bottomLabel = 'Stamp',
    this.backgroundColor,
    this.liked,
    this.likeCount = 0,
    required this.onTap,
    this.onDoubleTap,
    this.onLikeTap,
  });

  @override
  State<StampGridCard> createState() => _StampGridCardState();
}

class _StampGridCardState extends State<StampGridCard> {
  static const _inkColor = Color(0xFF1A1A1A);
  static const _borderColor = Color(0xFFE0DDD5);
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    final isLeft = widget.index.isEven;

    return GestureDetector(
      onTapDown: (_) {
        setState(() => _pressed = true);
        HapticFeedback.selectionClick();
      },
      onTapUp: (_) => setState(() => _pressed = false),
      onTapCancel: () => setState(() => _pressed = false),
      onTap: widget.onTap,
      onDoubleTap: widget.onDoubleTap,
      child: StampReveal(
        index: widget.index,
        child: AnimatedScale(
          scale: _pressed ? 0.94 : 1.0,
          duration: const Duration(milliseconds: 110),
          curve: Curves.easeOutCubic,
          child: Container(
            padding: const EdgeInsets.all(14),
            decoration: BoxDecoration(
              color: widget.backgroundColor ?? Colors.transparent,
              border: Border(
                top: widget.index < 2
                    ? const BorderSide(color: _borderColor)
                    : BorderSide.none,
                right: isLeft
                    ? const BorderSide(color: _borderColor)
                    : BorderSide.none,
                bottom: const BorderSide(color: _borderColor),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  widget.title,
                  maxLines: 2,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(
                    color: _inkColor.withValues(alpha: 0.78),
                    fontSize: 11.5,
                    height: 1.25,
                  ),
                ),
                Expanded(
                  child: Center(
                    child: TexturedStamp(
                      width: 110,
                      height: 134,
                      imagePath: widget.imagePath,
                      title: widget.stampTitle,
                      subtitle: widget.country,
                      year: widget.year,
                      secondary: widget.secondary,
                      styleId: widget.styleId,
                      textureId: widget.textureId,
                    ),
                  ),
                ),
                Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  crossAxisAlignment: CrossAxisAlignment.end,
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            widget.bottomLabel,
                            style: TextStyle(
                              color: _inkColor.withValues(alpha: 0.5),
                              fontSize: 10.5,
                            ),
                          ),
                          Text(
                            widget.country,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: TextStyle(
                              color: _inkColor.withValues(alpha: 0.72),
                              fontSize: 11,
                            ),
                          ),
                        ],
                      ),
                    ),
                    if (widget.liked != null && widget.onLikeTap != null)
                      GestureDetector(
                        onTap: widget.onLikeTap,
                        child: Column(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            Icon(
                              widget.liked!
                                  ? Icons.favorite_rounded
                                  : Icons.favorite_border_rounded,
                              size: 21,
                              color: widget.liked!
                                  ? Colors.red
                                  : _inkColor.withValues(alpha: 0.4),
                            ),
                            Text(
                              '${widget.likeCount}',
                              style: TextStyle(
                                fontSize: 10,
                                fontWeight: FontWeight.w600,
                                color: widget.liked!
                                    ? Colors.red
                                    : _inkColor.withValues(alpha: 0.55),
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// Shimmer placeholder matching [StampGridCard] dimensions for paginated loading.
class StampGridShimmerCard extends StatelessWidget {
  final int index;

  const StampGridShimmerCard({super.key, required this.index});

  @override
  Widget build(BuildContext context) {
    final isLeft = index.isEven;
    const borderColor = Color(0xFFE0DDD5);

    return Container(
      padding: const EdgeInsets.all(14),
      decoration: BoxDecoration(
        border: Border(
          top: index < 2
              ? const BorderSide(color: borderColor)
              : BorderSide.none,
          right: isLeft
              ? const BorderSide(color: borderColor)
              : BorderSide.none,
          bottom: const BorderSide(color: borderColor),
        ),
      ),
      child: const Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          SizedBox(width: 96, height: 11, child: SeferShimmer()),
          Expanded(
            child: Center(
              child: SizedBox(width: 110, height: 134, child: SeferShimmer()),
            ),
          ),
          SizedBox(width: 64, height: 10, child: SeferShimmer()),
        ],
      ),
    );
  }
}
