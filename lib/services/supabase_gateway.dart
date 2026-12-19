import 'dart:async';
import 'dart:collection';
import 'dart:convert';
import 'dart:math' as math;

import 'package:shared_preferences/shared_preferences.dart';

/// Scheduling priority for queued gateway operations.
enum RequestPriority { high, normal, low }

/// Snapshot of runtime load-balancer health and traffic counters.
class GatewayMetrics {
  final int totalRequests;
  final int coalescedHits;
  final int cacheHits;
  final int rateLimitedDrops;
  final int circuitShortCircuits;
  final int retries;
  final int failures;
  final int peakInFlight;
  final int activeInFlight;
  final int currentMaxConcurrency;
  final double avgLatencyMs;

  const GatewayMetrics({
    required this.totalRequests,
    required this.coalescedHits,
    required this.cacheHits,
    required this.rateLimitedDrops,
    required this.circuitShortCircuits,
    required this.retries,
    required this.failures,
    required this.peakInFlight,
    required this.activeInFlight,
    required this.currentMaxConcurrency,
    required this.avgLatencyMs,
  });
}

/// Strictly bounded LRU cache preventing unbounded memory growth at scale.
class BoundedLruCache<K, V> {
  BoundedLruCache({required this.maxEntries});

  final int maxEntries;
  final LinkedHashMap<K, ({V value, DateTime expiresAt})> _entries =
      LinkedHashMap();

  int get length => _entries.length;

  V? get(K key, {DateTime? now}) {
    final entry = _entries.remove(key);
    if (entry == null) return null;
    final clock = now ?? DateTime.now();
    if (clock.isAfter(entry.expiresAt)) return null;
    _entries[key] = entry;
    return entry.value;
  }

  void set(K key, V value, {required Duration ttl, DateTime? now}) {
    final clock = now ?? DateTime.now();
    _entries.remove(key);
    if (_entries.length >= maxEntries && maxEntries > 0) {
      _entries.remove(_entries.keys.first);
    }
    if (maxEntries > 0) {
      _entries[key] = (value: value, expiresAt: clock.add(ttl));
    }
  }

  void clear() => _entries.clear();
}

/// High-concurrency client-side load balancer & traffic shaper for Supabase.
///
/// Features:
/// - In-flight request coalescing (thundering-herd collapse: N callers -> 1 call)
/// - Multi-endpoint health-aware round-robin failover
/// - Priority bulkhead with adaptive AIMD concurrency control
/// - Token-bucket burst smoother
/// - Global + per-endpoint circuit breakers
/// - Exponential backoff with jitter on transient 429/5xx/socket failures
/// - SWR disk cache helper & bounded LRU memory cache
/// - Live telemetry via [metrics]
class SupabaseGateway {
  SupabaseGateway({
    this.baseDbConcurrency = 3,
    this.minDbConcurrency = 1,
    this.maxDbConcurrency = 6,
    this.storageConcurrency = 2,
    this.circuitFailureThreshold = 3,
    this.circuitCooldown = const Duration(seconds: 30),
    this.readBucketCapacity = 30,
    this.readRefillPerSec = 15,
    this.memoryCacheMaxEntries = 128,
  }) : _currentDbLimit = baseDbConcurrency,
       _dbPool = _PriorityBulkhead(baseDbConcurrency),
       _storagePool = _PriorityBulkhead(storageConcurrency),
       _readBucket = _TokenBucket(readBucketCapacity, readRefillPerSec);

  static final SupabaseGateway instance = SupabaseGateway();

  final int baseDbConcurrency;
  final int minDbConcurrency;
  final int maxDbConcurrency;
  final int storageConcurrency;
  final int circuitFailureThreshold;
  final Duration circuitCooldown;
  final int readBucketCapacity;
  final double readRefillPerSec;
  final int memoryCacheMaxEntries;

  final Map<String, Future<dynamic>> _inFlight = {};
  final Map<String, Timer> _writeDebounceTimers = {};
  final Map<String, String> _lastDirtySignatures = {};
  final Map<String, _EndpointHealth> _endpoints = {};
  final List<String> _endpointOrder = [];
  final _rng = math.Random();

  final _PriorityBulkhead _dbPool;
  final _PriorityBulkhead _storagePool;
  final _TokenBucket _readBucket;

  int _currentDbLimit;
  int _roundRobinCursor = 0;
  int _consecutiveFailures = 0;
  int _cleanStreak = 0;
  DateTime? _circuitOpenedAt;

  int _totalRequests = 0;
  int _coalescedHits = 0;
  int _cacheHits = 0;
  int _rateLimitedDrops = 0;
  int _circuitShortCircuits = 0;
  int _retries = 0;
  int _failures = 0;
  int _activeInFlight = 0;
  int _peakInFlight = 0;
  int _latencySamples = 0;
  double _latencySumMs = 0.0;

  /// Returns true while the global circuit breaker is open.
  bool get isCircuitOpen {
    final opened = _circuitOpenedAt;
    if (opened == null) return false;
    if (DateTime.now().difference(opened) >= circuitCooldown) {
      _circuitOpenedAt = null;
      _consecutiveFailures = 0;
      return false;
    }
    return true;
  }

  /// Current runtime telemetry snapshot.
  GatewayMetrics get metrics => GatewayMetrics(
    totalRequests: _totalRequests,
    coalescedHits: _coalescedHits,
    cacheHits: _cacheHits,
    rateLimitedDrops: _rateLimitedDrops,
    circuitShortCircuits: _circuitShortCircuits,
    retries: _retries,
    failures: _failures,
    peakInFlight: _peakInFlight,
    activeInFlight: _activeInFlight,
    currentMaxConcurrency: _currentDbLimit,
    avgLatencyMs: _latencySamples == 0 ? 0.0 : _latencySumMs / _latencySamples,
  );

  void recordCacheHit() => _cacheHits++;

  /// Registers ordered backend/CDN endpoints for health-aware round-robin routing.
  void registerEndpoints(List<String> urls) {
    _endpoints.clear();
    _endpointOrder.clear();
    _roundRobinCursor = 0;
    for (final raw in urls) {
      final clean = raw.trim();
      if (clean.isEmpty || _endpoints.containsKey(clean)) continue;
      _endpoints[clean] = _EndpointHealth();
      _endpointOrder.add(clean);
    }
  }

  /// Selects the next healthy endpoint using round-robin, falling back to the
  /// endpoint with the fewest recent failures if every circuit is open.
  String? pickHealthyEndpoint({DateTime? now}) {
    if (_endpointOrder.isEmpty) return null;
    final clock = now ?? DateTime.now();
    final n = _endpointOrder.length;
    for (int i = 0; i < n; i++) {
      final idx = (_roundRobinCursor + i) % n;
      final url = _endpointOrder[idx];
      final health = _endpoints[url]!;
      if (!health.isOpen(clock, circuitCooldown)) {
        _roundRobinCursor = (idx + 1) % n;
        return url;
      }
    }
    // All open: pick the least-failed endpoint so recovery probes still happen.
    _endpointOrder.sort(
      (a, b) => _endpoints[a]!.failures.compareTo(_endpoints[b]!.failures),
    );
    return _endpointOrder.first;
  }

  /// Executes a read across registered healthy endpoints with automatic failover.
  Future<T> executeRouted<T>({
    required String key,
    required Future<T> Function(String endpointUrl) action,
    T Function()? onUnavailable,
    RequestPriority priority = RequestPriority.normal,
  }) async {
    if (_endpointOrder.isEmpty) {
      if (onUnavailable != null) return onUnavailable();
      throw StateError('No endpoints registered on SupabaseGateway.');
    }

    final existing = _inFlight[key];
    if (existing != null) {
      _totalRequests++;
      _coalescedHits++;
      return (await existing) as T;
    }

    final future = () async {
      _totalRequests++;
      Object? lastErr;
      final attempts = _endpointOrder.length;
      for (int i = 0; i < attempts; i++) {
        final endpoint = pickHealthyEndpoint();
        if (endpoint == null) break;
        final health = _endpoints[endpoint]!;
        try {
          final res = await _dbPool.run(priority, () async {
            final sw = Stopwatch()..start();
            _enterInFlight();
            try {
              final value = await action(
                endpoint,
              ).timeout(const Duration(seconds: 10));
              health.recordSuccess();
              _onUpstreamSuccess(sw.elapsedMilliseconds.toDouble());
              return value;
            } finally {
              _exitInFlight();
            }
          });
          return res;
        } catch (e) {
          lastErr = e;
          health.recordFailure(circuitFailureThreshold);
          _failures++;
          if (!_isTransientError(e)) rethrow;
          _shrinkConcurrency();
        }
      }
      if (onUnavailable != null) {
        _circuitShortCircuits++;
        return onUnavailable();
      }
      throw lastErr ?? StateError('All endpoints unavailable.');
    }();

    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// Runs a read through coalescing, token bucket, priority bulkhead,
  /// circuit breaker, and exponential backoff with jitter.
  Future<T> runRead<T>({
    required String key,
    required Future<T> Function() action,
    T Function()? onCircuitOpen,
    RequestPriority priority = RequestPriority.normal,
    int maxRetries = 2,
    bool bypassTokenBucket = false,
  }) async {
    _totalRequests++;

    final existing = _inFlight[key];
    if (existing != null) {
      _coalescedHits++;
      return (await existing) as T;
    }

    if (isCircuitOpen) {
      _circuitShortCircuits++;
      if (onCircuitOpen != null) return onCircuitOpen();
      throw StateError('SupabaseGateway circuit breaker is open.');
    }

    if (!bypassTokenBucket && !_readBucket.tryConsume()) {
      _rateLimitedDrops++;
      if (onCircuitOpen != null) return onCircuitOpen();
      throw StateError('SupabaseGateway read token bucket exhausted.');
    }

    final future = _executeWithPolicies<T>(
      pool: _dbPool,
      priority: priority,
      action: action,
      maxRetries: maxRetries,
      adaptConcurrency: true,
    );
    _inFlight[key] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(key);
    }
  }

  /// Runs a Storage operation through the tighter storage bulkhead.
  Future<T> runStorage<T>({
    required Future<T> Function() action,
    RequestPriority priority = RequestPriority.low,
    int maxRetries = 1,
  }) {
    _totalRequests++;
    if (isCircuitOpen) {
      _circuitShortCircuits++;
      throw StateError('SupabaseGateway circuit breaker is open.');
    }
    return _executeWithPolicies<T>(
      pool: _storagePool,
      priority: priority,
      action: action,
      maxRetries: maxRetries,
      adaptConcurrency: false,
    );
  }

  /// Runs a direct write at high priority without automatic duplicate retry.
  Future<T> runWrite<T>({
    required Future<T> Function() action,
    RequestPriority priority = RequestPriority.high,
  }) {
    _totalRequests++;
    if (isCircuitOpen) {
      _circuitShortCircuits++;
      throw StateError('SupabaseGateway circuit breaker is open.');
    }
    return _executeWithPolicies<T>(
      pool: _dbPool,
      priority: priority,
      action: action,
      maxRetries: 0,
      adaptConcurrency: false,
    );
  }

  /// Coalesces frequent writes sharing [key], dropping identical [signature]s.
  void scheduleCoalescedWrite({
    required String key,
    required String signature,
    required Future<void> Function() action,
    Duration delay = const Duration(seconds: 6),
  }) {
    if (_lastDirtySignatures[key] == signature) return;
    _writeDebounceTimers[key]?.cancel();
    _writeDebounceTimers[key] = Timer(delay, () async {
      _writeDebounceTimers.remove(key);
      if (isCircuitOpen) return;
      try {
        await _executeWithPolicies<void>(
          pool: _dbPool,
          priority: RequestPriority.low,
          action: action,
          maxRetries: 0,
          adaptConcurrency: false,
        );
        _lastDirtySignatures[key] = signature;
      } catch (_) {}
    });
  }

  /// Resets session timers, breaker state, and telemetry counters.
  void clearSessionState() {
    for (final t in _writeDebounceTimers.values) {
      t.cancel();
    }
    _writeDebounceTimers.clear();
    _lastDirtySignatures.clear();
    _consecutiveFailures = 0;
    _cleanStreak = 0;
    _circuitOpenedAt = null;
    _currentDbLimit = baseDbConcurrency;
    _dbPool.updateLimit(_currentDbLimit);
    for (final h in _endpoints.values) {
      h.reset();
    }
  }

  void resetMetrics() {
    _totalRequests = 0;
    _coalescedHits = 0;
    _cacheHits = 0;
    _rateLimitedDrops = 0;
    _circuitShortCircuits = 0;
    _retries = 0;
    _failures = 0;
    _peakInFlight = 0;
    _latencySamples = 0;
    _latencySumMs = 0.0;
  }

  Future<T> _executeWithPolicies<T>({
    required _PriorityBulkhead pool,
    required RequestPriority priority,
    required Future<T> Function() action,
    required int maxRetries,
    required bool adaptConcurrency,
  }) async {
    return pool.run(priority, () async {
      Object? lastErr;
      for (int attempt = 0; attempt <= maxRetries; attempt++) {
        final sw = Stopwatch()..start();
        _enterInFlight();
        try {
          final res = await action().timeout(const Duration(seconds: 10));
          _onUpstreamSuccess(
            sw.elapsedMilliseconds.toDouble(),
            adaptConcurrency: adaptConcurrency,
          );
          return res;
        } catch (e) {
          lastErr = e;
          _failures++;
          if (!_isTransientError(e)) rethrow;
          _recordFailure(adaptConcurrency: adaptConcurrency);
          if (attempt >= maxRetries || isCircuitOpen) rethrow;
          _retries++;
          final baseMs = 250 * (1 << attempt);
          final jitterMs = _rng.nextInt(180);
          await Future<void>.delayed(
            Duration(milliseconds: math.min(2000, baseMs + jitterMs)),
          );
        } finally {
          _exitInFlight();
        }
      }
      throw lastErr ?? StateError('Request failed');
    });
  }

  void _enterInFlight() {
    _activeInFlight++;
    if (_activeInFlight > _peakInFlight) {
      _peakInFlight = _activeInFlight;
    }
  }

  void _exitInFlight() {
    _activeInFlight = math.max(0, _activeInFlight - 1);
  }

  void _onUpstreamSuccess(double latencyMs, {bool adaptConcurrency = true}) {
    _consecutiveFailures = 0;
    _circuitOpenedAt = null;
    _latencySamples++;
    _latencySumMs += latencyMs;
    if (adaptConcurrency) {
      _cleanStreak++;
      if (_cleanStreak >= 8 && _currentDbLimit < maxDbConcurrency) {
        _currentDbLimit++;
        _dbPool.updateLimit(_currentDbLimit);
        _cleanStreak = 0;
      }
    }
  }

  void _recordFailure({bool adaptConcurrency = true}) {
    _consecutiveFailures++;
    _cleanStreak = 0;
    if (adaptConcurrency) _shrinkConcurrency();
    if (_consecutiveFailures >= circuitFailureThreshold) {
      _circuitOpenedAt = DateTime.now();
    }
  }

  void _shrinkConcurrency() {
    if (_currentDbLimit > minDbConcurrency) {
      _currentDbLimit = math.max(minDbConcurrency, _currentDbLimit - 1);
      _dbPool.updateLimit(_currentDbLimit);
    }
  }

  bool _isTransientError(Object e) {
    final msg = e.toString().toLowerCase();
    return msg.contains('429') ||
        msg.contains('502') ||
        msg.contains('503') ||
        msg.contains('504') ||
        msg.contains('timeout') ||
        msg.contains('socket') ||
        msg.contains('connection closed') ||
        msg.contains('temporarily unavailable');
  }

  /// Writes JSON payload with timestamp into [SharedPreferences].
  Future<void> writeDiskCache(String key, Object jsonValue) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      await prefs.setString(key, jsonEncode(jsonValue));
      await prefs.setInt('${key}_ts', DateTime.now().millisecondsSinceEpoch);
    } catch (_) {}
  }

  /// Reads JSON payload from [SharedPreferences] if within [maxAge] (or stale).
  Future<({dynamic data, bool isFresh})?> readDiskCache(
    String key, {
    required Duration maxAge,
    bool allowStale = true,
  }) async {
    try {
      final prefs = await SharedPreferences.getInstance();
      final ts = prefs.getInt('${key}_ts') ?? 0;
      final raw = prefs.getString(key);
      if (raw == null || raw.isEmpty || ts == 0) return null;
      final ageMs = DateTime.now().millisecondsSinceEpoch - ts;
      final isFresh = ageMs <= maxAge.inMilliseconds;
      if (!isFresh && !allowStale) return null;
      return (data: jsonDecode(raw), isFresh: isFresh);
    } catch (_) {
      return null;
    }
  }
}

class _EndpointHealth {
  int failures = 0;
  DateTime? openedAt;

  bool isOpen(DateTime now, Duration cooldown) {
    final opened = openedAt;
    if (opened == null) return false;
    if (now.difference(opened) >= cooldown) {
      openedAt = null;
      failures = 0;
      return false;
    }
    return true;
  }

  void recordSuccess() {
    failures = 0;
    openedAt = null;
  }

  void recordFailure(int threshold) {
    failures++;
    if (failures >= threshold) {
      openedAt = DateTime.now();
    }
  }

  void reset() {
    failures = 0;
    openedAt = null;
  }
}

class _TokenBucket {
  _TokenBucket(this.capacity, this.refillPerSec)
    : _tokens = capacity.toDouble(),
      _lastRefill = DateTime.now();

  final int capacity;
  final double refillPerSec;
  double _tokens;
  DateTime _lastRefill;

  bool tryConsume() {
    final now = DateTime.now();
    final elapsedSec = now.difference(_lastRefill).inMicroseconds / 1e6;
    if (elapsedSec > 0) {
      _tokens = math.min(
        capacity.toDouble(),
        _tokens + elapsedSec * refillPerSec,
      );
      _lastRefill = now;
    }
    if (_tokens >= 1.0) {
      _tokens -= 1.0;
      return true;
    }
    return false;
  }
}

class _PriorityBulkhead {
  _PriorityBulkhead(this._limit);

  int _limit;
  int _active = 0;
  final List<Completer<void>> _high = [];
  final List<Completer<void>> _normal = [];
  final List<Completer<void>> _low = [];

  void updateLimit(int nextLimit) {
    _limit = math.max(1, nextLimit);
    _drain();
  }

  Future<T> run<T>(RequestPriority priority, Future<T> Function() fn) async {
    if (_active >= _limit) {
      final waiter = Completer<void>();
      switch (priority) {
        case RequestPriority.high:
          _high.add(waiter);
        case RequestPriority.normal:
          _normal.add(waiter);
        case RequestPriority.low:
          _low.add(waiter);
      }
      await waiter.future;
    }
    _active++;
    try {
      return await fn();
    } finally {
      _active--;
      _drain();
    }
  }

  void _drain() {
    while (_active < _limit) {
      final next = _high.isNotEmpty
          ? _high.removeAt(0)
          : (_normal.isNotEmpty
                ? _normal.removeAt(0)
                : (_low.isNotEmpty ? _low.removeAt(0) : null));
      if (next == null) break;
      next.complete();
    }
  }
}
