import 'package:flutter/material.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/screens/students/student_form_dialog.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';
import 'package:mini_project/widgets/empty_state_widget.dart';
import 'package:provider/provider.dart';

class StudentDetailScreen extends StatelessWidget {
  final String studentId;

  const StudentDetailScreen({super.key, required this.studentId});

  Future<void> _deleteStudent(
    BuildContext context,
    StudentModel student,
  ) async {
    final studentProv = context.read<StudentProvider>();
    final pendingCount = await studentProv.countPendingAssignments(student.id);
    if (!context.mounted) return;

    final extraMsg = pendingCount > 0
        ? '\n\nThis student has $pendingCount upcoming/pending assignment(s) which will be unassigned. Historical and completed records will remain preserved.'
        : '\n\nHistorical session records for this student will remain preserved.';

    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Student?',
      message: 'Are you sure you want to delete "${student.name}"?$extraMsg',
    );
    if (!confirmed || !context.mounted) return;

    final ok = await studentProv.deleteStudentSafely(student.id);
    if (!context.mounted) return;
    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(content: Text('${student.name} deleted safely.')),
      );
    } else if (studentProv.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(studentProv.errorMessage!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final studentProv = context.watch<StudentProvider>();
    final sessionProv = context.watch<SessionProvider>();
    final student = studentProv.findById(studentId);

    if (student == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Student Details')),
        body: const EmptyStateWidget(
          icon: Icons.person_off_outlined,
          title: 'Student Not Found',
          subtitle: 'This student may have been deleted.',
        ),
      );
    }

    final activities = sessionProv.activitiesForStudent(student.id);
    final completedCount = activities
        .where((a) => a.completedStudentIds.contains(student.id))
        .length;
    final pendingCount = activities.length - completedCount;

    return Scaffold(
      appBar: AppBar(
        title: const Text('Student Details'),
        actions: [
          IconButton(
            tooltip: 'Edit student',
            onPressed: () => showStudentFormSheet(
              context: context,
              existing: student,
            ),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete student',
            onPressed: () => _deleteStudent(context, student),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: SafeArea(
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            Card(
              color: Colors.white,
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  children: [
                    CircleAvatar(
                      radius: 42,
                      backgroundColor: AppTheme.cardLightBlue,
                      backgroundImage:
                          (student.photoUrl != null &&
                              student.photoUrl!.isNotEmpty)
                          ? NetworkImage(student.photoUrl!)
                          : null,
                      child:
                          (student.photoUrl == null ||
                              student.photoUrl!.isEmpty)
                          ? Text(
                              student.name.isNotEmpty
                                  ? student.name[0].toUpperCase()
                                  : 'S',
                              style: const TextStyle(
                                fontSize: 30,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.navyBlue,
                              ),
                            )
                          : null,
                    ),
                    const SizedBox(height: 12),
                    Text(
                      student.name,
                      textAlign: TextAlign.center,
                      style: const TextStyle(
                        fontSize: 22,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.deepNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 12,
                        vertical: 4,
                      ),
                      decoration: BoxDecoration(
                        color: student.isActive
                            ? AppTheme.completedGreenBg
                            : Colors.grey.shade200,
                        borderRadius: BorderRadius.circular(14),
                      ),
                      child: Text(
                        student.isActive ? 'Active' : 'Inactive',
                        style: TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 12,
                          color: student.isActive
                              ? AppTheme.completedGreenText
                              : Colors.grey.shade700,
                        ),
                      ),
                    ),
                    const SizedBox(height: 14),
                    const Divider(),
                    _InfoRow(
                      icon: Icons.email_outlined,
                      label: 'Email',
                      value: student.email?.isNotEmpty == true
                          ? student.email!
                          : 'Not provided',
                    ),
                    _InfoRow(
                      icon: Icons.phone_outlined,
                      label: 'Phone',
                      value: student.phone?.isNotEmpty == true
                          ? student.phone!
                          : 'Not provided',
                    ),
                    _InfoRow(
                      icon: Icons.calendar_today_outlined,
                      label: 'Joined',
                      value: DateTimeUtils.formatShortDate(student.createdAt),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: _StatCard(
                    label: 'Assigned',
                    value: '${activities.length}',
                    color: AppTheme.cardLightBlue,
                    textColor: AppTheme.deepNavy,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    label: 'Completed',
                    value: '$completedCount',
                    color: AppTheme.completedGreenBg,
                    textColor: AppTheme.completedGreenText,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: _StatCard(
                    label: 'Pending',
                    value: '$pendingCount',
                    color: AppTheme.pendingYellowBg,
                    textColor: AppTheme.pendingYellowText,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 18),
            const Text(
              'Scheduled & Historical Activities',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppTheme.deepNavy,
              ),
            ),
            const SizedBox(height: 10),
            if (activities.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No activities assigned to this student yet.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: Colors.black54),
                  ),
                ),
              )
            else
              ...activities.map((activity) {
                final done = activity.completedStudentIds.contains(student.id);
                return Card(
                  color: AppTheme.cardSoftBlue,
                  margin: const EdgeInsets.only(bottom: 8),
                  child: ListTile(
                    title: Text(
                      activity.title,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.deepNavy,
                      ),
                    ),
                    subtitle: Text(
                      '${DateTimeUtils.formatDateKeyReadable(activity.dateKey)} • '
                      '${DateTimeUtils.formatTimeRange(activity.startMinutes, activity.endMinutes)}\n'
                      '${activity.sessionTitle}',
                      style: const TextStyle(fontSize: 12),
                    ),
                    isThreeLine: true,
                    trailing: InkWell(
                      onTap: () => sessionProv.toggleStudentCompletion(
                        activity: activity,
                        studentId: student.id,
                        isCompleted: !done,
                      ),
                      borderRadius: BorderRadius.circular(14),
                      child: Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 6,
                        ),
                        decoration: BoxDecoration(
                          color: done
                              ? AppTheme.completedGreenBg
                              : AppTheme.pendingYellowBg,
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          done ? 'Completed' : 'Pending',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 11,
                            color: done
                                ? AppTheme.completedGreenText
                                : AppTheme.pendingYellowText,
                          ),
                        ),
                      ),
                    ),
                  ),
                );
              }),
          ],
        ),
      ),
    );
  }
}

class _InfoRow extends StatelessWidget {
  final IconData icon;
  final String label;
  final String value;

  const _InfoRow({
    required this.icon,
    required this.label,
    required this.value,
  });

  @override
  Widget build(BuildContext context) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Row(
        children: [
          Icon(icon, size: 18, color: AppTheme.navyBlue),
          const SizedBox(width: 10),
          Text(
            '$label:',
            style: const TextStyle(
              fontWeight: FontWeight.w600,
              color: Colors.black54,
            ),
          ),
          const SizedBox(width: 8),
          Expanded(
            child: Text(
              value,
              textAlign: TextAlign.right,
              style: const TextStyle(
                fontWeight: FontWeight.w600,
                color: AppTheme.deepNavy,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

class _StatCard extends StatelessWidget {
  final String label;
  final String value;
  final Color color;
  final Color textColor;

  const _StatCard({
    required this.label,
    required this.value,
    required this.color,
    required this.textColor,
  });

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(vertical: 12, horizontal: 8),
      decoration: BoxDecoration(
        color: color,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Column(
        children: [
          Text(
            value,
            style: TextStyle(
              fontSize: 20,
              fontWeight: FontWeight.bold,
              color: textColor,
            ),
          ),
          const SizedBox(height: 2),
          Text(
            label,
            style: TextStyle(
              fontSize: 12,
              fontWeight: FontWeight.w600,
              color: textColor,
            ),
          ),
        ],
      ),
    );
  }
}
