import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

class FloatingNavBar extends StatelessWidget {
  final String currentRoute;

  const FloatingNavBar({super.key, required this.currentRoute});

  @override
  Widget build(BuildContext context) {
    final bottomPad = MediaQuery.of(context).padding.bottom;
    final activeIndex = switch (currentRoute) {
      '/home' => 0,
      '/collection' => 1,
      '/calendar' => 2,
      '/map' => 3,
      _ => 0,
    };
    const itemW = 52.0;
    const itemH = 42.0;

    return Positioned(
      left: 20,
      right: 20,
      bottom: bottomPad + 16,
      child: Row(
        mainAxisAlignment: MainAxisAlignment.spaceBetween,
        children: [
          // Compact 4-button pill nav bar aligned on the left
          Container(
            padding: const EdgeInsets.all(6),
            decoration: BoxDecoration(
              color: const Color(0xFFF3F1EC),
              borderRadius: BorderRadius.circular(50),
              border: Border.all(color: const Color(0xFFE0DDD5), width: 1.2),
            ),
            child: SizedBox(
              width: itemW * 4,
              height: itemH,
              child: Stack(
                children: [
                  AnimatedPositioned(
                    duration: const Duration(milliseconds: 280),
                    curve: Curves.easeOutCubic,
                    left: activeIndex * itemW,
                    top: 0,
                    width: itemW,
                    height: itemH,
                    child: Container(
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(50),
                        border: Border.all(
                          color: const Color(0xFFE0DDD5),
                          width: 1,
                        ),
                      ),
                    ),
                  ),
                  Row(
                    mainAxisSize: MainAxisSize.min,
                    children: [
                      _NavPillItem(
                        width: itemW,
                        height: itemH,
                        icon: HugeIcons.strokeRoundedHome01,
                        selected: activeIndex == 0,
                        onTap: () {
                          if (currentRoute != '/home') context.go('/home');
                        },
                      ),
                      _NavPillItem(
                        width: itemW,
                        height: itemH,
                        icon: HugeIcons.strokeRoundedGridView,
                        selected: activeIndex == 1,
                        onTap: () {
                          if (currentRoute != '/collection') {
                            context.go('/collection');
                          }
                        },
                      ),
                      _NavPillItem(
                        width: itemW,
                        height: itemH,
                        icon: HugeIcons.strokeRoundedCalendar03,
                        selected: activeIndex == 2,
                        onTap: () {
                          if (currentRoute != '/calendar') {
                            context.go('/calendar');
                          }
                        },
                      ),
                      _NavPillItem(
                        width: itemW,
                        height: itemH,
                        icon: HugeIcons.strokeRoundedMapsLocation01,
                        selected: activeIndex == 3,
                        onTap: () {
                          if (currentRoute != '/map') context.go('/map');
                        },
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
          // Camera button on the right
          GestureDetector(
            onTap: () => context.push('/stamp-cam'),
            child: Container(
              width: 54,
              height: 54,
              decoration: BoxDecoration(
                color: const Color(0xFFF3F1EC),
                borderRadius: BorderRadius.circular(50),
                border: Border.all(color: const Color(0xFFE0DDD5), width: 1.2),
              ),
              child: const HugeIcon(
                icon: HugeIcons.strokeRoundedCamera01,
                color: Color(0xFF1A1A1A),
                size: 24,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _NavPillItem extends StatefulWidget {
  final double width;
  final double height;
  final IconData icon;
  final bool selected;
  final VoidCallback onTap;

  const _NavPillItem({
    required this.width,
    required this.height,
    required this.icon,
    required this.selected,
    required this.onTap,
  });

  @override
  State<_NavPillItem> createState() => _NavPillItemState();
}

class _NavPillItemState extends State<_NavPillItem> {
  bool _pressed = false;

  @override
  Widget build(BuildContext context) {
    return GestureDetector(
      behavior: HitTestBehavior.opaque,
      onTapDown: (_) => setState(() => _pressed = true),
      onTapUp: (_) {
        setState(() => _pressed = false);
        HapticFeedback.selectionClick();
        widget.onTap();
      },
      onTapCancel: () => setState(() => _pressed = false),
      child: SizedBox(
        width: widget.width,
        height: widget.height,
        child: Center(
          child: AnimatedScale(
            scale: _pressed ? 0.88 : 1.0,
            duration: const Duration(milliseconds: 120),
            curve: Curves.easeOutCubic,
            child: HugeIcon(
              icon: widget.icon,
              size: 21,
              color: widget.selected
                  ? const Color(0xFF1A1A1A)
                  : const Color(0xFF1A1A1A).withValues(alpha: 0.45),
            ),
          ),
        ),
      ),
    );
  }
}
