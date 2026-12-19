import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:go_router/go_router.dart';
import 'package:hugeicons/hugeicons.dart';
import 'package:image_picker/image_picker.dart';
import 'package:particle_image/particle_image.dart';
import 'package:sefer/services/cloud_stamp_service.dart';
import '../../models/stamp_post.dart';
import '../../widget/stamp_grid/stamp_grid.dart';
import '../../widget/textured_stamp/textured_stamp.dart';

const _bgColor = Color(0xFFF7F6F2);
const _inkColor = Color(0xFF1A1A1A);
const _borderColor = Color(0xFFE0DDD5);

class SearchScreen extends StatefulWidget {
  const SearchScreen({super.key});

  @override
  State<SearchScreen> createState() => _SearchScreenState();
}

class _SearchScreenState extends State<SearchScreen> {
  static const _channel = MethodChannel('com.example.sefer/embedding');
  final _ctrl = TextEditingController();
  final _picker = ImagePicker();

  List<Map<String, dynamic>> _results = [];
  bool _searching = false;
  bool _hasActiveQuery = false;
  String _selectedCategory = 'All';
  Timer? _searchDebounce;

  @override
  void initState() {
    super.initState();
    _searchText('');
  }

  Future<void> _searchText(String q) async {
    final clean = q.trim();
    setState(() {
      _searching = true;
      _hasActiveQuery = clean.isNotEmpty;
    });

    List<Map<String, dynamic>> merged = const [];
    try {
      merged = await CloudStampService.instance.searchPublicStamps(
        query: clean,
        category: _selectedCategory,
        limit: 40,
      );
    } catch (_) {}

    if (mounted) {
      setState(() {
        _results = merged;
        _searching = false;
      });
    }
  }

  Future<void> _searchByPhoto() async {
    final file = await _picker.pickImage(source: ImageSource.gallery);
    if (file == null || !mounted) return;
    HapticFeedback.lightImpact();

    BuildContext? dialogCtx;
    showDialog<void>(
      context: context,
      barrierDismissible: false,
      builder: (ctx) {
        dialogCtx = ctx;
        return _PixelScanDialog(imagePath: file.path);
      },
    );

    final hapticTimer = Timer.periodic(
      const Duration(milliseconds: 280),
      (_) => HapticFeedback.selectionClick(),
    );

    final startedAt = DateTime.now();
    List<Map<String, dynamic>> matchedRows = [];
    try {
      final rawJson = await _channel.invokeMethod<String>('analyzeStamp', {
        'path': file.path,
      });
      if (rawJson != null) {
        jsonDecode(rawJson);
        String queryText = '';
        try {
          final desc = await _channel.invokeMethod<String>('describeImage', {
            'path': file.path,
          });
          const stopWords = {
            'this', 'photo', 'appears', 'show', 'with', 'that', 'from',
            'there', 'which', 'their', 'about', 'shares', 'visual', 'cues',
            'scene', 'framed', 'shot', 'giving', 'moment', 'feel', 'seems',
            'like', 'into', 'onto', 'very', 'some', 'more', 'clearly',
            'captures', 'resting', 'neatly', 'surface', 'indoor', 'space',
          };
          final words = (desc ?? '')
              .toLowerCase()
              .replaceAll(RegExp(r'[^a-z0-9\s]'), ' ')
              .split(RegExp(r'\s+'))
              .where((w) => w.length >= 4 && !stopWords.contains(w))
              .take(4)
              .toList();
          if (words.isNotEmpty) {
            queryText = words.join(' OR ');
          }
        } catch (_) {}

        matchedRows = await CloudStampService.instance.searchPublicStamps(
          query: queryText,
          category: _selectedCategory,
          limit: 20,
        );
      }
    } catch (_) {}

    final elapsed = DateTime.now().difference(startedAt).inMilliseconds;
    if (elapsed < 5000) {
      await Future<void>.delayed(Duration(milliseconds: 5000 - elapsed));
    }

    hapticTimer.cancel();
    HapticFeedback.mediumImpact();

    if (dialogCtx != null && dialogCtx!.mounted) {
      Navigator.of(dialogCtx!).pop();
    }

    if (mounted) {
      setState(() {
        _results = matchedRows;
        _hasActiveQuery = true;
        _searching = false;
      });
    }
  }

  List<Map<String, dynamic>> get _filteredResults {
    if (_selectedCategory == 'All') return _results;
    return _results.where((r) {
      final storedCat = (r['category'] ?? '').toString();
      final cat = kCollectionCategories.contains(storedCat)
          ? storedCat
          : inferCategoryFromDescription(
              '${r['subject'] ?? ''} ${r['raw_description'] ?? ''}',
            );
      return cat == _selectedCategory;
    }).toList();
  }

  @override
  void dispose() {
    _searchDebounce?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final categories = ['All', ...kCollectionCategories];
    final filtered = _filteredResults;

    return Scaffold(
      backgroundColor: _bgColor,
      appBar: AppBar(
        backgroundColor: _bgColor,
        foregroundColor: _inkColor,
        elevation: 0,
        title: const Text(
          'Search',
          style: TextStyle(
            fontFamily: 'serif',
            fontStyle: FontStyle.italic,
          ),
        ),
      ),
      body: Column(
        children: [
          Container(
            height: 44,
              decoration: const BoxDecoration(
                color: Colors.white,
                border: Border(
                  top: BorderSide(color: _borderColor),
                  bottom: BorderSide(color: _borderColor),
                ),
              ),
              child: ListView.builder(
                scrollDirection: Axis.horizontal,
                itemCount: categories.length,
                itemBuilder: (context, i) {
                  final cat = categories[i];
                  final sel = _selectedCategory == cat;
                  return GestureDetector(
                    onTap: () => setState(() => _selectedCategory = cat),
                    child: Container(
                      alignment: Alignment.center,
                      padding: const EdgeInsets.symmetric(horizontal: 16),
                      decoration: BoxDecoration(
                        color: sel ? _inkColor : Colors.white,
                        border: const Border(
                          right: BorderSide(color: _borderColor),
                        ),
                      ),
                      child: Text(
                        cat,
                        style: TextStyle(
                          fontSize: 12.5,
                          fontWeight: sel ? FontWeight.w600 : FontWeight.w500,
                          color: sel ? Colors.white : _inkColor,
                        ),
                      ),
                    ),
                  );
                },
              ),
            ),
          if (_searching)
            const LinearProgressIndicator(
              color: Color(0xFFFFB347),
              backgroundColor: _borderColor,
            ),
          Expanded(
            child: filtered.isEmpty && !_searching
                ? Center(
                    child: Text(
                      'No stamps found.',
                      style: TextStyle(
                        color: _inkColor.withValues(alpha: 0.55),
                      ),
                    ),
                  )
                : GridView.builder(
                    padding: const EdgeInsets.only(bottom: 16),
                    gridDelegate: kStampGridDelegate,
                    itemCount: filtered.length,
                    itemBuilder: (context, i) {
                      final r = filtered[i];
                      final subject = (r['subject'] ?? '').toString();
                      final country = (r['country'] ?? 'Unknown').toString();
                      final year = (r['year'] ?? '').toString();
                      final val = '${r['denomination'] ?? r['postage_val'] ?? 25}';
                      final title = subject.isNotEmpty
                          ? (year.isNotEmpty ? '$subject ($year)' : subject)
                          : 'Stamp #${r['stamp_id']}';

                      final hasQuery = _hasActiveQuery;
                      final Color? cellBg;
                      if (hasQuery && i == 0) {
                        cellBg = const Color(0xFFE67E22).withValues(alpha: 0.22);
                      } else if (hasQuery && i == 1) {
                        cellBg = const Color(0xFFF39C12).withValues(alpha: 0.14);
                      } else if (hasQuery && i == 2) {
                        cellBg = const Color(0xFFFFB347).withValues(alpha: 0.08);
                      } else {
                        cellBg = null;
                      }

                      return StampGridCard(
                        index: i,
                        title: title,
                        imagePath: r['image_path'] as String?,
                        stampTitle: subject.isNotEmpty
                            ? subject
                            : 'STAMP #${r['stamp_id']}',
                        country: country,
                        year: year.isNotEmpty ? year : '-',
                        secondary: val,
                        styleId: r['style_id'] as String?,
                        textureId: r['texture_id'] as String?,
                        backgroundColor: cellBg,
                        onTap: () =>
                            context.push('/stamp/${r['stamp_id']}', extra: r),
                      );
                    },
                  ),
          ),
        ],
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: EdgeInsets.fromLTRB(
            16,
            8,
            16,
            MediaQuery.of(context).viewInsets.bottom + 12,
          ),
          child: Row(
            children: [
              Expanded(
                child: Container(
                  decoration: BoxDecoration(
                    color: Colors.white,
                    borderRadius: BorderRadius.circular(50),
                    border: Border.all(color: _borderColor),
                  ),
                  child: TextField(
                    controller: _ctrl,
                    onSubmitted: _searchText,
                    onChanged: (val) {
                      _searchDebounce?.cancel();
                      _searchDebounce = Timer(
                        const Duration(milliseconds: 350),
                        () => _searchText(val),
                      );
                    },
                    style: const TextStyle(color: _inkColor, fontSize: 14),
                    decoration: InputDecoration(
                      hintText: 'Search country, subject, text...',
                      hintStyle: TextStyle(
                        color: _inkColor.withValues(alpha: 0.45),
                        fontSize: 13.5,
                      ),
                      border: InputBorder.none,
                      contentPadding: const EdgeInsets.symmetric(
                        horizontal: 18,
                        vertical: 13,
                      ),
                      suffixIcon: IconButton(
                        icon: const HugeIcon(
                          icon: HugeIcons.strokeRoundedSearch01,
                          color: _inkColor,
                          size: 20,
                        ),
                        onPressed: () => _searchText(_ctrl.text),
                      ),
                    ),
                  ),
                ),
              ),
              const SizedBox(width: 8),
              GestureDetector(
                onTap: _searchByPhoto,
                child: Container(
                  width: 48,
                  height: 48,
                  decoration: BoxDecoration(
                    color: Colors.white,
                    shape: BoxShape.circle,
                    border: Border.all(color: _borderColor),
                  ),
                  child: const Icon(
                    Icons.image_search_rounded,
                    color: _inkColor,
                    size: 21,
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

class _PixelScanDialog extends StatefulWidget {
  final String imagePath;
  const _PixelScanDialog({required this.imagePath});

  @override
  State<_PixelScanDialog> createState() => _PixelScanDialogState();
}

class _PixelScanDialogState extends State<_PixelScanDialog>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  ui.Image? _uiImage;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 2200),
    )..repeat();
    _decodeImage();
  }

  Future<void> _decodeImage() async {
    try {
      final bytes = await File(widget.imagePath).readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final frame = await codec.getNextFrame();
      if (mounted) setState(() => _uiImage = frame.image);
    } catch (_) {}
  }

  @override
  void dispose() {
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const stampW = 320.0;
    const stampH = 390.0;
    const pad = stampW * 0.095;
    const photoW = stampW - pad * 2;
    const photoH = stampH * 0.60;

    return Dialog.fullscreen(
      backgroundColor: _bgColor,
      child: SafeArea(
        child: Stack(
          fit: StackFit.expand,
          children: [
            // Soft ambient aurora behind the stamp
            AnimatedBuilder(
              animation: _ctrl,
              builder: (context, _) {
                final phase = _ctrl.value * 2 * math.pi;
                return DecoratedBox(
                  decoration: BoxDecoration(
                    gradient: RadialGradient(
                      center: Alignment(
                        math.cos(phase) * 0.3,
                        math.sin(phase) * 0.3,
                      ),
                      radius: 0.9,
                      colors: [
                        const Color(0xFF4285F4).withValues(alpha: 0.16),
                        const Color(0xFFA855F7).withValues(alpha: 0.11),
                        _bgColor,
                      ],
                    ),
                  ),
                );
              },
            ),
            Center(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  const Text(
                    'Visual Search',
                    style: TextStyle(
                      fontFamily: 'serif',
                      fontStyle: FontStyle.italic,
                      fontSize: 22,
                      color: _inkColor,
                    ),
                  ),
                  const SizedBox(height: 22),
                  SizedBox(
                    width: stampW,
                    height: stampH,
                    child: Stack(
                      children: [
                        Container(
                          decoration: BoxDecoration(
                            boxShadow: [
                              BoxShadow(
                                color: Colors.black.withValues(alpha: 0.16),
                                blurRadius: 24,
                                offset: const Offset(0, 12),
                              ),
                            ],
                          ),
                          child: TexturedStamp(
                            width: stampW,
                            height: stampH,
                            imagePath: widget.imagePath,
                            title: 'VISUAL SEARCH',
                            subtitle: 'SCANNING',
                            year: '${DateTime.now().year}',
                            secondary: 'AI',
                          ),
                        ),
                        if (_uiImage != null)
                          Positioned(
                            left: pad,
                            top: pad,
                            width: photoW,
                            height: photoH,
                            child: ClipRRect(
                              borderRadius: BorderRadius.circular(2),
                              child: ParticleImage(
                                image: _uiImage!,
                                width: photoW,
                                height: photoH,
                                config: const ParticleConfig(
                                  imageFit: BoxFit.cover,
                                  drawBackground: false,
                                  backgroundColor: Colors.transparent,
                                  showPointerGlow: false,
                                  sampleGap: 2,
                                  returnSpeed: 0.025,
                                  friction: 0.90,
                                ),
                              ),
                            ),
                          ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 22),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 16,
                      vertical: 8,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(50),
                      border: Border.all(color: _borderColor),
                    ),
                    child: Text(
                      'Searching similar stamps...',
                      style: TextStyle(
                        color: _inkColor.withValues(alpha: 0.72),
                        fontSize: 12.5,
                        fontWeight: FontWeight.w500,
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ],
        ),
      ),
    );
  }
}
