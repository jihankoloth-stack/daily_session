import 'package:flutter/material.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:mini_project/widgets/profile_animations.dart';

class HelpSupportScreen extends StatefulWidget {
  const HelpSupportScreen({super.key});

  @override
  State<HelpSupportScreen> createState() => _HelpSupportScreenState();
}

class _HelpSupportScreenState extends State<HelpSupportScreen>
    with SingleTickerProviderStateMixin {
  late final AnimationController _entryController;
  bool? _reduceMotion;

  @override
  void initState() {
    super.initState();
    _entryController = AnimationController(
      vsync: this,
      duration: const Duration(milliseconds: 1100),
    );
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final reduceMotion = MediaQuery.disableAnimationsOf(context);
    if (_reduceMotion == null) {
      _reduceMotion = reduceMotion;
      if (reduceMotion) {
        _entryController.value = 1;
      } else {
        _entryController.forward();
      }
    } else if (reduceMotion && !_reduceMotion!) {
      _reduceMotion = true;
      _entryController.value = 1;
    } else {
      _reduceMotion = reduceMotion;
    }
  }

  @override
  void dispose() {
    _entryController.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    const items = [
      (
        'How do I add students?',
        'Open the Students tab from the bottom navigation bar and tap the + button. You can enter student name, optional email, phone, photo, and active status.',
      ),
      (
        'How does Automatic vs Manual Scheduling work?',
        'In Automatic Scheduling, set your session start time and each activity duration—the app calculates continuous non-overlapping slots automatically. In Manual Scheduling, you pick custom start and end times for each activity.',
      ),
      (
        'How are student conflicts detected?',
        'When assigning a student to a time slot, the app checks all other activities in the same session and any other sessions on the same date so a student cannot be double-booked.',
      ),
      (
        'What happens when I delete a student?',
        'Deleting a student removes them from upcoming pending slots while preserving historical and completed session records safely.',
      ),
      (
        'How do I track session completion?',
        'Open any session or category screen and tap Mark Done on an activity or individual student to save completion progress to Supabase.',
      ),
    ];

    var itemIndex = 0;
    Widget entryItem(Widget child) => ProfileEntryItem(
      controller: _entryController,
      index: itemIndex++,
      child: child,
    );

    return Scaffold(
      appBar: AnimatedProfileAppBar(
        title: 'Help & Support',
        controller: _entryController,
      ),
      body: AppPageBody(
        maxWidth: 720,
        child: ListView(
          padding: const EdgeInsets.all(16),
          children: [
            entryItem(
              Container(
                padding: const EdgeInsets.all(16),
                decoration: BoxDecoration(
                  color: AppTheme.cardLightBlue,
                  borderRadius: BorderRadius.circular(14),
                ),
                child: const Row(
                  children: [
                    Icon(
                      Icons.support_agent,
                      size: 32,
                      color: AppTheme.navyBlue,
                    ),
                    SizedBox(width: 12),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          Text(
                            'Coordinator Guide & FAQs',
                            style: TextStyle(
                              fontWeight: FontWeight.bold,
                              fontSize: 16,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                          SizedBox(height: 2),
                          Text(
                            'Quick answers for managing daily sessions, students, and schedules.',
                            style: TextStyle(
                              fontSize: 12,
                              color: AppTheme.navyBlue,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ],
                ),
              ),
            ),
            const SizedBox(height: 14),
            ...items.map(
              (faq) => entryItem(
                Card(
                  margin: const EdgeInsets.only(bottom: 10),
                  child: ExpansionTile(
                    title: Text(
                      faq.$1,
                      style: const TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.deepNavy,
                        fontSize: 14,
                      ),
                    ),
                    childrenPadding: const EdgeInsets.fromLTRB(16, 0, 16, 14),
                    children: [
                      Text(
                        faq.$2,
                        style: const TextStyle(
                          fontSize: 13,
                          color: Colors.black87,
                        ),
                      ),
                    ],
                  ),
                ),
              ),
            ),
          ],
        ),
      ),
    );
  }
}
