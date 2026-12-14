import 'package:supabase_flutter/supabase_flutter.dart';

import '../config/app_config.dart';
import '../errors/app_exception.dart';

/// Единая точка доступа к Supabase. Все изменения данных идут через RPC-функции
/// на сервере, где проверяются права (RLS + security definer).
class Backend {
  Backend._();

  static bool _initialized = false;

  static bool get isInitialized => _initialized;

  static SupabaseClient get client => Supabase.instance.client;

  static String? get userId => _initialized ? client.auth.currentUser?.id : null;

  static Future<void> init(AppConfig config) async {
    if (_initialized) return;
    await Supabase.initialize(url: config.supabaseUrl, anonKey: config.supabaseKey);
    _initialized = true;
  }

  /// Вызов серверной функции с переводом ошибок в [AppException].
  static Future<dynamic> rpc(String function, [Map<String, dynamic>? params]) async {
    try {
      return await client.rpc(function, params: params ?? <String, dynamic>{});
    } catch (e) {
      throw AppException.from(e);
    }
  }

  static Future<Map<String, dynamic>> rpcMap(String function, [Map<String, dynamic>? params]) async {
    final result = await rpc(function, params);
    if (result is Map) return Map<String, dynamic>.from(result);
    throw const AppException('Сервер вернул неожиданный ответ');
  }

  static Future<List<Map<String, dynamic>>> rpcList(String function, [Map<String, dynamic>? params]) async {
    final result = await rpc(function, params);
    if (result is List) {
      return result.whereType<Map>().map((e) => Map<String, dynamic>.from(e)).toList();
    }
    if (result == null) return <Map<String, dynamic>>[];
    throw const AppException('Сервер вернул неожиданный ответ');
  }
}
