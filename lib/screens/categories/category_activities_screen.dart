import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/widgets/category_card.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';
import 'package:mini_project/widgets/empty_state_widget.dart';
import 'package:provider/provider.dart';

class _StudentSlotEntry {
  final ScheduledActivityModel activity;
  final String studentId;
  final String studentName;
  final bool isCompleted;

  const _StudentSlotEntry({
    required this.activity,
    required this.studentId,
    required this.studentName,
    required this.isCompleted,
  });
}

class CategoryActivitiesScreen extends StatefulWidget {
  final String categoryId;

  const CategoryActivitiesScreen({super.key, required this.categoryId});

  @override
  State<CategoryActivitiesScreen> createState() =>
      _CategoryActivitiesScreenState();
}

class _CategoryActivitiesScreenState extends State<CategoryActivitiesScreen> {
  bool _showAllPending = false;
  String _dateFilter = 'today'; // 'today' | 'all'

  Future<void> _openActivityDialog({ScheduledActivityModel? editing}) async {
    final category = ActivityCategories.byId(widget.categoryId);
    final studentProv = context.read<StudentProvider>();
    final sessionProv = context.read<SessionProvider>();

    final titleController = TextEditingController(
      text: editing?.title ?? category.name,
    );
    final notesController = TextEditingController(text: editing?.notes ?? '');
    var selectedDate = editing != null
        ? DateTimeUtils.fromDateKey(editing.dateKey)
        : DateTime.now();
    var startTime = editing != null
        ? DateTimeUtils.timeOfDayFromMinutes(editing.startMinutes)
        : const TimeOfDay(hour: 9, minute: 0);
    var durationMinutes =
        editing?.durationMinutes ?? category.defaultDurationMinutes;
    final selectedStudentIds = Set<String>.from(editing?.studentIds ?? []);

    final activeStudents = studentProv.allStudents;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final inset = MediaQuery.of(ctx).viewInsets.bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 16, 20, 20 + inset),
              child: SingleChildScrollView(
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      editing == null
                          ? 'Add ${category.name} Activity'
                          : 'Edit ${category.name} Activity',
                      style: const TextStyle(
                        fontSize: 19,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navyBlue,
                      ),
                    ),
                    const SizedBox(height: 14),
                    TextField(
                      controller: titleController,
                      decoration: const InputDecoration(
                        labelText: 'Activity Title',
                        prefixIcon: Icon(Icons.title),
                      ),
                    ),
                    const SizedBox(height: 12),
                    Row(
                      children: [
                        if (editing == null)
                          Expanded(
                            child: OutlinedButton.icon(
                              onPressed: () async {
                                final picked = await showDatePicker(
                                  context: ctx,
                                  initialDate: selectedDate,
                                  firstDate: DateTime(2024),
                                  lastDate: DateTime(2030),
                                );
                                if (picked != null) {
                                  setModalState(() => selectedDate = picked);
                                }
                              },
                              icon: const Icon(Icons.calendar_today, size: 16),
                              label: Text(
                                DateTimeUtils.formatShortDate(selectedDate),
                              ),
                            ),
                          ),
                        if (editing == null) const SizedBox(width: 8),
                        Expanded(
                          child: OutlinedButton.icon(
                            onPressed: () async {
                              final picked = await showTimePicker(
                                context: ctx,
                                initialTime: startTime,
                              );
                              if (picked != null) {
                                setModalState(() => startTime = picked);
                              }
                            },
                            icon: const Icon(Icons.access_time, size: 16),
                            label: Text(
                              DateTimeUtils.formatMinutes(
                                DateTimeUtils.minutesFromTimeOfDay(startTime),
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    DropdownButtonFormField<int>(
                      initialValue: [5, 10, 15, 20, 30, 45, 60]
                              .contains(durationMinutes)
                          ? durationMinutes
                          : 15,
                      decoration: const InputDecoration(
                        labelText: 'Duration',
                        prefixIcon: Icon(Icons.timer_outlined),
                      ),
                      items: const [5, 10, 15, 20, 30, 45, 60]
                          .map(
                            (m) => DropdownMenuItem(
                              value: m,
                              child: Text('$m minutes'),
                            ),
                          )
                          .toList(),
                      onChanged: (val) {
                        if (val != null) {
                          setModalState(() => durationMinutes = val);
                        }
                      },
                    ),
                    const SizedBox(height: 12),
                    const Text(
                      'Assign Students',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.deepNavy,
                      ),
                    ),
                    const SizedBox(height: 6),
                    if (activeStudents.isEmpty)
                      const Text(
                        'No students registered yet. Add students in the Students tab first.',
                        style: TextStyle(fontSize: 12, color: Colors.black54),
                      )
                    else
                      Wrap(
                        spacing: 6,
                        runSpacing: 4,
                        children: activeStudents.map((s) {
                          final selected = selectedStudentIds.contains(s.id);
                          return FilterChip(
                            label: Text(s.name),
                            selected: selected,
                            onSelected: (val) {
                              setModalState(() {
                                if (val) {
                                  selectedStudentIds.add(s.id);
                                } else {
                                  selectedStudentIds.remove(s.id);
                                }
                              });
                            },
                          );
                        }).toList(),
                      ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      maxLines: 2,
                      decoration: const InputDecoration(
                        labelText: 'Notes / Topic Details (Optional)',
                        prefixIcon: Icon(Icons.notes_outlined),
                      ),
                    ),
                    const SizedBox(height: 16),
                    SizedBox(
                      height: 48,
                      child: ElevatedButton(
                        onPressed: sessionProv.isSaving
                            ? null
                            : () async {
                                final title = titleController.text.trim();
                                if (title.isEmpty) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    const SnackBar(
                                      content: Text('Title cannot be empty'),
                                    ),
                                  );
                                  return;
                                }
                                final chosenStudents = activeStudents
                                    .where(
                                      (s) => selectedStudentIds.contains(s.id),
                                    )
                                    .toList();
                                final startMins =
                                    DateTimeUtils.minutesFromTimeOfDay(
                                      startTime,
                                    );
                                bool ok;
                                if (editing == null) {
                                  ok = await sessionProv.createCategoryActivity(
                                    categoryId: widget.categoryId,
                                    title: title,
                                    date: selectedDate,
                                    startMinutes: startMins,
                                    durationMinutes: durationMinutes,
                                    students: chosenStudents,
                                    notes: notesController.text,
                                  );
                                } else {
                                  ok = await sessionProv.updateActivityDetails(
                                    activity: editing,
                                    title: title,
                                    notes: notesController.text,
                                    startMinutes: startMins,
                                    durationMinutes: durationMinutes,
                                    students: chosenStudents,
                                  );
                                }
                                if (!ctx.mounted) return;
                                if (ok) {
                                  Navigator.pop(ctx);
                                } else if (sessionProv.errorMessage != null) {
                                  ScaffoldMessenger.of(ctx).showSnackBar(
                                    SnackBar(
                                      content: Text(sessionProv.errorMessage!),
                                      backgroundColor: AppTheme.errorRed,
                                    ),
                                  );
                                }
                              },
                        child: Text(
                          editing == null ? 'Create Activity' : 'Save Changes',
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            );
          },
        );
      },
    );
  }

  Future<void> _deleteActivity(ScheduledActivityModel activity) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Activity?',
      message: 'Delete "${activity.title}" and its assignments?',
    );
    if (!confirmed || !mounted) return;
    await context.read<SessionProvider>().deleteActivity(activity);
  }

  @override
  Widget build(BuildContext context) {
    final category = ActivityCategories.byId(widget.categoryId);
    final sessionProv = context.watch<SessionProvider>();
    final allCatActivities = sessionProv.activitiesForCategory(category.id);
    final todayKey = DateTimeUtils.todayDateKey();
    final filteredActivities = _dateFilter == 'today'
        ? allCatActivities.where((a) => a.dateKey == todayKey).toList()
        : allCatActivities;

    final pendingEntries = <_StudentSlotEntry>[];
    final completedEntries = <_StudentSlotEntry>[];

    for (final activity in filteredActivities) {
      if (activity.studentIds.isEmpty) {
        final entry = _StudentSlotEntry(
          activity: activity,
          studentId: '',
          studentName: activity.title,
          isCompleted: activity.isCompleted,
        );
        if (activity.isCompleted) {
          completedEntries.add(entry);
        } else {
          pendingEntries.add(entry);
        }
      } else {
        for (final sid in activity.studentIds) {
          final done = activity.completedStudentIds.contains(sid);
          final name = activity.studentNames[sid] ?? 'Student';
          final entry = _StudentSlotEntry(
            activity: activity,
            studentId: sid,
            studentName: name,
            isCompleted: done,
          );
          if (done) {
            completedEntries.add(entry);
          } else {
            pendingEntries.add(entry);
          }
        }
      }
    }

    final totalEntries = pendingEntries.length + completedEntries.length;
    final visiblePending = _showAllPending
        ? pendingEntries
        : pendingEntries.take(5).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(category.name),
        actions: [
          PopupMenuButton<String>(
            initialValue: _dateFilter,
            onSelected: (val) => setState(() => _dateFilter = val),
            itemBuilder: (ctx) => const [
              PopupMenuItem(value: 'today', child: Text("Today's Activities")),
              PopupMenuItem(value: 'all', child: Text('All Dates')),
            ],
            icon: const Icon(Icons.filter_list),
          ),
        ],
      ),
      body: SafeArea(
        child: Padding(
          padding: const EdgeInsets.all(12),
          child: Column(
            children: [
              // Top Summary Header (matches flutter_01.png without fixed-width overflow)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  borderRadius: BorderRadius.circular(12),
                  color: AppTheme.cardLightBlue,
                ),
                child: Row(
                  children: [
                    Icon(category.icon, size: 28, color: AppTheme.deepNavy),
                    const SizedBox(width: 10),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            category.name,
                            maxLines: 1,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 18,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                          Text(
                            _dateFilter == 'today'
                                ? 'Today • ${filteredActivities.length} activity(s)'
                                : 'All dates • ${filteredActivities.length} activity(s)',
                            style: const TextStyle(
                              fontSize: 11,
                              color: AppTheme.navyBlue,
                              fontWeight: FontWeight.w600,
                            ),
                          ),
                        ],
                      ),
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '${completedEntries.length}/$totalEntries Done',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          fontSize: 13,
                          color: AppTheme.deepNavy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),

              if (filteredActivities.isEmpty)
                Expanded(
                  child: EmptyStateWidget(
                    icon: category.icon,
                    title: 'No ${category.name} Activities',
                    subtitle: _dateFilter == 'today'
                        ? 'No activities scheduled for today in this category. Tap + to create one or switch filter to All Dates.'
                        : 'Create your first ${category.name} activity and assign students.',
                    actionLabel: 'Add Activity',
                    onAction: () => _openActivityDialog(),
                  ),
                )
              else
                Expanded(
                  child: ListView(
                    children: [
                      // Manage activities strip
                      if (filteredActivities.isNotEmpty) ...[
                        SizedBox(
                          height: 44,
                          child: ListView.separated(
                            scrollDirection: Axis.horizontal,
                            itemCount: filteredActivities.length,
                            separatorBuilder: (_, _) =>
                                const SizedBox(width: 8),
                            itemBuilder: (ctx, i) {
                              final act = filteredActivities[i];
                              return Chip(
                                backgroundColor: Colors.white,
                                label: Text(
                                  '${act.title} (${DateTimeUtils.formatMinutes(act.startMinutes)})',
                                  style: const TextStyle(fontSize: 12),
                                ),
                                onDeleted: () => _deleteActivity(act),
                                deleteIcon: const Icon(
                                  Icons.close,
                                  size: 16,
                                ),
                                avatar: GestureDetector(
                                  onTap: () =>
                                      _openActivityDialog(editing: act),
                                  child: const Icon(
                                    Icons.edit,
                                    size: 15,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              );
                            },
                          ),
                        ),
                        const SizedBox(height: 10),
                      ],
                      Row(
                        mainAxisAlignment: MainAxisAlignment.spaceBetween,
                        children: [
                          const Text(
                            'Students Who Need to Speak',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                          if (pendingEntries.length > 5)
                            TextButton(
                              onPressed: () => setState(
                                () => _showAllPending = !_showAllPending,
                              ),
                              child: Text(
                                _showAllPending ? 'Show less' : 'See all',
                              ),
                            ),
                        ],
                      ),
                      const SizedBox(height: 6),
                      if (pendingEntries.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'All assigned students have completed!',
                            style: TextStyle(color: Colors.black54),
                          ),
                        )
                      else
                        ...visiblePending.map(
                          (entry) => CategoryStudentTile(
                            name: entry.studentName,
                            subtitle:
                                '${entry.activity.title} • ${DateTimeUtils.formatTimeRange(entry.activity.startMinutes, entry.activity.endMinutes)}',
                            isCompleted: false,
                            onToggle: () {
                              if (entry.studentId.isEmpty) {
                                sessionProv.toggleActivityCompletion(
                                  activity: entry.activity,
                                  isCompleted: true,
                                );
                              } else {
                                sessionProv.toggleStudentCompletion(
                                  activity: entry.activity,
                                  studentId: entry.studentId,
                                  isCompleted: true,
                                );
                              }
                            },
                          ),
                        ),
                      const SizedBox(height: 14),
                      Row(
                        children: [
                          const CircleAvatar(
                            backgroundColor: Colors.green,
                            radius: 13,
                            child: Icon(
                              Icons.check,
                              color: Colors.white,
                              size: 18,
                            ),
                          ),
                          const SizedBox(width: 8),
                          Text(
                            'Completed Students (${completedEntries.length})',
                            style: const TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 17,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),
                      if (completedEntries.isEmpty)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 12),
                          child: Text(
                            'No completed students yet.',
                            style: TextStyle(color: Colors.black54),
                          ),
                        )
                      else
                        ...completedEntries.map(
                          (entry) => CategoryStudentTile(
                            name: entry.studentName,
                            subtitle:
                                '${entry.activity.title} • ${DateTimeUtils.formatTimeRange(entry.activity.startMinutes, entry.activity.endMinutes)}',
                            isCompleted: true,
                            onToggle: () {
                              if (entry.studentId.isEmpty) {
                                sessionProv.toggleActivityCompletion(
                                  activity: entry.activity,
                                  isCompleted: false,
                                );
                              } else {
                                sessionProv.toggleStudentCompletion(
                                  activity: entry.activity,
                                  studentId: entry.studentId,
                                  isCompleted: false,
                                );
                              }
                            },
                          ),
                        ),
                    ],
                  ),
                ),
            ],
          ),
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => _openActivityDialog(),
        icon: const Icon(Icons.add),
        label: const Text('Add Activity'),
      ),
    );
  }
}
