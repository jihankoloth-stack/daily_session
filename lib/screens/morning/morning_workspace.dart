import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/rendering.dart';
import 'package:intl/intl.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/student_rating_model.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/screens/morning/advisor_morning_views.dart';
import 'package:mini_project/screens/morning/evening_session_form_screen.dart';
import 'package:mini_project/screens/morning/student_rating_screen.dart';
import 'package:mini_project/services/morning_push_service.dart';
import 'package:mini_project/services/morning_repository.dart';
import 'package:mini_project/widgets/app_animations.dart';
import 'package:mini_project/widgets/stored_avatar.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

String _categoryLabel(Object? key) =>
    MorningActivityCatalog.labelFor(key?.toString(), fallback: 'Assignment');

class MorningWorkspace extends StatefulWidget {
  const MorningWorkspace({
    super.key,
    required this.role,
    required this.userId,
    this.repository,
  });
  final UserRole role;
  final String userId;
  final MorningRepository? repository;

  @override
  State<MorningWorkspace> createState() => _MorningWorkspaceState();
}

class _MorningWorkspaceState extends State<MorningWorkspace>
    with WidgetsBindingObserver {
  late final _repository = widget.repository ?? MorningRepository();
  final _revision = ValueNotifier(0);
  StreamSubscription<void>? _changes;
  StreamSubscription<PushNotificationTap>? _pushTapSub;
  Timer? _refreshTimer;
  Map<String, List<MorningRow>> _data = {};
  String? _error;
  bool _loading = true;
  bool _saving = false;
  int _tab = 0;
  int _previousTab = 0;
  bool _fabVisible = true;
  bool _fabExtended = true;
  int _generation = 0;
  String _internSearch = '';
  String? _highlightedAssignmentId;
  late DateTime _calendarMonth;
  late DateTime _selectedScheduleDate;
  late DateTime _selectedRatingDate;
  bool get _admin => widget.role == UserRole.admin;
  bool get _advisor => widget.role == UserRole.advisor;
  List<MorningRow> _rows(String key) => _data[key] ?? const [];
  List<MorningRow> _people(String role) =>
      _rows('people').where((row) => row['role'] == role).toList();
  List<MorningRow> get _activeAdvisors =>
      _people('advisor').where((row) => row['status'] == 'active').toList();
  List<MorningRow> get _advisorInterns {
    final seen = <Object?>{};
    final interns = <MorningRow>[];
    for (final row in _people('user')) {
      if (seen.add(row['id'])) {
        interns.add(row);
      }
    }
    interns.sort(
      (a, b) => _name(a['id']).toLowerCase().compareTo(_name(b['id']).toLowerCase()),
    );
    return interns;
  }
  List<MorningRow> _assignedUsersForAdvisor(Object? advisorId) {
    final seen = <Object?>{};
    final users = <MorningRow>[];
    for (final row in _people('user')) {
      if (row['advisor_id'] == advisorId && seen.add(row['id'])) {
        users.add(row);
      }
    }
    return users;
  }

  List<MorningRow> _where(String table, String column, Object? value) =>
      _rows(table).where((row) => row[column] == value).toList();
  MorningRow? _byId(String table, Object? id) =>
      _where(table, 'id', id).firstOrNull;
  String _name(Object? id) {
    final person = _byId('people', id);
    final name = person?['full_name'] as String?;
    return name != null && name.trim().isNotEmpty
        ? name
        : (person?['email'] as String?) ?? 'Account';
  }

  DateTime _istTodayDateOnly() => DateUtils.dateOnly(
    DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)),
  );

  String _dateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  @override
  void initState() {
    super.initState();
    final today = _istTodayDateOnly();
    _selectedScheduleDate = today;
    _selectedRatingDate = today;
    _calendarMonth = DateTime(today.year, today.month);
    WidgetsBinding.instance.addObserver(this);
    _reload();
    _changes = _repository.watch(widget.userId).listen((_) => _queueReload());
    _pushTapSub = MorningPushService.instance.taps.listen(_handlePushTap);
    WidgetsBinding.instance.addPostFrameCallback((_) {
      final pending = MorningPushService.instance.consumePendingTap();
      if (pending != null && mounted) {
        _handlePushTap(pending);
      }
    });
  }

  void _handlePushTap(PushNotificationTap tap) {
    if (!mounted) return;
    setState(() {
      _tab = 0;
      _highlightedAssignmentId = tap.assignmentId;
    });
    if (tap.notificationId != null) {
      unawaited(_repository.markRead(tap.notificationId!));
    }
    if (tap.kind == 'rating' && !_admin && !_advisor) {
      unawaited(_openRatingFromTap(tap.ratingId));
      return;
    }
    unawaited(_reload());
  }

  Future<void> _openRatingFromTap(String? ratingId) async {
    await _reload();
    if (!mounted) return;
    final ratings = _userOwnRatings;
    if (ratings.isEmpty) return;
    final match = ratingId == null
        ? ratings.first
        : ratings.where((r) => r.id == ratingId).firstOrNull ?? ratings.first;
    await _openUserPerformanceDetail(match);
  }

  void _queueReload() {
    _refreshTimer?.cancel();
    _refreshTimer = Timer(const Duration(milliseconds: 300), _reload);
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed) _queueReload();
  }

  @override
  void dispose() {
    WidgetsBinding.instance.removeObserver(this);
    _refreshTimer?.cancel();
    unawaited(_changes?.cancel());
    unawaited(_pushTapSub?.cancel());
    _revision.dispose();
    super.dispose();
  }

  String _errorText(Object error) {
    if (error is PostgrestException && error.code == '23505') {
      if (error.message.contains('morning_one_advisor_per_date')) {
        return 'An advisor is already scheduled for this date.';
      }
      if (error.message.contains('morning_group_')) {
        return 'That group code, name, or session assignment already exists.';
      }
      if (error.message.contains('student_performance_ratings_unique_eval')) {
        return 'An evaluation has already been submitted for this intern, group, activity, and date.';
      }
      return 'This record already exists.';
    }
    if (error is PostgrestException && error.code == '23503') {
      return 'This item is linked to another record and cannot be removed.';
    }
    if (error is PostgrestException && error.code == 'P0001') {
      return error.message;
    }
    if (error is PostgrestException && error.code == '42501') {
      return 'You do not have access to do that.';
    }
    return 'Unable to complete the request. Check your connection and try again.';
  }

  Future<void> _reload() async {
    final generation = ++_generation;
    try {
      final data = await _repository.load(widget.role.name);
      if (mounted && generation == _generation) {
        setState(() {
          _data = data;
          _error = null;
          _loading = false;
        });
        _revision.value++;
      }
    } catch (error) {
      if (mounted && generation == _generation) {
        setState(() {
          _error = _errorText(error);
          _loading = false;
        });
      }
    }
  }

  Future<bool> _savePerformanceRating({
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
  }) async {
    if (_saving) return false;
    setState(() => _saving = true);
    _revision.value++;
    try {
      await _repository.savePerformanceRating(
        ratingId: ratingId,
        studentId: studentId,
        groupId: groupId,
        assignmentId: assignmentId,
        activity: activity,
        assignmentDate: assignmentDate,
        bodyLanguageScore: bodyLanguageScore,
        performanceScore: performanceScore,
        confidenceScore: confidenceScore,
        voiceModulationScore: voiceModulationScore,
        feedback: feedback,
        evaluatorRole: widget.role.name,
      );
      unawaited(_repository.triggerPushDispatch());
      await _reload();
      return true;
    } catch (error) {
      if (mounted) _message(_errorText(error));
      return false;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        _revision.value++;
      }
    }
  }

  Future<bool> _save(String action, MorningRow args) async {
    if (_saving) return false;
    setState(() => _saving = true);
    _revision.value++;
    try {
      await _repository.command(action, args);
      if (action == 'assign_group_session' ||
          action == 'publish_group' ||
          action == 'set_member_activity' ||
          action == 'schedule' ||
          action == 'confirm_replacement' ||
          (action == 'save_group' && args['session_date'] != null)) {
        unawaited(_repository.triggerPushDispatch());
      }
      await _reload();
      return true;
    } catch (error) {
      if (mounted) _message(_errorText(error));
      return false;
    } finally {
      if (mounted) {
        setState(() => _saving = false);
        _revision.value++;
      }
    }
  }

  void _message(String message) => ScaffoldMessenger.of(
    context,
  ).showSnackBar(SnackBar(content: Text(message)));

  Future<bool> _confirm(
    String title,
    String message, {
    String cancelLabel = 'Back',
  }) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: Text(cancelLabel),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;

  Future<void> _clearAllMorningSessions() async {
    if (_saving) return;
    final confirmed = await _confirm(
      'Clear All Morning Sessions',
      'All scheduled Morning Session entries will be removed from the Morning Session list. Users, groups, and evening session topics will not be affected.',
      cancelLabel: 'Cancel',
    );
    if (!confirmed || !mounted) return;
    final ok = await _save('clear_admin_morning_sessions', {});
    if (ok && mounted) {
      _message('All morning sessions cleared.');
    }
  }

  String _date(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null ? 'Date unavailable' : DateFormat('MMM d, y').format(date);
  }

  Future<void> _schedule(MorningRow advisor) async {
    final now = DateUtils.dateOnly(
      DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)),
    );
    final date = await showDatePicker(
      context: context,
      initialDate: now,
      firstDate: now,
      lastDate: DateTime(now.year + 5, 12, 31),
    );
    if (date == null || !mounted) return;
    final key = date.toIso8601String().substring(0, 10);
    if (_rows('sessions').any(
      (row) => row['session_date'] == key && row['status'] == 'scheduled',
    )) {
      _message('An advisor is already scheduled for this date.');
      return;
    }
    if (!await _confirm(
      'Schedule morning session',
      'Assign ${_name(advisor['id'])} for ${_date(key)}?',
    )) {
      return;
    }
    await _save('schedule', {'advisor_id': advisor['id'], 'date': key});
  }

  Future<void> _editGroup([MorningRow? group]) async {
    if (_advisor) {
      final groupId = group?['id']?.toString();
      final initialActivities = <String, MorningActivitySelection>{};
      if (groupId != null) {
        for (final m in _where('memberships', 'group_id', groupId)) {
          final internId = m['intern_id']?.toString();
          if (internId != null) {
            initialActivities[internId] = MorningActivitySelection(
              activity: m['activity'] as String?,
              notes: m['activity_notes'] as String?,
            );
          }
        }
      }
      await Navigator.of(context).push<bool>(
        MaterialPageRoute<bool>(
          builder: (_) => AdvisorGroupFormScreen(
            existingGroup: group,
            initialAssignmentDate: groupId == null
                ? null
                : _assignedDateForGroup(groupId),
            interns: _advisorInterns,
            initialMemberActivities: initialActivities,
            onSave: (args) => _save('save_group', args),
          ),
        ),
      );
      return;
    }
    final fields = await _textForm('Group details', {
      'Group ID': group?['code'] as String? ?? '',
      'Group name': group?['name'] as String? ?? '',
    });
    if (fields != null) {
      await _save('save_group', {
        'group_id': group?['id'],
        'code': fields[0],
        'name': fields[1],
      });
    }
  }

  Future<List<String>?> _textForm(
    String title,
    Map<String, String> fields,
  ) async {
    final controllers = fields.values
        .map((value) => TextEditingController(text: value))
        .toList();
    final key = GlobalKey<FormState>();
    try {
      return await showDialog<List<String>>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  for (final (index, label) in fields.keys.indexed)
                    Padding(
                      padding: const EdgeInsets.only(bottom: 10),
                      child: TextFormField(
                        controller: controllers[index],
                        decoration: InputDecoration(labelText: label),
                        validator: (value) =>
                            value == null || value.trim().isEmpty
                            ? 'Required'
                            : null,
                      ),
                    ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (key.currentState!.validate()) {
                  Navigator.pop(
                    dialog,
                    controllers
                        .map((controller) => controller.text.trim())
                        .toList(),
                  );
                }
              },
              child: const Text('Save'),
            ),
          ],
        ),
      );
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        for (final controller in controllers) {
          controller.dispose();
        }
      });
    }
  }

  Future<void> _assignTopic({
    Object? intern,
    MorningRow? session,
    String? initialCategory,
  }) async {
    if (session != null && _rows('groups').isEmpty) {
      _message(
        'Create a group and add interns before publishing an assignment.',
      );
      return;
    }
    String? category = initialCategory;
    String? group;
    final content = TextEditingController();
    final key = GlobalKey<FormState>();
    try {
      final saved = await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(
            session == null ? 'Assign Topic' : 'Assign group to session',
          ),
          content: Form(
            key: key,
            child: SingleChildScrollView(
              child: Column(
                mainAxisSize: MainAxisSize.min,
                children: [
                  if (session != null)
                    DropdownButtonFormField<String>(
                      isExpanded: true,
                      decoration: const InputDecoration(labelText: 'Group'),
                      items: [
                        for (final row in _rows('groups'))
                          DropdownMenuItem(
                            value: row['id'] as String,
                            child: Text('${row['code']} · ${row['name']}'),
                          ),
                      ],
                      onChanged: (value) => group = value,
                      validator: (value) =>
                          value == null ? 'Choose a group' : null,
                    ),
                  const SizedBox(height: 10),
                  DropdownButtonFormField<String>(
                    initialValue: initialCategory,
                    isExpanded: true,
                    decoration: const InputDecoration(
                      labelText: 'Assign Topic',
                    ),
                    items: MorningActivityCatalog.options
                        .map(
                          (option) => DropdownMenuItem(
                            value: option.key,
                            child: Text(option.label),
                          ),
                        )
                        .toList(),
                    onChanged: (value) => category = value,
                    validator: (value) =>
                        value == null ? 'Choose a category' : null,
                  ),
                  const SizedBox(height: 10),
                  TextFormField(
                    controller: content,
                    minLines: 3,
                    maxLines: 6,
                    maxLength: 4000,
                    decoration: const InputDecoration(
                      labelText: 'Assigned content',
                    ),
                    validator: (value) => value == null || value.trim().isEmpty
                        ? 'Enter the assigned content'
                        : null,
                  ),
                ],
              ),
            ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: () {
                if (key.currentState!.validate()) Navigator.pop(dialog, true);
              },
              child: Text(session == null ? 'Assign' : 'Publish'),
            ),
          ],
        ),
      );
      if (saved == true && mounted) {
        await _save(session == null ? 'assign_topic' : 'publish_group', {
          'intern_id': intern,
          'session_id': session?['id'],
          'group_id': group,
          'category': category,
          'content': content.text.trim(),
        });
      }
    } finally {
      WidgetsBinding.instance.addPostFrameCallback((_) => content.dispose());
    }
  }

  Widget _advisorCard(MorningRow advisor, {VoidCallback? onTap}) {
    final assignedCount = _assignedUsersForAdvisor(advisor['id']).length;
    final email = advisor['email']?.toString() ?? '';
    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: StoredAvatar(
          photoPath: advisor['photo_url'] as String?,
          backgroundColor: AppTheme.cardLightBlue,
          child: const Icon(Icons.person_outline, color: AppTheme.navyBlue),
        ),
        title: Text(
          _name(advisor['id']),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (email.isNotEmpty) Text(email),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              crossAxisAlignment: WrapCrossAlignment.center,
              children: [
                _StatusChip(
                  label: 'Active',
                  backgroundColor: AppTheme.completedGreenBg,
                  textColor: AppTheme.completedGreenText,
                ),
                Text(
                  '$assignedCount ${assignedCount == 1 ? 'user' : 'users'} assigned',
                  style: const TextStyle(
                    fontSize: 12,
                    fontWeight: FontWeight.w600,
                    color: AppTheme.primaryColor,
                  ),
                ),
              ],
            ),
          ],
        ),
        isThreeLine: email.isNotEmpty,
        trailing: const Icon(Icons.chevron_right),
        onTap: onTap,
      ),
    );
  }

  List<String> _internActivitiesForAdvisor(String advisorId, String internId) {
    final entries = <String>[];
    for (final p in _where('participants', 'intern_id', internId)) {
      final assignment = _byId('assignments', p['assignment_id']);
      if (assignment == null ||
          assignment['status'] == 'cancelled' ||
          assignment['advisor_id']?.toString() != advisorId) {
        continue;
      }
      final session = _byId('sessions', assignment['session_id']);
      if (session == null || session['status'] == 'cancelled') continue;
      final activityLabel = _categoryLabel(
        p['activity'] ?? assignment['category'],
      );
      final groupName = assignment['group_name']?.toString().trim();
      final prefix = (groupName != null && groupName.isNotEmpty)
          ? '$groupName · '
          : '';
      final statusSuffix = p['status'] == 'completed' ? ' (Completed)' : '';
      entries.add(
        '$prefix$activityLabel · ${_date(session['session_date'])}$statusSuffix',
      );
    }
    for (final rep in _rows('replacements')) {
      if (rep['status'] != 'active' ||
          rep['replacement_intern_id']?.toString() != internId) {
        continue;
      }
      final assignment = _byId('assignments', rep['assignment_id']);
      if (assignment == null ||
          assignment['status'] == 'cancelled' ||
          assignment['advisor_id']?.toString() != advisorId) {
        continue;
      }
      final session = _byId('sessions', assignment['session_id']);
      if (session == null || session['status'] == 'cancelled') continue;
      entries.add(
        'Replacement · ${_categoryLabel(rep['activity'])} · ${_date(rep['session_date'])}',
      );
    }
    for (final topic in _where('topics', 'intern_id', internId)) {
      if (topic['advisor_id']?.toString() != advisorId) continue;
      final content = (topic['content']?.toString() ?? '').trim();
      final label = _categoryLabel(topic['category']);
      entries.add(content.isEmpty ? label : '$label · $content');
    }
    return entries;
  }

  Future<void> _advisorDetails(MorningRow advisor) async {
    final id = advisor['id']?.toString() ?? '';
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _AdvisorDetailsScreen(
          advisor: advisor,
          repository: _repository,
          reloadWorkspace: _reload,
          revision: _revision,
          role: widget.role,
          userId: widget.userId,
          errorFormatter: _errorText,
          sessionsForAdvisor: () => _where(
            'sessions',
            'advisor_id',
            id,
          ).where((s) => s['status'] != 'cancelled').toList(),
          sessionTileBuilder: _sessionTile,
          groupNameForUser: (internId) {
            final membership = _where(
              'memberships',
              'intern_id',
              internId,
            ).firstOrNull;
            final group = _byId('groups', membership?['group_id']);
            if (group == null) return null;
            return '${group['code']} · ${group['name']}';
          },
          activitiesForUser: (internId) =>
              _internActivitiesForAdvisor(id, internId),
          onScheduleSession: () => _schedule(advisor),
        ),
      ),
    );
  }

  Future<void> _detail(
    String title,
    List<Widget> Function() body, {
    Widget? floating,
  }) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => _WorkspaceDetail(
          title: title,
          reload: _reload,
          content: body,
          floating: floating,
          revision: _revision,
          role: widget.role,
          userId: widget.userId,
        ),
      ),
    );
  }

  Future<void> _internDetails(MorningRow person) async {
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdvisorInternDetailsScreen(
          intern: person,
          revision: _revision,
          role: widget.role,
          userId: widget.userId,
          reloadWorkspace: _reload,
          runCommand: _save,
          getMembershipsForIntern: (internId) =>
              _where('memberships', 'intern_id', internId),
          getGroupById: (groupId) => _byId('groups', groupId),
          getTopicsForIntern: (internId) =>
              _where('topics', 'intern_id', internId),
          formatDate: _date,
          onAssignStandaloneActivity: (intern) async {
            final selection = await showActivityPickerSheet(
              context: context,
              internName: _name(intern['id']),
              allowClear: false,
            );
            if (selection?.activity == null || !mounted) return;
            await _save('assign_topic', {
              'intern_id': intern['id'],
              'category': selection!.activity,
              'content': (selection.notes ?? '').isNotEmpty
                  ? selection.notes!
                  : MorningActivityCatalog.labelFor(selection.activity),
            });
          },
          onOpenGroup: _groupDetails,
        ),
      ),
    );
  }

  Widget _section(String title, List<Widget> children) => Column(
    crossAxisAlignment: CrossAxisAlignment.stretch,
    children: [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(title, style: Theme.of(context).textTheme.titleMedium),
      ),
      if (children.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Text('No records yet.'),
          ),
        )
      else
        ...children,
    ],
  );

  Widget _topicTile(MorningRow topic) => Card(
    child: ListTile(
      title: Text(_categoryLabel(topic['category'])),
      subtitle: Text(topic['content']?.toString() ?? ''),
      trailing: topic['created_at'] == null
          ? null
          : Text(_date(topic['created_at'])),
    ),
  );

  Widget _sessionTile(MorningRow session) {
    return Card(
      child: ListTile(
        leading: const Icon(Icons.event_outlined),
        title: Text(_date(session['session_date'])),
        subtitle: Text(
          '${_name(session['advisor_id'])} · ${session['status']}',
        ),
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _detail(
          'Morning session',
          () => [
            ListTile(
              title: Text(_date(session['session_date'])),
              subtitle: Text(
                '${_name(session['advisor_id'])} · ${_byId('sessions', session['id'])?['status'] ?? session['status']}',
              ),
            ),
            if (_advisor &&
                _byId('sessions', session['id'])?['status'] == 'scheduled')
              FilledButton(
                onPressed: () => _assignTopic(session: session),
                child: const Text('Assign group'),
              ),
            if (_admin &&
                _byId('sessions', session['id'])?['status'] == 'scheduled')
              OutlinedButton(
                onPressed: () async {
                  if (await _confirm(
                    'Cancel morning session',
                    'Cancel this morning session?',
                  )) {
                    await _save('cancel', {'session_id': session['id']});
                  }
                },
                child: const Text('Cancel session'),
              ),
            _section('Assigned groups', [
              for (final row in _where(
                'assignments',
                'session_id',
                session['id'],
              ).where((a) => a['status'] != 'cancelled'))
                Card(
                  child: ListTile(
                    title: Text(row['group_name']?.toString() ?? ''),
                    subtitle: Text(
                      '${_categoryLabel(row['category'])}\n${row['content']}',
                    ),
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _openAssignMorningSession({
    MorningRow? initialGroup,
    MorningRow? initialSession,
    DateTime? initialDate,
  }) async {
    await showAssignMorningSessionSheet(
      context: context,
      groups: _rows('groups'),
      scheduledSessions: _rows('sessions'),
      getMembershipsForGroup: (groupId) =>
          _where('memberships', 'group_id', groupId),
      getInternById: (internId) => _byId('people', internId),
      runCommand: _save,
      initialGroup: initialGroup,
      initialSession: initialSession,
      initialDate: initialDate,
    );
  }

  Future<void> _groupDetails(MorningRow group, {bool readOnly = false}) async {
    final id = group['id']?.toString() ?? '';
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => AdvisorGroupDetailsScreen(
          groupId: id,
          initialGroup: group,
          revision: _revision,
          role: widget.role,
          userId: widget.userId,
          reloadWorkspace: _reload,
          runCommand: _save,
          confirmAction: _confirm,
          getGroupById: (groupId) => _byId('groups', groupId),
          getAssignedDateForGroup: _assignedDateForGroup,
          getAssignedInterns: () => _advisorInterns,
          getMembershipsForGroup: (groupId) =>
              _where('memberships', 'group_id', groupId),
          getInternById: (internId) => _byId('people', internId),
          onAssignSession: (selectedGroup) =>
              _openAssignMorningSession(initialGroup: selectedGroup),
          readOnly: readOnly,
        ),
      ),
    );
  }

  List<Widget> _home() => [
    Text(switch (widget.role) {
      UserRole.admin => 'Admin Dashboard',
      UserRole.advisor => 'Advisor Dashboard',
      UserRole.user => 'Intern Dashboard',
    }, style: Theme.of(context).textTheme.headlineSmall),
    if (_admin) ...[
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(
          'Overview',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      LayoutBuilder(
        builder: (context, constraints) {
          final activeAdvisorsCount = _activeAdvisors.length;
          final allSessionsCount = _rows(
            'sessions',
          ).where((s) => s['status'] != 'cancelled').length;
          final scheduledCount = _rows(
            'sessions',
          ).where((s) => s['status'] == 'scheduled').length;

          Widget buildOverviewCard({
            required IconData icon,
            required String title,
            required String subtitle,
            required int count,
            required VoidCallback onTap,
          }) {
            return Card(
              clipBehavior: Clip.antiAlias,
              child: InkWell(
                onTap: onTap,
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
                              color: AppTheme.cardSoftBlue,
                              borderRadius: BorderRadius.circular(10),
                            ),
                            child: Icon(
                              icon,
                              size: 20,
                              color: AppTheme.navyBlue,
                            ),
                          ),
                          const Spacer(),
                          Text(
                            '$count',
                            style: const TextStyle(
                              fontSize: 22,
                              fontWeight: FontWeight.w800,
                              color: AppTheme.primaryColor,
                            ),
                          ),
                        ],
                      ),
                      const SizedBox(height: 10),
                      Text(
                        title,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          fontSize: 15,
                          color: AppTheme.deepNavy,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Text(
                        subtitle,
                        style: const TextStyle(
                          fontSize: 12.5,
                          color: AppTheme.mutedText,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            );
          }

          final advisorsCard = buildOverviewCard(
            icon: Icons.people_outline,
            title: 'Active Advisors',
            subtitle: 'Tap to view advisors and assigned users',
            count: activeAdvisorsCount,
            onTap: () => setState(() => _tab = 1),
          );
          final sessionsCard = buildOverviewCard(
            icon: Icons.calendar_month_outlined,
            title: 'Morning Sessions',
            subtitle: '$scheduledCount scheduled',
            count: allSessionsCount,
            onTap: () => setState(() => _tab = 2),
          );

          if (constraints.maxWidth < 340) {
            return Column(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                advisorsCard,
                const SizedBox(height: 8),
                sessionsCard,
              ],
            );
          }

          return IntrinsicHeight(
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Expanded(child: advisorsCard),
                const SizedBox(width: 10),
                Expanded(child: sessionsCard),
              ],
            ),
          );
        },
      ),
      _section(
        'Advisors Summary',
        _activeAdvisors
            .take(4)
            .map((row) => _advisorCard(row, onTap: () => _advisorDetails(row)))
            .toList(),
      ),
    ],
    if (_advisor) ..._advisorHomeWidgets(),
    if (!_admin && !_advisor) ..._userHomeWidgets(),
    if (_admin)
      Builder(
        builder: (context) {
          final scheduledSessions = _rows(
            'sessions',
          ).where((row) => row['status'] == 'scheduled').toList();
          return Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                child: Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Morning sessions',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    if (scheduledSessions.isNotEmpty)
                      TextButton.icon(
                        onPressed: _saving ? null : _clearAllMorningSessions,
                        icon: const Icon(Icons.delete_sweep_outlined, size: 18),
                        label: const Text('Clear All'),
                        style: TextButton.styleFrom(
                          foregroundColor: AppTheme.errorRed,
                        ),
                      ),
                  ],
                ),
              ),
              if (scheduledSessions.isEmpty)
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('No scheduled morning sessions.'),
                  ),
                )
              else
                ...scheduledSessions.take(4).map(_sessionTile),
              const SizedBox(height: 12),
              _adminTodaysEveningSessionSection(),
            ],
          );
        },
      ),
  ];

  Widget _adminTodaysEveningSessionSection() {
    final todayIst = _istTodayDateOnly();
    final todayKey = _dateKey(todayIst);
    final todayFormatted = DateFormat('d MMMM y').format(todayIst);
    final seenIds = <String>{};
    final todayTopics = _rows('evening_topics').where((row) {
      final rawDate = row['scheduled_date']?.toString().trim() ?? '';
      final datePart = rawDate.length >= 10 ? rawDate.substring(0, 10) : rawDate;
      if (datePart != todayKey) return false;
      final id = row['id']?.toString() ?? '';
      if (id.isNotEmpty && !seenIds.add(id)) return false;
      return true;
    }).toList();

    return Container(
      decoration: BoxDecoration(
        color: Colors.white,
        borderRadius: BorderRadius.circular(20),
        border: Border.all(color: AppTheme.outline),
        boxShadow: [
          BoxShadow(
            color: AppTheme.navyBlue.withValues(alpha: 0.06),
            blurRadius: 16,
            offset: const Offset(0, 6),
          ),
        ],
      ),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 42,
                  height: 42,
                  decoration: BoxDecoration(
                    gradient: const LinearGradient(
                      colors: [AppTheme.navyBlue, AppTheme.primaryColor],
                      begin: Alignment.topLeft,
                      end: Alignment.bottomRight,
                    ),
                    borderRadius: BorderRadius.circular(12),
                  ),
                  child: const Icon(
                    Icons.nights_stay_rounded,
                    color: Colors.white,
                    size: 22,
                  ),
                ),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text(
                        "Today's Evening Session",
                        style: TextStyle(
                          fontSize: 16,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.navyBlue,
                        ),
                      ),
                      const SizedBox(height: 2),
                      Row(
                        children: [
                          const Icon(
                            Icons.calendar_today_outlined,
                            size: 13,
                            color: AppTheme.primaryColor,
                          ),
                          const SizedBox(width: 5),
                          Text(
                            todayFormatted,
                            style: const TextStyle(
                              fontSize: 12,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.primaryColor,
                              fontFeatures: AppTheme.tabularFigures,
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
                if (todayTopics.isNotEmpty)
                  AdvisorBadgeChip(
                    label:
                        '${todayTopics.length} ${todayTopics.length == 1 ? 'topic' : 'topics'}',
                    backgroundColor: AppTheme.cardSoftBlue,
                    textColor: AppTheme.primaryColor,
                  ),
              ],
            ),
            const SizedBox(height: 14),
            if (todayTopics.isEmpty)
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 16,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.cardSoftBlue,
                  borderRadius: BorderRadius.circular(14),
                  border: Border.all(color: AppTheme.outline),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.bedtime_outlined,
                      size: 20,
                      color: AppTheme.mutedText,
                    ),
                    SizedBox(width: 10),
                    Expanded(
                      child: Text(
                        'No Evening Session scheduled for today.',
                        style: TextStyle(
                          fontSize: 14,
                          fontWeight: FontWeight.w500,
                          color: AppTheme.mutedText,
                        ),
                      ),
                    ),
                  ],
                ),
              )
            else
              Column(
                children: [
                  for (final (index, row) in todayTopics.indexed) ...[
                    if (index > 0) const SizedBox(height: 8),
                    Container(
                      width: double.infinity,
                      padding: const EdgeInsets.symmetric(
                        horizontal: 14,
                        vertical: 12,
                      ),
                      decoration: BoxDecoration(
                        color: AppTheme.cardSoftBlue,
                        borderRadius: BorderRadius.circular(14),
                        border: Border.all(color: AppTheme.outline),
                      ),
                      child: Row(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Container(
                            width: 24,
                            height: 24,
                            alignment: Alignment.center,
                            decoration: BoxDecoration(
                              color: AppTheme.primaryColor.withValues(
                                alpha: 0.12,
                              ),
                              borderRadius: BorderRadius.circular(8),
                            ),
                            child: Text(
                              '${index + 1}',
                              style: const TextStyle(
                                fontSize: 12,
                                fontWeight: FontWeight.w700,
                                color: AppTheme.primaryColor,
                                fontFeatures: AppTheme.tabularFigures,
                              ),
                            ),
                          ),
                          const SizedBox(width: 10),
                          Expanded(
                            child: Text(
                              row['topic']?.toString() ?? '',
                              style: const TextStyle(
                                fontSize: 14,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.navyBlue,
                                height: 1.35,
                              ),
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ],
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _userHomeWidgets() {
    final todayKey = _dateKey(_istTodayDateOnly());
    final ownAdvisors = _people('advisor');

    final userEntries = <({
      MorningRow assignment,
      MorningRow? session,
      MorningRow? participant,
      String dateKey,
      String activityLabel,
      bool isOnLeave,
      String? replacementBadge,
    })>[];

    final ownLeaves = _rows('leaves')
        .where((l) => l['intern_id'] == widget.userId && l['status'] == 'absent')
        .map((l) => l['session_date']?.toString() ?? '')
        .map((d) => d.length >= 10 ? d.substring(0, 10) : d)
        .toSet();
    final activeReplacements = _rows('replacements')
        .where((r) => r['status'] == 'active')
        .toList();

    for (final assignment in _rows('assignments')) {
      if (assignment['status'] == 'cancelled') continue;
      final session = _byId('sessions', assignment['session_id']);
      if (session == null || session['status'] == 'cancelled') continue;
      final rawDate = session['session_date']?.toString() ?? '';
      if (rawDate.length < 10) continue;
      final dateKey = rawDate.substring(0, 10);

      final ownParticipant = _where(
        'participants',
        'assignment_id',
        assignment['id'],
      ).where((p) => p['intern_id'] == widget.userId).firstOrNull;
      if (ownParticipant != null) {
        final activityKey =
            (ownParticipant['activity'] as String?) ??
            (assignment['category'] as String?);
        final activityLabel = MorningActivityCatalog.labelFor(
          activityKey,
          fallback: 'Morning Activity',
        );
        final isAbsent = ownLeaves.contains(dateKey);
        final rep = activeReplacements
            .where(
              (r) =>
                  r['assignment_id'] == assignment['id'] &&
                  r['original_intern_id'] == widget.userId,
            )
            .firstOrNull;
        userEntries.add((
          assignment: assignment,
          session: session,
          participant: ownParticipant,
          dateKey: dateKey,
          activityLabel: activityLabel,
          isOnLeave: isAbsent,
          replacementBadge: rep != null
              ? 'On Leave · Reassigned to ${_name(rep['replacement_intern_id'])}'
              : (isAbsent ? 'On Leave' : null),
        ));
      }

      final myReplacement = activeReplacements
          .where(
            (r) =>
                r['assignment_id'] == assignment['id'] &&
                r['replacement_intern_id'] == widget.userId,
          )
          .firstOrNull;
      if (myReplacement != null) {
        final repActivityLabel = MorningActivityCatalog.labelFor(
          myReplacement['activity']?.toString(),
          fallback: 'Morning Activity',
        );
        userEntries.add((
          assignment: assignment,
          session: session,
          participant: null,
          dateKey: dateKey,
          activityLabel: repActivityLabel,
          isOnLeave: false,
          replacementBadge:
              'Replacement · Originally assigned to ${_name(myReplacement['original_intern_id'])}',
        ));
      }
    }

    userEntries.sort((a, b) => a.dateKey.compareTo(b.dateKey));
    final todayItems =
        userEntries.where((e) => e.dateKey == todayKey).toList();
    final upcomingItems =
        userEntries.where((e) => e.dateKey.compareTo(todayKey) > 0).toList();
    final userRatings = _userOwnRatings;
    final ratingNotifications = _rows('notifications')
        .where((n) => n['kind'] == 'rating')
        .toList()
      ..sort(
        (a, b) => (b['created_at']?.toString() ?? '').compareTo(
          a['created_at']?.toString() ?? '',
        ),
      );
    final unreadRatingNotifs = ratingNotifications
        .where((n) => n['read_at'] == null)
        .toList();
    final activeRatingNotif = unreadRatingNotifs.isNotEmpty
        ? unreadRatingNotifs.first
        : ratingNotifications.firstOrNull;
    final selfProfile = _byId('people', widget.userId);
    final selfName = selfProfile != null
        ? _name(selfProfile['id'])
        : (_tryReadAuth()?.displayName ?? 'Intern');
    final selfPhotoUrl = selfProfile?['photo_url']?.toString();

    Widget activityHeroCard(({
      MorningRow assignment,
      MorningRow? session,
      MorningRow? participant,
      String dateKey,
      String activityLabel,
      bool isOnLeave,
      String? replacementBadge,
    }) item) {
      final isHighlighted =
          _highlightedAssignmentId != null &&
          item.assignment['id']?.toString() == _highlightedAssignmentId;
      final groupName = item.assignment['group_name']?.toString() ?? 'Group';
      final dayLabel = (item.assignment['day_label'] as String?)?.trim() ?? '';
      final pStatus = item.participant?['status']?.toString() ?? 'pending';
      final notes = (item.participant?['notes'] as String?)?.trim() ?? '';

      return Card(
        color: AppTheme.navyBlue,
        shape: RoundedRectangleBorder(
          borderRadius: BorderRadius.circular(18),
          side: isHighlighted
              ? const BorderSide(color: AppTheme.primaryColor, width: 2.5)
              : BorderSide.none,
        ),
        child: Padding(
          padding: const EdgeInsets.all(18),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 10,
                      vertical: 4,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white.withValues(alpha: 0.16),
                      borderRadius: BorderRadius.circular(999),
                    ),
                    child: const Text(
                      "Today's Activity",
                      style: TextStyle(
                        color: Colors.white,
                        fontSize: 12,
                        fontWeight: FontWeight.w700,
                      ),
                    ),
                  ),
                  const Spacer(),
                  AdvisorBadgeChip(
                    label: pStatus == 'completed' ? 'Completed' : 'Scheduled',
                    backgroundColor: pStatus == 'completed'
                        ? AppTheme.completedGreenBg
                        : AppTheme.pendingYellowBg,
                    textColor: pStatus == 'completed'
                        ? AppTheme.completedGreenText
                        : AppTheme.pendingYellowText,
                  ),
                ],
              ),
              const SizedBox(height: 14),
              Text(
                item.activityLabel,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 22,
                  fontWeight: FontWeight.w800,
                ),
              ),
              const SizedBox(height: 6),
              Text(
                item.replacementBadge != null
                    ? item.replacementBadge!
                    : dayLabel.isNotEmpty
                    ? '$groupName · $dayLabel · ${_date(item.dateKey)}'
                    : '$groupName · ${_date(item.dateKey)}',
                style: TextStyle(
                  color: Colors.white.withValues(alpha: 0.85),
                  fontSize: 13,
                  fontWeight: FontWeight.w500,
                ),
              ),
              if (notes.isNotEmpty) ...[
                const SizedBox(height: 10),
                Text(
                  notes,
                  style: TextStyle(
                    color: Colors.white.withValues(alpha: 0.9),
                    fontSize: 13,
                  ),
                ),
              ],
            ],
          ),
        ),
      );
    }

    return [
      const SizedBox(height: 10),
      if (activeRatingNotif != null || userRatings.isNotEmpty) ...[
        _buildUserRatingsNotificationBar(
          unreadCount: unreadRatingNotifs.length,
          latestNotification: activeRatingNotif,
          latestRating: userRatings.firstOrNull,
        ),
        const SizedBox(height: 10),
      ],
      if (todayItems.isNotEmpty)
        for (final item in todayItems) activityHeroCard(item)
      else
        Card(
          color: AppTheme.cardSoftBlue,
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                const Text(
                  "Today's Activity",
                  style: TextStyle(
                    fontSize: 13,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.primaryColor,
                  ),
                ),
                const SizedBox(height: 6),
                const Text(
                  'No activity scheduled for today',
                  style: TextStyle(
                    fontSize: 17,
                    fontWeight: FontWeight.w700,
                    color: AppTheme.deepNavy,
                  ),
                ),
                const SizedBox(height: 4),
                Text(
                  upcomingItems.isNotEmpty
                      ? 'Your next scheduled activity is shown below.'
                      : 'Check back once your advisor schedules your group.',
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        ),
      _section(
        'Upcoming Activity',
        upcomingItems.isEmpty
            ? [
                const Card(
                  child: Padding(
                    padding: EdgeInsets.all(18),
                    child: Text('No upcoming activities scheduled yet.'),
                  ),
                ),
              ]
            : [
                for (final item in upcomingItems)
                  Card(
                    shape:
                        _highlightedAssignmentId != null &&
                            item.assignment['id']?.toString() ==
                                _highlightedAssignmentId
                        ? RoundedRectangleBorder(
                            borderRadius: BorderRadius.circular(14),
                            side: const BorderSide(
                              color: AppTheme.primaryColor,
                              width: 2,
                            ),
                          )
                        : null,
                    child: ListTile(
                      leading: Container(
                        width: 42,
                        height: 42,
                        decoration: BoxDecoration(
                          color: AppTheme.cardSoftBlue,
                          borderRadius: BorderRadius.circular(12),
                        ),
                        child: Icon(
                          MorningActivityCatalog.byKey(
                                (item.participant?['activity'] as String?) ??
                                    (item.assignment['category'] as String?),
                              )?.icon ??
                              Icons.wb_sunny_outlined,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      title: Text(
                        item.activityLabel,
                        style: const TextStyle(
                          fontWeight: FontWeight.w700,
                          color: AppTheme.deepNavy,
                        ),
                      ),
                      subtitle: Text(
                        item.replacementBadge != null
                            ? '${item.assignment['group_name'] ?? 'Group'} · ${item.replacementBadge}'
                            : '${item.assignment['group_name'] ?? 'Group'} · ${_date(item.dateKey)}',
                      ),
                      trailing: AdvisorBadgeChip(
                        label: _date(item.dateKey),
                        icon: Icons.event_outlined,
                      ),
                    ),
                  ),
              ],
      ),
      if (userRatings.isNotEmpty) ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Performance Evaluation',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton.icon(
                onPressed: _openUserRatingHistory,
                icon: const Icon(Icons.history_rounded, size: 18),
                label: Text('Rating History (${userRatings.length})'),
              ),
            ],
          ),
        ),
        Builder(
          builder: (context) {
            final latest = userRatings.first;
            final groupName = _ratingGroupName(latest);
            final activityLabel = MorningActivityCatalog.labelFor(
              latest.activity,
              fallback: latest.activity,
            );
            final formattedDate = _date(latest.assignmentDate);
            return UserPerformanceCard(
              rating: latest,
              studentName: selfName,
              studentPhotoUrl: selfPhotoUrl,
              groupName: groupName,
              activityLabel: activityLabel,
              formattedDate: formattedDate,
              isLatest: true,
              onTap: () => _openUserPerformanceDetail(latest),
              onOpenHistory: _openUserRatingHistory,
            );
          },
        ),
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 14, 4, 6),
          child: Row(
            children: [
              Expanded(
                child: Text(
                  'Rating History',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              TextButton(
                onPressed: _openUserRatingHistory,
                child: const Text('View All'),
              ),
            ],
          ),
        ),
        for (final rating in userRatings)
          Builder(
            builder: (context) {
              final groupName = _ratingGroupName(rating);
              final activityLabel = MorningActivityCatalog.labelFor(
                rating.activity,
                fallback: rating.activity,
              );
              final formattedDate = _date(rating.assignmentDate);
              return Card(
                clipBehavior: Clip.antiAlias,
                child: InkWell(
                  onTap: () => _openUserPerformanceDetail(rating),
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
                                    '$groupName · $activityLabel',
                                    style: const TextStyle(
                                      fontWeight: FontWeight.w800,
                                      fontSize: 14.5,
                                      color: AppTheme.navyBlue,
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
                            Column(
                              crossAxisAlignment: CrossAxisAlignment.end,
                              children: [
                                Text(
                                  '${StudentPerformanceRating.formatNumeric(rating.overallScore)}/10',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w900,
                                    fontSize: 16,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                FiveStarRatingDisplay(
                                  starRating: rating.starRating,
                                  size: 14,
                                ),
                              ],
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 6,
                          runSpacing: 6,
                          children: [
                            AdvisorBadgeChip(
                              label:
                                  'Body Language: ${rating.bodyLanguageScore}/10',
                            ),
                            AdvisorBadgeChip(
                              label:
                                  'Performance: ${rating.performanceScore}/10',
                            ),
                            AdvisorBadgeChip(
                              label: 'Confidence: ${rating.confidenceScore}/10',
                            ),
                            AdvisorBadgeChip(
                              label:
                                  'Voice Modulation: ${rating.voiceModulationScore}/10',
                            ),
                          ],
                        ),
                        if ((rating.feedback ?? '').trim().isNotEmpty) ...[
                          const SizedBox(height: 8),
                          Text(
                            rating.feedback!,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 12.5,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
              );
            },
          ),
      ],
      if (_rows('topics').isNotEmpty)
        _section(
          'Assigned topics',
          _rows('topics').take(3).map(_topicTile).toList(),
        ),
      if (ownAdvisors.isNotEmpty)
        _section('My Advisor', [
          for (final adv in ownAdvisors)
            Card(
              child: ListTile(
                leading: StoredAvatar(
                  photoPath: adv['photo_url'] as String?,
                  backgroundColor: AppTheme.cardLightBlue,
                  child: const Icon(
                    Icons.verified_user_outlined,
                    color: AppTheme.navyBlue,
                  ),
                ),
                title: Text(
                  _name(adv['id']),
                  style: const TextStyle(fontWeight: FontWeight.w700),
                ),
                subtitle: const Text('Assigned Advisor'),
              ),
            ),
        ]),
      if (userRatings.isEmpty)
        _section('Performance Evaluation', const [
          Card(
            child: Padding(
              padding: EdgeInsets.all(18),
              child: Row(
                children: [
                  Icon(Icons.star_outline_rounded, color: AppTheme.primaryColor),
                  SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No performance evaluation submitted yet. Your latest session rating and feedback will appear here.',
                    ),
                  ),
                ],
              ),
            ),
          ),
        ]),
    ];
  }

  List<StudentPerformanceRating> get _userOwnRatings {
    final ratings = _rows('ratings')
        .where((row) => row['student_id']?.toString() == widget.userId)
        .map(StudentPerformanceRating.fromRow)
        .toList();
    ratings.sort((a, b) {
      final byDate = b.assignmentDate.compareTo(a.assignmentDate);
      if (byDate != 0) return byDate;
      final at = a.updatedAt ?? a.createdAt ?? DateTime(2000);
      final bt = b.updatedAt ?? b.createdAt ?? DateTime(2000);
      return bt.compareTo(at);
    });
    return ratings;
  }

  String _ratingGroupName(StudentPerformanceRating rating) {
    final snap = rating.groupName?.trim();
    if (snap != null && snap.isNotEmpty) return snap;
    final live = _byId('groups', rating.groupId)?['name']?.toString().trim();
    return (live != null && live.isNotEmpty) ? live : 'Group';
  }

  Future<void> _openUserPerformanceDetail(StudentPerformanceRating rating) async {
    final selfProfile = _byId('people', widget.userId);
    final selfName = selfProfile != null
        ? _name(selfProfile['id'])
        : (_tryReadAuth()?.displayName ?? 'Intern');
    final selfPhotoUrl = selfProfile?['photo_url']?.toString();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserPerformanceDetailScreen(
          rating: rating,
          studentName: selfName,
          studentPhotoUrl: selfPhotoUrl,
          groupName: _ratingGroupName(rating),
          activityLabel: MorningActivityCatalog.labelFor(
            rating.activity,
            fallback: rating.activity,
          ),
          formattedDate: _date(rating.assignmentDate),
        ),
      ),
    );
  }

  Future<void> _openUserRatingHistory() async {
    final selfProfile = _byId('people', widget.userId);
    final selfName = selfProfile != null
        ? _name(selfProfile['id'])
        : (_tryReadAuth()?.displayName ?? 'Intern');
    final selfPhotoUrl = selfProfile?['photo_url']?.toString();
    await Navigator.of(context).push(
      MaterialPageRoute<void>(
        builder: (_) => UserRatingHistoryScreen(
          studentName: selfName,
          studentPhotoUrl: selfPhotoUrl,
          ratings: _userOwnRatings,
          groupNameFor: _ratingGroupName,
          formatDate: _date,
          onRefresh: _reload,
        ),
      ),
    );
  }

  Future<void> _openRatingNotification(MorningRow? notifRow) async {
    try {
      if (notifRow != null &&
          notifRow['id'] != null &&
          notifRow['read_at'] == null) {
        await _repository.markRead(notifRow['id'].toString());
        await _reload();
      }
      if (!mounted) return;
      final ratings = _userOwnRatings;
      if (ratings.isEmpty) {
        await _openUserRatingHistory();
        return;
      }
      final targetId = notifRow?['rating_id']?.toString();
      final assignmentId = notifRow?['assignment_id']?.toString();
      final match =
          (targetId != null
              ? ratings.where((r) => r.id == targetId).firstOrNull
              : null) ??
          (assignmentId != null
              ? ratings.where((r) => r.assignmentId == assignmentId).firstOrNull
              : null) ??
          ratings.first;
      await _openUserPerformanceDetail(match);
    } catch (error) {
      if (mounted) _message(_errorText(error));
    }
  }

  Widget _buildUserRatingsNotificationBar({
    required int unreadCount,
    required MorningRow? latestNotification,
    required StudentPerformanceRating? latestRating,
  }) {
    final hasUnread = unreadCount > 0;
    final message =
        latestNotification?['message']?.toString() ??
        'Your performance evaluation is available. Check your latest session rating and feedback.';
    return Card(
      color: hasUnread ? AppTheme.cardSoftBlue : Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(
        borderRadius: BorderRadius.circular(16),
        side: BorderSide(
          color: hasUnread ? AppTheme.primaryColor : AppTheme.outline,
          width: hasUnread ? 1.5 : 1,
        ),
      ),
      child: InkWell(
        onTap: () => latestNotification != null
            ? _openRatingNotification(latestNotification)
            : (latestRating != null
                  ? _openUserPerformanceDetail(latestRating)
                  : _openUserRatingHistory()),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Row(
            children: [
              Container(
                width: 42,
                height: 42,
                decoration: BoxDecoration(
                  color: hasUnread
                      ? AppTheme.primaryColor
                      : AppTheme.cardSoftBlue,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Icon(
                  Icons.star_rounded,
                  color: hasUnread ? Colors.white : AppTheme.navyBlue,
                ),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Row(
                      children: [
                        const Text(
                          'Ratings',
                          style: TextStyle(
                            fontSize: 15,
                            fontWeight: FontWeight.w800,
                            color: AppTheme.navyBlue,
                          ),
                        ),
                        if (hasUnread) ...[
                          const SizedBox(width: 8),
                          AdvisorBadgeChip(
                            label: '$unreadCount New',
                            backgroundColor: AppTheme.primaryColor,
                            textColor: Colors.white,
                          ),
                        ],
                      ],
                    ),
                    const SizedBox(height: 3),
                    Text(
                      message,
                      style: const TextStyle(
                        fontSize: 12.5,
                        color: AppTheme.deepNavy,
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(width: 8),
              const Icon(Icons.chevron_right_rounded, color: AppTheme.navyBlue),
            ],
          ),
        ),
      ),
    );
  }

  AppAuthProvider? _tryReadAuth() {
    try {
      return context.read<AppAuthProvider>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  Widget _advisorHeaderCard() {
    final person = _byId('people', widget.userId);
    final auth = _tryReadAuth();
    final advisorName = person != null
        ? _name(person['id'])
        : (auth?.displayName ?? 'Advisor');

    return Card(
      color: AppTheme.navyBlue,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 18, vertical: 16),
        child: Row(
          children: [
            StoredAvatar(
              radius: 24,
              photoPath: person?['photo_url'] as String?,
              backgroundColor: Colors.white.withValues(alpha: 0.16),
              child: const Icon(
                Icons.person_outline,
                color: Colors.white,
                size: 24,
              ),
            ),
            const SizedBox(width: 14),
            Expanded(
              child: Text(
                advisorName,
                style: const TextStyle(
                  color: Colors.white,
                  fontSize: 20,
                  fontWeight: FontWeight.w800,
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }

  Widget _advisorStatCard({
    required String label,
    required int count,
    required IconData icon,
    required VoidCallback onTap,
  }) => Card(
    clipBehavior: Clip.antiAlias,
    child: InkWell(
      onTap: onTap,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 14),
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Row(
              children: [
                Container(
                  width: 34,
                  height: 34,
                  decoration: BoxDecoration(
                    color: AppTheme.cardSoftBlue,
                    borderRadius: BorderRadius.circular(10),
                  ),
                  child: Icon(icon, size: 18, color: AppTheme.primaryColor),
                ),
                const Spacer(),
                Text(
                  '$count',
                  style: const TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.w800,
                    color: AppTheme.deepNavy,
                  ),
                ),
              ],
            ),
            const SizedBox(height: 10),
            Text(
              label,
              style: const TextStyle(
                fontSize: 13,
                fontWeight: FontWeight.w700,
                color: AppTheme.navyBlue,
              ),
            ),
          ],
        ),
      ),
    ),
  );

  Widget _advisorInternCard(MorningRow intern) {
    final id = intern['id']?.toString() ?? '';
    final phone = (intern['phone'] as String?) ?? '';
    final memberships = _where('memberships', 'intern_id', id);
    final topics = _where('topics', 'intern_id', id);

    final badgeLabels = <String>[];
    for (final m in memberships) {
      final group = _byId('groups', m['group_id']);
      final act = MorningActivityCatalog.byKey(m['activity'] as String?);
      if (group != null && act != null) {
        badgeLabels.add('${group['name']} · ${act.label}');
      } else if (group != null) {
        badgeLabels.add('${group['name']}');
      }
    }
    if (topics.isNotEmpty) {
      badgeLabels.add(
        '${topics.length} ${topics.length == 1 ? 'assignment' : 'assignments'}',
      );
    }

    return Card(
      clipBehavior: Clip.antiAlias,
      child: ListTile(
        leading: StoredAvatar(
          photoPath: intern['photo_url'] as String?,
          backgroundColor: AppTheme.cardLightBlue,
          child: const Icon(Icons.person_outline, color: AppTheme.navyBlue),
        ),
        title: Text(
          _name(id),
          style: const TextStyle(fontWeight: FontWeight.w700),
        ),
        subtitle: (phone.isEmpty && badgeLabels.isEmpty)
            ? null
            : Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  if (phone.isNotEmpty)
                    Text(phone, style: Theme.of(context).textTheme.bodySmall),
                  if (badgeLabels.isNotEmpty) ...[
                    const SizedBox(height: 6),
                    Wrap(
                      spacing: 6,
                      runSpacing: 6,
                      children: [
                        for (final label in badgeLabels.take(2))
                          AdvisorBadgeChip(label: label),
                      ],
                    ),
                  ],
                ],
              ),
        isThreeLine: badgeLabels.isNotEmpty && phone.isNotEmpty,
        trailing: const Icon(Icons.chevron_right),
        onTap: () => _internDetails(intern),
      ),
    );
  }

  DateTime? _assignedDateForGroup(String groupId) {
    final today = _istTodayDateOnly();
    final upcoming = <({DateTime date, String createdAt})>[];
    final past = <({DateTime date, String createdAt})>[];

    for (final a in _where('assignments', 'group_id', groupId)) {
      if (a['status'] != 'scheduled') continue;
      final session = _byId('sessions', a['session_id']);
      if (session == null || session['status'] == 'cancelled') continue;
      final raw = session['session_date']?.toString();
      final parsed = raw == null ? null : DateTime.tryParse(raw);
      if (parsed == null) continue;
      final dateOnly = DateUtils.dateOnly(parsed);
      final createdAt = a['created_at']?.toString() ?? '';
      if (!dateOnly.isBefore(today)) {
        upcoming.add((date: dateOnly, createdAt: createdAt));
      } else {
        past.add((date: dateOnly, createdAt: createdAt));
      }
    }

    if (upcoming.isNotEmpty) {
      upcoming.sort((a, b) {
        final byCreated = b.createdAt.compareTo(a.createdAt);
        return byCreated != 0 ? byCreated : a.date.compareTo(b.date);
      });
      return upcoming.first.date;
    }
    if (past.isNotEmpty) {
      past.sort((a, b) {
        final byCreated = b.createdAt.compareTo(a.createdAt);
        return byCreated != 0 ? byCreated : b.date.compareTo(a.date);
      });
      return past.first.date;
    }
    return null;
  }

  Widget _advisorGroupCard(MorningRow group, {bool readOnly = false}) {
    final groupId = group['id']?.toString() ?? '';
    final groupName = group['name']?.toString() ?? 'Group';
    final dayLabel = (group['day_label'] as String?)?.trim();
    final memberships = _where('memberships', 'group_id', groupId);
    final memberRows = <(String internName, String? activityLabel)>[];
    var assignedActivityCount = 0;
    for (final m in memberships) {
      final act = MorningActivityCatalog.byKey(m['activity'] as String?);
      if (act != null) assignedActivityCount++;
      memberRows.add((_name(m['intern_id']), act?.label));
    }
    memberRows.sort(
      (a, b) => a.$1.toLowerCase().compareTo(b.$1.toLowerCase()),
    );

    final assignedDate = _assignedDateForGroup(groupId);
    final assignedDateLabel = assignedDate != null
        ? 'Assigned Date: ${DateFormat('d MMMM y').format(assignedDate)}'
        : 'Date not scheduled';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => _groupDetails(group, readOnly: readOnly),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppTheme.cardSoftBlue,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.groups_outlined,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          groupName,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        const SizedBox(height: 4),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            AdvisorBadgeChip(
                              label:
                                  '${memberships.length} ${memberships.length == 1 ? 'intern' : 'interns'}',
                              icon: Icons.people_outline,
                            ),
                            if (dayLabel != null && dayLabel.isNotEmpty)
                              AdvisorBadgeChip(
                                label: dayLabel,
                                icon: Icons.today_outlined,
                                backgroundColor: AppTheme.cardLightBlue,
                                textColor: AppTheme.deepNavy,
                              ),
                            if (memberships.isNotEmpty)
                              AdvisorBadgeChip(
                                label:
                                    '$assignedActivityCount/${memberships.length} activities',
                                backgroundColor:
                                    assignedActivityCount == memberships.length
                                    ? AppTheme.completedGreenBg
                                    : AppTheme.pendingYellowBg,
                                textColor:
                                    assignedActivityCount == memberships.length
                                    ? AppTheme.completedGreenText
                                    : AppTheme.pendingYellowText,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  const Icon(Icons.chevron_right),
                ],
              ),
              if (memberRows.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 8),
                for (final item in memberRows)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 6),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.circle,
                          size: 6,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 8),
                        Expanded(
                          child: Text(
                            item.$1,
                            style: const TextStyle(
                              fontSize: 13,
                              fontWeight: FontWeight.w600,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                        ),
                        const SizedBox(width: 8),
                        Container(
                          padding: const EdgeInsets.symmetric(
                            horizontal: 8,
                            vertical: 3,
                          ),
                          decoration: BoxDecoration(
                            color: item.$2 != null
                                ? AppTheme.cardSoftBlue
                                : AppTheme.backgroundColor,
                            borderRadius: BorderRadius.circular(999),
                          ),
                          child: Text(
                            item.$2 ?? 'Not assigned',
                            style: TextStyle(
                              fontSize: 11,
                              fontWeight: FontWeight.w600,
                              color: item.$2 != null
                                  ? AppTheme.primaryColor
                                  : AppTheme.mutedText,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
              ],
              const SizedBox(height: 8),
              const Divider(height: 1),
              const SizedBox(height: 8),
              Row(
                children: [
                  Icon(
                    Icons.calendar_today_outlined,
                    size: 14,
                    color: assignedDate != null
                        ? AppTheme.primaryColor
                        : AppTheme.mutedText,
                  ),
                  const SizedBox(width: 6),
                  Expanded(
                    child: Text(
                      assignedDateLabel,
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: assignedDate != null
                            ? FontWeight.w600
                            : FontWeight.w500,
                        color: assignedDate != null
                            ? AppTheme.navyBlue
                            : AppTheme.mutedText,
                      ),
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

  Widget _advisorMorningSessionCard(MorningRow assignment) {
    final assignmentId = assignment['id']?.toString() ?? '';
    final session = _byId('sessions', assignment['session_id']);
    final participants = _where('participants', 'assignment_id', assignmentId);
    final rawDate = session?['session_date']?.toString() ?? '';
    final dateKey = rawDate.length >= 10 ? rawDate.substring(0, 10) : '';
    final absentIds = dateKey.isEmpty
        ? const <String>{}
        : _rows('leaves')
              .where(
                (l) =>
                    l['status'] == 'absent' &&
                    (l['session_date']?.toString() ?? '').startsWith(dateKey),
              )
              .map((l) => l['intern_id']?.toString())
              .whereType<String>()
              .toSet();
    final activeReps = _where(
      'replacements',
      'assignment_id',
      assignmentId,
    ).where((r) => r['status'] == 'active').toList();
    final repByOrig = <String, MorningRow>{
      for (final r in activeReps)
        if (r['original_intern_id'] != null)
          r['original_intern_id'].toString(): r,
    };
    final status =
        (assignment['status'] as String?) ??
        (session?['status'] as String?) ??
        'scheduled';
    final dayLabel =
        ((assignment['day_label'] as String?)?.trim().isNotEmpty == true
            ? assignment['day_label'] as String
            : session?['day_label'] as String?) ??
        '';

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: () => Navigator.of(context).push(
          MaterialPageRoute<void>(
            builder: (_) => AdvisorMorningSessionDetailScreen(
              assignmentId: assignmentId,
              initialAssignment: assignment,
              revision: _revision,
              role: widget.role,
              userId: widget.userId,
              reloadWorkspace: _reload,
              runCommand: _save,
              confirmAction: _confirm,
              getAssignmentById: (id) => _byId('assignments', id),
              getSessionById: (id) => _byId('sessions', id),
              getParticipantsForAssignment: (id) =>
                  _where('participants', 'assignment_id', id),
              getLeavesForDate: (date) => _rows('leaves')
                  .where(
                    (l) => (l['session_date']?.toString() ?? '').startsWith(
                      date,
                    ),
                  )
                  .toList(),
              getReplacementsForAssignment: (id) =>
                  _where('replacements', 'assignment_id', id),
              suggestReplacement: _repository.suggestReplacement,
              getInternById: (id) => _byId('people', id),
              getGroupById: (id) => _byId('groups', id),
              formatDate: _date,
              onOpenGroup: _groupDetails,
            ),
          ),
        ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  Container(
                    width: 40,
                    height: 40,
                    decoration: BoxDecoration(
                      color: AppTheme.cardSoftBlue,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Icon(
                      Icons.wb_sunny_outlined,
                      color: AppTheme.primaryColor,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          assignment['group_name']?.toString() ?? 'Group Session',
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.w700,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        const SizedBox(height: 3),
                        Wrap(
                          spacing: 6,
                          runSpacing: 4,
                          children: [
                            if (session != null)
                              AdvisorBadgeChip(
                                label: _date(session['session_date']),
                                icon: Icons.calendar_today_outlined,
                              ),
                            AdvisorBadgeChip(
                              label: MorningActivityCatalog.labelFor(
                                assignment['category'] as String?,
                                fallback: 'Morning Task',
                              ),
                              icon: MorningActivityCatalog.byKey(
                                    assignment['category'] as String?,
                                  )?.icon ??
                                  Icons.assignment_outlined,
                              backgroundColor: AppTheme.cardSoftBlue,
                              textColor: AppTheme.primaryColor,
                            ),
                            if (dayLabel.trim().isNotEmpty)
                              AdvisorBadgeChip(
                                label: dayLabel.trim(),
                                icon: Icons.today_outlined,
                                backgroundColor: AppTheme.cardLightBlue,
                                textColor: AppTheme.deepNavy,
                              ),
                          ],
                        ),
                      ],
                    ),
                  ),
                  AdvisorBadgeChip(
                    label: status[0].toUpperCase() + status.substring(1),
                    backgroundColor: status == 'completed'
                        ? AppTheme.completedGreenBg
                        : status == 'cancelled'
                        ? AppTheme.errorBg
                        : AppTheme.pendingYellowBg,
                    textColor: status == 'completed'
                        ? AppTheme.completedGreenText
                        : status == 'cancelled'
                        ? AppTheme.errorRed
                        : AppTheme.pendingYellowText,
                  ),
                ],
              ),
              if (participants.isNotEmpty) ...[
                const SizedBox(height: 10),
                const Divider(height: 1),
                const SizedBox(height: 8),
                for (final p in participants)
                  Builder(
                    builder: (context) {
                      final internId = p['intern_id']?.toString() ?? '';
                      final isAbsent = absentIds.contains(internId);
                      final rep = repByOrig[internId];
                      final actLabel = MorningActivityCatalog.labelFor(
                        (p['activity'] as String?) ??
                            (assignment['category'] as String?),
                      );
                      return Padding(
                        padding: const EdgeInsets.only(bottom: 4),
                        child: Row(
                          children: [
                            Icon(
                              isAbsent
                                  ? Icons.event_busy_outlined
                                  : p['status'] == 'completed'
                                  ? Icons.check_circle_rounded
                                  : Icons.circle_outlined,
                              size: 14,
                              color: isAbsent
                                  ? AppTheme.errorRed
                                  : p['status'] == 'completed'
                                  ? AppTheme.completedGreenText
                                  : AppTheme.primaryColor,
                            ),
                            const SizedBox(width: 8),
                            Expanded(
                              child: Text(
                                isAbsent
                                    ? (rep != null
                                          ? '${_name(p['intern_id'])} (On Leave) → ${_name(rep['replacement_intern_id'])} – $actLabel'
                                          : '${_name(p['intern_id'])} – $actLabel (On Leave)')
                                    : '${_name(p['intern_id'])} – $actLabel',
                                style: TextStyle(
                                  fontSize: 13,
                                  fontWeight: FontWeight.w600,
                                  color: isAbsent
                                      ? AppTheme.errorRed
                                      : AppTheme.navyBlue,
                                ),
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
              ],
            ],
          ),
        ),
      ),
    );
  }

  List<Widget> _advisorHomeWidgets() {
    final interns = _advisorInterns;
    final groups = _rows('groups');
    final assignments = _rows('assignments');
    return [
      _advisorHeaderCard(),
      const SizedBox(height: 10),
      Row(
        children: [
          Expanded(
            child: _advisorStatCard(
              label: 'Assigned Interns',
              count: interns.length,
              icon: Icons.people_outline,
              onTap: () => setState(() => _tab = 1),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _advisorStatCard(
              label: 'Groups',
              count: groups.length,
              icon: Icons.groups_outlined,
              onTap: () => setState(() => _tab = 2),
            ),
          ),
          const SizedBox(width: 10),
          Expanded(
            child: _advisorStatCard(
              label: 'Sessions',
              count: assignments.length,
              icon: Icons.calendar_month_outlined,
              onTap: () => setState(() => _tab = 3),
            ),
          ),
        ],
      ),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Text(
          'Assigned Groups',
          style: Theme.of(context).textTheme.titleMedium,
        ),
      ),
      if (groups.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(18),
            child: Text(
              'No groups created yet. Use the Groups tab to create and manage groups.',
            ),
          ),
        )
      else
        for (final group in groups) _advisorGroupCard(group, readOnly: true),
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Morning sessions',
                style: Theme.of(context).textTheme.titleMedium,
              ),
            ),
            TextButton(
              onPressed: () => setState(() => _tab = 3),
              child: const Text('Manage'),
            ),
          ],
        ),
      ),
      if (assignments.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(18),
            child: Row(
              children: [
                const Icon(Icons.wb_sunny_outlined, color: AppTheme.mutedText),
                const SizedBox(width: 12),
                const Expanded(
                  child: Text('No morning sessions assigned yet.'),
                ),
                TextButton(
                  onPressed: () => _openAssignMorningSession(),
                  child: const Text('Assign'),
                ),
              ],
            ),
          ),
        )
      else
        for (final assignment in assignments)
          _advisorMorningSessionCard(assignment),
    ];
  }

  List<Widget> _advisorInternsTab() {
    final allInterns = _advisorInterns;
    final filtered = _internSearch.isEmpty
        ? allInterns
        : allInterns.where((row) {
            final q = _internSearch.toLowerCase();
            final name = _name(row['id']).toLowerCase();
            return name.contains(q);
          }).toList();

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 8),
        child: Row(
          children: [
            Expanded(
              child: Text(
                'Assigned Interns (${allInterns.length})',
                style: Theme.of(context).textTheme.titleLarge,
              ),
            ),
          ],
        ),
      ),
      if (allInterns.length > 5) ...[
        TextField(
          decoration: InputDecoration(
            hintText: 'Search interns by name or email...',
            prefixIcon: const Icon(Icons.search),
            suffixIcon: _internSearch.isEmpty
                ? null
                : IconButton(
                    icon: const Icon(Icons.clear),
                    onPressed: () => setState(() => _internSearch = ''),
                  ),
          ),
          onChanged: (value) => setState(() => _internSearch = value.trim()),
        ),
        const SizedBox(height: 10),
      ],
      if (allInterns.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(24),
            child: Column(
              children: [
                Icon(Icons.people_outline, size: 38, color: AppTheme.mutedText),
                SizedBox(height: 10),
                Text(
                  'No interns assigned to you yet',
                  style: TextStyle(fontWeight: FontWeight.w700, fontSize: 16),
                ),
                SizedBox(height: 4),
                Text(
                  'When normal users select you as their Advisor during signup, they will appear here automatically.',
                  textAlign: TextAlign.center,
                ),
              ],
            ),
          ),
        )
      else if (filtered.isEmpty)
        const Card(
          child: Padding(
            padding: EdgeInsets.all(20),
            child: Text('No interns match your search.'),
          ),
        )
      else
        for (final intern in filtered) _advisorInternCard(intern),
    ];
  }

  List<Widget> _advisorGroupsTab() {
    final groups = _rows('groups');
    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(
          'My Groups (${groups.length})',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      if (groups.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(
                  Icons.groups_outlined,
                  size: 40,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(height: 10),
                Text(
                  'No groups created yet',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap Create group below to organize interns for Morning Sessions and assign each intern a specific activity.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        )
      else
        for (final group in groups) _advisorGroupCard(group),
    ];
  }

  Widget _buildAdvisorCalendarCard(Map<String, int> countByDate) {
    final today = _istTodayDateOnly();
    final todayKey = _dateKey(today);
    final selectedKey = _dateKey(_selectedScheduleDate);
    final monthStart = DateTime(_calendarMonth.year, _calendarMonth.month, 1);
    final daysInMonth = DateUtils.getDaysInMonth(
      _calendarMonth.year,
      _calendarMonth.month,
    );
    final leadingBlanks = (monthStart.weekday - DateTime.monday) % 7;
    const monthNames = [
      'January',
      'February',
      'March',
      'April',
      'May',
      'June',
      'July',
      'August',
      'September',
      'October',
      'November',
      'December',
    ];
    const weekdays = ['M', 'T', 'W', 'T', 'F', 'S', 'S'];
    final totalCells = ((leadingBlanks + daysInMonth + 6) ~/ 7) * 7;

    return Card(
      child: Padding(
        padding: const EdgeInsets.all(14),
        child: Column(
          children: [
            Row(
              children: [
                IconButton(
                  tooltip: 'Previous month',
                  icon: const Icon(Icons.chevron_left),
                  onPressed: () {
                    setState(() {
                      _calendarMonth = DateTime(
                        _calendarMonth.year,
                        _calendarMonth.month - 1,
                      );
                    });
                  },
                ),
                Expanded(
                  child: Center(
                    child: Text(
                      '${monthNames[_calendarMonth.month - 1]} ${_calendarMonth.year}',
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w800,
                        color: AppTheme.deepNavy,
                      ),
                    ),
                  ),
                ),
                IconButton(
                  tooltip: 'Next month',
                  icon: const Icon(Icons.chevron_right),
                  onPressed: () {
                    setState(() {
                      _calendarMonth = DateTime(
                        _calendarMonth.year,
                        _calendarMonth.month + 1,
                      );
                    });
                  },
                ),
              ],
            ),
            const SizedBox(height: 4),
            Row(
              children: [
                for (final w in weekdays)
                  Expanded(
                    child: Center(
                      child: Text(
                        w,
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.mutedText,
                        ),
                      ),
                    ),
                  ),
              ],
            ),
            const SizedBox(height: 6),
            for (var weekStart = 0; weekStart < totalCells; weekStart += 7)
              Padding(
                padding: const EdgeInsets.symmetric(vertical: 2),
                child: Row(
                  children: [
                    for (var col = 0; col < 7; col++)
                      Expanded(
                        child: Builder(
                          builder: (context) {
                            final dayNum = weekStart + col - leadingBlanks + 1;
                            if (dayNum < 1 || dayNum > daysInMonth) {
                              return const SizedBox(height: 40);
                            }
                            final date = DateTime(
                              _calendarMonth.year,
                              _calendarMonth.month,
                              dayNum,
                            );
                            final key = _dateKey(date);
                            final scheduledCount = countByDate[key] ?? 0;
                            final isSelected = key == selectedKey;
                            final isToday = key == todayKey;

                            return InkWell(
                              borderRadius: BorderRadius.circular(10),
                              onTap: () {
                                setState(() => _selectedScheduleDate = date);
                              },
                              child: Container(
                                height: 40,
                                margin: const EdgeInsets.symmetric(
                                  horizontal: 2,
                                ),
                                decoration: BoxDecoration(
                                  color: isSelected
                                      ? AppTheme.primaryColor
                                      : isToday
                                      ? AppTheme.cardSoftBlue
                                      : null,
                                  borderRadius: BorderRadius.circular(10),
                                  border: isToday && !isSelected
                                      ? Border.all(
                                          color: AppTheme.primaryColor,
                                        )
                                      : null,
                                ),
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  children: [
                                    Text(
                                      '$dayNum',
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w700,
                                        color: isSelected
                                            ? Colors.white
                                            : AppTheme.deepNavy,
                                      ),
                                    ),
                                    if (scheduledCount > 0)
                                      Container(
                                        margin: const EdgeInsets.only(top: 2),
                                        width: 5,
                                        height: 5,
                                        decoration: BoxDecoration(
                                          shape: BoxShape.circle,
                                          color: isSelected
                                              ? Colors.white
                                              : AppTheme.primaryColor,
                                        ),
                                      ),
                                  ],
                                ),
                              ),
                            );
                          },
                        ),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }

  List<Widget> _advisorSessionsTab() {
    final assignments = _rows('assignments').toList();
    assignments.sort((a, b) {
      final da =
          _byId('sessions', a['session_id'])?['session_date']?.toString() ?? '';
      final db =
          _byId('sessions', b['session_id'])?['session_date']?.toString() ?? '';
      return da.compareTo(db);
    });

    final assignedSessionIds = assignments
        .map((a) => a['session_id']?.toString())
        .whereType<String>()
        .toSet();
    final pendingSessions = _rows('sessions')
        .where(
          (s) =>
              s['status'] == 'scheduled' &&
              !assignedSessionIds.contains(s['id']?.toString()),
        )
        .toList();

    final countByDate = <String, int>{};
    for (final a in assignments) {
      final d =
          _byId('sessions', a['session_id'])?['session_date']?.toString() ?? '';
      if (d.length >= 10 && a['status'] != 'cancelled') {
        final k = d.substring(0, 10);
        countByDate[k] = (countByDate[k] ?? 0) + 1;
      }
    }
    for (final s in pendingSessions) {
      final d = s['session_date']?.toString() ?? '';
      if (d.length >= 10) {
        final k = d.substring(0, 10);
        countByDate[k] = (countByDate[k] ?? 0) + 1;
      }
    }

    final selectedKey = _dateKey(_selectedScheduleDate);
    final selectedAssignments = assignments.where((a) {
      final d =
          _byId('sessions', a['session_id'])?['session_date']?.toString() ?? '';
      return d.startsWith(selectedKey);
    }).toList();
    final selectedPendingSessions = pendingSessions
        .where((s) => (s['session_date']?.toString() ?? '').startsWith(selectedKey))
        .toList();
    final otherScheduledAssignments = assignments.where((a) {
      final d =
          _byId('sessions', a['session_id'])?['session_date']?.toString() ?? '';
      return !d.startsWith(selectedKey);
    }).toList();

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(
          'Morning Sessions',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      _buildAdvisorCalendarCard(countByDate),
      const SizedBox(height: 8),
      if (assignments.isEmpty && pendingSessions.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(
                  Icons.event_note_outlined,
                  size: 42,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(height: 10),
                Text(
                  'No Morning Sessions Assigned Yet',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Pick a date on the calendar and tap Assign session below to schedule Morning Session activities.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        )
      else ...[
        Padding(
          padding: const EdgeInsets.fromLTRB(4, 10, 4, 8),
          child: Text(
            'Schedule for ${_date(selectedKey)}',
            style: Theme.of(context).textTheme.titleMedium,
          ),
        ),
        for (final session in selectedPendingSessions)
          Card(
            child: ListTile(
              leading: const Icon(
                Icons.event_available_outlined,
                color: AppTheme.primaryColor,
              ),
              title: Text(_date(session['session_date'])),
              subtitle: Text(
                (session['day_label'] as String?)?.isNotEmpty == true
                    ? '${session['day_label']} · Scheduled'
                    : 'Scheduled · Tap to assign a group',
              ),
              trailing: TextButton(
                onPressed: _saving
                    ? null
                    : () => _openAssignMorningSession(
                          initialSession: session,
                        ),
                child: const Text('Assign Group'),
              ),
            ),
          ),
        if (selectedAssignments.isEmpty && selectedPendingSessions.isEmpty)
          Card(
            child: Padding(
              padding: const EdgeInsets.all(18),
              child: Row(
                children: [
                  const Icon(
                    Icons.calendar_today_outlined,
                    color: AppTheme.mutedText,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'No groups scheduled on ${_date(selectedKey)}. Tap Assign session below to add a group.',
                    ),
                  ),
                ],
              ),
            ),
          )
        else
          for (final assignment in selectedAssignments)
            _advisorMorningSessionCard(assignment),
        if (otherScheduledAssignments.isNotEmpty) ...[
          Padding(
            padding: const EdgeInsets.fromLTRB(4, 14, 4, 8),
            child: Text(
              'Other Scheduled Dates (${otherScheduledAssignments.length})',
              style: Theme.of(context).textTheme.titleMedium,
            ),
          ),
          for (final assignment in otherScheduledAssignments)
            Builder(
              builder: (context) {
                final session = _byId('sessions', assignment['session_id']);
                final rawDate = session?['session_date']?.toString() ?? '';
                final parsed = DateTime.tryParse(rawDate);
                return Card(
                  child: ListTile(
                    leading: const Icon(
                      Icons.event_outlined,
                      color: AppTheme.primaryColor,
                    ),
                    title: Text(
                      '${_date(rawDate)} · ${assignment['group_name'] ?? 'Group'}',
                      style: const TextStyle(fontWeight: FontWeight.w700),
                    ),
                    subtitle: Text(
                      'Tap to view or edit on calendar',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    trailing: const Icon(Icons.chevron_right),
                    onTap: parsed == null
                        ? null
                        : () {
                            setState(() {
                              _selectedScheduleDate = DateUtils.dateOnly(parsed);
                              _calendarMonth = DateTime(parsed.year, parsed.month);
                            });
                          },
                  ),
                );
              },
            ),
        ],
      ],
    ];
  }

  Future<void> _openEveningTopicForm([MorningRow? existing]) async {
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => EveningSessionFormScreen(
          existingTopic: existing,
          onSave: ({String? id, required String topic, required String scheduledDate}) async {
            if (_saving) return false;
            setState(() => _saving = true);
            try {
              if (id == null) {
                await _repository.createEveningTopic(
                  topic: topic,
                  scheduledDate: scheduledDate,
                );
              } else {
                await _repository.updateEveningTopic(
                  id: id,
                  topic: topic,
                  scheduledDate: scheduledDate,
                );
              }
              await _reload();
              return true;
            } catch (error) {
              if (mounted) _message(_errorText(error));
              return false;
            } finally {
              if (mounted) setState(() => _saving = false);
            }
          },
        ),
      ),
    );
  }

  Future<void> _deleteEveningTopic(MorningRow topicRow) async {
    final topicText = topicRow['topic']?.toString() ?? 'this topic';
    final ok = await _confirm(
      'Delete Evening Session Topic',
      'Delete "$topicText"?',
    );
    if (!ok || !mounted || _saving) return;
    setState(() => _saving = true);
    try {
      await _repository.deleteEveningTopic(topicRow['id'].toString());
      await _reload();
    } catch (error) {
      if (mounted) _message(_errorText(error));
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  List<Widget> _adminEveningSessionTab() {
    final topics = _rows('evening_topics').toList()
      ..sort((a, b) {
        final da = a['scheduled_date']?.toString() ?? '';
        final db = b['scheduled_date']?.toString() ?? '';
        final byDate = db.compareTo(da);
        if (byDate != 0) return byDate;
        final ca = a['created_at']?.toString() ?? '';
        final cb = b['created_at']?.toString() ?? '';
        return cb.compareTo(ca);
      });

    return [
      Padding(
        padding: const EdgeInsets.fromLTRB(4, 8, 4, 10),
        child: Text(
          'Evening Session',
          style: Theme.of(context).textTheme.titleLarge,
        ),
      ),
      if (topics.isEmpty)
        Card(
          child: Padding(
            padding: const EdgeInsets.all(24),
            child: Column(
              children: [
                const Icon(
                  Icons.nights_stay_outlined,
                  size: 40,
                  color: AppTheme.primaryColor,
                ),
                const SizedBox(height: 10),
                Text(
                  'No Evening Session Topics Yet',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 6),
                Text(
                  'Tap Add Evening Session below to add English-speaking topics and dates.',
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ],
            ),
          ),
        )
      else
        for (final row in topics)
          Builder(
            builder: (context) {
              final rawDate = row['scheduled_date']?.toString() ?? '';
              final parsed = DateTime.tryParse(rawDate);
              final dateText = parsed != null
                  ? DateFormat('MMMM d, y').format(parsed)
                  : rawDate;
              final topicText = row['topic']?.toString() ?? '';
              return Card(
                child: Padding(
                  padding: const EdgeInsets.fromLTRB(16, 14, 8, 14),
                  child: Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Row(
                              children: [
                                const Icon(
                                  Icons.calendar_today_outlined,
                                  size: 14,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(width: 6),
                                Text(
                                  dateText,
                                  style: const TextStyle(
                                    fontSize: 13,
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                              ],
                            ),
                            const SizedBox(height: 6),
                            Text(
                              topicText,
                              style: const TextStyle(
                                fontSize: 15,
                                fontWeight: FontWeight.w600,
                                color: AppTheme.deepNavy,
                                height: 1.35,
                              ),
                            ),
                          ],
                        ),
                      ),
                      PopupMenuButton<String>(
                        tooltip: 'Topic options',
                        onSelected: (value) {
                          if (value == 'edit') {
                            _openEveningTopicForm(row);
                          } else if (value == 'delete') {
                            _deleteEveningTopic(row);
                          }
                        },
                        itemBuilder: (context) => const [
                          PopupMenuItem(
                            value: 'edit',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(Icons.edit_outlined),
                              title: Text('Edit'),
                            ),
                          ),
                          PopupMenuItem(
                            value: 'delete',
                            child: ListTile(
                              dense: true,
                              contentPadding: EdgeInsets.zero,
                              leading: Icon(
                                Icons.delete_outline,
                                color: AppTheme.errorRed,
                              ),
                              title: Text(
                                'Delete',
                                style: TextStyle(color: AppTheme.errorRed),
                              ),
                            ),
                          ),
                        ],
                      ),
                    ],
                  ),
                ),
              );
            },
          ),
    ];
  }

  List<Widget> _content() {
    if (_tab == 0) return _home();
    if (_advisor && _tab == 3) return _advisorSessionsTab();
    if (_admin && _tab == 3) return _adminEveningSessionTab();
    if (_admin && _tab == 2) {
      return [
        _section(
          'Morning sessions',
          _rows('sessions')
              .where((row) => row['status'] != 'cancelled')
              .map(_sessionTile)
              .toList(),
        ),
      ];
    }
    if (!_admin && !_advisor && _tab == 3) {
      return [
        _section(
          'Morning sessions',
          _rows('sessions')
              .where((row) => row['status'] != 'cancelled')
              .map(_sessionTile)
              .toList(),
        ),
      ];
    }
    if (_admin && _tab == 1) {
      final advisors = _activeAdvisors;
      return [
        _section(
          'Advisors',
          advisors
              .map((row) => _advisorCard(row, onTap: () => _advisorDetails(row)))
              .toList(),
        ),
      ];
    }
    if (_advisor && _tab == 1) return _advisorInternsTab();
    if (_advisor && _tab == 2) return _advisorGroupsTab();
    if (_tab == 1) {
      return [
        _section(
          'Individual assignments',
          _rows('topics').map(_topicTile).toList(),
        ),
        _section('Group session assignments', [
          for (final assignment in _rows('assignments'))
            Builder(
              builder: (context) {
                final ownParticipant = _where(
                  'participants',
                  'assignment_id',
                  assignment['id'],
                ).where((p) => p['intern_id'] == widget.userId).firstOrNull;
                final activityLabel = _categoryLabel(
                  ownParticipant?['activity'] ?? assignment['category'],
                );
                return Card(
                  child: ListTile(
                    title: Text(assignment['group_name']?.toString() ?? ''),
                    subtitle: Text('$activityLabel\n${assignment['content']}'),
                    trailing: Text(
                      _date(
                        _byId(
                          'sessions',
                          assignment['session_id'],
                        )?['session_date'],
                      ),
                    ),
                  ),
                );
              },
            ),
        ]),
      ];
    }
    return [
      _section('My groups', [
        for (final group in _rows('groups'))
          Card(
            child: ListTile(
              title: Text('${group['code']} · ${group['name']}'),
              subtitle: Text(_name(group['advisor_id'])),
              onTap: () => _detail(
                'Group members',
                () => [
                  FutureBuilder<List<MorningRow>>(
                    future: _repository.roster(group['id'] as String),
                    builder: (context, snapshot) {
                      if (snapshot.hasError) {
                        return const Text('Unable to load group members.');
                      }
                      if (!snapshot.hasData) {
                        return const Center(child: CircularProgressIndicator());
                      }
                      return Column(
                        children: [
                          for (final row in snapshot.data!)
                            ListTile(
                              leading: const Icon(Icons.person_outline),
                              title: Text(
                                row['full_name']?.toString() ?? 'Intern',
                              ),
                            ),
                        ],
                      );
                    },
                  ),
                ],
              ),
            ),
          ),
      ]),
    ];
  }

  Future<void> _notifications() => _detail(
    'Notifications',
    () {
      final all = _rows('notifications');
      final ratingRows = all.where((r) => r['kind'] == 'rating').toList();
      final otherRows = all.where((r) => r['kind'] != 'rating').toList();
      Widget notifCard(MorningRow row) {
        final isRating = row['kind'] == 'rating';
        return Card(
          child: ListTile(
            leading: Icon(
              isRating
                  ? Icons.star_rounded
                  : (row['read_at'] == null
                        ? Icons.mark_email_unread_outlined
                        : Icons.mark_email_read_outlined),
              color: isRating ? AppTheme.primaryColor : null,
            ),
            title: Text(row['title'].toString()),
            subtitle: Text('${row['message']}\n${_date(row['created_at'])}'),
            isThreeLine: true,
            trailing: row['read_at'] == null
                ? const Icon(
                    Icons.circle,
                    size: 10,
                    color: AppTheme.primaryColor,
                  )
                : null,
            onTap: () async {
              if (isRating && !_admin && !_advisor) {
                await _openRatingNotification(row);
                return;
              }
              try {
                await _repository.markRead(row['id'] as String);
                await _reload();
                if (!mounted) return;
                final session = _byId('sessions', row['session_id']);
                final assignment = _byId('assignments', row['assignment_id']);
                await _detail(
                  row['title'].toString(),
                  () => [
                    ListTile(
                      title: Text(row['message'].toString()),
                      subtitle: session == null
                          ? null
                          : Text(
                              '${_date(session['session_date'])} · ${session['status']}',
                            ),
                    ),
                    if (assignment != null) _topicTile(assignment),
                  ],
                );
              } catch (error) {
                if (mounted) _message(_errorText(error));
              }
            },
          ),
        );
      }

      return [
        if (!_admin && !_advisor)
          _section('Ratings', ratingRows.map(notifCard).toList()),
        _section('Inbox', otherRows.map(notifCard).toList()),
      ];
    },
  );

  bool _handleScroll(UserScrollNotification notification) {
    if (notification.direction == ScrollDirection.reverse) {
      if (_fabExtended || _fabVisible) {
        setState(() {
          _fabExtended = false;
          _fabVisible = false;
        });
      }
    } else if (notification.direction == ScrollDirection.forward) {
      if (!_fabExtended || !_fabVisible) {
        setState(() {
          _fabExtended = true;
          _fabVisible = true;
        });
      }
    }
    return false;
  }

  Widget _buildSkeleton() {
    return Center(
      child: ConstrainedBox(
        constraints: const BoxConstraints(maxWidth: 720),
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 12, 16, 32),
          children: const [
            ShimmerBox(width: double.infinity, height: 96, borderRadius: 20),
            SizedBox(height: 14),
            Row(
              children: [
                Expanded(
                  child: ShimmerBox(
                    width: double.infinity,
                    height: 82,
                    borderRadius: 16,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: ShimmerBox(
                    width: double.infinity,
                    height: 82,
                    borderRadius: 16,
                  ),
                ),
                SizedBox(width: 10),
                Expanded(
                  child: ShimmerBox(
                    width: double.infinity,
                    height: 82,
                    borderRadius: 16,
                  ),
                ),
              ],
            ),
            SizedBox(height: 16),
            ShimmerBox(width: 140, height: 18, borderRadius: 8),
            SizedBox(height: 10),
            ShimmerBox(width: double.infinity, height: 120, borderRadius: 18),
            SizedBox(height: 12),
            ShimmerBox(width: double.infinity, height: 120, borderRadius: 18),
            SizedBox(height: 12),
            ShimmerBox(width: double.infinity, height: 92, borderRadius: 18),
          ],
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final unread = _rows(
      'notifications',
    ).where((row) => row['read_at'] == null).length;
    final disableAnimations = MediaQuery.disableAnimationsOf(context);
    final dir = _tab >= _previousTab ? 1.0 : -1.0;

    final navDestinations = _admin
        ? const [
            (Icons.home_outlined, Icons.home_rounded, 'Home'),
            (Icons.people_outline, Icons.people_rounded, 'Advisors'),
            (Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Sessions'),
            (Icons.nights_stay_outlined, Icons.nights_stay_rounded, 'Evening Session'),
            (Icons.star_outline_rounded, Icons.star_rounded, 'Rating'),
          ]
        : _advisor
        ? const [
            (Icons.home_outlined, Icons.home_rounded, 'Home'),
            (Icons.people_outline, Icons.people_rounded, 'Interns'),
            (Icons.groups_outlined, Icons.groups_rounded, 'Groups'),
            (Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Sessions'),
            (Icons.star_outline_rounded, Icons.star_rounded, 'Rating'),
          ]
        : const [
            (Icons.home_outlined, Icons.home_rounded, 'Home'),
            (Icons.people_outline, Icons.people_rounded, 'My Topics'),
            (Icons.groups_outlined, Icons.groups_rounded, 'Groups'),
            (Icons.calendar_month_outlined, Icons.calendar_month_rounded, 'Sessions'),
          ];

    Widget? fab;
    if (_admin && (_tab == 0 || _tab == 3)) {
      fab = AnimatedFab(
        icon: Icons.add,
        label: 'Add Evening Session',
        visible: _fabVisible && !_saving,
        extended: _fabExtended,
        onPressed: () => _openEveningTopicForm(),
      );
    } else if (_advisor && _tab == 2) {
      fab = AnimatedFab(
        icon: Icons.add,
        label: 'Create group',
        visible: _fabVisible && !_saving,
        extended: _fabExtended,
        onPressed: () => _editGroup(),
      );
    } else if (_advisor && _tab == 3) {
      fab = AnimatedFab(
        icon: Icons.event_available_outlined,
        label: 'Assign session',
        visible: _fabVisible && !_saving,
        extended: _fabExtended,
        onPressed: () =>
            _openAssignMorningSession(initialDate: _selectedScheduleDate),
      );
    }

    final Widget tabBody = (_admin || _advisor) && _tab == 4
        ? Column(
            children: [
              if (_saving) const LinearProgressIndicator(),
              if (_error != null)
                Padding(
                  padding: const EdgeInsets.fromLTRB(16, 8, 16, 0),
                  child: Card(
                    child: ListTile(
                      title: Text(_error!),
                      trailing: IconButton(
                        tooltip: 'Retry',
                        icon: const Icon(Icons.refresh),
                        onPressed: _reload,
                      ),
                    ),
                  ),
                ),
              Expanded(
                child: RefreshIndicator(
                  onRefresh: _reload,
                  child: StudentRatingsTab(
                    role: widget.role,
                    userId: widget.userId,
                    data: _data,
                    selectedDate: _selectedRatingDate,
                    onDateChanged: (date) {
                      setState(() => _selectedRatingDate = date);
                    },
                    onSaveRating: _savePerformanceRating,
                    fetchHistoryForStudent: _repository.fetchRatingsForStudent,
                    resolveName: _name,
                    formatDate: _date,
                  ),
                ),
              ),
            ],
          )
        : RefreshIndicator(
            onRefresh: _reload,
            child: NotificationListener<UserScrollNotification>(
              onNotification: _handleScroll,
              child: Center(
                child: ConstrainedBox(
                  constraints: const BoxConstraints(maxWidth: 720),
                  child: ListView(
                    physics: const AlwaysScrollableScrollPhysics(),
                    padding: const EdgeInsets.fromLTRB(16, 12, 16, 96),
                    children: [
                      if (_saving) const LinearProgressIndicator(),
                      if (_error != null)
                        Card(
                          child: ListTile(
                            title: Text(_error!),
                            trailing: IconButton(
                              tooltip: 'Retry',
                              icon: const Icon(Icons.refresh),
                              onPressed: _reload,
                            ),
                          ),
                        ),
                      for (final (i, item) in _content().indexed)
                        StaggerIn(
                          key: ValueKey('tab-$_tab-item-$i'),
                          index: i,
                          child: item,
                        ),
                    ],
                  ),
                ),
              ),
            ),
          );

    return Scaffold(
      appBar: AppBar(
        title: const Text('Morning Sessions'),
        actions: [
          AnimatedBellButton(
            badgeCount: unread,
            onPressed: _notifications,
          ),
          AnimatedProfileIconButton(
            icon: Icons.account_circle_outlined,
            onPressed: () => Navigator.pushNamed(context, AppRoutes.profile),
          ),
        ],
      ),
      body: AnimatedSwitcher(
        duration: disableAnimations
            ? Duration.zero
            : AppTheme.tabTransitionDuration,
        switchInCurve: Curves.easeOutCubic,
        switchOutCurve: Curves.easeInCubic,
        child: _loading
            ? KeyedSubtree(
                key: const ValueKey('workspace-loading'),
                child: _buildSkeleton(),
              )
            : TweenAnimationBuilder<double>(
                key: ValueKey('workspace-tab-$_tab'),
                tween: Tween(begin: disableAnimations ? 1.0 : 0.0, end: 1.0),
                duration: disableAnimations
                    ? Duration.zero
                    : AppTheme.tabTransitionDuration,
                curve: Curves.easeOutCubic,
                builder: (context, v, child) => Opacity(
                  opacity: v.clamp(0.0, 1.0),
                  child: Transform.translate(
                    offset: Offset((1 - v) * 20 * dir, 0),
                    child: child,
                  ),
                ),
                child: tabBody,
              ),
      ),
      floatingActionButton: fab,
      bottomNavigationBar: AnimatedNavBar(
        selectedIndex: (_admin || _advisor)
            ? _tab.clamp(0, 4)
            : _tab.clamp(0, 3),
        destinations: navDestinations,
        onSelected: (tab) {
          if (tab == _tab) return;
          setState(() {
            _previousTab = _tab;
            _tab = tab;
            _fabVisible = true;
            _fabExtended = true;
          });
        },
      ),
    );
  }
}

class _WorkspaceDetail extends StatelessWidget {
  const _WorkspaceDetail({
    required this.title,
    required this.reload,
    required this.content,
    required this.revision,
    required this.role,
    required this.userId,
    this.floating,
  });
  final String title;
  final Future<void> Function() reload;
  final List<Widget> Function() content;
  final ValueNotifier<int> revision;
  final UserRole role;
  final String userId;
  final Widget? floating;

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    if (!auth.isAuthenticated ||
        auth.role != role ||
        auth.currentUserId != userId) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This workspace is no longer available.'),
        ),
      );
    }
    return Scaffold(
      appBar: AppBar(title: Text(title)),
      floatingActionButton: floating,
      body: RefreshIndicator(
        onRefresh: reload,
        child: ValueListenableBuilder<int>(
          valueListenable: revision,
          builder: (context, _, child) => ListView(
            physics: const AlwaysScrollableScrollPhysics(),
            padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
            children: content(),
          ),
        ),
      ),
    );
  }
}

class _StatusChip extends StatelessWidget {
  const _StatusChip({
    required this.label,
    required this.backgroundColor,
    required this.textColor,
  });

  final String label;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(12),
      ),
      child: Text(
        label,
        style: TextStyle(
          color: textColor,
          fontSize: 11,
          fontWeight: FontWeight.w700,
        ),
      ),
    );
  }
}

class _AdvisorDetailsScreen extends StatefulWidget {
  const _AdvisorDetailsScreen({
    required this.advisor,
    required this.repository,
    required this.reloadWorkspace,
    required this.revision,
    required this.role,
    required this.userId,
    required this.errorFormatter,
    required this.sessionsForAdvisor,
    required this.sessionTileBuilder,
    required this.groupNameForUser,
    required this.activitiesForUser,
    required this.onScheduleSession,
  });

  final MorningRow advisor;
  final MorningRepository repository;
  final Future<void> Function() reloadWorkspace;
  final ValueNotifier<int> revision;
  final UserRole role;
  final String userId;
  final String Function(Object error) errorFormatter;
  final List<MorningRow> Function() sessionsForAdvisor;
  final Widget Function(MorningRow session) sessionTileBuilder;
  final String? Function(Object? userId) groupNameForUser;
  final List<String> Function(String userId) activitiesForUser;
  final VoidCallback onScheduleSession;

  @override
  State<_AdvisorDetailsScreen> createState() => _AdvisorDetailsScreenState();
}

class _AdvisorDetailsScreenState extends State<_AdvisorDetailsScreen> {
  List<MorningRow> _assignedUsers = const [];
  bool _loadingUsers = true;
  String? _usersError;

  String get _advisorId => widget.advisor['id']?.toString() ?? '';

  String get _advisorName {
    final fullName = (widget.advisor['full_name'] as String?)?.trim();
    if (fullName != null && fullName.isNotEmpty) return fullName;
    return widget.advisor['email']?.toString() ?? 'Advisor';
  }

  @override
  void initState() {
    super.initState();
    widget.revision.addListener(_onWorkspaceRevision);
    unawaited(_loadAssignedUsers());
  }

  @override
  void dispose() {
    widget.revision.removeListener(_onWorkspaceRevision);
    super.dispose();
  }

  void _onWorkspaceRevision() {
    if (mounted) unawaited(_loadAssignedUsers(silent: true));
  }

  Future<void> _loadAssignedUsers({bool silent = false}) async {
    if (!silent && mounted) {
      setState(() {
        _loadingUsers = true;
        _usersError = null;
      });
    }
    try {
      final rows = await widget.repository.fetchUsersForAdvisor(_advisorId);
      final seen = <Object?>{};
      final unique = <MorningRow>[];
      for (final row in rows) {
        if (seen.add(row['id'])) {
          unique.add(row);
        }
      }
      if (mounted) {
        setState(() {
          _assignedUsers = unique;
          _loadingUsers = false;
          _usersError = null;
        });
      }
    } catch (error) {
      if (mounted) {
        setState(() {
          _loadingUsers = false;
          _usersError = widget.errorFormatter(error);
        });
      }
    }
  }

  Future<void> _refreshAll() async {
    await Future.wait([widget.reloadWorkspace(), _loadAssignedUsers()]);
  }

  AppAuthProvider? _tryWatchAuth(BuildContext context) {
    try {
      return context.watch<AppAuthProvider>();
    } on ProviderNotFoundException {
      return null;
    }
  }

  @override
  Widget build(BuildContext context) {
    final auth = _tryWatchAuth(context);
    if (auth != null &&
        (!auth.isAuthenticated ||
            auth.role != widget.role ||
            auth.currentUserId != widget.userId)) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This workspace is no longer available.'),
        ),
      );
    }

    final advisorEmail = widget.advisor['email']?.toString() ?? '';
    final advisorPhone = widget.advisor['phone']?.toString() ?? '';
    final advisorActive = widget.advisor['status'] == 'active';

    return Scaffold(
      appBar: AppBar(title: Text(_advisorName)),
      floatingActionButton: FloatingActionButton.extended(
        heroTag: null,
        onPressed: widget.onScheduleSession,
        icon: const Icon(Icons.event_available_outlined),
        label: const Text('Schedule a Morning Session'),
      ),
      body: RefreshIndicator(
        onRefresh: _refreshAll,
        child: ValueListenableBuilder<int>(
          valueListenable: widget.revision,
          builder: (context, _, child) {
            final sessions = widget.sessionsForAdvisor();
            return ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 12, 16, 100),
              children: [
                Card(
                  color: AppTheme.cardSoftBlue,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Row(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        StoredAvatar(
                          radius: 28,
                          photoPath: widget.advisor['photo_url'] as String?,
                          backgroundColor: AppTheme.deepNavy,
                          child: const Icon(
                            Icons.person_outline,
                            color: Colors.white,
                          ),
                        ),
                        const SizedBox(width: 14),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                _advisorName,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (advisorEmail.isNotEmpty) ...[
                                const SizedBox(height: 4),
                                Text(
                                  advisorEmail,
                                  style: Theme.of(context).textTheme.bodyMedium,
                                ),
                              ],
                              if (advisorPhone.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  advisorPhone,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  const _StatusChip(
                                    label: 'Advisor',
                                    backgroundColor: AppTheme.cardLightBlue,
                                    textColor: AppTheme.navyBlue,
                                  ),
                                  _StatusChip(
                                    label: advisorActive ? 'Active' : 'Inactive',
                                    backgroundColor: advisorActive
                                        ? AppTheme.completedGreenBg
                                        : AppTheme.errorBg,
                                    textColor: advisorActive
                                        ? AppTheme.completedGreenText
                                        : AppTheme.errorRed,
                                  ),
                                  _StatusChip(
                                    label:
                                        '${_assignedUsers.length} ${_assignedUsers.length == 1 ? 'user' : 'users'}',
                                    backgroundColor: Colors.white,
                                    textColor: AppTheme.primaryColor,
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
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                  child: Text(
                    'Assigned Users',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (_loadingUsers)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(24),
                      child: Center(child: CircularProgressIndicator()),
                    ),
                  )
                else if (_usersError != null)
                  Card(
                    child: ListTile(
                      leading: const Icon(
                        Icons.error_outline,
                        color: AppTheme.errorRed,
                      ),
                      title: Text(_usersError!),
                      trailing: TextButton(
                        onPressed: _loadAssignedUsers,
                        child: const Text('Retry'),
                      ),
                    ),
                  )
                else if (_assignedUsers.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(20),
                      child: Row(
                        children: [
                          Icon(
                            Icons.people_outline,
                            color: AppTheme.mutedText,
                          ),
                          SizedBox(width: 12),
                          Expanded(
                            child: Text(
                              'No users are currently assigned to this Advisor.',
                            ),
                          ),
                        ],
                      ),
                    ),
                  )
                else
                  for (final user in _assignedUsers)
                    _buildAssignedUserCard(context, user),
                Padding(
                  padding: const EdgeInsets.fromLTRB(4, 16, 4, 8),
                  child: Text(
                    'Morning sessions',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                ),
                if (sessions.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text('No records yet.'),
                    ),
                  )
                else
                  ...sessions.map(widget.sessionTileBuilder),
              ],
            );
          },
        ),
      ),
    );
  }

  Widget _buildAssignedUserCard(BuildContext context, MorningRow user) {
    final fullName = (user['full_name'] as String?)?.trim();
    final displayName = (fullName != null && fullName.isNotEmpty)
        ? fullName
        : (user['email']?.toString() ?? 'User');
    final email = user['email']?.toString() ?? '';
    final phone = user['phone']?.toString() ?? '';
    final isActive = user['status'] == 'active';
    final internId = user['id']?.toString() ?? '';
    final groupName = widget.groupNameForUser(user['id']);
    final activities = widget.activitiesForUser(internId);

    return Card(
      child: ListTile(
        leading: StoredAvatar(
          photoPath: user['photo_url'] as String?,
          backgroundColor: AppTheme.cardSoftBlue,
          child: const Icon(Icons.person_outline, color: AppTheme.navyBlue),
        ),
        title: Text(
          displayName,
          style: const TextStyle(fontWeight: FontWeight.w600),
        ),
        subtitle: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (email.isNotEmpty) Text(email),
            if (phone.isNotEmpty)
              Text(phone, style: Theme.of(context).textTheme.bodySmall),
            const SizedBox(height: 4),
            Wrap(
              spacing: 8,
              runSpacing: 4,
              children: [
                _StatusChip(
                  label: isActive ? 'Active' : 'Inactive',
                  backgroundColor: isActive
                      ? AppTheme.completedGreenBg
                      : AppTheme.errorBg,
                  textColor: isActive
                      ? AppTheme.completedGreenText
                      : AppTheme.errorRed,
                ),
                if (groupName != null && groupName.isNotEmpty)
                  _StatusChip(
                    label: groupName,
                    backgroundColor: AppTheme.cardLightBlue,
                    textColor: AppTheme.navyBlue,
                  ),
              ],
            ),
            if (activities.isNotEmpty) ...[
              const SizedBox(height: 8),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 8),
                decoration: BoxDecoration(
                  color: AppTheme.cardSoftBlue,
                  borderRadius: BorderRadius.circular(10),
                ),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    const Text(
                      'Assigned Sessions & Activities',
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.navyBlue,
                      ),
                    ),
                    const SizedBox(height: 4),
                    for (final entry in activities)
                      Padding(
                        padding: const EdgeInsets.only(top: 2),
                        child: Text(
                          '• $entry',
                          style: const TextStyle(
                            fontSize: 12.5,
                            fontWeight: FontWeight.w600,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                      ),
                  ],
                ),
              ),
            ] else ...[
              const SizedBox(height: 6),
              const Text(
                'No assigned sessions or activities.',
                style: TextStyle(fontSize: 12, color: AppTheme.mutedText),
              ),
            ],
          ],
        ),
        isThreeLine: email.isNotEmpty || phone.isNotEmpty,
        trailing: Icon(
          isActive ? Icons.check_circle_outline : Icons.pause_circle_outline,
          color: isActive ? AppTheme.completedGreenText : AppTheme.mutedText,
        ),
      ),
    );
  }
}
