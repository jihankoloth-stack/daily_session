import 'package:flutter/material.dart';
import 'package:mini_project/core/theme/app_theme.dart';

class ProfileCard extends StatelessWidget {
  final String name;
  final IconData icon;
  final VoidCallback onTap;

  const ProfileCard({
    super.key,
    required this.name,
    required this.icon,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        onTap: onTap,
        title: Text(
          name,
          style: const TextStyle(
            color: AppTheme.deepNavy,
            fontWeight: FontWeight.w700,
            fontSize: 16,
          ),
        ),
        leading: CircleAvatar(
          backgroundColor: AppTheme.cardSoftBlue,
          foregroundColor: AppTheme.primaryColor,
          child: Icon(icon, size: 20),
        ),
        trailing: const Icon(
          Icons.chevron_right_rounded,
          color: AppTheme.mutedText,
          size: 22,
        ),
      ),
    );
  }
}
