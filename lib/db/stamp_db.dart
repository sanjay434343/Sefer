import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:typed_data';

import 'package:path/path.dart' as p;
import 'package:shared_preferences/shared_preferences.dart';
import 'package:sqflite/sqflite.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/supabase_config.dart';
import '../services/rarity_service.dart';
import '../services/supabase_gateway.dart';

class VectorHit {
  final int stampId;
  final int userStampId;
  final double score;
  final String subject;
  final String? imagePath;

  const VectorHit({
    required this.stampId,
    required this.userStampId,
    required this.score,
    required this.subject,
    this.imagePath,
  });
}

class SimilarityCheckResult {
  final String band; // 'duplicate' | 'ask' | 'new'
  final bool exactPHash;
  final List<VectorHit> topMatches;

  const SimilarityCheckResult({
    required this.band,
    required this.exactPHash,
    required this.topMatches,
  });
}

class StampDb {
  StampDb._();
  static final StampDb instance = StampDb._();
  static Database? _db;
  static const String modelVer = 'embeddinggemma-2-440m';

  bool _ftsAvailable = true;

  String get _dbFileName {
    final uid = Supabase.instance.client.auth.currentUser?.id;
    if (uid == null || uid.isEmpty) return 'sefer_stamps_guest.db';
    final safe = uid.replaceAll(RegExp(r'[^a-zA-Z0-9_-]'), '_');
    return 'sefer_stamps_$safe.db';
  }

  Future<void> resetForUserSwitch() async {
    if (_db != null) {
      await _db!.close();
      _db = null;
    }
  }

  Future<Database> get database async {
    if (_db != null) return _db!;
    final dbPath = await getDatabasesPath();
    _db = await openDatabase(
      p.join(dbPath, _dbFileName),
      version: 6,
      onCreate: _onCreate,
      onUpgrade: _onUpgrade,
      onOpen: (db) async {
        try {
          await db.execute('ALTER TABLE stamps ADD COLUMN category TEXT');
        } catch (_) {}
        try {
          await db.execute(
            'ALTER TABLE stamps ADD COLUMN is_public INTEGER NOT NULL DEFAULT 1',
          );
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE stamps ADD COLUMN cloud_id INTEGER');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE stamps ADD COLUMN client_key TEXT');
        } catch (_) {}
        try {
          await db.execute('ALTER TABLE stamps ADD COLUMN synced_at INTEGER');
        } catch (_) {}
        await db.execute('''
          CREATE TABLE IF NOT EXISTS quest_claims (
            quest_id TEXT PRIMARY KEY,
            period_key TEXT NOT NULL,
            title TEXT NOT NULL,
            points INTEGER NOT NULL,
            claimed_at INTEGER NOT NULL
          )
        ''');
        await db.execute('''
          CREATE TABLE IF NOT EXISTS user_profile (
            id INTEGER PRIMARY KEY CHECK (id = 1),
            name TEXT NOT NULL,
            username TEXT NOT NULL UNIQUE,
            sources TEXT,
            age_group TEXT,
            gender TEXT,
            updated_at TEXT
          )
        ''');
      },
    );
    return _db!;
  }

  Future<Map<String, String>?> getUserProfile() async {
    final db = await database;
    await _ensureUserProfileTable(db);
    final rows = await db.query('user_profile', where: 'id = 1', limit: 1);
    if (rows.isNotEmpty) {
      return {
        'name': (rows.first['name'] ?? '').toString(),
        'username': (rows.first['username'] ?? '').toString(),
        'avatar': (rows.first['avatar_path'] ?? '').toString(),
      };
    }
    final user = Supabase.instance.client.auth.currentUser;
    if (user != null) {
      final name = (user.userMetadata?['full_name'] ?? '').toString();
      final username = (user.userMetadata?['username'] ?? '').toString();
      final avatar = (user.userMetadata?['avatar_url'] ?? '').toString();
      if (name.isNotEmpty || username.isNotEmpty || avatar.isNotEmpty) {
        return {'name': name, 'username': username, 'avatar': avatar};
      }
    }
    return null;
  }

  Future<void> _ensureUserProfileTable(Database db) async {
    await db.execute('''
      CREATE TABLE IF NOT EXISTS user_profile (
        id INTEGER PRIMARY KEY CHECK (id = 1),
        name TEXT NOT NULL,
        username TEXT NOT NULL UNIQUE,
        sources TEXT,
        age_group TEXT,
        gender TEXT,
        avatar_path TEXT,
        updated_at TEXT
      )
    ''');
    try {
      await db.execute('ALTER TABLE user_profile ADD COLUMN avatar_path TEXT');
    } catch (_) {}
  }

  /// Checks whether [username] (case-insensitive) is available via indexed RPC.
  Future<bool> isUsernameAvailable(String username) async {
    final clean = username.trim().toLowerCase();
    if (clean.isEmpty) return false;
    final client = Supabase.instance.client;
    try {
      final res = await SupabaseGateway.instance.runRead<dynamic>(
        key: 'check_username_$clean',
        action: () => client.rpc(
          'check_username_available',
          params: {'p_username': clean},
        ),
        maxRetries: 1,
      );
      if (res is bool) return res;
    } catch (_) {}
    return true;
  }

  /// Saves profile locally, writes ONLY public display columns to `profiles`,
  /// and isolates PII (`sources`, `age_group`, `gender`) inside owner-only
  /// `user_private_settings`. Skips re-uploading unchanged avatars.
  Future<void> saveUserProfile({
    required String name,
    required String username,
    required List<String> sources,
    String? ageGroup,
    String? gender,
    String? avatarPath,
  }) async {
    final cleanName = name.trim();
    final cleanUser = username.trim().toLowerCase();
    final db = await database;
    await _ensureUserProfileTable(db);
    await db.insert('user_profile', {
      'id': 1,
      'name': cleanName,
      'username': cleanUser,
      'sources': jsonEncode(sources),
      'age_group': ageGroup,
      'gender': gender,
      'avatar_path': avatarPath,
      'updated_at': DateTime.now().toIso8601String(),
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    final client = Supabase.instance.client;
    if (client.auth.currentSession != null) {
      final uid = client.auth.currentUser!.id;
      String? avatarUrl;
      if (avatarPath != null && avatarPath.isNotEmpty) {
        if (avatarPath.startsWith('http')) {
          avatarUrl = avatarPath;
        } else {
          final prefs = await SharedPreferences.getInstance();
          final lastKey = 'last_uploaded_avatar_$uid';
          final file = File(avatarPath);
          if (await file.exists()) {
            final sig =
                '${file.path}:${await file.length()}:${(await file.lastModified()).millisecondsSinceEpoch}';
            if (prefs.getString(lastKey) != sig) {
              try {
                final bytes = await file.readAsBytes();
                final isWebp = avatarPath.toLowerCase().endsWith('.webp');
                final ext = isWebp ? 'webp' : 'jpg';
                final contentType = isWebp ? 'image/webp' : 'image/jpeg';
                final storagePath = 'avatars/$uid.$ext';
                await SupabaseGateway.instance.runStorage(
                  action: () => client.storage
                      .from(SupabaseConfig.stampsBucket)
                      .uploadBinary(
                        storagePath,
                        bytes,
                        fileOptions: FileOptions(
                          upsert: true,
                          contentType: contentType,
                          cacheControl: '31536000',
                        ),
                      ),
                );
                final baseUrl = client.storage
                    .from(SupabaseConfig.stampsBucket)
                    .getPublicUrl(storagePath);
                avatarUrl = '$baseUrl?v=${DateTime.now().millisecondsSinceEpoch}';
                await prefs.setString(lastKey, sig);
              } catch (_) {}
            }
          }
        }
      }
      try {
        await SupabaseGateway.instance.runWrite(
          action: () => client.auth.updateUser(
            UserAttributes(
              data: {
                'full_name': cleanName,
                'username': cleanUser,
                'avatar_url': ?avatarUrl,
              },
            ),
          ),
        );
      } catch (_) {}
      // Public display profile ONLY — zero demographic PII columns here.
      try {
        await SupabaseGateway.instance.runWrite(
          action: () => client.from('profiles').upsert({
            'id': uid,
            'full_name': cleanName,
            'username': cleanUser,
            'avatar_url': ?avatarUrl,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }),
        );
      } catch (_) {}
      // Strictly owner-only demographic PII table.
      try {
        await SupabaseGateway.instance.runWrite(
          action: () => client.from('user_private_settings').upsert({
            'user_id': uid,
            'sources': sources,
            'age_group': ageGroup,
            'gender': gender,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          }),
        );
      } catch (_) {}
    }
  }

  Future<void> _onCreate(Database db, int version) async {
    await db.execute('''
      CREATE TABLE stamps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        country TEXT,
        year TEXT,
        denomination TEXT,
        catalog_no TEXT,
        title TEXT,
        print_run INTEGER,
        colors TEXT,
        subject TEXT,
        visible_text TEXT,
        perforation TEXT,
        condition_guess TEXT,
        category TEXT,
        is_public INTEGER NOT NULL DEFAULT 1,
        cloud_id INTEGER,
        client_key TEXT,
        synced_at INTEGER,
        style_id TEXT,
        texture_id TEXT,
        phash TEXT,
        image_path TEXT,
        raw_description TEXT,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE user_stamps (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        stamp_id INTEGER NOT NULL,
        condition TEXT,
        duplicate_of INTEGER,
        copies_count INTEGER NOT NULL DEFAULT 1,
        ink_color INTEGER NOT NULL,
        postage_val INTEGER NOT NULL,
        rarity REAL NOT NULL DEFAULT 50.0,
        variant TEXT DEFAULT 'Plain issue',
        thumb_path TEXT,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (stamp_id) REFERENCES stamps(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE embeddings (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        stamp_id INTEGER NOT NULL,
        user_stamp_id INTEGER,
        vector_json TEXT,
        vec BLOB,
        phash_int INTEGER,
        model_ver TEXT,
        created_at INTEGER NOT NULL,
        FOREIGN KEY (stamp_id) REFERENCES stamps(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE rarity_scores (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        stamp_id INTEGER NOT NULL UNIQUE,
        score REAL NOT NULL,
        tier TEXT NOT NULL,
        confidence TEXT DEFAULT 'Medium',
        breakdown_json TEXT,
        updated_at INTEGER NOT NULL,
        FOREIGN KEY (stamp_id) REFERENCES stamps(id)
      )
    ''');

    await db.execute('''
      CREATE TABLE albums (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        name TEXT NOT NULL,
        description TEXT,
        rule_json TEXT,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE album_items (
        album_id INTEGER NOT NULL,
        stamp_id INTEGER NOT NULL,
        PRIMARY KEY (album_id, stamp_id)
      )
    ''');

    await db.execute('''
      CREATE TABLE wishlist (
        id INTEGER PRIMARY KEY AUTOINCREMENT,
        stamp_id INTEGER,
        country TEXT,
        year TEXT,
        denomination TEXT,
        subject TEXT,
        notes TEXT,
        created_at INTEGER NOT NULL
      )
    ''');

    await db.execute('''
      CREATE TABLE quest_claims (
        quest_id TEXT PRIMARY KEY,
        period_key TEXT NOT NULL,
        title TEXT NOT NULL,
        points INTEGER NOT NULL,
        claimed_at INTEGER NOT NULL
      )
    ''');

    await _createIndexesAndFts(db);
  }

  Future<void> _onUpgrade(Database db, int oldVersion, int newVersion) async {
    if (oldVersion < 2) {
      Future<void> tryExec(String sql) async {
        try {
          await db.execute(sql);
        } catch (_) {}
      }

      await tryExec('ALTER TABLE stamps ADD COLUMN catalog_no TEXT');
      await tryExec('ALTER TABLE stamps ADD COLUMN title TEXT');
      await tryExec('ALTER TABLE stamps ADD COLUMN print_run INTEGER');
      await tryExec(
        'ALTER TABLE user_stamps ADD COLUMN rarity REAL NOT NULL DEFAULT 50.0',
      );
      await tryExec(
        "ALTER TABLE user_stamps ADD COLUMN variant TEXT DEFAULT 'Plain issue'",
      );
      await tryExec('ALTER TABLE user_stamps ADD COLUMN thumb_path TEXT');
      await tryExec('ALTER TABLE embeddings ADD COLUMN user_stamp_id INTEGER');
      await tryExec('ALTER TABLE embeddings ADD COLUMN vec BLOB');
      await tryExec('ALTER TABLE embeddings ADD COLUMN phash_int INTEGER');
      await tryExec('ALTER TABLE embeddings ADD COLUMN model_ver TEXT');
      await tryExec(
        "ALTER TABLE rarity_scores ADD COLUMN confidence TEXT DEFAULT 'Medium'",
      );
      await tryExec('ALTER TABLE rarity_scores ADD COLUMN breakdown_json TEXT');
      await tryExec('ALTER TABLE albums ADD COLUMN rule_json TEXT');
      await tryExec('ALTER TABLE wishlist ADD COLUMN stamp_id INTEGER');
      await tryExec('''
        CREATE TABLE IF NOT EXISTS album_items (
          album_id INTEGER NOT NULL,
          stamp_id INTEGER NOT NULL,
          PRIMARY KEY (album_id, stamp_id)
        )
      ''');
      await _createIndexesAndFts(db);
    }
    if (oldVersion < 3) {
      Future<void> tryExec(String sql) async {
        try {
          await db.execute(sql);
        } catch (_) {}
      }

      await tryExec('ALTER TABLE stamps ADD COLUMN style_id TEXT');
      await tryExec('ALTER TABLE stamps ADD COLUMN texture_id TEXT');
    }
    if (oldVersion < 4) {
      try {
        await db.execute('ALTER TABLE stamps ADD COLUMN category TEXT');
      } catch (_) {}
    }
    if (oldVersion < 5) {
      try {
        await db.execute(
          'ALTER TABLE stamps ADD COLUMN is_public INTEGER NOT NULL DEFAULT 1',
        );
      } catch (_) {}
      await db.execute('''
        CREATE TABLE IF NOT EXISTS quest_claims (
          quest_id TEXT PRIMARY KEY,
          period_key TEXT NOT NULL,
          title TEXT NOT NULL,
          points INTEGER NOT NULL,
          claimed_at INTEGER NOT NULL
        )
      ''');
    }
    if (oldVersion < 6) {
      for (final sql in const [
        'ALTER TABLE stamps ADD COLUMN cloud_id INTEGER',
        'ALTER TABLE stamps ADD COLUMN client_key TEXT',
        'ALTER TABLE stamps ADD COLUMN synced_at INTEGER',
      ]) {
        try {
          await db.execute(sql);
        } catch (_) {}
      }
    }
  }

  Future<void> _createIndexesAndFts(Database db) async {
    Future<void> tryExec(String sql) async {
      try {
        await db.execute(sql);
      } catch (_) {}
    }

    await tryExec(
      'CREATE INDEX IF NOT EXISTS idx_us_rarity ON user_stamps(rarity DESC, id DESC)',
    );
    await tryExec(
      'CREATE INDEX IF NOT EXISTS idx_st_country ON stamps(country, year)',
    );
    await tryExec(
      'CREATE INDEX IF NOT EXISTS idx_us_stamp ON user_stamps(stamp_id)',
    );
    await tryExec(
      'CREATE INDEX IF NOT EXISTS idx_us_dup ON user_stamps(duplicate_of)',
    );
    await tryExec(
      'CREATE INDEX IF NOT EXISTS idx_emb_stamp ON embeddings(stamp_id)',
    );

    try {
      await db.execute('''
        CREATE VIRTUAL TABLE IF NOT EXISTS stamp_fts USING fts5(
          subject, country, visible_text, raw_description,
          tokenize = 'porter unicode61',
          content = 'stamps',
          content_rowid = 'id'
        )
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS stamps_ai AFTER INSERT ON stamps BEGIN
          INSERT INTO stamp_fts(rowid, subject, country, visible_text, raw_description)
          VALUES (new.id, new.subject, new.country, new.visible_text, new.raw_description);
        END
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS stamps_ad AFTER DELETE ON stamps BEGIN
          INSERT INTO stamp_fts(stamp_fts, rowid, subject, country, visible_text, raw_description)
          VALUES ('delete', old.id, old.subject, old.country, old.visible_text, old.raw_description);
        END
      ''');
      await db.execute('''
        CREATE TRIGGER IF NOT EXISTS stamps_au AFTER UPDATE ON stamps BEGIN
          INSERT INTO stamp_fts(stamp_fts, rowid, subject, country, visible_text, raw_description)
          VALUES ('delete', old.id, old.subject, old.country, old.visible_text, old.raw_description);
          INSERT INTO stamp_fts(rowid, subject, country, visible_text, raw_description)
          VALUES (new.id, new.subject, new.country, new.visible_text, new.raw_description);
        END
      ''');
    } catch (_) {
      _ftsAvailable = false;
    }
  }

  static int parseHexPHash(String hex) {
    if (hex.isEmpty) return 0;
    return int.tryParse(hex, radix: 16) ?? 0;
  }

  static int hamming(int a, int b) {
    var x = a ^ b;
    var count = 0;
    while (x != 0) {
      x &= x - 1;
      count++;
    }
    return count;
  }

  /// L2-normalise float vector and quantise to int8 (-127..127) for 4x smaller storage.
  static Int8List quantizeInt8(List<double> vec) {
    double normSq = 0;
    for (final v in vec) {
      normSq += v * v;
    }
    final norm = math.sqrt(normSq);
    final out = Int8List(vec.length);
    if (norm <= 0) return out;
    for (int i = 0; i < vec.length; i++) {
      out[i] = ((vec[i] / norm) * 127.0).round().clamp(-127, 127);
    }
    return out;
  }

  static double _cosineInt8(Int8List a, Int8List b) {
    if (a.length != b.length || a.isEmpty) return 0.0;
    int dot = 0;
    int na = 0;
    int nb = 0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    final denom = math.sqrt(na) * math.sqrt(nb);
    return denom > 0 ? dot / denom : 0.0;
  }

  static double _cosineFloat(List<double> a, List<double> b) {
    if (a.length != b.length || a.isEmpty) return 0.0;
    double dot = 0, na = 0, nb = 0;
    for (int i = 0; i < a.length; i++) {
      dot += a[i] * b[i];
      na += a[i] * a[i];
      nb += b[i] * b[i];
    }
    final denom = math.sqrt(na) * math.sqrt(nb);
    return denom > 0 ? dot / denom : 0.0;
  }

  /// 3-band similarity check:
  ///   pHash Hamming <= 6 OR cosine >= 0.95 -> 'duplicate'
  ///   0.85 <= cosine < 0.95               -> 'ask'
  ///   < 0.85                              -> 'new'
  Future<SimilarityCheckResult> findSimilarStamps(
    int newPhash,
    List<double> floatVec, {
    int topK = 5,
  }) async {
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT e.stamp_id, e.user_stamp_id, e.vec, e.vector_json, e.phash_int,
             s.subject, s.image_path
      FROM embeddings e
      JOIN stamps s ON s.id = e.stamp_id
    ''');

    final qInt8 = quantizeInt8(floatVec);
    bool exactPHash = false;
    final hits = <VectorHit>[];

    for (final row in rows) {
      final stampId = row['stamp_id'] as int;
      final userStampId = (row['user_stamp_id'] as int?) ?? stampId;
      final storedHash = row['phash_int'] as int?;
      if (newPhash != 0 && storedHash != null && storedHash != 0) {
        if (hamming(newPhash, storedHash) <= 6) {
          exactPHash = true;
        }
      }

      double score = 0.0;
      final blob = row['vec'] as Uint8List?;
      if (blob != null && blob.isNotEmpty) {
        score = _cosineInt8(
          qInt8,
          Int8List.view(blob.buffer, blob.offsetInBytes, blob.lengthInBytes),
        );
      } else if (row['vector_json'] != null) {
        final raw = jsonDecode(row['vector_json'] as String) as List;
        final stored = raw.map((e) => (e as num).toDouble()).toList();
        score = _cosineFloat(floatVec, stored);
      }

      hits.add(
        VectorHit(
          stampId: stampId,
          userStampId: userStampId,
          score: score,
          subject: (row['subject'] ?? 'Stamp #$stampId').toString(),
          imagePath: row['image_path'] as String?,
        ),
      );
    }

    hits.sort((a, b) => b.score.compareTo(a.score));
    final top = hits.take(topK).toList();
    final bestScore = top.isNotEmpty ? top.first.score : 0.0;

    final String band;
    if (exactPHash || bestScore >= 0.95) {
      band = 'duplicate';
    } else if (bestScore >= 0.85) {
      band = 'ask';
    } else {
      band = 'new';
    }

    return SimilarityCheckResult(
      band: band,
      exactPHash: exactPHash,
      topMatches: top,
    );
  }

  Future<int?> findDuplicateByEmbedding(
    List<double> vec, {
    double threshold = 0.95,
  }) async {
    final res = await findSimilarStamps(0, vec, topK: 1);
    if (res.topMatches.isNotEmpty && res.topMatches.first.score >= threshold) {
      return res.topMatches.first.stampId;
    }
    return null;
  }

  Future<int> saveNewStamp({
    required Map<String, dynamic> metadata,
    required String? imagePath,
    required String? rawDescription,
    required List<double>? embedding,
    required int inkColor,
    required int postageVal,
    String? phash,
    bool isPublic = true,
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;
    final condition = (metadata['condition'] ?? 'Fine').toString();
    final variant = (metadata['variant'] ?? 'Plain issue').toString();
    final yearInt = int.tryParse('${metadata['year'] ?? ''}');
    final printRun = int.tryParse('${metadata['print_run'] ?? ''}');

    final rarity = RarityService.compute(
      printRun: printRun,
      issueYear: yearInt,
      condition: condition,
      variant: variant,
    );

    final stampId = await db.insert('stamps', {
      'country': metadata['country'] ?? 'Unknown',
      'year': metadata['year'] ?? '',
      'denomination': metadata['denomination'] ?? '$postageVal',
      'print_run': printRun,
      'colors': metadata['colors'] ?? '',
      'subject': metadata['subject'] ?? '',
      'visible_text': metadata['visible_text'] ?? '',
      'perforation': metadata['perforation'] ?? 'perforated',
      'condition_guess': condition,
      'category': metadata['category'] ?? '',
      'is_public': isPublic ? 1 : 0,
      'style_id': metadata['style_id'] ?? 'cream_classic',
      'texture_id': metadata['texture_id'] ?? 'fine_grain',
      'phash': phash ?? '',
      'image_path': imagePath,
      'raw_description': rawDescription,
      'created_at': now,
    });

    final userStampId = await db.insert('user_stamps', {
      'stamp_id': stampId,
      'condition': condition,
      'duplicate_of': null,
      'copies_count': 1,
      'ink_color': inkColor,
      'postage_val': postageVal,
      'rarity': rarity.score,
      'variant': variant,
      'created_at': now,
    });

    if (embedding != null && embedding.isNotEmpty) {
      final int8Vec = quantizeInt8(embedding);
      await db.insert('embeddings', {
        'stamp_id': stampId,
        'user_stamp_id': userStampId,
        'vector_json': '',
        'vec': Uint8List.view(int8Vec.buffer),
        'phash_int': parseHexPHash(phash ?? ''),
        'model_ver': modelVer,
        'created_at': now,
      });
    }

    await db.insert('rarity_scores', {
      'stamp_id': stampId,
      'score': rarity.score,
      'tier': rarity.tier,
      'confidence': rarity.confidence,
      'breakdown_json': rarity.breakdownJson,
      'updated_at': now,
    }, conflictAlgorithm: ConflictAlgorithm.replace);

    return stampId;
  }

  Future<void> markDuplicate({
    required int existingStampId,
    required int inkColor,
    required int postageVal,
    String condition = 'Fine',
  }) async {
    final db = await database;
    final now = DateTime.now().millisecondsSinceEpoch;

    await db.rawUpdate(
      'UPDATE user_stamps SET copies_count = copies_count + 1 WHERE stamp_id = ? AND duplicate_of IS NULL',
      [existingStampId],
    );

    await db.insert('user_stamps', {
      'stamp_id': existingStampId,
      'condition': condition,
      'duplicate_of': existingStampId,
      'copies_count': 1,
      'ink_color': inkColor,
      'postage_val': postageVal,
      'rarity': 50.0,
      'created_at': now,
    });
  }

  /// Keyset-paged collection query (avoids OFFSET).
  Future<List<Map<String, dynamic>>> getCollectionPage({
    double? lastRarity,
    int? lastId,
    String filter = 'All',
    int limit = 50,
  }) async {
    final db = await database;
    final where = <String>[];
    final args = <Object?>[];

    if (lastRarity != null && lastId != null) {
      where.add('(u.rarity < ? OR (u.rarity = ? AND u.id < ?))');
      args.addAll([lastRarity, lastRarity, lastId]);
    }
    switch (filter) {
      case 'Rare':
        where.add(
          "(r.tier = 'Rare' OR r.tier = 'Very rare' OR r.tier = 'Uncommon')",
        );
        break;
      case 'Duplicates':
        where.add('(u.copies_count > 1 OR u.duplicate_of IS NOT NULL)');
        break;
      case 'Country':
        where.add(
          "s.country IS NOT NULL AND s.country != 'Unknown' AND s.country != ''",
        );
        break;
      case 'Year':
        where.add("s.year IS NOT NULL AND s.year != ''");
        break;
    }

    final whereSql = where.isEmpty ? '' : 'WHERE ${where.join(' AND ')}';
    return db.rawQuery(
      '''
      SELECT u.id AS user_stamp_id, u.stamp_id, u.condition, u.duplicate_of,
             u.copies_count, u.ink_color, u.postage_val, u.rarity, u.variant, u.created_at,
             s.image_path, s.raw_description, s.subject, s.country, s.year, s.denomination,
             s.colors, s.visible_text, s.perforation, s.print_run, s.category, s.is_public,
             s.cloud_id, s.client_key, s.synced_at, s.style_id, s.texture_id,
             r.score AS rarity_score, r.tier AS rarity_tier, r.confidence, r.breakdown_json
      FROM user_stamps u
      JOIN stamps s ON u.stamp_id = s.id
      LEFT JOIN rarity_scores r ON s.id = r.stamp_id
      $whereSql
      ORDER BY u.rarity DESC, u.id DESC
      LIMIT ?
    ''',
      [...args, limit],
    );
  }

  Future<List<Map<String, dynamic>>> getUserStampsWithCatalog() =>
      getCollectionPage(limit: 200);

  /// FTS5 + BM25 search with LIKE fallback.
  Future<List<Map<String, dynamic>>> searchStamps(String query) async {
    final db = await database;
    final clean = query.trim();
    if (clean.isEmpty) return getCollectionPage(limit: 30);

    if (_ftsAvailable) {
      try {
        final tokens = clean
            .split(RegExp(r'\s+'))
            .where((t) => t.isNotEmpty)
            .map((t) => '${t.replaceAll(RegExp(r'[^a-zA-Z0-9]'), '')}*')
            .where((t) => t.length > 1)
            .join(' AND ');
        if (tokens.isNotEmpty) {
          final ftsRows = await db.rawQuery(
            '''
            SELECT u.id AS user_stamp_id, u.stamp_id, u.condition, u.duplicate_of,
                   u.copies_count, u.ink_color, u.postage_val, u.rarity, u.created_at,
                   s.image_path, s.raw_description, s.subject, s.country, s.year,
                   s.category, s.style_id, s.texture_id,
                   r.score AS rarity_score, r.tier AS rarity_tier, r.confidence, r.breakdown_json
            FROM stamp_fts f
            JOIN stamps s ON s.id = f.rowid
            JOIN user_stamps u ON u.stamp_id = s.id
            LEFT JOIN rarity_scores r ON s.id = r.stamp_id
            WHERE stamp_fts MATCH ?
            ORDER BY bm25(stamp_fts)
            LIMIT 30
          ''',
            [tokens],
          );
          if (ftsRows.isNotEmpty) return ftsRows;
        }
      } catch (_) {}
    }

    final like = '%$clean%';
    return db.rawQuery(
      '''
      SELECT u.id AS user_stamp_id, u.stamp_id, u.condition, u.duplicate_of,
             u.copies_count, u.ink_color, u.postage_val, u.rarity, u.created_at,
             s.image_path, s.raw_description, s.subject, s.country, s.year,
             r.score AS rarity_score, r.tier AS rarity_tier, r.confidence, r.breakdown_json
      FROM user_stamps u
      JOIN stamps s ON u.stamp_id = s.id
      LEFT JOIN rarity_scores r ON s.id = r.stamp_id
      WHERE s.subject LIKE ? OR s.country LIKE ? OR s.visible_text LIKE ? OR s.raw_description LIKE ?
      ORDER BY u.rarity DESC, u.id DESC
      LIMIT 30
    ''',
      [like, like, like, like],
    );
  }

  Future<List<Map<String, dynamic>>> searchByEmbedding(
    List<double> queryVec, {
    int limit = 20,
  }) async {
    if (queryVec.isEmpty) return [];
    final db = await database;
    final rows = await db.rawQuery('''
      SELECT u.id AS user_stamp_id, u.stamp_id, u.condition, u.duplicate_of,
             u.copies_count, u.ink_color, u.postage_val, u.rarity, u.variant, u.created_at,
             s.image_path, s.raw_description, s.subject, s.country, s.year,
             s.colors, s.visible_text, s.perforation, s.print_run, s.category, s.style_id, s.texture_id,
             r.score AS rarity_score, r.tier AS rarity_tier, r.confidence, r.breakdown_json,
             e.vec, e.vector_json
      FROM embeddings e
      JOIN stamps s ON s.id = e.stamp_id
      JOIN user_stamps u ON u.stamp_id = s.id
      LEFT JOIN rarity_scores r ON s.id = r.stamp_id
      WHERE u.duplicate_of IS NULL
    ''');

    final qInt8 = quantizeInt8(queryVec);
    final scored = <({double score, Map<String, dynamic> row})>[];
    for (final row in rows) {
      double score = 0.0;
      final blob = row['vec'] as Uint8List?;
      if (blob != null && blob.isNotEmpty) {
        score = _cosineInt8(
          qInt8,
          Int8List.view(blob.buffer, blob.offsetInBytes, blob.lengthInBytes),
        );
      } else if (row['vector_json'] != null &&
          (row['vector_json'] as String).isNotEmpty) {
        final raw = jsonDecode(row['vector_json'] as String) as List;
        final stored = raw.map((e) => (e as num).toDouble()).toList();
        score = _cosineFloat(queryVec, stored);
      }
      if (score > 0.15) {
        scored.add((score: score, row: row));
      }
    }
    scored.sort((a, b) => b.score.compareTo(a.score));
    return scored.take(limit).map((e) => e.row).toList();
  }

  /// Reciprocal Rank Fusion merge for hybrid lists.
  static Map<int, double> rrf(List<List<int>> rankedLists, {int k = 60}) {
    final score = <int, double>{};
    for (final list in rankedLists) {
      for (var r = 0; r < list.length; r++) {
        score[list[r]] = (score[list[r]] ?? 0) + 1.0 / (k + r + 1);
      }
    }
    return score;
  }

  // ---- Albums ----
  Future<List<Map<String, dynamic>>> getAlbumsWithCounts() async {
    final db = await database;
    return db.rawQuery('''
      SELECT a.*, COUNT(ai.stamp_id) AS stamp_count
      FROM albums a
      LEFT JOIN album_items ai ON ai.album_id = a.id
      GROUP BY a.id
      ORDER BY a.created_at DESC
    ''');
  }

  Future<int> createAlbum(String name, String description) async {
    final db = await database;
    return db.insert('albums', {
      'name': name,
      'description': description,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // ---- Wishlist ----
  Future<List<Map<String, dynamic>>> getWishlist() async {
    final db = await database;
    return db.query('wishlist', orderBy: 'created_at DESC');
  }

  Future<int> addWishlistItem({
    required String country,
    required String year,
    required String denomination,
    required String subject,
    required String notes,
  }) async {
    final db = await database;
    return db.insert('wishlist', {
      'country': country,
      'year': year,
      'denomination': denomination,
      'subject': subject,
      'notes': notes,
      'created_at': DateTime.now().millisecondsSinceEpoch,
    });
  }

  // ---- Sync Tracking (prevents duplicate cloud uploads) ----
  Future<void> markStampSynced({
    required int localStampId,
    required int cloudId,
    required String clientKey,
  }) async {
    final db = await database;
    await db.update(
      'stamps',
      {
        'cloud_id': cloudId,
        'client_key': clientKey,
        'synced_at': DateTime.now().millisecondsSinceEpoch,
      },
      where: 'id = ?',
      whereArgs: [localStampId],
    );
  }

  Future<List<Map<String, dynamic>>> getUnsyncedStamps({
    int limit = 200,
  }) async {
    final db = await database;
    return db.rawQuery(
      '''
      SELECT u.id AS user_stamp_id, u.stamp_id, u.condition, u.duplicate_of,
             u.copies_count, u.ink_color, u.postage_val, u.rarity, u.variant, u.created_at,
             s.image_path, s.raw_description, s.subject, s.country, s.year, s.denomination,
             s.colors, s.phash, s.category, s.is_public, s.cloud_id, s.client_key,
             s.style_id, s.texture_id, r.score AS rarity_score
      FROM user_stamps u
      JOIN stamps s ON u.stamp_id = s.id
      LEFT JOIN rarity_scores r ON s.id = r.stamp_id
      WHERE u.duplicate_of IS NULL AND (s.cloud_id IS NULL OR s.synced_at IS NULL)
      ORDER BY u.id ASC
      LIMIT ?
      ''',
      [limit],
    );
  }

  // ---- Quests ----
  Future<Set<String>> getClaimedQuestIds() async {
    final db = await database;
    final rows = await db.query('quest_claims', columns: ['quest_id']);
    return rows
        .map((r) => (r['quest_id'] ?? '').toString())
        .where((id) => id.isNotEmpty)
        .toSet();
  }

  Future<int> getTotalClaimedQuestPoints() async {
    final db = await database;
    return Sqflite.firstIntValue(
          await db.rawQuery('SELECT COALESCE(SUM(points), 0) FROM quest_claims'),
        ) ??
        0;
  }

  Future<void> claimQuest({
    required String questId,
    required String periodKey,
    required String title,
    required int points,
  }) async {
    final db = await database;
    await db.insert('quest_claims', {
      'quest_id': questId,
      'period_key': periodKey,
      'title': title,
      'points': points,
      'claimed_at': DateTime.now().millisecondsSinceEpoch,
    }, conflictAlgorithm: ConflictAlgorithm.ignore);
  }

  // ---- Stats ----
  Future<Map<String, dynamic>> getStats() async {
    final db = await database;
    final total =
        Sqflite.firstIntValue(
          await db.rawQuery('SELECT COUNT(*) FROM user_stamps'),
        ) ??
        0;
    final dups =
        Sqflite.firstIntValue(
          await db.rawQuery(
            'SELECT COUNT(*) FROM user_stamps WHERE copies_count > 1 OR duplicate_of IS NOT NULL',
          ),
        ) ??
        0;
    final tiers = await db.rawQuery('''
      SELECT COALESCE(r.tier, 'Common') AS tier, COUNT(*) AS cnt
      FROM user_stamps u
      LEFT JOIN rarity_scores r ON u.stamp_id = r.stamp_id
      GROUP BY COALESCE(r.tier, 'Common')
    ''');
    final countries = await db.rawQuery('''
      SELECT COALESCE(NULLIF(s.country, ''), 'Unknown') AS country, COUNT(*) AS cnt
      FROM user_stamps u
      JOIN stamps s ON u.stamp_id = s.id
      GROUP BY COALESCE(NULLIF(s.country, ''), 'Unknown')
      ORDER BY cnt DESC
      LIMIT 6
    ''');
    return {
      'total': total,
      'duplicates': dups,
      'tiers': tiers,
      'countries': countries,
    };
  }

  Future<String> exportCsv() async {
    final rows = await getCollectionPage(limit: 10000);
    final buf = StringBuffer(
      'id,stamp_id,country,year,denomination,subject,condition,copies,rarity_score,rarity_tier\n',
    );
    for (final r in rows) {
      String esc(Object? v) =>
          '"${(v ?? '').toString().replaceAll('"', '""')}"';
      buf.writeln(
        [
          r['user_stamp_id'],
          r['stamp_id'],
          esc(r['country']),
          esc(r['year']),
          esc(r['denomination']),
          esc(r['subject']),
          esc(r['condition']),
          r['copies_count'],
          r['rarity_score'] ?? 50,
          esc(r['rarity_tier'] ?? 'Common'),
        ].join(','),
      );
    }
    return buf.toString();
  }

  Future<void> clearAllData() async {
    final db = await database;
    await db.delete('album_items');
    await db.delete('albums');
    await db.delete('wishlist');
    await db.delete('rarity_scores');
    await db.delete('embeddings');
    await db.delete('user_stamps');
    await db.delete('quest_claims');
    await db.delete('stamps');
  }
}
