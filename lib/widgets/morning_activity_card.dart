import 'package:flutter/material.dart';
import 'package:mini_project/core/theme/app_theme.dart';

class MorningActivityCard extends StatelessWidget {
  final String name;
  final String topic;
  final String timeRange;
  final bool isCompleted;
  final VoidCallback onToggle;

  const MorningActivityCard({
    super.key,
    required this.name,
    required this.topic,
    required this.timeRange,
    required this.isCompleted,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      elevation: 2,
      color: AppTheme.cardLightBlue,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: Colors.white,
          child: Icon(
            isCompleted ? Icons.check_circle : Icons.person,
            color: isCompleted
                ? AppTheme.completedGreenText
                : AppTheme.navyBlue,
          ),
        ),
        title: Text(
          name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            color: AppTheme.deepNavy,
          ),
        ),
        subtitle: Text(
          '$topic\n$timeRange',
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            color: AppTheme.navyBlue,
            fontSize: 12,
          ),
        ),
        isThreeLine: true,
        trailing: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(14),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 7),
            decoration: BoxDecoration(
              color: isCompleted
                  ? AppTheme.completedGreenBg
                  : AppTheme.pendingYellowBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              isCompleted ? 'Completed' : 'Mark Done',
              style: TextStyle(
                fontSize: 11,
                fontWeight: FontWeight.bold,
                color: isCompleted
                    ? AppTheme.completedGreenText
                    : AppTheme.pendingYellowText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
