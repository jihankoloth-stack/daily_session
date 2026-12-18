import 'dart:async';

import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/services/morning_repository.dart';
import 'package:mini_project/widgets/stored_avatar.dart';
import 'package:provider/provider.dart';

class MorningActivityOption {
  const MorningActivityOption({
    required this.key,
    required this.label,
    required this.description,
    required this.icon,
  });

  final String key;
  final String label;
  final String description;
  final IconData icon;
}

class MorningActivityCatalog {
  MorningActivityCatalog._();

  static const List<MorningActivityOption> options = [
    MorningActivityOption(
      key: 'host',
      label: 'Host',
      description: 'Leads and moderates the morning session',
      icon: Icons.mic_none_rounded,
    ),
    MorningActivityOption(
      key: 'tech_related_news',
      label: 'Tech Related News',
      description: 'Presents recent technology updates and trends',
      icon: Icons.memory_rounded,
    ),
    MorningActivityOption(
      key: 'national_news',
      label: 'National News',
      description: 'Shares key national headlines and current affairs',
      icon: Icons.flag_outlined,
    ),
    MorningActivityOption(
      key: 'international_news',
      label: 'International News',
      description: 'Covers important global news stories',
      icon: Icons.public_rounded,
    ),
    MorningActivityOption(
      key: 'quote',
      label: 'Quote of the Day',
      description: 'Shares and explains an inspiring daily quote',
      icon: Icons.format_quote_rounded,
    ),
    MorningActivityOption(
      key: 'topic',
      label: 'Topic Presentation',
      description: 'Delivers a short structured presentation on a topic',
      icon: Icons.co_present_outlined,
    ),
    MorningActivityOption(
      key: 'word_of_the_day',
      label: 'Word of the Day',
      description: 'Introduces a new word with meaning and usage',
      icon: Icons.menu_book_outlined,
    ),
    MorningActivityOption(
      key: 'self_introduction',
      label: 'Self Introduction',
      description: 'Presents personal background and communication skills',
      icon: Icons.record_voice_over_outlined,
    ),
  ];

  static MorningActivityOption? byKey(String? key) {
    if (key == null || key.trim().isEmpty) return null;
    for (final option in options) {
      if (option.key == key) return option;
    }
    return null;
  }

  static String labelFor(String? key, {String fallback = 'Not assigned'}) {
    return byKey(key)?.label ?? fallback;
  }
}

class MorningActivitySelection {
  const MorningActivitySelection({required this.activity, this.notes});

  final String? activity;
  final String? notes;
}

Future<MorningActivitySelection?> showActivityPickerSheet({
  required BuildContext context,
  required String internName,
  String? currentActivity,
  String? currentNotes,
  bool allowClear = true,
}) async {
  final notesController = TextEditingController(text: currentNotes ?? '');
  try {
    return await showModalBottomSheet<MorningActivitySelection>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        String? selected = currentActivity;
        return StatefulBuilder(
          builder: (context, setModalState) {
            final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
            return Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + viewInsets),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.82,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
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
                            Icons.assignment_ind_outlined,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        const SizedBox(width: 12),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(
                                'Select Activity',
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              Text(
                                internName,
                                style: Theme.of(context).textTheme.bodySmall,
                                maxLines: 1,
                                overflow: TextOverflow.ellipsis,
                              ),
                            ],
                          ),
                        ),
                        if (allowClear && selected != null)
                          TextButton(
                            onPressed: () => Navigator.pop(
                              sheetContext,
                              const MorningActivitySelection(activity: null),
                            ),
                            child: const Text('Clear'),
                          ),
                      ],
                    ),
                    const SizedBox(height: 12),
                    TextField(
                      controller: notesController,
                      maxLength: 300,
                      decoration: const InputDecoration(
                        labelText: 'Topic / Note (optional)',
                        hintText: 'e.g., AI trends, headline summary...',
                        prefixIcon: Icon(Icons.notes_outlined),
                        counterText: '',
                      ),
                    ),
                    const SizedBox(height: 12),
                    Flexible(
                      child: ListView.separated(
                        shrinkWrap: true,
                        itemCount: MorningActivityCatalog.options.length,
                        separatorBuilder: (_, _) => const SizedBox(height: 8),
                        itemBuilder: (context, index) {
                          final option = MorningActivityCatalog.options[index];
                          final isSelected = selected == option.key;
                          return Material(
                            color: isSelected
                                ? AppTheme.cardSoftBlue
                                : Colors.white,
                            borderRadius: BorderRadius.circular(14),
                            child: InkWell(
                              borderRadius: BorderRadius.circular(14),
                              onTap: () {
                                final notes = notesController.text.trim();
                                Navigator.pop(
                                  sheetContext,
                                  MorningActivitySelection(
                                    activity: option.key,
                                    notes: notes.isEmpty ? null : notes,
                                  ),
                                );
                              },
                              child: Container(
                                padding: const EdgeInsets.symmetric(
                                  horizontal: 14,
                                  vertical: 12,
                                ),
                                decoration: BoxDecoration(
                                  borderRadius: BorderRadius.circular(14),
                                  border: Border.all(
                                    color: isSelected
                                        ? AppTheme.primaryColor
                                        : AppTheme.outline,
                                    width: isSelected ? 1.6 : 1,
                                  ),
                                ),
                                child: Row(
                                  children: [
                                    Container(
                                      width: 38,
                                      height: 38,
                                      decoration: BoxDecoration(
                                        color: isSelected
                                            ? AppTheme.primaryColor
                                            : AppTheme.cardLightBlue,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        option.icon,
                                        size: 20,
                                        color: isSelected
                                            ? Colors.white
                                            : AppTheme.navyBlue,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            option.label,
                                            style: TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                              color: isSelected
                                                  ? AppTheme.primaryColor
                                                  : AppTheme.deepNavy,
                                            ),
                                          ),
                                          const SizedBox(height: 2),
                                          Text(
                                            option.description,
                                            style: Theme.of(
                                              context,
                                            ).textTheme.bodySmall,
                                          ),
                                        ],
                                      ),
                                    ),
                                    const SizedBox(width: 8),
                                    Icon(
                                      isSelected
                                          ? Icons.check_circle_rounded
                                          : Icons.chevron_right_rounded,
                                      color: isSelected
                                          ? AppTheme.primaryColor
                                          : AppTheme.mutedText,
                                    ),
                                  ],
                                ),
                              ),
                            ),
                          );
                        },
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
  } finally {
    WidgetsBinding.instance.addPostFrameCallback(
      (_) => notesController.dispose(),
    );
  }
}

class AdvisorBadgeChip extends StatelessWidget {
  const AdvisorBadgeChip({
    super.key,
    required this.label,
    this.icon,
    this.backgroundColor = AppTheme.cardSoftBlue,
    this.textColor = AppTheme.navyBlue,
  });

  final String label;
  final IconData? icon;
  final Color backgroundColor;
  final Color textColor;

  @override
  Widget build(BuildContext context) {
    return Container(
      padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 4),
      decoration: BoxDecoration(
        color: backgroundColor,
        borderRadius: BorderRadius.circular(10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (icon != null) ...[
            Icon(icon, size: 14, color: textColor),
            const SizedBox(width: 5),
          ],
          Flexible(
            child: Text(
              label,
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: textColor,
                fontSize: 12,
                fontWeight: FontWeight.w700,
              ),
            ),
          ),
        ],
      ),
    );
  }
}

String _displayNameOf(MorningRow row) {
  final fullName = (row['full_name'] as String?)?.trim();
  if (fullName != null && fullName.isNotEmpty) return fullName;
  return (row['email'] as String?) ?? 'Intern';
}

bool _guardAdvisorAuth(BuildContext context, UserRole role, String userId) {
  try {
    final auth = context.watch<AppAuthProvider>();
    return auth.isAuthenticated &&
        auth.role == role &&
        auth.currentUserId == userId;
  } on ProviderNotFoundException {
    return true;
  }
}

class AdvisorGroupFormScreen extends StatefulWidget {
  const AdvisorGroupFormScreen({
    super.key,
    this.existingGroup,
    this.initialAssignmentDate,
    required this.interns,
    required this.initialMemberActivities,
    required this.onSave,
  });

  final MorningRow? existingGroup;
  final DateTime? initialAssignmentDate;
  final List<MorningRow> interns;
  final Map<String, MorningActivitySelection> initialMemberActivities;
  final Future<bool> Function(Map<String, dynamic> args) onSave;

  @override
  State<AdvisorGroupFormScreen> createState() => _AdvisorGroupFormScreenState();
}

class _AdvisorGroupFormScreenState extends State<AdvisorGroupFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _nameController;
  final _searchController = TextEditingController();
  late final Set<String> _selectedInternIds;
  late final Map<String, MorningActivitySelection> _memberActivities;
  DateTime? _selectedDate;
  bool _saving = false;
  String _searchQuery = '';

  @override
  void initState() {
    super.initState();
    _nameController = TextEditingController(
      text: widget.existingGroup?['name'] as String? ?? '',
    );
    _selectedDate = widget.initialAssignmentDate != null
        ? DateUtils.dateOnly(widget.initialAssignmentDate!)
        : null;
    _selectedInternIds = widget.initialMemberActivities.keys.toSet();
    _memberActivities = Map<String, MorningActivitySelection>.from(
      widget.initialMemberActivities,
    );
  }

  @override
  void dispose() {
    _nameController.dispose();
    _searchController.dispose();
    super.dispose();
  }

  Future<void> _pickActivityForIntern(MorningRow intern) async {
    final id = intern['id'] as String;
    final current = _memberActivities[id];
    final result = await showActivityPickerSheet(
      context: context,
      internName: _displayNameOf(intern),
      currentActivity: current?.activity,
      currentNotes: current?.notes,
    );
    if (result == null || !mounted) return;
    setState(() {
      _selectedInternIds.add(id);
      _memberActivities[id] = result;
    });
  }

  String _formatDateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedDate == null) return;
    setState(() => _saving = true);
    try {
      final membersPayload = _selectedInternIds.map((internId) {
        final selection = _memberActivities[internId];
        return {
          'intern_id': internId,
          if (selection?.activity != null) 'activity': selection!.activity,
          if (selection?.notes != null) 'activity_notes': selection!.notes,
        };
      }).toList();

      final ok = await widget.onSave({
        if (widget.existingGroup?['id'] != null)
          'group_id': widget.existingGroup!['id'],
        'name': _nameController.text.trim(),
        'session_date': _formatDateKey(_selectedDate!),
        'replace_members': true,
        'members': membersPayload,
      });
      if (ok && mounted) {
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingGroup != null;
    final filteredInterns = widget.interns.where((intern) {
      if (_searchQuery.isEmpty) return true;
      final q = _searchQuery.toLowerCase();
      final name = _displayNameOf(intern).toLowerCase();
      return name.contains(q);
    }).toList();

    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Group' : 'Create Group'),
        actions: [
          TextButton(
            onPressed: _saving ? null : _submit,
            child: const Text(
              'Save',
              style: TextStyle(color: Colors.white, fontSize: 15),
            ),
          ),
        ],
      ),
      body: Form(
        key: _formKey,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 100),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      'Group Details',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 12),
                    TextFormField(
                      controller: _nameController,
                      enabled: !_saving,
                      decoration: const InputDecoration(
                        labelText: 'Group Name *',
                        hintText: 'e.g., Group 1, Group 2, Group 3',
                        prefixIcon: Icon(Icons.groups_outlined),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Please enter a group name'
                          : null,
                    ),
                    const SizedBox(height: 12),
                    FormField<DateTime>(
                      initialValue: _selectedDate,
                      validator: (_) => _selectedDate == null
                          ? 'Please select an assignment date'
                          : null,
                      builder: (field) => InkWell(
                        borderRadius: BorderRadius.circular(14),
                        onTap: _saving
                            ? null
                            : () async {
                                final today = DateUtils.dateOnly(
                                  DateTime.now().toUtc().add(
                                    const Duration(hours: 5, minutes: 30),
                                  ),
                                );
                                final initial =
                                    _selectedDate != null &&
                                        !_selectedDate!.isBefore(today)
                                    ? _selectedDate!
                                    : today;
                                final firstDate =
                                    _selectedDate != null &&
                                        _selectedDate!.isBefore(today)
                                    ? _selectedDate!
                                    : today;
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: initial,
                                  firstDate: firstDate,
                                  lastDate: today.add(
                                    const Duration(days: 365),
                                  ),
                                );
                                if (picked != null && mounted) {
                                  final dateOnly = DateUtils.dateOnly(picked);
                                  setState(() => _selectedDate = dateOnly);
                                  field.didChange(dateOnly);
                                }
                              },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Assignment Date *',
                            prefixIcon: const Icon(
                              Icons.calendar_today_outlined,
                            ),
                            suffixIcon: const Icon(
                              Icons.event_available_outlined,
                            ),
                            errorText: field.errorText,
                          ),
                          child: Text(
                            _selectedDate == null
                                ? 'Select assignment date'
                                : DateFormat('d MMMM y').format(_selectedDate!),
                            style: TextStyle(
                              color: _selectedDate == null
                                  ? AppTheme.mutedText
                                  : AppTheme.deepNavy,
                              fontWeight: _selectedDate == null
                                  ? FontWeight.w400
                                  : FontWeight.w600,
                            ),
                          ),
                        ),
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 12),
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4),
              child: Row(
                children: [
                  Expanded(
                    child: Text(
                      'Select Interns (${_selectedInternIds.length}/${widget.interns.length})',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                  ),
                  if (widget.interns.isNotEmpty)
                    TextButton(
                      onPressed: _saving
                          ? null
                          : () {
                              setState(() {
                                if (_selectedInternIds.length ==
                                    widget.interns.length) {
                                  _selectedInternIds.clear();
                                } else {
                                  for (final intern in widget.interns) {
                                    _selectedInternIds.add(
                                      intern['id'] as String,
                                    );
                                  }
                                }
                              });
                            },
                      child: Text(
                        _selectedInternIds.length == widget.interns.length
                            ? 'Clear all'
                            : 'Select all',
                      ),
                    ),
                ],
              ),
            ),
            const SizedBox(height: 6),
            if (widget.interns.length > 6) ...[
              TextField(
                controller: _searchController,
                decoration: InputDecoration(
                  hintText: 'Search assigned interns...',
                  prefixIcon: const Icon(Icons.search),
                  suffixIcon: _searchQuery.isEmpty
                      ? null
                      : IconButton(
                          icon: const Icon(Icons.clear),
                          onPressed: () {
                            _searchController.clear();
                            setState(() => _searchQuery = '');
                          },
                        ),
                ),
                onChanged: (value) =>
                    setState(() => _searchQuery = value.trim()),
              ),
              const SizedBox(height: 10),
            ],
            if (widget.interns.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text(
                    'No interns are currently assigned to you. Interns who choose you during signup will appear here automatically.',
                  ),
                ),
              )
            else if (filteredInterns.isEmpty)
              const Card(
                child: Padding(
                  padding: EdgeInsets.all(18),
                  child: Text('No interns match your search.'),
                ),
              )
            else
              for (final intern in filteredInterns) ...[
                Builder(
                  builder: (context) {
                    final id = intern['id'] as String;
                    final selected = _selectedInternIds.contains(id);
                    final selection = _memberActivities[id];
                    final option = MorningActivityCatalog.byKey(
                      selection?.activity,
                    );
                    return Card(
                      color: selected ? AppTheme.cardSoftBlue : Colors.white,
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 10,
                        ),
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            InkWell(
                              borderRadius: BorderRadius.circular(12),
                              onTap: _saving
                                  ? null
                                  : () {
                                      setState(() {
                                        if (selected) {
                                          _selectedInternIds.remove(id);
                                        } else {
                                          _selectedInternIds.add(id);
                                        }
                                      });
                                    },
                              child: Row(
                                children: [
                                  Checkbox(
                                    value: selected,
                                    onChanged: _saving
                                        ? null
                                        : (checked) {
                                            setState(() {
                                              if (checked == true) {
                                                _selectedInternIds.add(id);
                                              } else {
                                                _selectedInternIds.remove(id);
                                              }
                                            });
                                          },
                                  ),
                                  StoredAvatar(
                                    radius: 18,
                                    photoPath: intern['photo_url'] as String?,
                                    backgroundColor: AppTheme.cardLightBlue,
                                    child: const Icon(
                                      Icons.person_outline,
                                      size: 18,
                                      color: AppTheme.navyBlue,
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: Text(
                                      _displayNameOf(intern),
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        color: AppTheme.deepNavy,
                                      ),
                                    ),
                                  ),
                                ],
                              ),
                            ),
                            if (selected) ...[
                              const SizedBox(height: 8),
                              Padding(
                                padding: const EdgeInsets.only(left: 12),
                                child: InkWell(
                                  borderRadius: BorderRadius.circular(10),
                                  onTap: _saving
                                      ? null
                                      : () => _pickActivityForIntern(intern),
                                  child: Container(
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 12,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: Colors.white,
                                      borderRadius: BorderRadius.circular(10),
                                      border: Border.all(
                                        color: option != null
                                            ? AppTheme.primaryColor
                                            : AppTheme.outline,
                                      ),
                                    ),
                                    child: Row(
                                      children: [
                                        Icon(
                                          option?.icon ??
                                              Icons.add_task_outlined,
                                          size: 18,
                                          color: option != null
                                              ? AppTheme.primaryColor
                                              : AppTheme.mutedText,
                                        ),
                                        const SizedBox(width: 8),
                                        Expanded(
                                          child: Text(
                                            option != null
                                                ? option.label
                                                : 'Select Morning Activity (optional)',
                                            style: TextStyle(
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                              color: option != null
                                                  ? AppTheme.primaryColor
                                                  : AppTheme.mutedText,
                                            ),
                                          ),
                                        ),
                                        const Icon(
                                          Icons.keyboard_arrow_down_rounded,
                                          size: 20,
                                          color: AppTheme.mutedText,
                                        ),
                                      ],
                                    ),
                                  ),
                                ),
                              ),
                            ],
                          ],
                        ),
                      ),
                    );
                  },
                ),
              ],
          ],
        ),
      ),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 14),
          child: ElevatedButton.icon(
            onPressed: _saving ? null : _submit,
            icon: _saving
                ? const SizedBox(
                    width: 18,
                    height: 18,
                    child: CircularProgressIndicator(
                      strokeWidth: 2,
                      color: Colors.white,
                    ),
                  )
                : const Icon(Icons.check_rounded),
            label: Text(
              _saving
                  ? 'Saving Group...'
                  : (isEdit ? 'Save Group Changes' : 'Create Group'),
            ),
          ),
        ),
      ),
    );
  }
}

class AdvisorGroupDetailsScreen extends StatefulWidget {
  const AdvisorGroupDetailsScreen({
    super.key,
    required this.groupId,
    required this.initialGroup,
    required this.revision,
    required this.role,
    required this.userId,
    required this.reloadWorkspace,
    required this.runCommand,
    required this.confirmAction,
    required this.getGroupById,
    this.getAssignedDateForGroup,
    required this.getAssignedInterns,
    required this.getMembershipsForGroup,
    required this.getInternById,
    required this.onAssignSession,
    this.readOnly = false,
  });

  final String groupId;
  final MorningRow initialGroup;
  final ValueNotifier<int> revision;
  final UserRole role;
  final String userId;
  final Future<void> Function() reloadWorkspace;
  final Future<bool> Function(String action, MorningRow args) runCommand;
  final Future<bool> Function(String title, String message) confirmAction;
  final MorningRow? Function(String id) getGroupById;
  final DateTime? Function(String groupId)? getAssignedDateForGroup;
  final List<MorningRow> Function() getAssignedInterns;
  final List<MorningRow> Function(String groupId) getMembershipsForGroup;
  final MorningRow? Function(String internId) getInternById;
  final Future<void> Function(MorningRow group) onAssignSession;
  final bool readOnly;

  @override
  State<AdvisorGroupDetailsScreen> createState() =>
      _AdvisorGroupDetailsScreenState();
}

class _AdvisorGroupDetailsScreenState extends State<AdvisorGroupDetailsScreen> {
  Future<void> _openEditGroup(MorningRow currentGroup) async {
    final memberships = widget.getMembershipsForGroup(widget.groupId);
    final initialActivities = <String, MorningActivitySelection>{
      for (final m in memberships)
        if (m['intern_id'] is String)
          m['intern_id'] as String: MorningActivitySelection(
            activity: m['activity'] as String?,
            notes: m['activity_notes'] as String?,
          ),
    };
    await Navigator.of(context).push<bool>(
      MaterialPageRoute<bool>(
        builder: (_) => AdvisorGroupFormScreen(
          existingGroup: currentGroup,
          initialAssignmentDate: widget.getAssignedDateForGroup?.call(
            widget.groupId,
          ),
          interns: widget.getAssignedInterns(),
          initialMemberActivities: initialActivities,
          onSave: (args) => widget.runCommand('save_group', args),
        ),
      ),
    );
  }

  Future<void> _selectActivityForMember({
    required MorningRow membership,
    required MorningRow intern,
  }) async {
    final internId = intern['id'] as String;
    final result = await showActivityPickerSheet(
      context: context,
      internName: _displayNameOf(intern),
      currentActivity: membership['activity'] as String?,
      currentNotes: membership['activity_notes'] as String?,
    );
    if (result == null || !mounted) return;
    await widget.runCommand('set_member_activity', {
      'group_id': widget.groupId,
      'intern_id': internId,
      'activity': result.activity,
      'activity_notes': result.notes,
    });
  }

  Future<void> _addMemberToGroup(List<MorningRow> availableInterns) async {
    if (availableInterns.isEmpty) {
      ScaffoldMessenger.of(context).showSnackBar(
        const SnackBar(
          content: Text('All assigned interns are already in this group.'),
        ),
      );
      return;
    }
    final picked = await showModalBottomSheet<MorningRow>(
      context: context,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) => ListView(
        shrinkWrap: true,
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 20),
        children: [
          Padding(
            padding: const EdgeInsets.only(bottom: 10),
            child: Text(
              'Add Intern to Group',
              style: Theme.of(sheetContext).textTheme.titleLarge,
            ),
          ),
          for (final intern in availableInterns)
            Card(
              child: ListTile(
                leading: StoredAvatar(
                  photoPath: intern['photo_url'] as String?,
                  backgroundColor: AppTheme.cardLightBlue,
                  child: const Icon(
                    Icons.person_outline,
                    color: AppTheme.navyBlue,
                  ),
                ),
                title: Text(_displayNameOf(intern)),
                trailing: const Icon(Icons.add_circle_outline),
                onTap: () => Navigator.pop(sheetContext, intern),
              ),
            ),
        ],
      ),
    );
    if (picked == null || !mounted) return;
    final selection = await showActivityPickerSheet(
      context: context,
      internName: _displayNameOf(picked),
      allowClear: false,
    );
    if (!mounted) return;
    await widget.runCommand('set_member_activity', {
      'group_id': widget.groupId,
      'intern_id': picked['id'],
      'activity': selection?.activity,
      'activity_notes': selection?.notes,
    });
  }

  Future<void> _removeMember(MorningRow intern) async {
    final ok = await widget.confirmAction(
      'Remove intern from group',
      'Remove ${_displayNameOf(intern)} from this group?',
    );
    if (!ok || !mounted) return;
    await widget.runCommand('remove_group_member', {
      'group_id': widget.groupId,
      'intern_id': intern['id'],
    });
  }

  @override
  Widget build(BuildContext context) {
    if (!_guardAdvisorAuth(context, widget.role, widget.userId)) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This workspace is no longer available.'),
        ),
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: widget.revision,
      builder: (context, _, _) {
        final group = widget.getGroupById(widget.groupId) ?? widget.initialGroup;
        final groupName = group['name']?.toString() ?? 'Group';
        final groupCode = group['code']?.toString() ?? '';
        final dayLabel = (group['day_label'] as String?)?.trim();
        final memberships = widget.getMembershipsForGroup(widget.groupId);
        final allInterns = widget.getAssignedInterns();

        final memberEntries = <({MorningRow membership, MorningRow intern})>[];
        final memberIds = <String>{};
        for (final m in memberships) {
          final internId = m['intern_id']?.toString() ?? '';
          final intern = widget.getInternById(internId);
          if (intern != null) {
            memberEntries.add((membership: m, intern: intern));
            memberIds.add(internId);
          }
        }
        memberEntries.sort(
          (a, b) => _displayNameOf(
            a.intern,
          ).toLowerCase().compareTo(_displayNameOf(b.intern).toLowerCase()),
        );

        final availableToAdd = allInterns
            .where((row) => !memberIds.contains(row['id']?.toString()))
            .toList();
        final assignedActivitiesCount = memberEntries
            .where((entry) => entry.membership['activity'] != null)
            .length;
        final assignedDate = widget.getAssignedDateForGroup?.call(
          widget.groupId,
        );
        final assignedDateLabel = assignedDate != null
            ? 'Assigned Date: ${DateFormat('d MMMM y').format(assignedDate)}'
            : 'Date not scheduled';

        return Scaffold(
          appBar: AppBar(
            title: Text(groupName),
            actions: widget.readOnly
                ? null
                : [
                    IconButton(
                      tooltip: 'Edit Group',
                      icon: const Icon(Icons.edit_outlined),
                      onPressed: () => _openEditGroup(group),
                    ),
                    IconButton(
                      tooltip: 'Delete Group',
                      icon: const Icon(Icons.delete_outline),
                      onPressed: () async {
                        final ok = await widget.confirmAction(
                          'Delete group',
                          'Delete "$groupName" and remove its memberships?',
                        );
                        if (!ok || !mounted) return;
                        if (await widget.runCommand('delete_group', {
                              'group_id': widget.groupId,
                            }) &&
                            context.mounted) {
                          Navigator.of(context).pop();
                        }
                      },
                    ),
                  ],
          ),
          floatingActionButton: widget.readOnly || memberEntries.isEmpty
              ? null
              : FloatingActionButton.extended(
                  onPressed: () => widget.onAssignSession(group),
                  icon: const Icon(Icons.event_available_outlined),
                  label: const Text('Assign Session'),
                ),
          body: RefreshIndicator(
            onRefresh: widget.reloadWorkspace,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 100),
              children: [
                Card(
                  color: AppTheme.navyBlue,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Container(
                              width: 46,
                              height: 46,
                              decoration: BoxDecoration(
                                color: Colors.white.withValues(alpha: 0.14),
                                borderRadius: BorderRadius.circular(14),
                              ),
                              child: const Icon(
                                Icons.groups_rounded,
                                color: Colors.white,
                                size: 26,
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
                                      color: Colors.white,
                                      fontSize: 21,
                                      fontWeight: FontWeight.w800,
                                    ),
                                  ),
                                  const SizedBox(height: 6),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      if (groupCode.isNotEmpty)
                                        AdvisorBadgeChip(
                                          label: groupCode,
                                          backgroundColor: Colors.white
                                              .withValues(alpha: 0.18),
                                          textColor: Colors.white,
                                        ),
                                      if (dayLabel != null &&
                                          dayLabel.isNotEmpty)
                                        AdvisorBadgeChip(
                                          label: dayLabel,
                                          icon: Icons.today_outlined,
                                          backgroundColor:
                                              AppTheme.cardLightBlue,
                                          textColor: AppTheme.deepNavy,
                                        ),
                                    ],
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                        const SizedBox(height: 16),
                        Wrap(
                          spacing: 10,
                          runSpacing: 8,
                          children: [
                            AdvisorBadgeChip(
                              label: assignedDateLabel,
                              icon: Icons.calendar_today_outlined,
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.16,
                              ),
                              textColor: Colors.white,
                            ),
                            AdvisorBadgeChip(
                              label:
                                  '${memberEntries.length} ${memberEntries.length == 1 ? 'Intern' : 'Interns'}',
                              icon: Icons.people_outline,
                              backgroundColor: Colors.white,
                              textColor: AppTheme.deepNavy,
                            ),
                            AdvisorBadgeChip(
                              label:
                                  '$assignedActivitiesCount/${memberEntries.length} Activities Set',
                              icon: Icons.task_alt_outlined,
                              backgroundColor:
                                  assignedActivitiesCount ==
                                          memberEntries.length &&
                                      memberEntries.isNotEmpty
                                  ? AppTheme.completedGreenBg
                                  : AppTheme.cardSoftBlue,
                              textColor:
                                  assignedActivitiesCount ==
                                          memberEntries.length &&
                                      memberEntries.isNotEmpty
                                  ? AppTheme.completedGreenText
                                  : AppTheme.primaryColor,
                            ),
                          ],
                        ),
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Group Interns & Activities',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 2),
                          Text(
                            widget.readOnly
                                ? 'Read-only overview of interns and their assigned activities.'
                                : 'Tap an intern to assign or update their Morning Session activity.',
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                    if (!widget.readOnly) ...[
                      const SizedBox(width: 8),
                      OutlinedButton.icon(
                        onPressed: () => _addMemberToGroup(availableToAdd),
                        icon: const Icon(
                          Icons.person_add_alt_1_outlined,
                          size: 18,
                        ),
                        label: const Text('Add'),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 10),
                if (memberEntries.isEmpty)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(22),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.group_add_outlined,
                            size: 40,
                            color: AppTheme.primaryColor,
                          ),
                          const SizedBox(height: 10),
                          Text(
                            'No interns in this group yet',
                            style: Theme.of(context).textTheme.titleMedium,
                          ),
                          const SizedBox(height: 6),
                          Text(
                            widget.readOnly
                                ? 'Use the Groups tab to add interns and assign activities.'
                                : 'Add interns from your assigned list and assign a Morning Session activity to each.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                          if (!widget.readOnly) ...[
                            const SizedBox(height: 14),
                            ElevatedButton.icon(
                              onPressed: () => _openEditGroup(group),
                              icon: const Icon(Icons.group_add_outlined),
                              label: const Text('Add Interns to Group'),
                            ),
                          ],
                        ],
                      ),
                    ),
                  )
                else
                  for (final entry in memberEntries)
                    _buildMemberActivityCard(
                      context: context,
                      membership: entry.membership,
                      intern: entry.intern,
                    ),
              ],
            ),
          ),
        );
      },
    );
  }

  Widget _buildMemberActivityCard({
    required BuildContext context,
    required MorningRow membership,
    required MorningRow intern,
  }) {
    final activityKey = membership['activity'] as String?;
    final option = MorningActivityCatalog.byKey(activityKey);
    final notes = (membership['activity_notes'] as String?)?.trim();
    final name = _displayNameOf(intern);

    return Card(
      clipBehavior: Clip.antiAlias,
      child: InkWell(
        onTap: widget.readOnly
            ? null
            : () => _selectActivityForMember(
                membership: membership,
                intern: intern,
              ),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  StoredAvatar(
                    photoPath: intern['photo_url'] as String?,
                    backgroundColor: AppTheme.cardLightBlue,
                    child: const Icon(
                      Icons.person_outline,
                      color: AppTheme.navyBlue,
                    ),
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      name,
                      style: const TextStyle(
                        fontSize: 16,
                        fontWeight: FontWeight.w700,
                        color: AppTheme.deepNavy,
                      ),
                    ),
                  ),
                  if (!widget.readOnly)
                    PopupMenuButton<String>(
                      tooltip: 'Member options',
                      onSelected: (action) {
                        if (action == 'activity') {
                          _selectActivityForMember(
                            membership: membership,
                            intern: intern,
                          );
                        } else if (action == 'remove') {
                          _removeMember(intern);
                        }
                      },
                      itemBuilder: (context) => const [
                        PopupMenuItem(
                          value: 'activity',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(Icons.assignment_outlined),
                            title: Text('Change Activity'),
                          ),
                        ),
                        PopupMenuItem(
                          value: 'remove',
                          child: ListTile(
                            dense: true,
                            contentPadding: EdgeInsets.zero,
                            leading: Icon(
                              Icons.person_remove_outlined,
                              color: AppTheme.errorRed,
                            ),
                            title: Text(
                              'Remove from Group',
                              style: TextStyle(color: AppTheme.errorRed),
                            ),
                          ),
                        ),
                      ],
                    ),
                ],
              ),
              const SizedBox(height: 10),
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 12,
                  vertical: 10,
                ),
                decoration: BoxDecoration(
                  color: option != null
                      ? AppTheme.cardSoftBlue
                      : AppTheme.backgroundColor,
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(
                    color: option != null
                        ? AppTheme.primaryColor.withValues(alpha: 0.35)
                        : AppTheme.outline,
                  ),
                ),
                child: Row(
                  children: [
                    Icon(
                      option?.icon ??
                          (widget.readOnly
                              ? Icons.assignment_outlined
                              : Icons.touch_app_outlined),
                      size: 18,
                      color: option != null
                          ? AppTheme.primaryColor
                          : AppTheme.mutedText,
                    ),
                    const SizedBox(width: 8),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            option != null
                                ? option.label
                                : (widget.readOnly
                                      ? 'Activity not assigned yet'
                                      : 'Tap to select Morning Session activity'),
                            style: TextStyle(
                              fontWeight: FontWeight.w700,
                              fontSize: 14,
                              color: option != null
                                  ? AppTheme.primaryColor
                                  : AppTheme.mutedText,
                            ),
                          ),
                          if (notes != null && notes.isNotEmpty) ...[
                            const SizedBox(height: 2),
                            Text(
                              notes,
                              style: Theme.of(context).textTheme.bodySmall,
                            ),
                          ],
                        ],
                      ),
                    ),
                    if (!widget.readOnly) ...[
                      Text(
                        option != null ? 'Change' : 'Select',
                        style: const TextStyle(
                          fontSize: 12,
                          fontWeight: FontWeight.w700,
                          color: AppTheme.primaryColor,
                        ),
                      ),
                      const SizedBox(width: 2),
                      const Icon(
                        Icons.chevron_right_rounded,
                        size: 18,
                        color: AppTheme.primaryColor,
                      ),
                    ],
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

class AdvisorInternDetailsScreen extends StatelessWidget {
  const AdvisorInternDetailsScreen({
    super.key,
    required this.intern,
    required this.revision,
    required this.role,
    required this.userId,
    required this.reloadWorkspace,
    required this.runCommand,
    required this.getMembershipsForIntern,
    required this.getGroupById,
    required this.getTopicsForIntern,
    required this.formatDate,
    required this.onAssignStandaloneActivity,
    required this.onOpenGroup,
  });

  final MorningRow intern;
  final ValueNotifier<int> revision;
  final UserRole role;
  final String userId;
  final Future<void> Function() reloadWorkspace;
  final Future<bool> Function(String action, MorningRow args) runCommand;
  final List<MorningRow> Function(String internId) getMembershipsForIntern;
  final MorningRow? Function(String groupId) getGroupById;
  final List<MorningRow> Function(String internId) getTopicsForIntern;
  final String Function(Object? value) formatDate;
  final Future<void> Function(MorningRow intern) onAssignStandaloneActivity;
  final Future<void> Function(MorningRow group) onOpenGroup;

  @override
  Widget build(BuildContext context) {
    if (!_guardAdvisorAuth(context, role, userId)) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This workspace is no longer available.'),
        ),
      );
    }

    final internId = intern['id'] as String;
    final internName = _displayNameOf(intern);
    final phone = (intern['phone'] as String?) ?? '';
    final isActive = (intern['status'] as String? ?? 'active') == 'active';

    return ValueListenableBuilder<int>(
      valueListenable: revision,
      builder: (context, _, _) {
        final memberships = getMembershipsForIntern(internId);
        final topics = getTopicsForIntern(internId);

        final groupAssignedActivities = <({
          MorningRow membership,
          MorningRow? group,
          MorningActivityOption option,
        })>[];
        for (final m in memberships) {
          final option = MorningActivityCatalog.byKey(m['activity'] as String?);
          if (option != null) {
            groupAssignedActivities.add((
              membership: m,
              group: getGroupById(m['group_id']?.toString() ?? ''),
              option: option,
            ));
          }
        }

        final totalActivityCards =
            groupAssignedActivities.length + topics.length;

        return Scaffold(
          appBar: AppBar(title: Text(internName)),
          body: RefreshIndicator(
            onRefresh: reloadWorkspace,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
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
                          photoPath: intern['photo_url'] as String?,
                          backgroundColor: AppTheme.navyBlue,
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
                                internName,
                                style: Theme.of(context).textTheme.titleLarge,
                              ),
                              if (phone.isNotEmpty) ...[
                                const SizedBox(height: 2),
                                Text(
                                  phone,
                                  style: Theme.of(context).textTheme.bodySmall,
                                ),
                              ],
                              const SizedBox(height: 8),
                              Wrap(
                                spacing: 8,
                                runSpacing: 6,
                                children: [
                                  AdvisorBadgeChip(
                                    label: isActive ? 'Active' : 'Inactive',
                                    backgroundColor: isActive
                                        ? AppTheme.completedGreenBg
                                        : AppTheme.errorBg,
                                    textColor: isActive
                                        ? AppTheme.completedGreenText
                                        : AppTheme.errorRed,
                                  ),
                                  AdvisorBadgeChip(
                                    label:
                                        '${memberships.length} ${memberships.length == 1 ? 'Group' : 'Groups'}',
                                    icon: Icons.groups_outlined,
                                    backgroundColor: Colors.white,
                                    textColor: AppTheme.navyBlue,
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
                const SizedBox(height: 16),
                Text('Groups', style: Theme.of(context).textTheme.titleMedium),
                const SizedBox(height: 8),
                if (memberships.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(16),
                      child: Text('Not added to any group yet.'),
                    ),
                  )
                else
                  for (final m in memberships)
                    Builder(
                      builder: (context) {
                        final group = getGroupById(
                          m['group_id']?.toString() ?? '',
                        );
                        if (group == null) return const SizedBox.shrink();
                        final dayLabel =
                            (group['day_label'] as String?)?.trim();
                        final activityOption = MorningActivityCatalog.byKey(
                          m['activity'] as String?,
                        );
                        return Card(
                          clipBehavior: Clip.antiAlias,
                          child: ListTile(
                            leading: Container(
                              width: 40,
                              height: 40,
                              decoration: BoxDecoration(
                                color: AppTheme.cardSoftBlue,
                                borderRadius: BorderRadius.circular(10),
                              ),
                              child: const Icon(
                                Icons.groups_outlined,
                                color: AppTheme.primaryColor,
                              ),
                            ),
                            title: Text(
                              group['name']?.toString() ?? 'Group',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                              ),
                            ),
                            subtitle: Text(
                              [
                                if (dayLabel != null && dayLabel.isNotEmpty)
                                  dayLabel,
                                if (activityOption != null)
                                  activityOption.label
                                else
                                  'Activity not assigned yet',
                              ].join(' · '),
                            ),
                            trailing: const Icon(Icons.chevron_right),
                            onTap: () => onOpenGroup(group),
                          ),
                        );
                      },
                    ),
                const SizedBox(height: 16),
                Row(
                  children: [
                    Expanded(
                      child: Text(
                        'Individual Assignments',
                        style: Theme.of(context).textTheme.titleMedium,
                      ),
                    ),
                    TextButton.icon(
                      onPressed: () => onAssignStandaloneActivity(intern),
                      icon: const Icon(Icons.add_rounded, size: 18),
                      label: const Text('Add Activity'),
                    ),
                  ],
                ),
                const SizedBox(height: 6),
                if (totalActivityCards == 0)
                  Card(
                    child: Padding(
                      padding: const EdgeInsets.all(18),
                      child: Column(
                        children: [
                          const Icon(
                            Icons.assignment_outlined,
                            size: 32,
                            color: AppTheme.mutedText,
                          ),
                          const SizedBox(height: 8),
                          const Text(
                            'No individual activities assigned yet.',
                            style: TextStyle(fontWeight: FontWeight.w600),
                          ),
                          const SizedBox(height: 4),
                          Text(
                            'Assign an activity inside a group or add one directly here.',
                            textAlign: TextAlign.center,
                            style: Theme.of(context).textTheme.bodySmall,
                          ),
                        ],
                      ),
                    ),
                  )
                else ...[
                  for (final entry in groupAssignedActivities)
                    Card(
                      child: ListTile(
                        leading: Container(
                          width: 42,
                          height: 42,
                          decoration: BoxDecoration(
                            color: AppTheme.cardSoftBlue,
                            borderRadius: BorderRadius.circular(12),
                          ),
                          child: Icon(
                            entry.option.icon,
                            color: AppTheme.primaryColor,
                          ),
                        ),
                        title: Text(
                          entry.option.label,
                          style: const TextStyle(
                            fontWeight: FontWeight.w700,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        subtitle: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            if ((entry.membership['activity_notes'] as String? ??
                                    '')
                                .trim()
                                .isNotEmpty)
                              Text(
                                (entry.membership['activity_notes'] as String)
                                    .trim(),
                              ),
                            const SizedBox(height: 4),
                            if (entry.group != null)
                              AdvisorBadgeChip(
                                label:
                                    entry.group!['day_label'] != null &&
                                        (entry.group!['day_label'] as String)
                                            .trim()
                                            .isNotEmpty
                                    ? '${entry.group!['name']} · ${entry.group!['day_label']}'
                                    : '${entry.group!['name']}',
                                icon: Icons.groups_outlined,
                              ),
                          ],
                        ),
                        trailing: entry.group == null
                            ? null
                            : const Icon(Icons.chevron_right),
                        onTap: entry.group == null
                            ? null
                            : () => onOpenGroup(entry.group!),
                      ),
                    ),
                  for (final topic in topics)
                    Builder(
                      builder: (context) {
                        final cat = MorningActivityCatalog.byKey(
                          topic['category'] as String?,
                        );
                        return Card(
                          child: ListTile(
                            leading: Container(
                              width: 42,
                              height: 42,
                              decoration: BoxDecoration(
                                color: AppTheme.cardLightBlue,
                                borderRadius: BorderRadius.circular(12),
                              ),
                              child: Icon(
                                cat?.icon ?? Icons.assignment_outlined,
                                color: AppTheme.navyBlue,
                              ),
                            ),
                            title: Text(
                              cat?.label ?? 'Assigned Activity',
                              style: const TextStyle(
                                fontWeight: FontWeight.w700,
                                color: AppTheme.deepNavy,
                              ),
                            ),
                            subtitle: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                if ((topic['content']?.toString() ?? '')
                                    .isNotEmpty)
                                  Text(topic['content'].toString()),
                                if (topic['created_at'] != null)
                                  Text(
                                    formatDate(topic['created_at']),
                                    style: Theme.of(
                                      context,
                                    ).textTheme.bodySmall,
                                  ),
                              ],
                            ),
                            trailing: IconButton(
                              tooltip: 'Remove assignment',
                              icon: const Icon(
                                Icons.delete_outline,
                                size: 20,
                                color: AppTheme.mutedText,
                              ),
                              onPressed: () => runCommand('delete_topic', {
                                'topic_id': topic['id'],
                              }),
                            ),
                          ),
                        );
                      },
                    ),
                ],
              ],
            ),
          ),
        );
      },
    );
  }
}

Future<void> showAssignMorningSessionSheet({
  required BuildContext context,
  required List<MorningRow> groups,
  required List<MorningRow> scheduledSessions,
  required List<MorningRow> Function(String groupId) getMembershipsForGroup,
  required MorningRow? Function(String internId) getInternById,
  required Future<bool> Function(String action, MorningRow args) runCommand,
  MorningRow? initialGroup,
  MorningRow? initialSession,
  DateTime? initialDate,
}) async {
  final eligibleGroups = groups
      .where((g) => getMembershipsForGroup(g['id'] as String).isNotEmpty)
      .toList();
  if (eligibleGroups.isEmpty) {
    ScaffoldMessenger.of(context).showSnackBar(
      const SnackBar(
        content: Text(
          'Create a group and add at least one intern before assigning a Morning Session.',
        ),
      ),
    );
    return;
  }

  final now = DateUtils.dateOnly(
    DateTime.now().toUtc().add(const Duration(hours: 5, minutes: 30)),
  );
  String selectedGroupId =
      initialGroup?['id'] as String? ??
      (eligibleGroups.first['id'] as String);
  String? selectedSessionId = initialSession?['id'] as String?;
  DateTime selectedDate =
      DateTime.tryParse(initialSession?['session_date']?.toString() ?? '') ??
      (initialDate != null ? DateUtils.dateOnly(initialDate) : now);
  final dayController = TextEditingController(
    text:
        (initialSession?['day_label'] as String?) ??
        (initialGroup?['day_label'] as String?) ??
        '',
  );
  final notesController = TextEditingController();
  final activityOverrides = <String, MorningActivitySelection>{};

  try {
    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        var saving = false;
        return StatefulBuilder(
          builder: (context, setModalState) {
            final viewInsets = MediaQuery.viewInsetsOf(context).bottom;
            final memberships = getMembershipsForGroup(selectedGroupId);
            final selectedGroup = eligibleGroups.firstWhere(
              (g) => g['id'] == selectedGroupId,
              orElse: () => eligibleGroups.first,
            );
            final dateText = MaterialLocalizations.of(
              context,
            ).formatMediumDate(selectedDate);

            return Padding(
              padding: EdgeInsets.fromLTRB(20, 4, 20, 16 + viewInsets),
              child: ConstrainedBox(
                constraints: BoxConstraints(
                  maxHeight: MediaQuery.sizeOf(context).height * 0.86,
                ),
                child: Column(
                  mainAxisSize: MainAxisSize.min,
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Assign Morning Session',
                      style: Theme.of(context).textTheme.titleLarge,
                    ),
                    const SizedBox(height: 4),
                    Text(
                      'Select a group and date to publish the Morning Session with each intern\'s assigned activity.',
                      style: Theme.of(context).textTheme.bodySmall,
                    ),
                    const SizedBox(height: 14),
                    Flexible(
                      child: SingleChildScrollView(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.stretch,
                          children: [
                            DropdownButtonFormField<String>(
                              initialValue: selectedGroupId,
                              isExpanded: true,
                              decoration: const InputDecoration(
                                labelText: 'Group',
                                prefixIcon: Icon(Icons.groups_outlined),
                              ),
                              items: [
                                for (final g in eligibleGroups)
                                  DropdownMenuItem(
                                    value: g['id'] as String,
                                    child: Text(
                                      (g['day_label'] as String?)?.isNotEmpty ==
                                              true
                                          ? '${g['name']} · ${g['day_label']}'
                                          : '${g['name']}',
                                    ),
                                  ),
                              ],
                              onChanged: saving
                                  ? null
                                  : (value) {
                                      if (value == null) return;
                                      final g = eligibleGroups.firstWhere(
                                        (row) => row['id'] == value,
                                      );
                                      setModalState(() {
                                        selectedGroupId = value;
                                        if (dayController.text.trim().isEmpty &&
                                            (g['day_label'] as String?)
                                                    ?.isNotEmpty ==
                                                true) {
                                          dayController.text =
                                              g['day_label'] as String;
                                        }
                                      });
                                    },
                            ),
                            const SizedBox(height: 12),
                            if (initialSession == null)
                              InkWell(
                                borderRadius: BorderRadius.circular(12),
                                onTap: saving
                                    ? null
                                    : () async {
                                        final picked = await showDatePicker(
                                          context: context,
                                          initialDate: selectedDate.isBefore(now)
                                              ? now
                                              : selectedDate,
                                          firstDate: now,
                                          lastDate: DateTime(
                                            now.year + 5,
                                            12,
                                            31,
                                          ),
                                        );
                                        if (picked != null) {
                                          setModalState(() {
                                            selectedDate = picked;
                                            selectedSessionId = null;
                                          });
                                        }
                                      },
                                child: InputDecorator(
                                  decoration: const InputDecoration(
                                    labelText: 'Session Date',
                                    prefixIcon: Icon(
                                      Icons.calendar_today_outlined,
                                    ),
                                    suffixIcon: Icon(Icons.edit_calendar),
                                  ),
                                  child: Text(dateText),
                                ),
                              )
                            else
                              InputDecorator(
                                decoration: const InputDecoration(
                                  labelText: 'Scheduled Date',
                                  prefixIcon: Icon(
                                    Icons.calendar_today_outlined,
                                  ),
                                ),
                                child: Text(dateText),
                              ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: dayController,
                              enabled: !saving,
                              decoration: const InputDecoration(
                                labelText: 'Day Label (optional)',
                                hintText: 'e.g., First Day, Fourth Day',
                                prefixIcon: Icon(Icons.today_outlined),
                              ),
                            ),
                            const SizedBox(height: 12),
                            TextField(
                              controller: notesController,
                              enabled: !saving,
                              maxLength: 500,
                              decoration: const InputDecoration(
                                labelText: 'Session Instructions (optional)',
                                hintText:
                                    'Notes shared with participants in this session',
                                prefixIcon: Icon(Icons.notes_outlined),
                                counterText: '',
                              ),
                            ),
                            const SizedBox(height: 14),
                            Text(
                              'Participating Interns (${memberships.length})',
                              style: Theme.of(context).textTheme.titleMedium,
                            ),
                            const SizedBox(height: 6),
                            for (final m in memberships)
                              Builder(
                                builder: (context) {
                                  final internId = m['intern_id'] as String;
                                  final intern = getInternById(internId);
                                  if (intern == null) {
                                    return const SizedBox.shrink();
                                  }
                                  final override = activityOverrides[internId];
                                  final actKey =
                                      override?.activity ??
                                      (m['activity'] as String?);
                                  final option = MorningActivityCatalog.byKey(
                                    actKey,
                                  );
                                  return Card(
                                    child: ListTile(
                                      dense: true,
                                      leading: Icon(
                                        option?.icon ??
                                            Icons.person_outline_rounded,
                                        color: option != null
                                            ? AppTheme.primaryColor
                                            : AppTheme.mutedText,
                                      ),
                                      title: Text(
                                        _displayNameOf(intern),
                                        style: const TextStyle(
                                          fontWeight: FontWeight.w700,
                                        ),
                                      ),
                                      subtitle: Text(
                                        option?.label ??
                                            'Tap to select activity',
                                        style: TextStyle(
                                          color: option != null
                                              ? AppTheme.primaryColor
                                              : AppTheme.mutedText,
                                          fontWeight: FontWeight.w600,
                                        ),
                                      ),
                                      trailing: const Icon(Icons.edit_outlined),
                                      onTap: saving
                                          ? null
                                          : () async {
                                              final picked =
                                                  await showActivityPickerSheet(
                                                    context: context,
                                                    internName: _displayNameOf(
                                                      intern,
                                                    ),
                                                    currentActivity: actKey,
                                                    currentNotes:
                                                        override?.notes ??
                                                        (m['activity_notes']
                                                            as String?),
                                                    allowClear: false,
                                                  );
                                              if (picked != null) {
                                                setModalState(() {
                                                  activityOverrides[internId] =
                                                      picked;
                                                });
                                              }
                                            },
                                    ),
                                  );
                                },
                              ),
                          ],
                        ),
                      ),
                    ),
                    const SizedBox(height: 12),
                    ElevatedButton.icon(
                      onPressed: saving
                          ? null
                          : () async {
                              setModalState(() => saving = true);
                              final dateKey =
                                  '${selectedDate.year.toString().padLeft(4, '0')}-${selectedDate.month.toString().padLeft(2, '0')}-${selectedDate.day.toString().padLeft(2, '0')}';
                              final overridesPayload = activityOverrides.entries
                                  .where((e) => e.value.activity != null)
                                  .map(
                                    (e) => {
                                      'intern_id': e.key,
                                      'activity': e.value.activity,
                                      if (e.value.notes != null)
                                        'notes': e.value.notes,
                                    },
                                  )
                                  .toList();
                              final dayText = dayController.text.trim();
                              final notesText = notesController.text.trim();
                              final ok = await runCommand(
                                'assign_group_session',
                                {
                                  'group_id': selectedGroup['id'],
                                  if (selectedSessionId != null)
                                    'session_id': selectedSessionId
                                  else
                                    'session_date': dateKey,
                                  if (dayText.isNotEmpty) 'day_label': dayText,
                                  if (notesText.isNotEmpty)
                                    'content': notesText,
                                  if (overridesPayload.isNotEmpty)
                                    'member_activities': overridesPayload,
                                },
                              );
                              if (!context.mounted) return;
                              setModalState(() => saving = false);
                              if (ok) {
                                Navigator.pop(sheetContext);
                              }
                            },
                      icon: saving
                          ? const SizedBox(
                              width: 18,
                              height: 18,
                              child: CircularProgressIndicator(
                                strokeWidth: 2,
                                color: Colors.white,
                              ),
                            )
                          : const Icon(Icons.check_circle_outline),
                      label: Text(
                        saving ? 'Saving Session...' : 'Save Morning Session',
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
  } finally {
    WidgetsBinding.instance.addPostFrameCallback((_) {
      dayController.dispose();
      notesController.dispose();
    });
  }
}

class AdvisorMorningSessionDetailScreen extends StatefulWidget {
  const AdvisorMorningSessionDetailScreen({
    super.key,
    required this.assignmentId,
    required this.initialAssignment,
    required this.revision,
    required this.role,
    required this.userId,
    required this.reloadWorkspace,
    required this.runCommand,
    required this.confirmAction,
    required this.getAssignmentById,
    required this.getSessionById,
    required this.getParticipantsForAssignment,
    required this.getLeavesForDate,
    required this.getReplacementsForAssignment,
    required this.suggestReplacement,
    required this.getInternById,
    required this.getGroupById,
    required this.formatDate,
    required this.onOpenGroup,
  });

  final String assignmentId;
  final MorningRow initialAssignment;
  final ValueNotifier<int> revision;
  final UserRole role;
  final String userId;
  final Future<void> Function() reloadWorkspace;
  final Future<bool> Function(String action, MorningRow args) runCommand;
  final Future<bool> Function(String title, String message) confirmAction;
  final MorningRow? Function(String id) getAssignmentById;
  final MorningRow? Function(String id) getSessionById;
  final List<MorningRow> Function(String assignmentId)
  getParticipantsForAssignment;
  final List<MorningRow> Function(String dateKey) getLeavesForDate;
  final List<MorningRow> Function(String assignmentId)
  getReplacementsForAssignment;
  final Future<Map<String, dynamic>> Function(
    String assignmentId,
    String originalInternId,
  )
  suggestReplacement;
  final MorningRow? Function(String id) getInternById;
  final MorningRow? Function(String id) getGroupById;
  final String Function(Object? value) formatDate;
  final Future<void> Function(MorningRow group) onOpenGroup;

  @override
  State<AdvisorMorningSessionDetailScreen> createState() =>
      _AdvisorMorningSessionDetailScreenState();
}

class _AdvisorMorningSessionDetailScreenState
    extends State<AdvisorMorningSessionDetailScreen> {
  bool _busy = false;

  Future<void> _deleteSession() async {
    if (_busy) return;
    final ok = await widget.confirmAction(
      'Delete Morning Session',
      'Delete this scheduled morning session and remove all assigned intern activities? This will also update the Admin view.',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    var deleted = false;
    try {
      deleted = await widget.runCommand('delete_group_session', {
        'assignment_id': widget.assignmentId,
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
    if (deleted && mounted) {
      Navigator.of(context).pop();
    }
  }

  Future<void> _removeParticipantAssignment({
    required String internId,
    required String internName,
    required String activityLabel,
  }) async {
    if (_busy) return;
    final ok = await widget.confirmAction(
      'Remove Assigned Activity',
      'Remove "$activityLabel" for $internName from this session?',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.runCommand('delete_participant_assignment', {
        'assignment_id': widget.assignmentId,
        'intern_id': internId,
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _toggleLeave({
    required String internId,
    required String internName,
    required bool markAbsent,
    required bool hasActiveReplacement,
  }) async {
    if (_busy) return;
    if (!markAbsent && hasActiveReplacement) {
      final ok = await widget.confirmAction(
        'Mark Present',
        'Marking $internName as Present will cancel their temporary replacement and restore their reminder notifications. Continue?',
      );
      if (!ok || !mounted) return;
    }
    setState(() => _busy = true);
    try {
      await widget.runCommand('mark_intern_leave', {
        'assignment_id': widget.assignmentId,
        'intern_id': internId,
        'status': markAbsent ? 'absent' : 'present',
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _openReplacementSheet({
    required String originalInternId,
    required String originalInternName,
    required String activityLabel,
    String? currentReplacementId,
  }) async {
    if (_busy) return;
    setState(() => _busy = true);
    Map<String, dynamic> suggestion;
    try {
      suggestion = await widget.suggestReplacement(
        widget.assignmentId,
        originalInternId,
      );
    } catch (error) {
      if (mounted) {
        ScaffoldMessenger.of(context).showSnackBar(
          SnackBar(content: Text('Unable to load rotation candidates: $error')),
        );
      }
      if (mounted) setState(() => _busy = false);
      return;
    } finally {
      if (mounted) setState(() => _busy = false);
    }

    if (!mounted) return;
    final suggested = suggestion['suggested'] is Map
        ? Map<String, dynamic>.from(suggestion['suggested'] as Map)
        : null;
    final rotationCandidates = List<Map<String, dynamic>>.from(
      (suggestion['candidates'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    final fallbackCandidates = List<Map<String, dynamic>>.from(
      (suggestion['fallback_candidates'] as List? ?? const []).map(
        (e) => Map<String, dynamic>.from(e as Map),
      ),
    );
    final allOptions = rotationCandidates.isNotEmpty
        ? rotationCandidates
        : fallbackCandidates;

    String? selectedId =
        currentReplacementId ?? suggested?['intern_id']?.toString();
    if (selectedId == null && allOptions.isNotEmpty) {
      selectedId = allOptions.first['intern_id']?.toString();
    }

    await showModalBottomSheet<void>(
      context: context,
      isScrollControlled: true,
      useSafeArea: true,
      showDragHandle: true,
      builder: (sheetContext) {
        var confirming = false;
        return StatefulBuilder(
          builder: (context, setModalState) => Padding(
            padding: EdgeInsets.fromLTRB(
              16,
              4,
              16,
              MediaQuery.viewInsetsOf(context).bottom + 20,
            ),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              crossAxisAlignment: CrossAxisAlignment.stretch,
              children: [
                Text(
                  'Review & Confirm Replacement',
                  style: Theme.of(context).textTheme.titleLarge,
                ),
                const SizedBox(height: 4),
                Text(
                  '$activityLabel – Originally assigned to $originalInternName',
                  style: const TextStyle(
                    fontWeight: FontWeight.w600,
                    color: AppTheme.navyBlue,
                  ),
                ),
                const SizedBox(height: 12),
                if (suggested != null)
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.cardSoftBlue,
                      borderRadius: BorderRadius.circular(12),
                      border: Border.all(
                        color: AppTheme.primaryColor.withValues(alpha: 0.35),
                      ),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.autorenew_rounded,
                          color: AppTheme.primaryColor,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              const Text(
                                'Suggested by Next-Group Rotation',
                                style: TextStyle(
                                  fontSize: 12,
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.primaryColor,
                                ),
                              ),
                              Text(
                                '${suggested['full_name']} · ${suggested['group_name'] ?? 'Next Group'}',
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                  color: AppTheme.deepNavy,
                                ),
                              ),
                            ],
                          ),
                        ),
                      ],
                    ),
                  )
                else
                  Container(
                    padding: const EdgeInsets.all(12),
                    decoration: BoxDecoration(
                      color: AppTheme.pendingYellowBg,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: const Text(
                      'No unbooked intern is free in the next group rotation on this date. Choose an available intern manually below.',
                      style: TextStyle(
                        fontSize: 13,
                        fontWeight: FontWeight.w600,
                        color: AppTheme.pendingYellowText,
                      ),
                    ),
                  ),
                const SizedBox(height: 10),
                if (allOptions.isEmpty)
                  const Padding(
                    padding: EdgeInsets.symmetric(vertical: 20),
                    child: Text(
                      'No active replacement candidates are available on this date.',
                      textAlign: TextAlign.center,
                    ),
                  )
                else
                  Flexible(
                    child: ConstrainedBox(
                      constraints: const BoxConstraints(maxHeight: 280),
                      child: ListView.builder(
                        shrinkWrap: true,
                        itemCount: allOptions.length,
                        itemBuilder: (context, index) {
                          final opt = allOptions[index];
                          final id = opt['intern_id']?.toString() ?? '';
                          final name = opt['full_name']?.toString() ?? 'Intern';
                          final grp = opt['group_name']?.toString();
                          final isSelected = id == selectedId;
                          return Card(
                            color: isSelected
                                ? AppTheme.cardSoftBlue
                                : Colors.white,
                            child: ListTile(
                              leading: Icon(
                                isSelected
                                    ? Icons.radio_button_checked
                                    : Icons.radio_button_off,
                                color: isSelected
                                    ? AppTheme.primaryColor
                                    : AppTheme.mutedText,
                              ),
                              title: Text(
                                name,
                                style: const TextStyle(
                                  fontWeight: FontWeight.w700,
                                ),
                              ),
                              subtitle: grp != null && grp.isNotEmpty
                                  ? Text(grp)
                                  : null,
                              onTap: confirming
                                  ? null
                                  : () => setModalState(() => selectedId = id),
                            ),
                          );
                        },
                      ),
                    ),
                  ),
                const SizedBox(height: 12),
                ElevatedButton.icon(
                  onPressed: confirming || selectedId == null
                      ? null
                      : () async {
                          setModalState(() => confirming = true);
                          final ok = await widget.runCommand(
                            'confirm_replacement',
                            {
                              'assignment_id': widget.assignmentId,
                              'original_intern_id': originalInternId,
                              'replacement_intern_id': selectedId,
                            },
                          );
                          if (!context.mounted) return;
                          setModalState(() => confirming = false);
                          if (ok) {
                            Navigator.pop(sheetContext);
                          }
                        },
                  icon: confirming
                      ? const SizedBox(
                          width: 18,
                          height: 18,
                          child: CircularProgressIndicator(
                            strokeWidth: 2,
                            color: Colors.white,
                          ),
                        )
                      : const Icon(Icons.check_circle_outline),
                  label: Text(
                    confirming ? 'Confirming...' : 'Confirm Replacement',
                  ),
                ),
              ],
            ),
          ),
        );
      },
    );
  }

  Future<void> _cancelReplacement(MorningRow replacement) async {
    if (_busy) return;
    final ok = await widget.confirmAction(
      'Cancel Replacement',
      'Cancel this temporary replacement and its pending reminders?',
    );
    if (!ok || !mounted) return;
    setState(() => _busy = true);
    try {
      await widget.runCommand('cancel_replacement', {
        'replacement_id': replacement['id'],
      });
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    if (!_guardAdvisorAuth(context, widget.role, widget.userId)) {
      return Scaffold(
        appBar: AppBar(),
        body: const Center(
          child: Text('This workspace is no longer available.'),
        ),
      );
    }

    return ValueListenableBuilder<int>(
      valueListenable: widget.revision,
      builder: (context, _, _) {
        final assignment =
            widget.getAssignmentById(widget.assignmentId) ??
            widget.initialAssignment;
        final session = widget.getSessionById(
          assignment['session_id']?.toString() ?? '',
        );
        final group = widget.getGroupById(
          assignment['group_id']?.toString() ?? '',
        );
        final participants = widget.getParticipantsForAssignment(
          widget.assignmentId,
        );
        final rawDate = session?['session_date']?.toString() ?? '';
        final dateKey = rawDate.length >= 10 ? rawDate.substring(0, 10) : '';
        final leavesForDate = dateKey.isEmpty
            ? const <MorningRow>[]
            : widget.getLeavesForDate(dateKey);
        final absentInternIds = leavesForDate
            .where((l) => l['status'] == 'absent')
            .map((l) => l['intern_id']?.toString())
            .whereType<String>()
            .toSet();
        final activeReplacements = widget
            .getReplacementsForAssignment(widget.assignmentId)
            .where((r) => r['status'] == 'active')
            .toList();
        final repByOriginalId = <String, MorningRow>{
          for (final r in activeReplacements)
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
        final completedCount = participants
            .where((p) => p['status'] == 'completed')
            .length;

        return Scaffold(
          appBar: AppBar(
            title: Text(
              assignment['group_name']?.toString() ?? 'Morning Session',
            ),
            actions: [
              if (status != 'completed')
                IconButton(
                  tooltip: 'Delete Session',
                  icon: const Icon(Icons.delete_outline),
                  onPressed: _busy ? null : _deleteSession,
                ),
            ],
          ),
          body: RefreshIndicator(
            onRefresh: widget.reloadWorkspace,
            child: ListView(
              physics: const AlwaysScrollableScrollPhysics(),
              padding: const EdgeInsets.fromLTRB(16, 14, 16, 40),
              children: [
                Card(
                  color: AppTheme.navyBlue,
                  child: Padding(
                    padding: const EdgeInsets.all(18),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Row(
                          children: [
                            Expanded(
                              child: Text(
                                assignment['group_name']?.toString() ?? 'Group',
                                style: const TextStyle(
                                  color: Colors.white,
                                  fontSize: 20,
                                  fontWeight: FontWeight.w800,
                                ),
                              ),
                            ),
                            AdvisorBadgeChip(
                              label:
                                  status[0].toUpperCase() + status.substring(1),
                              backgroundColor: status == 'completed'
                                  ? AppTheme.completedGreenBg
                                  : status == 'cancelled'
                                  ? AppTheme.errorBg
                                  : AppTheme.cardLightBlue,
                              textColor: status == 'completed'
                                  ? AppTheme.completedGreenText
                                  : status == 'cancelled'
                                  ? AppTheme.errorRed
                                  : AppTheme.deepNavy,
                            ),
                          ],
                        ),
                        const SizedBox(height: 8),
                        Wrap(
                          spacing: 8,
                          runSpacing: 6,
                          children: [
                            if (session != null)
                              AdvisorBadgeChip(
                                label: widget.formatDate(
                                  session['session_date'],
                                ),
                                icon: Icons.calendar_today_outlined,
                                backgroundColor: Colors.white,
                                textColor: AppTheme.deepNavy,
                              ),
                            if (dayLabel.trim().isNotEmpty)
                              AdvisorBadgeChip(
                                label: dayLabel.trim(),
                                icon: Icons.today_outlined,
                                backgroundColor: AppTheme.cardSoftBlue,
                                textColor: AppTheme.navyBlue,
                              ),
                            AdvisorBadgeChip(
                              label: '$completedCount/${participants.length} Done',
                              icon: Icons.check_circle_outline,
                              backgroundColor: Colors.white.withValues(
                                alpha: 0.16,
                              ),
                              textColor: Colors.white,
                            ),
                          ],
                        ),
                        if ((assignment['content'] as String? ?? '')
                            .trim()
                            .isNotEmpty) ...[
                          const SizedBox(height: 10),
                          Text(
                            assignment['content'].toString(),
                            style: TextStyle(
                              color: Colors.white.withValues(alpha: 0.9),
                              fontSize: 13,
                            ),
                          ),
                        ],
                      ],
                    ),
                  ),
                ),
                const SizedBox(height: 12),
                Wrap(
                  spacing: 8,
                  runSpacing: 8,
                  children: [
                    if (group != null)
                      OutlinedButton.icon(
                        onPressed: () => widget.onOpenGroup(group),
                        icon: const Icon(Icons.groups_outlined, size: 18),
                        label: const Text('Open Group'),
                      ),
                    if (status == 'scheduled')
                      ElevatedButton.icon(
                        onPressed: () =>
                            widget.runCommand('update_session_status', {
                              'assignment_id': widget.assignmentId,
                              if (session != null) 'session_id': session['id'],
                              'status': 'completed',
                            }),
                        icon: const Icon(Icons.check_rounded, size: 18),
                        label: const Text('Mark Completed'),
                      ),
                  ],
                ),
                if (activeReplacements.isNotEmpty) ...[
                  const SizedBox(height: 16),
                  Text(
                    'Active Leave Replacements',
                    style: Theme.of(context).textTheme.titleMedium,
                  ),
                  const SizedBox(height: 8),
                  for (final rep in activeReplacements)
                    Builder(
                      builder: (context) {
                        final orig = widget.getInternById(
                          rep['original_intern_id']?.toString() ?? '',
                        );
                        final repIntern = widget.getInternById(
                          rep['replacement_intern_id']?.toString() ?? '',
                        );
                        final repGroup = widget.getGroupById(
                          rep['replacement_group_id']?.toString() ?? '',
                        );
                        final actLabel = MorningActivityCatalog.labelFor(
                          rep['activity']?.toString(),
                        );
                        final origName = orig != null
                            ? _displayNameOf(orig)
                            : 'Original Intern';
                        final repName = repIntern != null
                            ? _displayNameOf(repIntern)
                            : 'Replacement Intern';
                        return Card(
                          color: AppTheme.cardSoftBlue,
                          child: Padding(
                            padding: const EdgeInsets.all(14),
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  '$actLabel – Originally assigned to $origName',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.deepNavy,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                Text(
                                  repGroup != null
                                      ? 'Replacement: $repName (${repGroup['name']})'
                                      : 'Replacement: $repName',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w700,
                                    color: AppTheme.primaryColor,
                                  ),
                                ),
                                if (status == 'scheduled') ...[
                                  const SizedBox(height: 8),
                                  Row(
                                    children: [
                                      TextButton.icon(
                                        onPressed: _busy
                                            ? null
                                            : () => _openReplacementSheet(
                                                originalInternId:
                                                    rep['original_intern_id']
                                                        .toString(),
                                                originalInternName: origName,
                                                activityLabel: actLabel,
                                                currentReplacementId:
                                                    rep['replacement_intern_id']
                                                        ?.toString(),
                                              ),
                                        icon: const Icon(
                                          Icons.swap_horiz,
                                          size: 18,
                                        ),
                                        label: const Text('Change'),
                                      ),
                                      TextButton.icon(
                                        onPressed: _busy
                                            ? null
                                            : () => _cancelReplacement(rep),
                                        icon: const Icon(
                                          Icons.close,
                                          size: 18,
                                          color: AppTheme.errorRed,
                                        ),
                                        label: const Text(
                                          'Cancel',
                                          style: TextStyle(
                                            color: AppTheme.errorRed,
                                          ),
                                        ),
                                      ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
                ],
                const SizedBox(height: 16),
                Text(
                  'Participants, Leave & Assigned Activities',
                  style: Theme.of(context).textTheme.titleMedium,
                ),
                const SizedBox(height: 8),
                if (participants.isEmpty)
                  const Card(
                    child: Padding(
                      padding: EdgeInsets.all(18),
                      child: Text('No participant activities recorded yet.'),
                    ),
                  )
                else
                  for (final p in participants)
                    Builder(
                      builder: (context) {
                        final internId = p['intern_id']?.toString() ?? '';
                        final intern = widget.getInternById(internId);
                        final internName = intern != null
                            ? _displayNameOf(intern)
                            : 'Intern';
                        final activityKey =
                            (p['activity'] as String?) ??
                            (assignment['category'] as String?);
                        final option = MorningActivityCatalog.byKey(activityKey);
                        final activityLabel = option?.label ?? 'Assigned Activity';
                        final isDone = p['status'] == 'completed';
                        final isAbsent = absentInternIds.contains(internId);
                        final rep = repByOriginalId[internId];
                        final repIntern = rep == null
                            ? null
                            : widget.getInternById(
                                rep['replacement_intern_id']?.toString() ?? '',
                              );

                        return Card(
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
                                        color: isAbsent
                                            ? AppTheme.errorBg
                                            : isDone
                                            ? AppTheme.completedGreenBg
                                            : AppTheme.cardSoftBlue,
                                        borderRadius: BorderRadius.circular(10),
                                      ),
                                      child: Icon(
                                        isAbsent
                                            ? Icons.event_busy_outlined
                                            : (option?.icon ??
                                                  Icons.person_outline),
                                        color: isAbsent
                                            ? AppTheme.errorRed
                                            : isDone
                                            ? AppTheme.completedGreenText
                                            : AppTheme.primaryColor,
                                      ),
                                    ),
                                    const SizedBox(width: 12),
                                    Expanded(
                                      child: Column(
                                        crossAxisAlignment:
                                            CrossAxisAlignment.start,
                                        children: [
                                          Text(
                                            internName,
                                            style: const TextStyle(
                                              fontWeight: FontWeight.w700,
                                              fontSize: 15,
                                              color: AppTheme.deepNavy,
                                            ),
                                          ),
                                          Text(
                                            activityLabel,
                                            style: TextStyle(
                                              color: isAbsent
                                                  ? AppTheme.mutedText
                                                  : AppTheme.primaryColor,
                                              fontWeight: FontWeight.w600,
                                              fontSize: 13,
                                            ),
                                          ),
                                        ],
                                      ),
                                    ),
                                    AdvisorBadgeChip(
                                      label: isAbsent ? 'On Leave' : 'Present',
                                      backgroundColor: isAbsent
                                          ? AppTheme.errorBg
                                          : AppTheme.completedGreenBg,
                                      textColor: isAbsent
                                          ? AppTheme.errorRed
                                          : AppTheme.completedGreenText,
                                    ),
                                    if (!isAbsent)
                                      IconButton(
                                        tooltip: isDone
                                            ? 'Mark pending'
                                            : 'Mark completed',
                                        icon: Icon(
                                          isDone
                                              ? Icons.check_circle_rounded
                                              : Icons
                                                    .radio_button_unchecked_rounded,
                                          color: isDone
                                              ? AppTheme.completedGreenText
                                              : AppTheme.mutedText,
                                        ),
                                        onPressed: () => widget.runCommand(
                                          'update_participant_status',
                                          {
                                            'assignment_id':
                                                widget.assignmentId,
                                            'intern_id': p['intern_id'],
                                            'status': isDone
                                                ? 'pending'
                                                : 'completed',
                                          },
                                        ),
                                      ),
                                    if (status == 'scheduled')
                                      IconButton(
                                        tooltip: 'Remove assignment',
                                        icon: const Icon(
                                          Icons.delete_outline,
                                          size: 20,
                                          color: AppTheme.errorRed,
                                        ),
                                        onPressed: _busy
                                            ? null
                                            : () => _removeParticipantAssignment(
                                                internId: internId,
                                                internName: internName,
                                                activityLabel: activityLabel,
                                              ),
                                      ),
                                  ],
                                ),
                                if (rep != null && repIntern != null) ...[
                                  const SizedBox(height: 8),
                                  Container(
                                    width: double.infinity,
                                    padding: const EdgeInsets.symmetric(
                                      horizontal: 10,
                                      vertical: 8,
                                    ),
                                    decoration: BoxDecoration(
                                      color: AppTheme.cardSoftBlue,
                                      borderRadius: BorderRadius.circular(10),
                                    ),
                                    child: Text(
                                      'Replacement: ${_displayNameOf(repIntern)}',
                                      style: const TextStyle(
                                        fontWeight: FontWeight.w700,
                                        fontSize: 13,
                                        color: AppTheme.primaryColor,
                                      ),
                                    ),
                                  ),
                                ],
                                if (status == 'scheduled') ...[
                                  const SizedBox(height: 8),
                                  Wrap(
                                    spacing: 8,
                                    runSpacing: 6,
                                    children: [
                                      OutlinedButton.icon(
                                        onPressed: _busy
                                            ? null
                                            : () => _toggleLeave(
                                                internId: internId,
                                                internName: internName,
                                                markAbsent: !isAbsent,
                                                hasActiveReplacement:
                                                    rep != null,
                                              ),
                                        icon: Icon(
                                          isAbsent
                                              ? Icons.person_outline
                                              : Icons.event_busy_outlined,
                                          size: 16,
                                        ),
                                        label: Text(
                                          isAbsent
                                              ? 'Mark Present'
                                              : 'Mark On Leave',
                                        ),
                                      ),
                                      if (isAbsent)
                                        ElevatedButton.icon(
                                          onPressed: _busy
                                              ? null
                                              : () => _openReplacementSheet(
                                                  originalInternId: internId,
                                                  originalInternName:
                                                      internName,
                                                  activityLabel: activityLabel,
                                                  currentReplacementId:
                                                      rep?['replacement_intern_id']
                                                          ?.toString(),
                                                ),
                                          icon: const Icon(
                                            Icons.autorenew_rounded,
                                            size: 16,
                                          ),
                                          label: Text(
                                            rep == null
                                                ? 'Find Replacement'
                                                : 'Change Replacement',
                                          ),
                                        ),
                                    ],
                                  ),
                                ],
                              ],
                            ),
                          ),
                        );
                      },
                    ),
              ],
            ),
          ),
        );
      },
    );
  }
}
