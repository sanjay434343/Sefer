import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import '../../services/image_enhance_service.dart';
import '../sefer_ui/sefer_ui.dart';

/// Subtle optical clarity & contrast restoration filter applied over KB-tier WebP stamps.
const ColorFilter _kOpticalClarityFilter = ColorFilter.matrix([
  1.06, -0.02, -0.02, 0, -4,
  -0.02, 1.06, -0.02, 0, -4,
  -0.02, -0.02, 1.06, 0, -4,
  0, 0, 0, 1, 0,
]);

class StampTextureDef {
  final String id;
  final String name;
  const StampTextureDef({required this.id, required this.name});
}

class StampStyleDef {
  final String id;
  final String stackLabel;
  final String name;
  final Color swapColor;
  final Color paper;
  final Color ink;
  final Color accent;
  final String defaultTextureId;

  const StampStyleDef({
    required this.id,
    required this.stackLabel,
    required this.name,
    required this.swapColor,
    required this.paper,
    required this.ink,
    required this.accent,
    required this.defaultTextureId,
  });
}

const kStampTextures = [
  StampTextureDef(id: 'fine_grain', name: 'Fine Grain'),
  StampTextureDef(id: 'halftone_dots', name: 'Halftone Dots'),
  StampTextureDef(id: 'canvas_weave', name: 'Canvas Weave'),
  StampTextureDef(id: 'crosshatch', name: 'Crosshatch'),
  StampTextureDef(id: 'vignette_burn', name: 'Vignette Burn'),
  StampTextureDef(id: 'age_stain', name: 'Age Stain'),
];

const kStampStyles = [
  StampStyleDef(
    id: 'cream_classic',
    stackLabel: 'DEFAULT',
    name: 'Cream Classic',
    swapColor: Color(0xFFE7E5EE),
    paper: Color(0xFFF1EAD8),
    ink: Color(0xFF1A1A1A),
    accent: Color(0xFF7D8C80),
    defaultTextureId: 'fine_grain',
  ),
  StampStyleDef(
    id: 'mint_sage',
    stackLabel: 'MINT',
    name: 'Sage Green',
    swapColor: Color(0xFF7FC9C3),
    paper: Color(0xFFDFE6D2),
    ink: Color(0xFF243B2C),
    accent: Color(0xFF5F8A5F),
    defaultTextureId: 'halftone_dots',
  ),
  StampStyleDef(
    id: 'amber_sepia',
    stackLabel: 'AMBER',
    name: 'Sepia Post',
    swapColor: Color(0xFFD9A05C),
    paper: Color(0xFFE2CFA4),
    ink: Color(0xFF3B2A17),
    accent: Color(0xFFA5753A),
    defaultTextureId: 'vignette_burn',
  ),
  StampStyleDef(
    id: 'rose_vintage',
    stackLabel: 'ROSE',
    name: 'Rose Pink',
    swapColor: Color(0xFFD98AA0),
    paper: Color(0xFFF3D9DC),
    ink: Color(0xFF5A1F2E),
    accent: Color(0xFFD46A82),
    defaultTextureId: 'crosshatch',
  ),
];

StampStyleDef stampStyleById(String? id) {
  return kStampStyles.firstWhere(
    (s) => s.id == id,
    orElse: () => kStampStyles.first,
  );
}

StampTextureDef stampTextureById(String? id) {
  return kStampTextures.firstWhere(
    (t) => t.id == id,
    orElse: () => kStampTextures.first,
  );
}

class TexturedStamp extends StatelessWidget {
  final double width;
  final double height;
  final String? imagePath;
  final String title;
  final String subtitle;
  final String year;
  final String secondary;
  final String? styleId;
  final String? textureId;
  final double textureStrength;
  final bool compact;

  const TexturedStamp({
    super.key,
    required this.width,
    required this.height,
    this.imagePath,
    required this.title,
    required this.subtitle,
    required this.year,
    this.secondary = '',
    this.styleId,
    this.textureId,
    this.textureStrength = 0.75,
    this.compact = false,
  });

  @override
  Widget build(BuildContext context) {
    final style = stampStyleById(styleId);
    final texId = textureId ?? style.defaultTextureId;
    final outerPad = width * 0.068;
    final innerPad = width * 0.032;
    final denomText = secondary.trim().isEmpty
        ? ''
        : (secondary.contains('¢') || secondary.toUpperCase() == 'AI'
              ? secondary
              : '$secondary¢');

    final stamp = ClipPath(
      clipper: _TexturedPerfClipper(),
      child: Container(
        width: width,
        height: height,
        color: style.paper,
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Paper / ink surface texture + GPU fragment shader lighting on paper frame
            IgnorePointer(
              child: _PaperShaderOverlay(
                textureId: texId,
                strength: textureStrength,
              ),
            ),
            // Outer engraved philatelic double-frame
            Padding(
              padding: EdgeInsets.all(outerPad),
              child: Container(
                decoration: BoxDecoration(
                  border: Border.all(
                    color: style.ink.withValues(alpha: 0.78),
                    width: math.max(0.9, width * 0.008),
                  ),
                ),
                padding: EdgeInsets.all(innerPad),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    if (!compact) ...[
                      // Top postage header: Country (left) + Denomination (right)
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.baseline,
                        textBaseline: TextBaseline.alphabetic,
                        children: [
                          Expanded(
                            child: Text(
                              subtitle.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: style.ink.withValues(alpha: 0.88),
                                fontFamily: 'serif',
                                fontSize: width * 0.052,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 1.4,
                                height: 1.0,
                              ),
                            ),
                          ),
                          if (denomText.isNotEmpty)
                            Text(
                              denomText,
                              style: TextStyle(
                                color: style.ink,
                                fontFamily: 'serif',
                                fontSize: width * 0.072,
                                fontWeight: FontWeight.w900,
                                height: 1.0,
                              ),
                            ),
                        ],
                      ),
                      SizedBox(height: width * 0.025),
                    ],

                    // Center framed artwork window
                    Expanded(
                      child: Container(
                        decoration: BoxDecoration(
                          border: Border.all(
                            color: style.ink.withValues(alpha: 0.55),
                            width: math.max(0.6, width * 0.004),
                          ),
                        ),
                        child: Stack(
                          fit: StackFit.expand,
                          children: [
                            if (imagePath != null && imagePath!.isNotEmpty)
                              ColorFiltered(
                                colorFilter: ColorFilter.mode(
                                  style.paper.withValues(alpha: 0.14),
                                  BlendMode.multiply,
                                ),
                                child: ColorFiltered(
                                  colorFilter: ColorFilter.mode(
                                    style.accent.withValues(alpha: 0.08),
                                    BlendMode.softLight,
                                  ),
                                  child: ColorFiltered(
                                    colorFilter: _kOpticalClarityFilter,
                                    child: width >= 180 &&
                                            !imagePath!.startsWith('assets/')
                                        ? _EnhancedStampArtwork(
                                            source: imagePath!,
                                            fallbackBuilder: () =>
                                                _buildArtworkImage(
                                              imagePath!,
                                              style,
                                            ),
                                          )
                                        : _buildArtworkImage(imagePath!, style),
                                  ),
                                ),
                              )
                            else
                              Container(
                                decoration: BoxDecoration(
                                  gradient: LinearGradient(
                                    begin: Alignment.topLeft,
                                    end: Alignment.bottomRight,
                                    colors: [
                                      style.ink.withValues(alpha: 0.85),
                                      style.accent,
                                    ],
                                  ),
                                ),
                                child: Center(
                                  child: Icon(
                                    Icons.local_post_office_rounded,
                                    color: style.paper.withValues(alpha: 0.9),
                                    size: width * 0.24,
                                  ),
                                ),
                              ),
                            // Faint authentic postmark cancellation arc on top-right
                            if (!compact)
                              IgnorePointer(
                                child: CustomPaint(
                                  painter: _PostmarkPainter(
                                    ink: style.ink.withValues(alpha: 0.24),
                                  ),
                                ),
                              ),
                            // Subtle reduced texture on the image itself
                            IgnorePointer(
                              child: _PaperShaderOverlay(
                                textureId: texId,
                                strength: textureStrength * 0.25,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),

                    if (!compact) ...[
                      SizedBox(height: width * 0.028),
                      // Engraved bottom caption + issue year
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Text(
                              title.toUpperCase(),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                color: style.ink,
                                fontFamily: 'serif',
                                fontSize: width * 0.062,
                                fontWeight: FontWeight.w700,
                                letterSpacing: 0.6,
                                height: 1.05,
                              ),
                            ),
                          ),
                          if (year.trim().isNotEmpty && year != '-') ...[
                            SizedBox(width: width * 0.02),
                            Text(
                              year,
                              style: TextStyle(
                                color: style.ink.withValues(alpha: 0.72),
                                fontFamily: 'monospace',
                                fontSize: width * 0.044,
                                fontWeight: FontWeight.w600,
                                height: 1.0,
                              ),
                            ),
                          ],
                        ],
                      ),
                    ],
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );

    if (imagePath != null && imagePath!.startsWith('http')) {
      return _NetworkStampGate(
        url: imagePath!,
        width: width,
        height: height,
        baseColor: style.paper,
        child: stamp,
      );
    }
    return stamp;
  }

  Widget _buildArtworkImage(String path, StampStyleDef style) {
    final fallback = Container(
      color: style.paper,
      child: Center(
        child: Icon(
          Icons.broken_image_outlined,
          size: width * 0.18,
          color: style.ink.withValues(alpha: 0.28),
        ),
      ),
    );
    if (path.startsWith('http')) {
      return Image.network(
        path,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
        frameBuilder: (context, child, frame, wasSynchronouslyLoaded) {
          if (wasSynchronouslyLoaded) return child;
          return AnimatedOpacity(
            opacity: frame == null ? 0.0 : 1.0,
            duration: const Duration(milliseconds: 220),
            curve: Curves.easeOut,
            child: child,
          );
        },
        errorBuilder: (_, _, _) => fallback,
      );
    }
    if (path.startsWith('assets/')) {
      return Image.asset(
        path,
        fit: BoxFit.cover,
        filterQuality: FilterQuality.high,
        gaplessPlayback: true,
        errorBuilder: (_, _, _) => fallback,
      );
    }
    return Image.file(
      File(path),
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      cacheWidth: (width * 2.5).round(),
      errorBuilder: (_, _, _) => fallback,
    );
  }
}

class _PostmarkPainter extends CustomPainter {
  final Color ink;
  _PostmarkPainter({required this.ink});

  @override
  void paint(Canvas canvas, Size size) {
    final p = Paint()
      ..color = ink
      ..style = PaintingStyle.stroke
      ..strokeWidth = math.max(0.7, size.width * 0.006);

    final center = Offset(size.width * 0.88, size.height * 0.14);
    final r1 = size.width * 0.22;
    final r2 = size.width * 0.16;

    canvas.drawCircle(center, r1, p);
    canvas.drawCircle(center, r2, p);

    // Subtle wavy cancellation lines extending left from the postmark ring
    for (int i = -1; i <= 1; i++) {
      final y = center.dy + i * (size.width * 0.055);
      final path = Path()..moveTo(center.dx - r1 - 2, y);
      for (int s = 1; s <= 3; s++) {
        final x = center.dx - r1 - 2 - s * (size.width * 0.08);
        final waveY = y + (s.isOdd ? -size.width * 0.015 : size.width * 0.015);
        path.lineTo(x, waveY);
      }
      canvas.drawPath(path, p);
    }
  }

  @override
  bool shouldRepaint(covariant _PostmarkPainter oldDelegate) =>
      oldDelegate.ink != ink;
}

class _PaperShaderOverlay extends StatefulWidget {
  final String textureId;
  final double strength;

  const _PaperShaderOverlay({
    required this.textureId,
    required this.strength,
  });

  @override
  State<_PaperShaderOverlay> createState() => _PaperShaderOverlayState();
}

class _PaperShaderOverlayState extends State<_PaperShaderOverlay> {
  static ui.FragmentProgram? _program;
  static bool _loading = false;

  @override
  void initState() {
    super.initState();
    _ensureLoaded();
  }

  Future<void> _ensureLoaded() async {
    if (_program != null || _loading) return;
    _loading = true;
    try {
      final prog = await ui.FragmentProgram.fromAsset(
        'shaders/stamp_paper.frag',
      );
      _program = prog;
      if (mounted) setState(() {});
    } catch (_) {
    } finally {
      _loading = false;
    }
  }

  @override
  Widget build(BuildContext context) {
    return CustomPaint(
      painter: _StampTexturePainter(
        textureId: widget.textureId,
        strength: widget.strength,
        shader: _program?.fragmentShader(),
      ),
    );
  }
}

class _StampTexturePainter extends CustomPainter {
  final String textureId;
  final double strength;
  final ui.FragmentShader? shader;

  _StampTexturePainter({
    required this.textureId,
    required this.strength,
    this.shader,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final s = strength.clamp(0.0, 1.0);
    if (s <= 0) return;

    final frag = shader;
    if (frag != null) {
      frag.setFloat(0, size.width);
      frag.setFloat(1, size.height);
      frag.setFloat(2, s);
      frag.setFloat(3, -0.7);
      frag.setFloat(4, -0.7);
      canvas.drawRect(Offset.zero & size, Paint()..shader = frag);
    }

    switch (textureId) {
      case 'halftone_dots':
        final p = Paint()..color = Colors.black.withValues(alpha: 0.16 * s);
        const step = 6.0;
        for (double y = 3; y < size.height; y += step) {
          for (double x = 3; x < size.width; x += step) {
            canvas.drawCircle(Offset(x, y), 1.0, p);
          }
        }
        break;
      case 'canvas_weave':
        final p = Paint()
          ..color = Colors.black.withValues(alpha: 0.08 * s)
          ..strokeWidth = 0.8;
        for (double x = 0; x < size.width; x += 4) {
          canvas.drawLine(Offset(x, 0), Offset(x, size.height), p);
        }
        for (double y = 0; y < size.height; y += 4) {
          canvas.drawLine(Offset(0, y), Offset(size.width, y), p);
        }
        break;
      case 'crosshatch':
        final p = Paint()
          ..color = Colors.black.withValues(alpha: 0.10 * s)
          ..strokeWidth = 0.8;
        for (double d = -size.height; d < size.width + size.height; d += 6) {
          canvas.drawLine(Offset(d, 0), Offset(d + size.height, size.height), p);
          canvas.drawLine(Offset(d, size.height), Offset(d + size.height, 0), p);
        }
        break;
      case 'vignette_burn':
        canvas.drawRect(
          Offset.zero & size,
          Paint()
            ..shader = RadialGradient(
              radius: 0.85,
              colors: [
                Colors.transparent,
                const Color(0xFF46280A).withValues(alpha: 0.42 * s),
              ],
              stops: const [0.45, 1.0],
            ).createShader(Offset.zero & size),
        );
        break;
      case 'age_stain':
        final rng = math.Random(20);
        for (int i = 0; i < 14; i++) {
          final cx = rng.nextDouble() * size.width;
          final cy = rng.nextDouble() * size.height;
          final r = 12 + rng.nextDouble() * (size.width * 0.25);
          canvas.drawCircle(
            Offset(cx, cy),
            r,
            Paint()..color = const Color(0xFF7D5019).withValues(alpha: 0.07 * s),
          );
        }
        break;
      case 'fine_grain':
      default:
        final rng = math.Random(7);
        final p = Paint()..color = const Color(0xFF402B14).withValues(alpha: 0.14 * s);
        for (int i = 0; i < 220; i++) {
          canvas.drawRect(
            Rect.fromLTWH(rng.nextDouble() * size.width, rng.nextDouble() * size.height, 1.2, 1.2),
            p,
          );
        }
        break;
    }
  }

  @override
  bool shouldRepaint(covariant _StampTexturePainter oldDelegate) =>
      oldDelegate.textureId != textureId ||
      oldDelegate.strength != strength ||
      oldDelegate.shader != shader;
}

class _TexturedPerfClipper extends CustomClipper<Path> {
  @override
  Path getClip(Size size) {
    final w = size.width;
    final h = size.height;
    final r = w / 44;
    final nx = math.max(1, (w / (r * 3.2)).round());
    final ny = math.max(1, (h / (r * 3.2)).round());
    final px = w / nx;
    final py = h / ny;
    final path = Path()..moveTo(0, 0);

    for (int i = 0; i < nx; i++) {
      final c = (i + 0.5) * px;
      path.lineTo(c - r, 0);
      path.arcToPoint(Offset(c + r, 0), radius: Radius.circular(r), clockwise: false);
    }
    path.lineTo(w, 0);

    for (int i = 0; i < ny; i++) {
      final c = (i + 0.5) * py;
      path.lineTo(w, c - r);
      path.arcToPoint(Offset(w, c + r), radius: Radius.circular(r), clockwise: false);
    }
    path.lineTo(w, h);

    for (int i = nx - 1; i >= 0; i--) {
      final c = (i + 0.5) * px;
      path.lineTo(c + r, h);
      path.arcToPoint(Offset(c - r, h), radius: Radius.circular(r), clockwise: false);
    }
    path.lineTo(0, h);

    for (int i = ny - 1; i >= 0; i--) {
      final c = (i + 0.5) * py;
      path.lineTo(0, c + r);
      path.arcToPoint(Offset(0, c - r), radius: Radius.circular(r), clockwise: false);
    }
    path.close();
    return path;
  }

  @override
  bool shouldReclip(covariant CustomClipper<Path> oldClipper) => false;
}

class _NetworkStampGate extends StatefulWidget {
  final String url;
  final double width;
  final double height;
  final Color baseColor;
  final Widget child;

  const _NetworkStampGate({
    required this.url,
    required this.width,
    required this.height,
    required this.baseColor,
    required this.child,
  });

  @override
  State<_NetworkStampGate> createState() => _NetworkStampGateState();
}

class _NetworkStampGateState extends State<_NetworkStampGate> {
  ImageStream? _stream;
  ImageStreamListener? _listener;
  bool _ready = false;

  @override
  void initState() {
    super.initState();
    _resolve();
  }

  @override
  void didUpdateWidget(covariant _NetworkStampGate oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.url != widget.url) {
      _detach();
      _ready = false;
      _resolve();
    }
  }

  void _resolve() {
    final stream = NetworkImage(widget.url).resolve(ImageConfiguration.empty);
    _stream = stream;
    _listener = ImageStreamListener(
      (_, _) {
        if (mounted && !_ready) setState(() => _ready = true);
      },
      onError: (_, _) {
        if (mounted && !_ready) setState(() => _ready = true);
      },
    );
    stream.addListener(_listener!);
  }

  void _detach() {
    if (_stream != null && _listener != null) {
      _stream!.removeListener(_listener!);
    }
    _stream = null;
    _listener = null;
  }

  @override
  void dispose() {
    _detach();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    if (_ready) return widget.child;
    return ClipPath(
      clipper: _TexturedPerfClipper(),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: SeferShimmer(
          baseColor: widget.baseColor,
          highlightColor: Colors.white,
        ),
      ),
    );
  }
}

/// Renders a fast fallback first, then swaps smoothly to the on-device
/// reconstructed high-clarity WebP cached by [ImageEnhanceService].
class _EnhancedStampArtwork extends StatefulWidget {
  final String source;
  final Widget Function() fallbackBuilder;

  const _EnhancedStampArtwork({
    required this.source,
    required this.fallbackBuilder,
  });

  @override
  State<_EnhancedStampArtwork> createState() => _EnhancedStampArtworkState();
}

class _EnhancedStampArtworkState extends State<_EnhancedStampArtwork> {
  String? _enhancedPath;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void didUpdateWidget(covariant _EnhancedStampArtwork oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.source != widget.source) {
      _enhancedPath = null;
      _load();
    }
  }

  Future<void> _load() async {
    final target = widget.source;
    final out = await ImageEnhanceService.instance.enhance(target);
    if (mounted && widget.source == target && out != null) {
      setState(() => _enhancedPath = out);
    }
  }

  @override
  Widget build(BuildContext context) {
    final enhanced = _enhancedPath;
    if (enhanced == null) return widget.fallbackBuilder();
    return Image.file(
      File(enhanced),
      fit: BoxFit.cover,
      filterQuality: FilterQuality.high,
      gaplessPlayback: true,
      errorBuilder: (_, _, _) => widget.fallbackBuilder(),
    );
  }
}
