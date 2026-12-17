import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1800),
    animationBehavior: AnimationBehavior.preserve,
  );
  bool _started = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_started) return;
    _started = true;
    _run(MediaQuery.of(context).disableAnimations);
  }

  /// Plays the animation while the startup checks run, then navigates.
  Future<void> _run(bool reduceMotion) async {
    final Future<void> anim;
    if (reduceMotion) {
      _c.value = 1;
      anim = Future<void>.delayed(const Duration(milliseconds: 600));
    } else {
      anim = _c.forward().orCancel.catchError((_) {});
    }

    final route = _resolveRoute().catchError((Object e, StackTrace s) {
      FlutterError.reportError(FlutterErrorDetails(exception: e, stack: s));
      return '/login'; // never leave the user stuck on the splash
    });

    final (_, location) = await (anim, route).wait;
    if (mounted) context.go(location);
  }

  Future<String> _resolveRoute() async {
    final prefs = await SharedPreferences.getInstance();
    final done = prefs.getBool('onboarding_done') ?? false;
    if (!done) return '/onboarding';

    final isLoggedIn = Supabase.instance.client.auth.currentSession != null;
    if (!isLoggedIn) return '/login';

    final camOk = await Permission.camera.isGranted;
    final photosOk =
        await Permission.photos.isGranted || await Permission.storage.isGranted;
    final locOk = await Permission.locationWhenInUse.isGranted;
    return camOk && photosOk && locOk ? '/home' : '/permission';
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final size = MediaQuery.sizeOf(context);
    final stampWidth = math.min(
      math.min(size.width * 0.36, 180.0),
      size.height * 0.38 * 756 / 971,
    );

    return Scaffold(
      backgroundColor: Colors.white,
      body: Center(
        child: Semantics(
          label: 'Sefer',
          child: CustomPaint(
            size: Size(stampWidth, stampWidth * 971 / 756),
            painter: _StampPainter(_c),
          ),
        ),
      ),
    );
  }
}

class _StampPainter extends CustomPainter {
  _StampPainter(this.anim) : super(repaint: anim);

  final Animation<double> anim;

  static const _ink = Color(0xFF1B1B1B);
  static const _c = Offset(378, 485);
  static final Path _frame = _buildFrame();

  static Path _buildFrame() {
    final holes = Path();
    void hole(double x, double y) =>
        holes.addOval(Rect.fromCircle(center: Offset(x, y), radius: 29));
    for (var i = -3; i <= 3; i++) {
      hole(378 + i * 91, 9);
      hole(378 + i * 91, 960);
    }
    for (var i = -4; i <= 4; i++) {
      hole(14, 485 + i * 92);
      hole(742, 485 + i * 92);
    }
    final body = Path()..addRect(const Rect.fromLTRB(14, 9, 742, 960));
    return Path.combine(PathOperation.difference, body, holes);
  }

  static Paint _stroke([double w = 9]) => Paint()
    ..color = _ink
    ..style = PaintingStyle.stroke
    ..strokeWidth = w
    ..strokeCap = StrokeCap.round
    ..strokeJoin = StrokeJoin.round;

  /// Eased progress of the window [from, to], in milliseconds.
  double _p(int from, int to, [Curve curve = Curves.easeOutCubic]) => curve
      .transform(((anim.value * 1800 - from) / (to - from)).clamp(0.0, 1.0));

  @override
  void paint(Canvas canvas, Size size) {
    canvas.scale(size.width / 756);
    _paintStamp(canvas);
    _paintBorder(canvas);
    _paintHorizon(canvas);
    _paintNeedle(canvas);
    _paintCorner(canvas);
    _paintWord(canvas);
  }

  // 0-350 ms: stamp presses onto the page.
  void _paintStamp(Canvas canvas) {
    final t = _p(0, 350);
    canvas.save();
    canvas.translate(_c.dx, _c.dy);
    canvas.scale(1.18 - 0.18 * _p(0, 350, Curves.easeOutBack));
    canvas.translate(-_c.dx, -_c.dy);
    final fill = Paint()..color = _ink.withValues(alpha: t);
    canvas.drawPath(_frame, fill);
    canvas.drawRect(
      const Rect.fromLTRB(79, 75, 678, 894),
      Paint()..color = Colors.white.withValues(alpha: t),
    );
    canvas.restore();
  }

  // 250-700 ms: inner border draws itself.
  void _paintBorder(Canvas canvas) {
    final t = _p(250, 700, Curves.easeInOut);
    if (t == 0) return;
    final path = Path()..addRect(const Rect.fromLTRB(104, 101, 652, 867));
    for (final m in path.computeMetrics()) {
      canvas.drawPath(m.extractPath(0, m.length * t), _stroke());
    }
  }

  // 350-700 ms: horizon grows from the centre.
  void _paintHorizon(Canvas canvas) {
    final t = _p(350, 700);
    if (t == 0) return;
    canvas.drawLine(
      _c.translate(-225 * t, 0),
      _c.translate(225 * t, 0),
      _stroke(),
    );
  }

  // 350-1350 ms: needle swings, overshoots and settles.
  void _paintNeedle(Canvas canvas) {
    final t = _p(350, 1350, Curves.linear);
    final alpha = _p(350, 500);
    if (alpha == 0) return;
    final angle = -2.6 * math.exp(-4.5 * t) * math.cos(10 * t) * (1 - t);

    canvas.save();
    canvas.translate(_c.dx, _c.dy);
    canvas.rotate(angle);
    canvas.translate(-_c.dx, -_c.dy);

    const top = Offset(499, 263);
    const left = Offset(333, 459);
    const bottom = Offset(256, 707);
    const right = Offset(422, 510);
    final body = Path()..addPolygon(const [top, right, bottom, left], true);
    canvas.drawPath(
      body,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
    final pen = _stroke()..color = _ink.withValues(alpha: alpha);
    canvas.drawPath(body, pen);
    for (final p in const [top, left, bottom, right]) {
      canvas.drawLine(_c, p, pen);
    }
    canvas.drawCircle(
      _c,
      26,
      Paint()..color = Colors.white.withValues(alpha: alpha),
    );
    canvas.drawCircle(_c, 26, pen);
    canvas.restore();
  }

  // 1100-1400 ms: corner mark pops in.
  void _paintCorner(Canvas canvas) {
    final s = _p(1100, 1400, Curves.easeOutBack);
    if (s == 0) return;
    canvas.save();
    canvas.translate(171, 161);
    canvas.scale(s);
    canvas.translate(-171, -161);
    canvas.drawRect(
      const Rect.fromLTRB(137, 135, 178, 188),
      Paint()..color = _ink,
    );
    final white = Paint()..color = Colors.white;
    for (final x in const [144.0, 157.5, 171.0]) {
      canvas.drawCircle(Offset(x, 135), 4, white);
      canvas.drawCircle(Offset(x, 188), 4, white);
    }
    for (var i = 0; i < 5; i++) {
      canvas.drawCircle(Offset(137, 141.5 + i * 10), 4, white);
      canvas.drawCircle(Offset(178, 141.5 + i * 10), 4, white);
    }
    _glyph(canvas, '1', 197, 175, 51, 1);
    canvas.restore();
  }

  // 950-1500 ms: letters rise one by one.
  void _paintWord(Canvas canvas) {
    const letters = ['S', 'E', 'F', 'E', 'R'];
    const xs = [258.0, 321.0, 381.0, 441.0, 505.0];
    for (var i = 0; i < letters.length; i++) {
      final t = _p(950 + i * 60, 1260 + i * 60);
      if (t > 0) {
        _glyph(canvas, letters[i], xs[i], 833 + 18 * (1 - t), 77, t);
      }
    }
  }

  void _glyph(
    Canvas canvas,
    String ch,
    double cx,
    double baseline,
    double fontSize,
    double opacity,
  ) {
    final tp = TextPainter(
      text: TextSpan(
        text: ch,
        style: TextStyle(
          color: _ink.withValues(alpha: opacity),
          fontSize: fontSize,
          fontWeight: FontWeight.w500,
          height: 1,
        ),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    final ascent = tp.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    tp.paint(canvas, Offset(cx - tp.width / 2, baseline - ascent));
    tp.dispose();
  }

  @override
  bool shouldRepaint(_StampPainter old) => old.anim != anim;
}
