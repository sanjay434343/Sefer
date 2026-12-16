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
  String? rawDescription;
  bool describing;
  bool liked;
  int likeCount;

  StampPost({
    required this.id,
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
    this.rawDescription,
    this.describing = false,
    this.liked = false,
    this.likeCount = 0,
  });
}

class StampStore {
  static final ValueNotifier<List<StampPost>> posts = ValueNotifier<List<StampPost>>([]);

  static List<StampPost> _mockPosts() {
    final now = DateTime.now();
    return [
      StampPost(
        id: 1,
        ink: const Color(0xFF1A1A1A),
        val: 25,
        styleId: 'cream_classic',
        textureId: 'fine_grain',
        subject: 'Misty Pines',
        country: 'Japan',
        year: '${now.year}',
        createdAt: DateTime(now.year, now.month, 3, 10, 15),
        rawDescription: 'DESCRIPTION: This photo clearly captures a golden retriever dog. The subject seems to be running actively. The scene is set in an open park, framed as a medium-distance shot. It is lit by bright natural daylight, giving the moment a lively and expressive feel.\n  setting: in an open park (82%)',
      ),
      StampPost(
        id: 2,
        ink: const Color(0xFF243B2C),
        val: 50,
        styleId: 'mint_sage',
        textureId: 'halftone_dots',
        subject: 'Morning Cup',
        country: 'India',
        year: '${now.year}',
        createdAt: DateTime(now.year, now.month, 7, 16, 40),
        rawDescription: 'DESCRIPTION: This photo clearly captures a coffee mug or teacup. It is resting neatly on a surface. The scene is set at a study or office desk, framed as a tight close-up shot. It is bathed in soft warm indoor light, giving the moment a cozy and grounded feel.\n  setting: at a study or office desk (76%)',
      ),
      StampPost(
        id: 3,
        ink: const Color(0xFF3B2A17),
        val: 10,
        styleId: 'amber_sepia',
        textureId: 'vignette_burn',
        subject: 'Eiffel Tower',
        country: 'France',
        year: '${now.year}',
        createdAt: DateTime(now.year, now.month, 11, 8, 30),
        rawDescription: 'DESCRIPTION: This photo clearly captures the Eiffel Tower. It is standing outdoors. The scene is set along a city street or sidewalk, framed as a wide-angle view. It is lit by bright natural daylight, giving the moment a calm and peaceful feel.\n  setting: along a city street or sidewalk (89%)',
      ),
      StampPost(
        id: 4,
        ink: const Color(0xFF5A1F2E),
        val: 75,
        styleId: 'rose_vintage',
        textureId: 'crosshatch',
        subject: 'Garden Rose',
        country: 'UK',
        year: '${now.year}',
        createdAt: DateTime(now.year, now.month, 14, 18, 20),
        rawDescription: 'DESCRIPTION: This photo clearly captures a colorful blooming flower. It is captured with clear surface textures. The scene is set in a green garden or yard, framed as a tight close-up shot. It is showing balanced, gentle lighting, giving the moment a warm and personal feel.\n  setting: in a green garden or yard (84%)',
      ),
    ];
  }

  static Future<void> loadFromDb() async {
    final rows = await StampDb.instance.getUserStampsWithCatalog();
    if (rows.isEmpty) return;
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
      },
      imagePath: post.imagePath,
      rawDescription: post.rawDescription,
      embedding: null,
      inkColor: post.ink.toARGB32(),
      postageVal: post.val,
    );
  }

  static void update() {
    posts.value = [...posts.value];
  }
}
