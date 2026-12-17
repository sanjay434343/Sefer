import 'dart:convert';
import 'dart:math' as math;

class RarityResult {
  final double score;
  final String tier;
  final String confidence;
  final double catalogPart;
  final double agePart;
  final double condPart;
  final double variantPart;
  final String breakdownJson;

  const RarityResult({
    required this.score,
    required this.tier,
    required this.confidence,
    required this.catalogPart,
    required this.agePart,
    required this.condPart,
    required this.variantPart,
    required this.breakdownJson,
  });
}

class RarityService {
  static double catalogScore(int? printRun) {
    if (printRun == null || printRun <= 0) return 50.0;
    final s = 100.0 * (1.0 - (math.log(printRun) / math.ln10 - 3.0) / 6.0);
    return s.clamp(0.0, 100.0).toDouble();
  }

  static double ageScore(int? issueYear) {
    if (issueYear == null || issueYear <= 0) return 0.0;
    final age = (DateTime.now().year - issueYear).clamp(0, 300);
    return (age / 1.5).clamp(0.0, 100.0).toDouble();
  }

  static double conditionScore(String condition) {
    switch (condition.trim().toLowerCase()) {
      case 'mint':
        return 100.0;
      case 'lightly used':
      case 'fine':
        return 70.0;
      case 'used':
        return 50.0;
      case 'damaged':
        return 25.0;
      default:
        return 60.0;
    }
  }

  static double variantScore(String variant) {
    switch (variant.trim().toLowerCase()) {
      case 'error':
      case 'known error':
        return 100.0;
      case 'variant':
      case 'watermark / perf variant':
        return 60.0;
      default:
        return 10.0;
    }
  }

  static RarityResult compute({
    int? printRun,
    int? issueYear,
    required String condition,
    String variant = 'Plain issue',
    bool userConfirmed = true,
    bool catalogMatched = false,
    bool ocrAgreed = true,
  }) {
    final cat = catalogScore(printRun);
    final age = ageScore(issueYear);
    final cond = conditionScore(condition);
    final varScore = variantScore(variant);

    final score = 0.45 * cat + 0.15 * age + 0.15 * cond + 0.25 * varScore;
    final tier = score >= 75.0
        ? 'Very rare'
        : score >= 50.0
            ? 'Rare'
            : score >= 25.0
                ? 'Uncommon'
                : 'Common';

    final confidence = (userConfirmed && catalogMatched)
        ? 'High'
        : (userConfirmed && ocrAgreed)
            ? 'Medium'
            : 'Low';

    final breakdown = jsonEncode({
      'catalog': double.parse(cat.toStringAsFixed(1)),
      'age': double.parse(age.toStringAsFixed(1)),
      'condition': double.parse(cond.toStringAsFixed(1)),
      'variant': double.parse(varScore.toStringAsFixed(1)),
      'weights': {'catalog': 0.45, 'age': 0.15, 'condition': 0.15, 'variant': 0.25},
    });

    return RarityResult(
      score: double.parse(score.toStringAsFixed(1)),
      tier: tier,
      confidence: confidence,
      catalogPart: cat,
      agePart: age,
      condPart: cond,
      variantPart: varScore,
      breakdownJson: breakdown,
    );
  }
}
