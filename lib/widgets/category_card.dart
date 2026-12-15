import 'package:flutter/material.dart';
import 'package:mini_project/core/theme/app_theme.dart';

class CategoryStudentTile extends StatelessWidget {
  final String name;
  final String? subtitle;
  final bool isCompleted;
  final VoidCallback onToggle;

  const CategoryStudentTile({
    super.key,
    required this.name,
    this.subtitle,
    required this.isCompleted,
    required this.onToggle,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      color: AppTheme.cardLightBlue,
      margin: const EdgeInsets.only(bottom: 8),
      elevation: 1,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: ListTile(
        contentPadding: const EdgeInsets.symmetric(horizontal: 14, vertical: 4),
        leading: CircleAvatar(
          backgroundColor: Colors.white.withValues(alpha: 0.7),
          child: Icon(
            Icons.person,
            color: AppTheme.deepNavy,
          ),
        ),
        title: Text(
          name,
          style: const TextStyle(
            fontWeight: FontWeight.bold,
            fontSize: 16,
            color: AppTheme.deepNavy,
          ),
        ),
        subtitle: subtitle != null && subtitle!.isNotEmpty
            ? Text(
                subtitle!,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontSize: 12,
                  color: AppTheme.navyBlue,
                ),
              )
            : null,
        trailing: InkWell(
          onTap: onToggle,
          borderRadius: BorderRadius.circular(16),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 8),
            decoration: BoxDecoration(
              color: isCompleted
                  ? AppTheme.completedGreenBg
                  : AppTheme.completedGreenBg.withValues(alpha: 0.85),
              borderRadius: BorderRadius.circular(16),
            ),
            child: Text(
              isCompleted ? 'Completed' : 'Mark Done',
              style: const TextStyle(
                fontSize: 12,
                fontWeight: FontWeight.bold,
                color: AppTheme.completedGreenText,
              ),
            ),
          ),
        ),
      ),
    );
  }
}
