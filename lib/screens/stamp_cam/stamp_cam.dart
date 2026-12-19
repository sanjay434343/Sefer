import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:camera/camera.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
import '../../services/progression_service.dart';
import '../../widget/textured_stamp/textured_stamp.dart';
import '../review/review.dart';

const _paperColor = Color(0xFFF4ECD8);
const _inkColor = Color(0xFFF6EFE0);
const _accColor = Color(0xFFFFB347);
const _bgColor = Color(0xFF0D0B0A);

const _vals = [5, 10, 25, 50, 75, 100];
const _punchMs = 800.0;

class _Hole {
  final double x, y, nx, ny;
  const _Hole(this.x, this.y, this.nx, this.ny);
}

class _PerfData {
  final Path path;
  final List<_Hole> holes;
  const _PerfData(this.path, this.holes);
}

_PerfData _buildPerf(double x0, double y0, double w, double h, double r) {
  final nx = math.max(1, (w / (r * 3.4)).round());
  final ny = math.max(1, (h / (r * 3.4)).round());
  final px = w / nx;
  final py = h / ny;
  final holes = <_Hole>[];
  final path = Path()..moveTo(x0, y0);

  for (int i = 0; i < nx; i++) {
    final c = x0 + i * px + px / 2;
    path.lineTo(c - r, y0);
    path.arcToPoint(Offset(c + r, y0), radius: Radius.circular(r), clockwise: false);
    holes.add(_Hole(c, y0, 0, -1));
  }
  path.lineTo(x0 + w, y0);

  for (int i = 0; i < ny; i++) {
    final c = y0 + i * py + py / 2;
    path.lineTo(x0 + w, c - r);
    path.arcToPoint(Offset(x0 + w, c + r), radius: Radius.circular(r), clockwise: false);
    holes.add(_Hole(x0 + w, c, 1, 0));
  }
  path.lineTo(x0 + w, y0 + h);

  for (int i = 0; i < nx; i++) {
    final c = x0 + w - i * px - px / 2;
    path.lineTo(c + r, y0 + h);
    path.arcToPoint(Offset(c - r, y0 + h), radius: Radius.circular(r), clockwise: false);
    holes.add(_Hole(c, y0 + h, 0, 1));
  }
  path.lineTo(x0, y0 + h);

  for (int i = 0; i < ny; i++) {
    final c = y0 + h - i * py - py / 2;
    path.lineTo(x0, c + r);
    path.arcToPoint(Offset(x0, c - r), radius: Radius.circular(r), clockwise: false);
    holes.add(_Hole(x0, c, -1, 0));
  }
  path.close();
  return _PerfData(path, holes);
}

enum _ParticleKind { chad, spark, dust, ring }

class _Particle {
  final _ParticleKind kind;
  double x, y, vx, vy, g, vr, s, life;
  double r = 0;
  final double maxLife;

  _Particle({
    required this.kind,
    required this.x,
    required this.y,
    this.vx = 0,
    this.vy = 0,
    this.g = 0,
    this.vr = 0,
    this.s = 3,
    required this.life,
  }) : maxLife = life;
}

class _StampBody {
  final int id;
  final ui.Image? photo;
  final Color ink;
  final int val;
  final DateTime createdAt;
  final Path perfPath;
  final List<Offset> speckles;

  double x, y, a = 0, vx = 0, vy = 0, w = 0, sc = 1.0, hw, hh;
  String mode = 'held';
  double t = 0, t2 = 0, side = 1;
  double opacity = 1.0;
  bool fadingOut = false;

  String? imagePath;
  String? rawDescription;
  bool describing = false;
  final bool fromCamera;

  _StampBody({
    required this.id,
    required this.photo,
    required this.ink,
    required this.val,
    required this.createdAt,
    required this.perfPath,
    required this.speckles,
    required this.x,
    required this.y,
    required this.hw,
    required this.hh,
    this.imagePath,
    this.fromCamera = false,
  });
}

class _CutJob {
  final double t0;
  int n = 0;
  String ph = 'punch';
  double t2 = 0;
  final _StampBody body;
  _Hole? head;

  _CutJob({required this.t0, required this.body});
}

class _SwapCardData {
  final String name;
  final Color color;
  final Color ink;
  final double radius;
  final ColorFilter? filter;
  const _SwapCardData(this.name, this.color, this.ink, [this.radius = 12, this.filter]);
}

final List<_SwapCardData> _swapCards = List.generate(100, (i) {
  const palettes = [
    ('CLASSIC', Color(0xFFE7E5EE), Color(0xFF243B55)),
    ('MINT', Color(0xFF7FC9C3), Color(0xFF2E7D4F)),
    ('AMBER', Color(0xFFD9A05C), Color(0xFFC96A12)),
    ('ROSE', Color(0xFFD98AA0), Color(0xFFB3262D)),
    ('OCEAN', Color(0xFF8AB4D8), Color(0xFF10304A)),
    ('SAGE', Color(0xFFB7C9A8), Color(0xFF243B2C)),
    ('DUSK', Color(0xFFB8A9D9), Color(0xFF2B2150)),
    ('SEPIA', Color(0xFFE2CFA4), Color(0xFF3B2A17)),
    ('NOIR', Color(0xFF3A3632), Color(0xFFF1EAD8)),
    ('CORAL', Color(0xFFE89880), Color(0xFF6B2214)),
  ];
  const radii = [0.0, 6.0, 12.0, 20.0, 28.0];
  const filters = <ColorFilter?>[
    null,
    ColorFilter.matrix([1.3, 0, 0, 0, -25, 0, 1.3, 0, 0, -25, 0, 0, 1.3, 0, -25, 0, 0, 0, 1, 0]), // High Contrast
    ColorFilter.matrix([1.15, 0, 0, 0, 15, 0, 1.0, 0, 0, 5, 0, 0, 0.85, 0, -10, 0, 0, 0, 1, 0]), // Warm Temp
    ColorFilter.matrix([0.85, 0, 0, 0, -10, 0, 1.0, 0, 0, 5, 0, 0, 1.2, 0, 15, 0, 0, 0, 1, 0]), // Cool Temp
    ColorFilter.matrix([-1, 0, 0, 0, 255, 0, -1, 0, 0, 255, 0, 0, -1, 0, 255, 0, 0, 0, 1, 0]), // Negative
    ColorFilter.matrix([0.33, 0.59, 0.11, 0, 0, 0.33, 0.59, 0.11, 0, 0, 0.33, 0.59, 0.11, 0, 0, 0, 0, 0, 1, 0]), // Mono Grain
  ];
  final p = palettes[i % palettes.length];
  final r = radii[(i ~/ palettes.length) % radii.length];
  final f = filters[(i ~/ (palettes.length * radii.length)) % filters.length];
  return _SwapCardData('${p.$1} #${i + 1}', p.$2, p.$3, r, f);
});

class StampCamScreen extends StatefulWidget {
  const StampCamScreen({super.key});

  @override
  State<StampCamScreen> createState() => _StampCamScreenState();
}

class _StampCamScreenState extends State<StampCamScreen> with TickerProviderStateMixin {
  static const _channel = MethodChannel('com.example.sefer/embedding');
  static const _progressChannel = EventChannel('com.example.sefer/download_progress');
  final _picker = ImagePicker();
  final _rng = math.Random();

  List<CameraDescription> _cameras = [];
  CameraController? _camController;
  bool _frontCam = true;
  bool _plasmaOn = false;

  bool _soundOn = true;
  bool _hapticOn = true;
  bool _cutting = false;
  StampStyleDef _activeStyle = kStampStyles[0];
  Color _ink = kStampStyles[0].ink;
  int _val = _vals[0];

  double _sw = 0, _sh = 0, _w = 240, _h = 293, _r = 6, _ox = 0, _oy = 0, _m = 18, _bd = 44, _pw = 204, _ph = 231;
  List<_Hole> _holes = [];
  Path _clipPath = Path();
  Path _localPerfPath = Path();
  List<Offset> _frameSpeckles = [];

  late final Ticker _ticker;
  double _lastSec = 0;
  double _nowMs = 0;
  final List<_StampBody> _bodies = [];
  final List<_Particle> _particles = [];
  _CutJob? _job;
  int _nextId = 1;

  // Swap stack spring state (100% matching swap-stack-v2.html)
  double _stkPos = 0, _stkVel = 0, _stkTarget = 0;
  double _stkPress = 0, _stkPressV = 0, _stkPressT = 0;
  bool _stkDragging = false;
  int _stkLastActive = 0;
  double _stkStartX = 0, _stkStartPos = 0, _stkLastX = 0, _stkFlick = 0;
  double _stkLastT = 0;
  bool _stkMoved = false;
  bool _stkPointerDown = false;

  late final AnimationController _idleCtrl;
  late final AnimationController _flashCtrl;
  late final AnimationController _shakeCtrl;
  late final AnimationController _popCtrl;

  String? _noteText;
  Timer? _noteTimer;

  bool _busy = false;
  int? _downloadPct;
  bool _showRaw = false;

  @override
  void initState() {
    super.initState();
    _ink = _swapCards[0].ink;
    _val = _vals[_rng.nextInt(_vals.length)];

    _idleCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 3200))
      ..repeat(reverse: true);
    _flashCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 450));
    _shakeCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 380));
    _popCtrl = AnimationController(vsync: this, duration: const Duration(milliseconds: 550), value: 1.0);

    _ticker = createTicker(_onTick)..start();
    _initCameras();
    _channel.invokeMethod<String>('prewarm').catchError((_) => null);
  }

  double _rnd(double a, double b) => a + _rng.nextDouble() * (b - a);

  List<Offset> _makeSpeckles(double w, double h) =>
      List.generate(260, (_) => Offset(_rnd(0, w), _rnd(0, h)));

  void _updateLayout(Size size) {
    if (_sw == size.width && _sh == size.height) return;
    _sw = size.width;
    _sh = size.height;
    _w = math.min(math.min(_sw * 0.68, _sh * 0.46), 320).roundToDouble();
    _h = (_w * 1.22).roundToDouble();
    _r = _w / 38;
    _ox = (_sw - _w) / 2;
    _oy = (_sh - _h) / 2 - 20;
    _m = _w * 0.075;
    _bd = _h * 0.23;
    _pw = _w - 2 * _m;
    _ph = _h - _m - _bd;

    final stagePerf = _buildPerf(_ox, _oy, _w, _h, _r);
    _holes = stagePerf.holes;
    _clipPath = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          Rect.fromLTWH(_ox + _m, _oy + _m, _pw, _ph),
          Radius.zero,
        ),
      );
    _localPerfPath = _buildPerf(0, 0, _w, _h, _r).path;
    if (_frameSpeckles.isEmpty) _frameSpeckles = _makeSpeckles(_w, _h);
  }

  Future<void> _initCameras() async {
    try {
      _cameras = await availableCameras();
      if (_cameras.isEmpty) {
        if (mounted) {
          setState(() => _plasmaOn = true);
          _showNote('Camera unavailable, showing a demo feed');
        }
        return;
      }
      await _startCam();
    } catch (_) {
      if (mounted) {
        setState(() => _plasmaOn = true);
        _showNote('Camera unavailable, showing a demo feed');
      }
    }
  }

  Future<void> _startCam() async {
    if (_cameras.isEmpty) {
      setState(() => _plasmaOn = true);
      return;
    }
    final targetLens = _frontCam ? CameraLensDirection.front : CameraLensDirection.back;
    final desc = _cameras.firstWhere(
      (c) => c.lensDirection == targetLens,
      orElse: () => _cameras.first,
    );
    final old = _camController;
    _camController = null;
    await old?.dispose();

    final ctrl = CameraController(desc, ResolutionPreset.high, enableAudio: false);
    try {
      await ctrl.initialize();
      if (!mounted) {
        await ctrl.dispose();
        return;
      }
      setState(() {
        _camController = ctrl;
        _plasmaOn = false;
      });
    } catch (_) {
      await ctrl.dispose();
      if (mounted) {
        setState(() => _plasmaOn = true);
        _showNote('Camera unavailable, showing a demo feed');
      }
    }
  }

  void _showNote(String msg) {
    _noteTimer?.cancel();
    setState(() => _noteText = msg);
    _noteTimer = Timer(const Duration(milliseconds: 2800), () {
      if (mounted) setState(() => _noteText = null);
    });
  }

  void _snd(String method, [Map<String, dynamic>? args]) {
    if (!_soundOn) return;
    _channel.invokeMethod(method, args).catchError((_) {});
  }

  void _vib(List<int> pattern) {
    if (!_hapticOn) return;
    if (pattern.length > 2) {
      HapticFeedback.mediumImpact();
    } else if (pattern.isNotEmpty && pattern.first >= 30) {
      HapticFeedback.heavyImpact();
    } else {
      HapticFeedback.lightImpact();
    }
  }

  void _mkParticle(_Particle p) => _particles.add(p);

  void _emitChad(_Hole h) {
    _mkParticle(_Particle(
      kind: _ParticleKind.chad,
      x: h.x,
      y: h.y,
      vx: h.nx * _rnd(60, 220) + _rnd(-60, 60),
      vy: h.ny * _rnd(60, 220) - _rnd(60, 260),
      g: 1700,
      life: _rnd(0.9, 1.5),
      s: _r,
      vr: _rnd(-12, 12),
    ));
  }

  void _emitSparks(_Hole h) {
    for (int i = 0; i < 3; i++) {
      _mkParticle(_Particle(
        kind: _ParticleKind.spark,
        x: h.x,
        y: h.y,
        vx: h.nx * _rnd(100, 400) + _rnd(-200, 200),
        vy: h.ny * _rnd(100, 400) + _rnd(-200, 60),
        g: 900,
        life: _rnd(0.2, 0.45),
      ));
    }
  }

  void _emitRing() {
    _mkParticle(_Particle(
      kind: _ParticleKind.ring,
      x: _ox + _w / 2,
      y: _oy + _h / 2,
      life: 0.55,
      s: _w * 0.4,
      vx: _w * 0.55,
    ));
  }

  void _triggerFlash() => _flashCtrl.forward(from: 0.0);
  void _triggerShake() => _shakeCtrl.forward(from: 0.0);

  void _onTick(Duration elapsed) {
    final nowSec = elapsed.inMicroseconds / 1e6;
    final dt = _lastSec == 0 ? 0.016 : (nowSec - _lastSec).clamp(0.001, 0.033);
    _lastSec = nowSec;
    _nowMs = elapsed.inMicroseconds / 1000.0;

    _cutStep(_nowMs);
    for (final b in _bodies) {
      _stepBody(b, _nowMs, dt / 2);
      _stepBody(b, _nowMs, dt / 2);
    }

    for (int i = _particles.length - 1; i >= 0; i--) {
      final p = _particles[i];
      p.life -= dt;
      if (p.life <= 0) {
        _particles.removeAt(i);
        continue;
      }
      p.vy += p.g * dt;
      p.x += p.vx * dt;
      p.y += p.vy * dt;
      p.r += p.vr * dt;
    }

    for (int i = _bodies.length - 1; i >= 0; i--) {
      final b = _bodies[i];
      if (b.fadingOut) {
        b.opacity -= dt * 2.5;
        if (b.opacity <= 0) _bodies.removeAt(i);
      }
    }

    // Step swap-stack springs (k=170, c=24 for position; k=420, c=30 for press)
    if (!_stkDragging) {
      _stkVel += (170 * (_stkTarget - _stkPos) - 24 * _stkVel) * dt;
      _stkPos += _stkVel * dt;
    }
    _stkPressV += (420 * (_stkPressT - _stkPress) - 30 * _stkPressV) * dt;
    _stkPress += _stkPressV * dt;

    final active = ((_stkPos.round() % kStampStyles.length) + kStampStyles.length) % kStampStyles.length;
    if (active != _stkLastActive) {
      _stkLastActive = active;
      _activeStyle = kStampStyles[active];
      _ink = _activeStyle.ink;
      if (_hapticOn) HapticFeedback.selectionClick();
    }

    if (mounted) setState(() {});
  }

  void _stepBody(_StampBody b, double now, double dt) {
    if (b.mode == 'held') {
      b.x = _ox + _w / 2 + _rnd(-1.1, 1.1);
      b.y = _oy + _h / 2 + _rnd(-1.1, 1.1);
      return;
    }
    if (b.mode == 'rip') {
      final u = ((now - b.t) / 170).clamp(0.0, 1.0);
      final ease = u * u * (3 - 2 * u);
      final ang = b.side * 0.25 * ease;
      final px = _ox + (b.side > 0 ? 0.0 : _w);
      final py = _oy + _h;
      final dx = _ox + _w / 2 - px;
      final dy = _oy + _h / 2 - py;
      final c = math.cos(ang);
      final s = math.sin(ang);
      b.a = ang;
      b.x = px + dx * c - dy * s;
      b.y = py + dx * s + dy * c;
      if (u >= 1.0) {
        b.mode = 'fly';
        b.t2 = now;
        _snd('soundDing');
      }
      return;
    }
    if (b.mode == 'fly') {
      final u = ((now - b.t2) / 480).clamp(0.0, 1.0);
      final ease = Curves.easeInOutCubic.transform(u);
      final bottomPad = MediaQuery.of(context).padding.bottom;
      const targetX = 64.0;
      final targetY = _sh - bottomPad - 81.0;
      b.x = ui.lerpDouble(_ox + _w / 2, targetX, ease)!;
      b.y = ui.lerpDouble(_oy + _h / 2, targetY, ease)!;
      b.sc = ui.lerpDouble(1.0, 54.0 / _w, ease)!;
      b.a = ui.lerpDouble(b.side * 0.25, -0.06, ease)!;
      if (u >= 1.0) b.mode = 'gallery';
    }
  }

  void _cutStep(double now) {
    final job = _job;
    if (job == null) return;
    final n = _holes.length;
    if (job.ph == 'punch') {
      final p = ((now - job.t0 - 140) / _punchMs).clamp(0.0, 1.0);
      final tg = (p * n).floor();
      while (job.n < tg) {
        final h = _holes[job.n];
        _emitChad(h);
        _emitSparks(h);
        if (job.n % 2 == 0) _snd('soundTick', {'pitch': 1400.0 + p * 2600.0});
        if (_hapticOn) HapticFeedback.selectionClick();
        job.n++;
      }
      job.head = p > 0 && n > 0 ? _holes[math.min(tg, n - 1)] : null;
      if (p >= 1.0) {
        job.ph = 'rip';
        job.head = null;
        final b = job.body;
        b.mode = 'rip';
        b.t = now;
        b.side = _rng.nextBool() ? 1.0 : -1.0;
        _snd('soundRip');
        _vib([40, 20, 25, 15, 50]);
        _triggerShake();
        _emitRing();
      }
    } else if (job.ph == 'rip') {
      if (job.body.mode == 'fly' || job.body.mode == 'gallery') {
        job.ph = 'wait';
        job.t2 = now;
      }
    } else if (now - job.t2 > 350) {
      _val = _vals[_rng.nextInt(_vals.length)];
      _frameSpeckles = _makeSpeckles(_w, _h);
      _popCtrl.forward(from: 0.0);
      setState(() {
        _cutting = false;
        _job = null;
      });
    }
  }

  Future<ui.Image?> _decodeUiImage(Uint8List bytes) async {
    final codec = await ui.instantiateImageCodec(bytes);
    final frame = await codec.getNextFrame();
    return frame.image;
  }

  Future<ui.Image> _cropToStampWindow(ui.Image src, String outPath) async {
    final sw = src.width.toDouble();
    final sh = src.height.toDouble();
    final side = math.min(sw, sh);
    final srcRect = Rect.fromLTWH((sw - side) / 2, (sh - side) / 2, side, side);
    const targetSize = 720.0;
    const dstRect = Rect.fromLTWH(0, 0, targetSize, targetSize);

    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, dstRect);
    canvas.drawImageRect(src, srcRect, dstRect, Paint()..filterQuality = FilterQuality.high);
    final pic = rec.endRecording();
    final cropped = await pic.toImage(targetSize.toInt(), targetSize.toInt());
    final bd = await cropped.toByteData(format: ui.ImageByteFormat.png);
    if (bd != null) {
      await File(outPath).writeAsBytes(bd.buffer.asUint8List());
    }
    return cropped;
  }

  Future<ui.Image?> _renderPlasmaSnapshot() async {
    final rec = ui.PictureRecorder();
    final canvas = Canvas(rec, const Rect.fromLTWH(0, 0, 480, 640));
    _PlasmaPainter(_nowMs).paint(canvas, const Size(480, 640));
    final pic = rec.endRecording();
    return pic.toImage(480, 640);
  }

  Future<void> _cutFromCamera() async {
    if (_cutting) return;
    if (_camController == null && !_plasmaOn) {
      _showNote('Waiting for the camera');
      return;
    }

    String? savedPath;
    ui.Image? img;
    if (!_plasmaOn && _camController != null && _camController!.value.isInitialized) {
      try {
        final xfile = await _camController!.takePicture();
        savedPath = xfile.path;
        final bytes = await File(savedPath).readAsBytes();
        img = await _decodeUiImage(bytes);
        if (img != null) {
          img = await _cropToStampWindow(img, savedPath);
        }
        try {
          final compressed = await _channel.invokeMethod<String>(
            'compressImage',
            {
              'path': savedPath,
              'quality': 76,
              'maxDim': 512,
              'maxBytes': 60 * 1024,
            },
          );
          if (compressed != null && compressed.isNotEmpty) {
            savedPath = compressed;
          }
        } catch (_) {}
      } catch (_) {
        img = await _renderPlasmaSnapshot();
      }
    } else {
      img = await _renderPlasmaSnapshot();
    }
    _startCutWithImage(img, savedPath, fromCamera: !_plasmaOn);
  }

  Future<void> _pickPhoto() async {
    if (_cutting) return;
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null) return;
    var path = file.path;
    try {
      final compressed = await _channel.invokeMethod<String>(
        'compressImage',
        {
          'path': path,
          'quality': 76,
          'maxDim': 512,
          'maxBytes': 60 * 1024,
        },
      );
      if (compressed != null && compressed.isNotEmpty) {
        path = compressed;
      }
    } catch (_) {}
    final bytes = await File(path).readAsBytes();
    final img = await _decodeUiImage(bytes);
    _startCutWithImage(img, path, fromCamera: false);
  }

  void _startCutWithImage(ui.Image? photo, String? imagePath, {bool fromCamera = false}) {
    if (!mounted) return;
    setState(() {
      _cutting = true;
    });

    final id = _nextId++;
    final now = DateTime.now();
    final body = _StampBody(
      id: id,
      photo: photo,
      ink: _ink,
      val: _val,
      createdAt: now,
      perfPath: _localPerfPath,
      speckles: _makeSpeckles(_w, _h),
      x: _ox + _w / 2,
      y: _oy + _h / 2,
      hw: _w / 2,
      hh: _h / 2,
      imagePath: imagePath,
      fromCamera: fromCamera,
    );
    _bodies.add(body);
    if (_bodies.where((b) => !b.fadingOut).length > 14) {
      final oldest = _bodies.firstWhere((b) => !b.fadingOut);
      oldest.fadingOut = true;
    }

    final post = StampPost(
      id: StampStore.posts.value.length + 1,
      imagePath: imagePath,
      ink: _ink,
      val: _val,
      createdAt: now,
      describing: imagePath != null,
    );

    _triggerFlash();
    _triggerShake();
    _snd('soundShutter');
    _snd('soundZip');
    if (_hapticOn) HapticFeedback.mediumImpact();

    _job = _CutJob(t0: _nowMs, body: body);

    if (imagePath != null) {
      _describeStamp(body, post, imagePath, fromCamera: fromCamera);
    }
  }

  Future<void> _describeStamp(_StampBody body, StampPost post, String path, {bool fromCamera = false}) async {
    body.describing = true;
    try {
      final rawJson = await _channel.invokeMethod<String>('analyzeStamp', {'path': path});
      if (rawJson != null && mounted) {
        final data = jsonDecode(rawJson) as Map<String, dynamic>;
        final emb = (data['embedding'] as List).map((e) => (e as num).toDouble()).toList();
        final phashHex = data['phash'] as String? ?? '';
        final sim = await StampDb.instance.findSimilarStamps(
          StampDb.parseHexPHash(phashHex),
          emb,
        );
        final rawDesc = data['raw_description'] as String? ?? '';
        body.rawDescription = rawDesc;
        post.rawDescription = rawDesc;
        String? detectedCountry;
        String? locationLabel;
        if (fromCamera) {
          try {
            final loc = await _channel.invokeMapMethod<String, dynamic>('getLocationInfo');
            if (loc != null) {
              detectedCountry = loc['country'] as String?;
              final parts = [loc['city'], loc['state'], loc['country']]
                  .whereType<String>()
                  .where((s) => s.isNotEmpty)
                  .toList();
              if (parts.isNotEmpty) locationLabel = parts.join(', ');
            }
          } catch (_) {}
        }
        if (mounted) {
          context.push(
            '/review',
            extra: ReviewArgs(
              imagePath: path,
              phash: phashHex,
              embedding: emb,
              subject: data['subject'] as String? ?? '',
              category: data['category'] as String?,
              colors: data['colors'] as String? ?? '',
              perforation: data['perforation'] as String? ?? 'perforated',
              conditionGuess: data['condition_guess'] as String? ?? 'Fine',
              rawDescription: rawDesc,
              inkColor: body.ink.toARGB32(),
              postageVal: body.val,
              styleId: _activeStyle.id,
              textureId: _activeStyle.defaultTextureId,
              duplicateStampId: sim.topMatches.isNotEmpty ? sim.topMatches.first.stampId : null,
              similarityBand: sim.band,
              exactPHash: sim.exactPHash,
              topMatches: sim.topMatches,
              country: detectedCountry,
              locationLabel: (data['visible_text'] as String?)?.isNotEmpty == true
                  ? data['visible_text'] as String
                  : locationLabel,
            ),
          );
        }
      }
    } catch (e) {
      body.rawDescription = 'Error: $e';
      post.rawDescription = body.rawDescription;
    } finally {
      body.describing = false;
      post.describing = false;
      StampStore.update();
    }
  }

  String _formatDescription(String raw) {
    if (_showRaw) return raw;
    for (final line in raw.split('\n')) {
      if (line.startsWith('DESCRIPTION: ')) {
        return line.substring('DESCRIPTION: '.length).trim();
      }
    }
    return raw;
  }

  Future<void> _downloadWithProgress(String method, String label) async {
    setState(() {
      _busy = true;
      _downloadPct = 0;
      _showNote('$label 0%');
    });
    final sub = _progressChannel.receiveBroadcastStream().listen((event) {
      if (event is int && mounted) {
        setState(() {
          _downloadPct = event;
          _noteText = '$label $event%';
        });
      }
    });
    try {
      final res = await _channel.invokeMethod<String>(method);
      if (method == 'downloadModel') {
        _channel.invokeMethod<String>('prewarm').catchError((_) => null);
      }
      if (mounted) _showNote(res?.split('\n').first ?? 'Done');
    } catch (e) {
      if (mounted) _showNote('Error: $e');
    } finally {
      await sub.cancel();
      if (mounted) {
        setState(() {
          _busy = false;
          _downloadPct = null;
        });
      }
    }
  }

  void _openModelSheet() {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1613),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheetState) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const Text(
                'Settings',
                style: TextStyle(color: _inkColor, fontSize: 18, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 8),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Sound effects', style: TextStyle(color: _inkColor)),
                value: _soundOn,
                onChanged: (v) {
                  setState(() => _soundOn = v);
                  setSheetState(() {});
                },
              ),
              SwitchListTile(
                contentPadding: EdgeInsets.zero,
                title: const Text('Haptics', style: TextStyle(color: _inkColor)),
                value: _hapticOn,
                onChanged: (v) {
                  setState(() => _hapticOn = v);
                  setSheetState(() {});
                  if (v) HapticFeedback.lightImpact();
                },
              ),
              const Divider(color: Colors.white24),
              const SizedBox(height: 8),
              const Text(
                'AI Model & Word Bank',
                style: TextStyle(color: _inkColor, fontSize: 16, fontWeight: FontWeight.bold),
              ),
              const SizedBox(height: 14),
              FilledButton(
                onPressed: _busy
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        _downloadWithProgress('downloadModel', 'Downloading model...');
                      },
                child: Text(_downloadPct != null ? 'Downloading $_downloadPct%' : 'Download Model'),
              ),
              const SizedBox(height: 8),
              FilledButton.tonal(
                onPressed: _busy
                    ? null
                    : () {
                        Navigator.pop(ctx);
                        _downloadWithProgress('downloadWordData', 'Downloading word data...');
                      },
                child: const Text('Download Word Data'),
              ),
              const SizedBox(height: 8),
              OutlinedButton(
                onPressed: _busy
                    ? null
                    : () async {
                        Navigator.pop(ctx);
                        final res = await _channel.invokeMethod<String>('deleteModel');
                        if (mounted && res != null) _showNote(res);
                      },
                child: const Text('Delete Model'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _openStampDescription(_StampBody body) {
    showModalBottomSheet(
      context: context,
      backgroundColor: const Color(0xFF1A1613),
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) => StatefulBuilder(
        builder: (ctx, setSheet) => Padding(
          padding: const EdgeInsets.all(20),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  Text(
                    'Stamp #${body.id}',
                    style: const TextStyle(color: _inkColor, fontSize: 18, fontWeight: FontWeight.bold),
                  ),
                  SegmentedButton<bool>(
                    style: SegmentedButton.styleFrom(
                      foregroundColor: _inkColor,
                      selectedForegroundColor: _bgColor,
                      selectedBackgroundColor: _inkColor,
                    ),
                    segments: const [
                      ButtonSegment(value: false, label: Text('Formatted')),
                      ButtonSegment(value: true, label: Text('Raw')),
                    ],
                    selected: {_showRaw},
                    onSelectionChanged: (s) {
                      setState(() => _showRaw = s.first);
                      setSheet(() {});
                    },
                  ),
                ],
              ),
              const SizedBox(height: 12),
              if (body.describing)
                const LinearProgressIndicator()
              else
                SelectableText(
                  _formatDescription(body.rawDescription ?? 'No description available for demo feed.'),
                  style: TextStyle(
                    color: _inkColor,
                    fontFamily: _showRaw ? 'monospace' : null,
                    fontSize: 14,
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }

  @override
  void dispose() {
    _ticker.dispose();
    _idleCtrl.dispose();
    _flashCtrl.dispose();
    _shakeCtrl.dispose();
    _popCtrl.dispose();
    _noteTimer?.cancel();
    _camController?.dispose();
    super.dispose();
  }

  Widget _buildCameraFeed({required bool blurred}) {
    Widget feed;
    if (_plasmaOn || _camController == null || !_camController!.value.isInitialized) {
      feed = CustomPaint(painter: _PlasmaPainter(_nowMs), size: Size.infinite);
    } else {
      feed = FittedBox(
        fit: BoxFit.cover,
        child: SizedBox(
          width: _camController!.value.previewSize?.height ?? 720,
          height: _camController!.value.previewSize?.width ?? 1280,
          child: CameraPreview(_camController!),
        ),
      );
    }

    if (blurred) {
      return Transform(
        alignment: Alignment.center,
        transform: Matrix4.diagonal3Values(1.15, 1.15, 1.0),
        child: ImageFiltered(
          imageFilter: ui.ImageFilter.blur(sigmaX: 22, sigmaY: 22),
          child: ColorFiltered(
            colorFilter: const ColorFilter.matrix([
              0.50, -0.04, -0.04, 0, 0,
              -0.04, 0.50, -0.04, 0, 0,
              -0.04, -0.04, 0.50, 0, 0,
              0, 0, 0, 1, 0,
            ]),
            child: feed,
          ),
        ),
      );
    }
    return feed;
  }

  Offset _shakeOffset() {
    final t = _shakeCtrl.value;
    if (t == 0 || t == 1) return Offset.zero;
    if (t < 0.25) return const Offset(-6, 4);
    if (t < 0.50) return const Offset(6, -5);
    if (t < 0.75) return const Offset(-4, -2);
    return const Offset(3, 3);
  }

  double _shakeAngle() {
    final t = _shakeCtrl.value;
    if (t == 0 || t == 1) return 0;
    if (t < 0.25) return -0.4 * math.pi / 180;
    if (t < 0.50) return 0.4 * math.pi / 180;
    return 0;
  }

  double _smooth(double t) => t * t * (3 - 2 * t);
  double _mod(double a, double b) => ((a % b) + b) % b;

  Widget _buildSwapStack() {
    const double cardSize = 96.0;
    final int n = _swapCards.length;
    final rendered = <({int zi, Widget widget})>[];

    for (int i = 0; i < n; i++) {
      final card = _swapCards[i];
      final double r = _mod(i - _stkPos, n.toDouble());
      double d, x, y, ry, rz = 0, op = 1;
      int zi;

      if (r > n - 1) {
        final double q = n - r;
        final double s = math.sin(math.pi * q);
        d = 3 * _smooth(q);
        x = d * 14 - 84 * s;
        y = -d * 2 - 10 * s;
        ry = -d * 10 + 16 * s;
        rz = -9 * s;
        zi = q < 0.5 ? 200 : (100 - d * 10).round();
        final double endOp = math.max(0.0, 1.0 - (n - 1 - 3));
        op = 1 + (endOp - 1) * _smooth(q);
      } else {
        d = math.min(r, 3.0);
        x = d * 14;
        y = -d * 2;
        ry = -d * 10;
        zi = (100 - r * 10).round();
        op = r <= 3 ? 1.0 : math.max(0.0, 1.0 - (r - 3));
      }

      final double bright = 1.0 - math.min(d, 3.0) * 0.06;
      final double frontness = math.max(0.0, 1.0 - d);
      final double sc = (1.0 - d * 0.03) * (1.0 - _stkPress * 0.1 * frontness);
      y += _stkPress * 3 * frontness;

      final tabOp = math.max(0.0, 1.0 - d * 1.5);
      final labelOp = math.max(0.0, 1.0 - d * 1.6);

      final m = Matrix4.identity()
        ..setEntry(3, 2, 0.00143) // perspective(700px)
        ..translateByDouble(x, y, 0.0, 1.0)
        ..rotateY(ry * math.pi / 180.0)
        ..rotateZ(rz * math.pi / 180.0)
        ..scaleByDouble(sc, sc, 1.0, 1.0);

      final shadowBlur = frontness > 0.5 && _stkPress > 0.02 ? 26 - _stkPress * 12 : 26.0;
      final shadowY = frontness > 0.5 && _stkPress > 0.02 ? 16 - _stkPress * 10 : 16.0;

      rendered.add((
        zi: zi,
        widget: Opacity(
          opacity: op.clamp(0.0, 1.0),
          child: Transform(
            alignment: const FractionalOffset(0.25, 0.5),
            transform: m,
            child: ColorFiltered(
              colorFilter: ColorFilter.matrix([
                bright, 0, 0, 0, 0,
                0, bright, 0, 0, 0,
                0, 0, bright, 0, 0,
                0, 0, 0, 1, 0,
              ]),
              child: SizedBox(
                width: cardSize,
                height: cardSize,
                child: Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      decoration: BoxDecoration(
                        color: card.color,
                        borderRadius: BorderRadius.circular(21),
                        boxShadow: [
                          BoxShadow(
                            color: Colors.black.withValues(alpha: 0.45),
                            blurRadius: shadowBlur,
                            offset: Offset(0, shadowY),
                          ),
                        ],
                      ),
                      child: Stack(
                        children: [
                          Positioned.fill(
                            child: Container(
                              margin: const EdgeInsets.all(7.5),
                              decoration: BoxDecoration(
                                borderRadius: BorderRadius.circular(14.5),
                                gradient: LinearGradient(
                                  begin: Alignment.topLeft,
                                  end: Alignment.bottomRight,
                                  colors: [
                                    Colors.white.withValues(alpha: 0.35),
                                    Colors.black.withValues(alpha: 0.05),
                                  ],
                                ),
                                border: Border.all(
                                  color: Colors.white.withValues(alpha: 0.45),
                                  width: 1,
                                ),
                              ),
                            ),
                          ),
                          Center(
                            child: Opacity(
                              opacity: labelOp.clamp(0.0, 1.0),
                              child: Text(
                                card.name,
                                style: TextStyle(
                                  fontWeight: FontWeight.w800,
                                  fontSize: 13,
                                  letterSpacing: 0.3,
                                  color: const Color(0xFF6E6C7D).withValues(alpha: 0.65),
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    Positioned(
                      left: 29,
                      bottom: -3,
                      child: Opacity(
                        opacity: tabOp.clamp(0.0, 1.0),
                        child: Container(
                          width: 20,
                          height: 3.5,
                          decoration: BoxDecoration(
                            color: Colors.white.withValues(alpha: 0.7),
                            borderRadius: const BorderRadius.vertical(bottom: Radius.circular(3)),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ),
        ),
      ));
    }

    rendered.sort((a, b) => a.zi.compareTo(b.zi));

    return Listener(
      onPointerDown: (e) {
        _stkPointerDown = true;
        _stkStartX = _stkLastX = e.position.dx;
        _stkStartPos = _stkPos;
        _stkMoved = false;
        _stkFlick = 0;
        _stkLastT = _nowMs;
        _stkPressT = 1;
      },
      onPointerMove: (e) {
        if (!_stkPointerDown) return;
        final dx = e.position.dx - _stkStartX;
        if (!_stkMoved && dx.abs() > 8) {
          _stkMoved = true;
          _stkDragging = true;
          _stkPressT = 0;
        }
        if (_stkMoved) {
          _stkPos = _stkStartPos - dx / 110.0;
          final dtMs = math.max(1.0, _nowMs - _stkLastT);
          _stkFlick = (_stkLastX - e.position.dx) / dtMs;
          _stkLastX = e.position.dx;
          _stkLastT = _nowMs;
        }
      },
      onPointerUp: (_) {
        if (!_stkPointerDown) return;
        _stkPointerDown = false;
        _stkPressT = 0;
        if (_stkMoved) {
          _stkDragging = false;
          _stkVel = 0;
          _stkTarget = (_stkPos + _stkFlick * 1.2).roundToDouble();
          if (_stkTarget == _stkStartPos.roundToDouble() && _stkFlick.abs() < 0.15) {
            _stkTarget = _stkPos.roundToDouble();
          }
        } else {
          if (_hapticOn) HapticFeedback.lightImpact();
          _cutFromCamera();
        }
      },
      onPointerCancel: (_) {
        _stkPointerDown = false;
        _stkDragging = false;
        _stkPressT = 0;
        _stkTarget = _stkPos.roundToDouble();
      },
      child: SizedBox(
        width: cardSize + 44,
        height: cardSize + 8,
        child: Stack(
          clipBehavior: Clip.none,
          alignment: Alignment.centerLeft,
          children: rendered.map((e) => e.widget).toList(),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      body: LayoutBuilder(
        builder: (context, constraints) {
          _updateLayout(constraints.biggest);
          final popT = Curves.easeOutBack.transform(_popCtrl.value);
          final popScale = _popCtrl.isAnimating ? 0.8 + 0.2 * popT : 1.0;
          final popAngle = _popCtrl.isAnimating ? -3.0 * (1 - popT) * math.pi / 180 : 0.0;
          final popOpacity = _popCtrl.isAnimating ? _popCtrl.value.clamp(0.0, 1.0) : 1.0;
          final idleGlow = _idleCtrl.value;

          return Stack(
            fit: StackFit.expand,
            children: [
              Transform.translate(
                offset: _shakeOffset(),
                child: Transform.rotate(
                  angle: _shakeAngle(),
                  child: Stack(
                    fit: StackFit.expand,
                    children: [
                      _buildCameraFeed(blurred: true),
                      if (!_cutting)
                        ClipPath(
                          clipper: _PathClipper(_clipPath),
                          child: _buildCameraFeed(blurred: false),
                        ),
                      if (!_cutting)
                        Positioned(
                          left: _ox,
                          top: _oy,
                          width: _w,
                          height: _h,
                          child: GestureDetector(
                            onTap: _cutFromCamera,
                            child: Opacity(
                              opacity: popOpacity,
                              child: Transform.rotate(
                                angle: popAngle,
                                child: Transform.scale(
                                  scale: popScale,
                                  child: CustomPaint(
                                    painter: _StampPainter(
                                      perfPath: Path()..addRect(Rect.fromLTWH(0, 0, _w, _h)),
                                      speckles: _frameSpeckles,
                                      paper: _activeStyle.paper,
                                      ink: _ink,
                                      accent: _activeStyle.accent,
                                      subtitle: _activeStyle.name,
                                      textureId: _activeStyle.defaultTextureId,
                                      val: _val,
                                      m: _m,
                                      bd: _bd,
                                      pw: _pw,
                                      ph: _ph,
                                      idleGlow: idleGlow,
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ),
                        ),
                      IgnorePointer(
                        child: CustomPaint(
                          painter: _FxPainter(
                            ox: _ox,
                            oy: _oy,
                            w: _w,
                            h: _h,
                            localPerfPath: _localPerfPath,
                            nowMs: _nowMs,
                            particles: _particles,
                            punchHead: _job?.head,
                          ),
                          size: Size.infinite,
                        ),
                      ),
                    ],
                  ),
                ),
              ),

              ..._bodies.map((b) {
                return Positioned(
                  left: b.x - _w / 2,
                  top: b.y - _h / 2,
                  width: _w,
                  height: _h,
                  child: GestureDetector(
                    onTap: () {
                      if (b.mode == 'gallery') _openStampDescription(b);
                    },
                    child: Opacity(
                      opacity: b.opacity.clamp(0.0, 1.0),
                      child: Transform.rotate(
                        angle: b.a,
                        child: Transform.scale(
                          scale: b.sc,
                          child: CustomPaint(
                            painter: _StampPainter(
                              perfPath: b.perfPath,
                              speckles: b.speckles,
                              paper: _activeStyle.paper,
                              ink: b.ink,
                              accent: _activeStyle.accent,
                              subtitle: _activeStyle.name,
                              textureId: _activeStyle.defaultTextureId,
                              val: b.val,
                              m: _m,
                              bd: _bd,
                              pw: _pw,
                              ph: _ph,
                              photo: b.photo,
                              createdAt: b.createdAt,
                              screenSize: b.fromCamera ? Size(_sw, _sh) : null,
                              windowRect: b.fromCamera ? Rect.fromLTWH(_ox + _m, _oy + _m, _pw, _ph) : null,
                              mirrorPhoto: b.fromCamera && _frontCam,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),

              if (_flashCtrl.isAnimating)
                IgnorePointer(
                  child: Container(
                    color: const Color(0xFFFFF8E8).withValues(
                      alpha: 0.85 * (1 - _flashCtrl.value),
                    ),
                  ),
                ),

              if (_noteText != null)
                Positioned(
                  top: MediaQuery.of(context).padding.top + 100,
                  left: 24,
                  right: 24,
                  child: Center(
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
                      decoration: BoxDecoration(
                        color: const Color(0xBF14100C),
                        borderRadius: BorderRadius.circular(20),
                      ),
                      child: Text(
                        _noteText!,
                        style: const TextStyle(color: _inkColor, fontSize: 13),
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                      ),
                    ),
                  ),
                ),

              // Active Quest & Streak pill (non-obstructive translucent strip)
              Positioned(
                top: MediaQuery.of(context).padding.top + 58,
                left: 16,
                right: 16,
                child: ValueListenableBuilder<CollectorProgress>(
                  valueListenable: ProgressionService.instance.progress,
                  builder: (context, prog, _) {
                    final q = prog.primaryQuest;
                    final label = q == null
                        ? 'Mint a stamp to earn points'
                        : (q.completed
                              ? 'Daily goal complete · Keep collecting!'
                              : 'Quest: ${q.title} (+${q.points} pts)');
                    return Center(
                      child: IgnorePointer(
                        child: Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 12,
                            vertical: 6,
                          ),
                          decoration: BoxDecoration(
                            color: const Color(0x9914100C),
                            borderRadius: BorderRadius.circular(20),
                            border: Border.all(
                              color: Colors.white.withValues(alpha: 0.18),
                            ),
                          ),
                          child: Row(
                            mainAxisSize: MainAxisSize.min,
                            children: [
                              if (prog.currentStreak > 0) ...[
                                Text(
                                  '${prog.currentStreak}d',
                                  style: const TextStyle(
                                    fontFamily: 'monospace',
                                    color: _accColor,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                Container(
                                  width: 1,
                                  height: 11,
                                  margin: const EdgeInsets.symmetric(
                                    horizontal: 8,
                                  ),
                                  color: Colors.white24,
                                ),
                              ],
                              Flexible(
                                child: Text(
                                  label,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: _inkColor,
                                    fontSize: 11.5,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                              ),
                            ],
                          ),
                        ),
                      ),
                    );
                  },
                ),
              ),

              // Header
              Positioned(
                top: MediaQuery.of(context).padding.top + 12,
                left: 16,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    Row(
                      children: [
                        if (context.canPop()) ...[
                          _HeaderBtn(
                            icon: Icons.arrow_back,
                            onTap: () => context.pop(),
                          ),
                          const SizedBox(width: 10),
                        ],
                        const Text(
                          'Stamp Cam',
                          style: TextStyle(
                            color: _inkColor,
                            fontSize: 20,
                            fontFamily: 'serif',
                            fontStyle: FontStyle.italic,
                            fontWeight: FontWeight.w700,
                            letterSpacing: 0.4,
                          ),
                        ),
                      ],
                    ),
                    Row(
                      children: [
                        _HeaderBtn(
                          icon: Icons.flip_camera_ios_outlined,
                          onTap: () {
                            _frontCam = !_frontCam;
                            _startCam();
                          },
                        ),
                        const SizedBox(width: 8),
                        _HeaderBtn(
                          icon: Icons.settings_outlined,
                          onTap: _openModelSheet,
                        ),
                      ],
                    ),
                  ],
                ),
              ),

              // Footer with Swap Stack capture button + gallery button
              Positioned(
                left: 0,
                right: 0,
                bottom: MediaQuery.of(context).padding.bottom + 16,
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    SizedBox(
                      width: double.infinity,
                      height: 112,
                      child: Stack(
                        alignment: Alignment.center,
                        clipBehavior: Clip.none,
                        children: [
                          _buildSwapStack(),
                          Positioned(
                            right: 24,
                            child: GestureDetector(
                              onTap: _pickPhoto,
                              child: Container(
                                width: 56,
                                height: 56,
                                decoration: BoxDecoration(
                                  color: const Color(0x8C14100C),
                                  shape: BoxShape.circle,
                                  border: Border.all(
                                    color: Colors.white.withValues(alpha: 0.22),
                                  ),
                                ),
                                child: const Icon(
                                  Icons.photo_library_outlined,
                                  color: _inkColor,
                                  size: 24,
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                    const SizedBox(height: 10),
                    Text(
                      'Tap stack to capture. Swipe stack to change ink.',
                      style: TextStyle(
                        color: _inkColor.withValues(alpha: 0.7),
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ],
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}

class _HeaderBtn extends StatelessWidget {
  final IconData icon;
  final VoidCallback onTap;

  const _HeaderBtn({required this.icon, required this.onTap});

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: onTap,
      child: Container(
        width: 38,
        height: 38,
        alignment: Alignment.center,
        decoration: BoxDecoration(
          color: const Color(0x8C14100C),
          shape: BoxShape.circle,
          border: Border.all(color: Colors.white.withValues(alpha: 0.22)),
        ),
        child: Icon(icon, color: _inkColor, size: 19),
      ),
    );
  }
}

class _PathClipper extends CustomClipper<Path> {
  final Path path;
  _PathClipper(this.path);

  @override
  Path getClip(Size size) => path;

  @override
  bool shouldReclip(covariant _PathClipper oldClipper) => oldClipper.path != path;
}

class _StampPainter extends CustomPainter {
  final Path perfPath;
  final List<Offset> speckles;
  final Color paper;
  final Color ink;
  final Color accent;
  final String subtitle;
  final String textureId;
  final int val;
  final double m, bd, pw, ph;
  final ui.Image? photo;
  final DateTime? createdAt;
  final double idleGlow;
  final Size? screenSize;
  final Rect? windowRect;
  final bool mirrorPhoto;

  _StampPainter({
    required this.perfPath,
    required this.speckles,
    this.paper = _paperColor,
    required this.ink,
    this.accent = _accColor,
    this.subtitle = 'CREAM CLASSIC',
    this.textureId = 'fine_grain',
    required this.val,
    required this.m,
    required this.bd,
    required this.pw,
    required this.ph,
    this.photo,
    this.createdAt,
    this.idleGlow = 0,
    this.screenSize,
    this.windowRect,
    this.mirrorPhoto = false,
  });

  @override
  void paint(Canvas canvas, Size size) {
    final w = size.width;
    final h = size.height;
    final photoRRect = RRect.fromRectAndRadius(
      Rect.fromLTWH(m, m, pw, ph),
      Radius.zero,
    );

    canvas.drawShadow(perfPath, Colors.black.withValues(alpha: 0.7), 10, false);
    if (photo == null && idleGlow > 0) {
      canvas.drawPath(
        perfPath,
        Paint()
          ..color = accent.withValues(alpha: 0.45 * idleGlow)
          ..maskFilter = const MaskFilter.blur(BlurStyle.outer, 14),
      );
    }

    // Stamp paper background (cutout for live viewfinder when photo == null)
    canvas.save();
    canvas.clipPath(perfPath);
    if (photo == null) {
      final frameOnly = Path.combine(
        PathOperation.difference,
        Path()..addRect(Rect.fromLTWH(0, 0, w, h)),
        Path()..addRRect(photoRRect),
      );
      canvas.clipPath(frameOnly);
    }
    canvas.drawRect(Rect.fromLTWH(0, 0, w, h), Paint()..color = paper);

    // Live texture overlay on stamp paper
    switch (textureId) {
      case 'halftone_dots':
        final p = Paint()..color = Colors.black.withValues(alpha: 0.14);
        for (double y = 4; y < h; y += 7) {
          for (double x = 4; x < w; x += 7) {
            canvas.drawCircle(Offset(x, y), 1.0, p);
          }
        }
        break;
      case 'crosshatch':
        final p = Paint()
          ..color = Colors.black.withValues(alpha: 0.08)
          ..strokeWidth = 0.8;
        for (double d = -h; d < w + h; d += 8) {
          canvas.drawLine(Offset(d, 0), Offset(d + h, h), p);
          canvas.drawLine(Offset(d, h), Offset(d + h, 0), p);
        }
        break;
      case 'vignette_burn':
        canvas.drawRect(
          Rect.fromLTWH(0, 0, w, h),
          Paint()
            ..shader = RadialGradient(
              radius: 0.85,
              colors: [
                Colors.transparent,
                const Color(0xFF46280A).withValues(alpha: 0.35),
              ],
              stops: const [0.45, 1.0],
            ).createShader(Rect.fromLTWH(0, 0, w, h)),
        );
        break;
      default:
        final spPaint = Paint()..color = const Color(0xFF6E5028).withValues(alpha: 0.08);
        for (final s in speckles) {
          canvas.drawRect(Rect.fromLTWH(s.dx, s.dy, 1.3, 1.3), spPaint);
        }
        break;
    }
    canvas.restore();

    if (photo != null) {
      final dst = Rect.fromLTWH(m, m, pw, ph);
      canvas.save();
      canvas.clipRRect(photoRRect);
      if (mirrorPhoto) {
        canvas.translate(dst.left + dst.right, 0);
        canvas.scale(-1, 1);
      }
      final iw = photo!.width.toDouble();
      final ih = photo!.height.toDouble();
      final Rect src;
      if (screenSize != null && windowRect != null) {
        final s = math.max(screenSize!.width / iw, screenSize!.height / ih);
        final ofx = (screenSize!.width - iw * s) / 2;
        final ofy = (screenSize!.height - ih * s) / 2;
        src = Rect.fromLTWH(
          (windowRect!.left - ofx) / s,
          (windowRect!.top - ofy) / s,
          windowRect!.width / s,
          windowRect!.height / s,
        );
      } else {
        final scale = math.max(pw / iw, ph / ih);
        final sw = pw / scale;
        final sh = ph / scale;
        src = Rect.fromLTWH((iw - sw) / 2, (ih - sh) / 2, sw, sh);
      }
      canvas.drawImageRect(photo!, src, dst, Paint());
      canvas.drawRect(
        dst,
        Paint()
          ..color = accent.withValues(alpha: 0.14)
          ..blendMode = BlendMode.multiply,
      );
      canvas.restore();
    }

    // Textured Stamp Maker typography
    final yearStr = '${(createdAt ?? DateTime.now()).year}';
    _drawText(
      canvas,
      'STAMP CAM',
      Offset(m, m + ph + bd * 0.14),
      TextStyle(color: ink, fontSize: w * 0.080, fontWeight: FontWeight.w900, letterSpacing: -0.3, height: 1.0),
    );
    _drawText(
      canvas,
      subtitle.toUpperCase(),
      Offset(m, m + ph + bd * 0.45),
      TextStyle(color: ink.withValues(alpha: 0.8), fontSize: w * 0.036, letterSpacing: 0.4, fontWeight: FontWeight.w600),
    );
    _drawText(
      canvas,
      yearStr,
      Offset(m, m + ph + bd * 0.65),
      TextStyle(color: ink, fontSize: w * 0.066, fontWeight: FontWeight.w900, height: 1.0),
    );
    _drawText(
      canvas,
      'POSTAGE $val',
      Offset(m + w * 0.22, m + ph + bd * 0.69),
      TextStyle(color: ink.withValues(alpha: 0.82), fontSize: w * 0.042, fontWeight: FontWeight.w600, height: 1.0),
    );

    // Overlapping accent + ink dots
    final dotR = w * 0.024;
    final dotY = m + ph + bd * 0.75;
    canvas.drawCircle(Offset(w - m - dotR * 2.4, dotY), dotR, Paint()..color = accent);
    canvas.drawCircle(Offset(w - m - dotR, dotY), dotR, Paint()..color = ink.withValues(alpha: 0.55));

    if (photo != null) {
      final d = createdAt ?? DateTime.now();
      const months = ['JAN', 'FEB', 'MAR', 'APR', 'MAY', 'JUN', 'JUL', 'AUG', 'SEP', 'OCT', 'NOV', 'DEC'];
      final label = '${d.day} ${months[d.month - 1]}';
      canvas.save();
      canvas.translate(w * 0.7, h * 0.9);
      canvas.rotate(-0.35);
      final pmStroke = Paint()
        ..color = const Color(0x8C231C16)
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.6;
      canvas.drawCircle(Offset.zero, w * 0.1, pmStroke);
      _drawCentered(canvas, label, const Offset(0, -5), TextStyle(color: const Color(0x99231C16), fontSize: w * 0.032, fontFamily: 'monospace', fontWeight: FontWeight.w700));
      _drawCentered(canvas, '${d.year}', Offset(0, w * 0.036 - 4), TextStyle(color: const Color(0x99231C16), fontSize: w * 0.032, fontFamily: 'monospace', fontWeight: FontWeight.w700));
      for (int i = -1; i <= 1; i++) {
        final wave = Path();
        for (double x = -w * 0.38; x < -w * 0.1; x += 3) {
          final y = i * 5 + math.sin(x * 0.35) * 2.2;
          if (x == -w * 0.38) { wave.moveTo(x, y); } else { wave.lineTo(x, y); }
        }
        canvas.drawPath(wave, pmStroke);
      }
      canvas.restore();
    }
  }

  void _drawText(Canvas canvas, String text, Offset pos, TextStyle style) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, pos);
  }

  void _drawCentered(Canvas canvas, String text, Offset pos, TextStyle style) {
    final tp = TextPainter(text: TextSpan(text: text, style: style), textDirection: TextDirection.ltr)..layout();
    tp.paint(canvas, Offset(pos.dx - tp.width / 2, pos.dy - tp.height / 2));
  }

  @override
  bool shouldRepaint(covariant _StampPainter oldDelegate) => true;
}

class _FxPainter extends CustomPainter {
  final double ox, oy, w, h, nowMs;
  final Path localPerfPath;
  final List<_Particle> particles;
  final _Hole? punchHead;

  _FxPainter({
    required this.ox,
    required this.oy,
    required this.w,
    required this.h,
    required this.localPerfPath,
    required this.nowMs,
    required this.particles,
    this.punchHead,
  });

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.translate(ox, oy);
    final dashPaint = Paint()
      ..color = const Color(0x80FFECC8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.2;
    _drawDashedPath(canvas, localPerfPath, dashPaint, 6, 6, -nowMs / 40);
    canvas.restore();

    final cornerPaint = Paint()
      ..color = const Color(0xCCFFECC8)
      ..style = PaintingStyle.stroke
      ..strokeWidth = 2;
    for (final (cx, cy, sx, sy) in [
      (ox, oy, 1.0, 1.0),
      (ox + w, oy, -1.0, 1.0),
      (ox + w, oy + h, -1.0, -1.0),
      (ox, oy + h, 1.0, -1.0),
    ]) {
      final p = Path()
        ..moveTo(cx - sx * 14, cy - sy * 14 + sy * 16)
        ..lineTo(cx - sx * 14, cy - sy * 14)
        ..lineTo(cx - sx * 14 + sx * 16, cy - sy * 14);
      canvas.drawPath(p, cornerPaint);
    }

    for (final p in particles) {
      final u = (p.life / p.maxLife).clamp(0.0, 1.0);
      if (p.kind == _ParticleKind.chad) {
        canvas.save();
        canvas.translate(p.x, p.y);
        canvas.rotate(p.r);
        final a = math.min(1.0, u * 3);
        canvas.drawCircle(Offset.zero, p.s, Paint()..color = _paperColor.withValues(alpha: a));
        canvas.drawCircle(
          Offset.zero,
          p.s,
          Paint()
            ..color = Colors.black.withValues(alpha: 0.25 * a)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1,
        );
        canvas.restore();
      } else if (p.kind == _ParticleKind.spark) {
        canvas.drawLine(
          Offset(p.x, p.y),
          Offset(p.x - p.vx * 0.03, p.y - p.vy * 0.03),
          Paint()
            ..color = Color.fromRGBO(255, 190, 90, u)
            ..strokeWidth = 1.6
            ..blendMode = BlendMode.plus,
        );
      } else if (p.kind == _ParticleKind.dust) {
        canvas.drawCircle(
          Offset(p.x, p.y),
          p.s * (1 + (1 - u) * 2),
          Paint()..color = const Color(0xFFD8C9B0).withValues(alpha: u * 0.35),
        );
      } else {
        canvas.drawCircle(
          Offset(p.x, p.y),
          p.s + (1 - u) * p.vx,
          Paint()
            ..color = Color.fromRGBO(255, 200, 120, u)
            ..style = PaintingStyle.stroke
            ..strokeWidth = 4 * u,
        );
      }
    }

    if (punchHead != null) {
      final center = Offset(punchHead!.x, punchHead!.y);
      canvas.drawCircle(
        center,
        28,
        Paint()
          ..blendMode = BlendMode.plus
          ..shader = ui.Gradient.radial(
            center,
            28,
            [
              const Color(0xFFFFF0C8),
              const Color(0xB3FFAA3C),
              const Color(0x00FF7814),
            ],
            [0.0, 0.3, 1.0],
          ),
      );
    }
  }

  void _drawDashedPath(Canvas canvas, Path path, Paint paint, double dash, double gap, double offset) {
    for (final metric in path.computeMetrics()) {
      final len = metric.length;
      double d = offset % (dash + gap);
      if (d < 0) d += dash + gap;
      while (d < len) {
        final end = math.min(d + dash, len);
        canvas.drawPath(metric.extractPath(d, end), paint);
        d += dash + gap;
      }
    }
  }

  @override
  bool shouldRepaint(covariant _FxPainter oldDelegate) => true;
}

class _PlasmaPainter extends CustomPainter {
  final double nowMs;
  _PlasmaPainter(this.nowMs);

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(
      Rect.fromLTWH(0, 0, size.width, size.height),
      Paint()..color = const Color(0xFF1B1410),
    );
  }

  @override
  bool shouldRepaint(covariant _PlasmaPainter oldDelegate) => true;
}
