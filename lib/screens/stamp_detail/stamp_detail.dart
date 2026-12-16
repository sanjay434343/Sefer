import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../models/stamp_post.dart';
import '../../services/cloud_stamp_service.dart';
import '../../widget/textured_stamp/textured_stamp.dart';

const _bgColor = Color(0xFFFFFFFF);
const _inkColor = Color(0xFF141414);
const _accColor = Color(0xFFFFB347);

class StampDetailScreen extends StatefulWidget {
  final int stampId;
  final Map<String, dynamic>? data;

  const StampDetailScreen({super.key, required this.stampId, this.data});

  @override
  State<StampDetailScreen> createState() => _StampDetailScreenState();
}

class _StampDetailScreenState extends State<StampDetailScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shineCtrl;
  final _scrollCtrl = ScrollController();
  double _rotX = 0.04;
  double _rotY = -0.08;
  bool _descExpanded = false;
  bool _liked = false;
  int _likeCount = 0;
  bool _showDetails = false;
  double _scrollProgress = 0.0;

  @override
  void initState() {
    super.initState();
    _scrollCtrl.addListener(() {
      final offset = _scrollCtrl.offset;
      final shouldShow = offset > 12;
      final nextProg = (offset / 120.0).clamp(0.0, 1.0);
      if ((shouldShow != _showDetails ||
              (nextProg - _scrollProgress).abs() > 0.01) &&
          mounted) {
        setState(() {
          _showDetails = shouldShow;
          _scrollProgress = nextProg;
        });
      }
    });
    for (final p in [
      ...StampStore.posts.value,
      ...CloudStampService.instance.explorePosts.value,
    ]) {
      if (p.id == widget.stampId) {
        _liked = p.liked;
        _likeCount = p.likeCount;
        break;
      }
    }
    _shineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
  }

  @override
  void dispose() {
    _shineCtrl.dispose();
    _scrollCtrl.dispose();
    super.dispose();
  }

  String _formatDescription(String raw) {
    for (final line in raw.split('\n')) {
      if (line.startsWith('DESCRIPTION: ')) {
        return line.substring('DESCRIPTION: '.length).trim();
      }
    }
    return raw;
  }

  void _showAllInfoDialog(
    BuildContext context, {
    required String subject,
    required String country,
    required String year,
    required String category,
    required String condition,
    required String denomination,
    required double rarityScore,
    required String rarityTier,
    required String copies,
    required String styleId,
    required String textureId,
    required String desc,
  }) {
    final rows = <(String, String)>[
      ('Title', subject),
      ('Category', category),
      ('Country', country),
      ('Year', year.isEmpty ? '-' : year),
      ('Condition', condition),
      ('Denomination', denomination.isEmpty ? '-' : denomination),
      ('Rarity', '${rarityScore.toStringAsFixed(0)} ($rarityTier)'),
      ('Copies', copies),
      ('Style', styleId),
      ('Texture', textureId),
      ('Description', desc),
    ];

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFFF7F6F2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Stamp Info',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontStyle: FontStyle.italic,
                      fontSize: 18,
                      color: _inkColor,
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Container(
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFE0DDD5)),
                    ),
                    child: Column(
                      children: [
                        for (int i = 0; i < rows.length; i++) ...[
                          if (i > 0)
                            const Divider(
                              height: 1,
                              color: Color(0xFFE0DDD5),
                            ),
                          Padding(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 14,
                              vertical: 10,
                            ),
                            child: Row(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                SizedBox(
                                  width: 100,
                                  child: Text(
                                    rows[i].$1,
                                    style: const TextStyle(
                                      color: Colors.black54,
                                      fontSize: 12,
                                    ),
                                  ),
                                ),
                                Expanded(
                                  child: Text(
                                    rows[i].$2.isEmpty ? '—' : rows[i].$2,
                                    style: const TextStyle(
                                      color: _inkColor,
                                      fontSize: 13,
                                    ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final d = widget.data ?? {};
    final path = d['image_path'] as String?;
    final rarityScore = (d['rarity_score'] as num?)?.toDouble() ?? 50.0;
    final rarityTier = (d['rarity_tier'] ?? 'Common').toString();
    final rawSubject = (d['subject'] ?? 'Stamp #${widget.stampId}')
        .toString()
        .trim();
    final subject = rawSubject.isEmpty
        ? 'Stamp #${widget.stampId}'
        : rawSubject[0].toUpperCase() + rawSubject.substring(1);
    final country = (d['country'] ?? 'Unknown').toString();
    final year = (d['year'] ?? '-').toString();
    final copies = (d['copies_count'] ?? 1).toString();
    final desc = _formatDescription((d['raw_description'] ?? 'Captured with Stamp Cam.').toString());
    final rawCat = (d['category'] ?? '').toString();
    final category = kCollectionCategories.contains(rawCat)
        ? rawCat
        : inferCategoryFromDescription('$subject $desc');
    final colorsStr = _extractColors(d);

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        foregroundColor: _inkColor,
        elevation: 0,
        actions: [
          Padding(
            padding: const EdgeInsets.only(right: 12),
            child: GestureDetector(
              onTap: () {
                HapticFeedback.lightImpact();
                setState(() {
                  _liked = !_liked;
                  _likeCount =
                      (_likeCount + (_liked ? 1 : -1)).clamp(0, 999999);
                });
                for (final p in StampStore.posts.value) {
                  if (p.id == widget.stampId) {
                    p.liked = _liked;
                    p.likeCount = _likeCount;
                    StampStore.update();
                    break;
                  }
                }
                for (final p in CloudStampService.instance.explorePosts.value) {
                  if (p.id == widget.stampId) {
                    p.liked = _liked;
                    p.likeCount = _likeCount;
                    break;
                  }
                }
                CloudStampService.instance.toggleLike(widget.stampId, _liked);
              },
              child: Row(
                mainAxisSize: MainAxisSize.min,
                children: [
                  Icon(
                    _liked
                        ? Icons.favorite_rounded
                        : Icons.favorite_border_rounded,
                    color: _liked ? Colors.red : _inkColor,
                  ),
                  const SizedBox(width: 4),
                  Text(
                    '$_likeCount',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w600,
                      color: _liked ? Colors.red : _inkColor,
                    ),
                  ),
                ],
              ),
            ),
          ),
        ],
      ),
      body: SafeArea(
        child: LayoutBuilder(
          builder: (context, viewport) => SingleChildScrollView(
            controller: _scrollCtrl,
            padding: const EdgeInsets.fromLTRB(24, 4, 24, 28),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                SizedBox(
                  height: viewport.maxHeight - 32,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
              // Editorial serif headline description
              LayoutBuilder(
                builder: (context, constraints) {
                  const style = TextStyle(
                    color: _inkColor,
                    fontFamily: 'serif',
                    fontSize: 24,
                    height: 1.2,
                    letterSpacing: -0.4,
                  );
                  final tp = TextPainter(
                    text: TextSpan(text: desc, style: style),
                    maxLines: 5,
                    textDirection: TextDirection.ltr,
                  )..layout(maxWidth: constraints.maxWidth);

                  if (!tp.didExceedMaxLines) {
                    return Text(desc, style: style);
                  }

                  final endOffset = tp
                      .getPositionForOffset(
                        Offset(constraints.maxWidth - 88, tp.height - 4),
                      )
                      .offset
                      .clamp(0, desc.length);
                  final collapsedText = desc.substring(0, endOffset).trimRight();

                  return AnimatedSize(
                    duration: const Duration(milliseconds: 650),
                    curve: Curves.easeInOutCubic,
                    alignment: Alignment.topLeft,
                    child: Text.rich(
                      TextSpan(
                        style: style,
                        children: [
                          TextSpan(
                            text: _descExpanded
                                ? '$desc '
                                : '$collapsedText... ',
                          ),
                          WidgetSpan(
                            alignment: PlaceholderAlignment.baseline,
                            baseline: TextBaseline.alphabetic,
                            child: GestureDetector(
                              onTap: () => setState(
                                () => _descExpanded = !_descExpanded,
                              ),
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 10,
                                  vertical: 1,
                                ),
                                decoration: BoxDecoration(
                                  color: const Color(0xFFF3F1EC),
                                  borderRadius: BorderRadius.circular(50),
                                  border: Border.all(
                                    color: const Color(0xFFE0DDD5),
                                  ),
                                ),
                                child: Text(
                                  _descExpanded ? 'less' : 'more',
                                  style: style,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  );
                },
              ),

              const SizedBox(height: 16),

              // Fanned 3D shining stamp stack (auto-fits available space with springy fly)
              Expanded(
                child: TweenAnimationBuilder<double>(
                  tween: Tween<double>(
                    end: _descExpanded ? 6.0 : 0.0,
                  ),
                  duration: const Duration(milliseconds: 700),
                  curve: Curves.easeOutBack,
                  builder: (context, dy, child) => Transform.translate(
                    offset: Offset(0, dy),
                    child: child,
                  ),
                  child: Center(
                    child: FittedBox(
                      fit: BoxFit.contain,
                      child: GestureDetector(
                  onPanUpdate: (details) {
                    setState(() {
                      _rotY = (_rotY + details.delta.dx * 0.01).clamp(-0.45, 0.45);
                      _rotX = (_rotX - details.delta.dy * 0.01).clamp(-0.35, 0.35);
                    });
                  },
                  onPanEnd: (_) {
                    setState(() {
                      _rotX = 0.04;
                      _rotY = -0.08;
                    });
                  },
                  child: AnimatedBuilder(
                    animation: _shineCtrl,
                    builder: (context, child) {
                      final phase = _shineCtrl.value * 2 * math.pi;
                      final rx = _rotX + math.sin(phase) * 0.025;
                      final ry = _rotY + math.cos(phase) * 0.025;

                      final nx = -math.sin(ry);
                      final ny = math.sin(rx);
                      final nz = math.cos(rx) * math.cos(ry);
                      final lx = math.cos(phase) * 0.45;
                      final ly = -0.35 + math.sin(phase) * 0.25;
                      const lz = 0.85;
                      final hx = lx;
                      final hy = ly;
                      final hz = lz + 1.0;
                      final hLen = math.sqrt(hx * hx + hy * hy + hz * hz);
                      final ndoth = ((nx * hx + ny * hy + nz * hz) / hLen).clamp(0.0, 1.0);
                      final spec = math.pow(ndoth, 18).toDouble();
                      final fresnel = math.pow(1.0 - nz.clamp(0.0, 1.0), 2.0).toDouble();
                      final spotX = (nx - lx) * 1.6;
                      final spotY = (-ny - ly) * 1.6;

                      return Transform(
                        alignment: Alignment.center,
                        transform: Matrix4.identity()
                          ..setEntry(3, 2, 0.0016)
                          ..rotateX(rx)
                          ..rotateY(ry),
                        child: Container(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.22),
                                blurRadius: 28,
                                offset: Offset(ry * -22, 16),
                              ),
                              BoxShadow(
                                color: _accColor.withValues(alpha: 0.14 * spec),
                                blurRadius: 24,
                              ),
                            ],
                          ),
                          child: Stack(
                            children: [
                              child!,
                              Positioned.fill(
                                child: IgnorePointer(
                                  child: DecoratedBox(
                                    decoration: BoxDecoration(
                                      gradient: RadialGradient(
                                        center: Alignment(spotX.clamp(-1.2, 1.2), spotY.clamp(-1.2, 1.2)),
                                        radius: 0.95,
                                        colors: [
                                          Colors.white.withValues(alpha: (0.34 * spec + 0.08 * fresnel).clamp(0.0, 0.45)),
                                          Colors.white.withValues(alpha: (0.12 * spec).clamp(0.0, 0.2)),
                                          Colors.transparent,
                                        ],
                                        stops: const [0.0, 0.45, 1.0],
                                      ),
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      );
                    },
                    child: TexturedStamp(
                      width: 310,
                      height: 378,
                      imagePath: path,
                      title: subject,
                      subtitle: country,
                      year: year.isEmpty ? '-' : year,
                      secondary: '${d['denomination'] ?? ''}',
                      styleId: d['style_id'] as String?,
                      textureId: d['texture_id'] as String?,
                    ),
                  ),
                ),
                  ),
                ),
              ),
              ),

              const SizedBox(height: 16),

              // Subtle shimmering scroll-down indicator (hides once scrolled)
              AnimatedOpacity(
                opacity: _showDetails ? 0.0 : 1.0,
                duration: const Duration(milliseconds: 250),
                child: IgnorePointer(
                  ignoring: _showDetails,
                  child: Center(
                    child: GestureDetector(
                      onTap: () {
                        _scrollCtrl.animateTo(
                          180,
                          duration: const Duration(milliseconds: 450),
                          curve: Curves.easeOutCubic,
                        );
                      },
                      child: Column(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          AnimatedBuilder(
                            animation: _shineCtrl,
                            builder: (context, child) {
                              final slide = _shineCtrl.value * 2.0 - 0.5;
                              return ShaderMask(
                                blendMode: BlendMode.srcIn,
                                shaderCallback: (bounds) => LinearGradient(
                                  begin: Alignment(slide - 0.6, 0),
                                  end: Alignment(slide + 0.6, 0),
                                  colors: [
                                    _inkColor.withValues(alpha: 0.35),
                                    _inkColor.withValues(alpha: 0.95),
                                    _inkColor.withValues(alpha: 0.35),
                                  ],
                                ).createShader(bounds),
                                child: child,
                              );
                            },
                            child: const Text(
                              'scroll',
                              style: TextStyle(
                                fontFamily: 'serif',
                                fontSize: 12,
                                fontWeight: FontWeight.w500,
                                color: _inkColor,
                              ),
                            ),
                          ),
                          const SizedBox(height: 1),
                          Transform.rotate(
                            angle: _scrollProgress * math.pi,
                            child: Icon(
                              Icons.keyboard_arrow_down_rounded,
                              size: 20,
                              color: _inkColor.withValues(alpha: 0.45),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
                    ],
                  ),
                ),

                const SizedBox(height: 16),

                // Totally hidden until user scrolls down; animates in on scroll
                AnimatedOpacity(
                  opacity: _showDetails ? 1.0 : 0.0,
                  duration: const Duration(milliseconds: 350),
                  curve: Curves.easeOutCubic,
                  child: AnimatedSlide(
                    offset: _showDetails ? Offset.zero : const Offset(0, 0.08),
                    duration: const Duration(milliseconds: 380),
                    curve: Curves.easeOutCubic,
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Column(
                          children: [
                          for (int i = 0; i < 5; i++) ...[
                            if (i > 0)
                              const Divider(
                                height: 1,
                                color: Color(0xFFE0DDD5),
                              ),
                            Row(
                              children: [
                                Expanded(
                                  child: _gridCell(
                                    [
                                      'Title',
                                      'Location',
                                      'Condition',
                                      'Rarity',
                                      'Style',
                                    ][i],
                                    [
                                      subject,
                                      country,
                                      (d['condition'] ?? 'Fine').toString(),
                                      '${rarityScore.toStringAsFixed(0)} $rarityTier',
                                      (d['style_id'] ?? 'cream_classic')
                                          .toString(),
                                    ][i],
                                    rightBorder: true,
                                  ),
                                ),
                                Expanded(
                                  child: _gridCell(
                                    [
                                      'Category',
                                      'Year',
                                      'Denomination',
                                      'Copies',
                                      'Texture',
                                    ][i],
                                    [
                                      category,
                                      year.isEmpty ? '-' : year,
                                      (d['denomination'] ?? '-').toString(),
                                      copies,
                                      (d['texture_id'] ?? 'fine_grain')
                                          .toString(),
                                    ][i],
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ],
                      ),
                    if (colorsStr.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      Wrap(
                        spacing: 8,
                        runSpacing: 8,
                        children: colorsStr
                            .split(',')
                            .map((s) => s.trim())
                            .where((s) => s.isNotEmpty)
                            .map((entry) {
                          final swatch = _parseColorSwatch(entry);
                          return Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 6,
                            ),
                            decoration: BoxDecoration(
                              color: Colors.white,
                              borderRadius: BorderRadius.circular(50),
                              border: Border.all(
                                color: const Color(0xFFE0DDD5),
                              ),
                            ),
                            child: Row(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                Container(
                                  width: 12,
                                  height: 12,
                                  decoration: BoxDecoration(
                                    color: swatch,
                                    shape: BoxShape.circle,
                                    border: Border.all(
                                      color: Colors.black.withValues(
                                        alpha: 0.15,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  entry,
                                  style: const TextStyle(
                                    color: _inkColor,
                                    fontSize: 12,
                                    fontWeight: FontWeight.w500,
                                  ),
                                ),
                              ],
                            ),
                          );
                        }).toList(),
                      ),
                    ],
                  ],
                ),
              ),
            ),
              ],
            ),
          ),
        ),
      ),
    );
  }

  String _extractColors(Map<String, dynamic> d) {
    final direct = (d['colors'] ?? '').toString().trim();
    if (direct.isNotEmpty) return direct;
    final raw = (d['raw_description'] ?? '').toString();
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.toLowerCase().startsWith('colors:')) {
        return trimmed.substring('colors:'.length).trim();
      }
    }
    return '';
  }

  Color _parseColorSwatch(String entry) {
    final lower = entry.toLowerCase();
    if (lower.contains('red')) return const Color(0xFFE53935);
    if (lower.contains('pink')) return const Color(0xFFEC407A);
    if (lower.contains('orange')) return const Color(0xFFFB8C00);
    if (lower.contains('yellow')) return const Color(0xFFFDD835);
    if (lower.contains('green')) return const Color(0xFF43A047);
    if (lower.contains('blue')) return const Color(0xFF1E88E5);
    if (lower.contains('purple')) return const Color(0xFF8E24AA);
    if (lower.contains('brown')) return const Color(0xFF6D4C41);
    if (lower.contains('black')) return const Color(0xFF1A1A1A);
    if (lower.contains('white')) return const Color(0xFFFAFAFA);
    if (lower.contains('grey') || lower.contains('gray')) {
      return const Color(0xFF9E9E9E);
    }
    return const Color(0xFFBDBDBD);
  }

  Widget _gridCell(String label, String value, {bool rightBorder = false}) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 10),
      decoration: BoxDecoration(
        border: rightBorder
            ? const Border(right: BorderSide(color: Color(0xFFE0DDD5)))
            : null,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Text(
            label,
            style: TextStyle(
              color: _inkColor.withValues(alpha: 0.5),
              fontSize: 10.5,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            value,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: const TextStyle(
              color: _inkColor,
              fontSize: 13,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}
