import 'dart:convert';

import 'package:flutter/foundation.dart';
import 'package:flutter/services.dart';

import '../config/supabase_config.dart';

/// Snapshot of device and runtime integrity signals reported by [SecurityService].
class SecurityReport {
  final int riskScore;
  final String level; // trusted | warning | critical
  final List<String> flags;
  final bool isDebugBuild;
  final bool isCompromised;
  final String packageName;
  final String certSha256;
  final String installer;

  const SecurityReport({
    required this.riskScore,
    required this.level,
    required this.flags,
    required this.isDebugBuild,
    required this.isCompromised,
    required this.packageName,
    required this.certSha256,
    required this.installer,
  });

  factory SecurityReport.trusted({bool debug = kDebugMode}) => SecurityReport(
    riskScore: 0,
    level: 'trusted',
    flags: const [],
    isDebugBuild: debug,
    isCompromised: false,
    packageName: 'com.example.sefer',
    certSha256: '',
    installer: '',
  );

  factory SecurityReport.fromSignals({
    required bool isDebugBuild,
    bool rooted = false,
    bool debuggerAttached = false,
    bool hookingFramework = false,
    bool fridaPortOpen = false,
    bool emulator = false,
    bool signatureMismatch = false,
    String packageName = 'com.example.sefer',
    String certSha256 = '',
    String installer = '',
  }) {
    final flags = <String>[];
    int score = 0;

    if (isDebugBuild) flags.add('debuggable_build');
    if (rooted) {
      flags.add('root_detected');
      score += 40;
    }
    if (debuggerAttached) {
      flags.add('debugger_attached');
      score += isDebugBuild ? 0 : 45;
    }
    if (hookingFramework) {
      flags.add('hooking_framework_detected');
      score += 60;
    }
    if (fridaPortOpen) {
      flags.add('frida_port_detected');
      score += 60;
    }
    if (emulator) {
      flags.add('emulator_detected');
      score += isDebugBuild ? 0 : 15;
    }
    if (signatureMismatch && !isDebugBuild) {
      flags.add('signature_mismatch');
      score += 80;
    }

    final clamped = score.clamp(0, 100);
    final level = clamped >= 60
        ? 'critical'
        : (clamped >= 30 ? 'warning' : 'trusted');
    return SecurityReport(
      riskScore: clamped,
      level: level,
      flags: flags,
      isDebugBuild: isDebugBuild,
      isCompromised: !isDebugBuild && clamped >= 60,
      packageName: packageName,
      certSha256: certSha256,
      installer: installer,
    );
  }
}

/// Application security, anti-tamper, input sanitization, rate limiting, and
/// privacy redaction layer for Sefer.
class SecurityService {
  SecurityService._();
  static final SecurityService instance = SecurityService._();

  static const _channel = MethodChannel('com.example.sefer/security');
  static const int _maxRateBuckets = 512;

  final ValueNotifier<SecurityReport> report = ValueNotifier<SecurityReport>(
    SecurityReport.trusted(),
  );
  final Map<String, List<int>> _actionTimestamps = {};

  static final RegExp _usernamePattern = RegExp(r'^[a-z0-9_]{3,20}$');
  static final RegExp _unsafeFilterChars = RegExp(r'[,();\\`"\x00-\x1F\x7F]');
  static final RegExp _sqlCommentTokens = RegExp(r'(--|/\*|\*/)');
  static final RegExp _jwtPattern = RegExp(
    r'eyJ[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}\.[A-Za-z0-9_-]{8,}',
  );
  static final RegExp _bearerPattern = RegExp(
    r'Bearer\s+[A-Za-z0-9._-]+',
    caseSensitive: false,
  );
  static final RegExp _emailPattern = RegExp(
    r'[A-Za-z0-9._%+-]+@[A-Za-z0-9.-]+\.[A-Za-z]{2,}',
  );
  static final RegExp _keyPattern = RegExp(
    r'sb_(?:publishable|secret)_[A-Za-z0-9_-]+',
  );
  static final RegExp _passwordPairPattern = RegExp(
    r'(password|passwd|pwd|secret|token)\s*[:=]\s*[^\s,;]+',
    caseSensitive: false,
  );

  /// Runs config integrity and native anti-tamper checks once at startup.
  Future<SecurityReport> initialize({bool allowInsecureDebug = true}) async {
    final configFlags = verifyRuntimeConfig(
      url: SupabaseConfig.url,
      clientKey: SupabaseConfig.publishableKey,
      isRelease: kReleaseMode,
    );

    SecurityReport nativeReport = SecurityReport.trusted(debug: !kReleaseMode);
    if (!kIsWeb && defaultTargetPlatform == TargetPlatform.android) {
      try {
        final raw = await _channel.invokeMapMethod<String, dynamic>(
          'inspectDevice',
        );
        if (raw != null) {
          final rawFlags = (raw['flags'] as List?)
                  ?.map((e) => e.toString())
                  .toList() ??
              const <String>[];
          final combinedFlags = <String>{...rawFlags, ...configFlags}.toList();
          final baseScore = (raw['riskScore'] as num?)?.toInt() ?? 0;
          final cfgPenalty = configFlags.isEmpty ? 0 : 80;
          final totalScore = (baseScore + cfgPenalty).clamp(0, 100);
          final isDbg = raw['isDebugBuild'] == true || !kReleaseMode;
          nativeReport = SecurityReport(
            riskScore: totalScore,
            level: totalScore >= 60
                ? 'critical'
                : (totalScore >= 30 ? 'warning' : 'trusted'),
            flags: combinedFlags,
            isDebugBuild: isDbg,
            isCompromised: (!isDbg || !allowInsecureDebug) && totalScore >= 60,
            packageName: (raw['packageName'] ?? 'com.example.sefer').toString(),
            certSha256: (raw['certSha256'] ?? '').toString(),
            installer: (raw['installer'] ?? '').toString(),
          );
        }
      } catch (_) {}
    } else if (configFlags.isNotEmpty) {
      nativeReport = SecurityReport(
        riskScore: 80,
        level: 'critical',
        flags: configFlags,
        isDebugBuild: !kReleaseMode,
        isCompromised: kReleaseMode,
        packageName: 'com.example.sefer',
        certSha256: '',
        installer: '',
      );
    }

    report.value = nativeReport;
    return nativeReport;
  }

  /// Toggles Android `FLAG_SECURE` to block screenshots/recents preview leakage.
  Future<void> setSecureScreen(bool enabled) async {
    if (kIsWeb || defaultTargetPlatform != TargetPlatform.android) return;
    try {
      await _channel.invokeMethod<void>('setSecureScreen', {
        'enabled': enabled,
      });
    } catch (_) {}
  }

  /// Validates that client configuration never ships secret/service_role keys
  /// or plaintext HTTP endpoints. Returns a list of violation codes.
  List<String> verifyRuntimeConfig({
    required String url,
    required String clientKey,
    bool isRelease = true,
  }) {
    final violations = <String>[];
    final uri = Uri.tryParse(url.trim());
    if (uri == null || !uri.hasScheme || uri.host.isEmpty) {
      violations.add('invalid_backend_url');
    } else if (uri.scheme.toLowerCase() != 'https') {
      violations.add('insecure_http_backend');
    } else if (uri.userInfo.isNotEmpty) {
      violations.add('embedded_url_credentials');
    } else if (isRelease && !uri.host.endsWith('.supabase.co')) {
      violations.add('unexpected_backend_host');
    }

    final trimmedKey = clientKey.trim();
    if (trimmedKey.isEmpty) {
      violations.add('missing_client_key');
    } else if (trimmedKey.startsWith('sb_secret_') ||
        trimmedKey.toLowerCase().contains('service_role')) {
      violations.add('privileged_secret_key_exposed');
    } else if (trimmedKey.startsWith('eyJ') && _jwtHasServiceRole(trimmedKey)) {
      violations.add('privileged_jwt_exposed');
    }
    return violations;
  }

  bool _jwtHasServiceRole(String jwt) {
    final parts = jwt.split('.');
    if (parts.length != 3) return false;
    try {
      final padded = base64Url.normalize(parts[1]);
      final payload = jsonDecode(utf8.decode(base64Url.decode(padded)));
      if (payload is Map) {
        final role = payload['role']?.toString().toLowerCase();
        return role == 'service_role' || role == 'supabase_admin';
      }
    } catch (_) {}
    return false;
  }

  /// Strips PostgREST operators, SQL comments, control chars, and caps length.
  String sanitizeSearchQuery(String input, {int maxLength = 80}) {
    var clean = input.replaceAll(_unsafeFilterChars, ' ');
    clean = clean.replaceAll(_sqlCommentTokens, ' ');
    clean = clean.replaceAll(RegExp(r'\s+'), ' ').trim();
    if (clean.length > maxLength) {
      clean = clean.substring(0, maxLength).trim();
    }
    return clean;
  }

  /// Validates usernames against strict lowercase alphanumeric/underscore rules.
  String? sanitizeUsername(String input) {
    final clean = input.trim().toLowerCase();
    return _usernamePattern.hasMatch(clean) ? clean : null;
  }

  /// Allows only strict `https://` URLs with no embedded user credentials.
  bool validateHttpsUrl(String rawUrl) {
    final trimmed = rawUrl.trim();
    if (trimmed.isEmpty || trimmed.contains('\u0000')) return false;
    final uri = Uri.tryParse(trimmed);
    if (uri == null || uri.scheme.toLowerCase() != 'https') return false;
    if (uri.host.isEmpty || uri.userInfo.isNotEmpty) return false;
    return true;
  }

  /// Enforces safe, owner-scoped Storage object paths with zero traversal tokens.
  bool validateUploadPath(String userId, String objectPath) {
    final uid = userId.trim();
    final path = objectPath.trim();
    if (uid.isEmpty || path.isEmpty) return false;
    if (path.contains('\u0000') ||
        path.contains('\\') ||
        path.startsWith('/') ||
        path.contains('..')) {
      return false;
    }
    final segments = path.split('/');
    if (segments.any((s) => s.isEmpty || s == '.' || s == '..')) return false;
    final isOwnStamp = segments.first == uid && segments.length == 2;
    final isOwnAvatar =
        segments.length == 2 &&
        segments.first == 'avatars' &&
        (segments[1] == '$uid.webp' || segments[1] == '$uid.jpg');
    return isOwnStamp || isOwnAvatar;
  }

  /// Ensures upload payloads respect KB-tier Storage caps before network transfer.
  bool validateUploadSize(int byteLength, {required int maxBytes}) {
    return byteLength > 0 && byteLength <= maxBytes;
  }

  /// Sliding-window in-memory rate limiter guarding sensitive actions from bursts.
  bool allowAction(
    String bucketKey, {
    required int maxActions,
    required Duration window,
    int? nowMs,
  }) {
    final current = nowMs ?? DateTime.now().millisecondsSinceEpoch;
    final cutoff = current - window.inMilliseconds;

    if (!_actionTimestamps.containsKey(bucketKey) &&
        _actionTimestamps.length >= _maxRateBuckets) {
      _actionTimestamps.remove(_actionTimestamps.keys.first);
    }
    final list = _actionTimestamps.putIfAbsent(bucketKey, () => <int>[]);
    list.removeWhere((ts) => ts < cutoff);
    if (list.length >= maxActions) return false;
    list.add(current);
    return true;
  }

  /// Resets in-memory rate-limit counters (useful on sign-out or tests).
  void clearRateLimits() => _actionTimestamps.clear();

  /// Computes a deterministic 64-bit keyed integrity tag for local tamper checks.
  ///
  /// Uses a simple SipHash-style mixing pass over UTF-8 bytes so we keep zero
  /// extra third-party crypto dependencies in `pubspec.yaml`.
  String computeIntegrityTag(String payload, String secret) {
    final keyBytes = utf8.encode(secret);
    final msgBytes = utf8.encode(payload);
    int h1 = 0x243F6A88;
    int h2 = 0x85A308D3;
    for (int i = 0; i < keyBytes.length; i++) {
      h1 = _mix32(h1 ^ (keyBytes[i] * 31 + i));
      h2 = _mix32(h2 ^ (keyBytes[i] * 17 + i * 7));
    }
    for (int i = 0; i < msgBytes.length; i++) {
      final b = msgBytes[i];
      h1 = _mix32(h1 ^ b ^ (h2 >>> 5));
      h2 = _mix32(h2 + b + ((h1 << 3) & 0xFFFFFFFF));
    }
    h1 = _mix32(h1 ^ msgBytes.length ^ h2);
    h2 = _mix32(h2 ^ keyBytes.length ^ h1);
    return '${h1.toRadixString(16).padLeft(8, '0')}${h2.toRadixString(16).padLeft(8, '0')}';
  }

  int _mix32(int value) {
    int x = value & 0xFFFFFFFF;
    x = ((x ^ (x >>> 16)) * 0x45D9F3B) & 0xFFFFFFFF;
    x = ((x ^ (x >>> 16)) * 0x45D9F3B) & 0xFFFFFFFF;
    return (x ^ (x >>> 16)) & 0xFFFFFFFF;
  }

  /// Verifies an integrity tag in constant time to avoid timing side-channels.
  bool verifyIntegrityTag(String payload, String secret, String expectedTag) {
    final actual = computeIntegrityTag(payload, secret);
    return constantTimeEquals(actual, expectedTag);
  }

  /// Constant-time string equality check.
  bool constantTimeEquals(String a, String b) {
    final maxLen = a.length > b.length ? a.length : b.length;
    int diff = a.length ^ b.length;
    for (int i = 0; i < maxLen; i++) {
      final ca = i < a.length ? a.codeUnitAt(i) : 0;
      final cb = i < b.length ? b.codeUnitAt(i) : 0;
      diff |= ca ^ cb;
    }
    return diff == 0;
  }

  /// Masks tokens, emails, API keys, and passwords before writing diagnostic logs.
  String redact(String message) {
    return message
        .replaceAll(_jwtPattern, '[REDACTED_JWT]')
        .replaceAll(_bearerPattern, 'Bearer [REDACTED]')
        .replaceAll(_keyPattern, '[REDACTED_KEY]')
        .replaceAll(_emailPattern, '[REDACTED_EMAIL]')
        .replaceAllMapped(
          _passwordPairPattern,
          (m) => '${m.group(1)}=[REDACTED]',
        );
  }

  /// Debug-only redacted logger. Emits nothing in release builds.
  void safeLog(String message) {
    if (kDebugMode) {
      debugPrint(redact(message));
    }
  }
}
