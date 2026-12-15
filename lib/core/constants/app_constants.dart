import 'package:flutter/material.dart';

class AppConstants {
  AppConstants._();

  static const String appName = 'Daily Session Manager';
  static const String appTagline = 'Learn . Share . Grow';
  static const String appVersion = '1.0.0';

  // Firestore Collections
  static const String usersCollection = 'users';
  static const String studentsCollection = 'students';
  static const String sessionsCollection = 'sessions';
  static const String activitiesCollection = 'activities';
  static const String assignmentsCollection = 'assignments';
  static const String completionRecordsCollection = 'completion_records';

  // SharedPreferences Keys
  static const String prefLastTabIndex = 'last_tab_index';
  static const String prefDefaultDurationMinutes = 'default_duration_minutes';
  static const String prefRememberedEmail = 'remembered_email';
}

enum SessionType {
  morning('morning', 'Morning Session', 'Morning'),
  evening('evening', 'Evening Session', 'Evening'),
  custom('custom', 'Custom Session', 'Custom');

  final String value;
  final String displayName;
  final String shortLabel;

  const SessionType(this.value, this.displayName, this.shortLabel);

  static SessionType fromValue(String? value) {
    return SessionType.values.firstWhere(
      (e) => e.value == value,
      orElse: () => SessionType.morning,
    );
  }
}

enum SessionStatus {
  scheduled('scheduled', 'Scheduled'),
  inProgress('in_progress', 'In Progress'),
  completed('completed', 'Completed'),
  cancelled('cancelled', 'Cancelled');

  final String value;
  final String displayName;

  const SessionStatus(this.value, this.displayName);

  static SessionStatus fromValue(String? value) {
    return SessionStatus.values.firstWhere(
      (e) => e.value == value,
      orElse: () => SessionStatus.scheduled,
    );
  }
}

enum SchedulingMode {
  automatic('automatic', 'Automatic Scheduling'),
  manual('manual', 'Manual Scheduling');

  final String value;
  final String displayName;

  const SchedulingMode(this.value, this.displayName);

  static SchedulingMode fromValue(String? value) {
    return SchedulingMode.values.firstWhere(
      (e) => e.value == value,
      orElse: () => SchedulingMode.automatic,
    );
  }
}

class ActivityCategoryInfo {
  final String id;
  final String name;
  final String shortName;
  final IconData icon;
  final String routeName;
  final int defaultDurationMinutes;

  const ActivityCategoryInfo({
    required this.id,
    required this.name,
    required this.shortName,
    required this.icon,
    required this.routeName,
    this.defaultDurationMinutes = 10,
  });
}

class ActivityCategories {
  ActivityCategories._();

  static const String morningQuote = 'morning_quote';
  static const String topicPresentation = 'topic_presentation';
  static const String selfIntroduction = 'self_introduction';
  static const String wordOfTheDay = 'word_of_the_day';
  static const String nationalNews = 'national_news';
  static const String internationalNews = 'international_news';
  static const String technologyNews = 'technology_news';
  static const String eveningDiscussion = 'evening_discussion';
  static const String custom = 'custom';

  static const List<ActivityCategoryInfo> coreCategories = [
    ActivityCategoryInfo(
      id: morningQuote,
      name: 'Morning Quote',
      shortName: 'Quote',
      icon: Icons.format_quote,
      routeName: '/quote',
      defaultDurationMinutes: 10,
    ),
    ActivityCategoryInfo(
      id: topicPresentation,
      name: 'Topic Presentation',
      shortName: 'Topic',
      icon: Icons.topic_outlined,
      routeName: '/topic',
      defaultDurationMinutes: 15,
    ),
    ActivityCategoryInfo(
      id: selfIntroduction,
      name: 'Self Introduction',
      shortName: 'Self Intro',
      icon: Icons.record_voice_over,
      routeName: '/selfintro',
      defaultDurationMinutes: 10,
    ),
    ActivityCategoryInfo(
      id: wordOfTheDay,
      name: 'Word of the Day',
      shortName: 'Word of the Day',
      icon: Icons.menu_book_outlined,
      routeName: '/wordoftheDay',
      defaultDurationMinutes: 10,
    ),
    ActivityCategoryInfo(
      id: nationalNews,
      name: 'National News',
      shortName: 'National News',
      icon: Icons.flag_outlined,
      routeName: '/nationalnews',
      defaultDurationMinutes: 15,
    ),
    ActivityCategoryInfo(
      id: internationalNews,
      name: 'International News',
      shortName: 'International News',
      icon: Icons.public,
      routeName: '/international',
      defaultDurationMinutes: 15,
    ),
    ActivityCategoryInfo(
      id: technologyNews,
      name: 'Technology News',
      shortName: 'Tech News',
      icon: Icons.memory,
      routeName: '/technews',
      defaultDurationMinutes: 15,
    ),
  ];

  static const List<ActivityCategoryInfo> allCategories = [
    ...coreCategories,
    ActivityCategoryInfo(
      id: eveningDiscussion,
      name: 'Discussion Topic',
      shortName: 'Discussion',
      icon: Icons.groups_outlined,
      routeName: '/schedule',
      defaultDurationMinutes: 30,
    ),
    ActivityCategoryInfo(
      id: custom,
      name: 'Custom Activity',
      shortName: 'Custom',
      icon: Icons.event_note_outlined,
      routeName: '/schedule',
      defaultDurationMinutes: 15,
    ),
  ];

  static ActivityCategoryInfo byId(String id) {
    return allCategories.firstWhere(
      (c) => c.id == id,
      orElse: () => allCategories.last,
    );
  }
}
