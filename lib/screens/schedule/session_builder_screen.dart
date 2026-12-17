import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/core/utils/schedule_validator.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/providers/student_provider.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';
import 'package:provider/provider.dart';

class SessionBuilderArgs {
  final SessionModel? existingSession;
  final SessionType? initialType;
  final DateTime? initialDate;

  const SessionBuilderArgs({
    this.existingSession,
    this.initialType,
    this.initialDate,
  });
}

class SessionBuilderScreen extends StatefulWidget {
  final SessionModel? existingSession;
  final SessionType? initialType;
  final DateTime? initialDate;

  const SessionBuilderScreen({
    super.key,
    this.existingSession,
    this.initialType,
    this.initialDate,
  });

  @override
  State<SessionBuilderScreen> createState() => _SessionBuilderScreenState();
}

class _SessionBuilderScreenState extends State<SessionBuilderScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _titleController;
  late final TextEditingController _descriptionController;
  late final TextEditingController _discussionTopicController;

  late SessionType _sessionType;
  late SessionStatus _sessionStatus;
  late SchedulingMode _schedulingMode;
  late DateTime _selectedDate;
  late int _sessionStartMinutes;
  late int _sessionEndMinutes;
  late List<ScheduledActivityDraft> _drafts;
  bool _titleManuallyEdited = false;

  bool get _isEditing => widget.existingSession != null;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingSession;
    if (existing != null) {
      _sessionType = existing.sessionType;
      _sessionStatus = existing.status;
      _schedulingMode = existing.schedulingMode;
      _selectedDate = existing.date;
      _sessionStartMinutes = existing.startMinutes;
      _sessionEndMinutes = existing.endMinutes;
      _titleController = TextEditingController(text: existing.title);
      _descriptionController = TextEditingController(
        text: existing.description,
      );
      _discussionTopicController = TextEditingController(
        text: existing.discussionTopic ?? '',
      );
      _titleManuallyEdited = true;

      final existingActivities = context
          .read<SessionProvider>()
          .activitiesForSession(existing.id);
      _drafts = existingActivities
          .map(ScheduledActivityDraft.fromModel)
          .toList();
    } else {
      _sessionType = widget.initialType ?? SessionType.morning;
      _sessionStatus = SessionStatus.scheduled;
      _schedulingMode = SchedulingMode.automatic;
      _selectedDate = widget.initialDate ?? DateTime.now();

      if (_sessionType == SessionType.evening) {
        _sessionStartMinutes = 16 * 60 + 30; // 04:30 PM
        _sessionEndMinutes = 17 * 60 + 30; // 05:30 PM
      } else {
        _sessionStartMinutes = 9 * 60; // 09:00 AM
        _sessionEndMinutes = 10 * 60 + 30; // 10:30 AM
      }

      _titleController = TextEditingController(text: _sessionType.displayName);
      _descriptionController = TextEditingController();
      _discussionTopicController = TextEditingController();
      _drafts = [];
    }
  }

  @override
  void dispose() {
    _titleController.dispose();
    _descriptionController.dispose();
    _discussionTopicController.dispose();
    super.dispose();
  }

  void _onSessionTypeChanged(SessionType type) {
    setState(() {
      _sessionType = type;
      if (!_isEditing && !_titleManuallyEdited) {
        _titleController.text = type.displayName;
      }
      if (!_isEditing && _drafts.isEmpty) {
        if (type == SessionType.evening) {
          _sessionStartMinutes = 16 * 60 + 30;
          _sessionEndMinutes = 17 * 60 + 30;
        } else if (type == SessionType.morning) {
          _sessionStartMinutes = 9 * 60;
          _sessionEndMinutes = 10 * 60 + 30;
        }
      }
    });
  }

  void _recalculateIfAutomatic() {
    if (_schedulingMode == SchedulingMode.automatic) {
      _drafts = ScheduleValidator.recalculateAutomaticSlots(
        sessionStartMinutes: _sessionStartMinutes,
        items: _drafts,
      );
      if (_drafts.isNotEmpty && _drafts.last.endMinutes > _sessionEndMinutes) {
        _sessionEndMinutes = _drafts.last.endMinutes;
      }
    }
  }

  void _fitSessionEndTimeToActivities() {
    if (_drafts.isEmpty) return;
    var maxEnd = _sessionStartMinutes;
    for (final d in _drafts) {
      if (d.endMinutes > maxEnd) maxEnd = d.endMinutes;
    }
    setState(() {
      _sessionEndMinutes = maxEnd;
    });
  }

  void _loadMorningTemplate() {
    final sessionProv = context.read<SessionProvider>();
    final newDrafts = ActivityCategories.coreCategories.map((cat) {
      return ScheduledActivityDraft(
        id: sessionProv.newActivityId(),
        isBreak: false,
        categoryId: cat.id,
        categoryName: cat.name,
        title: cat.name,
        startMinutes: _sessionStartMinutes,
        endMinutes: _sessionStartMinutes + cat.defaultDurationMinutes,
        durationMinutes: cat.defaultDurationMinutes,
      );
    }).toList();

    setState(() {
      _drafts = ScheduleValidator.recalculateAutomaticSlots(
        sessionStartMinutes: _sessionStartMinutes,
        items: [..._drafts, ...newDrafts],
      );
      if (_drafts.isNotEmpty && _drafts.last.endMinutes > _sessionEndMinutes) {
        _sessionEndMinutes = _drafts.last.endMinutes;
      }
    });
  }

  Future<void> _pickSessionDate() async {
    final picked = await showDatePicker(
      context: context,
      initialDate: _selectedDate,
      firstDate: DateTime(2024),
      lastDate: DateTime(2030),
    );
    if (picked != null) {
      setState(() => _selectedDate = picked);
    }
  }

  Future<void> _pickSessionTime({required bool isStart}) async {
    final initial = DateTimeUtils.timeOfDayFromMinutes(
      isStart ? _sessionStartMinutes : _sessionEndMinutes,
    );
    final picked = await showTimePicker(context: context, initialTime: initial);
    if (picked == null) return;
    final mins = DateTimeUtils.minutesFromTimeOfDay(picked);
    setState(() {
      if (isStart) {
        _sessionStartMinutes = mins;
        if (_sessionEndMinutes <= _sessionStartMinutes) {
          _sessionEndMinutes = (_sessionStartMinutes + 60).clamp(
            0,
            23 * 60 + 59,
          );
        }
        _recalculateIfAutomatic();
      } else {
        _sessionEndMinutes = mins;
      }
    });
  }

  Future<void> _openActivityEditor({
    ScheduledActivityDraft? editing,
    int? editIndex,
    bool startAsBreak = false,
  }) async {
    final sessionProv = context.read<SessionProvider>();
    final studentProv = context.read<StudentProvider>();
    final dateKey = DateTimeUtils.toDateKey(_selectedDate);
    final existingDayActivities = sessionProv.activitiesForDate(dateKey);
    final editingSessionId = widget.existingSession?.id;

    final isBreakInit = editing?.isBreak ?? startAsBreak;
    var isBreak = isBreakInit;
    var categoryId =
        editing?.categoryId ??
        (_sessionType == SessionType.evening
            ? ActivityCategories.eveningDiscussion
            : ActivityCategories.morningQuote);
    final defaultCat = ActivityCategories.byId(categoryId);

    final titleController = TextEditingController(
      text: editing?.title ?? (isBreak ? 'Short Break' : defaultCat.name),
    );
    final notesController = TextEditingController(text: editing?.notes ?? '');
    var titleEdited = editing != null;

    var durationMinutes =
        editing?.durationMinutes ??
        (isBreak ? 10 : defaultCat.defaultDurationMinutes);
    final durationController = TextEditingController(
      text: durationMinutes.toString(),
    );

    final suggestedStart = ScheduleValidator.nextSuggestedStartMinutes(
      sessionStartMinutes: _sessionStartMinutes,
      existingItems: _drafts,
    );
    var startMinutes = editing?.startMinutes ?? suggestedStart;
    var endMinutes = editing?.endMinutes ?? (startMinutes + durationMinutes);

    final selectedStudentIds = List<String>.from(editing?.studentIds ?? []);
    final studentNamesMap = Map<String, String>.from(
      editing?.studentNames ?? {},
    );
    var studentSearch = '';

    final allStudents = studentProv.allStudents;

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      showDragHandle: true,
      backgroundColor: Colors.white,
      shape: const RoundedRectangleBorder(
        borderRadius: BorderRadius.vertical(top: Radius.circular(20)),
      ),
      builder: (ctx) {
        return StatefulBuilder(
          builder: (ctx, setModalState) {
            final inset = MediaQuery.of(ctx).viewInsets.bottom;
            final filteredStudents = allStudents.where((s) {
              final q = studentSearch.trim().toLowerCase();
              if (q.isEmpty) return true;
              return s.name.toLowerCase().contains(q);
            }).toList();

            // Sort active first
            filteredStudents.sort((a, b) {
              if (a.isActive != b.isActive) return a.isActive ? -1 : 1;
              return a.name.toLowerCase().compareTo(b.name.toLowerCase());
            });

            return DraggableScrollableSheet(
              expand: false,
              initialChildSize: 0.85,
              maxChildSize: 0.95,
              minChildSize: 0.5,
              builder: (_, scrollController) {
                return Padding(
                  padding: EdgeInsets.fromLTRB(18, 14, 18, 16 + inset),
                  child: ListView(
                    controller: scrollController,
                    children: [
                      Center(
                        child: Container(
                          width: 40,
                          height: 4,
                          margin: const EdgeInsets.only(bottom: 12),
                          decoration: BoxDecoration(
                            color: Colors.grey.shade300,
                            borderRadius: BorderRadius.circular(2),
                          ),
                        ),
                      ),
                      Text(
                        editing == null
                            ? (isBreak ? 'Add Break' : 'Add Scheduled Activity')
                            : (isBreak
                                  ? 'Edit Break'
                                  : 'Edit Scheduled Activity'),
                        style: const TextStyle(
                          fontSize: 19,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.navyBlue,
                        ),
                      ),
                      const SizedBox(height: 10),
                      SwitchListTile.adaptive(
                        contentPadding: EdgeInsets.zero,
                        title: const Text(
                          'Break Slot',
                          style: TextStyle(fontWeight: FontWeight.w600),
                        ),
                        subtitle: const Text(
                          'Turn on to insert a break between activities.',
                          style: TextStyle(fontSize: 12),
                        ),
                        value: isBreak,
                        onChanged: (val) {
                          setModalState(() {
                            isBreak = val;
                            if (!titleEdited) {
                              titleController.text = val
                                  ? 'Short Break'
                                  : ActivityCategories.byId(categoryId).name;
                            }
                            if (val) {
                              selectedStudentIds.clear();
                            }
                          });
                        },
                      ),
                      if (!isBreak) ...[
                        const SizedBox(height: 8),
                        DropdownButtonFormField<String>(
                          initialValue: categoryId,
                          isExpanded: true,
                          decoration: const InputDecoration(
                            labelText: 'Activity Category',
                            prefixIcon: Icon(Icons.category_outlined),
                          ),
                          items: ActivityCategories.allCategories
                              .map(
                                (cat) => DropdownMenuItem(
                                  value: cat.id,
                                  child: Row(
                                    children: [
                                      Icon(cat.icon, size: 18),
                                      const SizedBox(width: 8),
                                      Flexible(
                                        child: Text(
                                          cat.name,
                                          overflow: TextOverflow.ellipsis,
                                        ),
                                      ),
                                    ],
                                  ),
                                ),
                              )
                              .toList(),
                          onChanged: (val) {
                            if (val == null) return;
                            final cat = ActivityCategories.byId(val);
                            setModalState(() {
                              categoryId = val;
                              if (!titleEdited) {
                                titleController.text = cat.name;
                              }
                              durationMinutes = cat.defaultDurationMinutes;
                              durationController.text = durationMinutes
                                  .toString();
                              endMinutes = startMinutes + durationMinutes;
                            });
                          },
                        ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: titleController,
                        onChanged: (_) => titleEdited = true,
                        decoration: InputDecoration(
                          labelText: isBreak
                              ? 'Break Label *'
                              : 'Activity Title *',
                          hintText: isBreak
                              ? 'e.g. Tea Break'
                              : 'Enter custom or category title',
                          prefixIcon: const Icon(Icons.title),
                        ),
                      ),
                      const SizedBox(height: 12),
                      if (_schedulingMode == SchedulingMode.automatic) ...[
                        const Text(
                          'Duration (minutes) — Automatic Time Calculation',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          children: [5, 10, 15, 20, 30, 45].map((m) {
                            return ChoiceChip(
                              label: Text('${m}m'),
                              selected: durationMinutes == m,
                              onSelected: (_) {
                                setModalState(() {
                                  durationMinutes = m;
                                  durationController.text = '$m';
                                  endMinutes = startMinutes + m;
                                });
                              },
                            );
                          }).toList(),
                        ),
                        const SizedBox(height: 8),
                        TextField(
                          controller: durationController,
                          keyboardType: TextInputType.number,
                          onChanged: (val) {
                            final parsed = int.tryParse(val);
                            if (parsed != null && parsed > 0) {
                              setModalState(() {
                                durationMinutes = parsed;
                                endMinutes = startMinutes + parsed;
                              });
                            }
                          },
                          decoration: const InputDecoration(
                            labelText: 'Custom Duration (minutes)',
                            prefixIcon: Icon(Icons.timer_outlined),
                          ),
                        ),
                        const SizedBox(height: 8),
                        Container(
                          padding: const EdgeInsets.all(10),
                          decoration: BoxDecoration(
                            color: AppTheme.cardSoftBlue,
                            borderRadius: BorderRadius.circular(10),
                          ),
                          child: Text(
                            'Estimated slot: ${DateTimeUtils.formatTimeRange(startMinutes, startMinutes + durationMinutes)}',
                            style: const TextStyle(
                              fontWeight: FontWeight.w600,
                              color: AppTheme.navyBlue,
                            ),
                          ),
                        ),
                      ] else ...[
                        const Text(
                          'Manual Start & End Time',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 13,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        const SizedBox(height: 8),
                        Row(
                          children: [
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime:
                                        DateTimeUtils.timeOfDayFromMinutes(
                                          startMinutes,
                                        ),
                                  );
                                  if (picked != null) {
                                    final s =
                                        DateTimeUtils.minutesFromTimeOfDay(
                                          picked,
                                        );
                                    setModalState(() {
                                      startMinutes = s;
                                      if (endMinutes <= startMinutes) {
                                        endMinutes =
                                            startMinutes + durationMinutes;
                                      } else {
                                        durationMinutes =
                                            endMinutes - startMinutes;
                                      }
                                    });
                                  }
                                },
                                icon: const Icon(Icons.play_arrow, size: 16),
                                label: Text(
                                  'Start: ${DateTimeUtils.formatMinutes(startMinutes)}',
                                ),
                              ),
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: OutlinedButton.icon(
                                onPressed: () async {
                                  final picked = await showTimePicker(
                                    context: ctx,
                                    initialTime:
                                        DateTimeUtils.timeOfDayFromMinutes(
                                          endMinutes,
                                        ),
                                  );
                                  if (picked != null) {
                                    final e =
                                        DateTimeUtils.minutesFromTimeOfDay(
                                          picked,
                                        );
                                    setModalState(() {
                                      endMinutes = e;
                                      if (endMinutes > startMinutes) {
                                        durationMinutes =
                                            endMinutes - startMinutes;
                                      }
                                    });
                                  }
                                },
                                icon: const Icon(Icons.stop, size: 16),
                                label: Text(
                                  'End: ${DateTimeUtils.formatMinutes(endMinutes)}',
                                ),
                              ),
                            ),
                          ],
                        ),
                      ],
                      if (!isBreak) ...[
                        const SizedBox(height: 14),
                        Row(
                          mainAxisAlignment: MainAxisAlignment.spaceBetween,
                          children: [
                            Text(
                              'Assign Students (${selectedStudentIds.length} selected)',
                              style: const TextStyle(
                                fontWeight: FontWeight.bold,
                                fontSize: 14,
                                color: AppTheme.deepNavy,
                              ),
                            ),
                            if (selectedStudentIds.isNotEmpty)
                              TextButton(
                                onPressed: () {
                                  setModalState(() {
                                    selectedStudentIds.clear();
                                    studentNamesMap.clear();
                                  });
                                },
                                child: const Text('Clear'),
                              ),
                          ],
                        ),
                        TextField(
                          onChanged: (v) =>
                              setModalState(() => studentSearch = v),
                          decoration: const InputDecoration(
                            hintText: 'Search students...',
                            prefixIcon: Icon(Icons.search, size: 20),
                            isDense: true,
                          ),
                        ),
                        const SizedBox(height: 8),
                        if (filteredStudents.isEmpty)
                          const Padding(
                            padding: EdgeInsets.symmetric(vertical: 12),
                            child: Text(
                              'No registered students available. Add students in the Students tab first.',
                              style: TextStyle(color: Colors.black54),
                            ),
                          )
                        else
                          Container(
                            constraints: const BoxConstraints(maxHeight: 220),
                            decoration: BoxDecoration(
                              border: Border.all(color: Colors.grey.shade300),
                              borderRadius: BorderRadius.circular(12),
                            ),
                            child: ListView.builder(
                              shrinkWrap: true,
                              itemCount: filteredStudents.length,
                              itemBuilder: (_, idx) {
                                final StudentModel student =
                                    filteredStudents[idx];
                                final selected = selectedStudentIds.contains(
                                  student.id,
                                );
                                final activityId =
                                    editing?.id ?? '__new_activity__';
                                final effectiveEnd =
                                    _schedulingMode == SchedulingMode.automatic
                                    ? startMinutes + durationMinutes
                                    : endMinutes;
                                final conflicts =
                                    ScheduleValidator.findStudentConflicts(
                                      studentId: student.id,
                                      studentName: student.name,
                                      activityId: activityId,
                                      activityTitle: titleController.text
                                          .trim(),
                                      startMinutes: startMinutes,
                                      endMinutes: effectiveEnd,
                                      currentSessionDrafts: _drafts,
                                      existingDayActivities:
                                          existingDayActivities,
                                      editingSessionId: editingSessionId,
                                    );
                                final hasConflict = conflicts.isNotEmpty;

                                return CheckboxListTile(
                                  dense: true,
                                  value: selected,
                                  title: Row(
                                    children: [
                                      Flexible(
                                        child: Text(
                                          student.name,
                                          style: TextStyle(
                                            fontWeight: FontWeight.w600,
                                            color: student.isActive
                                                ? AppTheme.deepNavy
                                                : Colors.grey,
                                          ),
                                        ),
                                      ),
                                      if (!student.isActive)
                                        const Text(
                                          ' (Inactive)',
                                          style: TextStyle(
                                            fontSize: 11,
                                            color: Colors.grey,
                                          ),
                                        ),
                                    ],
                                  ),
                                  subtitle: hasConflict
                                      ? Text(
                                          'Conflict: ${conflicts.first.conflictingActivityTitle} (${DateTimeUtils.formatTimeRange(conflicts.first.startMinutes, conflicts.first.endMinutes)})',
                                          style: const TextStyle(
                                            color: AppTheme.errorRed,
                                            fontSize: 11,
                                            fontWeight: FontWeight.w600,
                                          ),
                                        )
                                      : null,
                                  onChanged: (checked) {
                                    if (checked == true && hasConflict) {
                                      ScaffoldMessenger.of(ctx).showSnackBar(
                                        SnackBar(
                                          content: Text(
                                            conflicts.first.message,
                                          ),
                                          backgroundColor: AppTheme.errorRed,
                                        ),
                                      );
                                      return;
                                    }
                                    setModalState(() {
                                      if (checked == true) {
                                        if (!selectedStudentIds.contains(
                                          student.id,
                                        )) {
                                          selectedStudentIds.add(student.id);
                                        }
                                        studentNamesMap[student.id] =
                                            student.name;
                                      } else {
                                        selectedStudentIds.remove(student.id);
                                      }
                                    });
                                  },
                                );
                              },
                            ),
                          ),
                      ],
                      const SizedBox(height: 12),
                      TextField(
                        controller: notesController,
                        maxLines: 2,
                        decoration: const InputDecoration(
                          labelText: 'Notes / Instructions (Optional)',
                          prefixIcon: Icon(Icons.notes_outlined),
                        ),
                      ),
                      const SizedBox(height: 16),
                      SizedBox(
                        height: 48,
                        child: ElevatedButton(
                          onPressed: () {
                            final title = titleController.text.trim();
                            if (title.isEmpty) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text('Title cannot be empty.'),
                                  backgroundColor: AppTheme.errorRed,
                                ),
                              );
                              return;
                            }
                            if (durationMinutes <= 0) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'Duration must be greater than 0 minutes.',
                                  ),
                                  backgroundColor: AppTheme.errorRed,
                                ),
                              );
                              return;
                            }
                            if (_schedulingMode == SchedulingMode.manual &&
                                endMinutes <= startMinutes) {
                              ScaffoldMessenger.of(ctx).showSnackBar(
                                const SnackBar(
                                  content: Text(
                                    'End time must be after start time.',
                                  ),
                                  backgroundColor: AppTheme.errorRed,
                                ),
                              );
                              return;
                            }

                            final catInfo = ActivityCategories.byId(categoryId);
                            final draft = ScheduledActivityDraft(
                              id: editing?.id ?? sessionProv.newActivityId(),
                              isBreak: isBreak,
                              categoryId: isBreak
                                  ? ActivityCategories.custom
                                  : categoryId,
                              categoryName: isBreak ? 'Break' : catInfo.name,
                              title: title,
                              notes: notesController.text.trim(),
                              startMinutes: startMinutes,
                              endMinutes:
                                  _schedulingMode == SchedulingMode.automatic
                                  ? startMinutes + durationMinutes
                                  : endMinutes,
                              durationMinutes: durationMinutes,
                              studentIds: isBreak
                                  ? const []
                                  : selectedStudentIds.toSet().toList(),
                              studentNames: isBreak
                                  ? const {}
                                  : Map<String, String>.from(studentNamesMap),
                              completedStudentIds:
                                  editing?.completedStudentIds ?? const [],
                              isCompleted: editing?.isCompleted ?? false,
                            );

                            setState(() {
                              if (editIndex != null) {
                                _drafts[editIndex] = draft;
                              } else {
                                _drafts.add(draft);
                              }
                              _recalculateIfAutomatic();
                            });
                            Navigator.pop(ctx);
                          },
                          child: Text(
                            editing == null
                                ? 'Add to Schedule'
                                : 'Update Activity',
                          ),
                        ),
                      ),
                    ],
                  ),
                );
              },
            );
          },
        );
      },
    );
  }

  Future<void> _removeActivity(int index) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Remove Activity?',
      message: 'Remove "${_drafts[index].title}" from this session?',
      confirmLabel: 'Remove',
    );
    if (!confirmed) return;
    setState(() {
      _drafts.removeAt(index);
      _recalculateIfAutomatic();
    });
  }

  void _moveActivity(int oldIndex, int newIndex) {
    setState(() {
      final item = _drafts.removeAt(oldIndex);
      _drafts.insert(newIndex, item);
      _recalculateIfAutomatic();
    });
  }

  Future<void> _saveSchedule() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;

    final sessionProv = context.read<SessionProvider>();
    final authProv = context.read<AppAuthProvider>();
    final userId = authProv.currentUserId;
    if (userId == null) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(const SnackBar(content: Text('Please sign in first.')));
      return;
    }

    final dateKey = DateTimeUtils.toDateKey(_selectedDate);
    final existingDayActivities = sessionProv.activitiesForDate(dateKey);

    final validation = ScheduleValidator.validateSessionSchedule(
      sessionTitle: _titleController.text.trim(),
      sessionStartMinutes: _sessionStartMinutes,
      sessionEndMinutes: _sessionEndMinutes,
      activities: _drafts,
      existingDayActivities: existingDayActivities,
      editingSessionId: widget.existingSession?.id,
    );

    if (!validation.isValid) {
      await showDialog<void>(
        context: context,
        builder: (ctx) => AlertDialog(
          title: const Row(
            children: [
              Icon(Icons.error_outline, color: AppTheme.errorRed),
              SizedBox(width: 8),
              Text('Schedule Validation'),
            ],
          ),
          content: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: validation.allMessages
                  .map(
                    (msg) => Padding(
                      padding: const EdgeInsets.only(bottom: 8),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            '• ',
                            style: TextStyle(color: AppTheme.errorRed),
                          ),
                          Expanded(child: Text(msg)),
                        ],
                      ),
                    ),
                  )
                  .toList(),
            ),
          ),
          actions: [
            if (_drafts.isNotEmpty &&
                _drafts.last.endMinutes > _sessionEndMinutes)
              TextButton(
                onPressed: () {
                  Navigator.pop(ctx);
                  _fitSessionEndTimeToActivities();
                },
                child: const Text('Fit Session End Time'),
              ),
            ElevatedButton(
              onPressed: () => Navigator.pop(ctx),
              child: const Text('Fix Issues'),
            ),
          ],
        ),
      );
      return;
    }

    final now = DateTime.now();
    final existing = widget.existingSession;
    final session = SessionModel(
      id: existing?.id ?? sessionProv.newSessionId(),
      userId: userId,
      title: _titleController.text.trim(),
      sessionType: _sessionType,
      dateKey: dateKey,
      date: DateTime(
        _selectedDate.year,
        _selectedDate.month,
        _selectedDate.day,
      ),
      startMinutes: _sessionStartMinutes,
      endMinutes: _sessionEndMinutes,
      description: _descriptionController.text.trim(),
      discussionTopic: _discussionTopicController.text.trim().isEmpty
          ? null
          : _discussionTopicController.text.trim(),
      status: _sessionStatus,
      schedulingMode: _schedulingMode,
      totalActivities: _drafts.where((d) => !d.isBreak).length,
      completedActivities: _drafts
          .where((d) => !d.isBreak && d.isCompleted)
          .length,
      createdAt: existing?.createdAt ?? now,
      updatedAt: now,
    );

    final saved = await sessionProv.saveSessionWithSchedule(
      session: session,
      drafts: _drafts,
      isEditing: _isEditing,
    );

    if (!mounted) return;
    if (saved != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(
            _isEditing
                ? 'Schedule updated successfully.'
                : 'Session schedule saved to Supabase.',
          ),
          backgroundColor: AppTheme.completedGreenText,
        ),
      );
      Navigator.pop(context, saved);
    } else if (sessionProv.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(sessionProv.errorMessage!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final sessionProv = context.watch<SessionProvider>();

    return Scaffold(
      appBar: AppBar(
        title: Text(_isEditing ? 'Edit Schedule' : 'Create Session Schedule'),
      ),
      body: AppPageBody(
        child: Form(
          key: _formKey,
          child: Column(
            children: [
              Expanded(
                child: ListView(
                  padding: const EdgeInsets.all(14),
                  children: [
                    // Session Information Card
                    Card(
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Session Details',
                              style: TextStyle(
                                fontSize: 16,
                                fontWeight: FontWeight.bold,
                                color: AppTheme.deepNavy,
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _titleController,
                              onChanged: (_) => _titleManuallyEdited = true,
                              validator: (v) => (v?.trim() ?? '').isEmpty
                                  ? 'Session title is required'
                                  : null,
                              decoration: const InputDecoration(
                                labelText: 'Session Title *',
                                prefixIcon: Icon(Icons.event_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            SegmentedButton<SessionType>(
                              direction: MediaQuery.sizeOf(context).width < 420
                                  ? Axis.vertical
                                  : Axis.horizontal,
                              segments: SessionType.values
                                  .map(
                                    (t) => ButtonSegment(
                                      value: t,
                                      label: Text(t.shortLabel),
                                    ),
                                  )
                                  .toList(),
                              selected: {_sessionType},
                              onSelectionChanged: (set) =>
                                  _onSessionTypeChanged(set.first),
                            ),
                            const SizedBox(height: 12),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: _pickSessionDate,
                                    icon: const Icon(
                                      Icons.calendar_month,
                                      size: 18,
                                    ),
                                    label: Text(
                                      DateTimeUtils.formatShortDate(
                                        _selectedDate,
                                      ),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: DropdownButtonFormField<SessionStatus>(
                                    initialValue: _sessionStatus,
                                    isExpanded: true,
                                    decoration: const InputDecoration(
                                      labelText: 'Status',
                                      isDense: true,
                                      contentPadding: EdgeInsets.symmetric(
                                        horizontal: 10,
                                        vertical: 10,
                                      ),
                                    ),
                                    items: SessionStatus.values
                                        .map(
                                          (s) => DropdownMenuItem(
                                            value: s,
                                            child: Text(
                                              s.displayName,
                                              overflow: TextOverflow.ellipsis,
                                              style: const TextStyle(
                                                fontSize: 13,
                                              ),
                                            ),
                                          ),
                                        )
                                        .toList(),
                                    onChanged: (val) {
                                      if (val != null) {
                                        setState(() => _sessionStatus = val);
                                      }
                                    },
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 10),
                            Row(
                              children: [
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _pickSessionTime(isStart: true),
                                    icon: const Icon(Icons.schedule, size: 16),
                                    label: Text(
                                      'Start: ${DateTimeUtils.formatMinutes(_sessionStartMinutes)}',
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 8),
                                Expanded(
                                  child: OutlinedButton.icon(
                                    onPressed: () =>
                                        _pickSessionTime(isStart: false),
                                    icon: const Icon(Icons.schedule, size: 16),
                                    label: Text(
                                      'End: ${DateTimeUtils.formatMinutes(_sessionEndMinutes)}',
                                    ),
                                  ),
                                ),
                              ],
                            ),
                            if (_sessionType == SessionType.evening) ...[
                              const SizedBox(height: 12),
                              TextFormField(
                                controller: _discussionTopicController,
                                decoration: const InputDecoration(
                                  labelText: 'Evening Discussion Topic',
                                  hintText: 'e.g. Importance of Teamwork',
                                  prefixIcon: Icon(Icons.forum_outlined),
                                ),
                              ),
                            ],
                            const SizedBox(height: 12),
                            TextFormField(
                              controller: _descriptionController,
                              maxLines: 2,
                              decoration: const InputDecoration(
                                labelText: 'Session Description (Optional)',
                                prefixIcon: Icon(Icons.description_outlined),
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Scheduling Mode Card
                    Card(
                      color: AppTheme.cardSoftBlue,
                      child: Padding(
                        padding: const EdgeInsets.all(14),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            const Text(
                              'Scheduling Mode',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.deepNavy,
                              ),
                            ),
                            const SizedBox(height: 8),
                            SegmentedButton<SchedulingMode>(
                              direction: MediaQuery.sizeOf(context).width < 420
                                  ? Axis.vertical
                                  : Axis.horizontal,
                              segments: const [
                                ButtonSegment(
                                  value: SchedulingMode.automatic,
                                  label: Text('Automatic'),
                                  icon: Icon(Icons.auto_fix_high, size: 16),
                                ),
                                ButtonSegment(
                                  value: SchedulingMode.manual,
                                  label: Text('Manual'),
                                  icon: Icon(Icons.tune, size: 16),
                                ),
                              ],
                              selected: {_schedulingMode},
                              onSelectionChanged: (set) {
                                setState(() {
                                  _schedulingMode = set.first;
                                  _recalculateIfAutomatic();
                                });
                              },
                            ),
                            const SizedBox(height: 6),
                            Text(
                              _schedulingMode == SchedulingMode.automatic
                                  ? 'Automatic mode calculates continuous time slots sequentially from your session start time and each activity duration.'
                                  : 'Manual mode lets you set custom start and end times for each activity.',
                              style: const TextStyle(
                                fontSize: 12,
                                color: AppTheme.navyBlue,
                              ),
                            ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),

                    // Activities Header & Actions
                    Row(
                      children: [
                        Expanded(
                          child: Text(
                            'Scheduled Activities (${_drafts.length})',
                            style: const TextStyle(
                              fontSize: 16,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                        ),
                        if (_sessionType == SessionType.morning)
                          TextButton.icon(
                            onPressed: _loadMorningTemplate,
                            icon: const Icon(Icons.playlist_add, size: 18),
                            label: const Text('7-Item Preset'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 6),
                    Row(
                      children: [
                        Expanded(
                          child: ElevatedButton.icon(
                            onPressed: () => _openActivityEditor(),
                            icon: const Icon(Icons.add),
                            label: const Text('Add Activity'),
                          ),
                        ),
                        const SizedBox(width: 8),
                        OutlinedButton.icon(
                          onPressed: () =>
                              _openActivityEditor(startAsBreak: true),
                          icon: const Icon(Icons.coffee_outlined),
                          label: const Text('Add Break'),
                        ),
                      ],
                    ),
                    const SizedBox(height: 10),

                    if (_drafts.isEmpty)
                      Container(
                        padding: const EdgeInsets.all(24),
                        decoration: BoxDecoration(
                          color: Colors.white,
                          borderRadius: BorderRadius.circular(14),
                          border: Border.all(color: Colors.grey.shade300),
                        ),
                        child: const Column(
                          children: [
                            Icon(
                              Icons.timeline,
                              size: 36,
                              color: AppTheme.navyBlue,
                            ),
                            SizedBox(height: 8),
                            Text(
                              'No activities scheduled yet',
                              style: TextStyle(
                                fontWeight: FontWeight.bold,
                                color: AppTheme.deepNavy,
                              ),
                            ),
                            SizedBox(height: 4),
                            Text(
                              'Tap "Add Activity" or "7-Item Preset" to build a continuous schedule.',
                              textAlign: TextAlign.center,
                              style: TextStyle(
                                fontSize: 12,
                                color: Colors.black54,
                              ),
                            ),
                          ],
                        ),
                      )
                    else
                      ReorderableListView.builder(
                        shrinkWrap: true,
                        physics: const NeverScrollableScrollPhysics(),
                        itemCount: _drafts.length,
                        // ignore: deprecated_member_use
                        onReorder: (oldIndex, newIndex) {
                          _moveActivity(
                            oldIndex,
                            oldIndex < newIndex ? newIndex - 1 : newIndex,
                          );
                        },
                        itemBuilder: (context, index) {
                          final item = _drafts[index];
                          final studentsLabel = item.isBreak
                              ? 'Break (${item.durationMinutes} min)'
                              : (item.studentIds.isEmpty
                                    ? 'No student assigned'
                                    : item.studentIds
                                          .map(
                                            (id) =>
                                                item.studentNames[id] ??
                                                'Student',
                                          )
                                          .join(', '));
                          final outOfBounds =
                              item.startMinutes < _sessionStartMinutes ||
                              item.endMinutes > _sessionEndMinutes;

                          return Card(
                            key: ValueKey(item.id),
                            color: item.isBreak
                                ? const Color(0xFFF1F5F9)
                                : AppTheme.cardLightBlue,
                            margin: const EdgeInsets.only(bottom: 8),
                            child: ListTile(
                              onTap: () => _openActivityEditor(
                                editing: item,
                                editIndex: index,
                              ),
                              leading: CircleAvatar(
                                backgroundColor: item.isBreak
                                    ? Colors.grey.shade300
                                    : AppTheme.navyBlue,
                                child: item.isBreak
                                    ? const Icon(
                                        Icons.coffee,
                                        color: Colors.black87,
                                        size: 18,
                                      )
                                    : Text(
                                        '${index + 1}',
                                        style: const TextStyle(
                                          color: Colors.white,
                                          fontWeight: FontWeight.bold,
                                        ),
                                      ),
                              ),
                              title: Text(
                                item.title,
                                style: const TextStyle(
                                  fontWeight: FontWeight.bold,
                                  color: AppTheme.deepNavy,
                                ),
                              ),
                              subtitle: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Text(
                                    '${DateTimeUtils.formatTimeRange(item.startMinutes, item.endMinutes)} '
                                    '(${item.durationMinutes} min)',
                                    style: TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: outOfBounds
                                          ? AppTheme.errorRed
                                          : AppTheme.primaryColor,
                                    ),
                                  ),
                                  Text(
                                    studentsLabel,
                                    maxLines: 2,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      color: Colors.black87,
                                    ),
                                  ),
                                  if (outOfBounds)
                                    const Text(
                                      'Exceeds session end time',
                                      style: TextStyle(
                                        fontSize: 11,
                                        color: AppTheme.errorRed,
                                        fontWeight: FontWeight.bold,
                                      ),
                                    ),
                                ],
                              ),
                              isThreeLine: true,
                              trailing: Row(
                                mainAxisSize: MainAxisSize.min,
                                children: [
                                  IconButton(
                                    tooltip: 'Remove',
                                    onPressed: () => _removeActivity(index),
                                    icon: const Icon(
                                      Icons.delete_outline,
                                      color: AppTheme.errorRed,
                                      size: 20,
                                    ),
                                  ),
                                  ReorderableDragStartListener(
                                    index: index,
                                    child: const Icon(
                                      Icons.drag_handle,
                                      color: AppTheme.navyBlue,
                                    ),
                                  ),
                                ],
                              ),
                            ),
                          );
                        },
                      ),
                    if (_drafts.isNotEmpty &&
                        _drafts.last.endMinutes > _sessionEndMinutes) ...[
                      const SizedBox(height: 8),
                      OutlinedButton.icon(
                        onPressed: _fitSessionEndTimeToActivities,
                        icon: const Icon(Icons.auto_awesome),
                        label: Text(
                          'Extend Session End Time to ${DateTimeUtils.formatMinutes(_drafts.last.endMinutes)}',
                        ),
                      ),
                    ],
                  ],
                ),
              ),
              Container(
                padding: const EdgeInsets.fromLTRB(14, 10, 14, 14),
                decoration: const BoxDecoration(
                  color: Colors.white,
                  boxShadow: [
                    BoxShadow(
                      color: Colors.black12,
                      blurRadius: 6,
                      offset: Offset(0, -2),
                    ),
                  ],
                ),
                child: Row(
                  children: [
                    Expanded(
                      child: OutlinedButton(
                        onPressed: sessionProv.isSaving
                            ? null
                            : () => Navigator.pop(context),
                        style: OutlinedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                          side: const BorderSide(color: AppTheme.navyBlue),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(12),
                          ),
                        ),
                        child: const Text('Cancel'),
                      ),
                    ),
                    const SizedBox(width: 10),
                    Expanded(
                      flex: 2,
                      child: ElevatedButton(
                        onPressed: sessionProv.isSaving ? null : _saveSchedule,
                        style: ElevatedButton.styleFrom(
                          minimumSize: const Size.fromHeight(46),
                        ),
                        child: sessionProv.isSaving
                            ? const SizedBox(
                                width: 22,
                                height: 22,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.5,
                                  color: Colors.white,
                                ),
                              )
                            : Text(
                                _isEditing
                                    ? 'Update Schedule'
                                    : 'Save Schedule',
                              ),
                      ),
                    ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
