import 'package:flutter/material.dart';

/// Metadata for a single 0–10 student performance evaluation criterion.
class RatingCriterionInfo {
  const RatingCriterionInfo({
    required this.key,
    required this.title,
    required this.description,
    required this.icon,
  });

  final String key;
  final String title;
  final String description;
  final IconData icon;

  static const List<RatingCriterionInfo> criteria = [
    RatingCriterionInfo(
      key: 'body_language',
      title: 'Body Language',
      description:
          'Body posture, hand gestures, eye contact, and physical presentation',
      icon: Icons.accessibility_new_rounded,
    ),
    RatingCriterionInfo(
      key: 'performance',
      title: 'Performance',
      description:
          'Overall presentation quality, topic understanding, delivery, and idea communication',
      icon: Icons.workspace_premium_outlined,
    ),
    RatingCriterionInfo(
      key: 'confidence',
      title: 'Confidence',
      description:
          'Self-confidence, stage presence, speaking without hesitation, and independence',
      icon: Icons.psychology_alt_outlined,
    ),
    RatingCriterionInfo(
      key: 'voice_modulation',
      title: 'Voice Modulation',
      description:
          'Voice clarity, tone variation, speaking volume, pronunciation, and delivery',
      icon: Icons.graphic_eq_rounded,
    ),
  ];
}

/// Student performance evaluation record mapped to `public.student_performance_ratings`.
class StudentPerformanceRating {
  const StudentPerformanceRating({
    required this.id,
    required this.studentId,
    required this.groupId,
    this.groupName,
    this.assignmentId,
    required this.activity,
    required this.assignmentDate,
    required this.bodyLanguageScore,
    required this.performanceScore,
    required this.confidenceScore,
    required this.voiceModulationScore,
    required this.overallScore,
    required this.starRating,
    this.feedback,
    required this.evaluatorId,
    required this.evaluatorRole,
    this.evaluatorName,
    this.createdAt,
    this.updatedAt,
  });

  final String id;
  final String studentId;
  final String groupId;
  final String? groupName;
  final String? assignmentId;
  final String activity;
  final String assignmentDate;
  final int bodyLanguageScore;
  final int performanceScore;
  final int confidenceScore;
  final int voiceModulationScore;
  final double overallScore;
  final double starRating;
  final String? feedback;
  final String evaluatorId;
  final String evaluatorRole;
  final String? evaluatorName;
  final DateTime? createdAt;
  final DateTime? updatedAt;

  static double computeOverallScore({
    required int bodyLanguage,
    required int performance,
    required int confidence,
    required int voiceModulation,
  }) =>
      (bodyLanguage + performance + confidence + voiceModulation) / 4.0;

  static double computeStarRating(double overallScore) => overallScore / 2.0;

  /// Formats scores like `8`, `8.25`, `4`, or `4.125` without unnecessary trailing zeroes.
  static String formatNumeric(num value) {
    final fixed = value.toStringAsFixed(3);
    if (!fixed.contains('.')) return fixed;
    return fixed.replaceFirst(RegExp(r'\.?0+$'), '');
  }

  static int _asInt(Object? value) {
    if (value is int) return value.clamp(0, 10);
    if (value is num) return value.round().clamp(0, 10);
    return (int.tryParse(value?.toString() ?? '') ?? 0).clamp(0, 10);
  }

  static double _asDouble(Object? value) {
    if (value is double) return value;
    if (value is num) return value.toDouble();
    return double.tryParse(value?.toString() ?? '') ?? 0;
  }

  factory StudentPerformanceRating.fromRow(Map<String, dynamic> row) {
    final body = _asInt(row['body_language_score']);
    final perf = _asInt(row['performance_score']);
    final conf = _asInt(row['confidence_score']);
    final voice = _asInt(row['voice_modulation_score']);
    final computedOverall = computeOverallScore(
      bodyLanguage: body,
      performance: perf,
      confidence: conf,
      voiceModulation: voice,
    );
    final storedOverall = row['overall_score'] != null
        ? _asDouble(row['overall_score'])
        : computedOverall;
    final storedStars = row['star_rating'] != null
        ? _asDouble(row['star_rating'])
        : computeStarRating(storedOverall);
    final rawDate = row['assignment_date']?.toString() ?? '';
    final dateOnly = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;

    return StudentPerformanceRating(
      id: row['id']?.toString() ?? '',
      studentId: row['student_id']?.toString() ?? '',
      groupId: row['group_id']?.toString() ?? '',
      groupName: row['group_name']?.toString(),
      assignmentId: row['assignment_id']?.toString(),
      activity: row['activity']?.toString() ?? '',
      assignmentDate: dateOnly,
      bodyLanguageScore: body,
      performanceScore: perf,
      confidenceScore: conf,
      voiceModulationScore: voice,
      overallScore: storedOverall,
      starRating: storedStars,
      feedback: row['feedback']?.toString(),
      evaluatorId: row['evaluator_id']?.toString() ?? '',
      evaluatorRole: row['evaluator_role']?.toString() ?? 'advisor',
      evaluatorName: row['evaluator_name']?.toString(),
      createdAt: DateTime.tryParse(row['created_at']?.toString() ?? ''),
      updatedAt: DateTime.tryParse(row['updated_at']?.toString() ?? ''),
    );
  }
}

/// Reusable five-star rating strip supporting full, half, and outline stars.
class FiveStarRatingDisplay extends StatelessWidget {
  const FiveStarRatingDisplay({
    super.key,
    required this.starRating,
    this.size = 20,
    this.activeColor = const Color(0xFFF59E0B),
    this.inactiveColor = const Color(0xFFCBD5E1),
  });

  final double starRating;
  final double size;
  final Color activeColor;
  final Color inactiveColor;

  @override
  Widget build(BuildContext context) {
    final clamped = starRating.clamp(0.0, 5.0);
    return Row(
      mainAxisSize: MainAxisSize.min,
      children: List.generate(5, (index) {
        final diff = clamped - index;
        final IconData icon;
        final Color color;
        if (diff >= 0.75) {
          icon = Icons.star_rounded;
          color = activeColor;
        } else if (diff >= 0.25) {
          icon = Icons.star_half_rounded;
          color = activeColor;
        } else {
          icon = Icons.star_outline_rounded;
          color = inactiveColor;
        }
        return Icon(icon, size: size, color: color);
      }),
    );
  }
}
