import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:sefer/models/stamp_post.dart';
import 'package:sefer/services/cloud_stamp_service.dart';
import 'package:sefer/services/progression_service.dart';
import 'package:sefer/services/security_service.dart';
import 'package:sefer/services/supabase_gateway.dart';

void main() {
  final sec = SecurityService.instance;

  setUp(() {
    sec.clearRateLimits();
  });

  group('Security & Anti-Reverse-Engineering Attack Simulations', () {
    test('blocks SQLi and PostgREST filter injection payloads', () {
      final payloads = [
        "'; DROP TABLE stamps; --",
        'id.eq.1,is_public.eq.false',
        'coffee)/*admin*/(union',
        'test\u0000\n\rinjection\\path',
        'a' * 500,
      ];
      for (final raw in payloads) {
        final clean = sec.sanitizeSearchQuery(raw);
        expect(clean.contains(';'), isFalse);
        expect(clean.contains(','), isFalse);
        expect(clean.contains('('), isFalse);
        expect(clean.contains(')'), isFalse);
        expect(clean.contains('--'), isFalse);
        expect(clean.contains('/*'), isFalse);
        expect(clean.contains('*/'), isFalse);
        expect(clean.contains('\u0000'), isFalse);
        expect(clean.length, lessThanOrEqualTo(80));
      }
    });

    test('rejects path traversal and cross-user Storage hijacks', () {
      const uid = 'user-123';
      expect(sec.validateUploadPath(uid, '$uid/sk_deadbeef.webp'), isTrue);
      expect(sec.validateUploadPath(uid, 'avatars/$uid.webp'), isTrue);

      final attacks = [
        '../../other_user/avatar.webp',
        'other_user/sk_deadbeef.webp',
        'avatars/other_user.webp',
        'avatars/$uid.exe',
        '$uid/../other_user/a.webp',
        '/$uid/a.webp',
        '$uid\\a.webp',
        '$uid/a.webp\u0000.jpg',
        '$uid/sub/a.webp',
      ];
      for (final bad in attacks) {
        expect(sec.validateUploadPath(uid, bad), isFalse, reason: bad);
      }
    });

    test('rejects insecure URLs, SSRF schemes, and embedded credentials', () {
      expect(sec.validateHttpsUrl('https://iyxdprprqeditvlnuumz.supabase.co'), isTrue);

      final badUrls = [
        'http://iyxdprprqeditvlnuumz.supabase.co',
        'javascript:alert(1)',
        'file:///data/data/com.example.sefer/databases/sefer.db',
        'https://admin:secret@evil.example/api',
        'https://evil.example/\u0000',
        '',
      ];
      for (final bad in badUrls) {
        expect(sec.validateHttpsUrl(bad), isFalse, reason: bad);
      }
    });

    test('blocks leaked service_role secrets and HTTP downgrade in runtime config', () {
      final header = base64Url.encode(utf8.encode('{"alg":"HS256","typ":"JWT"}')).replaceAll('=', '');
      final payload = base64Url.encode(utf8.encode('{"role":"service_role"}')).replaceAll('=', '');
      final fakePrivilegedJwt = '$header.$payload.sig';

      expect(
        sec.verifyRuntimeConfig(
          url: 'https://demo.supabase.co',
          clientKey: 'sb_publishable_demo123',
        ),
        isEmpty,
      );
      expect(
        sec.verifyRuntimeConfig(
          url: 'http://demo.supabase.co',
          clientKey: 'sb_publishable_demo123',
        ),
        contains('insecure_http_backend'),
      );
      expect(
        sec.verifyRuntimeConfig(
          url: 'https://evil-proxy.example',
          clientKey: 'sb_publishable_demo123',
          isRelease: true,
        ),
        contains('unexpected_backend_host'),
      );
      expect(
        sec.verifyRuntimeConfig(
          url: 'https://demo.supabase.co',
          clientKey: 'sb_secret_nope',
        ),
        contains('privileged_secret_key_exposed'),
      );
      expect(
        sec.verifyRuntimeConfig(
          url: 'https://demo.supabase.co',
          clientKey: fakePrivilegedJwt,
        ),
        contains('privileged_jwt_exposed'),
      );
    });

    test('detects tampered integrity tags and redacts sensitive logs', () {
      const secret = 'local-device-pepper';
      const payload = '{"score":120,"tier":"Newcomer"}';
      final tag = sec.computeIntegrityTag(payload, secret);

      expect(sec.verifyIntegrityTag(payload, secret, tag), isTrue);
      expect(
        sec.verifyIntegrityTag('{"score":99999,"tier":"Grandmaster"}', secret, tag),
        isFalse,
      );

      final leaky =
          'Auth user@example.com Bearer abc.def.ghi key=sb_publishable_xyz password=hunter2 '
          'jwt=eyJhbGciOiJIUzI1NiJ9.eyJzdWIiOiIxMjM0NTY3OCJ9.abcdefghijkl';
      final clean = sec.redact(leaky);
      expect(clean.contains('user@example.com'), isFalse);
      expect(clean.contains('abc.def.ghi'), isFalse);
      expect(clean.contains('sb_publishable_xyz'), isFalse);
      expect(clean.contains('hunter2'), isFalse);
      expect(clean.contains('eyJhbGci'), isFalse);
    });

    test('rate limiter blocks rapid bot-spam bursts', () {
      int allowed = 0;
      const baseMs = 1700000000000;
      for (int i = 0; i < 200; i++) {
        if (sec.allowAction(
          'like_bot',
          maxActions: 15,
          window: const Duration(seconds: 10),
          nowMs: baseMs + i * 20,
        )) {
          allowed++;
        }
      }
      expect(allowed, 15);
      // After window expires, normal traffic resumes cleanly.
      expect(
        sec.allowAction(
          'like_bot',
          maxActions: 15,
          window: const Duration(seconds: 10),
          nowMs: baseMs + 15000,
        ),
        isTrue,
      );
    });

    test('anti-reverse-engineering risk scorer handles release vs debug builds', () {
      final cleanRelease = SecurityReport.fromSignals(isDebugBuild: false);
      expect(cleanRelease.level, 'trusted');
      expect(cleanRelease.isCompromised, isFalse);

      final debugDev = SecurityReport.fromSignals(
        isDebugBuild: true,
        debuggerAttached: true,
        emulator: true,
      );
      expect(debugDev.isCompromised, isFalse);
      expect(debugDev.level, 'trusted');

      final attackedRelease = SecurityReport.fromSignals(
        isDebugBuild: false,
        rooted: true,
        debuggerAttached: true,
        hookingFramework: true,
        signatureMismatch: true,
      );
      expect(attackedRelease.level, 'critical');
      expect(attackedRelease.isCompromised, isTrue);
      expect(attackedRelease.riskScore, 100);
    });

    test('public coordinate rounding prevents exact home GPS leak', () {
      final roundedLat = CloudStampService.roundPublicCoord(12.9715987);
      final roundedLng = CloudStampService.roundPublicCoord(77.5945627);
      expect(roundedLat, 12.97);
      expect(roundedLng, 77.59);
    });
  });

  group('High-Scale Load Balancing & 1,00,000 (1 Lakh) Stress Simulations', () {
    test('1,00,000 concurrent users coalesce into 1 upstream call without crashing', () async {
      final gw = SupabaseGateway(
        baseDbConcurrency: 3,
        maxDbConcurrency: 6,
        readBucketCapacity: 10,
      );
      int upstreamCalls = 0;
      final sw = Stopwatch()..start();

      final futures = List.generate(100000, (i) {
        return gw.runRead<int>(
          key: 'explore_hot_page',
          action: () async {
            upstreamCalls++;
            await Future<void>.delayed(const Duration(milliseconds: 20));
            return 42;
          },
        );
      });

      final results = await Future.wait(futures);
      sw.stop();

      final m = gw.metrics;
      expect(results.length, 100000);
      expect(results.first, 42);
      expect(results.last, 42);
      expect(upstreamCalls, 1);
      expect(m.coalescedHits, 99999);
      expect(m.peakInFlight, 1);
      expect(m.failures, 0);
      expect(sw.elapsedMilliseconds, lessThan(15000));
    });

    test('multi-endpoint load balancer fails over when primary returns 503', () async {
      final gw = SupabaseGateway(
        circuitFailureThreshold: 2,
        circuitCooldown: const Duration(seconds: 30),
      );
      gw.registerEndpoints([
        'https://primary.example/cached-feed',
        'https://mirror.example/rest/v1',
      ]);

      int primaryHits = 0;
      int mirrorHits = 0;

      // First call tries primary (503) then seamlessly fails over to mirror.
      final res1 = await gw.executeRouted<String>(
        key: 'feed_req_1',
        action: (url) async {
          if (url.contains('primary')) {
            primaryHits++;
            throw StateError('503 temporarily unavailable');
          }
          mirrorHits++;
          return 'ok:$url';
        },
      );
      expect(res1, 'ok:https://mirror.example/rest/v1');
      expect(primaryHits, 1);
      expect(mirrorHits, 1);

      // Second call rotates healthy mirror cleanly.
      final res2 = await gw.executeRouted<String>(
        key: 'feed_req_2',
        action: (url) async {
          if (url.contains('primary')) {
            primaryHits++;
            throw StateError('503 temporarily unavailable');
          }
          mirrorHits++;
          return 'ok:$url';
        },
      );
      expect(res2, 'ok:https://mirror.example/rest/v1');
      expect(mirrorHits, 2);
    });

    test('BoundedLruCache caps memory after 1,00,000 unique keys', () {
      final cache = BoundedLruCache<int, String>(maxEntries: 128);
      for (int i = 0; i < 100000; i++) {
        cache.set(i, 'payload_$i', ttl: const Duration(minutes: 5));
      }
      expect(cache.length, 128);
      expect(cache.get(0), isNull); // evicted
      expect(cache.get(99999), 'payload_99999'); // hot key retained
    });

    test('1,00,000 (1 lakh) stamps score cleanly with zero crash and bounded spam value', () {
      final base = DateTime(2026, 12, 19, 9, 0);
      final cats = kCollectionCategories;
      final stamps = List<StampPost>.generate(100000, (i) {
        final isDup = i >= 1000;
        return StampPost(
          id: i + 1,
          ink: const Color(0xFF1A1A1A),
          val: 25,
          subject: isDup ? 'Repeat Item' : 'Unique Stamp $i',
          category: cats[i % cats.length],
          condition: i % 3 == 0 ? 'Mint' : 'Fine',
          rarityScore: (i % 100).toDouble(),
          isDuplicate: isDup,
          isPublic: i.isEven,
          createdAt: base.subtract(Duration(days: i % 10)),
        );
      });

      final sw = Stopwatch()..start();
      final p = ProgressionService.instance.computeFromPosts(stamps, now: base);
      sw.stop();

      expect(p.totalStamps, 100000);
      expect(p.unlockedCategories, 16);
      expect(p.duplicatesCount, 99000);
      expect(p.uniqueCount, 1000); // spam duplicates did not inflate uniqueCount
      expect(p.tier.name, 'Grandmaster');
      expect(sw.elapsedMilliseconds, lessThan(15000));
    });

    test('1,00,000 client keys generate cleanly and sanitizer handles flood', () {
      for (int i = 0; i < 100000; i++) {
        final key = CloudStampService.buildClientKey(
          userId: 'u1',
          phash: 'abc${i % 1000}',
          subject: 'Stamp $i',
          localPath: '/data/stamps/$i.webp',
        );
        expect(key.startsWith('sk_'), isTrue);
      }
      for (int i = 0; i < 10000; i++) {
        final q = sec.sanitizeSearchQuery("item$i'; DROP TABLE stamps; --");
        expect(q.contains(';'), isFalse);
      }
    });
  });
}
