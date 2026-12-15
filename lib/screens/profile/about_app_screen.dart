import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/theme/app_theme.dart';

class AboutAppScreen extends StatelessWidget {
  const AboutAppScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: AppBar(title: const Text('About App')),
      body: AppPageBody(
        maxWidth: 720,
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(20),
          child: Column(
            children: [
              const SizedBox(height: 12),
              Image.asset('assets/images/WhatsApp.png', width: 96),
              const SizedBox(height: 12),
              const Text(
                AppConstants.appName,
                style: TextStyle(
                  fontSize: 22,
                  fontWeight: FontWeight.bold,
                  color: AppTheme.navyBlue,
                ),
              ),
              const SizedBox(height: 4),
              const Text(
                'Version ${AppConstants.appVersion} • ${AppConstants.appTagline}',
                style: TextStyle(color: Colors.black54),
              ),
              const SizedBox(height: 20),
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
            ],
          ),
        ),
      ),
    );
  }
}
