import 'package:mini_project/widgets/app_page_body.dart';
import 'package:flutter/material.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/routes/app_routes.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/providers/session_provider.dart';
import 'package:mini_project/widgets/confirm_dialog.dart';
import 'package:mini_project/widgets/empty_state_widget.dart';
import 'package:provider/provider.dart';

enum _ScheduleTimeFilter { today, upcoming, previous, all }

class ScheduleScreen extends StatefulWidget {
  const ScheduleScreen({super.key});

  @override
  State<ScheduleScreen> createState() => _ScheduleScreenState();
}

class _ScheduleScreenState extends State<ScheduleScreen> {
  _ScheduleTimeFilter _timeFilter = _ScheduleTimeFilter.today;
  SessionType? _typeFilter; // null = All types

  List<SessionModel> _filteredSessions(SessionProvider provider) {
    List<SessionModel> base;
    switch (_timeFilter) {
      case _ScheduleTimeFilter.today:
        base = provider.todaySessions;
        break;
      case _ScheduleTimeFilter.upcoming:
        base = provider.upcomingSessions;
        break;
      case _ScheduleTimeFilter.previous:
        base = provider.previousSessions;
        break;
      case _ScheduleTimeFilter.all:
        base = provider.allSessions;
        break;
    }

    if (_typeFilter != null) {
      return base.where((s) => s.sessionType == _typeFilter).toList();
    }
    return base;
  }

  Future<void> _deleteSession(SessionModel session) async {
    final confirmed = await showConfirmDialog(
      context: context,
      title: 'Delete Schedule?',
      message:
          'Delete "${session.title}" (${DateTimeUtils.formatDateKeyReadable(session.dateKey)}) and all of its scheduled activities?',
    );
    if (!confirmed || !mounted) return;

    final prov = context.read<SessionProvider>();
    final ok = await prov.deleteSession(session.id);
    if (!mounted) return;
    if (ok) {
      ScaffoldMessenger.of(
        context,
      ).showSnackBar(SnackBar(content: Text('"${session.title}" deleted.')));
    } else if (prov.errorMessage != null) {
      ScaffoldMessenger.of(context).showSnackBar(
        SnackBar(
          content: Text(prov.errorMessage!),
          backgroundColor: AppTheme.errorRed,
        ),
      );
    }
  }

  @override
  Widget build(BuildContext context) {
    final provider = context.watch<SessionProvider>();
    final sessions = _filteredSessions(provider);

    return Scaffold(
      appBar: AppBar(
        title: const Text('Schedule'),
        actions: [
          IconButton(
            tooltip: 'Create new session',
            onPressed: () =>
                Navigator.pushNamed(context, AppRoutes.sessionBuilder),
            icon: const Icon(Icons.add_circle_outline),
          ),
        ],
      ),
      body: AppPageBody(
        child: Column(
          children: [
            Container(
              margin: const EdgeInsets.fromLTRB(16, 16, 16, 4),
              padding: const EdgeInsets.fromLTRB(14, 12, 14, 8),
              decoration: BoxDecoration(
                color: Colors.white,
                border: Border.all(color: AppTheme.outline),
                borderRadius: BorderRadius.circular(18),
              ),
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: SegmentedButton<_ScheduleTimeFilter>(
                      segments: [
                        ButtonSegment(
                          value: _ScheduleTimeFilter.today,
                          label: Text(
                            'Today (${provider.todaySessions.length})',
                          ),
                        ),
                        ButtonSegment(
                          value: _ScheduleTimeFilter.upcoming,
                          label: Text(
                            'Upcoming (${provider.upcomingSessions.length})',
                          ),
                        ),
                        ButtonSegment(
                          value: _ScheduleTimeFilter.previous,
                          label: Text(
                            'Previous (${provider.previousSessions.length})',
                          ),
                        ),
                        ButtonSegment(
                          value: _ScheduleTimeFilter.all,
                          label: Text('All (${provider.allSessions.length})'),
                        ),
                      ],
                      selected: {_timeFilter},
                      onSelectionChanged: (set) {
                        setState(() => _timeFilter = set.first);
                      },
                    ),
                  ),
                  const SizedBox(height: 8),
                  SingleChildScrollView(
                    scrollDirection: Axis.horizontal,
                    child: Row(
                      children: [
                        FilterChip(
                          label: const Text('All Types'),
                          selected: _typeFilter == null,
                          onSelected: (_) => setState(() => _typeFilter = null),
                        ),
                        const SizedBox(width: 8),
                        ...SessionType.values.map(
                          (type) => Padding(
                            padding: const EdgeInsets.only(right: 8),
                            child: FilterChip(
                              label: Text('${type.shortLabel} Sessions'),
                              selected: _typeFilter == type,
                              onSelected: (_) => setState(
                                () => _typeFilter = _typeFilter == type
                                    ? null
                                    : type,
                              ),
                            ),
                          ),
                        ),
                      ],
                    ),
                  ),
                ],
              ),
            ),
            Expanded(
              child: provider.isLoading
                  ? const Center(child: CircularProgressIndicator())
                  : sessions.isEmpty
                  ? EmptyStateWidget(
                      icon: Icons.calendar_month_outlined,
                      title: 'No Sessions Found',
                      subtitle:
                          'Create a Morning, Evening, or Custom session with continuous activities and student assignments.',
                      actionLabel: 'Create Schedule',
                      onAction: () => Navigator.pushNamed(
                        context,
                        AppRoutes.sessionBuilder,
                      ),
                    )
                  : ListView.builder(
                      padding: const EdgeInsets.fromLTRB(16, 8, 16, 88),
                      itemCount: sessions.length,
                      itemBuilder: (context, index) {
                        final session = sessions[index];
                        return _SessionCard(
                          session: session,
                          onTap: () => Navigator.pushNamed(
                            context,
                            AppRoutes.sessionDetail,
                            arguments: session.id,
                          ),
                          onEdit: () => Navigator.pushNamed(
                            context,
                            AppRoutes.sessionBuilder,
                            arguments: session,
                          ),
                          onDelete: () => _deleteSession(session),
                        );
                      },
                    ),
            ),
          ],
        ),
      ),
      floatingActionButton: FloatingActionButton.extended(
        onPressed: () => Navigator.pushNamed(context, AppRoutes.sessionBuilder),
        icon: const Icon(Icons.add),
        label: const Text('Create Session'),
      ),
    );
  }
}

class _SessionCard extends StatelessWidget {
  final SessionModel session;
  final VoidCallback onTap;
  final VoidCallback onEdit;
  final VoidCallback onDelete;

  const _SessionCard({
    required this.session,
    required this.onTap,
    required this.onEdit,
    required this.onDelete,
  });

  Color _typeColor(SessionType type) {
    switch (type) {
      case SessionType.morning:
        return AppTheme.primaryColor;
      case SessionType.evening:
        return AppTheme.navyBlue;
      case SessionType.custom:
        return const Color(0xFF0F766E);
    }
  }

  IconData _typeIcon(SessionType type) {
    switch (type) {
      case SessionType.morning:
        return Icons.wb_sunny_outlined;
      case SessionType.evening:
        return Icons.nightlight_outlined;
      case SessionType.custom:
        return Icons.event_note_outlined;
    }
  }

  @override
  Widget build(BuildContext context) {
    final pct = session.completionPercentage;
    final isDone =
        session.status == SessionStatus.completed ||
        (session.totalActivities > 0 &&
            session.completedActivities == session.totalActivities);

    return Card(
      margin: const EdgeInsets.only(bottom: 12),
      color: Colors.white,
      child: InkWell(
        onTap: onTap,
        borderRadius: BorderRadius.circular(14),
        child: Padding(
          padding: const EdgeInsets.all(14),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.start,
            children: [
              Row(
                children: [
                  CircleAvatar(
                    radius: 20,
                    backgroundColor: _typeColor(
                      session.sessionType,
                    ).withValues(alpha: 0.12),
                    child: Icon(
                      _typeIcon(session.sessionType),
                      color: _typeColor(session.sessionType),
                    ),
                  ),
                  const SizedBox(width: 10),
                  Expanded(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.start,
                      children: [
                        Text(
                          session.title,
                          maxLines: 1,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(
                            fontSize: 16,
                            fontWeight: FontWeight.bold,
                            color: AppTheme.deepNavy,
                          ),
                        ),
                        const SizedBox(height: 2),
                        Text(
                          '${DateTimeUtils.formatDateKeyReadable(session.dateKey)} • '
                          '${DateTimeUtils.formatTimeRange(session.startMinutes, session.endMinutes)}',
                          style: const TextStyle(
                            fontSize: 12,
                            color: Colors.black54,
                            fontWeight: FontWeight.w600,
                          ),
                        ),
                      ],
                    ),
                  ),
                  PopupMenuButton<String>(
                    onSelected: (value) {
                      if (value == 'edit') onEdit();
                      if (value == 'delete') onDelete();
                    },
                    itemBuilder: (_) => const [
                      PopupMenuItem(
                        value: 'edit',
                        child: Text('Edit Schedule'),
                      ),
                      PopupMenuItem(
                        value: 'delete',
                        child: Text(
                          'Delete Schedule',
                          style: TextStyle(color: AppTheme.errorRed),
                        ),
                      ),
                    ],
                  ),
                ],
              ),
              if (session.discussionTopic != null &&
                  session.discussionTopic!.trim().isNotEmpty) ...[
                const SizedBox(height: 8),
                Container(
                  width: double.infinity,
                  padding: const EdgeInsets.symmetric(
                    horizontal: 10,
                    vertical: 6,
                  ),
                  decoration: BoxDecoration(
                    color: AppTheme.cardSoftBlue,
                    borderRadius: BorderRadius.circular(8),
                  ),
                  child: Text(
                    'Discussion: ${session.discussionTopic!}',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.w600,
                      color: AppTheme.navyBlue,
                    ),
                  ),
                ),
              ],
              const SizedBox(height: 10),
              Wrap(
                spacing: 8,
                runSpacing: 6,
                crossAxisAlignment: WrapCrossAlignment.center,
                children: [
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: AppTheme.cardLightBlue,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      session.sessionType.shortLabel,
                      style: const TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: AppTheme.deepNavy,
                      ),
                    ),
                  ),
                  Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 8,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: isDone
                          ? AppTheme.completedGreenBg
                          : AppTheme.pendingYellowBg,
                      borderRadius: BorderRadius.circular(8),
                    ),
                    child: Text(
                      session.status.displayName,
                      style: TextStyle(
                        fontSize: 11,
                        fontWeight: FontWeight.bold,
                        color: isDone
                            ? AppTheme.completedGreenText
                            : AppTheme.pendingYellowText,
                      ),
                    ),
                  ),
                  Text(
                    '${session.completedActivities}/${session.totalActivities} done ($pct%)',
                    style: const TextStyle(
                      fontSize: 12,
                      fontWeight: FontWeight.bold,
                      color: AppTheme.navyBlue,
                    ),
                  ),
                ],
              ),
              const SizedBox(height: 6),
              ClipRRect(
                borderRadius: BorderRadius.circular(4),
                child: LinearProgressIndicator(
                  value: session.completionRatio,
                  minHeight: 6,
                  backgroundColor: AppTheme.cardSoftBlue,
                  valueColor: AlwaysStoppedAnimation<Color>(
                    isDone
                        ? AppTheme.completedGreenText
                        : AppTheme.primaryColor,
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
