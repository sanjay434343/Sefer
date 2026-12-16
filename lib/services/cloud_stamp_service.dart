import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../models/stamp_post.dart';

/// Cloud sync & caching service backed by Supabase.
///
/// Designed for ultra-low DB read amplification:
/// - In-memory + SharedPreferences TTL cache (5 minutes)
/// - In-flight request deduplication (concurrent callers share 1 query)
/// - Single-query fetch (no N+1) + CDN-cached public image URLs
class CloudStampService {
  CloudStampService._();
  static final CloudStampService instance = CloudStampService._();

  static const _cacheKey = 'cloud_explore_cache_v2';
  static const _cacheTsKey = 'cloud_explore_cache_ts_v2';
  static const _ttlMs = 30 * 60 * 1000; // 30 minutes heavy cache
  static const _pageSize = 20;

  final ValueNotifier<List<StampPost>> explorePosts =
      ValueNotifier<List<StampPost>>([]);

  DateTime? _lastFetch;
  Future<List<StampPost>>? _inFlight;
  bool _loadingMore = false;
  bool hasMoreExplore = true;
  String? _cursorCreatedAt;

  SupabaseClient get _client => Supabase.instance.client;
  User? get currentUser => _client.auth.currentUser;
  bool get isSignedIn => currentUser != null;

  Future<AuthResponse> signUp({
    required String email,
    required String password,
  }) {
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo:
          'https://zfcywffisecdzzszjoxu.supabase.co/functions/v1/confirm-email',
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() => _client.auth.signOut();

  /// Fetches global Explore stamps with 5-min memory + disk TTL cache
  /// and in-flight deduplication.
  Future<List<StampPost>> fetchExplore({bool forceRefresh = false}) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _lastFetch != null &&
        now.difference(_lastFetch!).inMilliseconds < _ttlMs &&
        explorePosts.value.isNotEmpty) {
      return explorePosts.value;
    }

    if (!forceRefresh && _lastFetch == null) {
      final cached = await _loadDiskCache();
      if (cached != null) {
        await _applyCachedLikes(cached);
        explorePosts.value = cached;
        return cached;
      }
    }

    if (_inFlight != null) return _inFlight!;

    _inFlight = _fetchFromNetwork();
    try {
      return await _inFlight!;
    } finally {
      _inFlight = null;
    }
  }

  Future<List<StampPost>> _fetchFromNetwork() async {
    try {
      var q = _client
          .from('stamps')
          .select(
            'id, subject, country, year, denomination, category, colors, '
            'style_id, texture_id, raw_description, image_url, lat, lng, '
            'likes_count, created_at',
          )
          .eq('is_public', true);
      if (currentUser != null) {
        q = q.neq('user_id', currentUser!.id);
      }
      final rows = await q
          .order('created_at', ascending: false)
          .limit(_pageSize);

      final list = (rows as List).map((r) {
        final p = _rowToPost(r);
        p.likeCount = (r['likes_count'] as num?)?.toInt() ?? 0;
        return p;
      }).toList();
      await _applyCachedLikes(list);
      _lastFetch = DateTime.now();
      hasMoreExplore = list.length >= _pageSize;
      _cursorCreatedAt = rows.isNotEmpty
          ? (rows.last['created_at'] ?? '').toString()
          : null;
      explorePosts.value = list;
      await _saveDiskCache(rows);
      syncMyLikeCounts();
      return list;
    } catch (_) {
      return explorePosts.value;
    }
  }

  /// Keyset-paginated next page for Explore (0 offset overhead).
  Future<void> fetchMoreExplore() async {
    if (_loadingMore || !hasMoreExplore || _cursorCreatedAt == null) return;
    _loadingMore = true;
    try {
      var q = _client
          .from('stamps')
          .select(
            'id, subject, country, year, denomination, category, colors, '
            'style_id, texture_id, raw_description, image_url, lat, lng, '
            'likes_count, created_at',
          )
          .eq('is_public', true)
          .lt('created_at', _cursorCreatedAt!);
      if (currentUser != null) {
        q = q.neq('user_id', currentUser!.id);
      }
      final rows = await q
          .order('created_at', ascending: false)
          .limit(_pageSize);

      final more = (rows as List).map((r) => _rowToPost(r)).toList();
      hasMoreExplore = more.length >= _pageSize;
      if (rows.isNotEmpty) {
        _cursorCreatedAt = (rows.last['created_at'] ?? '').toString();
        explorePosts.value = [...explorePosts.value, ...more];
      }
    } catch (_) {
    } finally {
      _loadingMore = false;
    }
  }

  StampPost _rowToPost(Map<String, dynamic> r) {
    final denom = int.tryParse('${r['denomination'] ?? '25'}') ?? 25;
    return StampPost(
      id: (r['id'] as num).toInt(),
      imagePath: (r['image_url'] as String?)?.isNotEmpty == true
          ? r['image_url'] as String
          : null,
      ink: const Color(0xFF1A1A1A),
      val: denom,
      styleId: (r['style_id'] ?? 'cream_classic').toString(),
      textureId: (r['texture_id'] ?? 'fine_grain').toString(),
      subject: (r['subject'] ?? '').toString(),
      country: (r['country'] ?? 'Unknown').toString(),
      year: (r['year'] ?? '').toString(),
      colors: (r['colors'] ?? '').toString(),
      createdAt:
          DateTime.tryParse((r['created_at'] ?? '').toString()) ??
          DateTime.now(),
      lat: (r['lat'] as num?)?.toDouble(),
      lng: (r['lng'] as num?)?.toDouble(),
      rawDescription: r['raw_description'] as String?,
    );
  }

  Future<List<StampPost>?> _loadDiskCache() async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ts = prefs.getInt(_cacheTsKey) ?? 0;
      if (DateTime.now().millisecondsSinceEpoch - ts > _ttlMs) return null;
      final raw = prefs.getString(_cacheKey);
      if (raw == null || raw.isEmpty) return null;
      final decoded = jsonDecode(raw) as List;
      _lastFetch = DateTime.fromMillisecondsSinceEpoch(ts);
      return decoded
          .map((e) => _rowToPost(Map<String, dynamic>.from(e as Map)))
          .toList();
    } catch (_) {
      return null;
    }
  }

  Future<void> _saveDiskCache(List<dynamic> rows) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(_cacheKey, jsonEncode(rows));
      await prefs.setInt(_cacheTsKey, DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Uploads compressed stamp image to Supabase Storage and inserts stamp row.
  Future<void> uploadStamp({
    required String localImagePath,
    required Map<String, dynamic> metadata,
    required String rawDescription,
    String phash = '',
    double? lat,
    double? lng,
    bool isPublic = true,
  }) async {
    final user = currentUser;
    if (user == null) return;

    String imageUrl = '';
    final file = File(localImagePath);
    if (file.existsSync()) {
      final ext = localImagePath.split('.').last.toLowerCase();
      final objectPath =
          '${user.id}/${DateTime.now().millisecondsSinceEpoch}.$ext';
      await _client.storage.from('stamps').upload(objectPath, file);
      imageUrl = _client.storage.from('stamps').getPublicUrl(objectPath);
    }

    await _client.from('stamps').insert({
      'user_id': user.id,
      'subject': (metadata['subject'] ?? '').toString(),
      'country': (metadata['country'] ?? 'Unknown').toString(),
      'year': (metadata['year'] ?? '').toString(),
      'denomination': (metadata['denomination'] ?? '25').toString(),
      'category': (metadata['category'] ?? 'Home').toString(),
      'colors': (metadata['colors'] ?? '').toString(),
      'condition': (metadata['condition'] ?? 'Fine').toString(),
      'style_id': (metadata['style_id'] ?? 'cream_classic').toString(),
      'texture_id': (metadata['texture_id'] ?? 'fine_grain').toString(),
      'raw_description': rawDescription,
      'phash': phash,
      'image_url': imageUrl,
      'lat': lat,
      'lng': lng,
      'is_public': isPublic,
    });
    _lastFetch = null;
  }

  Future<void> _applyCachedLikes(List<StampPost> list) async {
    final user = currentUser;
    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    final raw = prefs.getStringList('liked_stamps_${user.id}') ?? const [];
    final likedIds = raw.map(int.tryParse).whereType<int>().toSet();
    for (final p in list) {
      if (likedIds.contains(p.id)) {
        p.liked = true;
      }
    }
  }

  Future<void> syncMyLikeCounts() async {
    final user = currentUser;
    if (user == null) return;
    try {
      final rows = await _client
          .from('stamps')
          .select('id, subject, likes_count')
          .eq('user_id', user.id);
      final byId = <int, int>{};
      final bySubject = <String, int>{};
      for (final r in (rows as List)) {
        final id = (r['id'] as num?)?.toInt();
        final count = (r['likes_count'] as num?)?.toInt() ?? 0;
        final subj = (r['subject'] ?? '').toString().trim().toLowerCase();
        if (id != null) byId[id] = count;
        if (subj.isNotEmpty) bySubject[subj] = count;
      }
      bool changed = false;
      for (final p in StampStore.posts.value) {
        final c = byId[p.id] ?? bySubject[p.subject.trim().toLowerCase()];
        if (c != null && p.likeCount != c) {
          p.likeCount = c;
          changed = true;
        }
      }
      if (changed) StampStore.update();
    } catch (_) {}
  }

  Future<void> toggleLike(int stampId, bool like) async {
    final user = currentUser;
    // Live-notify all Explore listeners (Home, Map, Detail, etc.)
    final list = explorePosts.value;
    bool changed = false;
    for (final p in list) {
      if (p.id == stampId) {
        if (p.liked != like) {
          p.liked = like;
          p.likeCount = (p.likeCount + (like ? 1 : -1)).clamp(0, 999999);
        }
        changed = true;
        break;
      }
    }
    if (changed) {
      explorePosts.value = List.of(list);
    }

    if (user == null) return;
    final prefs = await SharedPreferences.getInstance();
    final key = 'liked_stamps_${user.id}';
    final current = (prefs.getStringList(key) ?? const []).toSet();
    if (like) {
      current.add('$stampId');
    } else {
      current.remove('$stampId');
    }
    await prefs.setStringList(key, current.toList());

    try {
      if (like) {
        await _client.from('stamp_likes').upsert({
          'user_id': user.id,
          'stamp_id': stampId,
        });
      } else {
        await _client
            .from('stamp_likes')
            .delete()
            .eq('user_id', user.id)
            .eq('stamp_id', stampId);
      }
    } catch (_) {}
  }
}
