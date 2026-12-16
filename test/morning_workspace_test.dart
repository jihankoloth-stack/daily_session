import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:mini_project/models/user_model.dart';
import 'package:mini_project/screens/morning/morning_workspace.dart';
import 'package:mini_project/services/morning_repository.dart';

class _FixtureRepository extends MorningRepository {
  @override
  Stream<void> watch(String userId) => const Stream.empty();

  @override
  Future<Map<String, List<MorningRow>>> load(String role) async => {
    'people': [
      {'id': 'advisor-one', 'role': 'advisor', 'full_name': 'Advisor One'},
      {'id': 'intern-one', 'role': 'user', 'full_name': 'Intern One'},
    ],
  };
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
      final target = switch (role) {
        UserRole.admin => 'Advisors',
        UserRole.advisor => 'Interns',
        UserRole.user => 'My Topics',
      };
      await tester.tap(find.widgetWithText(NavigationDestination, target));
      await tester.pumpAndSettle();
      if (role == UserRole.admin) {
        expect(find.text('Advisor One'), findsOneWidget);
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
}
