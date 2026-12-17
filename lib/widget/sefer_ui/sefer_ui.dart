import 'dart:io';

import 'package:flutter/material.dart';

const kSeferPaper = Color(0xFFF7F6F2);
const kSeferInk = Color(0xFF1A1A1A);
const kSeferLine = Color(0xFFE0DDD5);

/// Reusable animated gradient shimmer used across stamp cards and profile skeletons.
class SeferShimmer extends StatefulWidget {
  final Color baseColor;
  final Color highlightColor;

  const SeferShimmer({
    super.key,
    this.baseColor = const Color(0xFFECEAE2),
    this.highlightColor = const Color(0xFFFDFCF9),
  });

  @override
  State<SeferShimmer> createState() => _SeferShimmerState();
}

class _SeferShimmerState extends State<SeferShimmer>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..repeat();

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, _) {
        final t = _ctrl.value * 2.0 - 1.0;
        return DecoratedBox(
          decoration: BoxDecoration(
            gradient: LinearGradient(
              begin: Alignment(t - 0.8, -0.3),
              end: Alignment(t + 0.8, 0.3),
              colors: [
                widget.baseColor,
                widget.highlightColor.withValues(alpha: 0.75),
                widget.baseColor,
              ],
            ),
          ),
        );
      },
    );
  }
}

/// Square editorial avatar supporting network URLs, local files, and serif-italic initials.
class SeferAvatar extends StatelessWidget {
  final String avatar;
  final String initial;
  final double size;
  final double fontSize;

  const SeferAvatar({
    super.key,
    required this.avatar,
    required this.initial,
    this.size = 48,
    this.fontSize = 20,
  });

  @override
  Widget build(BuildContext context) {
    final trimmed = avatar.trim();
    final fallback = Text(
      initial.isNotEmpty ? initial[0].toUpperCase() : 'S',
      style: TextStyle(
        color: Colors.white,
        fontFamily: 'serif',
        fontStyle: FontStyle.italic,
        fontWeight: FontWeight.w700,
        fontSize: fontSize,
      ),
    );

    Widget content = fallback;
    if (trimmed.isNotEmpty) {
      content = trimmed.startsWith('http')
          ? Image.network(
              trimmed,
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(child: fallback),
            )
          : Image.file(
              File(trimmed),
              width: size,
              height: size,
              fit: BoxFit.cover,
              errorBuilder: (_, _, _) => Center(child: fallback),
            );
    }

    return Container(
      width: size,
      height: size,
      alignment: Alignment.center,
      color: kSeferInk,
      child: content,
    );
  }
}

/// 4-column editorial stats bar (`TOTAL`, `UNIQUE`, `DUPLICATES`, `LIKES`).
class StampStatsBar extends StatelessWidget {
  final int total;
  final int uniqueCount;
  final int duplicates;
  final int likes;

  const StampStatsBar({
    super.key,
    required this.total,
    required this.uniqueCount,
    required this.duplicates,
    required this.likes,
  });

  @override
  Widget build(BuildContext context) {
    final items = [
      ('TOTAL', '$total', false),
      ('UNIQUE', '$uniqueCount', true),
      ('DUPLICATES', '$duplicates', true),
      ('LIKES', '$likes', true),
    ];

    return Container(
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: BorderSide(color: kSeferLine)),
      ),
      child: Row(
        children: [
          for (final item in items)
            Expanded(
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 12),
                decoration: BoxDecoration(
                  border: item.$3
                      ? const Border(left: BorderSide(color: kSeferLine))
                      : null,
                ),
                child: Column(
                  children: [
                    Text(
                      item.$2,
                      style: const TextStyle(
                        color: kSeferInk,
                        fontSize: 17,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    const SizedBox(height: 2),
                    Text(
                      item.$1,
                      style: TextStyle(
                        fontSize: 9.5,
                        letterSpacing: 1.2,
                        fontWeight: FontWeight.w600,
                        color: kSeferInk.withValues(alpha: 0.5),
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
