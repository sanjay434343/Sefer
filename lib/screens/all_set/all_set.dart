import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../db/stamp_db.dart';
import '../../widget/sefer_ui/sefer_ui.dart';

const _paper = Color(0xFFF7F6F2);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);
const _side = BorderSide(color: _line);

class AllSetScreen extends StatefulWidget {
  const AllSetScreen({super.key});

  @override
  State<AllSetScreen> createState() => _AllSetScreenState();
}

class _AllSetScreenState extends State<AllSetScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 2000),
  )..forward();

  late final Future<Map<String, String>?> _profileFuture =
      StampDb.instance.getUserProfile();

  double _lastT = 0.0;

  @override
  void initState() {
    super.initState();
    _ctrl.addListener(() {
      final t = _ctrl.value;
      for (final mark in const [0.30, 0.58, 0.86]) {
        if (_lastT < mark && t >= mark) {
          HapticFeedback.lightImpact();
        }
      }
      _lastT = t;
    });
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const rows = [
      (
        icon: Icons.verified_user_outlined,
        title: 'Sefer Ready',
        subtitle: 'Permissions & passport issued',
      ),
      (
        icon: Icons.memory_rounded,
        title: 'Model Ready',
        subtitle: 'On-device AI & recognition loaded',
      ),
      (
        icon: Icons.public_rounded,
        title: 'Map Ready',
        subtitle: 'Explore & world map connected',
      ),
    ];

    return Scaffold(
      backgroundColor: _paper,
      body: SafeArea(
        child: FutureBuilder<Map<String, String>?>(
          future: _profileFuture,
          builder: (context, snap) {
            final name = (snap.data?['name'] ?? '').trim();
            final username = (snap.data?['username'] ?? '').trim();
            final avatar = (snap.data?['avatar'] ?? '').trim();
            final displayName = name.isNotEmpty ? name : 'Traveler';
            final initial = displayName[0].toUpperCase();

            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                // Top editorial header cell
                Container(
                  padding: const EdgeInsets.fromLTRB(20, 28, 20, 24),
                  decoration: const BoxDecoration(border: Border(bottom: _side)),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        'SEFER · PASSPORT READY',
                        style: TextStyle(
                          fontSize: 11,
                          letterSpacing: 1.8,
                          fontWeight: FontWeight.w600,
                          color: _ink.withValues(alpha: 0.5),
                        ),
                      ),
                      const SizedBox(height: 10),
                      Text(
                        "You're all set,\n$displayName.",
                        style: const TextStyle(
                          fontFamily: 'serif',
                          fontStyle: FontStyle.italic,
                          fontSize: 32,
                          height: 1.15,
                          color: _ink,
                        ),
                      ),
                    ],
                  ),
                ),

                // Passport identity card cell
                Container(
                  padding: const EdgeInsets.all(20),
                  decoration: const BoxDecoration(
                    color: Colors.white,
                    border: Border(bottom: _side),
                  ),
                  child: Row(
                    children: [
                      SeferAvatar(
                        avatar: avatar,
                        initial: initial,
                        size: 52,
                        fontSize: 24,
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(
                              displayName,
                              style: const TextStyle(
                                color: _ink,
                                fontSize: 16,
                                fontWeight: FontWeight.w600,
                              ),
                            ),
                            if (username.isNotEmpty)
                              Text(
                                '@$username',
                                style: TextStyle(
                                  color: _ink.withValues(alpha: 0.55),
                                  fontSize: 13,
                                ),
                              ),
                          ],
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: _paper,
                          border: Border.all(color: _line),
                        ),
                        child: Text(
                          'ISSUED',
                          style: TextStyle(
                            fontSize: 10,
                            letterSpacing: 1.3,
                            fontWeight: FontWeight.w600,
                            color: _ink.withValues(alpha: 0.7),
                          ),
                        ),
                      ),
                    ],
                  ),
                ),

                // Animated checklist: appear one by one & tick one by one
                Expanded(
                  child: AnimatedBuilder(
                    animation: _ctrl,
                    builder: (context, _) {
                      final t = _ctrl.value;
                      return Column(
                        children: List.generate(rows.length, (i) {
                          final r = rows[i];
                          final appearStart = i * 0.22;
                          final appear = Curves.easeOutCubic.transform(
                            ((t - appearStart) / 0.22).clamp(0.0, 1.0),
                          );
                          final tickStart = appearStart + 0.16;
                          final tick = Curves.easeOutBack.transform(
                            ((t - tickStart) / 0.14).clamp(0.0, 1.0),
                          );
                          return Opacity(
                            opacity: appear,
                            child: Transform.translate(
                              offset: Offset(0, (1.0 - appear) * 14),
                              child: _ReadyRow(
                                icon: r.icon,
                                title: r.title,
                                subtitle: r.subtitle,
                                tickProgress: tick,
                              ),
                            ),
                          );
                        }),
                      );
                    },
                  ),
                ),

                // Bottom sharp CTA
                Padding(
                  padding: const EdgeInsets.all(20),
                  child: FilledButton(
                    style: FilledButton.styleFrom(
                      backgroundColor: _ink,
                      foregroundColor: Colors.white,
                      padding: const EdgeInsets.symmetric(vertical: 15),
                      shape: const RoundedRectangleBorder(
                        borderRadius: BorderRadius.zero,
                      ),
                    ),
                    onPressed: () {
                      HapticFeedback.mediumImpact();
                      context.go('/home');
                    },
                    child: const Text(
                      'Start Exploring',
                      style: TextStyle(
                        fontWeight: FontWeight.w600,
                        letterSpacing: 0.4,
                      ),
                    ),
                  ),
                ),
              ],
            );
          },
        ),
      ),
    );
  }
}

class _ReadyRow extends StatelessWidget {
  const _ReadyRow({
    required this.icon,
    required this.title,
    required this.subtitle,
    required this.tickProgress,
  });

  final IconData icon;
  final String title;
  final String subtitle;
  final double tickProgress;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 16),
      decoration: const BoxDecoration(
        color: Colors.white,
        border: Border(bottom: _side),
      ),
      child: Row(
        children: [
          Icon(icon, size: 22, color: _ink),
          const SizedBox(width: 14),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  title,
                  style: const TextStyle(
                    color: _ink,
                    fontSize: 14,
                    fontWeight: FontWeight.w600,
                  ),
                ),
                const SizedBox(height: 2),
                Text(
                  subtitle,
                  style: TextStyle(
                    color: _ink.withValues(alpha: 0.58),
                    fontSize: 12.5,
                  ),
                ),
              ],
            ),
          ),
          Transform.scale(
            scale: tickProgress,
            child: Opacity(
              opacity: tickProgress.clamp(0.0, 1.0),
              child: const Icon(Icons.check_rounded, size: 18, color: _ink),
            ),
          ),
        ],
      ),
    );
  }
}
