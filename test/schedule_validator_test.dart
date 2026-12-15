import 'package:flutter_test/flutter_test.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/schedule_validator.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';

void main() {
  group('ScheduleValidator', () {
    test('recalculateAutomaticSlots calculates continuous slots and breaks', () {
      final drafts = [
        const ScheduledActivityDraft(
          id: 'a1',
          categoryId: ActivityCategories.morningQuote,
          categoryName: 'Morning Quote',
          title: 'Morning Quote',
          startMinutes: 0,
          endMinutes: 0,
          durationMinutes: 10,
        ),
        const ScheduledActivityDraft(
          id: 'b1',
          isBreak: true,
          categoryId: ActivityCategories.custom,
          categoryName: 'Break',
          title: 'Water Break',
          startMinutes: 0,
          endMinutes: 0,
          durationMinutes: 5,
        ),
        const ScheduledActivityDraft(
          id: 'a2',
          categoryId: ActivityCategories.topicPresentation,
          categoryName: 'Topic Presentation',
          title: 'Topic Presentation',
          startMinutes: 0,
          endMinutes: 0,
          durationMinutes: 15,
        ),
      ];

      final result = ScheduleValidator.recalculateAutomaticSlots(
        sessionStartMinutes: 540, // 09:00 AM
        items: drafts,
      );

      expect(result[0].startMinutes, 540);
      expect(result[0].endMinutes, 550);
      expect(result[1].startMinutes, 550);
      expect(result[1].endMinutes, 555);
      expect(result[2].startMinutes, 555);
      expect(result[2].endMinutes, 570);
    });

    test('detects end time before start time and out-of-bounds activities', () {
      final drafts = [
        const ScheduledActivityDraft(
          id: 'a1',
          categoryId: ActivityCategories.morningQuote,
          categoryName: 'Morning Quote',
          title: 'Morning Quote',
          startMinutes: 550,
          endMinutes: 540, // invalid
          durationMinutes: 10,
        ),
        const ScheduledActivityDraft(
          id: 'a2',
          categoryId: ActivityCategories.topicPresentation,
          categoryName: 'Topic Presentation',
          title: 'Topic Presentation',
          startMinutes: 600,
          endMinutes: 650, // exceeds session end 630
          durationMinutes: 50,
        ),
      ];

      final res = ScheduleValidator.validateSessionSchedule(
        sessionTitle: 'Morning Session',
        sessionStartMinutes: 540,
        sessionEndMinutes: 630,
        activities: drafts,
        existingDayActivities: const [],
        editingSessionId: null,
      );

      expect(res.isValid, isFalse);
      expect(res.errors.length, greaterThanOrEqualTo(2));
    });

    test('detects overlapping activity slots in manual mode', () {
      final drafts = [
        const ScheduledActivityDraft(
          id: 'a1',
          categoryId: ActivityCategories.morningQuote,
          categoryName: 'Morning Quote',
          title: 'Quote',
          startMinutes: 540,
          endMinutes: 560,
          durationMinutes: 20,
        ),
        const ScheduledActivityDraft(
          id: 'a2',
          categoryId: ActivityCategories.selfIntroduction,
          categoryName: 'Self Introduction',
          title: 'Self Intro',
          startMinutes: 550, // overlaps [540, 560)
          endMinutes: 570,
          durationMinutes: 20,
        ),
      ];

      final res = ScheduleValidator.validateSessionSchedule(
        sessionTitle: 'Morning Session',
        sessionStartMinutes: 540,
        sessionEndMinutes: 630,
        activities: drafts,
        existingDayActivities: const [],
        editingSessionId: null,
      );

      expect(res.isValid, isFalse);
      expect(res.errors.any((e) => e.contains('Time overlap')), isTrue);
    });

    test('detects student scheduling conflicts across sessions on same date', () {
      final now = DateTime.now();
      final existingDay = [
        ScheduledActivityModel(
          id: 'other_a1',
          userId: 'u1',
          sessionId: 'other_session',
          sessionTitle: 'Early Morning Batch',
          sessionType: SessionType.morning,
          dateKey: '2026-12-11',
          orderIndex: 0,
          categoryId: ActivityCategories.morningQuote,
          categoryName: 'Morning Quote',
          title: 'Morning Quote',
          startMinutes: 540,
          endMinutes: 560,
          durationMinutes: 20,
          studentIds: const ['s1'],
          studentNames: const {'s1': 'Jihan'},
          createdAt: now,
          updatedAt: now,
        ),
      ];

      final drafts = [
        const ScheduledActivityDraft(
          id: 'new_a1',
          categoryId: ActivityCategories.topicPresentation,
          categoryName: 'Topic Presentation',
          title: 'Topic Presentation',
          startMinutes: 550, // overlaps with 540..560
          endMinutes: 570,
          durationMinutes: 20,
          studentIds: ['s1'],
          studentNames: {'s1': 'Jihan'},
        ),
      ];

      final res = ScheduleValidator.validateSessionSchedule(
        sessionTitle: 'Parallel Session',
        sessionStartMinutes: 540,
        sessionEndMinutes: 600,
        activities: drafts,
        existingDayActivities: existingDay,
        editingSessionId: 'new_session',
      );

      expect(res.isValid, isFalse);
      expect(res.conflicts.length, 1);
      expect(res.conflicts.first.studentName, 'Jihan');
    });

    test('allows sequential non-overlapping slots for the same student', () {
      final drafts = [
        const ScheduledActivityDraft(
          id: 'a1',
          categoryId: ActivityCategories.morningQuote,
          categoryName: 'Morning Quote',
          title: 'Quote',
          startMinutes: 540,
          endMinutes: 550,
          durationMinutes: 10,
          studentIds: ['s1'],
          studentNames: {'s1': 'Jihan'},
        ),
        const ScheduledActivityDraft(
          id: 'a2',
          categoryId: ActivityCategories.topicPresentation,
          categoryName: 'Topic Presentation',
          title: 'Topic',
          startMinutes: 550,
          endMinutes: 565,
          durationMinutes: 15,
          studentIds: ['s1'],
          studentNames: {'s1': 'Jihan'},
        ),
      ];

      final res = ScheduleValidator.validateSessionSchedule(
        sessionTitle: 'Morning Session',
        sessionStartMinutes: 540,
        sessionEndMinutes: 600,
        activities: drafts,
        existingDayActivities: const [],
        editingSessionId: null,
      );

      expect(res.isValid, isTrue);
    });
  });
}
