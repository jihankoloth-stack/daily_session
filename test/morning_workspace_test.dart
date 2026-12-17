import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/screens/morning/morning_workspace.dart';
import 'package:mini_project/services/morning_repository.dart';

class _FixtureRepository extends MorningRepository {
  bool failUsersFetch = false;
  final List<String> fetchedAdvisorIds = [];

  final List<MorningRow> _people = [
    {
      'id': 'advisor-one',
      'role': 'advisor',
      'status': 'active',
      'full_name': 'Advisor One',
      'email': 'advisor1@example.invalid',
    },
    {
      'id': 'advisor-two',
      'role': 'advisor',
      'status': 'active',
      'full_name': 'Advisor Two',
      'email': 'advisor2@example.invalid',
    },
    {
      'id': 'advisor-inactive',
      'role': 'advisor',
      'status': 'inactive',
      'full_name': 'Inactive Advisor',
      'email': 'inactive@example.invalid',
    },
    {
      'id': 'intern-one',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-one',
      'full_name': 'Intern One',
      'email': 'intern1@example.invalid',
    },
    {
      'id': 'intern-two',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-one',
      'full_name': 'Intern Two',
      'email': 'intern2@example.invalid',
    },
  ];

  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<void> triggerPushDispatch() async {}

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': _people,
    'sessions': [
      {
        'id': 'session-1',
        'advisor_id': 'advisor-one',
        'session_date': '2026-12-20',
        'status': 'scheduled',
      },
    ],
  };

  @override
  Future<List<MorningRow>> fetchUsersForAdvisor(String advisorId) async {
    fetchedAdvisorIds.add(advisorId);
    if (failUsersFetch) {
      throw Exception('Failed to load assigned users');
    }
    // Include duplicate row to verify deduplication by id.
    final matches = _people
        .where((row) => row['role'] == 'user' && row['advisor_id'] == advisorId)
        .toList();
    if (matches.isNotEmpty) {
      matches.add(Map<String, dynamic>.from(matches.first));
    }
    return matches;
  }
}

void main() {
  for (final role in UserRole.values) {
    testWidgets('${role.name} workspace shows its own navigation', (
      tester,
    ) async {
      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: role,
            userId: 'test-account',
            repository: _FixtureRepository(),
          ),
        ),
      );
      await tester.pumpAndSettle();
      final dashboard = switch (role) {
        UserRole.admin => 'Admin Dashboard',
        UserRole.advisor => 'Advisor Dashboard',
        UserRole.user => 'Intern Dashboard',
      };
      expect(find.text(dashboard), findsOneWidget);

      if (role == UserRole.admin) {
        // Admin has 4 tabs: Home, Advisors, Sessions, Evening Session (no Interns tab).
        expect(find.byType(NavigationDestination), findsNWidgets(4));
        expect(
          find.widgetWithText(NavigationDestination, 'Home'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(NavigationDestination, 'Advisors'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(NavigationDestination, 'Sessions'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(NavigationDestination, 'Evening Session'),
          findsOneWidget,
        );
        expect(
          find.widgetWithText(NavigationDestination, 'Interns'),
          findsNothing,
        );
      } else {
        expect(find.byType(NavigationDestination), findsNWidgets(4));
      }

      final target = switch (role) {
        UserRole.admin => 'Advisors',
        UserRole.advisor => 'Interns',
        UserRole.user => 'My Topics',
      };
      await tester.tap(find.widgetWithText(NavigationDestination, target));
      await tester.pumpAndSettle();
      if (role == UserRole.admin) {
        expect(find.text('Advisor One'), findsOneWidget);
        expect(find.text('Advisor Two'), findsOneWidget);
        expect(find.text('Inactive Advisor'), findsNothing);
        expect(find.text('Intern One'), findsNothing);
      } else if (role == UserRole.advisor) {
        expect(find.text('Intern One'), findsOneWidget);
        expect(find.text('Advisor One'), findsNothing);
      } else {
        expect(find.text('Individual assignments'), findsOneWidget);
        expect(find.text('Group session assignments'), findsOneWidget);
      }
      expect(tester.takeException(), isNull);
    });
  }

  testWidgets(
    'Admin Advisor Details fetches users by advisor_id without manual assignment UI',
    (tester) async {
      final repo = _FixtureRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: UserRole.admin,
            userId: 'admin-1',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Admin Home shows dynamic counts
      expect(find.text('Active Advisors'), findsOneWidget);
      expect(find.text('Normal Users'), findsOneWidget);
      expect(find.text('Morning Sessions'), findsWidgets);

      // Open Advisors tab and verify assigned user counts
      await tester.tap(find.widgetWithText(NavigationDestination, 'Advisors'));
      await tester.pumpAndSettle();
      expect(find.text('2 users assigned'), findsOneWidget);
      expect(find.text('0 users assigned'), findsOneWidget);

      // Tap Advisor One -> opens Advisor Details and fetches users by UUID
      await tester.tap(find.text('Advisor One'));
      await tester.pumpAndSettle();

      expect(repo.fetchedAdvisorIds, contains('advisor-one'));
      expect(find.text('advisor1@example.invalid'), findsOneWidget);
      expect(find.text('Intern One'), findsOneWidget);
      expect(find.text('Intern Two'), findsOneWidget);
      expect(find.text('Assign Interns'), findsNothing);
      expect(find.byType(Checkbox), findsNothing);
      expect(find.byType(CheckboxListTile), findsNothing);

      // Go back and open Advisor Two (0 users) -> displays empty state
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Advisor Two'));
      await tester.pumpAndSettle();

      expect(repo.fetchedAdvisorIds, contains('advisor-two'));
      expect(
        find.text('No users are currently assigned to this Advisor.'),
        findsOneWidget,
      );

      // Switch to Sessions tab and verify existing Sessions view still works
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Sessions'));
      await tester.pumpAndSettle();
      expect(find.text('Morning sessions'), findsOneWidget);
    },
  );

  testWidgets(
    'Advisor workflow: 30 interns, Group 4 creation, per-intern activities, intern cards, and Morning Sessions',
    (tester) async {
      final repo = _AdvisorStatefulRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: UserRole.advisor,
            userId: 'advisor-jihad',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // Scenario 1: Advisor header shows Advisor's name ONLY (no email clutter),
      // 3 summary cards (including Assigned Interns = 30), and NO CRUD or Assigned Interns list on Home
      expect(find.text('Advisor Dashboard'), findsOneWidget);
      expect(find.text('Jihad'), findsOneWidget);
      expect(find.text('jihad@example.invalid'), findsNothing);
      expect(find.text('Assigned Interns'), findsOneWidget);
      expect(find.text('30'), findsOneWidget);
      expect(find.text('View all (30)'), findsNothing);
      expect(find.text('Assigned Groups'), findsOneWidget);
      expect(find.text('New'), findsNothing);
      expect(find.text('Create Group'), findsNothing);

      // Scenario 7 (empty state first): Sessions tab keeps only bottom Assign session FAB (no top duplicate button)
      await tester.tap(find.widgetWithText(NavigationDestination, 'Sessions'));
      await tester.pumpAndSettle();
      expect(find.text('No Morning Sessions Assigned Yet'), findsOneWidget);
      expect(find.text('Assign Session'), findsNothing);
      expect(find.text('Assign Morning Session'), findsNothing);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      expect(find.text('Assign session'), findsOneWidget);

      // Scenario 2: Interns tab displays all 30 assigned interns (scrollable list)
      await tester.tap(find.widgetWithText(NavigationDestination, 'Interns'));
      await tester.pumpAndSettle();
      expect(find.text('Assigned Interns (30)'), findsOneWidget);
      expect(find.text('Intern 04'), findsOneWidget);
      final verticalScrollable = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );
      await tester.scrollUntilVisible(
        find.text('Nashmiya'),
        300,
        scrollable: verticalScrollable.last,
      );
      expect(find.text('Jihan'), findsOneWidget);
      expect(find.text('Jishnu'), findsOneWidget);
      expect(find.text('Nashmiya'), findsOneWidget);

      // Scenario 3: Groups tab keeps only bottom Create group FAB (no top duplicate button)
      await tester.tap(find.widgetWithText(NavigationDestination, 'Groups'));
      await tester.pumpAndSettle();
      expect(find.text('Create Group'), findsNothing);
      expect(find.byType(FloatingActionButton), findsOneWidget);
      await tester.tap(find.byType(FloatingActionButton));
      await tester.pumpAndSettle();

      expect(find.text('Assigned Day (optional)'), findsNothing);
      expect(find.text('Short Code (optional)'), findsNothing);
      expect(find.byType(ChoiceChip), findsNothing);
      expect(find.text('Assignment Date *'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Group Name *'),
        'Group 4',
      );
      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await tester.pumpAndSettle();
      expect(find.text('Please select an assignment date'), findsOneWidget);

      await tester.tap(find.text('Select assignment date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();

      final groupFormScrollable = verticalScrollable.last;
      await tester.scrollUntilVisible(
        find.text('Jihan'),
        300,
        scrollable: groupFormScrollable,
      );
      await tester.tap(find.text('Jihan'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Jishnu'),
        300,
        scrollable: groupFormScrollable,
      );
      await tester.tap(find.text('Jishnu'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Nashmiya'),
        300,
        scrollable: groupFormScrollable,
      );
      await tester.tap(find.text('Nashmiya'));
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(TextButton, 'Save'));
      await tester.pumpAndSettle();

      expect(find.text('Group 4'), findsOneWidget);
      expect(find.text('Date not scheduled'), findsNothing);
      expect(find.textContaining('Assigned Date: '), findsOneWidget);
      expect(find.text('3 interns'), findsOneWidget);

      // Scenario 4: Open Group 4, tap intern -> open activity list, assign distinct activities
      await tester.tap(find.text('Group 4'));
      await tester.pumpAndSettle();

      expect(find.byType(CheckboxListTile), findsNothing);
      expect(find.text('Jishnu'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Nashmiya'),
        200,
        scrollable: verticalScrollable.last,
      );
      expect(find.text('Nashmiya'), findsOneWidget);

      // Tap Nashmiya -> assign Quote of the Day
      await tester.pumpAndSettle();
      await tester.tap(find.text('Nashmiya'));
      await tester.pumpAndSettle();
      expect(find.text('Select Activity'), findsOneWidget);
      expect(find.text('Host'), findsOneWidget);
      expect(find.text('Tech Related News'), findsOneWidget);
      final quoteFinder = find.text('Quote of the Day');
      await tester.scrollUntilVisible(
        quoteFinder,
        200,
        scrollable: verticalScrollable.last,
      );
      expect(quoteFinder, findsOneWidget);
      await tester.tap(quoteFinder);
      await tester.pumpAndSettle();

      // Tap Jishnu -> assign Topic Presentation
      await tester.ensureVisible(find.text('Jishnu'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Jishnu'));
      await tester.pumpAndSettle();
      final topicFinder = find.text('Topic Presentation');
      await tester.scrollUntilVisible(
        topicFinder,
        200,
        scrollable: verticalScrollable.last,
      );
      await tester.tap(topicFinder);
      await tester.pumpAndSettle();

      // Both distinct activities visible inside Group 4, and no intern emails displayed
      expect(find.text('Quote of the Day'), findsOneWidget);
      expect(find.text('Topic Presentation'), findsOneWidget);
      expect(find.text('nashmiya@example.invalid'), findsNothing);
      expect(find.text('jishnu@example.invalid'), findsNothing);

      // Scenario 5: Close and reopen Group 4 -> assignments persist from repository
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.text('Group 4'));
      await tester.pumpAndSettle();
      expect(find.text('Topic Presentation'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Quote of the Day'),
        200,
        scrollable: verticalScrollable.last,
      );
      expect(find.text('Quote of the Day'), findsOneWidget);

      // Assign Morning Session directly from Group Details
      await tester.tap(find.text('Assign Session'));
      await tester.pumpAndSettle();
      expect(find.text('Assign Morning Session'), findsOneWidget);
      await tester.tap(find.text('Save Morning Session'));
      await tester.pumpAndSettle();

      // Verify Home Dashboard Assigned Groups card now displays the formatted assigned date
      await tester.pageBack();
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(NavigationDestination, 'Home'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.text('Group 4'),
        200,
        scrollable: verticalScrollable.last,
      );
      expect(find.text('Date not scheduled'), findsNothing);
      expect(find.byIcon(Icons.calendar_today_outlined), findsWidgets);

      // Back out to Sessions tab and confirm Calendar, Morning Session, push dispatch, and individual activities show
      await tester.tap(find.widgetWithText(NavigationDestination, 'Sessions'));
      await tester.pumpAndSettle();
      expect(repo.pushDispatchCalls, greaterThanOrEqualTo(1));
      expect(find.text('No Morning Sessions Assigned Yet'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Group 4'),
        200,
        scrollable: verticalScrollable.last,
      );
      expect(find.text('Group 4'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Jishnu – Topic Presentation'),
        200,
        scrollable: verticalScrollable.last,
      );
      expect(find.text('Nashmiya – Quote of the Day'), findsOneWidget);
      expect(find.text('Jishnu – Topic Presentation'), findsOneWidget);

      // Scenario 6: Intern details shows clean cards (no old 'Assign Topic' dropdown bar)
      await tester.tap(find.widgetWithText(NavigationDestination, 'Interns'));
      await tester.pumpAndSettle();
      await tester.scrollUntilVisible(
        find.byType(TextField),
        -300,
        scrollable: verticalScrollable.last,
      );
      await tester.enterText(find.byType(TextField), 'Nashmiya');
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(ListTile, 'Nashmiya'));
      await tester.pumpAndSettle();
      expect(find.text('Individual Assignments'), findsOneWidget);
      expect(find.text('Quote of the Day'), findsWidgets);
      expect(find.text('Assign Topic'), findsNothing);
      expect(find.text('nashmiya@example.invalid'), findsNothing);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Intern Home Dashboard shows Today Activity, Upcoming Activity, and Advisor',
    (tester) async {
      final istNow = DateTime.now().toUtc().add(
        const Duration(hours: 5, minutes: 30),
      );
      final today = DateUtils.dateOnly(istNow);
      final tomorrow = today.add(const Duration(days: 1));
      String fmt(DateTime d) =>
          '${d.year.toString().padLeft(4, '0')}-${d.month.toString().padLeft(2, '0')}-${d.day.toString().padLeft(2, '0')}';

      final repo = _InternHomeRepository(
        todayKey: fmt(today),
        tomorrowKey: fmt(tomorrow),
      );

      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: UserRole.user,
            userId: 'intern-ashmil',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Intern Dashboard'), findsOneWidget);
      expect(find.text("Today's Activity"), findsOneWidget);
      expect(find.text('Host'), findsOneWidget);
      expect(find.text('Upcoming Activity'), findsOneWidget);
      expect(find.text('Tech Related News'), findsOneWidget);
      expect(find.text('Advisor Jihad'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Advisor Home Assigned Group Cards show each group formatted date or Date not scheduled',
    (tester) async {
      final repo = _AdvisorMultiGroupDateRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: UserRole.advisor,
            userId: 'advisor-jihad',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      final listScrollable = find.byWidgetPredicate(
        (widget) =>
            widget is Scrollable && widget.axisDirection == AxisDirection.down,
      );

      expect(find.text('Group 1'), findsOneWidget);
      expect(find.text('Assigned Date: 18 December 2026'), findsOneWidget);
      expect(find.textContaining('Ashmil'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Intern 08'),
        200,
        scrollable: listScrollable.last,
      );
      expect(find.text('Intern 08'), findsOneWidget);
      expect(find.textContaining('more interns'), findsNothing);
      await tester.scrollUntilVisible(
        find.text('Assigned Date: 19 December 2026'),
        200,
        scrollable: listScrollable.last,
      );
      expect(find.text('Group 2'), findsWidgets);
      expect(find.text('Assigned Date: 19 December 2026'), findsOneWidget);
      await tester.scrollUntilVisible(
        find.text('Group 3'),
        200,
        scrollable: listScrollable.last,
      );
      expect(find.text('Group 3'), findsOneWidget);
      expect(find.text('Date not scheduled'), findsOneWidget);
      expect(find.text('ashmil@example.invalid'), findsNothing);
      expect(find.byIcon(Icons.calendar_today_outlined), findsWidgets);

      // Tapping a group card on Home opens Read-Only Group Details (no CRUD / session assignment)
      await tester.scrollUntilVisible(
        find.text('Assigned Date: 18 December 2026'),
        -200,
        scrollable: listScrollable.last,
      );
      await tester.tap(find.text('Assigned Date: 18 December 2026'));
      await tester.pumpAndSettle();
      expect(find.text('Group Interns & Activities'), findsOneWidget);
      expect(find.byTooltip('Edit Group'), findsNothing);
      expect(find.byTooltip('Delete Group'), findsNothing);
      expect(find.text('Assign Session'), findsNothing);
      expect(find.text('Add'), findsNothing);
      expect(find.text('Ashmil'), findsOneWidget);
      expect(find.text('Host'), findsOneWidget);
      await tester.tap(find.text('Ashmil'));
      await tester.pumpAndSettle();
      expect(find.text('Select Activity'), findsNothing);
      await tester.pageBack();
      await tester.pumpAndSettle();
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Advisor marks intern On Leave, confirms next-group rotation replacement, and can cancel replacement',
    (tester) async {
      final istNow = DateTime.now().toUtc().add(
        const Duration(hours: 5, minutes: 30),
      );
      final today = DateUtils.dateOnly(istNow);
      final todayKey =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      final repo = _LeaveReplacementRepository(todayKey: todayKey);
      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: UserRole.advisor,
            userId: 'advisor-jihad',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      await tester.tap(find.widgetWithText(NavigationDestination, 'Sessions'));
      await tester.pumpAndSettle();
      final scrollable = find.byWidgetPredicate(
        (w) => w is Scrollable && w.axisDirection == AxisDirection.down,
      );
      await tester.scrollUntilVisible(
        find.text('Shamily – Host'),
        200,
        scrollable: scrollable.last,
      );
      await tester.ensureVisible(find.text('Group 1'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Group 1'));
      await tester.pumpAndSettle();

      expect(find.text('Shamily'), findsOneWidget);
      expect(find.text('Host'), findsOneWidget);
      expect(find.text('Present'), findsWidgets);

      // Mark Shamily On Leave
      await tester.tap(find.widgetWithText(OutlinedButton, 'Mark On Leave').first);
      await tester.pumpAndSettle();
      expect(find.text('On Leave'), findsOneWidget);
      expect(find.text('Find Replacement'), findsOneWidget);

      // Open replacement review sheet -> suggested candidate from Group 2 (Muhammed)
      await tester.tap(find.text('Find Replacement'));
      await tester.pumpAndSettle();
      expect(find.text('Review & Confirm Replacement'), findsOneWidget);
      expect(
        find.text('Host – Originally assigned to Shamily'),
        findsOneWidget,
      );
      expect(find.text('Suggested by Next-Group Rotation'), findsOneWidget);
      expect(find.text('Muhammed · Group 2'), findsOneWidget);

      await tester.tap(find.text('Confirm Replacement'));
      await tester.pumpAndSettle();

      expect(repo.pushDispatchCalls, greaterThanOrEqualTo(1));
      expect(find.text('Active Leave Replacements'), findsOneWidget);
      expect(
        find.text('Host – Originally assigned to Shamily'),
        findsOneWidget,
      );
      expect(find.text('Replacement: Muhammed (Group 2)'), findsOneWidget);
      expect(find.text('Replacement: Muhammed'), findsOneWidget);

      // Original membership remains preserved in repository
      expect(
        repo.memberships.any(
          (m) =>
              m['group_id'] == 'g-1' &&
              m['intern_id'] == 'intern-shamily' &&
              m['activity'] == 'host',
        ),
        isTrue,
      );

      // Cancel replacement via confirmation dialog
      await tester.tap(find.widgetWithText(TextButton, 'Cancel'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await tester.pumpAndSettle();
      expect(find.text('Active Leave Replacements'), findsNothing);
      expect(find.text('Find Replacement'), findsOneWidget);
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Replacement intern sees reassigned activity on Intern Home Dashboard',
    (tester) async {
      final istNow = DateTime.now().toUtc().add(
        const Duration(hours: 5, minutes: 30),
      );
      final today = DateUtils.dateOnly(istNow);
      final todayKey =
          '${today.year.toString().padLeft(4, '0')}-${today.month.toString().padLeft(2, '0')}-${today.day.toString().padLeft(2, '0')}';

      final repo = _LeaveReplacementRepository(
        todayKey: todayKey,
        seedActiveReplacement: true,
      );
      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: UserRole.user,
            userId: 'intern-muhammed',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      expect(find.text('Intern Dashboard'), findsOneWidget);
      expect(find.text("Today's Activity"), findsOneWidget);
      expect(find.text('Host'), findsOneWidget);
      expect(
        find.text('Replacement · Originally assigned to Shamily'),
        findsOneWidget,
      );
      expect(tester.takeException(), isNull);
    },
  );

  testWidgets(
    'Admin Evening Session topic management: Home FAB, 2-field form, sorted list, edit, and delete',
    (tester) async {
      final repo = _AdminEveningTopicRepository();
      await tester.pumpWidget(
        MaterialApp(
          home: MorningWorkspace(
            role: UserRole.admin,
            userId: 'admin-1',
            repository: repo,
          ),
        ),
      );
      await tester.pumpAndSettle();

      // 1. Admin Home displays Add Evening Session FAB
      expect(find.text('Admin Dashboard'), findsOneWidget);
      expect(
        find.widgetWithText(FloatingActionButton, 'Add Evening Session'),
        findsOneWidget,
      );

      // 2. Tap FAB -> opens Add Evening Session form containing ONLY Topic and Date
      await tester.tap(
        find.widgetWithText(FloatingActionButton, 'Add Evening Session'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Topic *'), findsOneWidget);
      expect(find.text('Date *'), findsOneWidget);
      expect(find.byType(TextFormField), findsOneWidget);
      expect(find.text('Group'), findsNothing);
      expect(find.text('Duration'), findsNothing);

      // Validate required fields then submit
      await tester.tap(find.text('Save Topic'));
      await tester.pumpAndSettle();
      expect(find.text('Please enter an evening session topic'), findsOneWidget);
      expect(find.text('Please select a date'), findsOneWidget);

      await tester.enterText(
        find.widgetWithText(TextFormField, 'Topic *'),
        'Importance of Teamwork',
      );
      await tester.tap(find.text('Select date'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('OK'));
      await tester.pumpAndSettle();
      await tester.tap(find.text('Save Topic'));
      await tester.pumpAndSettle();

      // 3. Open Evening Session bottom navigation tab -> sorted by scheduled_date
      await tester.tap(
        find.widgetWithText(NavigationDestination, 'Evening Session'),
      );
      await tester.pumpAndSettle();
      expect(find.text('Importance of Teamwork'), findsOneWidget);
      expect(
        find.text('How Technology Changes Our Daily Life'),
        findsOneWidget,
      );
      expect(find.text('January 5, 2027'), findsOneWidget);
      expect(find.text('March 15, 2027'), findsOneWidget);

      // Verify reverse chronological order: March 15, 2027 (top) -> January 5, 2027 -> Today
      final marY = tester.getTopLeft(find.text('March 15, 2027')).dy;
      final janY = tester.getTopLeft(find.text('January 5, 2027')).dy;
      final teamY = tester.getTopLeft(find.text('Importance of Teamwork')).dy;
      expect(marY, lessThan(janY));
      expect(janY, lessThan(teamY));

      // 4. Edit existing topic
      await tester.tap(find.byTooltip('Topic options').last);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Edit'));
      await tester.pumpAndSettle();
      expect(find.text('Edit Evening Session'), findsOneWidget);
      await tester.enterText(
        find.widgetWithText(TextFormField, 'Topic *'),
        'What is your opinion about Corporate Life and Normal Life?',
      );
      await tester.tap(find.text('Update Topic'));
      await tester.pumpAndSettle();
      expect(
        find.text('What is your opinion about Corporate Life and Normal Life?'),
        findsOneWidget,
      );

      // 5. Delete newest-date topic (first card at top)
      await tester.tap(find.byTooltip('Topic options').first);
      await tester.pumpAndSettle();
      await tester.tap(find.text('Delete'));
      await tester.pumpAndSettle();
      await tester.tap(find.widgetWithText(FilledButton, 'Confirm'));
      await tester.pumpAndSettle();
      expect(
        find.text('Is Teamwork More Important Than Individual Talent?'),
        findsNothing,
      );
      expect(tester.takeException(), isNull);
    },
  );
}

class _AdminEveningTopicRepository extends MorningRepository {
  final List<MorningRow> _eveningTopics = [
    {
      'id': 'ev-2',
      'topic': 'Is Teamwork More Important Than Individual Talent?',
      'scheduled_date': '2027-03-15',
      'created_at': '2026-12-17T10:01:00Z',
    },
    {
      'id': 'ev-1',
      'topic': 'How Technology Changes Our Daily Life',
      'scheduled_date': '2027-01-05',
      'created_at': '2026-12-17T10:00:00Z',
    },
  ];
  int _seq = 3;

  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': [
      {
        'id': 'advisor-one',
        'role': 'advisor',
        'status': 'active',
        'full_name': 'Advisor One',
      },
    ],
    'sessions': const [],
    'evening_topics': List<MorningRow>.from(_eveningTopics),
  };

  @override
  Future<void> createEveningTopic({
    required String topic,
    required String scheduledDate,
  }) async {
    _eveningTopics.add({
      'id': 'ev-${_seq++}',
      'topic': topic,
      'scheduled_date': scheduledDate,
      'created_at': DateTime.now().toUtc().toIso8601String(),
    });
  }

  @override
  Future<void> updateEveningTopic({
    required String id,
    required String topic,
    required String scheduledDate,
  }) async {
    final idx = _eveningTopics.indexWhere((row) => row['id'] == id);
    if (idx >= 0) {
      _eveningTopics[idx] = {
        ..._eveningTopics[idx],
        'topic': topic,
        'scheduled_date': scheduledDate,
      };
    }
  }

  @override
  Future<void> deleteEveningTopic(String id) async {
    _eveningTopics.removeWhere((row) => row['id'] == id);
  }
}

class _LeaveReplacementRepository extends MorningRepository {
  _LeaveReplacementRepository({
    required this.todayKey,
    this.seedActiveReplacement = false,
  }) {
    if (seedActiveReplacement) {
      _leaves.add({
        'id': 'leave-1',
        'advisor_id': 'advisor-jihad',
        'session_date': todayKey,
        'intern_id': 'intern-shamily',
        'status': 'absent',
      });
      _replacements.add({
        'id': 'rep-1',
        'advisor_id': 'advisor-jihad',
        'session_id': 's-today',
        'assignment_id': 'a-1',
        'session_date': todayKey,
        'source_group_id': 'g-1',
        'replacement_group_id': 'g-2',
        'original_intern_id': 'intern-shamily',
        'replacement_intern_id': 'intern-muhammed',
        'activity': 'host',
        'status': 'active',
      });
    }
  }

  final String todayKey;
  final bool seedActiveReplacement;
  int pushDispatchCalls = 0;

  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<void> triggerPushDispatch() async {
    pushDispatchCalls++;
  }

  final List<MorningRow> _people = [
    {
      'id': 'advisor-jihad',
      'role': 'advisor',
      'status': 'active',
      'full_name': 'Jihad',
    },
    {
      'id': 'intern-shamily',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-jihad',
      'full_name': 'Shamily',
    },
    {
      'id': 'intern-muhammed',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-jihad',
      'full_name': 'Muhammed',
    },
    {
      'id': 'intern-nashmiya',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-jihad',
      'full_name': 'Nashmiya',
    },
  ];

  final List<MorningRow> _groups = [
    {'id': 'g-1', 'advisor_id': 'advisor-jihad', 'code': 'G1', 'name': 'Group 1'},
    {'id': 'g-2', 'advisor_id': 'advisor-jihad', 'code': 'G2', 'name': 'Group 2'},
    {'id': 'g-3', 'advisor_id': 'advisor-jihad', 'code': 'G3', 'name': 'Group 3'},
  ];

  final List<MorningRow> memberships = [
    {
      'advisor_id': 'advisor-jihad',
      'group_id': 'g-1',
      'intern_id': 'intern-shamily',
      'activity': 'host',
    },
    {
      'advisor_id': 'advisor-jihad',
      'group_id': 'g-2',
      'intern_id': 'intern-muhammed',
      'activity': 'tech_related_news',
    },
    {
      'advisor_id': 'advisor-jihad',
      'group_id': 'g-3',
      'intern_id': 'intern-nashmiya',
      'activity': 'international_news',
    },
  ];

  late final List<MorningRow> _sessions = [
    {
      'id': 's-today',
      'advisor_id': 'advisor-jihad',
      'session_date': todayKey,
      'status': 'scheduled',
    },
  ];

  final List<MorningRow> _assignments = [
    {
      'id': 'a-1',
      'session_id': 's-today',
      'advisor_id': 'advisor-jihad',
      'group_id': 'g-1',
      'group_name': 'Group 1',
      'category': 'host',
      'status': 'scheduled',
    },
  ];

  final List<MorningRow> _participants = [
    {
      'assignment_id': 'a-1',
      'intern_id': 'intern-shamily',
      'activity': 'host',
      'status': 'pending',
    },
  ];

  final List<MorningRow> _leaves = [];
  final List<MorningRow> _replacements = [];
  int _seq = 1;

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': _people,
    'groups': List<MorningRow>.from(_groups),
    'memberships': List<MorningRow>.from(memberships),
    'sessions': List<MorningRow>.from(_sessions),
    'assignments': List<MorningRow>.from(_assignments),
    'participants': List<MorningRow>.from(_participants),
    'leaves': List<MorningRow>.from(_leaves),
    'replacements': List<MorningRow>.from(_replacements),
  };

  @override
  Future<Map<String, dynamic>> suggestReplacement(
    String assignmentId,
    String originalInternId,
  ) async => {
    'suggested': {
      'intern_id': 'intern-muhammed',
      'full_name': 'Muhammed',
      'group_id': 'g-2',
      'group_name': 'Group 2',
    },
    'candidates': [
      {
        'intern_id': 'intern-muhammed',
        'full_name': 'Muhammed',
        'group_id': 'g-2',
        'group_name': 'Group 2',
      },
      {
        'intern_id': 'intern-nashmiya',
        'full_name': 'Nashmiya',
        'group_id': 'g-3',
        'group_name': 'Group 3',
      },
    ],
    'fallback_candidates': const [],
  };

  @override
  Future<void> command(String action, MorningRow args) async {
    if (action == 'mark_intern_leave') {
      _leaves.removeWhere(
        (l) => l['intern_id'] == args['intern_id'] && l['session_date'] == todayKey,
      );
      _leaves.add({
        'id': 'leave-${_seq++}',
        'advisor_id': 'advisor-jihad',
        'session_date': todayKey,
        'intern_id': args['intern_id'],
        'status': args['status'],
      });
    } else if (action == 'confirm_replacement') {
      _replacements.add({
        'id': 'rep-${_seq++}',
        'advisor_id': 'advisor-jihad',
        'session_id': 's-today',
        'assignment_id': args['assignment_id'],
        'session_date': todayKey,
        'source_group_id': 'g-1',
        'replacement_group_id': 'g-2',
        'original_intern_id': args['original_intern_id'],
        'replacement_intern_id': args['replacement_intern_id'],
        'activity': 'host',
        'status': 'active',
      });
    } else if (action == 'cancel_replacement') {
      final idx = _replacements.indexWhere(
        (r) => r['id'] == args['replacement_id'],
      );
      if (idx >= 0) {
        _replacements[idx] = {..._replacements[idx], 'status': 'cancelled'};
      }
    }
  }
}

class _AdvisorMultiGroupDateRepository extends MorningRepository {
  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<void> triggerPushDispatch() async {}

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': [
      {
        'id': 'advisor-jihad',
        'role': 'advisor',
        'status': 'active',
        'full_name': 'Jihad',
      },
      {
        'id': 'intern-1',
        'role': 'user',
        'status': 'active',
        'advisor_id': 'advisor-jihad',
        'full_name': 'Ashmil',
        'email': 'ashmil@example.invalid',
      },
      for (var i = 2; i <= 8; i++)
        {
          'id': 'intern-$i',
          'role': 'user',
          'status': 'active',
          'advisor_id': 'advisor-jihad',
          'full_name': 'Intern ${i.toString().padLeft(2, '0')}',
          'email': 'intern$i@example.invalid',
        },
    ],
    'groups': [
      {'id': 'g-1', 'advisor_id': 'advisor-jihad', 'code': 'G1', 'name': 'Group 1'},
      {'id': 'g-2', 'advisor_id': 'advisor-jihad', 'code': 'G2', 'name': 'Group 2'},
      {'id': 'g-3', 'advisor_id': 'advisor-jihad', 'code': 'G3', 'name': 'Group 3'},
    ],
    'memberships': [
      {
        'advisor_id': 'advisor-jihad',
        'group_id': 'g-1',
        'intern_id': 'intern-1',
        'activity': 'host',
      },
      for (var i = 2; i <= 8; i++)
        {
          'advisor_id': 'advisor-jihad',
          'group_id': 'g-1',
          'intern_id': 'intern-$i',
        },
    ],
    'sessions': [
      {
        'id': 's-1',
        'advisor_id': 'advisor-jihad',
        'session_date': '2026-12-18',
        'status': 'scheduled',
      },
      {
        'id': 's-2',
        'advisor_id': 'advisor-jihad',
        'session_date': '2026-12-19',
        'status': 'scheduled',
      },
    ],
    'assignments': [
      {
        'id': 'a-1',
        'session_id': 's-1',
        'advisor_id': 'advisor-jihad',
        'group_id': 'g-1',
        'group_name': 'Group 1',
        'status': 'scheduled',
      },
      {
        'id': 'a-2',
        'session_id': 's-2',
        'advisor_id': 'advisor-jihad',
        'group_id': 'g-2',
        'group_name': 'Group 2',
        'status': 'scheduled',
      },
    ],
  };
}

class _InternHomeRepository extends MorningRepository {
  _InternHomeRepository({required this.todayKey, required this.tomorrowKey});

  final String todayKey;
  final String tomorrowKey;

  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<void> triggerPushDispatch() async {}

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': [
      {
        'id': 'advisor-jihad',
        'role': 'advisor',
        'status': 'active',
        'full_name': 'Advisor Jihad',
      },
      {
        'id': 'intern-ashmil',
        'role': 'user',
        'status': 'active',
        'advisor_id': 'advisor-jihad',
        'full_name': 'Ashmil',
      },
    ],
    'sessions': [
      {
        'id': 'sess-today',
        'advisor_id': 'advisor-jihad',
        'session_date': todayKey,
        'status': 'scheduled',
      },
      {
        'id': 'sess-tomorrow',
        'advisor_id': 'advisor-jihad',
        'session_date': tomorrowKey,
        'status': 'scheduled',
      },
    ],
    'assignments': [
      {
        'id': 'assign-today',
        'session_id': 'sess-today',
        'advisor_id': 'advisor-jihad',
        'group_id': 'grp-1',
        'group_name': 'Group 1',
        'category': 'host',
        'day_label': 'First Day',
        'status': 'scheduled',
      },
      {
        'id': 'assign-tomorrow',
        'session_id': 'sess-tomorrow',
        'advisor_id': 'advisor-jihad',
        'group_id': 'grp-1',
        'group_name': 'Group 1',
        'category': 'tech_related_news',
        'day_label': 'Second Day',
        'status': 'scheduled',
      },
    ],
    'participants': [
      {
        'assignment_id': 'assign-today',
        'intern_id': 'intern-ashmil',
        'activity': 'host',
        'status': 'pending',
      },
      {
        'assignment_id': 'assign-tomorrow',
        'intern_id': 'intern-ashmil',
        'activity': 'tech_related_news',
        'status': 'pending',
      },
    ],
  };
}

class _AdvisorStatefulRepository extends MorningRepository {
  int pushDispatchCalls = 0;

  @override
  Future<void> triggerPushDispatch() async {
    pushDispatchCalls++;
  }
  late final List<MorningRow> _people = [
    {
      'id': 'advisor-jihad',
      'role': 'advisor',
      'status': 'active',
      'full_name': 'Jihad',
      'email': 'jihad@example.invalid',
    },
    {
      'id': 'intern-nashmiya',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-jihad',
      'full_name': 'Nashmiya',
      'email': 'nashmiya@example.invalid',
    },
    {
      'id': 'intern-jishnu',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-jihad',
      'full_name': 'Jishnu',
      'email': 'jishnu@example.invalid',
    },
    {
      'id': 'intern-jihan',
      'role': 'user',
      'status': 'active',
      'advisor_id': 'advisor-jihad',
      'full_name': 'Jihan',
      'email': 'jihan.intern@example.invalid',
    },
    for (var i = 4; i <= 30; i++)
      {
        'id': 'intern-$i',
        'role': 'user',
        'status': 'active',
        'advisor_id': 'advisor-jihad',
        'full_name': 'Intern ${i.toString().padLeft(2, '0')}',
        'email': 'intern$i@example.invalid',
      },
  ];

  final List<MorningRow> _groups = [];
  final List<MorningRow> _memberships = [];
  final List<MorningRow> _sessions = [];
  final List<MorningRow> _assignments = [];
  final List<MorningRow> _participants = [];
  final List<MorningRow> _topics = [];
  int _idSeq = 1;

  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': _people,
    'groups': List<MorningRow>.from(_groups),
    'memberships': List<MorningRow>.from(_memberships),
    'sessions': List<MorningRow>.from(_sessions),
    'assignments': List<MorningRow>.from(_assignments),
    'participants': List<MorningRow>.from(_participants),
    'topics': List<MorningRow>.from(_topics),
  };

  @override
  Future<void> command(String action, MorningRow args) async {
    if (action == 'save_group') {
      final groupId = (args['group_id'] as String?) ?? 'group-${_idSeq++}';
      final existingIdx = _groups.indexWhere((g) => g['id'] == groupId);
      final groupRow = <String, dynamic>{
        'id': groupId,
        'advisor_id': 'advisor-jihad',
        'code': (args['code'] as String?) ?? 'G${_groups.length + 1}',
        'name': args['name'],
        'day_label': args['day_label'],
      };
      if (existingIdx >= 0) {
        _groups[existingIdx] = groupRow;
      } else {
        _groups.add(groupRow);
      }

      if (args['members'] is List) {
        final members = List<Map<String, dynamic>>.from(
          args['members'] as List,
        );
        if (args['replace_members'] == true) {
          _memberships.removeWhere((m) => m['group_id'] == groupId);
        }
        for (final m in members) {
          _memberships.add({
            'advisor_id': 'advisor-jihad',
            'group_id': groupId,
            'intern_id': m['intern_id'],
            'activity': m['activity'],
            'activity_notes': m['activity_notes'],
          });
        }
      }

      if (args['session_date'] is String &&
          (args['session_date'] as String).isNotEmpty) {
        final sessionDate = args['session_date'] as String;
        for (var i = 0; i < _assignments.length; i++) {
          if (_assignments[i]['group_id'] == groupId &&
              _assignments[i]['status'] == 'scheduled') {
            _assignments[i] = {..._assignments[i], 'status': 'cancelled'};
          }
        }
        final sessionId = 'session-${_idSeq++}';
        final assignmentId = 'assign-${_idSeq++}';
        _sessions.add({
          'id': sessionId,
          'advisor_id': 'advisor-jihad',
          'session_date': sessionDate,
          'status': 'scheduled',
        });
        _assignments.add({
          'id': assignmentId,
          'session_id': sessionId,
          'advisor_id': 'advisor-jihad',
          'group_id': groupId,
          'group_name': args['name'],
          'category': 'topic',
          'content': 'Morning session activities for ${args['name']}',
          'scheduled_time': '09:00:00',
          'status': 'scheduled',
        });
        for (final m in _memberships.where((m) => m['group_id'] == groupId)) {
          _participants.add({
            'assignment_id': assignmentId,
            'intern_id': m['intern_id'],
            'activity': m['activity'],
            'notes': m['activity_notes'],
            'status': 'pending',
          });
        }
      }
    } else if (action == 'set_member_activity') {
      final groupId = args['group_id'];
      final internId = args['intern_id'];
      final idx = _memberships.indexWhere(
        (m) => m['group_id'] == groupId && m['intern_id'] == internId,
      );
      if (idx >= 0) {
        _memberships[idx] = {
          ..._memberships[idx],
          'activity': args['activity'],
          'activity_notes': args['activity_notes'],
        };
      } else {
        _memberships.add({
          'advisor_id': 'advisor-jihad',
          'group_id': groupId,
          'intern_id': internId,
          'activity': args['activity'],
          'activity_notes': args['activity_notes'],
        });
      }
      for (final a in _assignments.where(
        (row) => row['group_id'] == groupId && row['status'] == 'scheduled',
      )) {
        final pIdx = _participants.indexWhere(
          (p) => p['assignment_id'] == a['id'] && p['intern_id'] == internId,
        );
        if (pIdx >= 0) {
          _participants[pIdx] = {
            ..._participants[pIdx],
            'activity': args['activity'],
            'notes': args['activity_notes'],
          };
        } else {
          _participants.add({
            'assignment_id': a['id'],
            'intern_id': internId,
            'activity': args['activity'],
            'notes': args['activity_notes'],
            'status': 'pending',
          });
        }
      }
    } else if (action == 'delete_group') {
      final groupId = args['group_id'];
      _groups.removeWhere((g) => g['id'] == groupId);
      _memberships.removeWhere((m) => m['group_id'] == groupId);
      _assignments.removeWhere((a) => a['group_id'] == groupId);
    } else if (action == 'assign_group_session') {
      final groupId = args['group_id'] as String;
      final group = _groups.firstWhere((g) => g['id'] == groupId);
      final sessionDate = (args['session_date'] as String?) ?? '2026-12-20';
      var session = _sessions
          .where((s) => s['session_date'] == sessionDate && s['status'] == 'scheduled')
          .firstOrNull;
      if (session == null) {
        session = {
          'id': 'session-${_idSeq++}',
          'advisor_id': 'advisor-jihad',
          'session_date': sessionDate,
          'status': 'scheduled',
          'day_label': args['day_label'] ?? group['day_label'],
        };
        _sessions.add(session);
      }
      final sessionId = session['id'] as String;
      final existingAssignIdx = _assignments.indexWhere(
        (a) => a['session_id'] == sessionId && a['group_id'] == groupId,
      );
      final assignmentId = existingAssignIdx >= 0
          ? _assignments[existingAssignIdx]['id'] as String
          : 'assign-${_idSeq++}';
      final assignRow = <String, dynamic>{
        'id': assignmentId,
        'session_id': sessionId,
        'advisor_id': 'advisor-jihad',
        'group_id': groupId,
        'group_name': group['name'],
        'category': 'quote',
        'content': args['content'] ?? 'Morning session activities for ${group['name']}',
        'day_label': args['day_label'] ?? group['day_label'],
        'scheduled_time': '09:00:00',
        'status': 'scheduled',
      };
      if (existingAssignIdx >= 0) {
        _assignments[existingAssignIdx] = assignRow;
      } else {
        _assignments.add(assignRow);
      }
      _participants.removeWhere((p) => p['assignment_id'] == assignmentId);
      for (final m in _memberships.where((m) => m['group_id'] == groupId)) {
        _participants.add({
          'assignment_id': assignmentId,
          'intern_id': m['intern_id'],
          'activity': m['activity'],
          'notes': m['activity_notes'],
          'status': 'pending',
        });
      }
    }
  }
}
