import 'dart:async';

import 'package:flutter/foundation.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../backend/backend.dart';

/// Синхронизация между устройствами: при любом изменении данных на сервере
/// экраны получают сигнал и перезагружаются; новые уведомления приходят сразу.
class RealtimeService {
  RealtimeService({required this.userId, required this.onDataChanged, required this.onNotification});

  final String userId;
  final VoidCallback onDataChanged;
  final void Function(Map<String, dynamic> record) onNotification;

  RealtimeChannel? _channel;
  Timer? _debounce;

  void start() {
    if (!Backend.isInitialized) return;
    final channel = Backend.client.channel('never-alone-$userId');
    channel.onPostgresChanges(
      event: PostgresChangeEvent.insert,
      schema: 'public',
      table: 'notifications',
      filter: PostgresChangeFilter(type: PostgresChangeFilterType.eq, column: 'recipient_id', value: userId),
      callback: (payload) {
        onNotification(Map<String, dynamic>.from(payload.newRecord));
        _changed();
      },
    );
    for (final table in const ['point_requests', 'rewards', 'period_results', 'members']) {
      channel.onPostgresChanges(
        event: PostgresChangeEvent.all,
        schema: 'public',
        table: table,
        callback: (_) => _changed(),
      );
    }
    channel.subscribe();
    _channel = channel;
  }

  void _changed() {
    _debounce?.cancel();
    _debounce = Timer(const Duration(milliseconds: 700), onDataChanged);
  }

  Future<void> dispose() async {
    _debounce?.cancel();
    final channel = _channel;
    _channel = null;
    if (channel != null && Backend.isInitialized) {
      try {
        await Backend.client.removeChannel(channel);
      } catch (_) {}
    }
  }
}
