import '../../../core/backend/backend.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/utils/json_utils.dart';

class AppNotification {
  const AppNotification({
    required this.id,
    required this.type,
    required this.title,
    required this.body,
    required this.createdAt,
    required this.readAt,
    required this.data,
  });

  factory AppNotification.fromJson(Map<String, dynamic> j) => AppNotification(
        id: asString(j['id']),
        type: asString(j['type']),
        title: asString(j['title']),
        body: asString(j['body']),
        createdAt: asTimestamp(j['created_at']),
        readAt: asTimestamp(j['read_at']),
        data: asMap(j['data']),
      );

  final String id;
  final String type;
  final String title;
  final String body;
  final DateTime? createdAt;
  final DateTime? readAt;
  final Map<String, dynamic> data;

  bool get isRead => readAt != null;
}

class NotificationsRepository {
  const NotificationsRepository();

  Future<List<AppNotification>> list({int limit = 100}) async {
    try {
      final rows = await Backend.client
          .from('notifications')
          .select()
          .order('created_at', ascending: false)
          .limit(limit);
      return rows.map((e) => AppNotification.fromJson(Map<String, dynamic>.from(e))).toList();
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<int> markRead([List<String>? ids]) async {
    final r = await Backend.rpc('mark_notifications_read', {'p_ids': ids});
    return asInt(r);
  }

  Future<void> registerToken(String token) async {
    await Backend.rpc('register_device_token', {'p_token': token, 'p_platform': 'android'});
  }

  Future<void> unregisterToken(String token) async {
    await Backend.rpc('unregister_device_token', {'p_token': token});
  }
}
