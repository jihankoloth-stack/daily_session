import 'dart:async';
import 'dart:math';

import 'package:supabase_flutter/supabase_flutter.dart';

class DataStore {
  DataStore({SupabaseClient? client}) : _client = client;
  static final shared = DataStore();
  final SupabaseClient? _client;
  final _localChanges =
      StreamController<({String owner, Set<String> kinds})>.broadcast();
  SupabaseClient get client => _client ?? Supabase.instance.client;

  Collection collection(String kind) => Collection(this, kind);

  String newId(String kind) {
    final random = Random.secure();
    return List.generate(
      16,
      (_) => random.nextInt(256).toRadixString(16).padLeft(2, '0'),
    ).join();
  }

  Future<void> commitOperations(
    List<void Function(DataBatch)> operations,
  ) async {
    if (operations.isEmpty) return;
    final batch = DataBatch();
    for (final operation in operations) {
      operation(batch);
    }
    final owner = client.auth.currentUser?.id;
    await client.rpc(
      'apply_daily_session_changes',
      params: {'changes': batch.changes},
    );
    if (owner != null) {
      _localChanges.add((
        owner: owner,
        kinds: batch.changes.map((change) => change['kind'] as String).toSet(),
      ));
    }
  }
}

class Collection {
  Collection(this.store, this.kind, [this.filters = const {}]);
  final DataStore store;
  final String kind;
  final Map<String, Object> filters;

  Collection where(String field, {Object? isEqualTo, Object? arrayContains}) {
    return Collection(store, kind, {
      ...filters,
      field: ?isEqualTo,
      if (arrayContains != null) field: [arrayContains],
    });
  }

  DataRecord doc(String id) => DataRecord(this, id);

  Snapshot _snapshot(List<Map<String, dynamic>> rows) => Snapshot([
    for (final row in rows)
      DataRecord(
        this,
        row['record_id'] as String,
        Map<String, dynamic>.from(row['payload'] as Map),
      ),
  ]);

  Future<Snapshot> get() async {
    final owner = store.client.auth.currentUser?.id;
    if (owner == null) throw StateError('Sign in to access your records.');
    final rows = <Map<String, dynamic>>[];
    const pageSize = 500;
    while (true) {
      var query = store.client
          .from('daily_session_records')
          .select('record_id,payload')
          .eq('owner_id', owner)
          .eq('kind', kind);
      for (final filter in filters.entries) {
        query = filter.value is List
            ? query.contains('payload', {filter.key: filter.value})
            : query.eq('payload->>${filter.key}', filter.value);
      }
      final page = await query
          .order('record_id')
          .range(rows.length, rows.length + pageSize - 1);
      rows.addAll(page);
      if (page.length < pageSize) return _snapshot(rows);
    }
  }

  Stream<Snapshot> snapshots() async* {
    // Re-read paginated results after local writes or changes from another client.
    final owner = store.client.auth.currentUser?.id;
    if (owner == null) return;
    final events = StreamController<void>();
    var refreshQueued = false;
    void queueRefresh() {
      if (!refreshQueued && !events.isClosed) {
        refreshQueued = true;
        events.add(null);
      }
    }

    final channel = store.client.channel(
      'daily-session:$owner:$kind',
      opts: const RealtimeChannelConfig(private: true),
    );
    final local = store._localChanges.stream.listen((change) {
      if (change.owner == owner && change.kinds.contains(kind)) queueRefresh();
    });
    channel
        .onBroadcast(event: 'changed', callback: (_) => queueRefresh())
        .subscribe((status, _) {
          if (status == RealtimeSubscribeStatus.subscribed) queueRefresh();
        });
    try {
      yield await get();
      await for (final _ in events.stream) {
        refreshQueued = false;
        yield await get();
      }
    } finally {
      await local.cancel();
      await store.client.removeChannel(channel);
      unawaited(events.close());
    }
  }
}

class Snapshot {
  Snapshot(this.docs);
  final List<DataRecord> docs;
}

class DataRecord {
  DataRecord(this.collection, this.id, [this._data]);
  final Collection collection;
  final String id;
  final Map<String, dynamic>? _data;
  DataRecord get reference => this;
  bool get exists => _data != null;
  Map<String, dynamic>? data() => _data;

  Future<DataRecord> get() async {
    final row = await collection.store.client
        .from('daily_session_records')
        .select('payload')
        .eq('kind', collection.kind)
        .eq('record_id', id)
        .maybeSingle();
    return DataRecord(
      collection,
      id,
      row == null ? null : Map<String, dynamic>.from(row['payload'] as Map),
    );
  }

  Future<void> set(Map<String, dynamic> data, {bool merge = false}) =>
      collection.store.commitOperations([
        (batch) => batch.set(this, data, merge: merge),
      ]);

  Future<void> update(Map<String, dynamic> data) =>
      collection.store.commitOperations([(batch) => batch.update(this, data)]);
}

class DataBatch {
  final changes = <Map<String, dynamic>>[];

  void _add(DataRecord record, String action, [Map<String, dynamic>? payload]) {
    changes.add({
      'kind': record.collection.kind,
      'id': record.id,
      'action': action,
      'payload': payload,
    });
  }

  void set(
    DataRecord record,
    Map<String, dynamic> data, {
    bool merge = false,
  }) => _add(record, merge ? 'merge' : 'set', data);

  void update(DataRecord record, Map<String, dynamic> data) =>
      _add(record, 'update', data);

  void delete(DataRecord record) => _add(record, 'delete');
}
