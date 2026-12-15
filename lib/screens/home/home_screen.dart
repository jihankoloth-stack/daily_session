import 'package:mini_project/widgets/stored_avatar.dart';
import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/providers/auth_provider.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/screens/schedule/session_builder_screen.dart';
import 'package:mini_project/widgets/category_button.dart';
import 'package:mini_project/widgets/students_card.dart';
import 'package:provider/provider.dart';

class HomeScreen extends StatelessWidget {
  final ValueChanged<int>? onSwitchTab;

  const HomeScreen({super.key, this.onSwitchTab});

  @override
  Widget build(BuildContext context) {
    final auth = context.watch<AppAuthProvider>();
    final sessionProv = context.watch<SessionProvider>();

    final todayDateText = DateTimeUtils.formatShortDate(DateTime.now());
    final morningSessions = sessionProv.todayMorningSessions;
    final eveningSessions = sessionProv.todayEveningSessions;
    final morningActivities = sessionProv.todayMorningActivities;
    final allTodayActivities = sessionProv.todayActivities;

    // Display morning activities first, or fallback to all today's activities
    final List<ScheduledActivityModel> dashboardActivities =
        morningActivities.isNotEmpty ? morningActivities : allTodayActivities;

    final SessionModel? primaryEvening = eveningSessions.isNotEmpty
        ? eveningSessions.first
        : null;
    final List<ScheduledActivityModel> eveningActivities =
        primaryEvening != null
        ? sessionProv
              .activitiesForSession(primaryEvening.id)
              .where((a) => !a.isBreak)
              .toList()
        : const [];

    final completedTodayCount = dashboardActivities
        .where((a) => a.isCompleted)
        .length;
    final pendingTodayCount = dashboardActivities.length - completedTodayCount;

    return Scaffold(
      appBar: AppBar(
        toolbarHeight: 80,
        backgroundColor: AppTheme.navyBlue,
        title: Column(
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            Text(
              'Hello, ${auth.displayName}',
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(
                color: Colors.white,
                fontWeight: FontWeight.bold,
                fontSize: 20,
              ),
            ),
            const SizedBox(height: 2),
            const Text(
              "Manage your today's session easily.",
              maxLines: 1,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(
                color: Colors.white70,
                fontWeight: FontWeight.w600,
                fontSize: 13,
              ),
            ),
          ],
        ),
        actions: [
          IconButton(
            tooltip: 'Profile',
            onPressed: () {
              if (onSwitchTab != null) {
                onSwitchTab!(3);
              } else {
                Navigator.pushNamed(context, AppRoutes.profile);
              }
            },
            icon: StoredAvatar(
              radius: 17,
              backgroundColor: Colors.white.withValues(alpha: 0.2),
              photoPath: auth.userProfile?.photoUrl,
              child:
                  (auth.userProfile?.photoUrl == null ||
                      auth.userProfile!.photoUrl!.isEmpty)
                  ? const Icon(Icons.person, color: Colors.white, size: 20)
                  : null,
            ),
          ),
          const SizedBox(width: 6),
        ],
      ),
      body: AppPageBody(
        child: RefreshIndicator(
          onRefresh: () async {
            final uid = auth.currentUserId;
            if (uid != null) {
              sessionProv.bindUser(uid);
            }
          },
          child: ListView(
            padding: const EdgeInsets.symmetric(horizontal: 20, vertical: 22),
            children: [
              Text(
                'Today’s sessions',
                style: Theme.of(context).textTheme.headlineSmall,
              ),
              const SizedBox(height: 4),
              Text(todayDateText, style: Theme.of(context).textTheme.bodySmall),
              const SizedBox(height: 16),
              Wrap(
                spacing: 8,
                runSpacing: 8,
                children: [
                  for (final category in ActivityCategories.coreCategories)
                    CategoryButton(
                      title: category.shortName,
                      icon: category.icon,
                      onPressed: () =>
                          Navigator.pushNamed(context, category.routeName),
                    ),
                ],
              ),
              const SizedBox(height: 20),
              LayoutBuilder(
                builder: (context, constraints) {
                  final morning = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      // Morning Session Overview Header with Dynamic Date + See All
                      Row(
                        crossAxisAlignment: CrossAxisAlignment.center,
                        children: [
                          Expanded(
                            child: Column(
                              crossAxisAlignment: CrossAxisAlignment.start,
                              children: [
                                Text(
                                  morningSessions.isNotEmpty
                                      ? morningSessions.first.title
                                      : 'Morning Session',
                                  maxLines: 1,
                                  overflow: TextOverflow.ellipsis,
                                  style: const TextStyle(
                                    fontWeight: FontWeight.bold,
                                    fontSize: 18,
                                    color: AppTheme.deepNavy,
                                  ),
                                ),
                                Text(
                                  dashboardActivities.isEmpty
                                      ? "Today's Morning Activities"
                                      : '$completedTodayCount done • $pendingTodayCount pending',
                                  style: const TextStyle(
                                    fontWeight: FontWeight.w600,
                                    fontSize: 11,
                                    color: Colors.black54,
                                  ),
                                ),
                              ],
                            ),
                          ),
                          TextButton(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.morningview,
                            ),
                            child: const Text('See all'),
                          ),
                        ],
                      ),
                      const SizedBox(height: 8),

                      // Today's Assigned Activities List
                      if (sessionProv.isLoading)
                        const Padding(
                          padding: EdgeInsets.symmetric(vertical: 32),
                          child: Center(child: CircularProgressIndicator()),
                        )
                      else if (dashboardActivities.isEmpty)
                        Card(
                          color: Colors.white,
                          child: Padding(
                            padding: const EdgeInsets.all(18),
                            child: Column(
                              children: [
                                const Icon(
                                  Icons.wb_sunny_outlined,
                                  size: 34,
                                  color: AppTheme.primaryColor,
                                ),
                                const SizedBox(height: 8),
                                const Text(
                                  'No activities scheduled for today yet',
                                  style: TextStyle(
                                    fontWeight: FontWeight.bold,
                                    color: AppTheme.deepNavy,
                                  ),
                                ),
                                const SizedBox(height: 4),
                                const Text(
                                  'Create a Morning Session and assign students to activities.',
                                  textAlign: TextAlign.center,
                                  style: TextStyle(
                                    fontSize: 12,
                                    color: Colors.black54,
                                  ),
                                ),
                                const SizedBox(height: 12),
                                ElevatedButton.icon(
                                  onPressed: () => Navigator.pushNamed(
                                    context,
                                    AppRoutes.sessionBuilder,
                                    arguments: const SessionBuilderArgs(
                                      initialType: SessionType.morning,
                                    ),
                                  ),
                                  icon: const Icon(Icons.add),
                                  label: const Text('Schedule Morning Session'),
                                ),
                              ],
                            ),
                          ),
                        )
                      else
                        ...dashboardActivities.take(6).map((activity) {
                          return StudentsCard(
                            name: activity.studentsSummary,
                            topic: activity.title,
                            timeRange: DateTimeUtils.formatTimeRange(
                              activity.startMinutes,
                              activity.endMinutes,
                            ),
                            isCompleted: activity.isCompleted,
                            onTap: () => Navigator.pushNamed(
                              context,
                              AppRoutes.sessionDetail,
                              arguments: activity.sessionId,
                            ),
                            onToggleComplete: () =>
                                sessionProv.toggleActivityCompletion(
                                  activity: activity,
                                  isCompleted: !activity.isCompleted,
                                ),
                          );
                        }),

                      if (dashboardActivities.length > 6)
                        Align(
                          alignment: Alignment.centerRight,
                          child: TextButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.morningview,
                            ),
                            icon: const Icon(Icons.arrow_forward, size: 16),
                            label: Text(
                              'View all ${dashboardActivities.length} activities',
                            ),
                          ),
                        ),
                    ],
                  );
                  final evening = Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      _EveningSessionOverviewCard(
                        session: primaryEvening,
                        eveningActivities: eveningActivities,
                        onTap: () {
                          if (primaryEvening != null) {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.sessionDetail,
                              arguments: primaryEvening.id,
                            );
                          } else {
                            Navigator.pushNamed(
                              context,
                              AppRoutes.sessionBuilder,
                              arguments: const SessionBuilderArgs(
                                initialType: SessionType.evening,
                              ),
                            );
                          }
                        },
                      ),

                      const SizedBox(height: 14),

                      Wrap(
                        spacing: 10,
                        runSpacing: 8,
                        children: [
                          OutlinedButton.icon(
                            onPressed: () => Navigator.pushNamed(
                              context,
                              AppRoutes.sessionBuilder,
                            ),
                            icon: const Icon(Icons.add_task, size: 18),
                            label: const Text('New Session'),
                          ),
                          OutlinedButton.icon(
                            onPressed: () {
                              if (onSwitchTab != null) {
                                onSwitchTab!(1);
                              } else {
                                Navigator.pushNamed(
                                  context,
                                  AppRoutes.students,
                                );
                              }
                            },
                            icon: const Icon(Icons.groups_outlined, size: 18),
                            label: const Text('Students'),
                          ),
                        ],
                      ),
                    ],
                  );
                  if (constraints.maxWidth < 800) {
                    return Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [morning, const SizedBox(height: 16), evening],
                    );
                  }
                  return Row(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      Expanded(flex: 3, child: morning),
                      const SizedBox(width: 24),
                      Expanded(flex: 2, child: evening),
                    ],
                  );
                },
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _EveningSessionOverviewCard extends StatelessWidget {
  final SessionModel? session;
  final List<ScheduledActivityModel> eveningActivities;
  final VoidCallback onTap;

  const _EveningSessionOverviewCard({
    required this.session,
    required this.eveningActivities,
    required this.onTap,
  });

  @override
  Widget build(BuildContext context) {
    final s = session;
    final isDone =
        s != null &&
        (s.status == SessionStatus.completed ||
            (s.totalActivities > 0 &&
                s.completedActivities == s.totalActivities));

    final String topicText;
    if (s == null) {
      topicText = 'Tap to schedule today\'s evening discussion';
    } else if (s.discussionTopic != null && s.discussionTopic!.isNotEmpty) {
      topicText = s.discussionTopic!;
    } else if (eveningActivities.isNotEmpty) {
      topicText = eveningActivities.map((a) => a.title).join(', ');
    } else {
      topicText = s.title;
    }

    return Card(
      elevation: 0,
      color: Colors.white,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(14)),
      child: InkWell(
        onTap: onTap,
        child: Column(
          children: [
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              color: AppTheme.navyBlue,
              child: Row(
                children: [
                  const Icon(
                    Icons.nightlight_outlined,
                    color: Colors.white,
                    size: 32,
                  ),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          s?.title ?? 'Evening Session',
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            color: Colors.white,
                            fontSize: 17,
                            fontWeight: FontWeight.bold,
                          ),
                        ),
                        const Text(
                          'Discussion Topic',
                          style: TextStyle(color: Colors.white70, fontSize: 12),
                        ),
                      ],
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 5,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.white,
                      borderRadius: BorderRadius.circular(14),
                    ),
                    child: const Text(
                      'Today',
                      style: TextStyle(
                        fontWeight: FontWeight.bold,
                        color: AppTheme.navyBlue,
                        fontSize: 12,
                      ),
                    ),
                  ),
                ],
              ),
            ),
            Container(
              width: double.infinity,
              padding: const EdgeInsets.all(14),
              color: Colors.white,
              child: Column(
                children: [
                  Container(
                    width: double.infinity,
                    padding: const EdgeInsets.symmetric(
                      horizontal: 12,
                      vertical: 10,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.cardSoftBlue,
                      borderRadius: BorderRadius.circular(12),
                    ),
                    child: Row(
                      children: [
                        const Icon(
                          Icons.groups_outlined,
                          size: 24,
                          color: AppTheme.navyBlue,
                        ),
                        const SizedBox(width: 10),
                        Expanded(
                          child: Text(
                            topicText,
                            maxLines: 2,
                            overflow: TextOverflow.ellipsis,
                            style: const TextStyle(
                              fontSize: 15,
                              fontWeight: FontWeight.bold,
                              color: AppTheme.deepNavy,
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                  const SizedBox(height: 10),
                  Wrap(
                    spacing: 14,
                    runSpacing: 8,
                    crossAxisAlignment: WrapCrossAlignment.center,
                    children: [
                      Text(
                        s != null
                            ? DateTimeUtils.formatTimeRange(
                                s.startMinutes,
                                s.endMinutes,
                              )
                            : 'Not scheduled yet',
                        style: const TextStyle(
                          fontSize: 13,
                          fontWeight: FontWeight.bold,
                          color: AppTheme.deepNavy,
                        ),
                      ),
                      Container(
                        padding: const EdgeInsets.symmetric(
                          horizontal: 12,
                          vertical: 5,
                        ),
                        decoration: BoxDecoration(
                          color: s == null
                              ? AppTheme.cardLightBlue
                              : (isDone
                                    ? AppTheme.completedGreenBg
                                    : AppTheme.pendingYellowBg),
                          borderRadius: BorderRadius.circular(14),
                        ),
                        child: Text(
                          s == null
                              ? 'Schedule Now'
                              : (isDone
                                    ? 'Completed'
                                    : '${s.completedActivities}/${s.totalActivities} Pending'),
                          style: TextStyle(
                            color: s == null
                                ? AppTheme.navyBlue
                                : (isDone
                                      ? AppTheme.completedGreenText
                                      : AppTheme.pendingYellowText),
                            fontWeight: FontWeight.bold,
                            fontSize: 12,
                          ),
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
    );
  }
}
