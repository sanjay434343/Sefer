import 'package:flutter/material.dart';

import '../db/stamp_db.dart';

const List<String> kCollectionCategories = [
  'Electronics',
  'Clothing',
  'Food',
  'Home',
  'Health',
  'Beauty',
  'Sports',
  'Vehicles',
  'Toys',
  'Tools',
  'Books',
  'Animals',
  'Land',
  'Office',
  'Jewelry',
  'Music',
];

String inferCategoryFromDescription(String text) {
  final t = text.toLowerCase();
  const rules = <String, List<String>>{
    'Electronics': ['phone', 'laptop', 'computer', 'screen', 'camera', 'tv', 'television', 'speaker', 'headphone', 'electronic', 'device', 'keyboard', 'mouse', 'monitor', 'tablet'],
    'Clothing': ['shirt', 'dress', 'jacket', 'coat', 'pants', 'jeans', 'shoe', 'sneaker', 'hat', 'cap', 'clothing', 'wear', 'fashion', 'sock', 'suit'],
    'Food': ['food', 'meal', 'dish', 'plate', 'fruit', 'vegetable', 'bread', 'cake', 'coffee', 'tea', 'drink', 'pizza', 'burger', 'rice', 'snack', 'kitchen'],
    'Home': ['chair', 'table', 'sofa', 'couch', 'bed', 'shelf', 'cabinet', 'lamp', 'furniture', 'room', 'home', 'decor', 'indoor'],
    'Health': ['medicine', 'pill', 'hospital', 'doctor', 'health', 'fitness', 'vitamin', 'medical', 'clinic', 'bandage'],
    'Beauty': ['makeup', 'lipstick', 'perfume', 'cosmetic', 'skincare', 'cream', 'salon', 'hair', 'beauty', 'mirror'],
    'Sports': ['ball', 'sport', 'football', 'soccer', 'basketball', 'cricket', 'tennis', 'gym', 'workout', 'stadium', 'bicycle'],
    'Vehicles': ['car', 'bike', 'motorcycle', 'bus', 'train', 'truck', 'vehicle', 'airplane', 'boat', 'ship', 'scooter', 'wheel'],
    'Toys': ['toy', 'doll', 'lego', 'game', 'puzzle', 'teddy', 'plush', 'action figure'],
    'Tools': ['tool', 'hammer', 'wrench', 'screwdriver', 'drill', 'saw', 'pliers', 'hardware'],
    'Books': ['book', 'page', 'novel', 'magazine', 'newspaper', 'library', 'read', 'notebook', 'paper'],
    'Animals': ['dog', 'cat', 'bird', 'fish', 'horse', 'cow', 'lion', 'tiger', 'elephant', 'animal', 'pet', 'wildlife', 'insect', 'butterfly'],
    'Land': ['mountain', 'hill', 'forest', 'tree', 'river', 'lake', 'ocean', 'beach', 'park', 'garden', 'sky', 'landscape', 'outdoor', 'building', 'street', 'farm', 'crop', 'plant', 'flower'],
    'Office': ['desk', 'office', 'pen', 'pencil', 'stapler', 'printer', 'folder', 'calendar', 'document'],
    'Jewelry': ['ring', 'necklace', 'bracelet', 'watch', 'earring', 'gold', 'silver', 'diamond', 'jewelry'],
    'Music': ['guitar', 'piano', 'drum', 'violin', 'music', 'instrument', 'microphone', 'song', 'vinyl', 'record'],
  };
  var bestCategory = 'Home';
  var bestScore = 0;

  for (final entry in rules.entries) {
    var score = 0;
    for (final kw in entry.value) {
      final wordPattern = RegExp(r'\b' + RegExp.escape(kw) + r'\b');
      final wordMatches = wordPattern.allMatches(t).length;
      if (wordMatches > 0) {
        score += wordMatches * 3;
      } else if (t.contains(kw)) {
        score += 1;
      }
    }
    if (score > bestScore) {
      bestScore = score;
      bestCategory = entry.key;
    }
  }

  return bestCategory;
}

class StampPost {
  final int id;
  final String? userId;
  final String? imagePath;
  final Color ink;
  final int val;
  final String styleId;
  final String textureId;
  final String subject;
  final String country;
  final String year;
  final String? colors;
  final DateTime createdAt;
  final double? lat;
  final double? lng;
  final String category;
  final String condition;
  final double rarityScore;
  final String rarityTier;
  final int copiesCount;
  final bool isDuplicate;
  final bool isPublic;
  final int? cloudId;
  final String? clientKey;
  final DateTime? syncedAt;
  String? rawDescription;
  bool describing;
  bool liked;
  int likeCount;

  StampPost({
    required this.id,
    this.userId,
    this.imagePath,
    required this.ink,
    required this.val,
    this.styleId = 'cream_classic',
    this.textureId = 'fine_grain',
    this.subject = '',
    this.country = 'Unknown',
    this.year = '',
    this.colors = '',
    required this.createdAt,
    this.lat,
    this.lng,
    this.category = '',
    this.condition = 'Fine',
    this.rarityScore = 50.0,
    this.rarityTier = 'Common',
    this.copiesCount = 1,
    this.isDuplicate = false,
    this.isPublic = true,
    this.cloudId,
    this.clientKey,
    this.syncedAt,
    this.rawDescription,
    this.describing = false,
    this.liked = false,
    this.likeCount = 0,
  });

  /// Returns a valid category from [kCollectionCategories], inferring one if unset.
  String get resolvedCategory {
    if (kCollectionCategories.contains(category)) return category;
    return inferCategoryFromDescription('$subject ${rawDescription ?? ''}');
  }

  /// Extracts the `setting:` label from [raw] if present.
  static String extractSettingLocation(String? raw) {
    if (raw == null) return 'On-device';
    for (final line in raw.split('\n')) {
      final trimmed = line.trim();
      if (trimmed.startsWith('setting:')) {
        final rest = trimmed.substring('setting:'.length).trim();
        final first = rest.split('(').first.trim();
        if (first.isNotEmpty) return first;
      }
    }
    return 'On-device';
  }

  /// Canonical payload passed to [StampDetailScreen].
  Map<String, dynamic> toDetailExtra({
    bool isExplore = false,
    String? fallbackSubject,
  }) {
    final resolvedYear = year.isNotEmpty ? year : '${createdAt.year}';
    final resolvedSubject = subject.isNotEmpty
        ? subject
        : (fallbackSubject ?? 'Stamp #$id');
    return {
      'stamp_id': id,
      'image_path': imagePath,
      'subject': resolvedSubject,
      'country': country,
      'year': resolvedYear,
      'condition': condition,
      'copies_count': copiesCount,
      'rarity_tier': rarityTier,
      'rarity_score': rarityScore,
      'category': resolvedCategory,
      'style_id': styleId,
      'texture_id': textureId,
      'denomination': '$val',
      'colors': colors,
      'raw_description': rawDescription,
      'user_id': userId,
      'is_explore': isExplore,
      'liked': liked,
      'likes_count': likeCount,
    };
  }
}

class StampStore {
  static final ValueNotifier<List<StampPost>> posts = ValueNotifier<List<StampPost>>([]);

  static Future<void> loadFromDb() async {
    final rows = await StampDb.instance.getUserStampsWithCatalog();
    if (rows.isEmpty) {
      posts.value = [];
      return;
    }
    posts.value = rows.map((r) {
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
        colors: (r['colors'] ?? '').toString(),
        createdAt: DateTime.fromMillisecondsSinceEpoch(r['created_at'] as int),
        lat: (r['lat'] as num?)?.toDouble(),
        lng: (r['lng'] as num?)?.toDouble(),
        category: (r['category'] ?? '').toString(),
        condition: (r['condition'] ?? 'Fine').toString(),
        rarityScore: (r['rarity_score'] as num?)?.toDouble() ??
            (r['rarity'] as num?)?.toDouble() ??
            50.0,
        rarityTier: (r['rarity_tier'] ?? 'Common').toString(),
        copiesCount: (r['copies_count'] as num?)?.toInt() ?? 1,
        isDuplicate: r['duplicate_of'] != null,
        isPublic: (r['is_public'] as num?)?.toInt() != 0,
        cloudId: (r['cloud_id'] as num?)?.toInt(),
        clientKey: r['client_key'] as String?,
        syncedAt: (r['synced_at'] as num?) != null
            ? DateTime.fromMillisecondsSinceEpoch((r['synced_at'] as num).toInt())
            : null,
        rawDescription: r['raw_description'] as String?,
      );
    }).toList();
  }

  static void add(StampPost post) {
    posts.value = [post, ...posts.value];
    StampDb.instance.saveNewStamp(
      metadata: {
        'denomination': '${post.val}',
        'style_id': post.styleId,
        'texture_id': post.textureId,
        'subject': post.subject,
        'country': post.country,
        'year': post.year,
        'category': post.category,
        'condition': post.condition,
      },
      imagePath: post.imagePath,
      rawDescription: post.rawDescription,
      embedding: null,
      inkColor: post.ink.toARGB32(),
      postageVal: post.val,
      isPublic: post.isPublic,
    );
  }

  static void update() {
    posts.value = [...posts.value];
  }
}
