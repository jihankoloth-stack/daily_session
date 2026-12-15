import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/screens/schedule/session_builder_screen.dart';
import 'package:mini_project/widgets/empty_state_widget.dart';
import 'package:mini_project/widgets/morning_activity_card.dart';
import 'package:provider/provider.dart';

class MorningViewScreen extends StatelessWidget {
  const MorningViewScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final sessionProv = context.watch<SessionProvider>();
    final morningActivities = sessionProv.todayMorningActivities;
    final activities = morningActivities.isNotEmpty
        ? morningActivities
        : sessionProv.todayActivities;

    final completedCount = activities.where((a) => a.isCompleted).length;

    return Scaffold(
      appBar: AppBar(title: const Text("Today's Activities")),
      body: AppPageBody(
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            children: [
              Container(
                width: double.infinity,
                padding: const EdgeInsets.symmetric(
                  horizontal: 14,
                  vertical: 12,
                ),
                decoration: BoxDecoration(
                  color: AppTheme.cardLightBlue,
                  borderRadius: BorderRadius.circular(12),
                ),
                child: Wrap(
                  alignment: WrapAlignment.spaceBetween,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  spacing: 14,
                  runSpacing: 10,
                  children: [
                    Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          morningActivities.isNotEmpty
                              ? "Today's Morning Activities"
                              : "Today's Scheduled Activities",
                          style: const TextStyle(
                            fontWeight: FontWeight.bold,
                            fontSize: 16,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        Text(
                          DateTimeUtils.formatLongDate(DateTime.now()),
                          style: const TextStyle(
                            fontSize: 12,
                            color: AppTheme.navyBlue,
                          ),
                        ),
                      ],
                    ),
                    Container(
                      padding: const EdgeInsets.symmetric(
                        horizontal: 10,
                        vertical: 5,
                      ),
                      decoration: BoxDecoration(
                        color: Colors.white,
                        borderRadius: BorderRadius.circular(12),
                      ),
                      child: Text(
                        '$completedCount/${activities.length} Done',
                        style: const TextStyle(
                          fontWeight: FontWeight.bold,
                          color: AppTheme.deepNavy,
                        ),
                      ),
                    ),
                  ],
                ),
              ),
              const SizedBox(height: 12),
              Expanded(
                child: activities.isEmpty
                    ? EmptyStateWidget(
                        icon: Icons.wb_sunny_outlined,
                        title: 'No Activities Scheduled Today',
                        subtitle:
                            'Create a morning or custom session to start tracking student speeches.',
                        actionLabel: 'Create Morning Session',
                        onAction: () => Navigator.pushNamed(
                          context,
                          AppRoutes.sessionBuilder,
                          arguments: const SessionBuilderArgs(
                            initialType: SessionType.morning,
                          ),
                        ),
                      )
                    : ListView.builder(
                        itemCount: activities.length,
                        itemBuilder: (context, index) {
                          final act = activities[index];
                          return MorningActivityCard(
                            name: act.studentsSummary,
                            topic: act.title,
                            timeRange: DateTimeUtils.formatTimeRange(
                              act.startMinutes,
                              act.endMinutes,
                            ),
                            isCompleted: act.isCompleted,
                            onToggle: () =>
                                sessionProv.toggleActivityCompletion(
                                  activity: act,
                                  isCompleted: !act.isCompleted,
                                ),
                          );
                        },
                      ),
              ),
              const SizedBox(height: 10),
              SizedBox(
                width: double.infinity,
                height: 48,
                child: ElevatedButton(
                  onPressed: () => Navigator.pop(context),
                  child: const Text(
                    'Done',
                    style: TextStyle(fontSize: 18, fontWeight: FontWeight.bold),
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
