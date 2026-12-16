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
        // Admin has exactly 3 tabs: Home, Advisors, Sessions (no Interns tab).
        expect(find.byType(NavigationDestination), findsNWidgets(3));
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
}
