import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:mini_project/core/constants/app_constants.dart';
import 'package:mini_project/core/utils/date_time_utils.dart';
import 'package:mini_project/core/utils/error_handler.dart';
import 'package:mini_project/core/utils/schedule_validator.dart';
import 'package:mini_project/models/scheduled_activity_model.dart';
import 'package:mini_project/models/session_model.dart';
import 'package:mini_project/models/student_model.dart';
import 'package:mini_project/services/activity_service.dart';
import 'package:mini_project/services/session_service.dart';

class SessionProvider extends ChangeNotifier {
  final SessionService? _sessionServiceOverride;
  final ActivityService? _activityServiceOverride;

  SessionService? _sessionService;
  ActivityService? _activityService;

  StreamSubscription<List<SessionModel>>? _sessionsSub;
  StreamSubscription<List<ScheduledActivityModel>>? _activitiesSub;
  String? _boundUserId;

  List<SessionModel> _sessions = [];
  List<ScheduledActivityModel> _activities = [];
  bool _isLoading = false;
  bool _isSaving = false;
  String? _errorMessage;

  SessionProvider({
    SessionService? sessionService,
    ActivityService? activityService,
  }) : _sessionServiceOverride = sessionService,
       _activityServiceOverride = activityService;

  SessionService get _sessionSvc =>
      _sessionService ??= (_sessionServiceOverride ?? SessionService());
  ActivityService get _activitySvc =>
      _activityService ??= (_activityServiceOverride ?? ActivityService());

  List<SessionModel> get allSessions => _sessions;
  List<ScheduledActivityModel> get allActivities => _activities;
  bool get isLoading => _isLoading;
  bool get isSaving => _isSaving;
  String? get errorMessage => _errorMessage;
  String? get boundUserId => _boundUserId;

  String newSessionId() => _sessionSvc.newSessionId();
  String newActivityId() => _sessionSvc.newActivityId();

  void bindUser(String? userId) {
    if (_boundUserId == userId) return;
    _boundUserId = userId;
    _sessionsSub?.cancel();
    _activitiesSub?.cancel();
    _sessions = [];
    _activities = [];

    if (userId == null) {
      _isLoading = false;
      _errorMessage = null;
      notifyListeners();
      return;
    }

    _isLoading = true;
    _errorMessage = null;
    notifyListeners();

    _sessionsSub = _sessionSvc
        .watchSessions(userId)
        .listen(
          (list) {
            if (_boundUserId != userId) return;
            _sessions = list;
            _isLoading = false;
            _errorMessage = null;
            notifyListeners();
          },
          onError: (Object error) {
            if (_boundUserId != userId) return;
            _isLoading = false;
            _errorMessage = ErrorHandler.getMessage(error);
            notifyListeners();
          },
        );

    _activitiesSub = _sessionSvc
        .watchAllActivities(userId)
        .listen(
          (list) {
            if (_boundUserId != userId) return;
            _activities = list;
            _isLoading = false;
            notifyListeners();
          },
          onError: (Object error) {
            if (_boundUserId != userId) return;
            _isLoading = false;
            _errorMessage = ErrorHandler.getMessage(error);
            notifyListeners();
          },
        );
  }

  List<SessionModel> get todaySessions {
    final today = DateTimeUtils.todayDateKey();
    return _sessions.where((s) => s.dateKey == today).toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
  }

  List<SessionModel> get upcomingSessions {
    final today = DateTimeUtils.todayDateKey();
    return _sessions.where((s) => s.dateKey.compareTo(today) > 0).toList()
      ..sort((a, b) {
        final d = a.dateKey.compareTo(b.dateKey);
        return d != 0 ? d : a.startMinutes.compareTo(b.startMinutes);
      });
  }

  List<SessionModel> get previousSessions {
    final today = DateTimeUtils.todayDateKey();
    return _sessions.where((s) => s.dateKey.compareTo(today) < 0).toList()
      ..sort((a, b) {
        final d = b.dateKey.compareTo(a.dateKey);
        return d != 0 ? d : b.startMinutes.compareTo(a.startMinutes);
      });
  }

  List<SessionModel> get todayMorningSessions =>
      todaySessions.where((s) => s.sessionType == SessionType.morning).toList();

  List<SessionModel> get todayEveningSessions =>
      todaySessions.where((s) => s.sessionType == SessionType.evening).toList();

  List<ScheduledActivityModel> get todayActivities {
    final today = DateTimeUtils.todayDateKey();
    return _activities.where((a) => a.dateKey == today && !a.isBreak).toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
  }

  List<ScheduledActivityModel> get todayMorningActivities {
    final today = DateTimeUtils.todayDateKey();
    return _activities
        .where(
          (a) =>
              a.dateKey == today &&
              !a.isBreak &&
              a.sessionType == SessionType.morning,
        )
        .toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
  }

  List<ScheduledActivityModel> activitiesForSession(String sessionId) {
    return _activities.where((a) => a.sessionId == sessionId).toList()
      ..sort((a, b) {
        final s = a.startMinutes.compareTo(b.startMinutes);
        return s != 0 ? s : a.orderIndex.compareTo(b.orderIndex);
      });
  }

  List<ScheduledActivityModel> activitiesForDate(String dateKey) {
    return _activities.where((a) => a.dateKey == dateKey).toList()
      ..sort((a, b) => a.startMinutes.compareTo(b.startMinutes));
  }

  List<ScheduledActivityModel> activitiesForCategory(String categoryId) {
    return _activities
        .where((a) => a.categoryId == categoryId && !a.isBreak)
        .toList()
      ..sort((a, b) {
        final d = b.dateKey.compareTo(a.dateKey);
        return d != 0 ? d : a.startMinutes.compareTo(b.startMinutes);
      });
  }

  List<ScheduledActivityModel> activitiesForStudent(String studentId) {
    return _activities
        .where((a) => !a.isBreak && a.studentIds.contains(studentId))
        .toList()
      ..sort((a, b) {
        final d = b.dateKey.compareTo(a.dateKey);
        return d != 0 ? d : a.startMinutes.compareTo(b.startMinutes);
      });
  }

  SessionModel? findSessionById(String sessionId) {
    for (final s in _sessions) {
      if (s.id == sessionId) return s;
    }
    return null;
  }

  Future<SessionModel?> saveSessionWithSchedule({
    required SessionModel session,
    required List<ScheduledActivityDraft> drafts,
    required bool isEditing,
  }) async {
    _setSaving(true);
    try {
      final saved = await _sessionSvc.saveSessionWithSchedule(
        session: session,
        drafts: drafts,
        isEditing: isEditing,
      );
      _errorMessage = null;
      return saved;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return null;
    } finally {
      _setSaving(false);
    }
  }

  Future<bool> deleteSession(String sessionId) async {
    final uid = _boundUserId;
    if (uid == null) return false;
    _setSaving(true);
    try {
      await _sessionSvc.deleteSession(userId: uid, sessionId: sessionId);
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setSaving(false);
    }
  }

  Future<bool> toggleStudentCompletion({
    required ScheduledActivityModel activity,
    required String studentId,
    required bool isCompleted,
  }) async {
    try {
      await _activitySvc.toggleStudentCompletion(
        activity: activity,
        studentId: studentId,
        isCompleted: isCompleted,
      );
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> toggleActivityCompletion({
    required ScheduledActivityModel activity,
    required bool isCompleted,
  }) async {
    try {
      await _activitySvc.toggleActivityCompletion(
        activity: activity,
        isCompleted: isCompleted,
      );
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      notifyListeners();
      return false;
    }
  }

  Future<bool> createCategoryActivity({
    required String categoryId,
    required String title,
    required DateTime date,
    required int startMinutes,
    required int durationMinutes,
    required List<StudentModel> students,
    String notes = '',
  }) async {
    final uid = _boundUserId;
    if (uid == null) return false;
    _setSaving(true);
    try {
      final dateKey = DateTimeUtils.toDateKey(date);
      final existingSessions = _sessions
          .where((s) => s.dateKey == dateKey)
          .toList();
      SessionModel? matchingMorning;
      for (final s in existingSessions) {
        if (s.sessionType == SessionType.morning) {
          matchingMorning = s;
          break;
        }
      }
      await _activitySvc.createCategoryActivity(
        userId: uid,
        categoryId: categoryId,
        title: title,
        date: date,
        startMinutes: startMinutes,
        durationMinutes: durationMinutes,
        students: students,
        notes: notes,
        targetSession: matchingMorning,
      );
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setSaving(false);
    }
  }

  Future<bool> updateActivityDetails({
    required ScheduledActivityModel activity,
    required String title,
    required String notes,
    required int startMinutes,
    required int durationMinutes,
    required List<StudentModel> students,
  }) async {
    _setSaving(true);
    try {
      await _activitySvc.updateActivityDetails(
        activity: activity,
        title: title,
        notes: notes,
        startMinutes: startMinutes,
        durationMinutes: durationMinutes,
        students: students,
      );
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setSaving(false);
    }
  }

  Future<bool> deleteActivity(ScheduledActivityModel activity) async {
    _setSaving(true);
    try {
      await _activitySvc.deleteActivity(activity);
      _errorMessage = null;
      return true;
    } catch (e) {
      _errorMessage = ErrorHandler.getMessage(e);
      return false;
    } finally {
      _setSaving(false);
    }
  }

  void clearError() {
    _errorMessage = null;
    notifyListeners();
  }

  void _setSaving(bool value) {
    _isSaving = value;
    notifyListeners();
  }

  @override
  void dispose() {
    _sessionsSub?.cancel();
    _activitiesSub?.cancel();
    super.dispose();
  }
}
