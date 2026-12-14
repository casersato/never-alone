import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/session/session_controller.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../data/auth_repository.dart';

/// Аккаунт создан, но лидер ещё не подтвердил доступ (или отклонил / исключил).
class PendingScreen extends StatefulWidget {
  const PendingScreen({super.key});

  @override
  State<PendingScreen> createState() => _PendingScreenState();
}

class _PendingScreenState extends State<PendingScreen> {
  bool _busy = false;

  static const _repo = AuthRepository();

  Future<void> _run(Future<void> Function() action, {String? success}) async {
    setState(() => _busy = true);
    final session = SessionScope.read(context);
    try {
      await action();
      await session.refresh(silent: true);
      if (success != null) AppMessages.success(success);
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<({String nickname, String gameId})?> _askProfile(SessionController s, {required String title}) async {
    final nick = await textInputDialog(context,
        title: title, label: 'Никнейм в игре', initial: s.context?.nickname, required: true, maxLength: 40);
    if (nick == null || !mounted) return null;
    final id = await textInputDialog(context,
        title: title,
        label: 'Игровой ID',
        initial: s.context?.gameId,
        required: true,
        maxLength: 15,
        keyboardType: TextInputType.number,
        inputFormatters: [FilteringTextInputFormatter.digitsOnly]);
    if (id == null) return null;
    final gameId = normalizeGameId(id);
    if (!isValidGameId(gameId)) {
      AppMessages.error('Игровой ID должен состоять из 5–15 цифр');
      return null;
    }
    return (nickname: nick, gameId: gameId);
  }

  Future<void> _claimLeadership(SessionController s) async {
    final ok = await confirmDialog(context,
        title: 'Стать лидером?',
        message: 'Лидер ещё не назначен. Первый, кто займёт место, получает полный контроль над гильдией. '
            'Делайте это, только если вы — лидер NEVER ALONE.',
        confirmText: 'Я лидер');
    if (!ok || !mounted) return;
    final data = await _askProfile(s, title: 'Данные лидера');
    if (data == null) return;
    await _run(() => _repo.claimLeadership(data.nickname, data.gameId), success: 'Вы — лидер гильдии NEVER ALONE');
  }

  Future<void> _editProfile(SessionController s) async {
    final data = await _askProfile(s, title: 'Мои данные');
    if (data == null) return;
    await _run(() => _repo.updateMyProfile(data.nickname, data.gameId), success: 'Заявка обновлена');
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final ctx = s.context;
    final access = ctx?.access ?? 'pending';
    final excluded = access == 'excluded';
    final rejected = access == 'rejected';

    final (IconData icon, Color color, String title, String text) = switch (access) {
      'excluded' => (
          Icons.block,
          AppColors.danger,
          'Вы исключены из гильдии',
          'Ваша история очков и наград сохранена. Если это ошибка — свяжитесь с лидером.'
        ),
      'rejected' => (
          Icons.cancel_outlined,
          AppColors.danger,
          'Заявка отклонена',
          ctx?.reviewNote != null ? 'Причина: ${ctx!.reviewNote}' : 'Лидер отклонил заявку. Исправьте данные и отправьте снова.'
        ),
      _ => (
          Icons.hourglass_top,
          AppColors.warning,
          'Ожидает подтверждения',
          'Лидер гильдии должен подтвердить ваш аккаунт и назначить должность. Мы сообщим, когда это произойдёт.'
        ),
    };

    return Scaffold(
      body: SafeArea(
        child: RefreshIndicator(
          onRefresh: () => s.refresh(silent: true),
          child: ListView(
            padding: const EdgeInsets.all(24),
            children: [
              const SizedBox(height: 12),
              const Center(child: Emblem(size: 110)),
              const SizedBox(height: 20),
              NaCard(
                child: Column(
                  children: [
                    Icon(icon, size: 44, color: color),
                    const SizedBox(height: 12),
                    Text(title, textAlign: TextAlign.center,
                        style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                    const SizedBox(height: 8),
                    Text(text, textAlign: TextAlign.center, style: const TextStyle(color: AppColors.textSecondary)),
                    const SizedBox(height: 16),
                    _row('Никнейм', ctx?.nickname ?? '—'),
                    _row('Игровой ID', ctx?.gameId ?? '—'),
                    _row('Email', ctx?.email ?? s.user?.email ?? '—'),
                  ],
                ),
              ),
              const SizedBox(height: 16),
              if (ctx != null && !ctx.hasLeader && !excluded)
                NaCard(
                  borderColor: AppColors.purple.fade(0.6),
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Text('Лидер ещё не назначен',
                          style: TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      const SizedBox(height: 6),
                      const Text('Если вы лидер гильдии — займите место лидера, чтобы управлять приложением.',
                          style: TextStyle(color: AppColors.textSecondary)),
                      const SizedBox(height: 12),
                      FilledButton.icon(
                        onPressed: _busy ? null : () => _claimLeadership(s),
                        icon: const Icon(Icons.workspace_premium),
                        label: const Text('Я лидер гильдии'),
                      ),
                    ],
                  ),
                ),
              const SizedBox(height: 12),
              if (!excluded)
                OutlinedButton.icon(
                  onPressed: _busy ? null : () => _editProfile(s),
                  icon: const Icon(Icons.edit),
                  label: Text(rejected ? 'Исправить и отправить снова' : 'Изменить мои данные'),
                ),
              const SizedBox(height: 12),
              FilledButton.icon(
                onPressed: _busy ? null : () => _run(() async {}),
                icon: const Icon(Icons.refresh),
                label: const Text('Проверить статус'),
              ),
              const SizedBox(height: 12),
              TextButton.icon(
                onPressed: _busy ? null : () => s.signOut(),
                icon: const Icon(Icons.logout),
                label: const Text('Выйти'),
              ),
            ],
          ),
        ),
      ),
    );
  }

  Widget _row(String label, String value) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 4),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary)),
          const Spacer(),
          Flexible(
            child: Text(value, textAlign: TextAlign.right, overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
        ],
      ),
    );
  }
}
