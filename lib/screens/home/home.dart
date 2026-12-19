import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';

import '../../models/stamp_post.dart';
import '../../services/cloud_stamp_service.dart';
import '../../services/progression_service.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/stamp_grid/stamp_grid.dart';

const _bgColor = Color(0xFFF7F6F2);
const _cellColor = Color(0xFFFFFFFF);
const _inkColor = Color(0xFF1A1A1A);
const _accColor = Color(0xFFFFB347);

class HomeScreen extends StatefulWidget {
  const HomeScreen({super.key});

  @override
  State<HomeScreen> createState() => _HomeScreenState();
}

class _HomeScreenState extends State<HomeScreen> {
  static const _mePageSize = 10;
  int _mode = 0; // 0 = Explore, 1 = Me
  int _meLimit = _mePageSize;
  final _scrollCtrl = ScrollController();

  @override
  void initState() {
    super.initState();
    CloudStampService.instance.fetchExplore();
    _scrollCtrl.addListener(_onScroll);
  }

  void _onScroll() {
    if (!_scrollCtrl.hasClients) return;
    if (_scrollCtrl.position.pixels <
        _scrollCtrl.position.maxScrollExtent - 300) {
      return;
    }
    if (_mode == 0) {
      CloudStampService.instance.fetchMoreExplore();
    } else if (_meLimit < StampStore.posts.value.length) {
      setState(() => _meLimit += _mePageSize);
    }
  }

  @override
  void dispose() {
    _scrollCtrl.dispose();
    super.dispose();
  }

  void _openDetail(StampPost post) {
    context.push(
      '/stamp/${post.id}',
      extra: post.toDetailExtra(
        isExplore: _mode == 0,
        fallbackSubject: StampPost.extractSettingLocation(post.rawDescription),
      ),
    );
  }

  void _toggleLike(StampPost post) {
    HapticFeedback.lightImpact();
    CloudStampService.instance.toggleLikeForPost(post);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        foregroundColor: _inkColor,
        elevation: 0,
        leading: IconButton(
          icon: const HugeIcon(
            icon: HugeIcons.strokeRoundedUser,
            color: _inkColor,
            size: 22,
          ),
          onPressed: () => context.push('/profile'),
        ),
        centerTitle: true,
        title: Container(
          padding: const EdgeInsets.all(4),
          decoration: BoxDecoration(
            color: const Color(0xFFF3F1EC),
            borderRadius: BorderRadius.circular(50),
            border: Border.all(color: const Color(0xFFE0DDD5)),
          ),
          child: Row(
            mainAxisSize: MainAxisSize.min,
            children: [
              for (final entry in [(0, 'Explore'), (1, 'Myself')])
                GestureDetector(
                  onTap: () => setState(() => _mode = entry.$1),
                  child: AnimatedContainer(
                    duration: const Duration(milliseconds: 180),
                    padding: const EdgeInsets.symmetric(
                      horizontal: 18,
                      vertical: 7,
                    ),
                    decoration: BoxDecoration(
                      color: _mode == entry.$1
                          ? Colors.white
                          : Colors.transparent,
                      borderRadius: BorderRadius.circular(50),
                      border: _mode == entry.$1
                          ? Border.all(color: const Color(0xFFE0DDD5))
                          : null,
                    ),
                    child: Text(
                      entry.$2,
                      style: TextStyle(
                        color: _mode == entry.$1
                            ? _inkColor
                            : _inkColor.withValues(alpha: 0.55),
                        fontSize: 13.5,
                        fontWeight: _mode == entry.$1
                            ? FontWeight.w600
                            : FontWeight.w500,
                      ),
                    ),
                  ),
                ),
            ],
          ),
        ),
        actions: [
          IconButton(
            icon: const HugeIcon(
              icon: HugeIcons.strokeRoundedSearch01,
              color: _inkColor,
              size: 22,
            ),
            onPressed: () => context.push('/search'),
          ),
        ],
      ),
      body: Column(
        children: [
          ValueListenableBuilder<CollectorProgress>(
            valueListenable: ProgressionService.instance.progress,
            builder: (context, prog, _) {
              return ValueListenableBuilder<int?>(
                valueListenable: CloudStampService.instance.myGlobalRank,
                builder: (context, rank, _) => EditorialRankStrip(
                  progress: prog,
                  globalRank: rank,
                  onTapRank: () => context.push('/rankings'),
                  onTapQuest: () => context.push('/stamp-cam'),
                ),
              );
            },
          ),
          Expanded(
            child: Stack(
              fit: StackFit.expand,
              children: [
                ValueListenableBuilder<List<StampPost>>(
            valueListenable: StampStore.posts,
            builder: (context, posts, _) {
              if (_mode == 1 && posts.isEmpty) {
                return Center(
                  child: Padding(
                    padding: const EdgeInsets.all(32),
                    child: Text(
                      'No stamps yet. Tap the camera button below to add your first stamp.',
                      textAlign: TextAlign.center,
                      style: TextStyle(
                        color: _inkColor.withValues(alpha: 0.65),
                      ),
                    ),
                  ),
                );
              }

              return ValueListenableBuilder<List<StampPost>>(
                valueListenable: CloudStampService.instance.explorePosts,
                builder: (context, cloudPosts, _) {
                  if (_mode == 0 && cloudPosts.isEmpty) {
                    return RefreshIndicator(
                      color: _accColor,
                      backgroundColor: _cellColor,
                      onRefresh: () => CloudStampService.instance.fetchExplore(
                        forceRefresh: true,
                      ),
                      child: ListView(
                        children: [
                          SizedBox(
                            height: MediaQuery.of(context).size.height * 0.65,
                            child: Center(
                              child: Padding(
                                padding: const EdgeInsets.all(32),
                                child: Column(
                                  mainAxisSize: MainAxisSize.min,
                                  children: [
                                    const _AnimatedExploreIcon(),
                                    const SizedBox(height: 18),
                                    const Text(
                                      'Explore is quiet',
                                      style: TextStyle(
                                        fontFamily: 'serif',
                                        fontStyle: FontStyle.italic,
                                        fontSize: 18,
                                        color: _inkColor,
                                      ),
                                    ),
                                    const SizedBox(height: 6),
                                    Text(
                                      'No public stamps from others yet.\nPull down to refresh.',
                                      textAlign: TextAlign.center,
                                      style: TextStyle(
                                        color: _inkColor.withValues(alpha: 0.55),
                                        fontSize: 13,
                                        height: 1.4,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  }

                  final activeList = _mode == 0 ? cloudPosts : posts;
                  final sortedPosts = List<StampPost>.from(activeList)
                    ..sort(
                      (a, b) => _mode == 1
                          ? b.createdAt.compareTo(a.createdAt)
                          : b.val.compareTo(a.val),
                    );
                  final visiblePosts = _mode == 1
                      ? sortedPosts.take(_meLimit).toList()
                      : sortedPosts;

                  return ValueListenableBuilder<bool>(
                    valueListenable:
                        CloudStampService.instance.isLoadingMoreExplore,
                    builder: (context, loadingMore, _) {
                      final showShimmers = _mode == 0 && loadingMore;
                      return RefreshIndicator(
                        color: _accColor,
                        backgroundColor: _cellColor,
                        onRefresh: () async {
                          if (_mode == 1) {
                            setState(() => _meLimit = _mePageSize);
                          }
                          await StampStore.loadFromDb();
                          await ProgressionService.instance.refresh();
                          await CloudStampService.instance.fetchExplore(
                            forceRefresh: true,
                          );
                          await CloudStampService.instance.fetchLeaderboard(
                            forceRefresh: true,
                          );
                        },
                        child: GridView.builder(
                          controller: _scrollCtrl,
                          padding: const EdgeInsets.only(bottom: 108),
                          gridDelegate: kStampGridDelegate,
                          itemCount:
                              visiblePosts.length + (showShimmers ? 2 : 0),
                          itemBuilder: (context, i) {
                            if (i >= visiblePosts.length) {
                              return StampGridShimmerCard(index: i);
                            }
                            final post = visiblePosts[i];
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
                              liked: post.liked,
                              likeCount: post.likeCount,
                              onTap: () => _openDetail(post),
                              onDoubleTap: () => _toggleLike(post),
                              onLikeTap: () => _toggleLike(post),
                            );
                          },
                        ),
                      );
                    },
                  );
                },
              );
            },
          ),
        ],
      ),
          ),
        ],
      ),
    );
  }
}

class _AnimatedExploreIcon extends StatefulWidget {
  const _AnimatedExploreIcon();

  @override
  State<_AnimatedExploreIcon> createState() => _AnimatedExploreIconState();
}

class _AnimatedExploreIconState extends State<_AnimatedExploreIcon>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2000),
    )..repeat(reverse: true);
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return AnimatedBuilder(
      animation: _ctrl,
      builder: (context, child) {
        final t = Curves.easeInOutSine.transform(_ctrl.value);
        return Transform.translate(
          offset: Offset(0, (0.5 - t) * 8),
          child: Transform.scale(scale: 0.95 + t * 0.08, child: child),
        );
      },
      child: Container(
        width: 92,
        height: 92,
        decoration: BoxDecoration(
          color: const Color(0xFFF3F1EC),
          shape: BoxShape.circle,
          border: Border.all(color: const Color(0xFFE0DDD5), width: 1.2),
        ),
        child: Icon(
          Icons.public_rounded,
          size: 42,
          color: _inkColor.withValues(alpha: 0.6),
        ),
      ),
    );
  }
}
