import 'package:supabase_flutter/supabase_flutter.dart';

import '../../../core/backend/backend.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/models/my_context.dart';

class AuthRepository {
  const AuthRepository();

  GoTrueClient get _auth => Backend.client.auth;

  Future<void> signIn(String email, String password) async {
    try {
      await _auth.signInWithPassword(email: email.trim(), password: password);
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Возвращает true, если сразу вошли (подтверждение email отключено).
  Future<bool> signUp({
    required String email,
    required String password,
    required String nickname,
    required String gameId,
  }) async {
    try {
      final res = await _auth.signUp(
        email: email.trim(),
        password: password,
        data: {'nickname': nickname.trim(), 'game_id': gameId.trim()},
      );
      return res.session != null;
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> sendPasswordReset(String email) async {
    try {
      await _auth.resetPasswordForEmail(email.trim());
    } catch (e) {
      throw AppException.from(e);
    }
  }

  /// Восстановление пароля по коду из письма.
  Future<void> resetPasswordWithCode({
    required String email,
    required String code,
    required String newPassword,
  }) async {
    try {
      await _auth.verifyOTP(type: OtpType.recovery, email: email.trim(), token: code.trim());
      await _auth.updateUser(UserAttributes(password: newPassword));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> changePassword(String newPassword) async {
    try {
      await _auth.updateUser(UserAttributes(password: newPassword));
    } catch (e) {
      throw AppException.from(e);
    }
  }

  Future<void> signOut() async {
    try {
      await _auth.signOut();
    } catch (_) {
      // Выходим локально даже без сети
    }
  }

  Future<MyContext> getMyContext() async {
    final data = await Backend.rpcMap('get_my_context');
    return MyContext.fromJson(data);
  }

  Future<void> claimLeadership(String nickname, String gameId) async {
    await Backend.rpc('claim_leadership', {'p_nickname': nickname, 'p_game_id': gameId});
  }

  Future<void> updateMyProfile(String nickname, String gameId) async {
    await Backend.rpc('update_my_profile', {'p_nickname': nickname, 'p_game_id': gameId});
  }
}
