import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
import '../../services/cloud_stamp_service.dart';
import '../../widget/sefer_ui/sefer_ui.dart';
import '../../widget/stamp_grid/stamp_grid.dart';

const _paper = Color(0xFFF7F6F2);
const _ink = Color(0xFF1A1A1A);
const _line = Color(0xFFE0DDD5);

class ProfileCollectionsArgs {
  final String name;
  final String username;
  final bool isSelf;
  final String? userId;

  const ProfileCollectionsArgs({
    required this.name,
    required this.username,
    this.isSelf = true,
    this.userId,
  });
}

class ProfileCollectionsScreen extends StatefulWidget {
  const ProfileCollectionsScreen({super.key, this.args});

  final ProfileCollectionsArgs? args;

  @override
  State<ProfileCollectionsScreen> createState() =>
      _ProfileCollectionsScreenState();
}

class _ProfileCollectionsScreenState extends State<ProfileCollectionsScreen> {
  late final Future<Map<String, String>?> _profileFuture = _loadProfile();

  Future<Map<String, String>?> _loadProfile() async {
    final isSelf = widget.args?.isSelf ?? true;
    if (isSelf) {
      return StampDb.instance.getUserProfile();
    }
    final uid = (widget.args?.userId ?? '').trim();
    if (uid.isNotEmpty) {
      return CloudStampService.instance.fetchPublicProfile(uid);
    }
    return null;
  }

  void _toggleLike(StampPost post) {
    HapticFeedback.lightImpact();
    CloudStampService.instance.toggleLikeForPost(post);
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final args = widget.args;
    final isSelf = args?.isSelf ?? true;
    final targetUid = (args?.userId ?? '').trim();

    return Scaffold(
      backgroundColor: _paper,
      appBar: AppBar(
        backgroundColor: _paper,
        foregroundColor: _ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: Text(
          isSelf ? 'My Collection' : 'Collector',
          style: const TextStyle(
            fontFamily: 'serif',
            fontStyle: FontStyle.italic,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
      ),
      body: FutureBuilder<Map<String, String>?>(
        future: _profileFuture,
        builder: (context, snap) {
          final loadedName = (snap.data?['name'] ?? '').trim();
          final loadedUser = (snap.data?['username'] ?? '').trim();
          final fallbackName = (args?.name ?? '').trim();
          final fallbackUser = (args?.username ?? '').trim();

          final name = loadedName.isNotEmpty
              ? loadedName
              : (fallbackName.isNotEmpty ? fallbackName : 'Collector');
          final username =
              loadedUser.isNotEmpty ? loadedUser : fallbackUser;
          final avatar = (snap.data?['avatar'] ?? '').trim();
          final initial = name.isNotEmpty
              ? name[0].toUpperCase()
              : (username.isNotEmpty ? username[0].toUpperCase() : 'S');

          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              // Profile header cell
              Container(
                padding: const EdgeInsets.all(20),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  border: Border(
                    top: BorderSide(color: _line),
                    bottom: BorderSide(color: _line),
                  ),
                ),
                child: Row(
                  children: [
                    SeferAvatar(
                      avatar: avatar,
                      initial: initial,
                      size: 48,
                      fontSize: 22,
                    ),
                    const SizedBox(width: 14),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            name,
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
                        isSelf ? 'SELF' : 'PUBLIC',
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

              // Stamps grid (self or filtered public collector)
              Expanded(
                child: ValueListenableBuilder<List<StampPost>>(
                  valueListenable: isSelf
                      ? StampStore.posts
                      : CloudStampService.instance.explorePosts,
                  builder: (context, allPosts, _) {
                    final posts = ((!isSelf && targetUid.isNotEmpty)
                            ? allPosts
                                .where((p) =>
                                    (p.userId ?? '').trim() == targetUid)
                                .toList()
                            : List<StampPost>.from(allPosts))
                      ..sort((a, b) => b.createdAt.compareTo(a.createdAt));

                    final uniqueKeys = posts
                        .map(
                          (p) =>
                              '${p.subject.trim().toLowerCase()}|${p.country.trim().toLowerCase()}',
                        )
                        .toSet();
                    final total = posts.length;
                    final uniqueCount = uniqueKeys.length;
                    final dupCount = (total - uniqueCount).clamp(0, total);
                    final totalLikes = posts.fold<int>(
                      0,
                      (sum, p) => sum + p.likeCount,
                    );

                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        // 4-column stats bar
                        StampStatsBar(
                          total: total,
                          uniqueCount: uniqueCount,
                          duplicates: dupCount,
                          likes: totalLikes,
                        ),
                        Expanded(
                          child: posts.isEmpty
                              ? Center(
                                  child: Text(
                                    'No stamps yet',
                                    style: TextStyle(
                                      color: _ink.withValues(alpha: 0.5),
                                      fontSize: 13.5,
                                    ),
                                  ),
                                )
                              : GridView.builder(
                                  padding: EdgeInsets.zero,
                                  gridDelegate: kStampGridDelegate,
                                  itemCount: posts.length,
                                  itemBuilder: (context, i) {
                                    final post = posts[i];
                                    final year = post.year.isNotEmpty
                                        ? post.year
                                        : '${post.createdAt.year}';
                                    final title = post.subject.isNotEmpty
                                        ? '${post.subject} ($year)'
                                        : 'Stamp #${post.id} ($year)';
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
                                      onTap: () => context.push(
                                        '/stamp/${post.id}',
                                        extra: post.toDetailExtra(
                                          isExplore: !isSelf,
                                        ),
                                      ),
                                      onDoubleTap: () => _toggleLike(post),
                                      onLikeTap: () => _toggleLike(post),
                                    );
                                  },
                                ),
                        ),
                      ],
                    );
                  },
                ),
              ),
            ],
          );
        },
      ),
    );
  }
}
