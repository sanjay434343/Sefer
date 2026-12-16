import 'package:flutter/material.dart';

class StampReveal extends StatefulWidget {
  final int index;
  final Widget child;
  final int extraDelayMs;
  final double beginScale;
  final Curve curve;

  const StampReveal({
    super.key,
    required this.index,
    required this.child,
    this.extraDelayMs = 0,
    this.beginScale = 0.96,
    this.curve = Curves.easeOutCubic,
  });

  @override
  State<StampReveal> createState() => _StampRevealState();
}

class _StampRevealState extends State<StampReveal>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _opacity;
  late final Animation<Offset> _slide;
  late final Animation<double> _scale;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 340),
    );
    final curved = CurvedAnimation(parent: _ctrl, curve: widget.curve);
    _opacity = Tween<double>(begin: 0.0, end: 1.0).animate(curved);
    _slide = Tween<Offset>(
      begin: const Offset(0, 0.05),
      end: Offset.zero,
    ).animate(curved);
    _scale = Tween<double>(begin: widget.beginScale, end: 1.0).animate(curved);

    final delayMs = (widget.index % 10) * 40 + widget.extraDelayMs;
    Future.delayed(Duration(milliseconds: delayMs), () {
      if (mounted) _ctrl.forward();
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _opacity,
      child: SlideTransition(
        position: _slide,
        child: ScaleTransition(
          scale: _scale,
          child: widget.child,
        ),
      ),
    );
  }
}
