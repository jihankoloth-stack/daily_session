import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/screens/morning/advisor_morning_views.dart';
import 'package:mini_project/screens/morning/evening_session_form_screen.dart';
import 'package:mini_project/screens/morning/student_rating_screen.dart';
import 'package:mini_project/services/morning_push_service.dart';
import 'package:mini_project/services/morning_repository.dart';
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
    unawaited(_reload());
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

  Future<bool> _confirm(String title, String message) async =>
      await showDialog<bool>(
        context: context,
        builder: (dialog) => AlertDialog(
          title: Text(title),
          content: Text(message),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog, false),
              child: const Text('Back'),
            ),
            FilledButton(
              onPressed: () => Navigator.pop(dialog, true),
              child: const Text('Confirm'),
            ),
          ],
        ),
      ) ??
      false;

  String _date(Object? value) {
    final date = DateTime.tryParse(value?.toString() ?? '');
    return date == null
        ? 'Date unavailable'
        : MaterialLocalizations.of(context).formatMediumDate(date);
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
          sessionsForAdvisor: () => _where('sessions', 'advisor_id', id),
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
              ))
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
      _section('Overview', [
        Card(
          child: ListTile(
            leading: const Icon(Icons.people_outline, color: AppTheme.navyBlue),
            title: const Text('Active Advisors'),
            subtitle: const Text('Tap to view advisors and assigned users'),
            trailing: Text(
              '${_activeAdvisors.length}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.primaryColor,
              ),
            ),
            onTap: () => setState(() => _tab = 1),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(Icons.person_outline, color: AppTheme.navyBlue),
            title: const Text('Normal Users'),
            subtitle: Text(
              '${_people('user').where((u) => u['advisor_id'] != null).length} linked to advisors',
            ),
            trailing: Text(
              '${_people('user').length}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.primaryColor,
              ),
            ),
            onTap: () => setState(() => _tab = 1),
          ),
        ),
        Card(
          child: ListTile(
            leading: const Icon(
              Icons.calendar_month_outlined,
              color: AppTheme.navyBlue,
            ),
            title: const Text('Morning Sessions'),
            subtitle: Text(
              '${_rows('sessions').where((s) => s['status'] == 'scheduled').length} scheduled',
            ),
            trailing: Text(
              '${_rows('sessions').length}',
              style: const TextStyle(
                fontSize: 18,
                fontWeight: FontWeight.w800,
                color: AppTheme.primaryColor,
              ),
            ),
            onTap: () => setState(() => _tab = 2),
          ),
        ),
      ]),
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
      _section(
        'Morning sessions',
        _rows('sessions')
            .where((row) => row['status'] == 'scheduled')
            .take(4)
            .map(_sessionTile)
            .toList(),
      ),
  ];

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
    ];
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
        for (final assignment in assignments.take(3))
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
          _rows('sessions').map(_sessionTile).toList(),
        ),
      ];
    }
    if (!_admin && !_advisor && _tab == 3) {
      return [
        _section(
          'Morning sessions',
          _rows('sessions').map(_sessionTile).toList(),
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
    () => [
      _section('Inbox', [
        for (final row in _rows('notifications'))
          Card(
            child: ListTile(
              leading: Icon(
                row['read_at'] == null
                    ? Icons.mark_email_unread_outlined
                    : Icons.mark_email_read_outlined,
              ),
              title: Text(row['title'].toString()),
              subtitle: Text('${row['message']}\n${_date(row['created_at'])}'),
              isThreeLine: true,
              onTap: () async {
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
          ),
      ]),
    ],
  );

  @override
  Widget build(BuildContext context) {
    final unread = _rows(
      'notifications',
    ).where((row) => row['read_at'] == null).length;
    return Scaffold(
      appBar: AppBar(
        title: const Text('Morning Sessions'),
        actions: [
          IconButton(
            tooltip: 'Notifications',
            onPressed: _notifications,
            icon: Badge(
              isLabelVisible: unread > 0,
              label: Text('$unread'),
              child: const Icon(Icons.notifications_outlined),
            ),
          ),
          IconButton(
            tooltip: 'Profile',
            onPressed: () => Navigator.pushNamed(context, AppRoutes.profile),
            icon: const Icon(Icons.account_circle_outlined),
          ),
        ],
      ),
      body: _loading
          ? const Center(child: CircularProgressIndicator())
          : (_admin || _advisor) && _tab == 4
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
                  ..._content(),
                ],
              ),
            ),
      floatingActionButton: _admin && (_tab == 0 || _tab == 3)
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : () => _openEveningTopicForm(),
              icon: const Icon(Icons.add),
              label: const Text('Add Evening Session'),
            )
          : _advisor && _tab == 2
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : () => _editGroup(),
              icon: const Icon(Icons.add),
              label: const Text('Create group'),
            )
          : _advisor && _tab == 3
          ? FloatingActionButton.extended(
              onPressed: _saving
                  ? null
                  : () => _openAssignMorningSession(
                        initialDate: _selectedScheduleDate,
                      ),
              icon: const Icon(Icons.event_available_outlined),
              label: const Text('Assign session'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        backgroundColor: Colors.white,
        indicatorColor: AppTheme.cardLightBlue,
        surfaceTintColor: Colors.transparent,
        selectedIndex: (_admin || _advisor)
            ? _tab.clamp(0, 4)
            : _tab.clamp(0, 3),
        onDestinationSelected: (tab) => setState(() => _tab = tab),
        destinations: _admin
            ? const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  selectedIcon: Icon(Icons.home_rounded, color: AppTheme.deepNavy),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  selectedIcon: Icon(
                    Icons.people_rounded,
                    color: AppTheme.deepNavy,
                  ),
                  label: 'Advisors',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  selectedIcon: Icon(
                    Icons.calendar_month_rounded,
                    color: AppTheme.deepNavy,
                  ),
                  label: 'Sessions',
                ),
                NavigationDestination(
                  icon: Icon(Icons.nights_stay_outlined),
                  selectedIcon: Icon(
                    Icons.nights_stay_rounded,
                    color: AppTheme.deepNavy,
                  ),
                  label: 'Evening Session',
                ),
                NavigationDestination(
                  icon: Icon(Icons.star_outline_rounded),
                  selectedIcon: Icon(
                    Icons.star_rounded,
                    color: AppTheme.deepNavy,
                  ),
                  label: 'Rating',
                ),
              ]
            : _advisor
            ? const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  label: 'Interns',
                ),
                NavigationDestination(
                  icon: Icon(Icons.groups_outlined),
                  label: 'Groups',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  label: 'Sessions',
                ),
                NavigationDestination(
                  icon: Icon(Icons.star_outline_rounded),
                  selectedIcon: Icon(
                    Icons.star_rounded,
                    color: AppTheme.deepNavy,
                  ),
                  label: 'Rating',
                ),
              ]
            : const [
                NavigationDestination(
                  icon: Icon(Icons.home_outlined),
                  label: 'Home',
                ),
                NavigationDestination(
                  icon: Icon(Icons.people_outline),
                  label: 'My Topics',
                ),
                NavigationDestination(
                  icon: Icon(Icons.groups_outlined),
                  label: 'Groups',
                ),
                NavigationDestination(
                  icon: Icon(Icons.calendar_month_outlined),
                  label: 'Sessions',
                ),
              ],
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
    final groupName = widget.groupNameForUser(user['id']);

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
