import 'package:flutter/material.dart';
import 'package:intl/intl.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/services/morning_repository.dart';

class EveningSessionFormScreen extends StatefulWidget {
  const EveningSessionFormScreen({
    super.key,
    this.existingTopic,
    required this.onSave,
  });

  final MorningRow? existingTopic;
  final Future<bool> Function({
    String? id,
    required String topic,
    required String scheduledDate,
  })
  onSave;

  @override
  State<EveningSessionFormScreen> createState() =>
      _EveningSessionFormScreenState();
}

class _EveningSessionFormScreenState extends State<EveningSessionFormScreen> {
  final _formKey = GlobalKey<FormState>();
  late final TextEditingController _topicController;
  DateTime? _selectedDate;
  bool _saving = false;

  @override
  void initState() {
    super.initState();
    _topicController = TextEditingController(
      text: widget.existingTopic?['topic']?.toString() ?? '',
    );
    final rawDate = widget.existingTopic?['scheduled_date']?.toString();
    final parsed = rawDate == null ? null : DateTime.tryParse(rawDate);
    if (parsed != null) {
      _selectedDate = DateUtils.dateOnly(parsed);
    }
  }

  @override
  void dispose() {
    _topicController.dispose();
    super.dispose();
  }

  String _formatDateKey(DateTime date) =>
      '${date.year.toString().padLeft(4, '0')}-${date.month.toString().padLeft(2, '0')}-${date.day.toString().padLeft(2, '0')}';

  Future<void> _submit() async {
    if (_saving || !(_formKey.currentState?.validate() ?? false)) return;
    if (_selectedDate == null) return;
    setState(() => _saving = true);
    try {
      final ok = await widget.onSave(
        id: widget.existingTopic?['id']?.toString(),
        topic: _topicController.text.trim(),
        scheduledDate: _formatDateKey(_selectedDate!),
      );
      if (ok && mounted) {
        Navigator.pop(context, true);
      }
    } finally {
      if (mounted) setState(() => _saving = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final isEdit = widget.existingTopic != null;
    return Scaffold(
      appBar: AppBar(
        title: Text(isEdit ? 'Edit Evening Session' : 'Add Evening Session'),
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
          padding: const EdgeInsets.fromLTRB(16, 16, 16, 40),
          children: [
            Card(
              child: Padding(
                padding: const EdgeInsets.all(16),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    Text(
                      'Evening Session Topic',
                      style: Theme.of(context).textTheme.titleMedium,
                    ),
                    const SizedBox(height: 14),
                    TextFormField(
                      controller: _topicController,
                      enabled: !_saving,
                      minLines: 2,
                      maxLines: 5,
                      textCapitalization: TextCapitalization.sentences,
                      decoration: const InputDecoration(
                        labelText: 'Topic *',
                        hintText:
                            'e.g., Importance of Teamwork or a discussion question',
                        alignLabelWithHint: true,
                        prefixIcon: Padding(
                          padding: EdgeInsets.only(bottom: 24),
                          child: Icon(Icons.forum_outlined),
                        ),
                      ),
                      validator: (value) =>
                          value == null || value.trim().isEmpty
                          ? 'Please enter an evening session topic'
                          : null,
                    ),
                    const SizedBox(height: 14),
                    FormField<DateTime>(
                      initialValue: _selectedDate,
                      validator: (_) => _selectedDate == null
                          ? 'Please select a date'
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
                                final picked = await showDatePicker(
                                  context: context,
                                  initialDate: _selectedDate ?? today,
                                  firstDate: DateTime(2020),
                                  lastDate: DateTime(2100),
                                );
                                if (picked != null && mounted) {
                                  final dateOnly = DateUtils.dateOnly(picked);
                                  setState(() => _selectedDate = dateOnly);
                                  field.didChange(dateOnly);
                                }
                              },
                        child: InputDecorator(
                          decoration: InputDecoration(
                            labelText: 'Date *',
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
                                ? 'Select date'
                                : DateFormat('MMMM d, y').format(_selectedDate!),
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
                    const SizedBox(height: 18),
                    ElevatedButton.icon(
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
                          : const Icon(Icons.check_circle_outline),
                      label: Text(
                        _saving
                            ? 'Saving...'
                            : (isEdit ? 'Update Topic' : 'Save Topic'),
                      ),
                    ),
                  ],
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
