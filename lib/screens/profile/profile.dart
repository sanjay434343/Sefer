import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:image_picker/image_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
import '../../services/cloud_stamp_service.dart';
import '../../services/progression_service.dart';
import '../../widget/avatar_crop_dialog/avatar_crop_dialog.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/sefer_ui/sefer_ui.dart';
import '../../widget/stamp_grid/stamp_grid.dart';

class ProfileScreen extends StatefulWidget {
  const ProfileScreen({super.key});

  @override
  State<ProfileScreen> createState() => _ProfileScreenState();
}

class _ProfileScreenState extends State<ProfileScreen> {
  static const _channel = MethodChannel('com.example.sefer/embedding');
  bool _soundOn = true;
  bool _hapticOn = true;
  int _tab = 0; // 0 = Posts, 1 = Passport, 2 = Settings
  String _status = '';

  @override
  void initState() {
    super.initState();
    _loadPrefs();
  }

  Future<void> _loadPrefs() async {
    final prefs = await SharedPreferences.getInstance();
    if (mounted) {
      setState(() {
        _soundOn = prefs.getBool('sound_on') ?? true;
        _hapticOn = prefs.getBool('haptic_on') ?? true;
      });
    }
  }

  Future<void> _testCompression() async {
    final file = await ImagePicker().pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    final origBytes = await File(file.path).length();
    String? outPath;
    try {
      outPath = await _channel.invokeMethod<String>('compressImage', {
        'path': file.path,
        'quality': 76,
        'maxDim': 512,
        'maxBytes': 60 * 1024,
      });
    } catch (_) {}
    if (outPath == null || outPath.isEmpty || !mounted) return;
    final compBytes = await File(outPath).length();

    if (!mounted) return;
    showDialog<void>(
      context: context,
      builder: (_) => _CompressionCompareDialog(
        originalPath: file.path,
        compressedPath: outPath!,
        originalBytes: origBytes,
        compressedBytes: compBytes,
      ),
    );
  }

  Future<void> _compressAllStamps() async {
    setState(() => _status = 'Compressing all stamps...');
    final db = await StampDb.instance.database;
    final rows = await db.rawQuery(
      "SELECT id, image_path FROM stamps WHERE image_path IS NOT NULL AND image_path != ''",
    );
    int count = 0;
    int savedBytes = 0;
    for (final r in rows) {
      final id = r['id'] as int;
      final path = r['image_path'] as String;
      final f = File(path);
      if (!f.existsSync()) continue;
      final before = await f.length();
      if (path.endsWith('.webp') && before <= 60 * 1024) continue;
      try {
        final outPath = await _channel.invokeMethod<String>('compressImage', {
          'path': path,
          'quality': 76,
          'maxDim': 512,
          'maxBytes': 60 * 1024,
        });
        if (outPath != null && outPath.isNotEmpty) {
          final after = await File(outPath).length();
          await db.update(
            'stamps',
            {'image_path': outPath},
            where: 'id = ?',
            whereArgs: [id],
          );
          count++;
          savedBytes += (before - after).clamp(0, before);
        }
      } catch (_) {}
    }
    await StampStore.loadFromDb();
    if (mounted) {
      final savedKb = (savedBytes / 1024).toStringAsFixed(1);
      setState(() => _status = 'Compressed $count stamps (saved $savedKb KB).');
    }
  }

  Future<void> _syncAllToCloud() async {
    if (!CloudStampService.instance.isSignedIn) {
      setState(() => _status = 'Please sign in first to sync to Supabase.');
      return;
    }
    setState(() => _status = 'Checking unsynced stamps...');
    final rows = await StampDb.instance.getUnsyncedStamps(limit: 200);
    if (rows.isEmpty) {
      if (mounted) {
        setState(() => _status = 'All stamps are already synced (0 duplicates).');
      }
      return;
    }
    int synced = 0;
    for (final r in rows) {
      final localId = r['stamp_id'] as int;
      final path = (r['image_path'] ?? '').toString();
      try {
        final res = await CloudStampService.instance.uploadStamp(
          localImagePath: path,
          metadata: {
            'country': (r['country'] ?? 'Unknown').toString(),
            'year': (r['year'] ?? '').toString(),
            'denomination': (r['denomination'] ?? r['postage_val'] ?? '25')
                .toString(),
            'colors': (r['colors'] ?? '').toString(),
            'subject': (r['subject'] ?? '').toString(),
            'condition': (r['condition'] ?? 'Fine').toString(),
            'category': (r['category'] ?? 'Home').toString(),
            'style_id': (r['style_id'] ?? 'cream_classic').toString(),
            'texture_id': (r['texture_id'] ?? 'fine_grain').toString(),
          },
          rawDescription: (r['raw_description'] ?? '').toString(),
          phash: (r['phash'] ?? '').toString(),
          clientKey: r['client_key'] as String?,
          rarityScore: (r['rarity_score'] as num?)?.toDouble() ?? 50.0,
          isPublic: (r['is_public'] as num?)?.toInt() != 0,
        );
        if (res.cloudId != null) {
          await StampDb.instance.markStampSynced(
            localStampId: localId,
            cloudId: res.cloudId!,
            clientKey: res.clientKey,
          );
        }
        synced++;
      } catch (_) {}
    }
    await StampStore.loadFromDb();
    await CloudStampService.instance.fetchExplore(forceRefresh: true);
    await CloudStampService.instance.fetchLeaderboard(forceRefresh: true);
    if (mounted) {
      setState(() => _status = 'Synced $synced new stamp(s) to Supabase.');
    }
  }

  Future<void> _exportCsv() async {
    final csv = await StampDb.instance.exportCsv();
    final dir = await getApplicationDocumentsDirectory();
    final file = File('${dir.path}/sefer_stamps_export.csv');
    await file.writeAsString(csv);
    if (mounted) {
      setState(() => _status = 'Exported CSV to:\n${file.path}');
    }
  }

  @override
  Widget build(BuildContext context) {
    const bg = Color(0xFFF7F6F2);
    const ink = Color(0xFF1A1A1A);
    const line = Color(0xFFE0DDD5);
    const accent = Color(0xFFFFB347);

    final user = Supabase.instance.client.auth.currentUser;
    final email = user?.email ?? 'Not signed in';
    final metaName =
        (user?.userMetadata?['full_name'] ?? user?.userMetadata?['name'])
            ?.toString()
            .trim();
    final displayName = (metaName != null && metaName.isNotEmpty)
        ? metaName
        : (user?.email != null ? user!.email!.split('@').first : 'Collector');
    final initial = displayName.isNotEmpty ? displayName[0].toUpperCase() : 'S';
    final avatarUrl =
        (user?.userMetadata?['avatar_url'] ?? user?.userMetadata?['picture'])
            ?.toString()
            .trim();

    final tiles = [
      (
        icon: Icons.memory_rounded,
        title: 'AI Model & Words',
        subtitle: 'Offline recognition',
        onTap: () => context.push('/ai-models'),
      ),
      (
        icon: Icons.bar_chart_rounded,
        title: 'Collection Stats',
        subtitle: 'Rarity & score breakdown',
        onTap: () => context.push('/stats'),
      ),
      (
        icon: Icons.leaderboard_outlined,
        title: 'Global Rankings',
        subtitle: 'Position, tiers & quests',
        onTap: () => context.push('/rankings'),
      ),
      (
        icon: Icons.cloud_upload_outlined,
        title: 'Sync to Cloud',
        subtitle: 'Back up unsynced stamps',
        onTap: _syncAllToCloud,
      ),
      (
        icon: Icons.compress_rounded,
        title: 'Compress Stamps',
        subtitle: 'Convert all to WebP (≤60 KB)',
        onTap: _compressAllStamps,
      ),
      (
        icon: Icons.compare_rounded,
        title: 'Test Compression',
        subtitle: 'Compare original vs WebP',
        onTap: _testCompression,
      ),
      (
        icon: Icons.file_download_outlined,
        title: 'Export CSV',
        subtitle: 'Save collection spreadsheet',
        onTap: _exportCsv,
      ),
    ];

    return Scaffold(
      backgroundColor: bg,
      appBar: AppBar(
        backgroundColor: bg,
        foregroundColor: ink,
        elevation: 0,
        scrolledUnderElevation: 0,
        title: const Text(
          'Profile',
          style: TextStyle(
            fontFamily: 'serif',
            fontStyle: FontStyle.italic,
            fontSize: 22,
            fontWeight: FontWeight.w700,
          ),
        ),
        bottom: PreferredSize(
          preferredSize: const Size.fromHeight(1),
          child: Container(height: 1, color: line),
        ),
      ),
      body: ListView(
        padding: const EdgeInsets.only(bottom: 108),
        children: [
          // Editorial user header cell
          Container(
            padding: const EdgeInsets.fromLTRB(18, 18, 18, 18),
            decoration: const BoxDecoration(
              color: Colors.white,
              border: Border(bottom: BorderSide(color: line)),
            ),
            child: Row(
              children: [
                GestureDetector(
                  onTap: () async {
                    final path = await pickCropAndCompressAvatar(context);
                    if (path == null || !mounted) return;
                    final existing = await StampDb.instance.getUserProfile();
                    await StampDb.instance.saveUserProfile(
                      name: existing?['name'] ?? displayName,
                      username: existing?['username'] ?? '',
                      sources: const [],
                      avatarPath: path,
                    );
                    if (mounted) setState(() {});
                  },
                  child: SeferAvatar(
                    avatar: avatarUrl ?? '',
                    initial: initial,
                    size: 52,
                    fontSize: 22,
                  ),
                ),
                const SizedBox(width: 14),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        displayName,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(
                          color: ink,
                          fontFamily: 'serif',
                          fontStyle: FontStyle.italic,
                          fontSize: 19,
                          fontWeight: FontWeight.w700,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        email,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          color: ink.withValues(alpha: 0.6),
                          fontSize: 13,
                        ),
                      ),
                    ],
                  ),
                ),
              ],
            ),
          ),

          // Collector Rank, Tier, Score bar & Streak banner
          ValueListenableBuilder<CollectorProgress>(
            valueListenable: ProgressionService.instance.progress,
            builder: (context, prog, _) {
              return ValueListenableBuilder<int?>(
                valueListenable: CloudStampService.instance.myGlobalRank,
                builder: (context, rank, _) => PassportRankBanner(
                  progress: prog,
                  globalRank: rank,
                  isSelf: true,
                  onTapRank: () => context.push('/rankings'),
                  onTapCapture: () => context.push('/stamp-cam'),
                ),
              );
            },
          ),

          // 4-column stats bar + 3-tab switcher (Posts | Passport | Settings)
          ValueListenableBuilder<List<StampPost>>(
            valueListenable: StampStore.posts,
            builder: (context, posts, _) {
              final sorted = List<StampPost>.from(posts)
                ..sort((a, b) => b.createdAt.compareTo(a.createdAt));
              final uniqueKeys = sorted
                  .map(
                    (p) =>
                        '${p.subject.trim().toLowerCase()}|${p.country.trim().toLowerCase()}',
                  )
                  .toSet();
              final total = sorted.length;
              final uniqueCount = uniqueKeys.length;
              final dupCount = (total - uniqueCount).clamp(0, total);
              final totalLikes = sorted.fold<int>(
                0,
                (sum, p) => sum + p.likeCount,
              );

              return Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  StampStatsBar(
                    total: total,
                    uniqueCount: uniqueCount,
                    duplicates: dupCount,
                    likes: totalLikes,
                  ),
                  Row(
                    children: [
                      for (final t in [
                        (0, 'Posts'),
                        (1, 'Passport'),
                        (2, 'Settings'),
                      ])
                        Expanded(
                          child: InkWell(
                            onTap: () {
                              HapticFeedback.selectionClick();
                              setState(() => _tab = t.$1);
                            },
                            child: Container(
                              padding: const EdgeInsets.symmetric(vertical: 13),
                              alignment: Alignment.center,
                              decoration: BoxDecoration(
                                color: _tab == t.$1 ? ink : Colors.white,
                                border: Border(
                                  left: t.$1 > 0
                                      ? const BorderSide(color: line)
                                      : BorderSide.none,
                                  bottom: const BorderSide(color: line),
                                ),
                              ),
                              child: Text(
                                t.$2,
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  letterSpacing: 0.3,
                                  color: _tab == t.$1
                                      ? Colors.white
                                      : ink.withValues(alpha: 0.65),
                                ),
                              ),
                            ),
                          ),
                        ),
                    ],
                  ),
                  if (_tab == 0)
                    sorted.isEmpty
                        ? Padding(
                            padding: const EdgeInsets.symmetric(vertical: 48),
                            child: Center(
                              child: Text(
                                'No stamps yet',
                                style: TextStyle(
                                  color: ink.withValues(alpha: 0.5),
                                  fontSize: 13.5,
                                ),
                              ),
                            ),
                          )
                        : GridView.builder(
                            padding: EdgeInsets.zero,
                            shrinkWrap: true,
                            physics: const NeverScrollableScrollPhysics(),
                            gridDelegate: kStampGridDelegate,
                            itemCount: sorted.length,
                            itemBuilder: (context, i) {
                              final post = sorted[i];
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
                                  extra: post.toDetailExtra(),
                                ),
                                onDoubleTap: () {
                                  HapticFeedback.lightImpact();
                                  CloudStampService.instance.toggleLikeForPost(
                                    post,
                                  );
                                },
                                onLikeTap: () {
                                  HapticFeedback.lightImpact();
                                  CloudStampService.instance.toggleLikeForPost(
                                    post,
                                  );
                                },
                              );
                            },
                          ),
                ],
              );
            },
          ),

          if (_tab == 1)
            ValueListenableBuilder<CollectorProgress>(
              valueListenable: ProgressionService.instance.progress,
              builder: (context, prog, _) {
                return ValueListenableBuilder<int?>(
                  valueListenable: CloudStampService.instance.myGlobalRank,
                  builder: (context, rank, _) => PassportDetailView(
                    progress: prog,
                    globalRank: rank,
                    isSelf: true,
                    onOpenRankings: () => context.push('/rankings'),
                    onCapturePressed: () => context.push('/stamp-cam'),
                  ),
                );
              },
            ),

          if (_tab == 2) ...[
            // 2-column hairline grid of actions
            GridView.builder(
                padding: EdgeInsets.zero,
                shrinkWrap: true,
                physics: const NeverScrollableScrollPhysics(),
                itemCount: tiles.length,
                gridDelegate: const SliverGridDelegateWithFixedCrossAxisCount(
                  crossAxisCount: 2,
                  childAspectRatio: 1.45,
                ),
                itemBuilder: (context, i) {
                  final t = tiles[i];
                  final isLeft = i % 2 == 0;
                  return Material(
                    color: Colors.white,
                    child: InkWell(
                      onTap: t.onTap,
                      child: Container(
                        padding: const EdgeInsets.all(16),
                        decoration: BoxDecoration(
                          border: Border(
                            right: isLeft
                                ? const BorderSide(color: line)
                                : BorderSide.none,
                            bottom: const BorderSide(color: line),
                          ),
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Icon(t.icon, color: accent, size: 22),
                                Icon(
                                  Icons.arrow_outward_rounded,
                                  size: 15,
                                  color: ink.withValues(alpha: 0.35),
                                ),
                              ],
                            ),
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  t.title,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    color: ink,
                                    fontSize: 14,
                                    fontWeight: FontWeight.w600,
                                  ),
                                ),
                                const SizedBox(height: 2),
                                Text(
                                  t.subtitle,
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: TextStyle(
                                    color: ink.withValues(alpha: 0.55),
                                    fontSize: 11.5,
                                  ),
                                ),
                              ],
                            ),
                          ],
                        ),
                      ),
                    ),
                  );
                },
              ),

              // Preferences grid row
              Row(
                children: [
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(
                          right: BorderSide(color: line),
                          bottom: BorderSide(color: line),
                        ),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Sound',
                            style: TextStyle(
                              color: ink,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Switch.adaptive(
                            value: _soundOn,
                            activeTrackColor: accent,
                            onChanged: (v) async {
                              setState(() => _soundOn = v);
                              final prefs =
                                  await SharedPreferences.getInstance();
                              await prefs.setBool('sound_on', v);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                  Expanded(
                    child: Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 16,
                        vertical: 10,
                      ),
                      decoration: const BoxDecoration(
                        color: Colors.white,
                        border: Border(bottom: BorderSide(color: line)),
                      ),
                      child: Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Haptics',
                            style: TextStyle(
                              color: ink,
                              fontSize: 13.5,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          Switch.adaptive(
                            value: _hapticOn,
                            activeTrackColor: accent,
                            onChanged: (v) async {
                              setState(() => _hapticOn = v);
                              final prefs =
                                  await SharedPreferences.getInstance();
                              await prefs.setBool('haptic_on', v);
                            },
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),

              // Log Out square grid card (same proportions as Collection Stats)
              Row(
                children: [
                  Expanded(
                    child: AspectRatio(
                      aspectRatio: 1.45,
                      child: Material(
                        color: Colors.red.shade50,
                        child: InkWell(
                          onTap: () async {
                            await CloudStampService.instance.signOut();
                            if (context.mounted) context.go('/login');
                          },
                          child: Container(
                            padding: const EdgeInsets.all(16),
                            decoration: BoxDecoration(
                              border: Border(
                                right: BorderSide(color: Colors.red.shade200),
                                bottom: BorderSide(color: Colors.red.shade200),
                              ),
                            ),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Row(
                                  mainAxisAlignment:
                                      MainAxisAlignment.spaceBetween,
                                  children: [
                                    Icon(
                                      Icons.logout_rounded,
                                      color: Colors.red,
                                      size: 22,
                                    ),
                                    Icon(
                                      Icons.arrow_outward_rounded,
                                      size: 15,
                                      color: Colors.red.withValues(alpha: 0.55),
                                    ),
                                  ],
                                ),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    const Text(
                                      'Log Out',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.red,
                                        fontSize: 14,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Sign out of account',
                                      maxLines: 1,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        color: Colors.red.withValues(
                                          alpha: 0.7,
                                        ),
                                        fontSize: 11.5,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ),
                      ),
                    ),
                  ),
                  const Expanded(child: SizedBox()),
                ],
              ),

              if (_status.isNotEmpty)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 16, 0),
                  child: Text(
                    _status,
                    style: const TextStyle(color: accent, fontSize: 13),
                  ),
                ),
            ],
        ],
      ),
    );
  }
}

class _CompressionCompareDialog extends StatefulWidget {
  final String originalPath;
  final String compressedPath;
  final int originalBytes;
  final int compressedBytes;

  const _CompressionCompareDialog({
    required this.originalPath,
    required this.compressedPath,
    required this.originalBytes,
    required this.compressedBytes,
  });

  @override
  State<_CompressionCompareDialog> createState() =>
      _CompressionCompareDialogState();
}

class _CompressionCompareDialogState extends State<_CompressionCompareDialog> {
  double _split = 0.5;

  @override
  Widget build(BuildContext context) {
    final origKb = (widget.originalBytes / 1024).toStringAsFixed(1);
    final compKb = (widget.compressedBytes / 1024).toStringAsFixed(1);
    final savedPct = widget.originalBytes > 0
        ? ((1 - widget.compressedBytes / widget.originalBytes) * 100)
              .toStringAsFixed(0)
        : '0';

    return Dialog(
      backgroundColor: const Color(0xFFF7F6F2),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Row(
              mainAxisAlignment: MainAxisAlignment.spaceBetween,
              children: [
                const Text(
                  'Compression Compare',
                  style: TextStyle(
                    fontFamily: 'serif',
                    fontStyle: FontStyle.italic,
                    fontSize: 18,
                    color: Color(0xFF1A1A1A),
                  ),
                ),
                IconButton(
                  icon: const Icon(Icons.close, size: 20),
                  onPressed: () => Navigator.of(context).pop(),
                  padding: EdgeInsets.zero,
                  constraints: const BoxConstraints(),
                ),
              ],
            ),
            const SizedBox(height: 12),
            ClipRRect(
              borderRadius: BorderRadius.circular(12),
              child: SizedBox(
                width: 280,
                height: 280,
                child: LayoutBuilder(
                  builder: (context, constraints) {
                    final w = constraints.maxWidth;
                    final dividerX = w * _split;
                    return GestureDetector(
                      onHorizontalDragUpdate: (d) {
                        setState(() {
                          _split = (_split + d.delta.dx / w).clamp(0.05, 0.95);
                        });
                      },
                      child: Stack(
                        fit: StackFit.expand,
                        children: [
                          Image.file(
                            File(widget.compressedPath),
                            fit: BoxFit.cover,
                          ),
                          ClipRect(
                            child: Align(
                              alignment: Alignment.centerLeft,
                              widthFactor: _split,
                              child: SizedBox(
                                width: w,
                                height: constraints.maxHeight,
                                child: Image.file(
                                  File(widget.originalPath),
                                  fit: BoxFit.cover,
                                ),
                              ),
                            ),
                          ),
                          Positioned(
                            left: dividerX - 1,
                            top: 0,
                            bottom: 0,
                            child: Container(width: 2, color: Colors.white),
                          ),
                          Positioned(
                            left: dividerX - 14,
                            top: constraints.maxHeight / 2 - 14,
                            child: Container(
                              width: 28,
                              height: 28,
                              decoration: BoxDecoration(
                                color: Colors.white,
                                shape: BoxShape.circle,
                                boxShadow: [
                                  BoxShadow(
                                    color: Colors.black.withValues(alpha: 0.25),
                                    blurRadius: 6,
                                  ),
                                ],
                              ),
                              child: const Icon(
                                Icons.compare_arrows_rounded,
                                size: 16,
                                color: Color(0xFF1A1A1A),
                              ),
                            ),
                          ),
                        ],
                      ),
                    );
                  },
                ),
              ),
            ),
            const SizedBox(height: 12),
            Text(
              'Original: $origKb KB  •  Compressed: $compKb KB ($savedPct% saved)',
              textAlign: TextAlign.center,
              style: const TextStyle(
                color: Color(0xFF1A1A1A),
                fontSize: 12,
                fontWeight: FontWeight.w600,
              ),
            ),
          ],
        ),
      ),
    );
  }
}
