import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/student_rating_model.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/screens/morning/advisor_morning_views.dart';
import 'package:mini_project/services/morning_repository.dart';
import 'package:mini_project/widgets/stored_avatar.dart';

/// Resolved group + intern + activity slot for a specific assignment date.
class RateableInternSlot {
  const RateableInternSlot({
    required this.studentId,
    required this.studentName,
    required this.studentPhotoUrl,
    required this.groupId,
    required this.groupName,
    required this.advisorId,
    required this.advisorName,
    required this.assignmentId,
    required this.activityKey,
    required this.activityLabel,
    required this.dateKey,
    required this.isAbsent,
    required this.isReplacement,
    this.replacementForName,
    this.ownRating,
    this.otherRoleRatings = const [],
  });

  final String studentId;
  final String studentName;
  final String? studentPhotoUrl;
  final String groupId;
  final String groupName;
  final String advisorId;
  final String advisorName;
  final String? assignmentId;
  final String activityKey;
  final String activityLabel;
  final String dateKey;
  final bool isAbsent;
  final bool isReplacement;
  final String? replacementForName;
  final StudentPerformanceRating? ownRating;
  final List<StudentPerformanceRating> otherRoleRatings;
}

typedef SavePerformanceRatingCallback = Future<bool> Function({
  String? ratingId,
  required String studentId,
  required String groupId,
  String? assignmentId,
  required String activity,
  required String assignmentDate,
  required int bodyLanguageScore,
  required int performanceScore,
  required int confidenceScore,
  required int voiceModulationScore,
  required String feedback,
});

/// Main Rating tab shown exclusively to authenticated Admin and Advisor users.
class StudentRatingsTab extends StatefulWidget {
  const StudentRatingsTab({
    super.key,
    required this.role,
    required this.userId,
    required this.data,
    required this.selectedDate,
    required this.onDateChanged,
    required this.onSaveRating,
    required this.fetchHistoryForStudent,
    required this.resolveName,
    required this.formatDate,
  });

  final UserRole role;
  final String userId;
  final Map<String, List<MorningRow>> data;
  final DateTime selectedDate;
  final ValueChanged<DateTime> onDateChanged;
  final SavePerformanceRatingCallback onSaveRating;
  final Future<List<MorningRow>> Function(String studentId)
  fetchHistoryForStudent;
  final String Function(Object? profileId) resolveName;
  final String Function(Object? dateValue) formatDate;

  @override
  State<StudentRatingsTab> createState() => _StudentRatingsTabState();
}

class _StudentRatingsTabState extends State<StudentRatingsTab> {
  int _subTab = 0; // 0 = Rate Session, 1 = Rating History
  String? _selectedGroupId;
  String _search = '';
  bool _initializedDefaultDate = false;

  List<MorningRow> _rows(String key) => widget.data[key] ?? const [];

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  DateTime? _parseDateKey(String? raw) {
    if (raw == null || raw.length < 10) return null;
    final parsed = DateTime.tryParse(raw.substring(0, 10));
    return parsed == null ? null : DateUtils.dateOnly(parsed);
  }

  List<String> _availableDateKeys() {
    final keys = <String>{};
    for (final a in _rows('assignments')) {
      if (a['status'] == 'cancelled') continue;
      final session = _rows('sessions')
          .where((s) => s['id'] == a['session_id'] && s['status'] != 'cancelled')
          .firstOrNull;
      final raw = session?['session_date']?.toString() ?? '';
      if (raw.length >= 10) keys.add(raw.substring(0, 10));
    }
    for (final r in _rows('ratings')) {
      final raw = r['assignment_date']?.toString() ?? '';
      if (raw.length >= 10) keys.add(raw.substring(0, 10));
    }
    final list = keys.toList()..sort((a, b) => b.compareTo(a));
    return list;
  }

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (!mounted || _initializedDefaultDate) return;
      _initializedDefaultDate = true;
      final currentKey = _dateKey(widget.selectedDate);
      final available = _availableDateKeys();
      if (available.isNotEmpty && !available.contains(currentKey)) {
        final target = _parseDateKey(available.first);
        if (target != null) {
          widget.onDateChanged(target);
        }
      }
    });
  }

  List<StudentPerformanceRating> _allRatings() {
    final list = _rows('ratings')
        .map(StudentPerformanceRating.fromRow)
        .toList();
    list.sort((a, b) {
      final byDate = b.assignmentDate.compareTo(a.assignmentDate);
      if (byDate != 0) return byDate;
      final at = a.updatedAt ?? a.createdAt ?? DateTime(2000);
      final bt = b.updatedAt ?? b.createdAt ?? DateTime(2000);
      return bt.compareTo(at);
    });
    return list;
  }

  List<RateableInternSlot> _slotsForDate(String dateKey) {
    final sessionsById = <String, MorningRow>{
      for (final s in _rows('sessions'))
        if (s['id'] != null) s['id'].toString(): s,
    };
    final groupsById = <String, MorningRow>{
      for (final g in _rows('groups'))
        if (g['id'] != null) g['id'].toString(): g,
    };
    final peopleById = <String, MorningRow>{
      for (final p in _rows('people'))
        if (p['id'] != null) p['id'].toString(): p,
    };

    final absentIds = <String>{};
    for (final l in _rows('leaves')) {
      final lDate = l['session_date']?.toString() ?? '';
      if (l['status'] == 'absent' && lDate.startsWith(dateKey)) {
        final iid = l['intern_id']?.toString();
        if (iid != null) absentIds.add(iid);
      }
    }

    final ratings = _allRatings();
    final ratingsByKey = <String, List<StudentPerformanceRating>>{};
    for (final r in ratings) {
      if (r.assignmentDate != dateKey) continue;
      final composite = '${r.studentId}|${r.groupId}|${r.activity}';
      ratingsByKey.putIfAbsent(composite, () => []).add(r);
    }

    final slots = <RateableInternSlot>[];
    final seenSlots = <String>{};

    for (final assignment in _rows('assignments')) {
      if (assignment['status'] == 'cancelled') continue;
      final session = sessionsById[assignment['session_id']?.toString()];
      if (session == null || session['status'] == 'cancelled') continue;
      final sDate = session['session_date']?.toString() ?? '';
      if (!sDate.startsWith(dateKey)) continue;

      final assignmentId = assignment['id']?.toString() ?? '';
      final groupId = assignment['group_id']?.toString() ?? '';
      final group = groupsById[groupId];
      final advisorId =
          (assignment['advisor_id'] ?? group?['advisor_id'])?.toString() ?? '';
      if (widget.role == UserRole.advisor && advisorId != widget.userId) {
        continue;
      }

      final groupName =
          assignment['group_name']?.toString() ??
          group?['name']?.toString() ??
          'Group';
      final advisorName = widget.resolveName(advisorId);

      final participants = _rows('participants')
          .where((p) => p['assignment_id']?.toString() == assignmentId)
          .toList();

      final activeReps = _rows('replacements')
          .where(
            (r) =>
                r['assignment_id']?.toString() == assignmentId &&
                r['status'] == 'active',
          )
          .toList();

      final memberCandidates = participants.isNotEmpty
          ? participants
                .map(
                  (p) => (
                    internId: p['intern_id']?.toString() ?? '',
                    activityKey:
                        (p['activity'] as String?) ??
                        (assignment['category'] as String?) ??
                        'topic',
                    isReplacement: false,
                    replacementFor: null as String?,
                  ),
                )
                .toList()
          : _rows('memberships')
                .where((m) => m['group_id']?.toString() == groupId)
                .map(
                  (m) => (
                    internId: m['intern_id']?.toString() ?? '',
                    activityKey:
                        (m['activity'] as String?) ??
                        (assignment['category'] as String?) ??
                        'topic',
                    isReplacement: false,
                    replacementFor: null as String?,
                  ),
                )
                .toList();

      for (final rep in activeReps) {
        final repInternId = rep['replacement_intern_id']?.toString() ?? '';
        if (repInternId.isEmpty) continue;
        final origName = widget.resolveName(rep['original_intern_id']);
        memberCandidates.add((
          internId: repInternId,
          activityKey:
              rep['activity']?.toString() ??
              assignment['category']?.toString() ??
              'topic',
          isReplacement: true,
          replacementFor: origName,
        ));
      }

      for (final candidate in memberCandidates) {
        if (candidate.internId.isEmpty) continue;
        final dedupeKey =
            '${candidate.internId}|$groupId|${candidate.activityKey}';
        if (!seenSlots.add(dedupeKey)) continue;

        final profile = peopleById[candidate.internId];
        final isAbsent =
            !candidate.isReplacement && absentIds.contains(candidate.internId);
        final allForSlot = ratingsByKey[dedupeKey] ?? const [];
        final ownRating = allForSlot
            .where((r) => r.evaluatorId == widget.userId)
            .firstOrNull;
        final others = allForSlot
            .where((r) => r.evaluatorId != widget.userId)
            .toList();

        slots.add(
          RateableInternSlot(
            studentId: candidate.internId,
            studentName: widget.resolveName(candidate.internId),
            studentPhotoUrl: profile?['photo_url']?.toString(),
            groupId: groupId,
            groupName: groupName,
            advisorId: advisorId,
            advisorName: advisorName,
            assignmentId: assignmentId,
            activityKey: candidate.activityKey,
            activityLabel: MorningActivityCatalog.labelFor(
              candidate.activityKey,
              fallback: candidate.activityKey,
            ),
            dateKey: dateKey,
            isAbsent: isAbsent,
            isReplacement: candidate.isReplacement,
            replacementForName: candidate.replacementFor,
            ownRating: ownRating,
            otherRoleRatings: others,
          ),
        );
      }
    }

    slots.sort((a, b) {
      final byGroup = a.groupName.toLowerCase().compareTo(
        b.groupName.toLowerCase(),
      );
      if (byGroup != 0) return byGroup;
      return a.studentName.toLowerCase().compareTo(b.studentName.toLowerCase());
    });
    return slots;
  }

  Future<void> _pickDate() async {
    final today = DateUtils.dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: widget.selectedDate,
      firstDate: DateTime(today.year - 2),
      lastDate: DateTime(today.year + 2),
    );
    if (picked != null) {
      widget.onDateChanged(DateUtils.dateOnly(picked));
    }
  }

  Future<void> _openEvaluation(
    RateableInternSlot slot, {
    StudentPerformanceRating? editRating,
  }) async {
    final targetRating =
        editRating ?? slot.ownRating ?? slot.otherRoleRatings.firstOrNull;
    final isReadOnlyOther =
        targetRating != null && targetRating.evaluatorId != widget.userId;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudentPerformanceEvaluationScreen(
          role: widget.role,
          userId: widget.userId,
          studentId: slot.studentId,
          studentName: slot.studentName,
          groupId: slot.groupId,
          groupName: slot.groupName,
          assignmentId: slot.assignmentId,
          activityKey: slot.activityKey,
          activityLabel: slot.activityLabel,
          assignmentDate: slot.dateKey,
          existingRating: targetRating,
          otherEvaluations: isReadOnlyOther ? const [] : slot.otherRoleRatings,
          readOnly: isReadOnlyOther,
          onSubmit: widget.onSaveRating,
          onOpenHistory: () => _openHistory(
            studentId: slot.studentId,
            studentName: slot.studentName,
          ),
        ),
      ),
    );
  }

  Future<void> _openHistory({
    required String studentId,
    required String studentName,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => StudentRatingHistoryScreen(
          studentId: studentId,
          studentName: studentName,
          role: widget.role,
          userId: widget.userId,
          fetchHistory: () => widget.fetchHistoryForStudent(studentId),
          cachedRatings: _allRatings()
              .where((r) => r.studentId == studentId)
              .toList(),
          groupNameById: (gid) {
            final g = _rows('groups')
                .where((row) => row['id']?.toString() == gid)
                .firstOrNull;
            return g?['name']?.toString() ?? 'Group';
          },
          onEditRating: (rating, groupName) async {
            await Navigator.of(context).push(
              MaterialPageRoute<void>(
                builder: (_) => StudentPerformanceEvaluationScreen(
                  role: widget.role,
                  userId: widget.userId,
                  studentId: rating.studentId,
                  studentName: studentName,
                  groupId: rating.groupId,
                  groupName: groupName,
                  assignmentId: rating.assignmentId,
                  activityKey: rating.activity,
                  activityLabel: MorningActivityCatalog.labelFor(
                    rating.activity,
                    fallback: rating.activity,
                  ),
                  assignmentDate: rating.assignmentDate,
                  existingRating: rating,
                  otherEvaluations: const [],
                  onSubmit: widget.onSaveRating,
                ),
              ),
            );
          },
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final dateKey = _dateKey(widget.selectedDate);
    final availableDates = _availableDateKeys();
    final allSlots = _slotsForDate(dateKey);

    final groupsMap = <String, String>{};
    for (final slot in allSlots) {
      groupsMap[slot.groupId] = slot.groupName;
    }
    if (_selectedGroupId != null && !groupsMap.containsKey(_selectedGroupId)) {
      _selectedGroupId = null;
    }

    final query = _search.trim().toLowerCase();
    final filteredSlots = allSlots.where((slot) {
      if (_selectedGroupId != null && slot.groupId != _selectedGroupId) {
        return false;
      }
      if (query.isEmpty) return true;
      return slot.studentName.toLowerCase().contains(query) ||
          slot.groupName.toLowerCase().contains(query) ||
          slot.activityLabel.toLowerCase().contains(query);
    }).toList();

    final completedCount = allSlots
        .where((s) => s.ownRating != null || s.otherRoleRatings.isNotEmpty)
        .length;
    final allHistory = _allRatings();
    final filteredHistory = query.isEmpty
        ? allHistory
        : allHistory.where((r) {
            final studentName = widget.resolveName(r.studentId).toLowerCase();
            final act = MorningActivityCatalog.labelFor(
              r.activity,
              fallback: r.activity,
            ).toLowerCase();
            return studentName.contains(query) || act.contains(query);
          }).toList();

    final headerWidgets = <Widget>[
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 4, 4, 10),
        child: Row(
          children: [
            const Expanded(
              child: Text(
                'Student Ratings',
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                  color: Color(0xFF192653),
                  letterSpacing: -0.4,
                ),
              ),
            ),
            SegmentedButton<int>(
              showSelectedIcon: false,
              segments: const [
                ButtonSegment(value: 0, label: Text('Evaluate')),
                ButtonSegment(value: 1, label: Text('History')),
              ],
              selected: {_subTab},
              onSelectionChanged: (sel) => setState(() => _subTab = sel.first),
            ),
          ],
        ),
      ),
      if (_subTab == 0) ...[
        _buildDateSelectorCard(
          dateKey: dateKey,
          availableDates: availableDates,
          groupCount: groupsMap.length,
          totalInterns: allSlots.length,
          completedCount: completedCount,
        ),
        if (allSlots.isNotEmpty) ...[
          const SizedBox(height: 10),
          if (groupsMap.length > 1)
            SizedBox(
              height: 40,
              child: ListView(
                scrollDirection: Axis.horizontal,
                children: [
                  ChoiceChip(
                    label: Text('All Groups (${allSlots.length})'),
                    selected: _selectedGroupId == null,
                    onSelected: (_) => setState(() => _selectedGroupId = null),
                  ),
                  const SizedBox(width: 8),
                  for (final entry in groupsMap.entries) ...[
                    ChoiceChip(
                      label: Text(entry.value),
                      selected: _selectedGroupId == entry.key,
                      onSelected: (_) =>
                          setState(() => _selectedGroupId = entry.key),
                    ),
                    const SizedBox(width: 8),
                  ],
                ],
              ),
            ),
          const SizedBox(height: 10),
          TextField(
            decoration: InputDecoration(
              hintText: 'Search intern, group, or activity...',
              prefixIcon: const Icon(Icons.search),
              suffixIcon: _search.isEmpty
                  ? null
                  : IconButton(
                      icon: const Icon(Icons.clear),
                      onPressed: () => setState(() => _search = ''),
                    ),
            ),
            onChanged: (value) => setState(() => _search = value),
          ),
          const SizedBox(height: 10),
        ],
      ] else ...[
        TextField(
          decoration: InputDecoration(
            hintText: 'Search rating history by intern or activity...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _search.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _search = ''),
                  ),
          ),
          onChanged: (value) => setState(() => _search = value),
        ),
        const SizedBox(height: 10),
      ],
    ];

    final itemCount = _subTab == 0
        ? (filteredSlots.isEmpty ? 1 : filteredSlots.length)
        : (filteredHistory.isEmpty ? 1 : filteredHistory.length);

    return ColoredBox(
      color: const Color(0xFFEFF6FF),
      child: ListView.builder(
        physics: const AlwaysScrollableScrollPhysics(),
        padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
        itemCount: headerWidgets.length + itemCount,
        itemBuilder: (context, index) {
          if (index < headerWidgets.length) {
            return headerWidgets[index];
          }
          final itemIndex = index - headerWidgets.length;

          if (_subTab == 0) {
            if (filteredSlots.isEmpty) {
              return _buildEmptyRateState(
                allSlotsEmpty: allSlots.isEmpty,
                availableDates: availableDates,
              );
            }
            return _InternRatingCard(
              slot: filteredSlots[itemIndex],
              isAdmin: widget.role == UserRole.admin,
              formattedDate: widget.formatDate(filteredSlots[itemIndex].dateKey),
              onRate: () => _openEvaluation(filteredSlots[itemIndex]),
              onHistory: () => _openHistory(
                studentId: filteredSlots[itemIndex].studentId,
                studentName: filteredSlots[itemIndex].studentName,
              ),
            );
          }

          if (filteredHistory.isEmpty) {
            return const Card(
              child: Padding(
                padding: EdgeInsets.all(24),
                child: Column(
                  children: [
                    Icon(
                      Icons.star_border_rounded,
                      size: 40,
                      color: AppTheme.mutedText,
                    ),
                    SizedBox(height: 10),
                    Text(
                      'No evaluations recorded yet',
                      style: TextStyle(
                        fontWeight: FontWeight.w700,
                        fontSize: 16,
                      ),
                    ),
                    SizedBox(height: 4),
                    Text(
                      'Completed student ratings will appear here automatically.',
                      textAlign: TextAlign.center,
                    ),
                  ],
                ),
              ),
            );
          }

          final rating = filteredHistory[itemIndex];
          final groupRow = _rows('groups')
              .where((g) => g['id']?.toString() == rating.groupId)
              .firstOrNull;
          final groupName = rating.groupName?.trim().isNotEmpty == true
              ? rating.groupName!
              : (groupRow?['name']?.toString() ?? 'Group');
          final studentName = widget.resolveName(rating.studentId);
          return _RatingHistoryCard(
            rating: rating,
            studentName: studentName,
            groupName: groupName,
            activityLabel: MorningActivityCatalog.labelFor(
              rating.activity,
              fallback: rating.activity,
            ),
            formattedDate: widget.formatDate(rating.assignmentDate),
            canEdit: rating.evaluatorId == widget.userId,
            onEdit: () async {
              await Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => StudentPerformanceEvaluationScreen(
                    role: widget.role,
                    userId: widget.userId,
                    studentId: rating.studentId,
                    studentName: studentName,
                    groupId: rating.groupId,
                    groupName: groupName,
                    assignmentId: rating.assignmentId,
                    activityKey: rating.activity,
                    activityLabel: MorningActivityCatalog.labelFor(
                      rating.activity,
                      fallback: rating.activity,
                    ),
                    assignmentDate: rating.assignmentDate,
                    existingRating: rating,
                    otherEvaluations: const [],
                    readOnly: rating.evaluatorId != widget.userId,
                    onSubmit: widget.onSaveRating,
                    onOpenHistory: () => _openHistory(
                      studentId: rating.studentId,
                      studentName: studentName,
                    ),
                  ),
                ),
              );
            },
            onViewInternHistory: () => _openHistory(
              studentId: rating.studentId,
              studentName: studentName,
            ),
          );
        },
      ),
    );
  }

  Widget _buildDateSelectorCard({
    required String dateKey,
    required List<String> availableDates,
    required int groupCount,
    required int totalInterns,
    required int completedCount,
  }) {
    final pendingCount = (totalInterns - completedCount).clamp(0, totalInterns);
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.calendar_month_rounded,
                    color: Color(0xFF1D4ED8),
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Session Date',
                        style: TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w600,
                          color: AppTheme.mutedText,
                        ),
                      ),
                      Text(
                        DateFormat('EEEE, d MMM y').format(widget.selectedDate),
                        style: const TextStyle(
                          fontSize: 15,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF192653),
                        ),
                      ),
                    ],
                  ),
                ),
                OutlinedButton.icon(
                  onPressed: _pickDate,
                  icon: const Icon(Icons.edit_calendar_outlined, size: 18),
                  label: const Text('Select Date'),
                ),
              ],
            ),
            if (availableDates.isNotEmpty) ...[
              const SizedBox(height: 10),
              SizedBox(
                height: 36,
                child: ListView.separated(
                  scrollDirection: Axis.horizontal,
                  itemCount: availableDates.length,
                  separatorBuilder: (_, _) => const SizedBox(width: 6),
                  itemBuilder: (context, index) {
                    final key = availableDates[index];
                    final parsed = _parseDateKey(key);
                    final label = parsed == null
                        ? key
                        : DateFormat('d MMM y').format(parsed);
                    return ChoiceChip(
                      label: Text(label),
                      selected: key == dateKey,
                      onSelected: (_) {
                        if (parsed != null) widget.onDateChanged(parsed);
                      },
                    );
                  },
                ),
              ),
            ],
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                AdvisorBadgeChip(
                  label: '$groupCount ${groupCount == 1 ? 'group' : 'groups'}',
                  icon: Icons.groups_outlined,
                ),
                AdvisorBadgeChip(
                  label:
                      '$totalInterns ${totalInterns == 1 ? 'intern' : 'interns'}',
                  icon: Icons.people_outline,
                ),
                AdvisorBadgeChip(
                  label: '$completedCount completed · $pendingCount pending',
                  backgroundColor: completedCount == totalInterns && totalInterns > 0
                      ? AppTheme.completedGreenBg
                      : AppTheme.pendingYellowBg,
                  textColor: completedCount == totalInterns && totalInterns > 0
                      ? AppTheme.completedGreenText
                      : AppTheme.pendingYellowText,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildEmptyRateState({
    required bool allSlotsEmpty,
    required List<String> availableDates,
  }) {
    if (!allSlotsEmpty) {
      return const Card(
        child: Padding(
          padding: EdgeInsets.all(24),
          child: Text('No interns match your selected group or search filter.'),
        ),
      );
    }

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(24),
        child: Column(
          children: [
            const Icon(
              Icons.star_outline_rounded,
              size: 42,
              color: Color(0xFF1D4ED8),
            ),
            const SizedBox(height: 10),
            const Text(
              'No scheduled groups for this date',
              textAlign: TextAlign.center,
              style: TextStyle(
                fontWeight: FontWeight.w800,
                fontSize: 16,
                color: Color(0xFF192653),
              ),
            ),
            const SizedBox(height: 6),
            Text(
              availableDates.isNotEmpty
                  ? 'Select a scheduled session date above or tap a quick date below to rate interns.'
                  : 'Once groups are scheduled for a Morning Session, assigned interns will appear here automatically.',
              textAlign: TextAlign.center,
              style: const TextStyle(color: AppTheme.mutedText),
            ),
            if (availableDates.isNotEmpty) ...[
              const SizedBox(height: 14),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                alignment: WrapAlignment.center,
                children: [
                  for (final key in availableDates.take(3))
                    ActionChip(
                      avatar: const Icon(Icons.event_available_outlined, size: 16),
                      label: Text(widget.formatDate(key)),
                      onPressed: () {
                        final parsed = _parseDateKey(key);
                        if (parsed != null) widget.onDateChanged(parsed);
                      },
                    ),
                ],
              ),
            ],
          ],
        ),
      ),
    );
  }
}

class _InternRatingCard extends StatelessWidget {
  const _InternRatingCard({
    required this.slot,
    required this.isAdmin,
    required this.formattedDate,
    required this.onRate,
    required this.onHistory,
  });

  final RateableInternSlot slot;
  final bool isAdmin;
  final String formattedDate;
  final VoidCallback onRate;
  final VoidCallback onHistory;

  @override
  Widget build(BuildContext context) {
    final shared = slot.ownRating ?? slot.otherRoleRatings.firstOrNull;
    final completed = shared != null;
    final canEdit = slot.ownRating != null;
    final evaluatorRoleLabel = shared?.evaluatorRole == 'admin'
        ? 'Admin'
        : 'Advisor';
    final evaluatorName = shared?.evaluatorName?.trim();
    final evaluatedByText = shared == null
        ? null
        : (evaluatorName != null && evaluatorName.isNotEmpty
              ? 'Evaluated by $evaluatorRoleLabel · $evaluatorName'
              : 'Evaluated by $evaluatorRoleLabel');

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: onRate,
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StoredAvatar(
                    photoPath: slot.studentPhotoUrl,
                    backgroundColor: const Color(0xFFEFF6FF),
                    child: const Icon(
                      Icons.person_outline,
                      color: Color(0xFF192653),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          slot.studentName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w800,
                            color: Color(0xFF192653),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          isAdmin
                              ? '${slot.groupName} · Advisor: ${slot.advisorName}'
                              : slot.groupName,
                          style: const TextStyle(
                            fontSize: 12.5,
                            color: AppTheme.mutedText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  AdvisorBadgeChip(
                    label: completed ? 'Completed' : 'Pending',
                    backgroundColor: completed
                        ? AppTheme.completedGreenBg
                        : AppTheme.pendingYellowBg,
                    textColor: completed
                        ? AppTheme.completedGreenText
                        : AppTheme.pendingYellowText,
                  ),
                ],
              ),
              const SizedBox(height: 10),
              Wrap(
                spacing: 6,
                runSpacing: 6,
                children: [
                  AdvisorBadgeChip(
                    label: slot.activityLabel,
                    icon: Icons.mic_none_rounded,
                    backgroundColor: const Color(0xFFEFF6FF),
                    textColor: const Color(0xFF1D4ED8),
                  ),
                  AdvisorBadgeChip(
                    label: formattedDate,
                    icon: Icons.calendar_today_outlined,
                  ),
                  if (slot.isReplacement)
                    AdvisorBadgeChip(
                      label: slot.replacementForName != null
                          ? 'Replacement for ${slot.replacementForName}'
                          : 'Replacement',
                      backgroundColor: AppTheme.cardLightBlue,
                      textColor: const Color(0xFF192653),
                    ),
                  if (slot.isAbsent)
                    const AdvisorBadgeChip(
                      label: 'On Leave',
                      backgroundColor: AppTheme.errorBg,
                      textColor: AppTheme.errorRed,
                    ),
                  if (shared != null && evaluatedByText != null)
                    AdvisorBadgeChip(
                      label: evaluatedByText,
                      icon: Icons.verified_user_outlined,
                      backgroundColor: shared.evaluatorRole == 'admin'
                          ? const Color(0xFFE0E7FF)
                          : AppTheme.completedGreenBg,
                      textColor: shared.evaluatorRole == 'admin'
                          ? const Color(0xFF192653)
                          : AppTheme.completedGreenText,
                    ),
                ],
              ),
              const SizedBox(height: 12),
              const Divider(height: 1),
              const SizedBox(height: 10),
              Row(
                children: [
                  Expanded(
                    child: completed
                        ? Row(
                            children: [
                              FiveStarRatingDisplay(
                                starRating: shared.starRating,
                                size: 18,
                              ),
                              const SizedBox(width: 8),
                              Flexible(
                                child: Text(
                                  '${StudentPerformanceRating.formatNumeric(shared.overallScore)}/10 (${StudentPerformanceRating.formatNumeric(shared.starRating)}/5)',
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: Color(0xFF192653),
                                  ),
                                ),
                              ),
                            ],
                          )
                        : const Text(
                            'Tap to evaluate 4 performance criteria',
                            style: TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.mutedText,
                            ),
                          ),
                  ),
                  IconButton(
                    tooltip: 'Rating History',
                    onPressed: onHistory,
                    icon: const Icon(Icons.history_rounded),
                    color: const Color(0xFF192653),
                  ),
                  const SizedBox(width: 4),
                  FilledButton.icon(
                    onPressed: onRate,
                    style: FilledButton.styleFrom(
                      backgroundColor: completed
                          ? const Color(0xFF1D4ED8)
                          : const Color(0xFF192653),
                    ),
                    icon: Icon(
                      completed
                          ? (canEdit
                                ? Icons.edit_outlined
                                : Icons.visibility_outlined)
                          : Icons.star_rate_rounded,
                      size: 18,
                    ),
                    label: Text(
                      completed
                          ? (canEdit ? 'Edit Rating' : 'View Rating')
                          : 'Rate',
                    ),
                  ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Dedicated screen to score all 4 criteria, preview automatic overall score +
/// 5-star rating, enter remarks, and submit/edit the evaluation.
class StudentPerformanceEvaluationScreen extends StatefulWidget {
  const StudentPerformanceEvaluationScreen({
    super.key,
    required this.role,
    required this.userId,
    required this.studentId,
    required this.studentName,
    required this.groupId,
    required this.groupName,
    required this.assignmentId,
    required this.activityKey,
    required this.activityLabel,
    required this.assignmentDate,
    required this.onSubmit,
    this.existingRating,
    this.otherEvaluations = const [],
    this.readOnly = false,
    this.onOpenHistory,
  });

  final UserRole role;
  final String userId;
  final String studentId;
  final String studentName;
  final String groupId;
  final String groupName;
  final String? assignmentId;
  final String activityKey;
  final String activityLabel;
  final String assignmentDate;
  final StudentPerformanceRating? existingRating;
  final List<StudentPerformanceRating> otherEvaluations;
  final bool readOnly;
  final SavePerformanceRatingCallback onSubmit;
  final VoidCallback? onOpenHistory;

  @override
  State<StudentPerformanceEvaluationScreen> createState() =>
      _StudentPerformanceEvaluationScreenState();
}

class _StudentPerformanceEvaluationScreenState
    extends State<StudentPerformanceEvaluationScreen> {
  final Map<String, int?> _scores = {
    'body_language': null,
    'performance': null,
    'confidence': null,
    'voice_modulation': null,
  };
  late final TextEditingController _feedbackController;
  bool _saving = false;
  bool _showValidation = false;

  bool get _isEditing => widget.existingRating != null && !widget.readOnly;
  bool get _isReadOnly => widget.readOnly;

  @override
  void initState() {
    super.initState();
    final existing = widget.existingRating;
    if (existing != null) {
      _scores['body_language'] = existing.bodyLanguageScore;
      _scores['performance'] = existing.performanceScore;
      _scores['confidence'] = existing.confidenceScore;
      _scores['voice_modulation'] = existing.voiceModulationScore;
    }
    _feedbackController = TextEditingController(text: existing?.feedback ?? '');
  }

  @override
  void dispose() {
    _feedbackController.dispose();
    super.dispose();
  }

  bool get _allScored => _scores.values.every((score) => score != null);

  double? get _overallScore {
    if (!_allScored) return null;
    return StudentPerformanceRating.computeOverallScore(
      bodyLanguage: _scores['body_language']!,
      performance: _scores['performance']!,
      confidence: _scores['confidence']!,
      voiceModulation: _scores['voice_modulation']!,
    );
  }

  double? get _starRating {
    final overall = _overallScore;
    if (overall == null) return null;
    return StudentPerformanceRating.computeStarRating(overall);
  }

  Future<void> _submit() async {
    if (_saving) return;
    if (!_allScored) {
      setState(() => _showValidation = true);
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('Please select a score (0–10) for all four criteria.'),
        ),
      );
      return;
    }

    setState(() => _saving = true);
    try {
      final ok = await widget.onSubmit(
        ratingId: widget.existingRating?.id,
        studentId: widget.studentId,
        groupId: widget.groupId,
        assignmentId: widget.assignmentId,
        activity: widget.activityKey,
        assignmentDate: widget.assignmentDate,
        bodyLanguageScore: _scores['body_language']!,
        performanceScore: _scores['performance']!,
        confidenceScore: _scores['confidence']!,
        voiceModulationScore: _scores['voice_modulation']!,
        feedback: _feedbackController.text,
      );
      if (!mounted) return;
      if (ok) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(
            content: Text(
              _isEditing
                  ? 'Performance rating updated for ${widget.studentName}.'
                  : 'Performance rating submitted for ${widget.studentName}.',
            ),
          ),
        );
        Navigator.of(context).pop();
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final overall = _overallScore;
    final stars = _starRating;
    final parsedDate = DateTime.tryParse(widget.assignmentDate);
    final formattedDate = parsedDate == null
        ? widget.assignmentDate
        : DateFormat('d MMM y').format(parsedDate);

    return Scaffold(
      backgroundColor: const Color(0xFFEFF6FF),
      appBar: AppBar(
        title: Text(
          _isReadOnly
              ? 'Submitted Evaluation'
              : (_isEditing ? 'Edit Evaluation' : 'Evaluate Student'),
        ),
        actions: [
          if (widget.onOpenHistory != null)
            IconButton(
              tooltip: 'Rating History',
              icon: const Icon(Icons.history_rounded),
              onPressed: _saving ? null : widget.onOpenHistory,
            ),
        ],
      ),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  _buildHeaderCard(formattedDate),
                  if (_isReadOnly && widget.existingRating != null) ...[
                    const SizedBox(height: 10),
                    _buildSharedLockBanner(widget.existingRating!),
                  ],
                  if (widget.otherEvaluations.isNotEmpty) ...[
                    const SizedBox(height: 10),
                    _buildOtherRoleCard(),
                  ],
                  const SizedBox(height: 12),
                  for (final criterion in RatingCriterionInfo.criteria) ...[
                    _buildCriterionCard(criterion),
                    const SizedBox(height: 10),
                  ],
                  const SizedBox(height: 4),
                  _buildSummaryCard(overall, stars),
                  const SizedBox(height: 12),
                  _buildFeedbackCard(),
                  if (!_isReadOnly) ...[
                    const SizedBox(height: 18),
                    SizedBox(
                      height: 52,
                      child: FilledButton.icon(
                        onPressed: _saving ? null : _submit,
                        style: FilledButton.styleFrom(
                          backgroundColor: const Color(0xFF192653),
                          shape: RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                          ),
                        ),
                        icon: _saving
                            ? const SizedBox(
                                width: 18,
                                height: 18,
                                child: CircularProgressIndicator(
                                  strokeWidth: 2.2,
                                  color: Colors.white,
                                ),
                              )
                            : const Icon(Icons.check_circle_outline_rounded),
                        label: Text(
                          _saving
                              ? 'Saving Evaluation...'
                              : (_isEditing
                                    ? 'Update Rating'
                                    : 'Submit Rating'),
                        ),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }

  Widget _buildHeaderCard(String formattedDate) {
    return Card(
      color: const Color(0xFF192653),
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(18)),
      child: Padding(
        padding: const EdgeInsets.all(18),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Text(
                    widget.studentName,
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 20,
                      fontWeight: FontWeight.w800,
                    ),
                  ),
                ),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 4,
                  ),
                  decoration: BoxDecoration(
                    color: _isEditing
                        ? const Color(0xFF1D4ED8)
                        : Colors.white.withValues(alpha: 0.16),
                    borderRadius: BorderRadius.circular(999),
                  ),
                  child: Text(
                    _isReadOnly
                        ? 'Already Evaluated'
                        : (_isEditing ? 'Editing Your Rating' : 'New Rating'),
                    style: const TextStyle(
                      color: Colors.white,
                      fontSize: 12,
                      fontWeight: FontWeight.w700,
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 8,
              runSpacing: 6,
              children: [
                _HeaderPill(
                  icon: Icons.groups_outlined,
                  label: widget.groupName,
                ),
                _HeaderPill(
                  icon: Icons.mic_none_rounded,
                  label: widget.activityLabel,
                ),
                _HeaderPill(
                  icon: Icons.calendar_today_outlined,
                  label: formattedDate,
                ),
              ],
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildSharedLockBanner(StudentPerformanceRating existing) {
    final roleLabel = existing.evaluatorRole == 'admin' ? 'Admin' : 'Advisor';
    final name = existing.evaluatorName?.trim();
    final who = name != null && name.isNotEmpty ? '$name ($roleLabel)' : roleLabel;
    return Card(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(14),
        side: const BorderSide(color: Color(0xFF1D4ED8), width: 1),
      ),
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Row(
          children: [
            const Icon(Icons.verified_user_outlined, color: Color(0xFF1D4ED8)),
            const SizedBox(width: 10),
            Expanded(
              child: Text(
                'Evaluated by $who. Only one shared evaluation is recorded per session assignment.',
                style: const TextStyle(
                  fontSize: 13,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF192653),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _buildOtherRoleCard() {
    return Card(
      color: Colors.white,
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Other Evaluator Scores (Read-Only)',
              style: TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w800,
                color: Color(0xFF192653),
              ),
            ),
            const SizedBox(height: 8),
            for (final r in widget.otherEvaluations)
              Row(
                children: [
                  AdvisorBadgeChip(
                    label: r.evaluatorRole == 'admin' ? 'Admin' : 'Advisor',
                    backgroundColor: const Color(0xFFEFF6FF),
                    textColor: const Color(0xFF1D4ED8),
                  ),
                  const SizedBox(width: 8),
                  Expanded(
                    child: Text(
                      '${r.evaluatorName ?? 'Evaluator'} · ${StudentPerformanceRating.formatNumeric(r.overallScore)}/10',
                      style: const TextStyle(fontWeight: FontWeight.w600),
                    ),
                  ),
                  FiveStarRatingDisplay(starRating: r.starRating, size: 16),
                ],
              ),
          ],
        ),
      ),
    );
  }

  Widget _buildCriterionCard(RatingCriterionInfo criterion) {
    final selected = _scores[criterion.key];
    final missing = _showValidation && selected == null;

    return Card(
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: missing ? AppTheme.errorRed : AppTheme.outline,
          width: missing ? 1.6 : 1,
        ),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 38,
                  height: 38,
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(
                    criterion.icon,
                    color: const Color(0xFF1D4ED8),
                    size: 20,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        criterion.title,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF192653),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        criterion.description,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
                const SizedBox(width: 8),
                Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: selected != null
                        ? const Color(0xFF192653)
                        : (missing ? AppTheme.errorBg : const Color(0xFFEFF6FF)),
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Text(
                    selected != null ? '$selected/10' : 'Select',
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w800,
                      color: selected != null
                          ? Colors.white
                          : (missing
                                ? AppTheme.errorRed
                                : const Color(0xFF1D4ED8)),
                    ),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 12),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: List.generate(11, (score) {
                final isSelected = selected == score;
                return ChoiceChip(
                  key: ValueKey('score_${criterion.key}_$score'),
                  label: Text('$score'),
                  selected: isSelected,
                  selectedColor: const Color(0xFF1D4ED8),
                  labelStyle: TextStyle(
                    fontWeight: FontWeight.w700,
                    color: isSelected ? Colors.white : const Color(0xFF192653),
                  ),
                  onSelected: (_saving || _isReadOnly)
                      ? null
                      : (_) {
                          setState(() {
                            _scores[criterion.key] = score;
                          });
                        },
                );
              }),
            ),
            if (missing) ...[
              const SizedBox(height: 8),
              const Text(
                'Please select a score from 0 to 10.',
                style: TextStyle(
                  color: AppTheme.errorRed,
                  fontSize: 12,
                  fontWeight: FontWeight.w600,
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildSummaryCard(double? overall, double? stars) {
    final ready = overall != null && stars != null;
    return Card(
      color: Colors.white,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: const BorderSide(color: Color(0xFF1D4ED8), width: 1.4),
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          children: [
            const Text(
              'Automatic Overall Score & Rating',
              style: TextStyle(
                fontSize: 14,
                fontWeight: FontWeight.w700,
                color: AppTheme.mutedText,
              ),
            ),
            const SizedBox(height: 8),
            if (!ready)
              const Text(
                'Complete all 4 criteria above to calculate',
                style: TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w600,
                  color: Color(0xFF192653),
                ),
              )
            else ...[
              Text(
                '${StudentPerformanceRating.formatNumeric(overall)}/10',
                key: const ValueKey('overall_score_value'),
                style: const TextStyle(
                  fontSize: 28,
                  fontWeight: FontWeight.w900,
                  color: Color(0xFF192653),
                ),
              ),
              const SizedBox(height: 6),
              FiveStarRatingDisplay(starRating: stars, size: 28),
              const SizedBox(height: 4),
              Text(
                '${StudentPerformanceRating.formatNumeric(stars)}/5 Stars',
                style: const TextStyle(
                  fontSize: 14,
                  fontWeight: FontWeight.w700,
                  color: Color(0xFF1D4ED8),
                ),
              ),
            ],
          ],
        ),
      ),
    );
  }

  Widget _buildFeedbackCard() {
    return Card(
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            const Text(
              'Feedback & Remarks (Optional)',
              style: TextStyle(
                fontSize: 15,
                fontWeight: FontWeight.w800,
                color: Color(0xFF192653),
              ),
            ),
            const SizedBox(height: 8),
            TextField(
              controller: _feedbackController,
              enabled: !_saving && !_isReadOnly,
              readOnly: _isReadOnly,
              minLines: 3,
              maxLines: 5,
              maxLength: 2000,
              decoration: InputDecoration(
                hintText: _isReadOnly
                    ? 'No written remarks added.'
                    : 'e.g. Good confidence. Keep improving eye contact and voice modulation.',
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _HeaderPill extends StatelessWidget {
  const _HeaderPill({required this.icon, required this.label});

  final IconData icon;
  final String label;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
      decoration: BoxDecoration(
        color: Colors.white.withValues(alpha: 0.14),
        borderRadius: BorderRadius.circular(999),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(icon, size: 14, color: Colors.white),
          const SizedBox(width: 5),
          Text(
            label,
            style: const TextStyle(
              color: Colors.white,
              fontSize: 12.5,
              fontWeight: FontWeight.w600,
            ),
          ),
        ],
      ),
    );
  }
}

/// Dedicated Rating History screen for a single intern.
class StudentRatingHistoryScreen extends StatefulWidget {
  const StudentRatingHistoryScreen({
    super.key,
    required this.studentId,
    required this.studentName,
    required this.role,
    required this.userId,
    required this.fetchHistory,
    required this.cachedRatings,
    required this.groupNameById,
    required this.onEditRating,
  });

  final String studentId;
  final String studentName;
  final UserRole role;
  final String userId;
  final Future<List<MorningRow>> Function() fetchHistory;
  final List<StudentPerformanceRating> cachedRatings;
  final String Function(String groupId) groupNameById;
  final Future<void> Function(
    StudentPerformanceRating rating,
    String groupName,
  )
  onEditRating;

  @override
  State<StudentRatingHistoryScreen> createState() =>
      _StudentRatingHistoryScreenState();
}

class _StudentRatingHistoryScreenState
    extends State<StudentRatingHistoryScreen> {
  late Future<List<StudentPerformanceRating>> _future;

  @override
  void initState() {
    super.initState();
    _future = _load();
  }

  Future<List<StudentPerformanceRating>> _load() async {
    try {
      final rows = await widget.fetchHistory();
      if (rows.isNotEmpty) {
        return rows.map(StudentPerformanceRating.fromRow).toList();
      }
      return widget.cachedRatings;
    } catch (_) {
      return widget.cachedRatings;
    }
  }

  Future<void> _refresh() async {
    setState(() {
      _future = _load();
    });
    await _future;
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      backgroundColor: const Color(0xFFEFF6FF),
      appBar: AppBar(title: Text('${widget.studentName} · Rating History')),
      body: FutureBuilder<List<StudentPerformanceRating>>(
        future: _future,
        builder: (context, snapshot) {
          if (snapshot.connectionState == ConnectionState.waiting &&
              !snapshot.hasData) {
            return const Center(child: CircularProgressIndicator());
          }
          final ratings = snapshot.data ?? widget.cachedRatings;
          final avgOverall = ratings.isEmpty
              ? 0.0
              : ratings.map((e) => e.overallScore).reduce((a, b) => a + b) /
                    ratings.length;
          final avgStars = StudentPerformanceRating.computeStarRating(
            avgOverall,
          );

          return RefreshIndicator(
            onRefresh: _refresh,
            child: ListView.builder(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
              itemCount: ratings.isEmpty ? 2 : ratings.length + 1,
              itemBuilder: (context, index) {
                if (index == 0) {
                  return Card(
                    color: const Color(0xFF192653),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Row(
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  widget.studentName,
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 18,
                                    fontWeight: FontWeight.w800,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  '${ratings.length} ${ratings.length == 1 ? 'evaluation' : 'evaluations'} recorded',
                                  style: TextStyle(
                                    color: Colors.white.withValues(alpha: 0.8),
                                    fontSize: 13,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          if (ratings.isNotEmpty)
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${StudentPerformanceRating.formatNumeric(avgOverall)}/10',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 20,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                FiveStarRatingDisplay(
                                  starRating: avgStars,
                                  size: 16,
                                ),
                              ],
                            ),
                        ],
                      ),
                    ),
                  );
                }

                if (ratings.isEmpty) {
                  return const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Text(
                        'No performance evaluations recorded for this intern yet.',
                        textAlign: TextAlign.center,
                      ),
                    ),
                  );
                }

                final rating = ratings[index - 1];
                final groupName = rating.groupName?.trim().isNotEmpty == true
                    ? rating.groupName!
                    : widget.groupNameById(rating.groupId);
                final parsed = DateTime.tryParse(rating.assignmentDate);
                final formattedDate = parsed == null
                    ? rating.assignmentDate
                    : DateFormat('d MMM y').format(parsed);

                return _RatingHistoryCard(
                  rating: rating,
                  studentName: widget.studentName,
                  groupName: groupName,
                  activityLabel: MorningActivityCatalog.labelFor(
                    rating.activity,
                    fallback: rating.activity,
                  ),
                  formattedDate: formattedDate,
                  canEdit: rating.evaluatorId == widget.userId,
                  onEdit: () async {
                    await widget.onEditRating(rating, groupName);
                    if (mounted) await _refresh();
                  },
                );
              },
            ),
          );
        },
      ),
    );
  }
}

class _RatingHistoryCard extends StatelessWidget {
  const _RatingHistoryCard({
    required this.rating,
    required this.studentName,
    required this.groupName,
    required this.activityLabel,
    required this.formattedDate,
    required this.canEdit,
    this.onEdit,
    this.onViewInternHistory,
  });

  final StudentPerformanceRating rating;
  final String studentName;
  final String groupName;
  final String activityLabel;
  final String formattedDate;
  final bool canEdit;
  final VoidCallback? onEdit;
  final VoidCallback? onViewInternHistory;

  @override
  Widget build(BuildContext context) {
    final isAdminEval = rating.evaluatorRole == 'admin';
    final evaluatorLabel = isAdminEval ? 'Admin Evaluation' : 'Advisor Evaluation';
    final evaluatorDisplay = rating.evaluatorName?.trim().isNotEmpty == true
        ? '${rating.evaluatorName!} ($evaluatorLabel)'
        : evaluatorLabel;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Text(
                        studentName,
                        style: const TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w800,
                          color: Color(0xFF192653),
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        '$groupName · $activityLabel · $formattedDate',
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.mutedText,
                          fontWeight: FontWeight.w600,
                        ),
                      ),
                    ],
                  ),
                ),
                AdvisorBadgeChip(
                  label: isAdminEval ? 'Admin' : 'Advisor',
                  backgroundColor: isAdminEval
                      ? const Color(0xFFE0E7FF)
                      : AppTheme.completedGreenBg,
                  textColor: isAdminEval
                      ? const Color(0xFF192653)
                      : AppTheme.completedGreenText,
                ),
              ],
            ),
            const SizedBox(height: 10),
            Row(
              children: [
                FiveStarRatingDisplay(starRating: rating.starRating, size: 18),
                const SizedBox(width: 8),
                Text(
                  '${StudentPerformanceRating.formatNumeric(rating.overallScore)}/10 (${StudentPerformanceRating.formatNumeric(rating.starRating)}/5)',
                  style: const TextStyle(
                    fontWeight: FontWeight.w800,
                    color: Color(0xFF192653),
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Wrap(
              spacing: 6,
              runSpacing: 6,
              children: [
                AdvisorBadgeChip(
                  label: 'Body Language: ${rating.bodyLanguageScore}/10',
                ),
                AdvisorBadgeChip(
                  label: 'Performance: ${rating.performanceScore}/10',
                ),
                AdvisorBadgeChip(
                  label: 'Confidence: ${rating.confidenceScore}/10',
                ),
                AdvisorBadgeChip(
                  label: 'Voice Modulation: ${rating.voiceModulationScore}/10',
                ),
              ],
            ),
            if ((rating.feedback ?? '').trim().isNotEmpty) ...[
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.all(10),
                decoration: BoxDecoration(
                  color: const Color(0xFFEFF6FF),
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Text(
                  rating.feedback!,
                  style: const TextStyle(
                    fontSize: 13,
                    color: Color(0xFF192653),
                  ),
                ),
              ),
            ],
            const SizedBox(height: 10),
            Row(
              children: [
                const Icon(
                  Icons.verified_user_outlined,
                  size: 14,
                  color: AppTheme.mutedText,
                ),
                const SizedBox(width: 6),
                Expanded(
                  child: Text(
                    evaluatorDisplay,
                    style: const TextStyle(
                      fontSize: 12,
                      color: AppTheme.mutedText,
                      fontWeight: FontWeight.w600,
                    ),
                  ),
                ),
                if (onViewInternHistory != null)
                  TextButton(
                    onPressed: onViewInternHistory,
                    child: const Text('All History'),
                  ),
                if (canEdit && onEdit != null)
                  TextButton.icon(
                    onPressed: onEdit,
                    icon: const Icon(Icons.edit_outlined, size: 16),
                    label: const Text('Edit'),
                  ),
              ],
            ),
          ],
        ),
      ),
    );
  }
}

/// Read-only performance card displayed on the Intern/User Home Dashboard
/// and inside the User Rating History list. Never exposes edit/delete actions.
class UserPerformanceCard extends StatelessWidget {
  const UserPerformanceCard({
    super.key,
    required this.rating,
    required this.studentName,
    this.studentPhotoUrl,
    required this.groupName,
    required this.activityLabel,
    required this.formattedDate,
    this.isLatest = false,
    this.onTap,
    this.onOpenHistory,
  });

  final StudentPerformanceRating rating;
  final String studentName;
  final String? studentPhotoUrl;
  final String groupName;
  final String activityLabel;
  final String formattedDate;
  final bool isLatest;
  final VoidCallback? onTap;
  final VoidCallback? onOpenHistory;

  @override
  Widget build(BuildContext context) {
    final isAdminEval = rating.evaluatorRole == 'admin';
    final evaluatorRoleLabel = isAdminEval ? 'Admin' : 'Advisor';
    final evaluatorText = rating.evaluatorName?.trim().isNotEmpty == true
        ? 'Evaluated by ${rating.evaluatorName!} ($evaluatorRoleLabel)'
        : 'Evaluated by $evaluatorRoleLabel';

    return Card(
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(18),
        side: BorderSide(
          color: isLatest ? const Color(0xFF1D4ED8) : AppTheme.outline,
          width: isLatest ? 1.4 : 1,
        ),
      ),
      child: InkWell(
        onTap: onTap,
        child: Padding(
          padding: const EdgeInsets.all(16),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  StoredAvatar(
                    radius: 24,
                    photoPath: studentPhotoUrl,
                    backgroundColor: const Color(0xFFEFF6FF),
                    child: const Icon(
                      Icons.person_outline,
                      color: Color(0xFF192653),
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                studentName,
                                style: const TextStyle(
                                  fontSize: 16,
                                  fontWeight: FontWeight.w800,
                                  color: Color(0xFF192653),
                                ),
                              ),
                            ),
                            if (isLatest)
                              const AdvisorBadgeChip(
                                label: 'Latest',
                                backgroundColor: Color(0xFF192653),
                                textColor: Colors.white,
                              ),
                          ],
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '$groupName · $activityLabel',
                          style: const TextStyle(
                            fontSize: 13,
                            fontWeight: FontWeight.w700,
                            color: Color(0xFF1D4ED8),
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          formattedDate,
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.mutedText,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 12),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: const Color(0xFF192653),
                  borderRadius: BorderRadius.circular(14),
                ),
                child: Row(
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          'Overall Score',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.78),
                            fontSize: 11.5,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${StudentPerformanceRating.formatNumeric(rating.overallScore)}/10',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 22,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                      ],
                    ),
                    const Spacer(),
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        FiveStarRatingDisplay(
                          starRating: rating.starRating,
                          size: 20,
                        ),
                        const SizedBox(height: 4),
                        Text(
                          '${StudentPerformanceRating.formatNumeric(rating.starRating)}/5 Stars',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.9),
                            fontSize: 12,
                            fontWeight: FontWeight.w700,
                          ),
                        ),
                      ],
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              LayoutBuilder(
                builder: (context, constraints) {
                  final items = [
                    ('Body Language', rating.bodyLanguageScore),
                    ('Performance', rating.performanceScore),
                    ('Confidence', rating.confidenceScore),
                    ('Voice Modulation', rating.voiceModulationScore),
                  ];
                  final twoCols = constraints.maxWidth >= 280;
                  final tileWidth = twoCols
                      ? (constraints.maxWidth - 8) / 2
                      : constraints.maxWidth;
                  return Wrap(
                    spacing: 8,
                    runSpacing: 8,
                    children: [
                      for (final item in items)
                        SizedBox(
                          width: tileWidth,
                          child: Container(
                            padding: const EdgeInsets.symmetric(
                              horizontal: 10,
                              vertical: 8,
                            ),
                            decoration: BoxDecoration(
                              color: const Color(0xFFEFF6FF),
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Row(
                              children: [
                                Expanded(
                                  child: Text(
                                    item.$1,
                                    overflow: TextOverflow.ellipsis,
                                    style: const TextStyle(
                                      fontSize: 12,
                                      fontWeight: FontWeight.w600,
                                      color: Color(0xFF192653),
                                    ),
                                  ),
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  '${item.$2}/10',
                                  style: const TextStyle(
                                    fontSize: 12.5,
                                    fontWeight: FontWeight.w800,
                                    color: Color(0xFF1D4ED8),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        ),
                    ],
                  );
                },
              ),
              if ((rating.feedback ?? '').trim().isNotEmpty) ...[
                const SizedBox(height: 10),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.all(10),
                  decoration: BoxDecoration(
                    color: const Color(0xFFEFF6FF),
                    borderRadius: BorderRadius.circular(10),
                    border: Border.all(color: AppTheme.outline),
                  ),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        'Evaluator Feedback',
                        style: TextStyle(
                          fontSize: 11,
                          fontWeight: FontWeight.w700,
                          color: Color(0xFF1D4ED8),
                        ),
                      ),
                      const SizedBox(height: 3),
                      Text(
                        rating.feedback!,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Color(0xFF192653),
                        ),
                      ),
                    ],
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Row(
                children: [
                  const Icon(
                    Icons.verified_user_outlined,
                    size: 14,
                    color: AppTheme.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      evaluatorText,
                      style: const TextStyle(
                        fontSize: 12,
                        color: AppTheme.mutedText,
                        fontWeight: FontWeight.w600,
                      ),
                    ),
                  ),
                  if (onOpenHistory != null)
                    TextButton(
                      onPressed: onOpenHistory,
                      child: const Text('History'),
                    ),
                  if (onTap != null)
                    const Icon(
                      Icons.chevron_right_rounded,
                      color: Color(0xFF192653),
                    ),
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

/// Complete read-only performance evaluation detail screen for Normal Users.
class UserPerformanceDetailScreen extends StatelessWidget {
  const UserPerformanceDetailScreen({
    super.key,
    required this.rating,
    required this.studentName,
    this.studentPhotoUrl,
    required this.groupName,
    required this.activityLabel,
    required this.formattedDate,
  });

  final StudentPerformanceRating rating;
  final String studentName;
  final String? studentPhotoUrl;
  final String groupName;
  final String activityLabel;
  final String formattedDate;

  int _scoreFor(String key) {
    switch (key) {
      case 'body_language':
        return rating.bodyLanguageScore;
      case 'performance':
        return rating.performanceScore;
      case 'confidence':
        return rating.confidenceScore;
      case 'voice_modulation':
        return rating.voiceModulationScore;
      default:
        return 0;
    }
  }

  @override
  Widget build(BuildContext context) {
    final isAdminEval = rating.evaluatorRole == 'admin';
    final roleLabel = isAdminEval ? 'Admin' : 'Advisor';
    final evaluatorText = rating.evaluatorName?.trim().isNotEmpty == true
        ? '${rating.evaluatorName!} ($roleLabel)'
        : roleLabel;

    return Scaffold(
      backgroundColor: const Color(0xFFEFF6FF),
      appBar: AppBar(title: const Text('Performance Details')),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Card(
                    color: const Color(0xFF192653),
                    shape: RoundedRectangleBorder(
                      borderRadius: BorderRadius.circular(18),
                    ),
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Row(
                            children: [
                              StoredAvatar(
                                radius: 26,
                                photoPath: studentPhotoUrl,
                                backgroundColor: Colors.white.withValues(
                                  alpha: 0.16,
                                ),
                                child: const Icon(
                                  Icons.person_outline,
                                  color: Colors.white,
                                ),
                              ),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      studentName,
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 19,
                                        fontWeight: FontWeight.w800,
                                      ),
                                    ),
                                    const SizedBox(height: 2),
                                    Text(
                                      'Evaluated by $evaluatorText',
                                      style: TextStyle(
                                        color: Colors.white.withValues(
                                          alpha: 0.82,
                                        ),
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w600,
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            ],
                          ),
                          const SizedBox(height: 12),
                          Wrap(
                            spacing: 8,
                            runSpacing: 6,
                            children: [
                              _HeaderPill(
                                icon: Icons.groups_outlined,
                                label: groupName,
                              ),
                              _HeaderPill(
                                icon: Icons.mic_none_rounded,
                                label: activityLabel,
                              ),
                              _HeaderPill(
                                icon: Icons.calendar_today_outlined,
                                label: formattedDate,
                              ),
                            ],
                          ),
                          const SizedBox(height: 16),
                          Container(
                            padding: const EdgeInsets.all(14),
                            decoration: BoxDecoration(
                              color: Colors.white.withValues(alpha: 0.12),
                              borderRadius: BorderRadius.circular(14),
                            ),
                            child: Row(
                              children: [
                                Text(
                                  '${StudentPerformanceRating.formatNumeric(rating.overallScore)}/10',
                                  style: const TextStyle(
                                    color: Colors.white,
                                    fontSize: 28,
                                    fontWeight: FontWeight.w900,
                                  ),
                                ),
                                const Spacer(),
                                Column(
                                  crossAxisAlignment: CrossAxisAlignment.end,
                                  children: [
                                    FiveStarRatingDisplay(
                                      starRating: rating.starRating,
                                      size: 22,
                                    ),
                                    const SizedBox(height: 3),
                                    Text(
                                      '${StudentPerformanceRating.formatNumeric(rating.starRating)}/5 Stars',
                                      style: const TextStyle(
                                        color: Colors.white,
                                        fontSize: 12.5,
                                        fontWeight: FontWeight.w700,
                                      ),
                                    ),
                                  ],
                                ),
                              ],
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: 12),
                  for (final criterion in RatingCriterionInfo.criteria) ...[
                    Builder(
                      builder: (context) {
                        final score = _scoreFor(criterion.key);
                        return Card(
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Row(
                                  children: [
                                    Container(
                                      width: 36,
                                      height: 36,
                                      decoration: BoxDecoration(
                                        color: const Color(0xFFEFF6FF),
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        criterion.icon,
                                        size: 20,
                                        color: const Color(0xFF1D4ED8),
                                      ),
                                    ),
                                    const SizedBox(width: 10),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            criterion.title,
                                            style: const TextStyle(
                                              fontSize: 15,
                                              fontWeight: FontWeight.w800,
                                              color: Color(0xFF192653),
                                            ),
                                          ),
                                          Text(
                                            criterion.description,
                                            style: const TextStyle(
                                              fontSize: 12,
                                              color: AppTheme.mutedText,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Text(
                                      '$score/10',
                                      style: const TextStyle(
                                        fontSize: 16,
                                        fontWeight: FontWeight.w900,
                                        color: Color(0xFF1D4ED8),
                                      ),
                                    ),
                                  ],
                                ),
                                const SizedBox(height: 10),
                                ClipRRect(
                                  borderRadius: BorderRadius.circular(999),
                                  child: LinearProgressIndicator(
                                    value: (score / 10).clamp(0.0, 1.0),
                                    minHeight: 7,
                                    backgroundColor: const Color(0xFFEFF6FF),
                                    valueColor:
                                        const AlwaysStoppedAnimation<Color>(
                                          Color(0xFF1D4ED8),
                                        ),
                                  ),
                                ),
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                    const SizedBox(height: 8),
                  ],
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(16),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          const Text(
                            'Feedback & Remarks',
                            style: TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.w800,
                              color: Color(0xFF192653),
                            ),
                          ),
                          const SizedBox(height: 6),
                          Text(
                            (rating.feedback ?? '').trim().isNotEmpty
                                ? rating.feedback!
                                : 'No written remarks provided.',
                            style: TextStyle(
                              fontSize: 13.5,
                              color: (rating.feedback ?? '').trim().isNotEmpty
                                  ? const Color(0xFF192653)
                                  : AppTheme.mutedText,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}

/// Read-only chronological Rating History screen for a Normal User.
class UserRatingHistoryScreen extends StatelessWidget {
  const UserRatingHistoryScreen({
    super.key,
    required this.studentName,
    this.studentPhotoUrl,
    required this.ratings,
    required this.groupNameFor,
    required this.formatDate,
    this.onRefresh,
  });

  final String studentName;
  final String? studentPhotoUrl;
  final List<StudentPerformanceRating> ratings;
  final String Function(StudentPerformanceRating rating) groupNameFor;
  final String Function(Object? dateValue) formatDate;
  final Future<void> Function()? onRefresh;

  @override
  Widget build(BuildContext context) {
    final avgOverall = ratings.isEmpty
        ? 0.0
        : ratings.map((r) => r.overallScore).reduce((a, b) => a + b) /
              ratings.length;
    final avgStars = StudentPerformanceRating.computeStarRating(avgOverall);

    final listView = ListView.builder(
      physics: const AlwaysScrollableScrollPhysics(),
      padding: const EdgeInsets.fromLTRB(16, 12, 16, 28),
      itemCount: ratings.isEmpty ? 2 : ratings.length + 1,
      itemBuilder: (context, index) {
        if (index == 0) {
          return Card(
            color: const Color(0xFF192653),
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  StoredAvatar(
                    radius: 24,
                    photoPath: studentPhotoUrl,
                    backgroundColor: Colors.white.withValues(alpha: 0.16),
                    child: const Icon(
                      Icons.person_outline,
                      color: Colors.white,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          studentName,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 18,
                            fontWeight: FontWeight.w800,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Text(
                          '${ratings.length} ${ratings.length == 1 ? 'evaluation' : 'evaluations'} recorded',
                          style: TextStyle(
                            color: Colors.white.withValues(alpha: 0.8),
                            fontSize: 13,
                          ),
                        ),
                      ],
                    ),
                  ),
                  if (ratings.isNotEmpty)
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.end,
                      children: [
                        Text(
                          '${StudentPerformanceRating.formatNumeric(avgOverall)}/10',
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 20,
                            fontWeight: FontWeight.w900,
                          ),
                        ),
                        FiveStarRatingDisplay(starRating: avgStars, size: 16),
                      ],
                    ),
                ],
              ),
            ),
          );
        }

        if (ratings.isEmpty) {
          return const Card(
            child: Padding(
              padding: EdgeInsets.all(24),
              child: Text(
                'No performance evaluations have been recorded for you yet.',
                textAlign: TextAlign.center,
              ),
            ),
          );
        }

        final rating = ratings[index - 1];
        final groupName = groupNameFor(rating);
        final activityLabel = MorningActivityCatalog.labelFor(
          rating.activity,
          fallback: rating.activity,
        );
        final formattedDate = formatDate(rating.assignmentDate);
        return UserPerformanceCard(
          rating: rating,
          studentName: studentName,
          studentPhotoUrl: studentPhotoUrl,
          groupName: groupName,
          activityLabel: activityLabel,
          formattedDate: formattedDate,
          isLatest: index == 1,
          onTap: () => Navigator.of(context).push(
            MaterialPageRoute<void>(
              builder: (_) => UserPerformanceDetailScreen(
                rating: rating,
                studentName: studentName,
                studentPhotoUrl: studentPhotoUrl,
                groupName: groupName,
                activityLabel: activityLabel,
                formattedDate: formattedDate,
              ),
            ),
          ),
        );
      },
    );

    return Scaffold(
      backgroundColor: const Color(0xFFEFF6FF),
      appBar: AppBar(title: const Text('Rating History')),
      body: onRefresh == null
          ? listView
          : RefreshIndicator(onRefresh: onRefresh!, child: listView),
    );
  }
}
