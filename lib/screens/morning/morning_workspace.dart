import 'dart:async';

import 'package:flutter/material.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/services/morning_repository.dart';
import 'package:mini_project/widgets/stored_avatar.dart';
import 'package:provider/provider.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

const _categories = {
  'national_news': 'National News',
  'international_news': 'International News',
  'word_of_the_day': 'Word of the Day',
  'topic': 'Topic',
  'quote': 'Quote',
};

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
  Timer? _refreshTimer;
  Map<String, List<MorningRow>> _data = {};
  String? _error;
  bool _loading = true;
  bool _saving = false;
  int _tab = 0;
  int _generation = 0;
  bool get _admin => widget.role == UserRole.admin;
  bool get _advisor => widget.role == UserRole.advisor;
  List<MorningRow> _rows(String key) => _data[key] ?? const [];
  List<MorningRow> _people(String role) =>
      _rows('people').where((row) => row['role'] == role).toList();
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

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addObserver(this);
    _reload();
    _changes = _repository.watch(widget.userId).listen((_) => _queueReload());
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

  Future<bool> _save(String action, MorningRow args) async {
    if (_saving) return false;
    setState(() => _saving = true);
    _revision.value++;
    try {
      await _repository.command(action, args);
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

  Future<void> _assignInterns(Object? advisor) async {
    final existing = _where(
      'links',
      'advisor_id',
      advisor,
    ).map((row) => row['intern_id']).toSet();
    final selected = <Object?>{};
    final interns = _people('user');
    final accepted = await showDialog<bool>(
      context: context,
      builder: (dialog) => StatefulBuilder(
        builder: (context, update) => AlertDialog(
          title: const Text('Assign interns'),
          content: SizedBox(
            width: 440,
            child: interns.isEmpty
                ? const Text('There are no registered interns.')
                : ListView(
                    shrinkWrap: true,
                    children: [
                      for (final intern in interns)
                        CheckboxListTile(
                          title: Text(_name(intern['id'])),
                          subtitle: existing.contains(intern['id'])
                              ? const Text('Already assigned')
                              : null,
                          value:
                              existing.contains(intern['id']) ||
                              selected.contains(intern['id']),
                          onChanged: existing.contains(intern['id'])
                              ? null
                              : (checked) => update(() {
                                  if (checked == true) {
                                    selected.add(intern['id']);
                                  } else {
                                    selected.remove(intern['id']);
                                  }
                                }),
                        ),
                    ],
                  ),
          ),
          actions: [
            TextButton(
              onPressed: () => Navigator.pop(dialog),
              child: const Text('Cancel'),
            ),
            FilledButton(
              onPressed: selected.isEmpty
                  ? null
                  : () => Navigator.pop(dialog, true),
              child: Text('Assign ${selected.length}'),
            ),
          ],
        ),
      ),
    );
    if (accepted == true && mounted) {
      await _save('assign_interns', {
        'advisor_id': advisor,
        'intern_ids': selected.toList(),
      });
    }
  }

  Future<void> _editGroup([MorningRow? group]) async {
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

  Future<void> _setGroup(Object? intern, {Object? group}) async {
    if (group != null) {
      await _save('set_group', {'intern_id': intern, 'group_id': group});
      return;
    }
    final selected = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Move to group'),
        children: [
          SimpleDialogOption(
            onPressed: () => Navigator.pop(dialog, ''),
            child: const Text('No group'),
          ),
          for (final row in _rows('groups'))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, row['id']),
              child: Text('${row['code']} · ${row['name']}'),
            ),
        ],
      ),
    );
    if (selected != null && mounted) {
      await _save('set_group', {
        'intern_id': intern,
        'group_id': selected.isEmpty ? null : selected,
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
                    items: _categories.entries
                        .map(
                          (entry) => DropdownMenuItem(
                            value: entry.key,
                            child: Text(entry.value),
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

  Widget _person(MorningRow person, {VoidCallback? onTap, String? subtitle}) =>
      Card(
        clipBehavior: Clip.antiAlias,
        child: ListTile(
          leading: StoredAvatar(
            photoPath: person['photo_url'] as String?,
            child: const Icon(Icons.person_outline),
          ),
          title: Text(_name(person['id'])),
          subtitle: Text(subtitle ?? person['email']?.toString() ?? ''),
          trailing: onTap == null ? null : const Icon(Icons.chevron_right),
          onTap: onTap,
        ),
      );

  Future<void> _reassign(Object? advisor, Object? intern) async {
    final next = await showDialog<String>(
      context: context,
      builder: (dialog) => SimpleDialog(
        title: const Text('Reassign intern'),
        children: [
          for (final person in _people(
            'advisor',
          ).where((person) => person['id'] != advisor))
            SimpleDialogOption(
              onPressed: () => Navigator.pop(dialog, person['id']),
              child: Text(_name(person['id'])),
            ),
        ],
      ),
    );
    if (next != null && mounted) {
      await _save('reassign_intern', {
        'advisor_id': next,
        'previous_advisor_id': advisor,
        'intern_id': intern,
      });
    }
  }

  Future<void> _advisorDetails(MorningRow advisor) async {
    final id = advisor['id'];
    await _detail(
      _name(id),
      () => [
        _person(advisor),
        FilledButton.icon(
          onPressed: _saving ? null : () => _assignInterns(id),
          icon: const Icon(Icons.group_add_outlined),
          label: const Text('Assign Interns'),
        ),
        _section('Assigned interns', [
          for (final link in _where('links', 'advisor_id', id))
            ListTile(
              title: Text(_name(link['intern_id'])),
              trailing: PopupMenuButton<String>(
                onSelected: (action) async {
                  if (action == 'move') {
                    await _reassign(id, link['intern_id']);
                  } else if (await _confirm(
                    'Remove intern',
                    'Remove this intern from this advisor?',
                  )) {
                    await _save('remove_intern', {
                      'advisor_id': id,
                      'intern_id': link['intern_id'],
                    });
                  }
                },
                itemBuilder: (_) => const [
                  PopupMenuItem(value: 'move', child: Text('Reassign')),
                  PopupMenuItem(value: 'remove', child: Text('Remove')),
                ],
              ),
            ),
        ]),
        _section(
          'Morning sessions',
          _where('sessions', 'advisor_id', id).map(_sessionTile).toList(),
        ),
      ],
      floating: FloatingActionButton.extended(
        heroTag: null,
        onPressed: () => _schedule(advisor),
        icon: const Icon(Icons.event_available_outlined),
        label: const Text('Schedule a Morning Session'),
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

  Future<void> _internDetails(MorningRow person) =>
      _detail(_name(person['id']), () {
        final id = person['id'];
        final membership = _where('memberships', 'intern_id', id).firstOrNull;
        final group = _byId('groups', membership?['group_id']);
        return [
          _person(person),
          Card(
            child: ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text(
                group == null
                    ? 'No group'
                    : '${group['code']} · ${group['name']}',
              ),
              trailing: const Icon(Icons.edit_outlined),
              onTap: () => _setGroup(id),
            ),
          ),
          Card(
            child: ListTile(
              title: const Text('Assign Topic'),
              trailing: const Icon(Icons.expand_more),
              onTap: () => _assignTopic(intern: id),
            ),
          ),
          _section(
            'Individual assignments',
            _where('topics', 'intern_id', id).map(_topicTile).toList(),
          ),
        ];
      });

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
      title: Text(_categories[topic['category']] ?? 'Assignment'),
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
                      '${_categories[row['category']] ?? ''}\n${row['content']}',
                    ),
                  ),
                ),
            ]),
          ],
        ),
      ),
    );
  }

  Future<void> _groupDetails(MorningRow group) async {
    final id = group['id'];
    await _detail(
      '${group['code']} · ${group['name']}',
      () => [
        Row(
          children: [
            TextButton(
              onPressed: () => _editGroup(_byId('groups', id) ?? group),
              child: const Text('Edit group'),
            ),
            TextButton(
              onPressed: () async {
                if (await _confirm(
                  'Delete group',
                  'Delete this group and remove its memberships?',
                )) {
                  if (await _save('delete_group', {'group_id': id}) &&
                      mounted) {
                    Navigator.of(context).pop();
                  }
                }
              },
              child: const Text('Delete group'),
            ),
          ],
        ),
        _section('Group members', [
          for (final person in _people('user'))
            CheckboxListTile(
              title: Text(_name(person['id'])),
              subtitle: Text(person['email']?.toString() ?? ''),
              value: _where(
                'memberships',
                'group_id',
                id,
              ).any((row) => row['intern_id'] == person['id']),
              onChanged: _saving
                  ? null
                  : (checked) async {
                      await _save('set_group', {
                        'intern_id': person['id'],
                        'group_id': checked == true ? id : null,
                      });
                    },
            ),
        ]),
      ],
    );
  }

  List<Widget> _home() => [
    Text(switch (widget.role) {
      UserRole.admin => 'Admin Dashboard',
      UserRole.advisor => 'Advisor Dashboard',
      UserRole.user => 'Intern Dashboard',
    }, style: Theme.of(context).textTheme.headlineSmall),
    if (_admin)
      _section('Overview', [
        ListTile(
          leading: const Icon(Icons.groups_outlined),
          title: const Text('Advisors'),
          trailing: Text('${_people('advisor').length}'),
          onTap: () => setState(() => _tab = 1),
        ),
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: const Text('Interns'),
          trailing: Text('${_people('user').length}'),
          onTap: () => setState(() => _tab = 2),
        ),
      ]),
    if (_advisor) ...[
      if (_byId('people', widget.userId) case final person?)
        _person(
          person,
          subtitle: '${person['email']?.toString() ?? ''} · Advisor',
        ),
      _section('Overview', [
        ListTile(
          leading: const Icon(Icons.person_outline),
          title: const Text('Assigned interns'),
          trailing: Text('${_people('user').length}'),
          onTap: () => setState(() => _tab = 1),
        ),
        ListTile(
          leading: const Icon(Icons.groups_outlined),
          title: const Text('Groups'),
          trailing: Text('${_rows('groups').length}'),
          onTap: () => setState(() => _tab = 2),
        ),
      ]),
      _section('Assigned groups', [
        for (final group in _rows('groups'))
          Card(
            child: ListTile(
              leading: const Icon(Icons.groups_outlined),
              title: Text('${group['code']} · ${group['name']}'),
              subtitle: Text(
                '${_where('memberships', 'group_id', group['id']).length} interns',
              ),
              trailing: const Icon(Icons.chevron_right),
              onTap: () => _groupDetails(group),
            ),
          ),
      ]),
    ],
    if (!_admin && !_advisor) ...[
      if (_byId('people', widget.userId) case final person?) _person(person),
      _section(
        'My advisors',
        _people('advisor').map((row) => _person(row)).toList(),
      ),
      _section(
        'Latest assignments',
        _rows('topics').take(2).map(_topicTile).toList(),
      ),
    ],
    _section(
      'Morning sessions',
      _rows('sessions')
          .where((row) => row['status'] == 'scheduled')
          .take(4)
          .map(_sessionTile)
          .toList(),
    ),
  ];

  List<Widget> _content() {
    if (_tab == 0) return _home();
    if (_tab == 3) {
      return [
        _section(
          'Morning sessions',
          _rows('sessions').map(_sessionTile).toList(),
        ),
      ];
    }
    if (_admin && _tab == 1) {
      return [
        _section(
          'Advisors',
          _people('advisor')
              .map(
                (row) => _person(
                  row,
                  subtitle: row['status'] == 'inactive'
                      ? '${row['email']?.toString() ?? ''} · Inactive'
                      : null,
                  onTap: () => _advisorDetails(row),
                ),
              )
              .toList(),
        ),
      ];
    }
    if (_admin && _tab == 2) {
      return [
        _section('Interns', [
          for (final person in _people('user'))
            _person(
              person,
              subtitle: [
                if (_where('links', 'intern_id', person['id']).isEmpty)
                  'Unassigned',
                for (final link in _where('links', 'intern_id', person['id']))
                  _name(link['advisor_id']),
                for (final membership in _where(
                  'memberships',
                  'intern_id',
                  person['id'],
                ))
                  if (_byId('groups', membership['group_id']) case final group?)
                    group['name'].toString(),
              ].join(' · '),
            ),
        ]),
      ];
    }
    if (_advisor && _tab == 1) {
      return [
        _section(
          'My interns',
          _people('user')
              .map((row) => _person(row, onTap: () => _internDetails(row)))
              .toList(),
        ),
      ];
    }
    if (_advisor && _tab == 2) {
      return [
        _section('My groups', [
          for (final group in _rows('groups'))
            Card(
              child: ListTile(
                title: Text('${group['code']} · ${group['name']}'),
                subtitle: Text(
                  '${_where('memberships', 'group_id', group['id']).length} interns',
                ),
                trailing: const Icon(Icons.chevron_right),
                onTap: () => _groupDetails(group),
              ),
            ),
        ]),
      ];
    }
    if (_tab == 1) {
      return [
        _section(
          'Individual assignments',
          _rows('topics').map(_topicTile).toList(),
        ),
        _section('Group session assignments', [
          for (final assignment in _rows('assignments'))
            Card(
              child: ListTile(
                title: Text(assignment['group_name']?.toString() ?? ''),
                subtitle: Text(
                  '${_categories[assignment['category']] ?? ''}\n${assignment['content']}',
                ),
                trailing: Text(
                  _date(
                    _byId(
                      'sessions',
                      assignment['session_id'],
                    )?['session_date'],
                  ),
                ),
              ),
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
      floatingActionButton: _advisor && _tab == 2
          ? FloatingActionButton.extended(
              onPressed: _saving ? null : () => _editGroup(),
              icon: const Icon(Icons.add),
              label: const Text('Create group'),
            )
          : null,
      bottomNavigationBar: NavigationBar(
        selectedIndex: _tab,
        onDestinationSelected: (tab) => setState(() => _tab = tab),
        destinations: [
          const NavigationDestination(
            icon: Icon(Icons.home_outlined),
            label: 'Home',
          ),
          NavigationDestination(
            icon: const Icon(Icons.people_outline),
            label: _admin ? 'Advisors' : (_advisor ? 'Interns' : 'My Topics'),
          ),
          NavigationDestination(
            icon: const Icon(Icons.groups_outlined),
            label: _admin ? 'Interns' : 'Groups',
          ),
          const NavigationDestination(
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
