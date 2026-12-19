import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../models/stamp_post.dart';
import '../../services/progression_service.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/stamp_grid/stamp_grid.dart';
import '../../widget/textured_stamp/textured_stamp.dart';

const _bgColor = Color(0xFFF7F6F2);
const _inkColor = Color(0xFF1A1A1A);

class CalendarScreen extends StatefulWidget {
  const CalendarScreen({super.key});

  @override
  State<CalendarScreen> createState() => _CalendarScreenState();
}

class _CalendarScreenState extends State<CalendarScreen> {
  late DateTime _month;
  int? _selectedDay;

  @override
  void initState() {
    super.initState();
    final now = DateTime.now();
    _month = DateTime(now.year, now.month);
    _selectedDay = now.day;
  }

  static const _monthNames = [
    'January',
    'February',
    'March',
    'April',
    'May',
    'June',
    'July',
    'August',
    'September',
    'October',
    'November',
    'December',
  ];

  void _showStampModal(StampPost post) {
    context.push(
      '/stamp/${post.id}',
      extra: post.toDetailExtra(
        fallbackSubject: StampPost.extractSettingLocation(post.rawDescription),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final daysInMonth = DateUtils.getDaysInMonth(_month.year, _month.month);
    final firstWeekday =
        DateTime(_month.year, _month.month, 1).weekday % 7; // 0 = Sun
    const totalCells = 42;

    return Scaffold(
      backgroundColor: _bgColor,
      body: Stack(
        fit: StackFit.expand,
        children: [
          // Plain warm paper background

          SafeArea(
            bottom: false,
            child: ValueListenableBuilder<List<StampPost>>(
              valueListenable: StampStore.posts,
              builder: (context, posts, _) {
                final byDayList = <int, List<StampPost>>{};
                final monthPosts = <StampPost>[];
                for (final p in posts) {
                  if (p.createdAt.year == _month.year &&
                      p.createdAt.month == _month.month) {
                    byDayList.putIfAbsent(p.createdAt.day, () => []).add(p);
                    monthPosts.add(p);
                  }
                }
                final selectedPosts = _selectedDay == null
                    ? monthPosts
                    : (byDayList[_selectedDay!] ?? const <StampPost>[]);
                return SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 108),
                  child: Column(
                    children: [
                      // Top-left "Calendar" title + Top-right < Month > with Year underneath
                      Padding(
                        padding: const EdgeInsets.fromLTRB(18, 12, 18, 14),
                        child: Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          crossAxisAlignment: CrossAxisAlignment.center,
                          children: [
                            const Text(
                              'Calendar',
                              style: TextStyle(
                                color: _inkColor,
                                fontFamily: 'serif',
                                fontStyle: FontStyle.italic,
                                fontSize: 22,
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            Container(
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
                                  GestureDetector(
                                    onTap: () => setState(() {
                                      _month = DateTime(
                                        _month.year,
                                        _month.month - 1,
                                      );
                                      _selectedDay = null;
                                    }),
                                    child: Icon(
                                      Icons.chevron_left_rounded,
                                      color: _inkColor.withValues(alpha: 0.7),
                                      size: 20,
                                    ),
                                  ),
                                  const SizedBox(width: 8),
                                  Column(
                                    mainAxisSize: MainAxisSize.min,
                                    children: [
                                      Text(
                                        _monthNames[_month.month - 1],
                                        style: const TextStyle(
                                          color: _inkColor,
                                          fontSize: 14,
                                          fontWeight: FontWeight.w700,
                                          height: 1.1,
                                        ),
                                      ),
                                      Text(
                                        '${_month.year}',
                                        style: TextStyle(
                                          color: _inkColor.withValues(
                                            alpha: 0.5,
                                          ),
                                          fontSize: 10.5,
                                          fontFamily: 'monospace',
                                          fontWeight: FontWeight.w600,
                                          height: 1.2,
                                        ),
                                      ),
                                    ],
                                  ),
                                  const SizedBox(width: 8),
                                  GestureDetector(
                                    onTap: () => setState(() {
                                      _month = DateTime(
                                        _month.year,
                                        _month.month + 1,
                                      );
                                      _selectedDay = null;
                                    }),
                                    child: Icon(
                                      Icons.chevron_right_rounded,
                                      color: _inkColor.withValues(alpha: 0.7),
                                      size: 20,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),

                      // Streak summary banner
                      ValueListenableBuilder<CollectorProgress>(
                        valueListenable: ProgressionService.instance.progress,
                        builder: (context, prog, _) => StreakBanner(
                          progress: prog,
                          onCapture: () => context.push('/stamp-cam'),
                        ),
                      ),

                      // Weekday header
                      Container(
                        decoration: const BoxDecoration(
                          border: Border(
                            top: BorderSide(color: Color(0xFFE0DDD5)),
                            bottom: BorderSide(color: Color(0xFFE0DDD5)),
                          ),
                        ),
                        padding: const EdgeInsets.symmetric(vertical: 8),
                        child: Row(
                          children: ['S', 'M', 'T', 'W', 'T', 'F', 'S']
                              .map(
                                (d) => Expanded(
                                  child: Center(
                                    child: Text(
                                      d,
                                      style: TextStyle(
                                        color: _inkColor.withValues(
                                          alpha: 0.55,
                                        ),
                                        fontSize: 12,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ),
                                ),
                              )
                              .toList(),
                        ),
                      ),

                      // Calendar grid (swipe left/right to change month)
                      GestureDetector(
                        onHorizontalDragEnd: (details) {
                          final v = details.primaryVelocity ?? 0;
                          if (v < -200) {
                            setState(() {
                              _month = DateTime(_month.year, _month.month + 1);
                              _selectedDay = null;
                            });
                          } else if (v > 200) {
                            setState(() {
                              _month = DateTime(_month.year, _month.month - 1);
                              _selectedDay = null;
                            });
                          }
                        },
                        child: AnimatedSwitcher(
                          duration: const Duration(milliseconds: 220),
                          child: GridView.builder(
                            key: ValueKey('${_month.year}-${_month.month}'),
                            shrinkWrap: true,
                            padding: EdgeInsets.zero,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate:
                                const SliverGridDelegateWithFixedCrossAxisCount(
                                  crossAxisCount: 7,
                                  childAspectRatio: 1.05,
                                ),
                            itemCount: totalCells,
                            itemBuilder: (context, idx) {
                              final day = idx - firstWeekday + 1;
                              if (day < 1 || day > daysInMonth) {
                                return Container(
                                  decoration: BoxDecoration(
                                    border: Border.all(
                                      color: const Color(0xFFE0DDD5),
                                      width: 0.75,
                                    ),
                                  ),
                                );
                              }
                              final dayPosts = byDayList[day];
                              final post =
                                  dayPosts != null && dayPosts.isNotEmpty
                                  ? dayPosts.first
                                  : null;
                              final now = DateTime.now();
                              final isToday =
                                  _month.year == now.year &&
                                  _month.month == now.month &&
                                  day == now.day;
                              final isSelected = day == _selectedDay;
                              final highlighted = isSelected || isToday;
                              return GestureDetector(
                                onTap: () => setState(
                                  () => _selectedDay = isSelected ? null : day,
                                ),
                                child: Container(
                                  decoration: BoxDecoration(
                                    color: isSelected
                                        ? const Color(0xFFEAE6DC)
                                        : isToday
                                        ? const Color(
                                            0xFFFFB347,
                                          ).withValues(alpha: 0.16)
                                        : Colors.transparent,
                                    border: Border.all(
                                      color: isSelected
                                          ? _inkColor
                                          : isToday
                                          ? const Color(0xFFE67E22)
                                          : const Color(0xFFE0DDD5),
                                      width: highlighted ? 1.2 : 0.75,
                                    ),
                                  ),
                                  alignment: Alignment.center,
                                  child: post != null
                                      ? TexturedStamp(
                                          width: 34,
                                          height: 40,
                                          imagePath: post.imagePath,
                                          title: '',
                                          subtitle: '',
                                          year: '',
                                          styleId: post.styleId,
                                          textureId: post.textureId,
                                          compact: true,
                                        )
                                      : Text(
                                          '$day',
                                          style: TextStyle(
                                            color: _inkColor.withValues(
                                              alpha: highlighted ? 1.0 : 0.8,
                                            ),
                                            fontSize: 13,
                                            fontWeight: highlighted
                                                ? FontWeight.w700
                                                : FontWeight.w500,
                                          ),
                                        ),
                                ),
                              );
                            },
                          ),
                        ),
                      ),

                      // Selected date stamps (Home-style 2-column grid)
                      if (selectedPosts.isEmpty)
                        Padding(
                          padding: const EdgeInsets.symmetric(
                            vertical: 44,
                            horizontal: 24,
                          ),
                          child: Center(
                            child: _AnimatedGlobeEmpty(
                              message: _selectedDay == null
                                  ? 'No stamps in ${_monthNames[_month.month - 1]}'
                                  : 'No stamps on ${_monthNames[_month.month - 1]} $_selectedDay',
                            ),
                          ),
                        )
                      else
                        GridView.builder(
                          shrinkWrap: true,
                          physics: const NeverScrollableScrollPhysics(),
                          padding: EdgeInsets.zero,
                          gridDelegate: kStampGridDelegate,
                          itemCount: selectedPosts.length,
                          itemBuilder: (context, i) {
                            final post = selectedPosts[i];
                            final year = post.year.isNotEmpty
                                ? post.year
                                : '${post.createdAt.year}';
                            final title = post.subject.isNotEmpty
                                ? '${post.subject} ($year)'
                                : 'Stamp #${post.id} (${post.createdAt.year})';
                            return StampGridCard(
                              index: i,
                              title: title,
                              imagePath: post.imagePath,
                              stampTitle: post.subject.isNotEmpty
                                  ? post.subject
                                  : 'STAMP #${post.id}',
                              country: post.country,
                              year: year,
                              secondary: '${post.val}',
                              styleId: post.styleId,
                              textureId: post.textureId,
                              onTap: () => _showStampModal(post),
                            );
                          },
                        ),
                    ],
                  ),
                );
              },
            ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedGlobeEmpty extends StatefulWidget {
  const _AnimatedGlobeEmpty({required this.message});

  final String message;

  @override
  State<_AnimatedGlobeEmpty> createState() => _AnimatedGlobeEmptyState();
}

class _AnimatedGlobeEmptyState extends State<_AnimatedGlobeEmpty>
    with SingleTickerProviderStateMixin {
  late final AnimationController _controller = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 6),
  )..repeat();

  @override
  void dispose() {
    _controller.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return Column(
      mainAxisSize: MainAxisSize.min,
      children: [
        GestureDetector(
          onTap: () {
            HapticFeedback.lightImpact();
            _controller.forward(from: 0);
            _controller.repeat();
          },
          child: RotationTransition(
            turns: _controller,
            child: Container(
              padding: const EdgeInsets.all(14),
              decoration: BoxDecoration(
                shape: BoxShape.circle,
                border: Border.all(color: const Color(0xFFE0DDD5)),
                color: Colors.white.withValues(alpha: 0.7),
              ),
              child: Icon(
                Icons.public_rounded,
                size: 46,
                color: _inkColor.withValues(alpha: 0.45),
              ),
            ),
          ),
        ),
        const SizedBox(height: 14),
        Text(
          widget.message,
          style: TextStyle(
            color: _inkColor.withValues(alpha: 0.6),
            fontSize: 13.5,
            fontWeight: FontWeight.w500,
          ),
        ),
        const SizedBox(height: 12),
        OutlinedButton.icon(
          style: OutlinedButton.styleFrom(
            foregroundColor: _inkColor,
            side: const BorderSide(color: Color(0xFFE0DDD5)),
            backgroundColor: Colors.white,
            padding: const EdgeInsets.symmetric(horizontal: 16, vertical: 10),
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(50),
            ),
          ),
          onPressed: () {
            HapticFeedback.selectionClick();
            context.push('/stamp-cam');
          },
          icon: const Icon(Icons.add_a_photo_outlined, size: 16),
          label: const Text(
            'Capture a stamp',
            style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600),
          ),
        ),
      ],
    );
  }
}


