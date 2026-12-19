import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../widget/textured_stamp/textured_stamp.dart';

const _paper = Color(0xFFF7F6F2);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);
const _side = BorderSide(color: _line);

class OnboardingScreen extends StatefulWidget {
  const OnboardingScreen({super.key});

  @override
  State<OnboardingScreen> createState() => _OnboardingScreenState();
}

class _OnboardingScreenState extends State<OnboardingScreen> {
  final _controller = PageController();
  int _page = 0;

  static const _totalPages = 5;

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Future<void> _finish() async {
    final prefs = await SharedPreferences.getInstance();
    await prefs.setBool('onboarding_done', true);
    if (!mounted) return;
    final loggedIn = Supabase.instance.client.auth.currentSession != null;
    context.go(loggedIn ? '/home' : '/login');
  }

  void _next() {
    HapticFeedback.lightImpact();
    if (_page >= _totalPages - 1) {
      _finish();
    } else {
      _controller.nextPage(
        duration: const Duration(milliseconds: 300),
        curve: Curves.easeOutCubic,
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final isLast = _page == _totalPages - 1;

    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            // PageView
            Expanded(
              child: PageView(
                controller: _controller,
                onPageChanged: (i) {
                  HapticFeedback.selectionClick();
                  setState(() => _page = i);
                },
                children: const [
                  _OnboardingSlide(
                    tag: 'WELCOME',
                    title: 'Your travel passport,\nreimagined.',
                    body:
                        'Turn everyday places and journeys into collectible postage stamps.',
                    visual: _MockStampGridVisual(),
                    fullBleed: true,
                  ),
                  _OnboardingSlide(
                    tag: 'STAMPCAM',
                    title: 'Capture a moment,\nmint a stamp.',
                    body:
                        'Use StampCam or pick a photo—Sefer frames it with country, year, and paper texture.',
                    visual: _StampCamVisual(),
                  ),
                  _OnboardingSlide(
                    tag: 'ARCHIVE',
                    title: 'Every trip,\nneatly archived.',
                    body:
                        'Browse your stamps by collection, relive them on your calendar, and track your stats.',
                    visual: _ArchiveGridVisual(),
                  ),
                  _OnboardingSlide(
                    tag: 'WORLD MAP',
                    title: 'Pin memories\nacross the map.',
                    body:
                        'See where each stamp was collected and discover stamps shared by travelers worldwide.',
                    visual: _MapVisual(),
                  ),
                  _OnboardingSlide(
                    tag: 'READY',
                    title: 'Smart on-device,\nsynced when you want.',
                    body:
                        'On-device AI helps organize your stamps privately. Sign in to back up and share.',
                    visual: _ReadyVisual(),
                  ),
                ],
              ),
            ),

            // Bottom bar: dots + Next / Get Started
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 8, 20, 20),
              child: Column(
                mainAxisSize: MainAxisSize.min,
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: List.generate(_totalPages, (i) {
                      final active = i == _page;
                      return AnimatedContainer(
                        duration: const Duration(milliseconds: 220),
                        margin: const EdgeInsets.symmetric(horizontal: 4),
                        width: active ? 22 : 6,
                        height: 6,
                        decoration: BoxDecoration(
                          color: active ? _ink : _ink.withValues(alpha: 0.2),
                          borderRadius: BorderRadius.circular(3),
                        ),
                      );
                    }),
                  ),
                  const SizedBox(height: 16),
                  FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _ink,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    onPressed: _next,
                    child: Text(
                      isLast ? 'Get Started' : 'Next',
                      style: const TextStyle(
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _OnboardingSlide extends StatelessWidget {
  const _OnboardingSlide({
    required this.tag,
    required this.title,
    required this.body,
    required this.visual,
    this.fullBleed = false,
  });

  final String tag;
  final String title;
  final String body;
  final Widget visual;
  final bool fullBleed;

  @override
  Widget build(BuildContext context) {
    return Stack(
      children: [
        Positioned.fill(
          bottom: fullBleed ? 0 : 140,
          child: Center(child: visual),
        ),
        Positioned(
          left: 0,
          right: 0,
          bottom: 0,
          child: Container(
            padding: const EdgeInsets.fromLTRB(24, 56, 24, 16),
            decoration: BoxDecoration(
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [
                  _paper.withValues(alpha: 0.0),
                  _paper.withValues(alpha: 0.88),
                  _paper,
                ],
                stops: const [0.0, 0.35, 0.72],
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              mainAxisSize: MainAxisSize.min,
              children: [
                Text(
                  tag,
                  style: TextStyle(
                    fontSize: 11,
                    letterSpacing: 1.8,
                    fontWeight: FontWeight.w600,
                    color: _ink.withValues(alpha: 0.5),
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  title,
                  style: const TextStyle(
                    fontFamily: 'serif',
                    fontStyle: FontStyle.italic,
                    fontSize: 30,
                    height: 1.15,
                    color: _ink,
                  ),
                ),
                const SizedBox(height: 10),
                Text(
                  body,
                  style: TextStyle(
                    fontSize: 14.5,
                    height: 1.45,
                    color: _ink.withValues(alpha: 0.68),
                  ),
                ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}

class _StampCamVisual extends StatefulWidget {
  const _StampCamVisual();

  @override
  State<_StampCamVisual> createState() => _StampCamVisualState();
}

class _StampCamVisualState extends State<_StampCamVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 3600),
  )..repeat();

  double _lastT = 0.0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final t = _controller.value;
      if (_lastT < 0.02 && t >= 0.02) {
        HapticFeedback.lightImpact();
      }
      if (_lastT < 0.52 && t >= 0.52) {
        HapticFeedback.mediumImpact();
      }
      _lastT = t;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const photoAsset = 'assets/images/mock/kyoto.jpg';
    return AnimatedBuilder(
      animation: _controller,
      builder: (context, _) {
        final t = _controller.value;

        // Single photo pops in big (0.0 -> 0.16), then scales down fast (0.24 -> 0.52) and lands inside the stamp
        final popIn = Curves.easeOutBack.transform((t / 0.16).clamp(0.0, 1.0));
        final land = Curves.easeInOutCubic.transform(
          ((t - 0.24) / 0.28).clamp(0.0, 1.0),
        );
        final sheen = ((t - 0.54) / 0.36).clamp(0.0, 1.0);

        // 256x274 -> ~163x174 (scale ~0.637) to fill the 210x256 TexturedStamp inner frame
        final photoScale = (1.0 + 0.30 * popIn) * (1.0 - 0.51 * land);
        final photoTilt = (1.0 - popIn) * 0.20 * (1.0 - land);
        final idleTilt = land * math.sin((t - 0.52) * math.pi * 2) * 0.08;

        return Transform(
          alignment: Alignment.center,
          transform: Matrix4.identity()
            ..setEntry(3, 2, 0.002)
            ..rotateX(idleTilt * 0.5)
            ..rotateY(idleTilt),
          child: Stack(
            alignment: Alignment.center,
            children: [
              // Empty TexturedStamp frame behind (scaled up)
              const TexturedStamp(
                width: 210,
                height: 256,
                title: 'KYOTO',
                subtitle: 'JAPAN',
                year: '2026',
                secondary: 'POSTAGE',
              ),
              // Single photo that shrinks and lands directly into the stamp
              Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.002)
                  ..rotateX(photoTilt * 0.5)
                  ..rotateY(photoTilt)
                  ..scaleByDouble(photoScale, photoScale, 1.0, 1.0),
                child: Container(
                  width: 256,
                  height: 274,
                  padding: EdgeInsets.all(6 * (1.0 - land)),
                  decoration: BoxDecoration(
                    color: Colors.white.withValues(alpha: 1.0 - land),
                    boxShadow: [
                      BoxShadow(
                        color: _ink.withValues(alpha: 0.18 * (1.0 - land)),
                        blurRadius: 20,
                        offset: const Offset(0, 10),
                      ),
                    ],
                  ),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      Image.asset(
                        photoAsset,
                        fit: BoxFit.cover,
                        errorBuilder: (_, _, _) => const ColoredBox(
                          color: _line,
                          child: Icon(Icons.photo_camera_outlined, color: _ink),
                        ),
                      ),
                      if (sheen > 0.0 && sheen < 1.0)
                        IgnorePointer(
                          child: DecoratedBox(
                            decoration: BoxDecoration(
                              gradient: LinearGradient(
                                begin: Alignment(-1.6 + 3.2 * sheen, -1.0),
                                end: Alignment(-0.6 + 3.2 * sheen, 1.0),
                                colors: [
                                  Colors.white.withValues(alpha: 0.0),
                                  Colors.white.withValues(alpha: 0.38),
                                  Colors.white.withValues(alpha: 0.0),
                                ],
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ],
          ),
        );
      },
    );
  }
}

class _MockStampGridVisual extends StatefulWidget {
  const _MockStampGridVisual();

  @override
  State<_MockStampGridVisual> createState() => _MockStampGridVisualState();
}

class _MockStampGridVisualState extends State<_MockStampGridVisual>
    with SingleTickerProviderStateMixin {
  static const _mocks = [
    (
      title: 'KYOTO',
      country: 'JAPAN',
      year: '2026',
      image: 'assets/images/mock/kyoto.jpg',
    ),
    (
      title: 'PARIS',
      country: 'FRANCE',
      year: '2025',
      image: 'assets/images/mock/paris.jpg',
    ),
    (
      title: 'CAIRO',
      country: 'EGYPT',
      year: '2025',
      image: 'assets/images/mock/cairo.jpg',
    ),
    (
      title: 'LISBON',
      country: 'PORTUGAL',
      year: '2026',
      image: 'assets/images/mock/lisbon.jpg',
    ),
    (
      title: 'ROME',
      country: 'ITALY',
      year: '2025',
      image: 'assets/images/mock/rome.jpg',
    ),
    (
      title: 'SEOUL',
      country: 'KOREA',
      year: '2026',
      image: 'assets/images/mock/seoul.jpg',
    ),
    (
      title: 'ISTANBUL',
      country: 'TURKEY',
      year: '2025',
      image: 'assets/images/mock/istanbul.jpg',
    ),
    (
      title: 'LONDON',
      country: 'UK',
      year: '2024',
      image: 'assets/images/mock/london.jpg',
    ),
    (
      title: 'TOKYO',
      country: 'JAPAN',
      year: '2026',
      image: 'assets/images/mock/tokyo.jpg',
    ),
    (
      title: 'PRAGUE',
      country: 'CZECHIA',
      year: '2025',
      image: 'assets/images/mock/prague.jpg',
    ),
    (
      title: 'MARRAKECH',
      country: 'MOROCCO',
      year: '2025',
      image: 'assets/images/mock/marrakech.jpg',
    ),
    (
      title: 'VIENNA',
      country: 'AUSTRIA',
      year: '2024',
      image: 'assets/images/mock/vienna.jpg',
    ),
    (
      title: 'BALI',
      country: 'INDONESIA',
      year: '2026',
      image: 'assets/images/mock/bali.jpg',
    ),
    (
      title: 'ATHENS',
      country: 'GREECE',
      year: '2025',
      image: 'assets/images/mock/athens.jpg',
    ),
    (
      title: 'OSLO',
      country: 'NORWAY',
      year: '2024',
      image: 'assets/images/mock/oslo.jpg',
    ),
    (
      title: 'HAVANA',
      country: 'CUBA',
      year: '2025',
      image: 'assets/images/mock/havana.jpg',
    ),
    (
      title: 'ZURICH',
      country: 'SWITZERLAND',
      year: '2026',
      image: 'assets/images/mock/zurich.jpg',
    ),
    (
      title: 'DUBAI',
      country: 'UAE',
      year: '2025',
      image: 'assets/images/mock/dubai.jpg',
    ),
    (
      title: 'REYKJAVIK',
      country: 'ICELAND',
      year: '2026',
      image: 'assets/images/mock/reykjavik.jpg',
    ),
    (
      title: 'SYDNEY',
      country: 'AUSTRALIA',
      year: '2025',
      image: 'assets/images/mock/sydney.jpg',
    ),
  ];

  static const _cellHeight = 204.0;

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 28),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  Widget _buildColumn(
    List<({String title, String country, String year, String image})> items, {
    required bool isLeft,
    required bool scrollUp,
  }) {
    final loopHeight = items.length * _cellHeight;
    final doubled = [...items, ...items];

    return ClipRect(
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, child) {
          final offset = _controller.value * loopHeight;
          final dy = scrollUp ? -offset : -(loopHeight - offset);
          return Transform.translate(offset: Offset(0, dy), child: child);
        },
        child: OverflowBox(
          alignment: Alignment.topCenter,
          maxHeight: double.infinity,
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: doubled.map((m) {
              return Container(
                height: _cellHeight,
                decoration: BoxDecoration(
                  border: Border(
                    right: isLeft ? _side : BorderSide.none,
                    bottom: _side,
                  ),
                ),
                child: Center(
                  child: TexturedStamp(
                    width: 110,
                    height: 134,
                    imagePath: m.image,
                    title: m.title,
                    subtitle: m.country,
                    year: m.year,
                    secondary: 'POSTAGE',
                  ),
                ),
              );
            }).toList(),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final leftItems = [for (var i = 0; i < _mocks.length; i += 2) _mocks[i]];
    final rightItems = [for (var i = 1; i < _mocks.length; i += 2) _mocks[i]];

    return Row(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        Expanded(child: _buildColumn(leftItems, isLeft: true, scrollUp: true)),
        Expanded(
          child: _buildColumn(rightItems, isLeft: false, scrollUp: false),
        ),
      ],
    );
  }
}

class _ArchiveGridVisual extends StatefulWidget {
  const _ArchiveGridVisual();

  @override
  State<_ArchiveGridVisual> createState() => _ArchiveGridVisualState();
}

class _ArchiveGridVisualState extends State<_ArchiveGridVisual>
    with SingleTickerProviderStateMixin {
  static const _stamps = [
    (
      title: 'KYOTO',
      country: 'JAPAN',
      year: '2026',
      image: 'assets/images/mock/kyoto.jpg',
    ),
    (
      title: 'PARIS',
      country: 'FRANCE',
      year: '2025',
      image: 'assets/images/mock/paris.jpg',
    ),
    (
      title: 'CAIRO',
      country: 'EGYPT',
      year: '2025',
      image: 'assets/images/mock/cairo.jpg',
    ),
  ];

  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 7000),
  )..repeat();

  double _lastT = 0.0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final t = _controller.value;
      if ((_lastT < 0.08 && t >= 0.08) || (_lastT < 0.34 && t >= 0.34)) {
        HapticFeedback.selectionClick();
      }
      for (final mark in const [0.555, 0.635, 0.715, 0.815, 0.895, 0.975]) {
        if (_lastT < mark && t >= mark) {
          HapticFeedback.lightImpact();
        }
      }
      _lastT = t;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const buckets = [
      (Icons.search_rounded, 'ARCHIVE'),
      (Icons.collections_bookmark_outlined, 'COLLECTION'),
      (Icons.public_rounded, 'MAP'),
    ];

    return SizedBox(
      width: 340,
      height: 310,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;

          // Phase 1 (0.0 -> 0.48): All 3 stamps fan out and retract
          double fan = 0.0;
          if (t >= 0.08 && t < 0.24) {
            fan = Curves.easeInOutCubic.transform((t - 0.08) / 0.16);
          } else if (t >= 0.24 && t < 0.34) {
            fan = 1.0;
          } else if (t >= 0.34 && t < 0.48) {
            fan = 1.0 - Curves.easeInOutCubic.transform((t - 0.34) / 0.14);
          }

          // Phase 2 (0.48 -> 0.72): One by one, each stamp drops into the single card
          // Phase 3 (0.74 -> 0.98): One by one (reverse order), each stamp rises back out
          double dropFor(int i) {
            final inStart = 0.48 + i * 0.08;
            final outStart = 0.74 + (2 - i) * 0.08;
            if (t < inStart) return 0.0;
            if (t < inStart + 0.075) {
              return Curves.easeInCubic.transform((t - inStart) / 0.075);
            }
            if (t < outStart) return 1.0;
            if (t < outStart + 0.075) {
              return 1.0 -
                  Curves.easeOutCubic.transform((t - outStart) / 0.075);
            }
            return 0.0;
          }

          final activeIdx = t < 0.56
              ? 0
              : (t < 0.64 ? 1 : (t < 0.82 ? 2 : (t < 0.90 ? 1 : 0)));
          final activeDrop = dropFor(activeIdx);
          final boxPulse = activeDrop > 0.7
              ? math.sin(((activeDrop - 0.7) / 0.3) * math.pi)
              : 0.0;
          final activeBucket = buckets[activeIdx];

          return Stack(
            alignment: Alignment.center,
            children: [
              // Single card underneath
              Positioned(
                bottom: 0,
                child: Transform.scale(
                  scale: 1.0 + 0.05 * boxPulse,
                  child: Container(
                    width: 220,
                    height: 58,
                    padding: const EdgeInsets.symmetric(horizontal: 16),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(
                        color: Color.lerp(_line, _ink, boxPulse * 0.5)!,
                      ),
                      boxShadow: [
                        BoxShadow(
                          color: _ink.withValues(alpha: 0.06),
                          blurRadius: 12,
                          offset: const Offset(0, 4),
                        ),
                      ],
                    ),
                    child: AnimatedSwitcher(
                      duration: const Duration(milliseconds: 220),
                      child: Row(
                        key: ValueKey(activeIdx),
                        mainAxisAlignment: MainAxisAlignment.center,
                        children: [
                          Icon(activeBucket.$1, size: 20, color: _ink),
                          const SizedBox(width: 10),
                          Text(
                            activeBucket.$2,
                            style: TextStyle(
                              fontSize: 11,
                              letterSpacing: 1.4,
                              fontWeight: FontWeight.w600,
                              color: _ink.withValues(alpha: 0.75),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ),
              ),
              // All 3 stamps: fan out & retract together, then drop one by one
              Positioned(
                top: 10,
                child: SizedBox(
                  width: 340,
                  height: 220,
                  child: Stack(
                    alignment: Alignment.center,
                    children: List.generate(_stamps.length, (i) {
                      final s = _stamps[i];
                      final stamp = TexturedStamp(
                        width: 152,
                        height: 186,
                        imagePath: s.image,
                        title: s.title,
                        subtitle: s.country,
                        year: s.year,
                        secondary: 'POSTAGE',
                      );

                      final drop = dropFor(i);
                      final dropSpeed = (drop > 0.0 && drop < 1.0)
                          ? math.sin(drop * math.pi)
                          : 0.0;
                      final blurY = dropSpeed * 3.5;

                      final slot = i - 1;
                      final fanAngle = i == 1
                          ? 0.0
                          : slot * (0.06 + 0.16 * fan);
                      final fanDx = i == 1 ? 0.0 : slot * (22.0 + 58.0 * fan);
                      final fanDy = i == 1 ? -16.0 * fan : 4.0 + 12.0 * fan;
                      final fanScale = i == 1 ? 1.0 : (0.90 + 0.04 * fan);

                      final dx = ui.lerpDouble(fanDx, 0.0, drop)!;
                      final dy = ui.lerpDouble(fanDy, 145.0, drop)!;
                      final angle = ui.lerpDouble(fanAngle, 0.0, drop)!;
                      final scale = ui.lerpDouble(fanScale, 0.34, drop)!;
                      final opacity = (1.0 - drop * 1.15).clamp(0.0, 1.0);

                      if (opacity <= 0.01) return const SizedBox.shrink();

                      final child = blurY > 0.15
                          ? ImageFiltered(
                              imageFilter: ui.ImageFilter.blur(
                                sigmaX: blurY * 0.25,
                                sigmaY: blurY,
                              ),
                              child: stamp,
                            )
                          : stamp;

                      return Opacity(
                        opacity: opacity,
                        child: Transform.translate(
                          offset: Offset(dx, dy),
                          child: Transform.rotate(
                            angle: angle,
                            child: Transform.scale(scale: scale, child: child),
                          ),
                        ),
                      );
                    }),
                  ),
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _MapVisual extends StatefulWidget {
  const _MapVisual();

  @override
  State<_MapVisual> createState() => _MapVisualState();
}

class _MapVisualState extends State<_MapVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 11),
  )..repeat();

  double _lastT = 0.0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final t = _controller.value;
      for (final mark in const [0.02, 0.22, 0.44, 0.66, 0.82]) {
        if (_lastT < mark && t >= mark) {
          HapticFeedback.lightImpact();
        }
      }
      _lastT = t;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const pinStamps = [
      (fx: 0.22, fy: 0.28, threshold: 0.02, title: 'KYOTO', country: 'JAPAN', image: 'assets/images/mock/kyoto.jpg'),
      (fx: 0.74, fy: 0.24, threshold: 0.22, title: 'PARIS', country: 'FRANCE', image: 'assets/images/mock/paris.jpg'),
      (fx: 0.26, fy: 0.54, threshold: 0.44, title: 'ROME', country: 'ITALY', image: 'assets/images/mock/rome.jpg'),
      (fx: 0.76, fy: 0.68, threshold: 0.66, title: 'CAIRO', country: 'EGYPT', image: 'assets/images/mock/cairo.jpg'),
      (fx: 0.42, fy: 0.80, threshold: 0.82, title: 'LISBON', country: 'PORTUGAL', image: 'assets/images/mock/lisbon.jpg'),
    ];

    return SizedBox(
      width: double.infinity,
      height: 390,
      child: LayoutBuilder(
        builder: (context, constraints) {
          final w = constraints.maxWidth;
          final h = constraints.maxHeight;
          return AnimatedBuilder(
            animation: _controller,
            builder: (context, _) {
              final t = _controller.value;
              return Stack(
                clipBehavior: Clip.none,
                children: [
                  Positioned.fill(
                    child: ShaderMask(
                      shaderCallback: (rect) {
                        return const RadialGradient(
                          center: Alignment.center,
                          radius: 0.54,
                          colors: [
                            Colors.white,
                            Colors.white,
                            Colors.transparent,
                          ],
                          stops: [0.0, 0.56, 1.0],
                        ).createShader(rect);
                      },
                      blendMode: BlendMode.dstIn,
                      child: CustomPaint(
                        painter: _AbstractMapPainter(progress: t),
                      ),
                    ),
                  ),
                  for (final p in pinStamps)
                    Builder(
                      builder: (context) {
                        final pop = Curves.easeOutBack.transform(
                          ((t - p.threshold) / 0.14).clamp(0.0, 1.0),
                        );
                        if (pop <= 0.01) return const SizedBox.shrink();
                        return Positioned(
                          left: w * p.fx - 28,
                          top: h * p.fy - 74,
                          child: Opacity(
                            opacity: pop.clamp(0.0, 1.0),
                            child: Transform.scale(
                              scale: pop,
                              alignment: Alignment.bottomCenter,
                              child: TexturedStamp(
                                width: 56,
                                height: 68,
                                imagePath: p.image,
                                title: p.title,
                                subtitle: p.country,
                                year: '2026',
                                secondary: 'POSTAGE',
                              ),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              );
            },
          );
        },
      ),
    );
  }
}

class _AbstractMapPainter extends CustomPainter {
  const _AbstractMapPainter({required this.progress});

  final double progress;

  @override
  void paint(Canvas canvas, Size size) {
    // Unshaped organic 2km-radius map boundary (not a square or circle)
    final blob = Path()
      ..moveTo(size.width * 0.14, size.height * 0.22)
      ..cubicTo(
        size.width * 0.28,
        size.height * 0.04,
        size.width * 0.62,
        size.height * 0.06,
        size.width * 0.80,
        size.height * 0.18,
      )
      ..cubicTo(
        size.width * 0.96,
        size.height * 0.30,
        size.width * 0.94,
        size.height * 0.60,
        size.width * 0.82,
        size.height * 0.78,
      )
      ..cubicTo(
        size.width * 0.68,
        size.height * 0.96,
        size.width * 0.36,
        size.height * 0.94,
        size.width * 0.18,
        size.height * 0.84,
      )
      ..cubicTo(
        size.width * 0.02,
        size.height * 0.72,
        size.width * 0.02,
        size.height * 0.38,
        size.width * 0.14,
        size.height * 0.22,
      )
      ..close();

    canvas.save();
    canvas.clipPath(blob);

    // Map base (light grey)
    canvas.drawRect(
      Offset.zero & size,
      Paint()..color = const Color(0xFFEAE7DF),
    );

    // Subtle park / water patch
    final park = Path()
      ..moveTo(size.width * 0.58, size.height * 0.45)
      ..quadraticBezierTo(
        size.width * 0.78,
        size.height * 0.38,
        size.width * 0.88,
        size.height * 0.56,
      )
      ..quadraticBezierTo(
        size.width * 0.80,
        size.height * 0.74,
        size.width * 0.60,
        size.height * 0.66,
      )
      ..close();
    canvas.drawPath(park, Paint()..color = const Color(0xFFDAD7CE));

    // Google Maps-style 2km street & avenue grid
    final minorRoad = Paint()
      ..color = const Color(0xFFF5F3EE)
      ..strokeWidth = 2.2
      ..style = PaintingStyle.stroke;

    final majorRoad = Paint()
      ..color = Colors.white
      ..strokeWidth = 4.5
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    // Secondary streets
    for (final f in [0.18, 0.34, 0.52, 0.70, 0.84]) {
      canvas.drawLine(
        Offset(0, size.height * f),
        Offset(size.width, size.height * (f + 0.05)),
        minorRoad,
      );
      canvas.drawLine(
        Offset(size.width * f, 0),
        Offset(size.width * (f - 0.06), size.height),
        minorRoad,
      );
    }

    // Major curving avenues
    final ave1 = Path()
      ..moveTo(0, size.height * 0.42)
      ..quadraticBezierTo(
        size.width * 0.45,
        size.height * 0.30,
        size.width,
        size.height * 0.48,
      );
    final ave2 = Path()
      ..moveTo(size.width * 0.36, 0)
      ..quadraticBezierTo(
        size.width * 0.48,
        size.height * 0.50,
        size.width * 0.32,
        size.height,
      );
    canvas.drawPath(ave1, majorRoad);
    canvas.drawPath(ave2, majorRoad);

    // Closed S-shaped loop travel path in black (start & end are the same)
    final route = Path()
      ..moveTo(size.width * 0.22, size.height * 0.28)
      ..cubicTo(
        size.width * 0.42,
        size.height * 0.14,
        size.width * 0.60,
        size.height * 0.34,
        size.width * 0.74,
        size.height * 0.24,
      )
      ..cubicTo(
        size.width * 0.84,
        size.height * 0.42,
        size.width * 0.40,
        size.height * 0.40,
        size.width * 0.26,
        size.height * 0.54,
      )
      ..cubicTo(
        size.width * 0.16,
        size.height * 0.68,
        size.width * 0.62,
        size.height * 0.56,
        size.width * 0.76,
        size.height * 0.68,
      )
      ..cubicTo(
        size.width * 0.74,
        size.height * 0.82,
        size.width * 0.56,
        size.height * 0.82,
        size.width * 0.42,
        size.height * 0.80,
      )
      ..cubicTo(
        size.width * 0.20,
        size.height * 0.76,
        size.width * 0.12,
        size.height * 0.46,
        size.width * 0.22,
        size.height * 0.28,
      );

    final pathPaint = Paint()
      ..color = _ink
      ..strokeWidth = 2.0
      ..style = PaintingStyle.stroke
      ..strokeCap = StrokeCap.round;

    final metrics = route.computeMetrics().toList();
    if (metrics.isNotEmpty) {
      final metric = metrics.first;
      final drawnLength = metric.length * progress;
      const dash = 6.0;
      const gap = 5.0;
      double d = 0.0;
      while (d < drawnLength) {
        final end = (d + dash).clamp(0.0, drawnLength);
        canvas.drawPath(metric.extractPath(d, end), pathPaint);
        d += dash + gap;
      }

      final tangent = metric.getTangentForOffset(drawnLength);
      if (tangent != null) {
        canvas.drawCircle(tangent.position, 4.5, Paint()..color = _ink);
      }
    }

    // Pin markers along the S-loop
    final pins = [
      Offset(size.width * 0.22, size.height * 0.28),
      Offset(size.width * 0.74, size.height * 0.24),
      Offset(size.width * 0.26, size.height * 0.54),
      Offset(size.width * 0.76, size.height * 0.68),
      Offset(size.width * 0.42, size.height * 0.80),
    ];
    for (final p in pins) {
      canvas.drawCircle(p, 5.5, Paint()..color = _paper);
      canvas.drawCircle(
        p,
        5.5,
        Paint()
          ..color = _ink
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1.6,
      );
    }

    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _AbstractMapPainter oldDelegate) =>
      oldDelegate.progress != progress;
}

class _ReadyVisual extends StatefulWidget {
  const _ReadyVisual();

  @override
  State<_ReadyVisual> createState() => _ReadyVisualState();
}

class _ReadyVisualState extends State<_ReadyVisual>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 4500),
  )..repeat();

  double _lastT = 0.0;

  @override
  void initState() {
    super.initState();
    _controller.addListener(() {
      final t = _controller.value;
      if (_lastT < 0.22 && t >= 0.22) {
        HapticFeedback.lightImpact();
      }
      if (_lastT < 0.62 && t >= 0.62) {
        HapticFeedback.heavyImpact();
      }
      _lastT = t;
    });
  }

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return SizedBox(
      width: 280,
      height: 320,
      child: AnimatedBuilder(
        animation: _controller,
        builder: (context, _) {
          final t = _controller.value;

          // 0.0 -> 0.25: AI icon drops into the phone's GPU
          final aiDrop = Curves.easeInOutCubic.transform((t / 0.25).clamp(0.0, 1.0));
          final aiOpacity = (1.0 - ((t - 0.20) / 0.08).clamp(0.0, 1.0)).clamp(0.0, 1.0);

          // 0.22 -> 0.48: Phone GPU pulses
          final gpuPulse = (t >= 0.22 && t < 0.48)
              ? math.sin(((t - 0.22) / 0.26) * math.pi * 2).abs()
              : 0.0;

          // 0.48 -> 0.76: Phone scales down, rotates in 3D, and turns into TexturedStamp
          final flip = Curves.easeInOutCubic.transform(((t - 0.48) / 0.28).clamp(0.0, 1.0));
          final showStamp = flip >= 0.5;
          final turn = (flip < 0.5 ? flip : flip - 1.0) * math.pi;
          final flipSpeed = (flip > 0.0 && flip < 1.0) ? math.sin(flip * math.pi) : 0.0;
          final blurX = flipSpeed * 4.5;
          final phoneScale = showStamp ? 1.0 : (1.0 - 0.24 * flip) * (1.0 + 0.03 * gpuPulse);

          final cardChild = showStamp
              ? const TexturedStamp(
                  width: 156,
                  height: 190,
                  imagePath: 'assets/images/mock/kyoto.jpg',
                  title: 'KYOTO',
                  subtitle: 'JAPAN',
                  year: '2026',
                  secondary: 'ON-DEVICE',
                )
              : Container(
                  width: 164,
                  height: 198,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    border: Border.all(
                      color: Color.lerp(_line, _ink, 0.35 + 0.65 * gpuPulse)!,
                      width: 1.5,
                    ),
                    boxShadow: [
                      BoxShadow(
                        color: _ink.withValues(alpha: 0.06 + 0.10 * gpuPulse),
                        blurRadius: 18,
                        offset: const Offset(0, 8),
                      ),
                    ],
                  ),
                  child: Column(
                    mainAxisAlignment: MainAxisAlignment.center,
                    children: [
                      const Icon(Icons.shield_outlined, size: 54, color: _ink),
                      const SizedBox(height: 14),
                      Text(
                        'ON-DEVICE',
                        style: TextStyle(
                          fontSize: 10.5,
                          letterSpacing: 1.8,
                          fontWeight: FontWeight.w600,
                          color: _ink.withValues(alpha: 0.75),
                        ),
                      ),
                      const SizedBox(height: 4),
                      Text(
                        'PRIVATE AI',
                        style: TextStyle(
                          fontSize: 9.5,
                          letterSpacing: 1.4,
                          color: _ink.withValues(alpha: 0.5),
                        ),
                      ),
                    ],
                  ),
                );

          return Stack(
            alignment: Alignment.center,
            children: [
              // AI icon behind the phone, dropping into the GPU
              if (aiOpacity > 0.01)
                Transform.translate(
                  offset: Offset(0, ui.lerpDouble(-145.0, 0.0, aiDrop)!),
                  child: Opacity(
                    opacity: aiOpacity,
                    child: Container(
                      padding: const EdgeInsets.all(12),
                      decoration: BoxDecoration(
                        color: _ink,
                        shape: BoxShape.circle,
                        boxShadow: [
                          BoxShadow(
                            color: _ink.withValues(alpha: 0.2),
                            blurRadius: 12,
                            offset: const Offset(0, 4),
                          ),
                        ],
                      ),
                      child: const Icon(
                        Icons.auto_awesome,
                        size: 24,
                        color: Colors.white,
                      ),
                    ),
                  ),
                ),
              // Big mobile phone scaling down & rotating in 3D into TexturedStamp
              Transform(
                alignment: Alignment.center,
                transform: Matrix4.identity()
                  ..setEntry(3, 2, 0.002)
                  ..rotateY(turn)
                  ..scaleByDouble(phoneScale, phoneScale, 1.0, 1.0),
                child: blurX > 0.15
                    ? ImageFiltered(
                        imageFilter: ui.ImageFilter.blur(
                          sigmaX: blurX,
                          sigmaY: blurX * 0.15,
                        ),
                        child: cardChild,
                      )
                    : cardChild,
              ),
            ],
          );
        },
      ),
    );
  }
}
