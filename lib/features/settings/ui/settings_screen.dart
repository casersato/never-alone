import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/config/app_config.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../../auth/data/auth_repository.dart';
import '../../notifications/push/push_service.dart';
import '../data/settings_repository.dart';

class SettingsScreen extends StatefulWidget {
  const SettingsScreen({super.key});

  @override
  State<SettingsScreen> createState() => _SettingsScreenState();
}

class _SettingsScreenState extends State<SettingsScreen> {
  bool _busy = false;

  static const _repo = SettingsRepository();

  Future<void> _save(Future<void> Function() action) async {
    setState(() => _busy = true);
    final session = SessionScope.read(context);
    try {
      await action();
      await session.refresh(silent: true);
      session.notifyDataChanged();
      AppMessages.success('Настройки сохранены');
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _editMinActivity(SessionController s) async {
    final value = await textInputDialog(
      context,
      title: 'Минимум активности',
      label: 'Очков за ${s.settings.activityPeriod == PeriodType.week ? 'неделю' : 'месяц'}',
      initial: '${s.settings.minActivityPoints}',
      required: true,
      maxLength: 9,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
    );
    if (value == null) return;
    final n = int.tryParse(value);
    if (n == null) return;
    await _save(() => _repo.update(minActivityPoints: n));
  }

  Future<void> _editPeriod(SessionController s) async {
    final period = await pickOption<PeriodType>(context,
        title: 'Минимум активности считается за',
        selected: s.settings.activityPeriod,
        options: const [PickOption(PeriodType.week, 'Неделю'), PickOption(PeriodType.month, 'Месяц')]);
    if (period == null || period == s.settings.activityPeriod) return;
    await _save(() => _repo.update(activityPeriod: period));
  }

  Future<void> _editName(SessionController s) async {
    final name = await textInputDialog(context,
        title: 'Название гильдии', label: 'Название', initial: s.settings.guildName, required: true, maxLength: 40);
    if (name == null || name == s.settings.guildName) return;
    await _save(() => _repo.update(guildName: name));
  }

  Future<void> _changePassword() async {
    final pass = await textInputDialog(context,
        title: 'Новый пароль', label: 'Пароль (минимум 6 символов)', required: true, maxLength: 72);
    if (pass == null) return;
    if (pass.length < 6) {
      AppMessages.error('Пароль должен быть не короче 6 символов');
      return;
    }
    try {
      await const AuthRepository().changePassword(pass);
      AppMessages.success('Пароль изменён');
    } catch (e) {
      AppMessages.error(e);
    }
  }

  Future<void> _changeServer(SessionController s) async {
    final ok = await confirmDialog(context,
        title: 'Сменить сервер?',
        message: 'Вы выйдете из аккаунта. После перезапуска приложения нужно будет ввести новый адрес Supabase.',
        confirmText: 'Сменить',
        destructive: true);
    if (!ok) return;
    await s.signOut();
    await AppConfig.clear();
    AppMessages.info('Перезапустите приложение, чтобы ввести новый сервер');
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final st = s.settings;
    final leader = s.isLeader;
    return Scaffold(
      appBar: naAppBar('Настройки'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const SectionTitle('Гильдия', padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
          NaCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _tile('Название', st.guildName, Icons.shield, leader && !_busy ? () => _editName(s) : null),
                _tile('Минимум активности', formatPoints(st.minActivityPoints), Icons.speed,
                    leader && !_busy ? () => _editMinActivity(s) : null),
                _tile('Период активности', st.activityPeriod == PeriodType.week ? 'неделя' : 'месяц', Icons.date_range,
                    leader && !_busy ? () => _editPeriod(s) : null),
                _tile('Часовой пояс', st.timezone, Icons.schedule, null),
                _tile('Неделя', 'понедельник — воскресенье', Icons.calendar_view_week, null),
                _tile('Месяц', 'календарный', Icons.calendar_month, null),
                _tile('Максимум участников', '${st.maxMembers}', Icons.groups, null),
                _tile('Состав', '1 лидер · 1 заместитель · ${st.maxOfficers} офицера', Icons.account_tree, null),
              ],
            ),
          ),
          if (!leader)
            const Padding(
              padding: EdgeInsets.fromLTRB(4, 8, 4, 0),
              child: Text('Изменять настройки может только лидер.',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
          const SectionTitle('Аккаунт'),
          NaCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _tile('Никнейм', s.context?.nickname ?? '—', Icons.badge, null),
                _tile('Должность', s.role?.label ?? '—', Icons.military_tech, null),
                _tile('Email', s.user?.email ?? '—', Icons.alternate_email, null),
                _tile('Сменить пароль', '', Icons.password, _changePassword),
              ],
            ),
          ),
          const SectionTitle('Уведомления'),
          NaCard(
            child: Row(
              children: [
                Icon(PushService.instance.available ? Icons.notifications_active : Icons.notifications_paused,
                    color: PushService.instance.available ? AppColors.success : AppColors.silverDim),
                const SizedBox(width: 12),
                Expanded(
                  child: Text(PushService.instance.statusText, style: const TextStyle(color: AppColors.textSecondary)),
                ),
                if (PushService.instance.available)
                  TextButton(
                    onPressed: () async {
                      await PushService.instance.registerForUser();
                      if (mounted) setState(() {});
                    },
                    child: const Text('Включить'),
                  ),
              ],
            ),
          ),
          const SectionTitle('Сервер'),
          NaCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                _tile('Supabase', s.config.host, Icons.cloud_done, null),
                _tile('Версия приложения', AppConfig.appVersion, Icons.info_outline, null),
                if (!s.config.builtIn) _tile('Сменить сервер', '', Icons.swap_horiz, () => _changeServer(s)),
              ],
            ),
          ),
          const SizedBox(height: 20),
          OutlinedButton.icon(
            onPressed: () async {
              final ok = await confirmDialog(context, title: 'Выйти из аккаунта?', message: 'Данные гильдии останутся на сервере.', confirmText: 'Выйти');
              if (!ok || !context.mounted) return;
              Navigator.of(context).popUntil((r) => r.isFirst);
              await s.signOut();
            },
            style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
            icon: const Icon(Icons.logout),
            label: const Text('Выйти'),
          ),
        ],
      ),
    );
  }

  Widget _tile(String title, String value, IconData icon, VoidCallback? onTap) {
    return ListTile(
      leading: Icon(icon, color: AppColors.silverDim),
      title: Text(title),
      subtitle: value.isEmpty ? null : Text(value, style: const TextStyle(color: AppColors.silver)),
      trailing: onTap == null ? null : const Icon(Icons.chevron_right, color: AppColors.purpleSoft),
      onTap: onTap,
    );
  }
}
