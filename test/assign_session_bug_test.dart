import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_project/core/theme/app_theme.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/screens/morning/morning_workspace.dart';
import 'package:mini_project/services/morning_repository.dart';

class _Repo extends MorningRepository {
  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<void> triggerPushDispatch() async {}

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': [
      {
        'id': 'advisor-1',
        'role': 'advisor',
        'status': 'active',
        'full_name': 'Advisor One',
        'email': 'a@example.invalid',
      },
      {
        'id': 'intern-1',
        'role': 'user',
        'status': 'active',
        'advisor_id': 'advisor-1',
        'full_name': 'Intern One',
        'email': 'i1@example.invalid',
      },
    ],
    'groups': [
      {
        'id': 'group-1',
        'advisor_id': 'advisor-1',
        'name': 'G1',
        'day_label': 'Day 1',
      },
    ],
    'memberships': [
      {
        'id': 'm-1',
        'group_id': 'group-1',
        'intern_id': 'intern-1',
        'activity': 'host',
      },
    ],
    'sessions': [
      {
        'id': 'session-1',
        'advisor_id': 'advisor-1',
        'session_date': '2026-12-20',
        'status': 'scheduled',
      },
    ],
    'assignments': [],
  };

  @override
  Future<void> command(String action, MorningRow args) async {
    await Future<void>.delayed(const Duration(milliseconds: 20));
  }
}

void main() {
  testWidgets('Advisor Sessions -> Assign session -> Save Morning Session', (
    tester,
  ) async {
    await tester.pumpWidget(
      MaterialApp(
        theme: AppTheme.lightTheme,
        home: MorningWorkspace(
          role: UserRole.advisor,
          userId: 'advisor-1',
          repository: _Repo(),
        ),
      ),
    );
    await tester.pumpAndSettle();

    // Tap Sessions tab in bottom navigation bar.
    await tester.tap(find.widgetWithText(NavigationDestination, 'Sessions'));
    await tester.pumpAndSettle();

    // Tap Assign session FAB.
    await tester.tap(find.text('Assign session'));
    await tester.pumpAndSettle();

    // Tap Save Morning Session inside bottom sheet.
    await tester.tap(find.text('Save Morning Session'));
    await tester.pump();
    await tester.pump(const Duration(milliseconds: 50));
    await tester.pumpAndSettle();

    expect(tester.takeException(), isNull);
  });
}
