import 'dart:async';

import 'package:supabase_flutter/supabase_flutter.dart';

/// Ошибка, понятная пользователю (на русском). Сервер присылает сообщения
/// уже на русском; ошибки авторизации и сети переводятся здесь.
class AppException implements Exception {
  const AppException(this.message, {this.hint, this.code});

  final String message;
  final String? hint;
  final String? code;

  bool get isDuplicateSuspected => hint == 'DUPLICATE_SUSPECTED';
  bool get isPeriodFinalized => hint == 'PERIOD_FINALIZED';
  bool get isAlreadyProcessed => hint == 'ALREADY_PROCESSED';

  factory AppException.from(Object error) {
    if (error is AppException) return error;
    if (error is PostgrestException) {
      return AppException(_cleanDbMessage(error.message), hint: error.hint, code: error.code);
    }
    if (error is AuthException) {
      return AppException(translateAuth(error.message), code: error.statusCode);
    }
    final text = error.toString();
    if (error is TimeoutException ||
        text.contains('SocketException') ||
        text.contains('HandshakeException') ||
        text.contains('ClientException') ||
        text.contains('XMLHttpRequest error') ||
        text.contains('Failed to fetch') ||
        text.contains('Load failed') ||
        text.contains('NetworkError') ||
        text.contains('Failed host lookup') ||
        text.contains('Connection refused') ||
        text.contains('Connection closed')) {
      return const AppException('Нет соединения с сервером. Проверьте интернет и попробуйте снова.');
    }
    if (error is FormatException) {
      return AppException('Неверный формат данных: ${error.message}');
    }
    return AppException(text.replaceFirst('Exception: ', ''));
  }

  static String _cleanDbMessage(String message) {
    if (message.contains('Could not find the function')) {
      return 'Сервер не обновлён: выполните SQL-миграции NEVER ALONE в Supabase.';
    }
    if (message.contains('JWT expired')) {
      return 'Сессия истекла. Войдите снова.';
    }
    if (message.contains('permission denied')) {
      return 'Недостаточно прав для этого действия';
    }
    return message;
  }

  static String translateAuth(String message) {
    final m = message.toLowerCase();
    if (m.contains('invalid login credentials')) return 'Неверный email или пароль';
    if (m.contains('email not confirmed')) {
      return 'Email не подтверждён. Откройте ссылку из письма (или лидер может отключить подтверждение email в Supabase).';
    }
    if (m.contains('already registered') || m.contains('already been registered')) {
      return 'Этот email уже зарегистрирован. Войдите или восстановите пароль.';
    }
    if (m.contains('password should be at least')) return 'Пароль должен быть не короче 6 символов';
    if (m.contains('weak password') || m.contains('password is too weak')) return 'Слишком простой пароль';
    if (m.contains('invalid format') || m.contains('unable to validate email')) return 'Неверный формат email';
    if (m.contains('rate limit') || m.contains('too many requests') || m.contains('security purposes')) {
      return 'Слишком много попыток. Подождите немного и попробуйте снова.';
    }
    if (m.contains('token has expired') || m.contains('otp') && m.contains('invalid')) {
      return 'Код неверный или устарел';
    }
    if (m.contains('signups not allowed') || m.contains('signup is disabled')) {
      return 'Регистрация отключена в настройках Supabase';
    }
    if (m.contains('same password') || m.contains('should be different')) {
      return 'Новый пароль должен отличаться от старого';
    }
    return message;
  }

  @override
  String toString() => message;
}
