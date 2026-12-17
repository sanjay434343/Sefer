import 'dart:async';
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:go_router/go_router.dart';
import 'package:maplibre_gl/maplibre_gl.dart';

import '../../db/stamp_db.dart';
import '../../models/stamp_post.dart';
import '../../services/cloud_stamp_service.dart';
import '../../widget/stamp_grid/stamp_grid.dart';
import '../../widget/stamp_reveal/stamp_reveal.dart';
import '../../widget/textured_stamp/textured_stamp.dart';

const _k3DMapStyleUrl = 'https://tiles.openfreemap.org/styles/liberty';

class MapScreen extends StatefulWidget {
  const MapScreen({super.key});

  @override
  State<MapScreen> createState() => _MapScreenState();
}

class _MapScreenState extends State<MapScreen> {
  MapLibreMapController? _controller;
  List<({StampPost post, math.Point<double> pt, LatLng target, int stackIndex, int stackTotal})> _markers = [];
  List<StampPost> _dbStamps = [];
  Map<int, double> _distancesMeters = {};
  LatLng? _cachedMyLoc;
  bool _updatingMarkers = false;
  bool _autoDownloaded = false;
  int? _selectedStampId;
  double _sheetExtent = 0.36;
  Timer? _autoCloseTimer;
  bool _programmaticMove = false;
  int _mapMode = 0; // 0 = Nearby, 1 = Me
  bool _isPoppingOut = false;

  @override
  void initState() {
    super.initState();
    _loadFromDb();
    CloudStampService.instance.fetchExplore();
  }

  Future<void> _loadFromDb() async {
    final rows = await StampDb.instance.getUserStampsWithCatalog();
    final loaded = rows.map((r) {
      return StampPost(
        id: r['user_stamp_id'] as int,
        imagePath: r['image_path'] as String?,
        ink: Color(r['ink_color'] as int),
        val: r['postage_val'] as int,
        styleId: (r['style_id'] ?? 'cream_classic').toString(),
        textureId: (r['texture_id'] ?? 'fine_grain').toString(),
        subject: (r['subject'] ?? '').toString(),
        country: (r['country'] ?? 'Unknown').toString(),
        year: (r['year'] ?? '').toString(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        lat: (r['lat'] as num?)?.toDouble(),
        lng: (r['lng'] as num?)?.toDouble(),
        rawDescription: r['raw_description'] as String?,
      );
    }).toList();
    if (mounted) {
      setState(() {
        _dbStamps = loaded;
      });
      await _onStyleLoaded();
    }
  }

  void _clearHighlight() {
    _autoCloseTimer?.cancel();
    _autoCloseTimer = null;
    if (_selectedStampId != null && mounted) {
      setState(() => _selectedStampId = null);
    }
  }

  void _onControllerChanged() {
    final ctrl = _controller;
    if (ctrl == null) return;
    if (!_programmaticMove && ctrl.isCameraMoving && _selectedStampId != null) {
      _clearHighlight();
    }
    _updateMarkerPositions();
  }

  Future<void> _onMapCreated(MapLibreMapController controller) async {
    _controller = controller;
    controller.addListener(_onControllerChanged);
  }

  Future<void> _onStyleLoaded() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    final source = _dbStamps.isNotEmpty ? _dbStamps : StampStore.posts.value;
    final located = source
        .where((p) => p.lat != null && p.lng != null)
        .toList();
    if (located.isNotEmpty) {
      final first = located.first;
      await ctrl.animateCamera(
        CameraUpdate.newCameraPosition(
          CameraPosition(
            target: LatLng(first.lat!, first.lng!),
            zoom: 15.8,
            tilt: 58.0,
            bearing: -15.0,
          ),
        ),
      );
    }
    try {
      _cachedMyLoc = await ctrl.requestMyLocationLatLng();
    } catch (_) {}
    await _updateMarkerPositions();
    if (!_autoDownloaded) {
      _autoDownloaded = true;
      _downloadLocalMap();
    }
  }

  Future<void> _updateMarkerPositions() async {
    final ctrl = _controller;
    if (ctrl == null || !mounted || _updatingMarkers) return;
    _updatingMarkers = true;
    try {
      final source = _mapMode == 0
          ? CloudStampService.instance.explorePosts.value
          : (_dbStamps.isNotEmpty ? _dbStamps : StampStore.posts.value);
      if (source.isEmpty) {
        if (_markers.isNotEmpty && mounted) {
          setState(() => _markers = []);
        }
        return;
      }
      final myLoc = _cachedMyLoc;

      final raw = <({StampPost post, math.Point<double> pt, LatLng target})>[];
      final nextDistances = <int, double>{};
      final refLoc = myLoc ?? ctrl.cameraPosition?.target;
      for (final p in source) {
        LatLng? target;
        if (p.lat != null && p.lng != null) {
          target = LatLng(p.lat!, p.lng!);
        } else if (myLoc != null) {
          target = myLoc;
        }
        if (target == null) continue;
        if (refLoc != null) {
          nextDistances[p.id] = _haversineMeters(refLoc, target);
        }
        try {
          final pt = await ctrl.toScreenLocation(target);
          raw.add((
            post: p,
            pt: math.Point<double>(pt.x.toDouble(), pt.y.toDouble()),
            target: target,
          ));
        } catch (_) {}
      }

      // Group markers at the same screen location into behind-by-behind stacks
      final assigned = List<bool>.filled(raw.length, false);
      final next = <({StampPost post, math.Point<double> pt, LatLng target, int stackIndex, int stackTotal})>[];
      for (int i = 0; i < raw.length; i++) {
        if (assigned[i]) continue;
        final group = <int>[i];
        assigned[i] = true;
        for (int j = i + 1; j < raw.length; j++) {
          if (assigned[j]) continue;
          final dx = (raw[i].pt.x - raw[j].pt.x).abs();
          final dy = (raw[i].pt.y - raw[j].pt.y).abs();
          if (dx < 48 && dy < 48) {
            group.add(j);
            assigned[j] = true;
          }
        }
        final total = group.length;
        for (int k = 0; k < total; k++) {
          final item = raw[group[k]];
          next.add((
            post: item.post,
            pt: item.pt,
            target: item.target,
            stackIndex: k,
            stackTotal: total,
          ));
        }
      }
      if (mounted) {
        setState(() {
          _markers = next;
          _distancesMeters = nextDistances;
        });
      }
    } finally {
      _updatingMarkers = false;
    }
  }

  double _haversineMeters(LatLng a, LatLng b) {
    const r = 6371000.0;
    final dLat = (b.latitude - a.latitude) * math.pi / 180.0;
    final dLon = (b.longitude - a.longitude) * math.pi / 180.0;
    final lat1 = a.latitude * math.pi / 180.0;
    final lat2 = b.latitude * math.pi / 180.0;
    final h =
        math.sin(dLat / 2) * math.sin(dLat / 2) +
        math.cos(lat1) *
            math.cos(lat2) *
            math.sin(dLon / 2) *
            math.sin(dLon / 2);
    return 2 * r * math.atan2(math.sqrt(h), math.sqrt(1 - h));
  }

  String _formatDistance(int stampId) {
    final d = _distancesMeters[stampId];
    if (d == null) return 'Nearby';
    if (d < 50) return 'Here';
    if (d < 1000) return '${d.round()} m away';
    return '${(d / 1000).toStringAsFixed(1)} km away';
  }

  void _openDetail(StampPost post) {
    context.push(
      '/stamp/${post.id}',
      extra: {
        'stamp_id': post.id,
        'image_path': post.imagePath,
        'subject': post.subject.isNotEmpty ? post.subject : 'Stamp #${post.id}',
        'country': post.country,
        'year': post.year.isNotEmpty ? post.year : '${post.createdAt.year}',
        'denomination': '${post.val}¢',
        'style_id': post.styleId,
        'texture_id': post.textureId,
        'raw_description': post.rawDescription,
      },
    );
  }

  Future<void> _flyToStamp(StampPost post) async {
    _autoCloseTimer?.cancel();
    setState(() => _selectedStampId = post.id);
    _autoCloseTimer = Timer(const Duration(seconds: 5), _clearHighlight);
    final ctrl = _controller;
    if (ctrl == null) return;
    LatLng? target;
    for (final m in _markers) {
      if (m.post.id == post.id) {
        target = m.target;
        break;
      }
    }
    target ??= (post.lat != null && post.lng != null)
        ? LatLng(post.lat!, post.lng!)
        : null;
    if (target != null) {
      _programmaticMove = true;
      try {
        await ctrl.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: target, zoom: 16.4, tilt: 58.0, bearing: 12.0),
          ),
        );
      } finally {
        _programmaticMove = false;
      }
      await _updateMarkerPositions();
    }
  }

  Future<void> _downloadLocalMap() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    final center = _cachedMyLoc ??
        ctrl.cameraPosition?.target ??
        const LatLng(20.5937, 78.9629);

    const delta = 0.08;
    final bounds = LatLngBounds(
      southwest: LatLng(center.latitude - delta, center.longitude - delta),
      northeast: LatLng(center.latitude + delta, center.longitude + delta),
    );

    try {
      await downloadOfflineRegion(
        OfflineRegionDefinition(
          bounds: bounds,
          mapStyleUrl: _k3DMapStyleUrl,
          minZoom: 10,
          maxZoom: 16,
        ),
        metadata: {'name': 'local_area'},
      );
    } catch (_) {}
  }

  Future<void> _goToMyLocation() async {
    final ctrl = _controller;
    if (ctrl == null) return;
    try {
      final loc = await ctrl.requestMyLocationLatLng();
      if (loc != null) {
        _cachedMyLoc = loc;
        await ctrl.animateCamera(
          CameraUpdate.newCameraPosition(
            CameraPosition(target: loc, zoom: 16.0, tilt: 58.0, bearing: 0.0),
          ),
        );
      }
    } catch (_) {}
  }

  Future<void> _switchMapMode(int mode) async {
    if (_mapMode == mode) return;
    _clearHighlight();
    if (_markers.isNotEmpty) {
      setState(() => _isPoppingOut = true);
      await Future.delayed(const Duration(milliseconds: 210));
      if (!mounted) return;
    }
    setState(() {
      _mapMode = mode;
      _isPoppingOut = false;
      _markers = [];
    });
    await _updateMarkerPositions();
  }

  @override
  void dispose() {
    _autoCloseTimer?.cancel();
    _controller?.removeListener(_onControllerChanged);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final dpr = MediaQuery.of(context).devicePixelRatio;
    final topPad = MediaQuery.of(context).padding.top;
    final bottomPad = MediaQuery.of(context).padding.bottom;
    const bgColor = Color(0xFFF7F6F2);
    const inkColor = Color(0xFF1A1A1A);
    const gridLine = Color(0xFFE0DDD5);

    return Scaffold(
      backgroundColor: bgColor,
      body: ValueListenableBuilder<List<StampPost>>(
        valueListenable: StampStore.posts,
        builder: (context, posts, _) {
          final rawSource = _mapMode == 0
              ? CloudStampService.instance.explorePosts.value
              : (_dbStamps.isNotEmpty ? _dbStamps : posts);
          final source = List<StampPost>.from(rawSource)
            ..sort((a, b) {
              if (_mapMode == 0) {
                final da = _distancesMeters[a.id] ?? double.infinity;
                final db = _distancesMeters[b.id] ?? double.infinity;
                final distCmp = da.compareTo(db);
                if (distCmp != 0) return distCmp;
              }
              return b.createdAt.compareTo(a.createdAt);
            });
          final fullScreenT = ((_sheetExtent - 0.82) / 0.18).clamp(0.0, 1.0);

          return Stack(
            fit: StackFit.expand,
            children: [
              Listener(
                onPointerDown: (_) {
                  if (_selectedStampId != null) _clearHighlight();
                },
                onPointerMove: (_) {
                  if (_selectedStampId != null) _clearHighlight();
                },
                child: MapLibreMap(
                  styleString: _k3DMapStyleUrl,
                  initialCameraPosition: const CameraPosition(
                    target: LatLng(20.5937, 78.9629),
                    zoom: 15.8,
                    tilt: 58.0,
                    bearing: -15.0,
                  ),
                  tiltGesturesEnabled: true,
                  rotateGesturesEnabled: true,
                  trackCameraPosition: true,
                  onMapCreated: _onMapCreated,
                  onStyleLoadedCallback: _onStyleLoaded,
                  onMapClick: (_, _) => _clearHighlight(),
                  onCameraIdle: _updateMarkerPositions,
                  myLocationEnabled: true,
                  myLocationTrackingMode: MyLocationTrackingMode.tracking,
                  myLocationRenderMode: MyLocationRenderMode.normal,
                  compassEnabled: false,
                ),
              ),

              // Stamp markers projected onto the 3D map (hero-like expand to 150x150 + Open button)
              ...(() {
                final ordered = List.of(_markers)
                  ..sort((a, b) {
                    final aSel = a.post.id == _selectedStampId ? 1 : 0;
                    final bSel = b.post.id == _selectedStampId ? 1 : 0;
                    if (aSel != bSel) return aSel.compareTo(bSel);
                    // Draw behind-stamps (higher stackIndex) first, front (0) last
                    return b.stackIndex.compareTo(a.stackIndex);
                  });
                return ordered.asMap().entries.map((entry) {
                  final idx = entry.key;
                  final m = entry.value;
                  final selected = m.post.id == _selectedStampId;
                  final hasSelection = _selectedStampId != null;
                  final stackLayer = m.stackIndex.clamp(0, 4);
                  final stackDx = selected ? 0.0 : stackLayer * 5.5;
                  final stackDy = selected ? 0.0 : -stackLayer * 4.0;
                  const boxW = 150.0;
                  const boxH = 230.0;

                  return AnimatedPositioned(
                    key: ValueKey('marker_${_mapMode}_${m.post.id}'),
                    duration: const Duration(milliseconds: 220),
                    curve: Curves.easeOutCubic,
                    left: m.pt.x / dpr - boxW / 2 + stackDx,
                    top: m.pt.y / dpr - boxH + stackDy,
                    width: boxW,
                    height: boxH,
                    child: Align(
                      alignment: Alignment.bottomCenter,
                      child: _MapMarkerPop(
                        visible: !_isPoppingOut,
                        delay: Duration(milliseconds: (idx * 55).clamp(0, 450)),
                        child: TweenAnimationBuilder<double>(
                        tween: Tween<double>(end: selected ? 1.0 : 0.0),
                        duration: const Duration(milliseconds: 360),
                        curve: Curves.easeOutCubic,
                        builder: (context, t, _) {
                          final w = 48.0 + (150.0 - 48.0) * t;
                          final h = 58.0 + (183.0 - 58.0) * t;

                          return AnimatedOpacity(
                            duration: const Duration(milliseconds: 240),
                            curve: Curves.easeOut,
                            opacity: (hasSelection && !selected) ? 0.35 : 1.0,
                            child: Column(
                              mainAxisSize: MainAxisSize.min,
                              children: [
                                if (t > 0.05)
                                  Opacity(
                                    opacity: t.clamp(0.0, 1.0),
                                    child: Transform.translate(
                                      offset: Offset(0, (1 - t) * 10),
                                      child: Padding(
                                        padding: const EdgeInsets.only(
                                          bottom: 8,
                                        ),
                                        child: GestureDetector(
                                          onTap: () => _openDetail(m.post),
                                          child: Container(
                                            padding: const EdgeInsets.symmetric(
                                              horizontal: 14,
                                              vertical: 7,
                                            ),
                                            decoration: BoxDecoration(
                                              color: const Color(0xFF1A1A1A),
                                              borderRadius:
                                                  BorderRadius.circular(50),
                                              boxShadow: [
                                                BoxShadow(
                                                  color: Colors.black
                                                      .withValues(alpha: 0.24),
                                                  blurRadius: 10,
                                                  offset: const Offset(0, 3),
                                                ),
                                              ],
                                            ),
                                            child: const Row(
                                              mainAxisSize: MainAxisSize.min,
                                              children: [
                                                Text(
                                                  'Open',
                                                  style: TextStyle(
                                                    color: Colors.white,
                                                    fontSize: 12,
                                                    fontWeight: FontWeight.w600,
                                                  ),
                                                ),
                                                SizedBox(width: 5),
                                                Icon(
                                                  Icons.arrow_forward_rounded,
                                                  size: 14,
                                                  color: Colors.white,
                                                ),
                                              ],
                                            ),
                                          ),
                                        ),
                                      ),
                                    ),
                                  ),
                                GestureDetector(
                                  onTap: () {
                                    if (selected) {
                                      _openDetail(m.post);
                                    } else {
                                      _flyToStamp(m.post);
                                    }
                                  },
                                  child: Container(
                                    width: w,
                                    height: h,
                                    decoration: BoxDecoration(
                                      borderRadius: BorderRadius.circular(4),
                                      boxShadow: [
                                        BoxShadow(
                                          color: Color.lerp(
                                            Colors.black.withValues(
                                              alpha: 0.28,
                                            ),
                                            const Color(
                                              0xFFFFB347,
                                            ).withValues(alpha: 0.55),
                                            t,
                                          )!,
                                          blurRadius: 8 + 16 * t,
                                          offset: Offset(0, 4 + 4 * t),
                                        ),
                                      ],
                                    ),
                                    child: Transform.rotate(
                                      angle: stackLayer * 0.045 * (1 - t),
                                      child: FittedBox(
                                        fit: BoxFit.contain,
                                        child: TexturedStamp(
                                          width: 150,
                                          height: 183,
                                          imagePath: m.post.imagePath,
                                          title: m.post.subject.isNotEmpty
                                              ? m.post.subject
                                              : 'STAMP #${m.post.id}',
                                          subtitle: m.post.country,
                                          year: m.post.year.isNotEmpty
                                              ? m.post.year
                                              : '${m.post.createdAt.year}',
                                          secondary: '${m.post.val}',
                                          styleId: m.post.styleId,
                                          textureId: m.post.textureId,
                                        ),
                                      ),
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
                  );
                });
              })(),

              // Minimal top title + GPS button
              Positioned(
                top: topPad + 12,
                left: 18,
                right: 16,
                child: Row(
                  mainAxisAlignment: MainAxisAlignment.spaceBetween,
                  children: [
                    const Text(
                      'Map',
                      style: TextStyle(
                        color: inkColor,
                        fontFamily: 'serif',
                        fontStyle: FontStyle.italic,
                        fontSize: 22,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.all(4),
                      decoration: BoxDecoration(
                        color: const Color(0xFFF3F1EC),
                        borderRadius: BorderRadius.circular(50),
                        border: Border.all(color: gridLine),
                      ),
                      child: Row(
                        mainAxisSize: MainAxisSize.min,
                        children: [
                          for (final entry in [(0, 'Nearby'), (1, 'Myself')])
                            GestureDetector(
                              onTap: () => _switchMapMode(entry.$1),
                              child: AnimatedContainer(
                                duration: const Duration(milliseconds: 180),
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 16,
                                  vertical: 6,
                                ),
                                decoration: BoxDecoration(
                                  color: _mapMode == entry.$1
                                      ? Colors.white
                                      : Colors.transparent,
                                  borderRadius: BorderRadius.circular(50),
                                  border: _mapMode == entry.$1
                                      ? Border.all(color: gridLine)
                                      : null,
                                ),
                                child: Text(
                                  entry.$2,
                                  style: TextStyle(
                                    color: _mapMode == entry.$1
                                        ? inkColor
                                        : inkColor.withValues(alpha: 0.55),
                                    fontSize: 13,
                                    fontWeight: _mapMode == entry.$1
                                        ? FontWeight.w600
                                        : FontWeight.w500,
                                  ),
                                ),
                              ),
                            ),
                        ],
                      ),
                    ),
                    GestureDetector(
                      onTap: _goToMyLocation,
                      child: Container(
                        width: 40,
                        height: 40,
                        decoration: BoxDecoration(
                          color: Colors.white,
                          shape: BoxShape.circle,
                          border: Border.all(color: gridLine),
                          boxShadow: [
                            BoxShadow(
                              color: Colors.black.withValues(alpha: 0.08),
                              blurRadius: 6,
                              offset: const Offset(0, 2),
                            ),
                          ],
                        ),
                        child: const Icon(
                          Icons.my_location_rounded,
                          size: 20,
                          color: inkColor,
                        ),
                      ),
                    ),
                  ],
                ),
              ),

              // Seamlessly faded grid sheet merging with the map (drags to full screen)
              NotificationListener<DraggableScrollableNotification>(
                  onNotification: (n) {
                    if ((n.extent - _sheetExtent).abs() > 0.005) {
                      setState(() => _sheetExtent = n.extent);
                    }
                    return false;
                  },
                  child: DraggableScrollableSheet(
                    initialChildSize: 0.36,
                    minChildSize: 0.14,
                    maxChildSize: 1.0,
                    snap: true,
                    snapSizes: const [0.14, 0.36, 1.0],
                    builder: (context, scrollCtrl) {
                      return Container(
                        decoration: BoxDecoration(
                          gradient: LinearGradient(
                            begin: Alignment.topCenter,
                            end: Alignment.bottomCenter,
                            stops: const [0.0, 0.18, 1.0],
                            colors: [
                              bgColor.withValues(alpha: fullScreenT),
                              bgColor.withValues(
                                alpha: 0.94 + 0.06 * fullScreenT,
                              ),
                              bgColor,
                            ],
                          ),
                        ),
                        child: CustomScrollView(
                          controller: scrollCtrl,
                          slivers: [
                            SliverToBoxAdapter(
                              child: Padding(
                                padding: EdgeInsets.only(
                                  top: 12 + topPad * fullScreenT,
                                  bottom: 10,
                                ),
                                child: Center(
                                  child: Container(
                                    width: 36,
                                    height: 4,
                                    decoration: BoxDecoration(
                                      color: inkColor.withValues(alpha: 0.22),
                                      borderRadius: BorderRadius.circular(50),
                                    ),
                                  ),
                                ),
                              ),
                            ),
                            SliverPadding(
                              padding: EdgeInsets.only(bottom: bottomPad + 108),
                              sliver: source.isEmpty
                                  ? SliverToBoxAdapter(
                                      child: StampReveal(
                                        index: 0,
                                        child: Padding(
                                          padding: const EdgeInsets.symmetric(
                                            vertical: 32,
                                            horizontal: 24,
                                          ),
                                          child: Column(
                                            mainAxisSize: MainAxisSize.min,
                                            children: [
                                              const _AnimatedMapEmptyIcon(),
                                              const SizedBox(height: 16),
                                              Text(
                                                _mapMode == 0
                                                    ? 'Nearby is quiet'
                                                    : 'No stamps yet',
                                                style: const TextStyle(
                                                  fontFamily: 'serif',
                                                  fontStyle: FontStyle.italic,
                                                  fontSize: 18,
                                                  color: inkColor,
                                                ),
                                              ),
                                              const SizedBox(height: 6),
                                              Text(
                                                _mapMode == 0
                                                    ? 'No public stamps from others nearby.'
                                                    : 'Capture a stamp to see it on the map.',
                                                textAlign: TextAlign.center,
                                                style: TextStyle(
                                                  color: inkColor.withValues(
                                                    alpha: 0.55,
                                                  ),
                                                  fontSize: 13,
                                                ),
                                              ),
                                            ],
                                          ),
                                        ),
                                      ),
                                    )
                                  : SliverGrid(
                                gridDelegate: kStampGridDelegate,
                                delegate: SliverChildBuilderDelegate((
                                  context,
                                  i,
                                ) {
                                  final p = source[i];
                                  final selected = p.id == _selectedStampId;
                                  final year = p.year.isNotEmpty
                                      ? p.year
                                      : '${p.createdAt.year}';
                                  final title = p.subject.isNotEmpty
                                      ? '${p.subject} ($year)'
                                      : 'Stamp #${p.id} ($year)';
                                  return Stack(
                                    children: [
                                      StampGridCard(
                                        index: i,
                                        title: title,
                                        imagePath: p.imagePath,
                                        stampTitle: p.subject.isNotEmpty
                                            ? p.subject
                                            : 'STAMP #${p.id}',
                                        country: p.country,
                                        year: year,
                                        secondary: '${p.val}',
                                        styleId: p.styleId,
                                        textureId: p.textureId,
                                        bottomLabel: _formatDistance(p.id),
                                        liked: p.liked,
                                        likeCount: p.likeCount,
                                        onLikeTap: () {
                                          setState(() {
                                            p.liked = !p.liked;
                                            p.likeCount = (p.likeCount +
                                                    (p.liked ? 1 : -1))
                                                .clamp(0, 999999);
                                          });
                                          StampStore.update();
                                          CloudStampService.instance.toggleLike(
                                            p.id,
                                            p.liked,
                                          );
                                        },
                                        onDoubleTap: () {
                                          setState(() {
                                            p.liked = !p.liked;
                                            p.likeCount = (p.likeCount +
                                                    (p.liked ? 1 : -1))
                                                .clamp(0, 999999);
                                          });
                                          StampStore.update();
                                          CloudStampService.instance.toggleLike(
                                            p.id,
                                            p.liked,
                                          );
                                        },
                                        backgroundColor: selected
                                            ? const Color(0xFFFFB347)
                                                  .withValues(alpha: 0.12)
                                            : null,
                                        onTap: () {
                                          if (selected) {
                                            _clearHighlight();
                                          } else {
                                            _flyToStamp(p);
                                          }
                                        },
                                      ),
                                      if (selected)
                                        Positioned(
                                          left: 0,
                                          right: 0,
                                          bottom: 10,
                                          child: Center(
                                            child: GestureDetector(
                                            onTap: () => _openDetail(p),
                                            child: Container(
                                              padding:
                                                  const EdgeInsets.symmetric(
                                                    horizontal: 10,
                                                    vertical: 5,
                                                  ),
                                              decoration: BoxDecoration(
                                                color: const Color(0xFF1A1A1A),
                                                borderRadius:
                                                    BorderRadius.circular(50),
                                                boxShadow: [
                                                  BoxShadow(
                                                    color: Colors.black
                                                        .withValues(
                                                          alpha: 0.22,
                                                        ),
                                                    blurRadius: 8,
                                                    offset: const Offset(0, 2),
                                                  ),
                                                ],
                                              ),
                                              child: const Row(
                                                mainAxisSize: MainAxisSize.min,
                                                children: [
                                                  Text(
                                                    'Open',
                                                    style: TextStyle(
                                                      color: Colors.white,
                                                      fontSize: 11,
                                                      fontWeight:
                                                          FontWeight.w600,
                                                    ),
                                                  ),
                                                  SizedBox(width: 4),
                                                  Icon(
                                                    Icons.arrow_forward_rounded,
                                                    size: 12,
                                                    color: Colors.white,
                                                  ),
                                                ],
                                              ),
                                            ),
                                          ),
                                          ),
                                        ),
                                    ],
                                  );
                                }, childCount: source.length),
                              ),
                            ),
                          ],
                        ),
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

class _AnimatedMapEmptyIcon extends StatefulWidget {
  const _AnimatedMapEmptyIcon();

  @override
  State<_AnimatedMapEmptyIcon> createState() => _AnimatedMapEmptyIconState();
}

class _AnimatedMapEmptyIconState extends State<_AnimatedMapEmptyIcon>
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
          color: const Color(0xFF1A1A1A).withValues(alpha: 0.6),
        ),
      ),
    );
  }
}

class _MapMarkerPop extends StatefulWidget {
  final bool visible;
  final Duration delay;
  final Widget child;

  const _MapMarkerPop({
    required this.visible,
    required this.delay,
    required this.child,
  });

  @override
  State<_MapMarkerPop> createState() => _MapMarkerPopState();
}

class _MapMarkerPopState extends State<_MapMarkerPop>
    with SingleTickerProviderStateMixin {
  late final AnimationController _ctrl;
  late final Animation<double> _scale;
  Timer? _timer;

  @override
  void initState() {
    super.initState();
    _ctrl = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 280),
      reverseDuration: const Duration(milliseconds: 190),
    );
    _scale = CurvedAnimation(
      parent: _ctrl,
      curve: Curves.easeOutBack,
      reverseCurve: Curves.easeInBack,
    );
    if (widget.visible) {
      if (widget.delay == Duration.zero) {
        _ctrl.forward();
      } else {
        _timer = Timer(widget.delay, () {
          if (mounted && widget.visible) _ctrl.forward();
        });
      }
    }
  }

  @override
  void didUpdateWidget(covariant _MapMarkerPop oldWidget) {
    super.didUpdateWidget(oldWidget);
    if (widget.visible != oldWidget.visible) {
      _timer?.cancel();
      if (widget.visible) {
        _ctrl.forward();
      } else {
        _ctrl.reverse();
      }
    }
  }

  @override
  void dispose() {
    _timer?.cancel();
    _ctrl.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    return FadeTransition(
      opacity: _ctrl,
      child: ScaleTransition(
        scale: _scale,
        alignment: Alignment.bottomCenter,
        child: widget.child,
      ),
    );
  }
}
