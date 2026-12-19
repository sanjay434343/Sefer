import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:shared_preferences/shared_preferences.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../models/stamp_post.dart';
import 'progression_service.dart';
import 'security_service.dart';
import 'supabase_gateway.dart';

/// Ranked collector entry returned by [CloudStampService.fetchLeaderboard].
class LeaderboardEntry {
  final String userId;
  final String name;
  final String username;
  final String avatar;
  final int score;
  final String tier;
  final int stampCount;
  final int uniqueCount;
  final int categoriesCount;
  final int likesCount;
  final int streakDays;
  final int rank;
  final bool isSelf;

  const LeaderboardEntry({
    required this.userId,
    required this.name,
    required this.username,
    required this.avatar,
    required this.score,
    required this.tier,
    required this.stampCount,
    required this.uniqueCount,
    required this.categoriesCount,
    required this.likesCount,
    required this.streakDays,
    required this.rank,
    this.isSelf = false,
  });

  Map<String, dynamic> toJson() => {
    'id': userId,
    'full_name': name,
    'username': username,
    'avatar_url': avatar,
    'public_score': score,
    'tier': tier,
    'stamp_count': stampCount,
    'unique_count': uniqueCount,
    'categories_count': categoriesCount,
    'likes_count': likesCount,
    'streak_days': streakDays,
    'rank': rank,
  };
}

/// High-efficiency Supabase sync, search, leaderboard & caching service.
///
/// Traffic protection layers:
/// - Reads route through [SupabaseGateway] (coalescing, bulkhead, backoff, circuit breaker)
/// - Public Explore & Leaderboard read through Edge CDN (`cached-feed`, `s-maxage=60`)
/// - SWR disk caches (`explore` 30m, `leaderboard` 5m, `profiles` 24h)
/// - Delta sync RPC (`get_my_sync_snapshot`) with 10m cooldown
/// - Idempotent uploads via `client_key` (`UNIQUE (user_id, client_key)`)
/// - Rounded public GPS (~1 km) to prevent home-location leaks
class CloudStampService {
  CloudStampService._();
  static final CloudStampService instance = CloudStampService._();

  static const _exploreTtl = Duration(minutes: 30);
  static const _leaderboardTtl = Duration(minutes: 5);
  static const _profileTtl = Duration(hours: 24);
  static const _collectorPostsTtl = Duration(minutes: 5);
  static const _searchTtl = Duration(minutes: 5);
  static const _syncCooldown = Duration(minutes: 10);
  static const _pageSize = 20;
  static const _maxSearchCacheEntries = 25;

  static const _stampSelectCols =
      'id, user_id, subject, country, year, denomination, category, condition, '
      'colors, style_id, texture_id, raw_description, image_url, lat, lng, '
      'likes_count, rarity_score, created_at';

  String get _exploreCacheKey => 'cloud_explore_cache_v3_${currentUser?.id ?? 'guest'}';
  String get _leaderboardCacheKey => 'cloud_leaderboard_cache_v1';
  String get _profileCacheKey => 'cloud_profiles_cache_v1';
  String get _syncCursorKey => 'cloud_sync_since_v1_${currentUser?.id ?? 'guest'}';

  final ValueNotifier<List<StampPost>> explorePosts =
      ValueNotifier<List<StampPost>>([]);
  final ValueNotifier<bool> isLoadingMoreExplore = ValueNotifier<bool>(false);
  final ValueNotifier<List<LeaderboardEntry>> leaderboard =
      ValueNotifier<List<LeaderboardEntry>>([]);
  final ValueNotifier<int?> myGlobalRank = ValueNotifier<int?>(null);
  final ValueNotifier<bool> isLoadingLeaderboard = ValueNotifier<bool>(false);

  DateTime? _lastExploreFetch;
  DateTime? _lastLeaderboardFetch;
  DateTime? _lastSyncAt;
  bool _loadingMore = false;
  bool hasMoreExplore = true;
  String? _cursorCreatedAt;
  int? _cursorId;
  bool _profilesHydratedFromDisk = false;

  final Map<String, ({Map<String, String> data, DateTime cachedAt})> _profileCache = {};
  final _collectorPostsCache = BoundedLruCache<String, List<StampPost>>(
    maxEntries: 64,
  );
  final _searchCache = BoundedLruCache<String, List<Map<String, dynamic>>>(
    maxEntries: _maxSearchCacheEntries,
  );

  SupabaseClient get _client => Supabase.instance.client;
  User? get currentUser => _client.auth.currentUser;
  bool get isSignedIn => currentUser != null;

  Future<AuthResponse> signUp({
    required String email,
    required String password,
  }) {
    if (!SecurityService.instance.allowAction(
      'auth_signup',
      maxActions: 5,
      window: const Duration(minutes: 1),
    )) {
      throw StateError('Too many signup attempts. Please wait a minute.');
    }
    return _client.auth.signUp(
      email: email.trim(),
      password: password,
      emailRedirectTo: SupabaseConfig.confirmEmailUrl,
    );
  }

  Future<AuthResponse> signIn({
    required String email,
    required String password,
  }) {
    if (!SecurityService.instance.allowAction(
      'auth_signin',
      maxActions: 8,
      window: const Duration(minutes: 1),
    )) {
      throw StateError('Too many sign-in attempts. Please wait a minute.');
    }
    return _client.auth.signInWithPassword(
      email: email.trim(),
      password: password,
    );
  }

  Future<void> signOut() async {
    _profileCache.clear();
    _collectorPostsCache.clear();
    _searchCache.clear();
    _profilesHydratedFromDisk = false;
    _lastExploreFetch = null;
    _lastLeaderboardFetch = null;
    _lastSyncAt = null;
    _cursorCreatedAt = null;
    _cursorId = null;
    explorePosts.value = [];
    leaderboard.value = [];
    myGlobalRank.value = null;
    SecurityService.instance.clearRateLimits();
    SupabaseGateway.instance.clearSessionState();
    await _client.auth.signOut();
  }

  /// Deterministic FNV-1a hex fingerprint for idempotent `client_key` deduplication.
  static String buildClientKey({
    required String userId,
    required String phash,
    required String subject,
    required String localPath,
  }) {
    final seed = phash.trim().isNotEmpty
        ? '$userId|${phash.trim().toLowerCase()}|${subject.trim().toLowerCase()}'
        : '$userId|${localPath.split(RegExp(r'[\\/]')).last}|${subject.trim().toLowerCase()}';
    var hash = 0x811c9dc5;
    for (final unit in seed.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    return 'sk_${hash.toRadixString(16).padLeft(8, '0')}';
  }

  /// Rounds public coordinates to 2 decimals (~1 km) to protect user privacy.
  static double? roundPublicCoord(double? value) {
    if (value == null) return null;
    return (value * 100.0).round() / 100.0;
  }

  /// Fetches JSON from the CDN-cached `cached-feed` Edge Function (`s-maxage=60`).
  Future<Map<String, dynamic>?> _fetchCachedFeed(
    Map<String, String> queryParams,
  ) async {
    final uri = Uri.parse(SupabaseConfig.cachedFeedUrl).replace(
      queryParameters: queryParams,
    );
    final http = HttpClient()..connectionTimeout = const Duration(seconds: 5);
    try {
      final req = await http.getUrl(uri).timeout(const Duration(seconds: 6));
      req.headers.set('apikey', SupabaseConfig.publishableKey);
      req.headers.set('Accept', 'application/json');
      final res = await req.close().timeout(const Duration(seconds: 6));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final body = await res.transform(utf8.decoder).join();
      final decoded = jsonDecode(body);
      if (decoded is Map<String, dynamic>) return decoded;
      return null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }

  /// Fetches global Explore stamps via SWR disk cache + Edge CDN (`cached-feed`)
  /// with automatic PostgREST fallback and request coalescing.
  Future<List<StampPost>> fetchExplore({bool forceRefresh = false}) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _lastExploreFetch != null &&
        now.difference(_lastExploreFetch!) < _exploreTtl &&
        explorePosts.value.isNotEmpty) {
      return explorePosts.value;
    }

    if (!forceRefresh && _lastExploreFetch == null) {
      final cached = await SupabaseGateway.instance.readDiskCache(
        _exploreCacheKey,
        maxAge: _exploreTtl,
      );
      if (cached != null && cached.data is List) {
        final list = _decodeStampRows(cached.data as List);
        await _applyCachedLikes(list);
        if (list.isNotEmpty) {
          explorePosts.value = list;
          if (cached.isFresh) {
            _lastExploreFetch = now;
            return list;
          }
        }
      }
    }

    try {
      return await SupabaseGateway.instance.runRead<List<StampPost>>(
        key: 'explore_page_1',
        onCircuitOpen: () => explorePosts.value,
        action: _fetchExploreNetwork,
      );
    } catch (_) {
      return explorePosts.value;
    }
  }

  Future<List<StampPost>> _fetchExploreNetwork() async {
    List<dynamic>? rawRows;
    bool? hasMoreOverride;
    String? nextCursorTs;
    int? nextCursorId;

    // Layer 2: Edge CDN cache first (0 Postgres hits on cache hit).
    final edge = await _fetchCachedFeed({
      'type': 'explore',
      'limit': '$_pageSize',
    });
    if (edge != null && edge['rows'] is List) {
      rawRows = edge['rows'] as List;
      hasMoreOverride = edge['has_more'] as bool?;
      nextCursorTs = edge['next_cursor_ts']?.toString();
      nextCursorId = (edge['next_cursor_id'] as num?)?.toInt();
    }

    // Fallback: direct PostgREST index-only scan.
    if (rawRows == null) {
      var q = _client
          .from('stamps')
          .select(_stampSelectCols)
          .eq('is_public', true);
      if (currentUser != null) {
        q = q.neq('user_id', currentUser!.id);
      }
      rawRows = await q
          .order('created_at', ascending: false)
          .order('id', ascending: false)
          .limit(_pageSize);
    }

    final myId = currentUser?.id;
    final filteredRows = myId == null
        ? rawRows
        : rawRows
              .where((r) => (r as Map)['user_id']?.toString() != myId)
              .toList();

    final list = _decodeStampRows(filteredRows);
    await _applyCachedLikes(list);
    _lastExploreFetch = DateTime.now();
    hasMoreExplore = hasMoreOverride ?? (rawRows.length >= _pageSize);
    if (nextCursorTs != null) {
      _cursorCreatedAt = nextCursorTs;
      _cursorId = nextCursorId;
    } else if (rawRows.isNotEmpty) {
      final last = rawRows.last as Map;
      _cursorCreatedAt = last['created_at']?.toString();
      _cursorId = (last['id'] as num?)?.toInt();
    } else {
      _cursorCreatedAt = null;
      _cursorId = null;
    }
    explorePosts.value = list;
    await SupabaseGateway.instance.writeDiskCache(_exploreCacheKey, filteredRows);
    return list;
  }

  /// Keyset-paginated next page for Explore using `(created_at, id)` cursor.
  Future<void> fetchMoreExplore() async {
    if (_loadingMore || !hasMoreExplore || _cursorCreatedAt == null) return;
    _loadingMore = true;
    isLoadingMoreExplore.value = true;
    try {
      await SupabaseGateway.instance.runRead<void>(
        key: 'explore_more_${_cursorCreatedAt}_$_cursorId',
        action: () async {
          List<dynamic>? rawRows;
          bool? hasMoreOverride;
          String? nextTs;
          int? nextId;

          final params = <String, String>{
            'type': 'explore',
            'limit': '$_pageSize',
            'cursor_ts': _cursorCreatedAt!,
          };
          if (_cursorId != null) params['cursor_id'] = '$_cursorId';
          final edge = await _fetchCachedFeed(params);
          if (edge != null && edge['rows'] is List) {
            rawRows = edge['rows'] as List;
            hasMoreOverride = edge['has_more'] as bool?;
            nextTs = edge['next_cursor_ts']?.toString();
            nextId = (edge['next_cursor_id'] as num?)?.toInt();
          } else {
            var q = _client
                .from('stamps')
                .select(_stampSelectCols)
                .eq('is_public', true)
                .lt('created_at', _cursorCreatedAt!);
            if (currentUser != null) {
              q = q.neq('user_id', currentUser!.id);
            }
            rawRows = await q
                .order('created_at', ascending: false)
                .order('id', ascending: false)
                .limit(_pageSize);
          }

          final myId = currentUser?.id;
          final filtered = myId == null
              ? rawRows
              : rawRows
                    .where((r) => (r as Map)['user_id']?.toString() != myId)
                    .toList();
          final more = _decodeStampRows(filtered);
          await _applyCachedLikes(more);
          hasMoreExplore = hasMoreOverride ?? (rawRows.length >= _pageSize);
          if (nextTs != null) {
            _cursorCreatedAt = nextTs;
            _cursorId = nextId;
          } else if (rawRows.isNotEmpty) {
            final last = rawRows.last as Map;
            _cursorCreatedAt = last['created_at']?.toString();
            _cursorId = (last['id'] as num?)?.toInt();
          }
          if (more.isNotEmpty) {
            final existingIds = explorePosts.value.map((p) => p.id).toSet();
            final uniqueMore = more.where((p) => !existingIds.contains(p.id)).toList();
            if (uniqueMore.isNotEmpty) {
              explorePosts.value = [...explorePosts.value, ...uniqueMore];
            }
          }
        },
      );
    } catch (_) {
    } finally {
      _loadingMore = false;
      isLoadingMoreExplore.value = false;
    }
  }

  List<StampPost> _decodeStampRows(List<dynamic> rows) {
    return rows.map((e) {
      final r = Map<String, dynamic>.from(e as Map);
      return _rowToPost(r);
    }).toList();
  }

  StampPost _rowToPost(Map<String, dynamic> r) {
    final denom = int.tryParse('${r['denomination'] ?? '25'}') ?? 25;
    final rScore = (r['rarity_score'] as num?)?.toDouble() ?? 50.0;
    return StampPost(
      id: (r['id'] as num).toInt(),
      cloudId: (r['id'] as num).toInt(),
      userId: (r['user_id'] ?? '').toString(),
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
      category: (r['category'] ?? '').toString(),
      condition: (r['condition'] ?? 'Fine').toString(),
      rarityScore: rScore,
      rarityTier: rScore >= 75
          ? 'Very rare'
          : (rScore >= 50
                ? 'Rare'
                : (rScore >= 25 ? 'Uncommon' : 'Common')),
      isPublic: true,
      likeCount: (r['likes_count'] as num?)?.toInt() ?? 0,
      rawDescription: r['raw_description'] as String?,
    );
  }

  /// Idempotently uploads compressed stamp image (WebP/JPEG/PNG <= 200 KB) and
  /// upserts into `stamps` by `(user_id, client_key)`. Returns cloud `id` or `null`.
  Future<({int? cloudId, String clientKey})> uploadStamp({
    required String localImagePath,
    required Map<String, dynamic> metadata,
    required String rawDescription,
    String phash = '',
    String? clientKey,
    double? lat,
    double? lng,
    double rarityScore = 50.0,
    bool isPublic = true,
  }) async {
    final user = currentUser;
    final resolvedKey = clientKey?.trim().isNotEmpty == true
        ? clientKey!.trim()
        : buildClientKey(
            userId: user?.id ?? 'guest',
            phash: phash,
            subject: (metadata['subject'] ?? '').toString(),
            localPath: localImagePath,
          );
    if (user == null) return (cloudId: null, clientKey: resolvedKey);
    if (!SecurityService.instance.allowAction(
      'upload_${user.id}',
      maxActions: 6,
      window: const Duration(seconds: 30),
    )) {
      throw StateError('Upload rate limit reached. Try again in a moment.');
    }

    String imageUrl = '';
    final file = File(localImagePath);
    if (file.existsSync()) {
      final bytes = await file.readAsBytes();
      if (!SecurityService.instance.validateUploadSize(
        bytes.length,
        maxBytes: 200 * 1024,
      )) {
        throw StateError('Image exceeds 200 KB upload limit.');
      }
      final extRaw = localImagePath.split('.').last.toLowerCase();
      final ext = (extRaw == 'webp' || extRaw == 'png' || extRaw == 'jpg' || extRaw == 'jpeg')
          ? (extRaw == 'jpeg' ? 'jpg' : extRaw)
          : 'webp';
      final contentType = switch (ext) {
        'webp' => 'image/webp',
        'png' => 'image/png',
        _ => 'image/jpeg',
      };
      // Deterministic path per client_key prevents orphaned duplicate files.
      final objectPath = '${user.id}/$resolvedKey.$ext';
      if (!SecurityService.instance.validateUploadPath(user.id, objectPath)) {
        throw StateError('Rejected unsafe storage path.');
      }
      await SupabaseGateway.instance.runStorage(
        action: () => _client.storage
            .from(SupabaseConfig.stampsBucket)
            .uploadBinary(
              objectPath,
              bytes,
              fileOptions: FileOptions(
                upsert: true,
                contentType: contentType,
                cacheControl: '31536000',
              ),
            ),
      );
      imageUrl = _client.storage
          .from(SupabaseConfig.stampsBucket)
          .getPublicUrl(objectPath);
    }

    final pubLat = isPublic ? roundPublicCoord(lat) : lat;
    final pubLng = isPublic ? roundPublicCoord(lng) : lng;

    final inserted = await SupabaseGateway.instance.runWrite<Map<String, dynamic>>(
      action: () async {
        final res = await _client
            .from('stamps')
            .upsert(
              {
                'user_id': user.id,
                'client_key': resolvedKey,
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
                'lat': pubLat,
                'lng': pubLng,
                'rarity_score': rarityScore.clamp(0.0, 100.0),
                'is_public': isPublic,
              },
              onConflict: 'user_id,client_key',
            )
            .select('id')
            .single();
        return Map<String, dynamic>.from(res);
      },
    );

    _lastExploreFetch = null;
    _lastLeaderboardFetch = null;
    _searchCache.clear();
    return (cloudId: (inserted['id'] as num?)?.toInt(), clientKey: resolvedKey);
  }

  /// Hydrates disk-cached public profiles once per session.
  Future<void> _ensureProfilesHydrated() async {
    if (_profilesHydratedFromDisk) return;
    _profilesHydratedFromDisk = true;
    final cached = await SupabaseGateway.instance.readDiskCache(
      _profileCacheKey,
      maxAge: _profileTtl,
    );
    if (cached != null && cached.data is Map) {
      final now = DateTime.now();
      (cached.data as Map).forEach((k, v) {
        if (v is Map) {
          _profileCache[k.toString()] = (
            data: {
              'name': (v['name'] ?? '').toString(),
              'username': (v['username'] ?? '').toString(),
              'avatar': (v['avatar'] ?? '').toString(),
            },
            cachedAt: now,
          );
        }
      });
    }
  }

  Future<void> _persistProfilesToDisk() {
    final map = <String, Map<String, String>>{};
    _profileCache.forEach((k, v) => map[k] = v.data);
    return SupabaseGateway.instance.writeDiskCache(_profileCacheKey, map);
  }

  /// Fetches multiple public collector profiles in a single batched `inFilter` query.
  Future<Map<String, Map<String, String>>> fetchPublicProfiles(
    List<String> userIds,
  ) async {
    await _ensureProfilesHydrated();
    final now = DateTime.now();
    final out = <String, Map<String, String>>{};
    final missing = <String>[];

    for (final raw in userIds) {
      final id = raw.trim();
      if (id.isEmpty) continue;
      final hit = _profileCache[id];
      if (hit != null && now.difference(hit.cachedAt) < _profileTtl) {
        out[id] = hit.data;
      } else {
        missing.add(id);
      }
    }

    if (missing.isEmpty) return out;

    try {
      final rows = await SupabaseGateway.instance.runRead<List<dynamic>>(
        key: 'profiles_batch_${missing.toSet().toList()..sort()}',
        action: () => _client
            .from('profiles')
            .select('id, full_name, username, avatar_url')
            .inFilter('id', missing.toSet().toList()),
      );
      for (final r in rows) {
        final uid = (r['id'] ?? '').toString();
        final profile = {
          'name': (r['full_name'] ?? '').toString().trim(),
          'username': (r['username'] ?? '').toString().trim(),
          'avatar': (r['avatar_url'] ?? '').toString().trim(),
        };
        _profileCache[uid] = (data: profile, cachedAt: now);
        out[uid] = profile;
      }
      await _persistProfilesToDisk();
    } catch (_) {}
    return out;
  }

  /// Fetches a single public collector's display profile (memory + 24h disk cached).
  Future<Map<String, String>?> fetchPublicProfile(String userId) async {
    final id = userId.trim();
    if (id.isEmpty) return null;
    final map = await fetchPublicProfiles([id]);
    return map[id];
  }

  Future<void> _applyCachedLikes(List<StampPost> list) async {
    final prefs = await SharedPreferences.getInstance();
    final uid = currentUser?.id ?? 'guest';
    final raw = prefs.getStringList('liked_stamps_$uid') ?? const [];
    final likedIds = raw.map(int.tryParse).whereType<int>().toSet();
    for (final p in list) {
      final keyId = p.cloudId ?? p.id;
      if (likedIds.contains(keyId) || likedIds.contains(p.id)) {
        p.liked = true;
      }
    }
  }

  /// Delta-syncs own stamp `likes_count` and liked IDs in 1 RPC round-trip
  /// with a 10-minute cooldown (no full-table pulls).
  Future<void> syncMyLikeCounts({bool forceRefresh = false}) async {
    await _applyCachedLikes(StampStore.posts.value);
    final user = currentUser;
    if (user == null) {
      StampStore.update();
      return;
    }
    final now = DateTime.now();
    if (!forceRefresh &&
        _lastSyncAt != null &&
        now.difference(_lastSyncAt!) < _syncCooldown) {
      return;
    }
    try {
      final prefs = await SharedPreferences.getInstance();
      final since = forceRefresh ? null : prefs.getString(_syncCursorKey);
      final snapshot = await SupabaseGateway.instance.runRead<dynamic>(
        key: 'my_sync_snapshot_${user.id}',
        action: () => _client.rpc(
          'get_my_sync_snapshot',
          params: {'p_since': since},
        ),
      );
      if (snapshot is! Map) return;

      final serverTime = snapshot['server_time']?.toString();
      final stamps = (snapshot['stamps'] as List?) ?? const [];
      final likedRaw = (snapshot['liked_ids'] as List?) ?? const [];
      final cloudLikedIds = likedRaw
          .map((e) => (e as num?)?.toInt())
          .whereType<int>()
          .toSet();

      final byCloudId = <int, int>{};
      final byClientKey = <String, ({int cloudId, int likes})>{};
      for (final r in stamps) {
        if (r is! Map) continue;
        final cid = (r['id'] as num?)?.toInt();
        final likes = (r['likes_count'] as num?)?.toInt() ?? 0;
        final ckey = (r['client_key'] ?? '').toString();
        if (cid != null) byCloudId[cid] = likes;
        if (cid != null && ckey.isNotEmpty) {
          byClientKey[ckey] = (cloudId: cid, likes: likes);
        }
      }

      bool changed = false;
      for (final p in StampStore.posts.value) {
        final cid = p.cloudId;
        final matchedLikes = (cid != null ? byCloudId[cid] : null) ??
            (p.clientKey != null ? byClientKey[p.clientKey!]?.likes : null);
        if (matchedLikes != null && p.likeCount != matchedLikes) {
          p.likeCount = matchedLikes;
          changed = true;
        }
        final resolvedId = cid ?? p.id;
        if (cloudLikedIds.contains(resolvedId) && !p.liked) {
          p.liked = true;
          changed = true;
        }
      }

      await prefs.setStringList(
        'liked_stamps_${user.id}',
        cloudLikedIds.map((e) => '$e').toList(),
      );
      if (serverTime != null && serverTime.isNotEmpty) {
        await prefs.setString(_syncCursorKey, serverTime);
      }
      _lastSyncAt = now;
      if (changed) {
        StampStore.update();
        await ProgressionService.instance.refresh();
      }
    } catch (_) {}
  }

  /// Cached full-text search using Postgres `search_public_stamps` RPC (GIN index).
  /// Empty query + `All` category reuses cached [explorePosts] (0 DB reads).
  Future<List<Map<String, dynamic>>> searchPublicStamps({
    required String query,
    String category = 'All',
    int limit = 30,
  }) async {
    final clean = SecurityService.instance.sanitizeSearchQuery(query);
    if (clean.isEmpty && category == 'All') {
      final list = explorePosts.value.isNotEmpty
          ? explorePosts.value
          : await fetchExplore();
      SupabaseGateway.instance.recordCacheHit();
      return list.map(_postToSearchRow).toList();
    }

    final cacheKey = '${clean.toLowerCase()}|$category|$limit';
    final cached = _searchCache.get(cacheKey);
    if (cached != null) {
      SupabaseGateway.instance.recordCacheHit();
      return cached;
    }

    if (!SecurityService.instance.allowAction(
      'search',
      maxActions: 25,
      window: const Duration(seconds: 10),
    )) {
      return const [];
    }

    final rows = await SupabaseGateway.instance.runRead<List<dynamic>>(
      key: 'search_$cacheKey',
      onCircuitOpen: () => const [],
      action: () async {
        final res = await _client.rpc(
          'search_public_stamps',
          params: {
            'p_query': clean,
            'p_category': category == 'All' ? null : category,
            'p_limit': limit,
          },
        );
        return (res as List?) ?? const [];
      },
    );

    final mapped = rows.map<Map<String, dynamic>>((raw) {
      final r = Map<String, dynamic>.from(raw as Map);
      return {
        'stamp_id': (r['id'] as num?)?.toInt() ?? 0,
        'user_id': (r['user_id'] ?? '').toString(),
        'image_path': (r['image_url'] ?? '').toString(),
        'subject': (r['subject'] ?? '').toString(),
        'country': (r['country'] ?? 'Unknown').toString(),
        'year': (r['year'] ?? '').toString(),
        'denomination': (r['denomination'] ?? '25').toString(),
        'category': (r['category'] ?? '').toString(),
        'condition': (r['condition'] ?? 'Fine').toString(),
        'colors': (r['colors'] ?? '').toString(),
        'style_id': (r['style_id'] ?? 'cream_classic').toString(),
        'texture_id': (r['texture_id'] ?? 'fine_grain').toString(),
        'raw_description': (r['raw_description'] ?? '').toString(),
        'rarity_score': (r['rarity_score'] as num?)?.toDouble() ?? 50.0,
        'likes_count': (r['likes_count'] as num?)?.toInt() ?? 0,
        'is_explore': true,
      };
    }).toList();

    _searchCache.set(cacheKey, mapped, ttl: _searchTtl);
    return mapped;
  }

  Map<String, dynamic> _postToSearchRow(StampPost p) => {
    'stamp_id': p.cloudId ?? p.id,
    'user_id': p.userId ?? '',
    'image_path': p.imagePath ?? '',
    'subject': p.subject,
    'country': p.country,
    'year': p.year,
    'denomination': '${p.val}',
    'category': p.resolvedCategory,
    'condition': p.condition,
    'colors': p.colors ?? '',
    'style_id': p.styleId,
    'texture_id': p.textureId,
    'raw_description': p.rawDescription ?? '',
    'rarity_score': p.rarityScore,
    'likes_count': p.likeCount,
    'is_explore': true,
  };

  /// Single entry-point to toggle like on any [StampPost] (self or Explore).
  Future<void> toggleLikeForPost(StampPost post) async {
    final nextLiked = !post.liked;
    post.liked = nextLiked;
    post.likeCount = (post.likeCount + (nextLiked ? 1 : -1)).clamp(0, 999999);
    await toggleLike(post.cloudId ?? post.id, nextLiked);
  }

  Future<void> toggleLike(int stampId, bool like) async {
    final list = explorePosts.value;
    bool exploreChanged = false;
    for (final p in list) {
      if ((p.cloudId ?? p.id) == stampId || p.id == stampId) {
        if (p.liked != like) {
          p.liked = like;
          p.likeCount = (p.likeCount + (like ? 1 : -1)).clamp(0, 999999);
        }
        exploreChanged = true;
        break;
      }
    }
    if (exploreChanged) {
      explorePosts.value = List.of(list);
    }

    bool localChanged = false;
    for (final p in StampStore.posts.value) {
      if ((p.cloudId ?? p.id) == stampId || p.id == stampId) {
        if (p.liked != like) {
          p.liked = like;
          p.likeCount = (p.likeCount + (like ? 1 : -1)).clamp(0, 999999);
        }
        localChanged = true;
        break;
      }
    }
    if (localChanged) {
      StampStore.update();
      ProgressionService.instance.refresh();
    }

    final user = currentUser;
    final prefs = await SharedPreferences.getInstance();
    final key = 'liked_stamps_${user?.id ?? 'guest'}';
    final current = (prefs.getStringList(key) ?? const []).toSet();
    if (like) {
      current.add('$stampId');
    } else {
      current.remove('$stampId');
    }
    await prefs.setStringList(key, current.toList());

    if (user == null) return;
    if (!SecurityService.instance.allowAction(
      'like_${user.id}',
      maxActions: 15,
      window: const Duration(seconds: 10),
    )) {
      return;
    }
    try {
      await SupabaseGateway.instance.runWrite<void>(
        action: () async {
          if (like) {
            await _client.from('stamp_likes').upsert({
              'user_id': user.id,
              'stamp_id': stampId,
            }, onConflict: 'user_id,stamp_id');
          } else {
            await _client
                .from('stamp_likes')
                .delete()
                .eq('user_id', user.id)
                .eq('stamp_id', stampId);
          }
        },
      );
      _lastLeaderboardFetch = null;
    } catch (_) {}
  }

  /// No-op write: `public_score`, `tier`, `likes_count`, `streak_days`, and
  /// counts are authoritatively maintained by Postgres triggers on `stamps`
  /// and `stamp_likes`. We only coalesce an optional leaderboard refresh check.
  Future<void> syncMyProgression(CollectorProgress p) async {
    _lastLeaderboardFetch = null;
  }

  /// Fetches a public collector's stamps with 5-minute TTL caching (limit 20).
  Future<List<StampPost>> fetchCollectorPosts(
    String userId, {
    int limit = 20,
  }) async {
    final id = userId.trim();
    if (id.isEmpty) return const [];
    final cached = _collectorPostsCache.get(id);
    if (cached != null) {
      SupabaseGateway.instance.recordCacheHit();
      return cached;
    }
    try {
      final rows = await SupabaseGateway.instance.runRead<List<dynamic>>(
        key: 'collector_posts_${id}_$limit',
        onCircuitOpen: () => const [],
        action: () => _client
            .from('stamps')
            .select(_stampSelectCols)
            .eq('is_public', true)
            .eq('user_id', id)
            .order('created_at', ascending: false)
            .order('id', ascending: false)
            .limit(limit),
      );
      final list = _decodeStampRows(rows);
      await _applyCachedLikes(list);
      _collectorPostsCache.set(id, list, ttl: _collectorPostsTtl);
      return list;
    } catch (_) {
      return explorePosts.value
          .where((p) => (p.userId ?? '').trim() == id)
          .toList();
    }
  }

  /// Fetches global collector rankings via SWR disk cache + Edge CDN
  /// (`cached-feed?type=leaderboard`) with direct Covering Index fallback.
  Future<List<LeaderboardEntry>> fetchLeaderboard({
    bool forceRefresh = false,
  }) async {
    final now = DateTime.now();
    if (!forceRefresh &&
        _lastLeaderboardFetch != null &&
        now.difference(_lastLeaderboardFetch!) < _leaderboardTtl &&
        leaderboard.value.isNotEmpty) {
      return leaderboard.value;
    }

    if (!forceRefresh && _lastLeaderboardFetch == null) {
      final cached = await SupabaseGateway.instance.readDiskCache(
        _leaderboardCacheKey,
        maxAge: _leaderboardTtl,
      );
      if (cached != null && cached.data is List) {
        final entries = _decodeLeaderboardRows(cached.data as List);
        if (entries.isNotEmpty) {
          leaderboard.value = entries;
          myGlobalRank.value = entries.where((e) => e.isSelf).firstOrNull?.rank;
          if (cached.isFresh) {
            _lastLeaderboardFetch = now;
            return entries;
          }
        }
      }
    }

    isLoadingLeaderboard.value = true;
    try {
      final entries = await SupabaseGateway.instance.runRead<List<LeaderboardEntry>>(
        key: 'leaderboard_top_50',
        onCircuitOpen: () => leaderboard.value,
        action: _fetchLeaderboardNetwork,
      );
      _lastLeaderboardFetch = DateTime.now();
      leaderboard.value = entries;
      myGlobalRank.value = entries.where((e) => e.isSelf).firstOrNull?.rank;
      return entries;
    } catch (_) {
      return leaderboard.value;
    } finally {
      isLoadingLeaderboard.value = false;
    }
  }

  Future<List<LeaderboardEntry>> _fetchLeaderboardNetwork() async {
    List<dynamic>? rawRows;

    // Layer 2: Edge CDN cache first (0 Postgres hits on cache hit).
    final edge = await _fetchCachedFeed({
      'type': 'leaderboard',
      'limit': '50',
    });
    if (edge != null && edge['rows'] is List) {
      rawRows = edge['rows'] as List;
    }

    // Fallback: 1-query Covering Index Scan on `public.collector_leaderboard`.
    rawRows ??= await _client
        .from('collector_leaderboard')
        .select(
          'id, full_name, username, avatar_url, public_score, tier, '
          'stamp_count, unique_count, categories_count, likes_count, '
          'streak_days, badges_count, rank',
        )
        .order('rank', ascending: true)
        .limit(50);

    final list = _decodeLeaderboardRows(rawRows);
    await SupabaseGateway.instance.writeDiskCache(
      _leaderboardCacheKey,
      list.map((e) => e.toJson()).toList(),
    );
    return list;
  }

  List<LeaderboardEntry> _decodeLeaderboardRows(List<dynamic> rows) {
    final myId = currentUser?.id ?? '';
    return rows.map((raw) {
      final r = Map<String, dynamic>.from(raw as Map);
      final uid = (r['id'] ?? '').toString();
      final name = (r['full_name'] ?? '').toString().trim();
      final username = (r['username'] ?? '').toString().trim();
      return LeaderboardEntry(
        userId: uid,
        name: name.isNotEmpty
            ? name
            : (username.isNotEmpty ? username : 'Collector'),
        username: username,
        avatar: (r['avatar_url'] ?? '').toString(),
        score: (r['public_score'] as num?)?.toInt() ?? 0,
        tier: (r['tier'] ?? 'Newcomer').toString(),
        stampCount: (r['stamp_count'] as num?)?.toInt() ?? 0,
        uniqueCount: (r['unique_count'] as num?)?.toInt() ?? 0,
        categoriesCount: (r['categories_count'] as num?)?.toInt() ?? 0,
        likesCount: (r['likes_count'] as num?)?.toInt() ?? 0,
        streakDays: (r['streak_days'] as num?)?.toInt() ?? 0,
        rank: (r['rank'] as num?)?.toInt() ?? 0,
        isSelf: myId.isNotEmpty && uid == myId,
      );
    }).toList();
  }
}
