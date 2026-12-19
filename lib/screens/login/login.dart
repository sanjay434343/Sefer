import 'dart:async';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:permission_handler/permission_handler.dart';
import 'package:shared_preferences/shared_preferences.dart';

import '../../services/cloud_stamp_service.dart';
import '../../widget/textured_stamp/textured_stamp.dart';

const _paper = Color(0xFFF7F6F2);
const _cell = Color(0xFFFFFFFF);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);
const _side = BorderSide(color: _line);

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _email = TextEditingController();
  final _password = TextEditingController();
  bool _isSignUp = false;
  bool _loading = false;
  bool _obscure = true;
  String? _message;
  bool _isError = true;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    super.dispose();
  }

  void _show(String text, {bool error = true}) => setState(() {
    _message = text;
    _isError = error;
  });

  void _setMode(bool signUp) {
    if (_loading || signUp == _isSignUp) return;
    HapticFeedback.selectionClick();
    setState(() {
      _isSignUp = signUp;
      _message = null;
    });
  }

  Future<void> _submit() async {
    if (_loading) return; // keyboard "done" can fire while a request is running
    final email = _email.text.trim();
    final password = _password.text;

    if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(email)) {
      return _show('Enter a valid email address.');
    }
    if (password.isEmpty || (_isSignUp && password.length < 6)) {
      return _show(
        _isSignUp
            ? 'Password needs at least 6 characters.'
            : 'Enter your password.',
      );
    }

    FocusScope.of(context).unfocus();
    setState(() {
      _loading = true;
      _message = null;
    });

    try {
      if (_isSignUp) {
        final res = await CloudStampService.instance.signUp(
          email: email,
          password: password,
        );
        if (!mounted) return;
        if (res.session == null) {
          _isSignUp = false;
          _show('Check your email to confirm, then sign in.', error: false);
          return;
        }
      } else {
        await CloudStampService.instance.signIn(
          email: email,
          password: password,
        );
      }
      if (!mounted) return;
      TextInput.finishAutofillContext();
      final cam = await Permission.camera.isGranted;
      final photos =
          await Permission.photos.isGranted ||
          await Permission.storage.isGranted;
      final loc = await Permission.locationWhenInUse.isGranted;
      final allGranted = cam && photos && loc;
      if (!mounted) return;
      if (allGranted) {
        final prefs = await SharedPreferences.getInstance();
        final done = prefs.getBool('onboarding_done') ?? false;
        if (!mounted) return;
        context.go(done ? '/home' : '/user-info');
      } else {
        context.go('/permission');
      }
    } catch (e) {
      if (mounted) _show(_friendly(e));
    } finally {
      if (mounted) setState(() => _loading = false);
    }
  }

  String _friendly(Object e) {
    final s = e.toString().toLowerCase();
    if (s.contains('invalid login')) return 'Wrong email or password.';
    if (s.contains('already registered')) {
      return 'This email already has an account. Sign in instead.';
    }
    if (s.contains('not confirmed')) return 'Confirm your email first.';
    if (s.contains('socket') || s.contains('host lookup')) {
      return 'No connection. Check your internet.';
    }
    debugPrint('Auth error: $e');
    return 'Something went wrong. Try again.';
  }

  @override
  Widget build(BuildContext context) {
    return Theme(
      data: Theme.of(context).copyWith(
        textSelectionTheme: TextSelectionThemeData(
          cursorColor: _ink,
          selectionColor: _ink.withValues(alpha: 0.15),
          selectionHandleColor: _ink,
        ),
      ),
      child: Scaffold(
        backgroundColor: _paper,
        body: SafeArea(
          child: CustomScrollView(
            // Anchored at the bottom, so the button stays above the keyboard
            reverse: true,
            slivers: [
              SliverFillRemaining(
                hasScrollBody: false,
                child: Center(
                  child: ConstrainedBox(
                    constraints: const BoxConstraints(maxWidth: 420),
                    child: AutofillGroup(child: _form()),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _form() {
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        // Masthead
        _box(
          height: 44,
          child: Row(
            mainAxisAlignment: MainAxisAlignment.spaceBetween,
            children: [
              _label('STAMP'),
              _label(_isSignUp ? 'NEW MEMBER' : 'MEMBER ENTRY'),
            ],
          ),
        ),
        // Empty space on top pushes every control into thumb reach
        const Expanded(
          child: Center(
            child: _FloatingLogo3D(),
          ),
        ),
        // Hero: two cells, same rhythm as the home grid
        Container(
          height: 177,
          decoration: const BoxDecoration(border: Border(top: _side)),
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(
                child: _box(
                  right: true,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    mainAxisAlignment: MainAxisAlignment.spaceBetween,
                    children: [
                      _label(_isSignUp ? 'Sign up' : 'Sign in'),
                      Flexible(
                        child: FittedBox(
                          fit: BoxFit.scaleDown,
                          alignment: Alignment.bottomLeft,
                          child: Text(
                            _isSignUp ? 'Create\naccount' : 'Welcome\nback',
                            style: const TextStyle(
                              fontFamily: 'serif',
                              fontStyle: FontStyle.italic,
                              fontSize: 32,
                              height: 1.1,
                              color: _ink,
                            ),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),
              ),
              Expanded(
                child: _box(child: const Center(child: _FlipStamp())),
              ),
            ],
          ),
        ),
        // Mode switch
        SizedBox(
          height: 48,
          child: Row(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Expanded(child: _tab('Sign In', false)),
              Expanded(child: _tab('Sign Up', true)),
            ],
          ),
        ),
        _field(
          label: 'Email',
          controller: _email,
          hint: 'you@example.com',
          keyboard: TextInputType.emailAddress,
          autofill: AutofillHints.email,
          action: TextInputAction.next,
        ),
        _field(
          label: 'Password',
          controller: _password,
          hint: _isSignUp ? '6+ characters' : 'Your password',
          obscure: _obscure,
          autofill: _isSignUp
              ? AutofillHints.newPassword
              : AutofillHints.password,
          action: TextInputAction.done,
          onSubmitted: (_) => _submit(),
          trailing: TextButton(
            style: TextButton.styleFrom(foregroundColor: _ink),
            onPressed: () => setState(() => _obscure = !_obscure),
            child: Text(_obscure ? 'Show' : 'Hide'),
          ),
        ),
        if (_message != null)
          _box(
            child: Semantics(
              liveRegion: true,
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Icon(
                    _isError ? Icons.error_outline : Icons.mail_outline,
                    size: 16,
                    color: _ink,
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Text(
                      _message!,
                      style: const TextStyle(fontSize: 12, color: _ink),
                    ),
                  ),
                ],
              ),
            ),
          ),
        // Primary action
        Material(
          color: _ink,
          child: InkWell(
            onTap: _loading ? null : _submit,
            splashColor: _cell.withValues(alpha: 0.12),
            child: SizedBox(
              height: 56,
              child: Center(
                child: _loading
                    ? const SizedBox.square(
                        dimension: 18,
                        child: CircularProgressIndicator(
                          strokeWidth: 2,
                          color: _cell,
                        ),
                      )
                    : Text(
                        _isSignUp ? 'Create Account' : 'Sign In',
                        style: const TextStyle(
                          color: _cell,
                          fontWeight: FontWeight.w600,
                          letterSpacing: 0.4,
                        ),
                      ),
              ),
            ),
          ),
        ),
      ],
    );
  }

  Widget _box({
    required Widget child,
    double? height,
    bool right = false,
    bool transparent = false,
    Color color = _paper,
  }) {
    return Container(
      height: height,
      padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
      decoration: BoxDecoration(
        color: transparent ? null : color,
        border: Border(right: right ? _side : BorderSide.none, bottom: _side),
      ),
      child: child,
    );
  }

  Widget _label(String text) => Text(
    text,
    style: TextStyle(fontSize: 11, color: _ink.withValues(alpha: 0.55)),
  );

  Widget _tab(String text, bool signUp) {
    final selected = _isSignUp == signUp;
    return Semantics(
      button: true,
      selected: selected,
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _setMode(signUp),
        child: AnimatedContainer(
          duration: const Duration(milliseconds: 180),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: selected ? _cell : _paper,
            border: Border(
              right: signUp ? BorderSide.none : _side,
              bottom: selected
                  ? const BorderSide(color: _ink, width: 1.5)
                  : _side,
            ),
          ),
          child: Text(
            text,
            style: TextStyle(
              fontSize: 13.5,
              fontWeight: selected ? FontWeight.w600 : FontWeight.w500,
              color: _ink.withValues(alpha: selected ? 1 : 0.55),
            ),
          ),
        ),
      ),
    );
  }

  Widget _field({
    required String label,
    required TextEditingController controller,
    required String hint,
    required String autofill,
    required TextInputAction action,
    TextInputType? keyboard,
    bool obscure = false,
    ValueChanged<String>? onSubmitted,
    Widget? trailing,
  }) {
    return Focus(
      canRequestFocus: false,
      skipTraversal: true,
      child: Builder(
        builder: (context) => _box(
          color: Focus.of(context).hasFocus ? _cell : _paper,
          child: Row(
            children: [
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    _label(label),
                    TextField(
                      controller: controller,
                      enabled: !_loading,
                      obscureText: obscure,
                      keyboardType: keyboard,
                      textInputAction: action,
                      onSubmitted: onSubmitted,
                      autofillHints: [autofill],
                      autocorrect: false,
                      enableSuggestions: false,
                      style: const TextStyle(fontSize: 15, color: _ink),
                      decoration: InputDecoration(
                        isDense: true,
                        filled: false,
                        border: InputBorder.none,
                        enabledBorder: InputBorder.none,
                        focusedBorder: InputBorder.none,
                        disabledBorder: InputBorder.none,
                        contentPadding: const EdgeInsets.only(
                          top: 8,
                          bottom: 4,
                        ),
                        hintText: hint,
                        hintStyle: TextStyle(
                          color: _ink.withValues(alpha: 0.3),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              ?trailing,
            ],
          ),
        ),
      ),
    );
  }
}

/// Flips in 3D every few seconds and lands on a new black-and-white photo.
class _FlipStamp extends StatefulWidget {
  const _FlipStamp();

  @override
  State<_FlipStamp> createState() => _FlipStampState();
}

class _FlipStampState extends State<_FlipStamp>
    with SingleTickerProviderStateMixin {
  static const _pause = Duration(milliseconds: 2200);

  final _random = math.Random();
  late final AnimationController _flip = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 900),
  );
  static const _assets = [
    'assets/images/mock/athens.jpg',
    'assets/images/mock/bali.jpg',
    'assets/images/mock/cairo.jpg',
    'assets/images/mock/dubai.jpg',
    'assets/images/mock/havana.jpg',
    'assets/images/mock/istanbul.jpg',
    'assets/images/mock/kyoto.jpg',
    'assets/images/mock/lisbon.jpg',
    'assets/images/mock/london.jpg',
    'assets/images/mock/marrakech.jpg',
    'assets/images/mock/oslo.jpg',
    'assets/images/mock/paris.jpg',
    'assets/images/mock/prague.jpg',
    'assets/images/mock/reykjavik.jpg',
    'assets/images/mock/rome.jpg',
    'assets/images/mock/seoul.jpg',
    'assets/images/mock/sydney.jpg',
    'assets/images/mock/tokyo.jpg',
    'assets/images/mock/vienna.jpg',
    'assets/images/mock/zurich.jpg',
  ];

  late int _current = _random.nextInt(_assets.length);
  late int _next = _current;
  Timer? _timer;
  bool _busy = false;

  @override
  void initState() {
    super.initState();
    _flip.addListener(() {
      // Swap while the stamp is edge-on, so the change is not seen
      if (_flip.value >= 0.5 && _current != _next) {
        setState(() => _current = _next);
      }
    });
    _timer = Timer(_pause, _advance);
  }

  String _photoUrl(int index) => _assets[index % _assets.length];

  ImageProvider _photo(int index) => AssetImage(_photoUrl(index));

  Future<void> _advance() async {
    if (_busy || !mounted) return;
    _busy = true;
    _timer?.cancel();

    final seed = (_current + 1 + _random.nextInt(_assets.length - 1)) % _assets.length;
    var loaded = true;
    await precacheImage(
      _photo(seed),
      context,
      onError: (_, _) => loaded = false,
    );
    if (!mounted) return;

    // Offline or failed: keep the current photo and retry later
    if (loaded) {
      _next = seed;
      if (MediaQuery.of(context).disableAnimations) {
        setState(() => _current = seed);
      } else {
        await _flip.forward(from: 0).orCancel.catchError((_) {});
      }
    }
    if (!mounted) return;
    _busy = false;
    _timer = Timer(_pause, _advance);
  }

  @override
  void dispose() {
    _timer?.cancel();
    _flip.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      onTap: _advance,
      child: AnimatedBuilder(
        animation: _flip,
        builder: (context, child) {
          final t = Curves.easeInOutCubic.transform(_flip.value);
          final lift = math.sin(t * math.pi);
          // Second half comes in from the other side, so it is never mirrored
          final turn = (t < 0.5 ? t : t - 1) * math.pi;
          final blurX = lift * 5.5;
          return Transform(
            alignment: Alignment.center,
            transform: Matrix4.identity()
              ..setEntry(3, 2, 0.002) // perspective
              ..rotateX(-0.18 * lift)
              ..rotateY(turn),
            child: ImageFiltered(
              imageFilter: ui.ImageFilter.blur(
                sigmaX: blurX,
                sigmaY: lift * 0.8,
              ),
              child: child,
            ),
          );
        },
        child: TexturedStamp(
          width: 110,
          height: 134,
          imagePath: _photoUrl(_current),
          title: 'SEFER',
          subtitle: 'PASSPORT',
          year: '2026',
          secondary: 'POSTAGE',
        ),
      ),
    );
  }
}

class _FloatingLogo3D extends StatefulWidget {
  const _FloatingLogo3D();

  @override
  State<_FloatingLogo3D> createState() => _FloatingLogo3DState();
}

class _FloatingLogo3DState extends State<_FloatingLogo3D>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2200),
  )..repeat(reverse: true);

  late final Animation<double> _scale = Tween<double>(
    begin: 0.94,
    end: 1.04,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  late final Animation<double> _opacity = Tween<double>(
    begin: 0.78,
    end: 1.0,
  ).animate(CurvedAnimation(parent: _controller, curve: Curves.easeInOut));

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: ScaleTransition(
        scale: _scale,
        child: Image.asset(
          'assets/images/logo/logo.png',
          height: 175,
          fit: BoxFit.contain,
        ),
      ),
    );
  }
}
