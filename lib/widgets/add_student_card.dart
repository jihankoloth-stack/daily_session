import 'package:flutter/material.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/student_model.dart';

class AddStudentCard extends StatelessWidget {
  final StudentModel student;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const AddStudentCard({
    super.key,
    required this.student,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  @override
  Widget build(BuildContext context) {
    final subtitleParts = <String>[];
    if (student.email != null && student.email!.isNotEmpty) {
      subtitleParts.add(student.email!);
    }
    if (student.phone != null && student.phone!.isNotEmpty) {
      subtitleParts.add(student.phone!);
    }

    return Card(
      color: AppTheme.cardSoftBlue,
      elevation: 2,
      margin: const EdgeInsets.only(bottom: 8),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12)),
      child: ListTile(
        onTap: onTap,
        leading: CircleAvatar(
          backgroundColor: AppTheme.cardLightBlue,
          backgroundImage:
              (student.photoUrl != null && student.photoUrl!.isNotEmpty)
                  ? NetworkImage(student.photoUrl!)
                  : null,
          child: (student.photoUrl == null || student.photoUrl!.isEmpty)
              ? Text(
                  student.name.isNotEmpty
                      ? student.name[0].toUpperCase()
                      : 'S',
                  style: const TextStyle(
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navyBlue,
                  ),
                )
              : null,
        ),
        title: Row(
          children: [
            Flexible(
              child: Text(
                student.name,
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(
                  fontWeight: FontWeight.bold,
                  color: AppTheme.deepNavy,
                ),
              ),
            ),
            const SizedBox(width: 8),
            Container(
              padding: const EdgeInsets.symmetric(horizontal: 7, vertical: 2),
              decoration: BoxDecoration(
                color: student.isActive
                    ? AppTheme.completedGreenBg
                    : Colors.grey.shade200,
                borderRadius: BorderRadius.circular(10),
              ),
              child: Text(
                student.isActive ? 'Active' : 'Inactive',
                style: TextStyle(
                  fontSize: 10,
                  fontWeight: FontWeight.w700,
                  color: student.isActive
                      ? AppTheme.completedGreenText
                      : Colors.grey.shade700,
                ),
              ),
            ),
          ],
        ),
        subtitle: subtitleParts.isNotEmpty
            ? Text(
                subtitleParts.join(' • '),
                maxLines: 1,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontSize: 12, color: Colors.black54),
              )
            : null,
        trailing: Row(
          mainAxisSize: MainAxisSize.min,
          children: [
            IconButton(
              tooltip: 'Edit student',
              onPressed: onEdit,
              icon: const Icon(Icons.edit_outlined, color: AppTheme.navyBlue),
            ),
            IconButton(
              tooltip: 'Delete student',
              onPressed: onDelete,
              icon: const Icon(Icons.delete_outline, color: AppTheme.errorRed),
            ),
          ],
        ),
      ),
    );
  }
}
