import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';
import 'package:mini_project/widgets/empty_state_widget.dart';
import 'package:provider/provider.dart';

class SessionDetailScreen extends StatelessWidget {
  final String sessionId;

  const SessionDetailScreen({super.key, required this.sessionId});

  Future<void> _deleteSession(
    BuildContext context,
    SessionModel session,
  ) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Schedule?',
      message:
          'Are you sure you want to delete "${session.title}" and all its scheduled activities?',
    );
    if (!confirmed || !context.mounted) return;

    final prov = context.read<SessionProvider>();
    final ok = await prov.deleteSession(session.id);
    if (!context.mounted) return;
    if (ok) {
      Navigator.pop(context);
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('"${session.title}" deleted.')));
    } else if (prov.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(prov.errorMessage!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionProv = context.watch<SessionProvider>();
    final session = sessionProv.findSessionById(sessionId);

    if (session == null) {
      return Scaffold(
        appBar: AppBar(title: const Text('Session Details')),
        body: const EmptyStateWidget(
          icon: Icons.event_busy_outlined,
          title: 'Session Not Found',
          subtitle: 'This session schedule may have been deleted.',
        ),
      );
    }

    final activities = sessionProv.activitiesForSession(session.id);
    final nonBreakActivities = activities.where((a) => !a.isBreak).toList();
    final completedCount = nonBreakActivities
        .where((a) => a.isCompleted)
        .length;
    final totalCount = nonBreakActivities.length;
    final percentage = totalCount == 0
        ? 0
        : ((completedCount / totalCount) * 100).round();

    // Aggregate completed and remaining student names across this session
    final completedStudents = <String>{};
    final remainingStudents = <String>{};
    for (final act in nonBreakActivities) {
      for (final sid in act.studentIds) {
        final name = act.studentNames[sid] ?? 'Student';
        if (act.completedStudentIds.contains(sid)) {
          completedStudents.add(name);
        } else {
          remainingStudents.add(name);
        }
      }
    }

    return Scaffold(
      appBar: AppBar(
        title: const Text('Session Details'),
        actions: [
          IconButton(
            tooltip: 'Edit Schedule',
            onPressed: () => Navigator.pushNamed(
              context,
              AppRoutes.sessionBuilder,
              arguments: session,
            ),
            icon: const Icon(Icons.edit_outlined),
          ),
          IconButton(
            tooltip: 'Delete Schedule',
            onPressed: () => _deleteSession(context, session),
            icon: const Icon(Icons.delete_outline),
          ),
        ],
      ),
      body: AppPageBody(
        child: ListView(
          padding: const EdgeInsets.all(14),
          children: [
            // Header Card
            Container(
              padding: const EdgeInsets.all(16),
              decoration: BoxDecoration(
                color: AppTheme.navyBlue,
                borderRadius: BorderRadius.circular(16),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      Expanded(
                        child: Text(
                          session.title,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 10,
                          vertical: 4,
                        ),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Text(
                          session.sessionType.shortLabel,
                          style: const TextStyle(
                            color: AppTheme.navyBlue,
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 8),
                  Text(
                    '${DateTimeUtils.formatLongDate(session.date)} • '
                    '${DateTimeUtils.formatTimeRange(session.startMinutes, session.endMinutes)}',
                    style: const TextStyle(
                      color: Colors.white70,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                  if (session.discussionTopic != null &&
                      session.discussionTopic!.trim().isNotEmpty) ...[
                    const SizedBox(height: 10),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.all(10),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: 0.14),
                        borderRadius: BorderRadius.circular(10),
                      ),
                      child: Text(
                        'Discussion Topic: ${session.discussionTopic!}',
                        style: const TextStyle(
                          color: Colors.white,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ),
                  ],
                  if (session.description.trim().isNotEmpty) ...[
                    const SizedBox(height: 8),
                    Text(
                      session.description,
                      style: const TextStyle(
                        color: Colors.white70,
                        fontSize: 13,
                      ),
                    ),
                  ],
                ],
              ),
            ),
            const SizedBox(height: 12),

            // Completion Progress Card
            Card(
              child: Padding(
                padding: const EdgeInsets.all(14),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      mainAxisAlignment: MainAxisAlignment.spaceBetween,
                      children: [
                        const Text(
                          'Completion Progress',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        Text(
                          '$completedCount/$totalCount ($percentage%)',
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 8),
                    ClipRRect(
                      borderRadius: BorderRadius.circular(6),
                      child: LinearProgressIndicator(
                        value: totalCount == 0
                            ? 0
                            : (completedCount / totalCount).clamp(0.0, 1.0),
                        minHeight: 8,
                        backgroundColor: AppTheme.cardSoftBlue,
                        valueColor: const AlwaysStoppedAnimation<Color>(
                          AppTheme.completedGreenText,
                        ),
                      ),
                    ),
                    if (completedStudents.isNotEmpty ||
                        remainingStudents.isNotEmpty) ...[
                      const SizedBox(height: 12),
                      if (completedStudents.isNotEmpty) ...[
                        Text(
                          'Completed Students (${completedStudents.length})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.completedGreenText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: completedStudents
                              .map(
                                (name) => Chip(
                                  label: Text(
                                    name,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  backgroundColor: AppTheme.completedGreenBg,
                                  visualDensity: VisualDensity.compact,
                                ),
                              )
                              .toList(),
                        ),
                        const SizedBox(height: 8),
                      ],
                      if (remainingStudents.isNotEmpty) ...[
                        Text(
                          'Remaining Students (${remainingStudents.length})',
                          style: const TextStyle(
                            fontSize: 12,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.pendingYellowText,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: remainingStudents
                              .map(
                                (name) => Chip(
                                  label: Text(
                                    name,
                                    style: const TextStyle(fontSize: 11),
                                  ),
                                  backgroundColor: AppTheme.pendingYellowBg,
                                  visualDensity: VisualDensity.compact,
                                ),
                              )
                              .toList(),
                        ),
                      ],
                    ],
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            const Text(
              'Activity Timeline',
              style: TextStyle(
                fontSize: 17,
                fontWeight: FontWeight.bold,
                color: AppTheme.deepNavy,
              ),
            ),
            const SizedBox(height: 8),
            if (activities.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(20),
                  child: Text(
                    'No activities in this session. Tap Edit to add activities.',
                    textAlign: TextAlign.center,
                  ),
                ),
              )
            else
              ...activities.map(
                (activity) => _ActivityTimelineCard(
                  activity: activity,
                  onToggleWholeActivity: () =>
                      sessionProv.toggleActivityCompletion(
                        activity: activity,
                        isCompleted: !activity.isCompleted,
                      ),
                  onToggleStudent: (studentId, nextDone) =>
                      sessionProv.toggleStudentCompletion(
                        activity: activity,
                        studentId: studentId,
                        isCompleted: nextDone,
                      ),
                ),
              ),
          ],
        ),
      ),
    );
  }
}

class _ActivityTimelineCard extends StatelessWidget {
  final ScheduledActivityModel activity;
  final VoidCallback onToggleWholeActivity;
  final void Function(String studentId, bool nextDone) onToggleStudent;

  const _ActivityTimelineCard({
    required this.activity,
    required this.onToggleWholeActivity,
    required this.onToggleStudent,
  });

  @override
  Widget build(BuildContext context) {
    final cat = ActivityCategories.byId(activity.categoryId);

    if (activity.isBreak) {
      return Card(
        color: const Color(0xFFF1F5F9),
        margin: const EdgeInsets.only(bottom: 10),
        child: ListTile(
          leading: const CircleAvatar(
            backgroundColor: Color(0xFFE2E8F0),
            child: Icon(Icons.coffee_outlined, color: Colors.black87),
          ),
          title: Text(
            activity.title,
            style: const TextStyle(fontWeight: FontWeight.bold),
          ),
          subtitle: Text(
            '${DateTimeUtils.formatTimeRange(activity.startMinutes, activity.endMinutes)} • '
            '${activity.durationMinutes} min break',
          ),
        ),
      );
    }

    return Card(
      color: AppTheme.cardSoftBlue,
      margin: const EdgeInsets.only(bottom: 10),
      child: Padding(
        padding: const EdgeInsets.all(12),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                CircleAvatar(
                  backgroundColor: AppTheme.cardLightBlue,
                  child: Icon(cat.icon, color: AppTheme.navyBlue),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        activity.title,
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 16,
                          color: AppTheme.deepNavy,
                        ),
                      ),
                      Text(
                        '${DateTimeUtils.formatTimeRange(activity.startMinutes, activity.endMinutes)} • '
                        '${activity.durationMinutes} min • ${activity.categoryName}',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                    ],
                  ),
                ),
                InkWell(
                  onTap: onToggleWholeActivity,
                  borderRadius: BorderRadius.circular(14),
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 6,
                    ),
                    decoration: BoxDecoration(
                      color: activity.isCompleted
                          ? AppTheme.completedGreenBg
                          : AppTheme.pendingYellowBg,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: Text(
                      activity.isCompleted ? 'Completed' : 'Mark Done',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: activity.isCompleted
                            ? AppTheme.completedGreenText
                            : AppTheme.pendingYellowText,
                      ),
                    ),
                  ),
                ),
              ],
            ),
            if (activity.notes.isNotEmpty) ...[
              const SizedBox(height: 6),
              Text(
                activity.notes,
                style: const TextStyle(fontSize: 12, color: Colors.black87),
              ),
            ],
            if (activity.studentIds.isNotEmpty) ...[
              const SizedBox(height: 10),
              const Text(
                'Assigned Students (tap to toggle completion):',
                style: TextStyle(
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                  color: AppTheme.navyBlue,
                ),
              ),
              const SizedBox(height: 6),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                children: activity.studentIds.map((sid) {
                  final name = activity.studentNames[sid] ?? 'Student';
                  final done = activity.completedStudentIds.contains(sid);
                  return ActionChip(
                    avatar: Icon(
                      done ? Icons.check_circle : Icons.radio_button_unchecked,
                      size: 16,
                      color: done
                          ? AppTheme.completedGreenText
                          : AppTheme.pendingYellowText,
                    ),
                    label: Text(
                      name,
                      style: TextStyle(
                        fontSize: 12,
                        fontWeight: FontWeight.w600,
                        color: done
                            ? AppTheme.completedGreenText
                            : AppTheme.deepNavy,
                      ),
                    ),
                    backgroundColor: done
                        ? AppTheme.completedGreenBg
                        : Colors.white,
                    onPressed: () => onToggleStudent(sid, !done),
                  );
                }).toList(),
              ),
            ],
          ],
        ),
      ),
    );
  }
}
