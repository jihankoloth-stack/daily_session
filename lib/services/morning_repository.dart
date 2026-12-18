import 'dart:async';

import 'package:mini_project/models/student_rating_model.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

typedef MorningRow = Map<String, dynamic>;

class MorningRepository {
  SupabaseClient get _client => Supabase.instance.client;

  Stream<void> watch(String userId) async* {
    final events = StreamController<void>();
    final channel = _client
        .channel(
          'daily-session:$userId:morning',
          opts: const RealtimeChannelConfig(private: true),
        )
        .onBroadcast(
          event: 'changed',
          callback: (_) {
            if (!events.isClosed) events.add(null);
          },
        )
        .subscribe();
    try {
      yield* events.stream;
    } finally {
      unawaited(events.close());
      await _client.removeChannel(channel);
    }
  }

  Future<Map<String, List<MorningRow>>> load(String role) async {
    final sources = {
      'people': 'profiles',
      'links': 'morning_advisor_interns',
      'sessions': 'morning_sessions',
      'groups': 'morning_groups',
      'memberships': 'morning_memberships',
      'topics': 'morning_topics',
      'assignments': 'morning_group_sessions',
      'participants': 'morning_participants',
      'leaves': 'morning_intern_leaves',
      'replacements': 'morning_activity_replacements',
      'notifications': 'morning_notifications',
      if (role == 'admin') 'evening_topics': 'evening_session_topics',
      'ratings': 'student_performance_ratings',
    };
    const order = {
      'people': 'id',
      'links': 'advisor_id,intern_id',
      'sessions': 'session_date,id',
      'groups': 'id',
      'memberships': 'group_id,intern_id',
      'topics': 'created_at,id',
      'assignments': 'id',
      'participants': 'assignment_id,intern_id',
      'leaves': 'session_date,intern_id',
      'replacements': 'session_date,created_at',
      'notifications': 'created_at,id',
      'evening_topics': 'scheduled_date,created_at',
      'ratings': 'assignment_date,updated_at',
    };
    final rows = await Future.wait(
      sources.entries.map((entry) async {
        final records = <MorningRow>[];
        const pageSize = 500;
        while (true) {
          var query = _client.from(entry.value).select();
          if (entry.key == 'people' && role == 'admin') {
            query = query.inFilter('role', ['advisor', 'user']);
          }
          final ordering = order[entry.key]!.split(',');
          final ascending =
              entry.key != 'topics' &&
              entry.key != 'notifications' &&
              entry.key != 'evening_topics' &&
              entry.key != 'ratings';
          var sorted = query.order(ordering.first, ascending: ascending);
          for (final column in ordering.skip(1)) {
            sorted = sorted.order(
              column,
              ascending:
                  entry.key == 'evening_topics' || entry.key == 'ratings'
                  ? false
                  : true,
            );
          }
          final page = await sorted.range(
            records.length,
            records.length + pageSize - 1,
          );
          records.addAll(page);
          if (page.length < pageSize) break;
        }
        return MapEntry(entry.key, records);
      }),
    );
    return Map.fromEntries(rows);
  }

  /// Dynamically fetches Normal Users (`role = user`) assigned to [advisorId]
  /// via the `public.profiles.advisor_id` foreign key.
  Future<List<MorningRow>> fetchUsersForAdvisor(String advisorId) async {
    final rows = await _client
        .from('profiles')
        .select(
          'id,email,full_name,phone,photo_url,role,advisor_id,status,created_at',
        )
        .eq('role', 'user')
        .eq('advisor_id', advisorId)
        .order('full_name', ascending: true);
    return List<MorningRow>.from(rows);
  }

  Future<void> command(String action, MorningRow args) async {
    await _client.rpc(
      'morning_command',
      params: {'action': action, 'args': args},
    );
  }

  Future<void> markRead(String id) async {
    await _client
        .from('morning_notifications')
        .update({'read_at': DateTime.now().toUtc().toIso8601String()})
        .eq('id', id);
  }

  Future<List<MorningRow>> roster(String id) async => List<MorningRow>.from(
    await _client.rpc('morning_group_roster', params: {'target': id}),
  );

  Future<Map<String, dynamic>> suggestReplacement(
    String assignmentId,
    String originalInternId,
  ) async {
    final result = await _client.rpc(
      'morning_suggest_replacement',
      params: {
        'target_assignment_id': assignmentId,
        'target_intern_id': originalInternId,
      },
    );
    if (result is Map<String, dynamic>) return result;
    return Map<String, dynamic>.from(result as Map);
  }

  Future<void> registerPushDevice({
    required String installationId,
    required String platform,
    required String? token,
  }) async {
    await _client.rpc(
      'morning_register_push_device',
      params: {
        'installation': installationId,
        'device_platform': platform,
        'device_token': token,
      },
    );
  }

  Future<void> triggerPushDispatch() async {
    try {
      await _client.functions.invoke('morning-push', body: const {});
    } catch (_) {
      // Cron job still retries queued deliveries safely if immediate invoke fails.
    }
  }

  Future<void> createEveningTopic({
    required String topic,
    required String scheduledDate,
  }) async {
    await _client.from('evening_session_topics').insert({
      'topic': topic,
      'scheduled_date': scheduledDate,
    });
  }

  Future<void> updateEveningTopic({
    required String id,
    required String topic,
    required String scheduledDate,
  }) async {
    await _client
        .from('evening_session_topics')
        .update({
          'topic': topic,
          'scheduled_date': scheduledDate,
          'updated_at': DateTime.now().toUtc().toIso8601String(),
        })
        .eq('id', id);
  }

  Future<void> deleteEveningTopic(String id) async {
    await _client.from('evening_session_topics').delete().eq('id', id);
  }

  /// Creates or updates a single shared performance rating for an intern.
  ///
  /// Enforces ONE evaluation per `(student_id, group_id, activity, assignment_date)`
  /// across Admin and Advisor. Throws a duplicate error if another evaluator
  /// already submitted an evaluation for the same slot.
  Future<MorningRow> savePerformanceRating({
    String? ratingId,
    required String studentId,
    required String groupId,
    String? assignmentId,
    required String activity,
    required String assignmentDate,
    required int bodyLanguageScore,
    required int performanceScore,
    required int confidenceScore,
    required int voiceModulationScore,
    required String feedback,
    required String evaluatorRole,
  }) async {
    final overall = StudentPerformanceRating.computeOverallScore(
      bodyLanguage: bodyLanguageScore,
      performance: performanceScore,
      confidence: confidenceScore,
      voiceModulation: voiceModulationScore,
    );
    final stars = StudentPerformanceRating.computeStarRating(overall);
    final cleanFeedback = feedback.trim().isEmpty ? null : feedback.trim();

    if (ratingId != null && ratingId.trim().isNotEmpty) {
      final updated = await _client
          .from('student_performance_ratings')
          .update({
            'assignment_id': assignmentId,
            'body_language_score': bodyLanguageScore,
            'performance_score': performanceScore,
            'confidence_score': confidenceScore,
            'voice_modulation_score': voiceModulationScore,
            'overall_score': overall,
            'star_rating': stars,
            'feedback': cleanFeedback,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', ratingId)
          .select()
          .single();
      return MorningRow.from(updated);
    }

    final actorId = _client.auth.currentUser?.id;
    final existing = await _client
        .from('student_performance_ratings')
        .select('id, evaluator_id')
        .eq('student_id', studentId)
        .eq('group_id', groupId)
        .eq('activity', activity.trim())
        .eq('assignment_date', assignmentDate)
        .maybeSingle();

    if (existing != null && existing['id'] != null) {
      if (actorId == null || existing['evaluator_id']?.toString() != actorId) {
        throw const PostgrestException(
          message:
              'An evaluation has already been submitted for this intern, group, activity, and date.',
          code: '23505',
        );
      }
      final updated = await _client
          .from('student_performance_ratings')
          .update({
            'assignment_id': assignmentId,
            'body_language_score': bodyLanguageScore,
            'performance_score': performanceScore,
            'confidence_score': confidenceScore,
            'voice_modulation_score': voiceModulationScore,
            'overall_score': overall,
            'star_rating': stars,
            'feedback': cleanFeedback,
            'updated_at': DateTime.now().toUtc().toIso8601String(),
          })
          .eq('id', existing['id'].toString())
          .select()
          .single();
      return MorningRow.from(updated);
    }

    final inserted = await _client
        .from('student_performance_ratings')
        .insert({
          'student_id': studentId,
          'group_id': groupId,
          'assignment_id': assignmentId,
          'activity': activity.trim(),
          'assignment_date': assignmentDate,
          'body_language_score': bodyLanguageScore,
          'performance_score': performanceScore,
          'confidence_score': confidenceScore,
          'voice_modulation_score': voiceModulationScore,
          'overall_score': overall,
          'star_rating': stars,
          'feedback': cleanFeedback,
          'evaluator_role': evaluatorRole,
        })
        .select()
        .single();
    return MorningRow.from(inserted);
  }

  /// Retrieves rating history for [studentId] filtered by Supabase RLS.
  Future<List<MorningRow>> fetchRatingsForStudent(String studentId) async {
    final rows = await _client
        .from('student_performance_ratings')
        .select()
        .eq('student_id', studentId)
        .order('assignment_date', ascending: false)
        .order('updated_at', ascending: false);
    return List<MorningRow>.from(rows);
  }
}
