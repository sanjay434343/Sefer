import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:go_router/go_router.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
import '../../services/cloud_stamp_service.dart';
import '../../services/progression_service.dart';
import '../../services/rarity_service.dart';
import '../../widget/progression_widgets/progression_widgets.dart';
import '../../widget/textured_stamp/textured_stamp.dart';

class ReviewArgs {
  final String imagePath;
  final String phash;
  final List<double> embedding;
  final String subject;
  final String colors;
  final String perforation;
  final String conditionGuess;
  final String rawDescription;
  final int? duplicateStampId;
  final String similarityBand; // 'duplicate' | 'ask' | 'new'
  final bool exactPHash;
  final List<VectorHit> topMatches;
  final int inkColor;
  final int postageVal;
  final String styleId;
  final String textureId;
  final String? country;
  final String? locationLabel;
  final String? category;

  ReviewArgs({
    required this.imagePath,
    required this.phash,
    required this.embedding,
    required this.subject,
    required this.colors,
    required this.perforation,
    required this.conditionGuess,
    required this.rawDescription,
    required this.inkColor,
    required this.postageVal,
    this.styleId = 'cream_classic',
    this.textureId = 'fine_grain',
    this.duplicateStampId,
    this.similarityBand = 'new',
    this.exactPHash = false,
    this.topMatches = const [],
    this.country,
    this.locationLabel,
    this.category,
  });
}

class ReviewScreen extends StatefulWidget {
  final ReviewArgs args;
  const ReviewScreen({super.key, required this.args});

  @override
  State<ReviewScreen> createState() => _ReviewScreenState();
}

class _ReviewScreenState extends State<ReviewScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _shineCtrl;
  double _rotX = 0.04;
  double _rotY = -0.08;
  late final TextEditingController _countryCtrl;
  late final TextEditingController _yearCtrl;
  late final TextEditingController _denomCtrl;
  late final TextEditingController _colorsCtrl;
  late final TextEditingController _subjectCtrl;
  late final TextEditingController _textCtrl;
  late final TextEditingController _perfCtrl;
  late final TextEditingController _printRunCtrl;
  late String _condition;
  late String _category;
  late String _styleId;
  late String _textureId;
  final String _variant = 'Plain issue';
  bool _isPublic = true;
  List<({StampPost post, String source})> _allMatches = [];
  bool _saving = false;

  static const _conditions = ['Mint', 'Fine', 'Used', 'Damaged'];

  @override
  void initState() {
    super.initState();
    _countryCtrl = TextEditingController(
      text: (widget.args.country != null && widget.args.country!.isNotEmpty)
          ? widget.args.country
          : 'Unknown',
    );
    _yearCtrl = TextEditingController(text: '${DateTime.now().year}');
    _denomCtrl = TextEditingController(text: '${widget.args.postageVal}');
    _colorsCtrl = TextEditingController(text: widget.args.colors);
    _subjectCtrl = TextEditingController(
      text: _capitalizeFirst(widget.args.subject),
    );
    _textCtrl = TextEditingController(
      text:
          widget.args.locationLabel ?? 'Stamp Cam • ${widget.args.postageVal}',
    );
    _perfCtrl = TextEditingController(text: widget.args.perforation);
    _printRunCtrl = TextEditingController();
    _condition = _conditions.contains(widget.args.conditionGuess)
        ? widget.args.conditionGuess
        : 'Fine';
    _category = (widget.args.category != null &&
            kCollectionCategories.contains(widget.args.category))
        ? widget.args.category!
        : inferCategoryFromDescription(
            '${widget.args.subject} ${widget.args.rawDescription}',
          );
    _styleId = widget.args.styleId;
    _textureId = widget.args.textureId;
    _shineCtrl = AnimationController(
      vsync: this,
      duration: const Duration(seconds: 4),
    )..repeat();
    _loadAllMatches();
  }

  Future<void> _loadAllMatches() async {
    if (CloudStampService.instance.explorePosts.value.isEmpty) {
      await CloudStampService.instance.fetchExplore();
    }
    final query = widget.args.subject.trim().toLowerCase();
    final seen = <int>{};
    final found = <({StampPost post, String source})>[];

    void scan(List<StampPost> list, String source) {
      for (final p in list) {
        if (seen.contains(p.id)) continue;
        final subj = p.subject.trim().toLowerCase();
        final desc = (p.rawDescription ?? '').toLowerCase();
        final match = query.isNotEmpty &&
            (subj.contains(query) ||
                query.contains(subj) && subj.isNotEmpty ||
                desc.contains(query));
        if (match) {
          seen.add(p.id);
          found.add((post: p, source: source));
        }
      }
    }

    scan(StampStore.posts.value, 'Me');
    scan(CloudStampService.instance.explorePosts.value, 'Cloud');

    if (mounted && found.isNotEmpty) {
      setState(() => _allMatches = found.take(10).toList());
    }
  }

  @override
  void dispose() {
    _shineCtrl.dispose();
    _countryCtrl.dispose();
    _yearCtrl.dispose();
    _denomCtrl.dispose();
    _colorsCtrl.dispose();
    _subjectCtrl.dispose();
    _textCtrl.dispose();
    _perfCtrl.dispose();
    _printRunCtrl.dispose();
    super.dispose();
  }

  String _capitalizeFirst(String text) {
    final trimmed = text.trim();
    if (trimmed.isEmpty) return trimmed;
    return trimmed[0].toUpperCase() + trimmed.substring(1);
  }

  RarityResult get _liveRarity => RarityService.compute(
    printRun: int.tryParse(_printRunCtrl.text.trim()),
    issueYear: int.tryParse(_yearCtrl.text.trim()),
    condition: _condition,
    variant: _variant,
  );

  String _ordinalDuplicate(int n) {
    if (n % 100 >= 11 && n % 100 <= 13) return '${n}th duplicate';
    switch (n % 10) {
      case 1:
        return '${n}st duplicate';
      case 2:
        return '${n}nd duplicate';
      case 3:
        return '${n}rd duplicate';
      default:
        return '${n}th duplicate';
    }
  }

  bool get _hasMeMatch =>
      widget.args.duplicateStampId != null ||
      _allMatches.any((m) => m.source == 'Me');

  int get _liveScorePreview {
    final prog = ProgressionService.instance.progress.value;
    return ProgressionService.instance.previewCapturePoints(
      current: prog,
      existingPosts: StampStore.posts.value,
      subject: _capitalizeFirst(_subjectCtrl.text),
      category: _category,
      condition: _condition,
      rarityScore: _liveRarity.score,
      isPublic: _isPublic,
      isMergeDuplicate: _hasMeMatch,
    );
  }

  Future<void> _saveAsNew() async {
    setState(() => _saving = true);
    final before = ProgressionService.instance.progress.value;
    final meMatch = _allMatches.where((m) => m.source == 'Me').firstOrNull;
    final mergeId = widget.args.duplicateStampId ?? meMatch?.post.id;
    if (mergeId != null) {
      await StampDb.instance.markDuplicate(
        existingStampId: mergeId,
        inkColor: widget.args.inkColor,
        postageVal: widget.args.postageVal,
        condition: _condition,
      );
      await StampStore.loadFromDb();
      final reward = await ProgressionService.instance.evaluateAfterSave(before);
      // Do NOT re-upload the original image/row on local duplicate merge.
      if (!mounted) return;
      final choice = await showCaptureRewardSheet(context, reward);
      if (!mounted) return;
      if (choice == 'capture') {
        if (context.canPop()) {
          context.pop();
        } else {
          context.push('/stamp-cam');
        }
      } else {
        context.go('/home');
      }
      return;
    }

    final cloudCount = _allMatches.where((m) => m.source == 'Cloud').length;
    final effectiveVariant =
        cloudCount > 0 ? _ordinalDuplicate(cloudCount + 1) : _variant;

    final localStampId = await StampDb.instance.saveNewStamp(
      metadata: {
        'country': _countryCtrl.text.trim(),
        'year': _yearCtrl.text.trim(),
        'denomination': _denomCtrl.text.trim(),
        'print_run': _printRunCtrl.text.trim(),
        'colors': _colorsCtrl.text.trim(),
        'subject': _capitalizeFirst(_subjectCtrl.text),
        'visible_text': _textCtrl.text.trim(),
        'perforation': _perfCtrl.text.trim(),
        'condition': _condition,
        'category': _category,
        'variant': effectiveVariant,
        'style_id': _styleId,
        'texture_id': _textureId,
      },
      imagePath: widget.args.imagePath,
      rawDescription: _capitalizeFirst(widget.args.rawDescription),
      embedding: widget.args.embedding,
      inkColor: widget.args.inkColor,
      postageVal: widget.args.postageVal,
      phash: widget.args.phash,
      isPublic: _isPublic,
    );
    await StampStore.loadFromDb();
    final reward = await ProgressionService.instance.evaluateAfterSave(before);
    try {
      final uploaded = await CloudStampService.instance.uploadStamp(
        localImagePath: widget.args.imagePath,
        metadata: {
          'country': _countryCtrl.text.trim(),
          'year': _yearCtrl.text.trim(),
          'denomination': _denomCtrl.text.trim(),
          'colors': _colorsCtrl.text.trim(),
          'subject': _capitalizeFirst(_subjectCtrl.text),
          'condition': _condition,
          'category': _category,
          'style_id': _styleId,
          'texture_id': _textureId,
        },
        rawDescription: _capitalizeFirst(widget.args.rawDescription),
        phash: widget.args.phash,
        rarityScore: _liveRarity.score,
        isPublic: _isPublic,
      );
      if (uploaded.cloudId != null) {
        await StampDb.instance.markStampSynced(
          localStampId: localStampId,
          cloudId: uploaded.cloudId!,
          clientKey: uploaded.clientKey,
        );
        await StampStore.loadFromDb();
      }
    } catch (_) {}
    unawaited(CloudStampService.instance.syncMyProgression(reward.after));
    if (_isPublic) {
      unawaited(
        CloudStampService.instance.fetchLeaderboard(forceRefresh: true),
      );
    }
    if (!mounted) return;
    final choice = await showCaptureRewardSheet(context, reward);
    if (!mounted) return;
    if (choice == 'capture') {
      if (context.canPop()) {
        context.pop();
      } else {
        context.push('/stamp-cam');
      }
    } else {
      context.go('/home');
    }
  }

  @override
  Widget build(BuildContext context) {
    final band = widget.args.similarityBand;

    return Scaffold(
      backgroundColor: const Color(0xFFF7F6F2),
      appBar: AppBar(
        backgroundColor: const Color(0xFFF7F6F2),
        foregroundColor: const Color(0xFF1A1A1A),
        elevation: 0,
        title: const Text(
          'Review Stamp',
          style: TextStyle(fontFamily: 'serif', fontStyle: FontStyle.italic),
        ),
      ),
      body: SingleChildScrollView(
        padding: const EdgeInsets.fromLTRB(16, 16, 16, 24),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Center(
              child: GestureDetector(
                onPanUpdate: (details) {
                  setState(() {
                    _rotY = (_rotY + details.delta.dx * 0.01).clamp(-0.45, 0.45);
                    _rotX = (_rotX - details.delta.dy * 0.01).clamp(-0.35, 0.35);
                  });
                },
                onPanEnd: (_) {
                  setState(() {
                    _rotX = 0.04;
                    _rotY = -0.08;
                  });
                },
                child: AnimatedBuilder(
                  animation: _shineCtrl,
                  builder: (context, child) {
                    final phase = _shineCtrl.value * 2 * math.pi;
                    final rx = _rotX + math.sin(phase) * 0.025;
                    final ry = _rotY + math.cos(phase) * 0.025;

                    final nx = -math.sin(ry);
                    final ny = math.sin(rx);
                    final nz = math.cos(rx) * math.cos(ry);
                    final lx = math.cos(phase) * 0.45;
                    final ly = -0.35 + math.sin(phase) * 0.25;
                    const lz = 0.85;
                    final hx = lx;
                    final hy = ly;
                    final hz = lz + 1.0;
                    final hLen = math.sqrt(hx * hx + hy * hy + hz * hz);
                    final ndoth =
                        ((nx * hx + ny * hy + nz * hz) / hLen).clamp(0.0, 1.0);
                    final spec = math.pow(ndoth, 18).toDouble();
                    final fresnel =
                        math.pow(1.0 - nz.clamp(0.0, 1.0), 2.0).toDouble();
                    final spotX = (nx - lx) * 1.6;
                    final spotY = (-ny - ly) * 1.6;

                    return Transform(
                      alignment: Alignment.center,
                      transform: Matrix4.identity()
                        ..setEntry(3, 2, 0.0016)
                        ..rotateX(rx)
                        ..rotateY(ry),
                      child: Container(
                        decoration: BoxDecoration(
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.22),
                              blurRadius: 28,
                              offset: Offset(ry * -22, 16),
                            ),
                            BoxShadow(
                              color: const Color(0xFFFFB347)
                                  .withValues(alpha: 0.14 * spec),
                              blurRadius: 24,
                            ),
                          ],
                        ),
                        child: Stack(
                          children: [
                            child!,
                            Positioned.fill(
                              child: IgnorePointer(
                                child: DecoratedBox(
                                  decoration: BoxDecoration(
                                    gradient: RadialGradient(
                                      center: Alignment(
                                        spotX.clamp(-1.2, 1.2),
                                        spotY.clamp(-1.2, 1.2),
                                      ),
                                      radius: 0.95,
                                      colors: [
                                        Colors.white.withValues(
                                          alpha: (0.34 * spec + 0.08 * fresnel)
                                              .clamp(0.0, 0.45),
                                        ),
                                        Colors.white.withValues(
                                          alpha: (0.12 * spec).clamp(0.0, 0.2),
                                        ),
                                        Colors.transparent,
                                      ],
                                      stops: const [0.0, 0.45, 1.0],
                                    ),
                                  ),
                                ),
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                  child: TexturedStamp(
                    width: 196,
                    height: 240,
                    imagePath: widget.args.imagePath,
                    title:
                        _subjectCtrl.text.isEmpty ? 'STAMP' : _subjectCtrl.text,
                    subtitle: _countryCtrl.text,
                    year: _yearCtrl.text,
                    secondary: _denomCtrl.text,
                    styleId: _styleId,
                    textureId: _textureId,
                  ),
                ),
              ),
            ),
            const SizedBox(height: 26),
            const Text(
              'Stamp Details',
              style: TextStyle(
                fontFamily: 'serif',
                fontStyle: FontStyle.italic,
                fontSize: 15,
                color: Color(0xFF1A1A1A),
              ),
            ),
            const SizedBox(height: 8),

            // Unified card: 3D texture filmstrip + manual edits
            Container(
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: const Color(0xFFE0DDD5)),
              ),
              child: Column(
                children: [
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 6,
                    ),
                    child: TextField(
                      controller: _subjectCtrl,
                      textCapitalization: TextCapitalization.sentences,
                      onChanged: (_) => setState(() {}),
                      style: const TextStyle(
                        color: Color(0xFF1A1A1A),
                        fontSize: 14,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Title / Subject',
                        labelStyle: TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                        border: InputBorder.none,
                      ),
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE0DDD5)),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: DropdownButtonFormField<String>(
                      initialValue: _condition,
                      dropdownColor: Colors.white,
                      style: const TextStyle(
                        color: Color(0xFF1A1A1A),
                        fontSize: 14,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Condition',
                        labelStyle: TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                        border: InputBorder.none,
                      ),
                      items: _conditions
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _condition = v);
                      },
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE0DDD5)),
                  Padding(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 4,
                    ),
                    child: DropdownButtonFormField<String>(
                      initialValue: _category,
                      dropdownColor: Colors.white,
                      style: const TextStyle(
                        color: Color(0xFF1A1A1A),
                        fontSize: 14,
                      ),
                      decoration: const InputDecoration(
                        labelText: 'Category',
                        labelStyle: TextStyle(
                          color: Colors.black54,
                          fontSize: 12,
                        ),
                        border: InputBorder.none,
                      ),
                      items: kCollectionCategories
                          .map(
                            (c) => DropdownMenuItem(value: c, child: Text(c)),
                          )
                          .toList(),
                      onChanged: (v) {
                        if (v != null) setState(() => _category = v);
                      },
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE0DDD5)),
                  IntrinsicHeight(
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Expanded(
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 12,
                              vertical: 10,
                            ),
                            decoration: const BoxDecoration(
                              border: Border(
                                right: BorderSide(color: Color(0xFFE0DDD5)),
                              ),
                            ),
                            child: Row(
                              mainAxisAlignment: MainAxisAlignment.spaceBetween,
                              children: [
                                Expanded(
                                  child: Column(
                                    crossAxisAlignment:
                                        CrossAxisAlignment.start,
                                    mainAxisAlignment: MainAxisAlignment.center,
                                    children: [
                                      const Text(
                                        'Public',
                                        style: TextStyle(
                                          color: Color(0xFF1A1A1A),
                                          fontSize: 13.5,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      const SizedBox(height: 2),
                                      Text(
                                        _isPublic ? 'In Explore' : 'Private',
                                        maxLines: 1,
                                        overflow: TextOverflow.ellipsis,
                                        style: const TextStyle(
                                          color: Colors.black54,
                                          fontSize: 11,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                                Switch.adaptive(
                                  value: _isPublic,
                                  activeTrackColor: const Color(0xFF1A1A1A),
                                  onChanged: (v) =>
                                      setState(() => _isPublic = v),
                                ),
                              ],
                            ),
                          ),
                        ),
                        Expanded(
                          child: Builder(
                            builder: (context) {
                              final hasMeMatch =
                                  widget.args.duplicateStampId != null ||
                                  _allMatches.any((m) => m.source == 'Me');
                              final cloudCount = _allMatches
                                  .where((m) => m.source == 'Cloud')
                                  .length;
                              final String dupTitle;
                              final String dupSub;
                              final IconData dupIcon;
                              final Color dupColor;
                              if (hasMeMatch) {
                                dupTitle = 'Merge (Me)';
                                dupSub = 'With your previous';
                                dupIcon = Icons.merge_type_rounded;
                                dupColor = Colors.blue;
                              } else if (cloudCount > 0) {
                                dupTitle = _ordinalDuplicate(cloudCount + 1);
                                dupSub = 'Cloud duplicate';
                                dupIcon = Icons.copy_all_rounded;
                                dupColor = const Color(0xFFFFB347);
                              } else {
                                dupTitle = 'Unique';
                                dupSub = 'No duplicate';
                                dupIcon = Icons.verified_outlined;
                                dupColor = const Color(0xFF2E7D32);
                              }
                              return Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 12,
                                  vertical: 10,
                                ),
                                child: Row(
                                  children: [
                                    Icon(dupIcon, color: dupColor, size: 20),
                                    const SizedBox(width: 8),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        mainAxisAlignment:
                                            MainAxisAlignment.center,
                                        children: [
                                          Text(
                                            dupTitle,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Color(0xFF1A1A1A),
                                              fontSize: 13.5,
                                              fontWeight: FontWeight.w600,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            dupSub,
                                            maxLines: 1,
                                            overflow: TextOverflow.ellipsis,
                                            style: const TextStyle(
                                              color: Colors.black54,
                                              fontSize: 11,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                  ],
                                ),
                              );
                            },
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE0DDD5)),
                  // Live Collector Score Preview Bar
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 14,
                      vertical: 11,
                    ),
                    color: const Color(0xFFFFB347).withValues(alpha: 0.12),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.military_tech_outlined,
                          size: 18,
                          color: Color(0xFF8C5300),
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            _hasMeMatch
                                ? (_isPublic
                                      ? 'Duplicate copy + Public share'
                                      : 'Duplicate copy (private)')
                                : (_isPublic
                                      ? 'Includes +10 Public Share bonus · ${_liveRarity.tier}'
                                      : 'Private archive · toggle Public for +10'),
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 11.5,
                              fontWeight: FontWeight.w600,
                              color: Color(0xFF5A3700),
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 4,
                          ),
                          color: const Color(0xFF1A1A1A),
                          child: Text(
                            'Est. +$_liveScorePreview pts',
                            style: const TextStyle(
                              fontFamily: 'monospace',
                              fontSize: 11,
                              fontWeight: FontWeight.w700,
                              color: Color(0xFFFFB347),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const Divider(height: 1, color: Color(0xFFE0DDD5)),
                  if (_allMatches.isNotEmpty) ...[
                    Padding(
                      padding: const EdgeInsets.fromLTRB(12, 8, 12, 8),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Matched (${_allMatches.length})',
                            style: const TextStyle(
                              color: Colors.black54,
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                          const SizedBox(height: 6),
                          SizedBox(
                            height: 64,
                            child: ListView.separated(
                              scrollDirection: Axis.horizontal,
                              itemCount: _allMatches.length,
                              separatorBuilder: (_, _) =>
                                  const SizedBox(width: 8),
                              itemBuilder: (context, i) {
                                final item = _allMatches[i];
                                final p = item.post;
                                return GestureDetector(
                                  onTap: () => context.push(
                                    '/stamp/${p.id}',
                                    extra: {
                                      'stamp_id': p.id,
                                      'image_path': p.imagePath,
                                      'subject': p.subject,
                                      'country': p.country,
                                      'year': p.year,
                                      'val': p.val,
                                      'style_id': p.styleId,
                                      'texture_id': p.textureId,
                                      'raw_description': p.rawDescription,
                                    },
                                  ),
                                  child: SizedBox(
                                    width: 52,
                                    height: 64,
                                    child: FittedBox(
                                      fit: BoxFit.contain,
                                      child: TexturedStamp(
                                        width: 150,
                                        height: 183,
                                        imagePath: p.imagePath,
                                        title: p.subject.isNotEmpty
                                            ? p.subject
                                            : 'STAMP #${p.id}',
                                        subtitle: p.country,
                                        year: p.year,
                                        secondary: '${p.val}',
                                        styleId: p.styleId,
                                        textureId: p.textureId,
                                      ),
                                    ),
                                  ),
                                );
                              },
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Divider(height: 1, color: Color(0xFFE0DDD5)),
                  ],
                  _TextureFilmstrip(
                    selectedId: _textureId,
                    onSelected: (id) => setState(() => _textureId = id),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Row(
                children: [
                  Expanded(
                    child: FilledButton(
                      style: FilledButton.styleFrom(
                        backgroundColor: const Color(0xFF1A1A1A),
                        foregroundColor: Colors.white,
                        padding: const EdgeInsets.symmetric(vertical: 15),
                        shape: RoundedRectangleBorder(
                          borderRadius: BorderRadius.circular(50),
                        ),
                      ),
                      onPressed: _saving ? null : _saveAsNew,
                      child: Text(
                        _saving
                            ? 'Saving...'
                            : band == 'ask'
                            ? 'Different Variant (Save as New)'
                            : 'Confirm & Save to Collection',
                      ),
                    ),
                  ),
                  const SizedBox(width: 10),
                  GestureDetector(
                    onTap: () => _showOtherInfoDialog(context),
                    child: Container(
                      width: 50,
                      height: 50,
                      decoration: BoxDecoration(
                        color: Colors.white,
                        shape: BoxShape.circle,
                        border: Border.all(color: const Color(0xFFE0DDD5)),
                      ),
                      child: const Icon(
                        Icons.info_outline_rounded,
                        color: Color(0xFF1A1A1A),
                        size: 22,
                      ),
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }

  void _showOtherInfoDialog(BuildContext context) {
    final description = _capitalizeFirst(widget.args.rawDescription);

    showDialog<void>(
      context: context,
      builder: (ctx) => Dialog(
        backgroundColor: const Color(0xFFF7F6F2),
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(16)),
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Row(
                mainAxisAlignment: MainAxisAlignment.spaceBetween,
                children: [
                  const Text(
                    'Description',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontStyle: FontStyle.italic,
                      fontSize: 18,
                      color: Color(0xFF1A1A1A),
                    ),
                  ),
                  IconButton(
                    icon: const Icon(Icons.close, size: 20),
                    onPressed: () => Navigator.of(ctx).pop(),
                    padding: EdgeInsets.zero,
                    constraints: const BoxConstraints(),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Flexible(
                child: SingleChildScrollView(
                  child: Container(
                    width: double.infinity,
                    padding: const EdgeInsets.all(14),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      border: Border.all(color: const Color(0xFFE0DDD5)),
                    ),
                    child: Text(
                      description.isEmpty ? 'No description available.' : description,
                      style: const TextStyle(
                        color: Color(0xFF1A1A1A),
                        fontSize: 13,
                        height: 1.45,
                      ),
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }

}

class _TextureFilmstrip extends StatefulWidget {
  final String selectedId;
  final ValueChanged<String> onSelected;

  const _TextureFilmstrip({required this.selectedId, required this.onSelected});

  @override
  State<_TextureFilmstrip> createState() => _TextureFilmstripState();
}

class _TextureFilmstripState extends State<_TextureFilmstrip>
    with SingleTickerProviderStateMixin {
  late double _pos;
  double _vel = 0.0;
  bool _dragging = false;
  late final Ticker _ticker;
  Duration _lastElapsed = Duration.zero;
  double _pxPerItem = 60.0;

  static const double _vMax = 70.0;

  @override
  void initState() {
    super.initState();
    final idx = kStampTextures.indexWhere((t) => t.id == widget.selectedId);
    _pos = (idx >= 0 ? idx : 0).toDouble();
    _ticker = createTicker(_onTick)..start();
  }

  void _spring(double target, double k, double c, double dt) {
    _vel += (-k * (_pos - target) - c * _vel) * dt;
  }

  void _step(double dt) {
    if (_dragging) return;
    final maxIdx = (kStampTextures.length - 1).toDouble();
    if (_pos < 0) {
      _spring(0, 120, 12, dt);
    } else if (_pos > maxIdx) {
      _spring(maxIdx, 120, 12, dt);
    } else if (_vel.abs() > 2.5) {
      _vel *= math.exp(-2.1 * dt);
    } else {
      _spring(_pos.roundToDouble(), 170, 15, dt);
    }
    _pos += _vel * dt;
  }

  void _onTick(Duration elapsed) {
    final dtRaw = _lastElapsed == Duration.zero
        ? 0.016
        : (elapsed - _lastElapsed).inMicroseconds / 1e6;
    _lastElapsed = elapsed;
    final dt = math.min(0.032, dtRaw <= 0 ? 0.016 : dtRaw);

    final prevPos = _pos;
    for (int k = 0; k < 3; k++) {
      _step(dt / 3);
    }

    if ((_pos - prevPos).abs() > 0.0001) {
      setState(() {});
      final nearest = _pos.round().clamp(0, kStampTextures.length - 1);
      if (kStampTextures[nearest].id != widget.selectedId) {
        widget.onSelected(kStampTextures[nearest].id);
      }
    }
  }

  @override
  void didUpdateWidget(covariant _TextureFilmstrip oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (oldWidget.selectedId != widget.selectedId && !_dragging) {
      final idx = kStampTextures.indexWhere((t) => t.id == widget.selectedId);
      if (idx >= 0 && (idx - _pos).abs() > 0.5) {
        _vel += (idx - _pos) * 8.0;
      }
    }
  }

  @override
  void dispose() {
    _ticker.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return LayoutBuilder(
      builder: (context, constraints) {
        final width = constraints.maxWidth;
        final cardSize = math.max(48.0, width * 0.16);
        final radius = width * 0.55;
        final stepRad = math.asin(((cardSize + 5.0) / radius).clamp(0.0, 0.95));
        final stepDeg = stepRad * 180.0 / math.pi;
        _pxPerItem = cardSize + 5.0;
        final stripHeight = cardSize * 1.25;
        final perspective = 1.0 / (radius * 2.8);

        return SizedBox(
          width: width,
          height: stripHeight,
          child: ClipRect(
            child: GestureDetector(
              behavior: HitTestBehavior.opaque,
              onHorizontalDragStart: (_) {
                _dragging = true;
                _vel = 0.0;
              },
              onHorizontalDragUpdate: (d) {
                setState(() {
                  var next = _pos - d.delta.dx / _pxPerItem;
                  final maxIdx = (kStampTextures.length - 1).toDouble();
                  if (next < 0) {
                    next *= 0.35;
                  } else if (next > maxIdx) {
                    next = maxIdx + (next - maxIdx) * 0.35;
                  }
                  _pos = next;
                });
              },
              onHorizontalDragEnd: (d) {
                _dragging = false;
                final v = -(d.primaryVelocity ?? 0) / _pxPerItem;
                _vel = v.clamp(-_vMax, _vMax);
              },
              onHorizontalDragCancel: () {
                _dragging = false;
              },
              child: Stack(
                alignment: Alignment.center,
                children: [
                  for (final i in (List.generate(kStampTextures.length, (i) => i)
                    ..sort(
                      (a, b) =>
                          (b - _pos).abs().compareTo((a - _pos).abs()),
                    )))
                    _buildFilmItem(
                      index: i,
                      cardSize: cardSize,
                      radius: radius,
                      stepDeg: stepDeg,
                      perspective: perspective,
                    ),
                ],
              ),
            ),
          ),
        );
      },
    );
  }

  Widget _buildFilmItem({
    required int index,
    required double cardSize,
    required double radius,
    required double stepDeg,
    required double perspective,
  }) {
    final angleDeg = (index - _pos) * stepDeg;
    final absDeg = angleDeg.abs();
    if (absDeg > 95) return const SizedBox.shrink();

    final rad = angleDeg * math.pi / 180.0;
    final fade = ((absDeg - 20.0) / 75.0).clamp(0.0, 1.0);
    final isSelected = index == _pos.round();
    final tex = kStampTextures[index];

    final matrix = Matrix4.identity()
      ..setEntry(3, 2, -perspective)
      ..translateByDouble(
        math.sin(rad) * radius,
        0.0,
        math.cos(rad) * radius - radius,
        1.0,
      )
      ..rotateY(rad);

    return Transform(
      alignment: Alignment.center,
      transform: matrix,
      child: GestureDetector(
        onTap: () {
          _dragging = false;
          _vel = (index - _pos) * 10.0;
          widget.onSelected(tex.id);
        },
        child: Container(
          width: cardSize,
          height: cardSize,
          decoration: BoxDecoration(
            color: isSelected
                ? const Color(0xFF1A1A1A)
                : const Color(0xFFF3F1EC),
            borderRadius: BorderRadius.circular(10),
            border: Border.all(
              color: isSelected
                  ? const Color(0xFF1A1A1A)
                  : const Color(0xFFE0DDD5),
            ),
          ),
          clipBehavior: Clip.antiAlias,
          child: Stack(
            alignment: Alignment.center,
            children: [
              Padding(
                padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 6),
                child: Text(
                  tex.name,
                  maxLines: 2,
                  softWrap: true,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontSize: cardSize * 0.16,
                    height: 1.2,
                    fontWeight: FontWeight.w600,
                    color: isSelected ? Colors.white : const Color(0xFF1A1A1A),
                  ),
                ),
              ),
              if (fade > 0)
                IgnorePointer(
                  child: Container(
                    color: Colors.black.withValues(alpha: fade * 0.55),
                  ),
                ),
            ],
          ),
        ),
      ),
    );
  }
}
