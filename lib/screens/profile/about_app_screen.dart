import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/widgets/app_logo.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:mini_project/widgets/profile_animations.dart';

class AboutAppScreen extends StatefulWidget {
  const AboutAppScreen({super.key});

  @override
  State<AboutAppScreen> createState() => _AboutAppScreenState();
}

class _AboutAppScreenState extends State<AboutAppScreen>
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
    var itemIndex = 0;
    Widget entryItem(Widget child) => ProfileEntryItem(
      controller: _entryController,
      index: itemIndex++,
      child: child,
    );

    return Scaffold(
      appBar: AnimatedProfileAppBar(
        title: 'About App',
        controller: _entryController,
      ),
      body: AppPageBody(
        maxWidth: 720,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 12),
              const AnimatedProfileAvatar(
                radius: 48,
                enablePulse: false,
                child: AppLogo(size: 96),
              ),
              const SizedBox(height: 12),
              entryItem(
                const Text(
                  AppConstants.appName,
                  style: TextStyle(
                    fontSize: 22,
                    fontWeight: FontWeight.bold,
                    color: AppTheme.navyBlue,
                  ),
                ),
              ),
              const SizedBox(height: 4),
              entryItem(
                const Text(
                  'Version ${AppConstants.appVersion}',
                  style: TextStyle(color: Colors.black54),
                ),
              ),
              const SizedBox(height: 20),
              entryItem(
                Card(
                  color: Colors.white,
                  child: Padding(
                    padding: const EdgeInsets.all(16),
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: const [
                        Text(
                          'Overview',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          'Daily Session Manager helps coordinators organize morning and evening student communication sessions, schedule continuous activity timelines, prevent student conflicts, and track completion records in real time with Supabase.',
                          style: TextStyle(fontSize: 14, height: 1.45),
                        ),
                        SizedBox(height: 16),
                        Text(
                          'Key Capabilities',
                          style: TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        SizedBox(height: 8),
                        Text(
                          '• Continuous Automatic & Manual Session Scheduling',
                        ),
                        Text('• Student Roster Management (25+ students)'),
                        Text(
                          '• 7 Core Activity Categories + Custom & Evening Discussions',
                        ),
                        Text('• Real-time Student Conflict & Overlap Detection'),
                        Text('• Per-Student & Session Completion Tracking'),
                        Text('• Supabase authentication and data sync'),
                      ],
                    ),
                  ),
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
