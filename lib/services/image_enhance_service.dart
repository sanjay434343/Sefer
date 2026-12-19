import 'dart:io';

import 'package:flutter/services.dart';
import 'package:path_provider/path_provider.dart';

/// Downloads small WebP stamps once, runs native on-device quality reconstruction
/// (edge-aware deblock + luminance unsharp mask + subtle contrast/vibrance),
/// and caches the enhanced result on disk so detail views look crisp with zero
/// extra server bytes.
class ImageEnhanceService {
  ImageEnhanceService._();
  static final ImageEnhanceService instance = ImageEnhanceService._();

  static const _channel = MethodChannel('com.example.sefer/embedding');
  final Map<String, String> _memoryCache = {};
  final Map<String, Future<String?>> _inFlight = {};

  /// Returns a cached enhanced local file path for [source] (local path or http URL).
  Future<String?> enhance(String source) async {
    final trimmed = source.trim();
    if (trimmed.isEmpty || trimmed.startsWith('assets/')) return null;

    final mem = _memoryCache[trimmed];
    if (mem != null && File(mem).existsSync()) return mem;

    final running = _inFlight[trimmed];
    if (running != null) return running;

    final future = _runEnhance(trimmed);
    _inFlight[trimmed] = future;
    try {
      return await future;
    } finally {
      _inFlight.remove(trimmed);
    }
  }

  Future<String?> _runEnhance(String source) async {
    try {
      String? localPath;
      if (source.startsWith('http')) {
        localPath = await _downloadToCache(source);
      } else if (File(source).existsSync()) {
        localPath = source;
      }
      if (localPath == null) return null;

      final enhanced = await _channel.invokeMethod<String>('enhanceImage', {
        'path': localPath,
      });
      if (enhanced != null && enhanced.isNotEmpty && File(enhanced).existsSync()) {
        _memoryCache[source] = enhanced;
        return enhanced;
      }
      return null;
    } catch (_) {
      return null;
    }
  }

  Future<String?> _downloadToCache(String url) async {
    final tempDir = await getTemporaryDirectory();
    final dir = Directory('${tempDir.path}/stamp_raw_cache');
    if (!dir.existsSync()) dir.createSync(recursive: true);

    var hash = 0x811c9dc5;
    for (final unit in url.codeUnits) {
      hash ^= unit;
      hash = (hash * 0x01000193) & 0xFFFFFFFF;
    }
    final key = hash.toRadixString(16).padLeft(8, '0');
    final file = File('${dir.path}/$key.webp');
    if (file.existsSync() && file.lengthSync() > 0) {
      return file.path;
    }

    final http = HttpClient()..connectionTimeout = const Duration(seconds: 6);
    try {
      final req = await http.getUrl(Uri.parse(url));
      final res = await req.close().timeout(const Duration(seconds: 8));
      if (res.statusCode < 200 || res.statusCode >= 300) return null;
      final sink = file.openWrite();
      await res.pipe(sink);
      return file.existsSync() && file.lengthSync() > 0 ? file.path : null;
    } catch (_) {
      return null;
    } finally {
      http.close(force: true);
    }
  }
}
