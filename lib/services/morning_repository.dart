import 'dart:async';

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
              entry.key != 'evening_topics';
          var sorted = query.order(ordering.first, ascending: ascending);
          for (final column in ordering.skip(1)) {
            sorted = sorted.order(
              column,
              ascending: entry.key == 'evening_topics' ? false : true,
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
}
