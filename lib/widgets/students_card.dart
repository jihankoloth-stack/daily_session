import 'package:flutter/material.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/widgets/app_animations.dart';

class StudentsCard extends StatelessWidget {
  final String name;
  final String topic;
  final String? timeRange;
  final bool isCompleted;
  final VoidCallback? onTap;
  final VoidCallback? onToggleComplete;

  const StudentsCard({
    super.key,
    required this.name,
    required this.topic,
    this.timeRange,
    this.isCompleted = false,
    this.onTap,
    this.onToggleComplete,
  });

  @override
  Widget build(BuildContext context) {
    return PressableCard(
      color: AppTheme.cardColor,
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: ListTile(
        leading: CircleAvatar(
          backgroundColor: AppTheme.cardLightBlue,
          child: const Icon(Icons.person, color: AppTheme.deepNavy),
        ),
        title: Text(
          name,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.w600,
            fontSize: 16,
            color: AppTheme.deepNavy,
          ),
        ),
        subtitle: Text(
          timeRange != null ? '$topic • $timeRange' : topic,
          maxLines: 1,
          overflow: TextOverflow.ellipsis,
          style: const TextStyle(
            fontWeight: FontWeight.w500,
            fontSize: 12,
            color: AppTheme.navyBlue,
          ),
        ),
        trailing: InkWell(
          onTap: onToggleComplete,
          borderRadius: BorderRadius.circular(14),
          child: AnimatedContainer(
            duration: MediaQuery.disableAnimationsOf(context)
                ? Duration.zero
                : const Duration(milliseconds: 180),
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
            decoration: BoxDecoration(
              color: isCompleted
                  ? AppTheme.completedGreenBg
                  : AppTheme.pendingYellowBg,
              borderRadius: BorderRadius.circular(14),
            ),
            child: Text(
              isCompleted ? 'Completed' : 'Pending',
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
