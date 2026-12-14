import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_controller.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/json_utils.dart';
import '../../../core/utils/nav.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../../points/ui/requests_list.dart';
import '../../points/ui/submit_points_form.dart';
import '../../rewards/data/reward_models.dart';
import '../data/members_repository.dart';
import 'member_form_sheet.dart';

enum _Action { addPoints, edit, role, transfer, suspend, unsuspend, exclude, restore, unlink, history }

/// Карточка игрока: очки, места, ваучеры, история наград и начислений.
class MemberCardScreen extends StatefulWidget {
  const MemberCardScreen({super.key, required this.memberId});

  final String memberId;

  @override
  State<MemberCardScreen> createState() => _MemberCardScreenState();
}

class _MemberCardScreenState extends State<MemberCardScreen> with DataReloadMixin {
  Map<String, dynamic>? _card;
  Object? _error;

  static const _repo = MembersRepository();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    try {
      final c = await _repo.card(widget.memberId);
      if (!mounted) return;
      setState(() {
        _card = c;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _do(Future<void> Function() action, String success) async {
    try {
      await action();
      AppMessages.success(success);
      if (!mounted) return;
      final s = SessionScope.read(context);
      s.notifyDataChanged();
      await s.refresh(silent: true);
      await _load();
    } catch (e) {
      AppMessages.error(e);
    }
  }

  List<PickOption<_Action>> _actions(SessionController s, Map<String, dynamic> m) {
    final status = MemberStatus.parse(m['status']);
    final role = GuildRole.parse(m['role']);
    final isSelf = asString(m['id']) == s.memberId;
    final hasAccount = asBool(m['has_account']);
    final opts = <PickOption<_Action>>[];
    if (s.canSubmitPoints && status == MemberStatus.active) {
      opts.add(const PickOption(_Action.addPoints, 'Начислить очки', icon: Icons.bolt));
    }
    if (s.canSeeAll) {
      opts.add(const PickOption(_Action.history, 'Все начисления игрока', icon: Icons.receipt_long));
    }
    if (!s.isLeader) return opts;
    opts.add(const PickOption(_Action.edit, 'Изменить ник / ID / дату', icon: Icons.edit));
    if (role != GuildRole.leader && status != MemberStatus.excluded) {
      opts.add(const PickOption(_Action.role, 'Изменить должность', icon: Icons.military_tech));
    }
    if (!isSelf && status == MemberStatus.active && hasAccount) {
      opts.add(const PickOption(_Action.transfer, 'Передать лидерство', icon: Icons.workspace_premium));
    }
    if (role != GuildRole.leader && status == MemberStatus.active) {
      opts.add(const PickOption(_Action.suspend, 'Временно заблокировать', icon: Icons.lock_clock, color: AppColors.warning));
    }
    if (status == MemberStatus.suspended) {
      opts.add(const PickOption(_Action.unsuspend, 'Снять блокировку', icon: Icons.lock_open, color: AppColors.success));
    }
    if (role != GuildRole.leader && status != MemberStatus.excluded) {
      opts.add(const PickOption(_Action.exclude, 'Исключить из гильдии', icon: Icons.person_remove, color: AppColors.danger));
    }
    if (status == MemberStatus.excluded) {
      opts.add(const PickOption(_Action.restore, 'Вернуть в гильдию', icon: Icons.person_add, color: AppColors.success));
    }
    if (!isSelf && hasAccount) {
      opts.add(const PickOption(_Action.unlink, 'Отвязать аккаунт', icon: Icons.link_off));
    }
    return opts;
  }

  Future<void> _openActions(SessionController s, Map<String, dynamic> m) async {
    final action = await pickOption<_Action>(context, title: asString(m['nickname']), options: _actions(s, m));
    if (action == null || !mounted) return;
    final id = asString(m['id']);
    final nick = asString(m['nickname']);
    switch (action) {
      case _Action.addPoints:
        await pushPage(context, SubmitPointsScreen(memberId: id, memberNickname: nick));
        _load();
      case _Action.history:
        await pushPage(
          context,
          Scaffold(appBar: naAppBar('Начисления: $nick'), body: RequestsList(onlyMine: false, memberId: id)),
        );
      case _Action.edit:
        final saved = await showMemberFormSheet(context,
            memberId: id, nickname: nick, gameId: asString(m['game_id']), joinedOn: asDate(m['joined_on']));
        if (saved) _load();
      case _Action.role:
        final current = GuildRole.parse(m['role']);
        final role = await pickOption<GuildRole>(
          context,
          title: 'Должность: $nick',
          selected: current,
          options: [
            for (final r in const [GuildRole.deputy, GuildRole.officer, GuildRole.member])
              PickOption(r, r.label,
                  subtitle: switch (r) {
                    GuildRole.deputy => 'Видит всё, создаёт заявки, не одобряет',
                    GuildRole.officer => 'Отправляет заявки на очки (максимум 3)',
                    _ => 'Смотрит рейтинги и свою статистику',
                  }),
          ],
        );
        if (role == null || role == current) return;
        await _do(() => _repo.setRole(id, role), '$nick: теперь ${role.label.toLowerCase()}');
      case _Action.transfer:
        final transferOk = await confirmDialog(context,
            title: 'Передать лидерство?',
            message: '$nick станет лидером и получит полный контроль. Вы займёте его текущую должность. '
                'Отменить это сможет только новый лидер.',
            confirmText: 'Передать',
            destructive: true);
        if (transferOk) await _do(() => _repo.transferLeadership(id), 'Лидерство передано: $nick');
      case _Action.suspend:
        final suspendReason = await textInputDialog(context,
            title: 'Блокировка: $nick', label: 'Причина (необязательно)', confirmText: 'Далее');
        if (suspendReason == null || !mounted) return;
        final days = await pickOption<int>(context, title: 'Срок блокировки', options: const [
          PickOption(1, '1 день'),
          PickOption(3, '3 дня'),
          PickOption(7, '7 дней'),
          PickOption(30, '30 дней'),
          PickOption(0, 'Без срока (до ручной разблокировки)'),
        ]);
        if (days == null || !mounted) return;
        final today = s.context?.today ?? dateOnly(DateTime.now());
        await _do(
          () => _repo.suspend(id,
              until: days == 0 ? null : today.add(Duration(days: days)),
              reason: suspendReason.isEmpty ? null : suspendReason),
          '$nick заблокирован',
        );
      case _Action.unsuspend:
        await _do(() => _repo.unsuspend(id), 'Блокировка снята');
      case _Action.exclude:
        final excludeReason = await textInputDialog(context,
            title: 'Исключить $nick?',
            label: 'Причина (необязательно)',
            message: 'История очков и наград сохранится. Игрока можно будет вернуть.',
            confirmText: 'Исключить');
        if (excludeReason == null) return;
        await _do(() => _repo.exclude(id, reason: excludeReason.isEmpty ? null : excludeReason),
            '$nick исключён из гильдии');
      case _Action.restore:
        await _do(() => _repo.restore(id), '$nick снова в гильдии');
      case _Action.unlink:
        final unlinkOk = await confirmDialog(context,
            title: 'Отвязать аккаунт?',
            message: 'Игрок потеряет доступ к приложению, пока вы снова не подтвердите его заявку.',
            confirmText: 'Отвязать',
            destructive: true);
        if (unlinkOk) await _do(() => _repo.unlinkAccount(id), 'Аккаунт отвязан');
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final card = _card;
    if (card == null) {
      return Scaffold(
        appBar: naAppBar('Игрок'),
        body: _error != null
            ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
            : const LoadingView(),
      );
    }
    final m = asMap(card['member']);
    final role = GuildRole.parse(m['role']);
    final status = MemberStatus.parse(m['status']);
    final rewards = asMapList(card['rewards']).map(Reward.fromJson).toList();
    final recent = asMapList(card['recent_points']);
    final actions = _actions(s, m);
    final activityWeek = PeriodType.parse(card['activity_period']) == PeriodType.week;
    final minActivity = asInt(card['min_activity_points'], 3000);
    final activityPoints = activityWeek ? asInt(card['week_points']) : asInt(card['month_points']);

    return Scaffold(
      appBar: naAppBar(asString(m['nickname'])),
      bottomNavigationBar: actions.isEmpty
          ? null
          : SafeArea(
              child: Padding(
                padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
                child: FilledButton.icon(
                  onPressed: () => _openActions(s, m),
                  icon: const Icon(Icons.tune),
                  label: Text(s.isLeader ? 'Управление участником' : 'Действия'),
                ),
              ),
            ),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
          children: [
            NaCard(
              gradient: AppColors.heroGradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Row(
                    children: [
                      CircleAvatar(
                        radius: 28,
                        backgroundColor: AppColors.navy,
                        child: Icon(role.icon, color: role.color, size: 28),
                      ),
                      const SizedBox(width: 14),
                      Expanded(
                        child: Column(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            Text(asString(m['nickname']),
                                style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                            const SizedBox(height: 4),
                            Wrap(spacing: 6, runSpacing: 4, children: [RoleBadge(role), MemberStatusBadge(status)]),
                          ],
                        ),
                      ),
                    ],
                  ),
                  const SizedBox(height: 14),
                  _info('Игровой ID', asString(m['game_id']), copy: true),
                  _info('В гильдии с', formatDate(asDate(m['joined_on']))),
                  _info('Аккаунт в приложении', asBool(m['has_account']) ? 'привязан' : 'нет'),
                  if (status == MemberStatus.suspended)
                    _info('Блокировка', m['suspended_until'] == null ? 'без срока' : 'до ${formatDate(asDate(m['suspended_until']))}'),
                  if (asStringOrNull(m['status_reason']) != null) _info('Причина', asString(m['status_reason'])),
                ],
              ),
            ),
            const SectionTitle('Очки'),
            Row(
              children: [
                Expanded(child: _stat('Неделя', card['week_points'], card['week_place'])),
                const SizedBox(width: 10),
                Expanded(child: _stat('Месяц', card['month_points'], card['month_place'])),
                const SizedBox(width: 10),
                Expanded(child: _stat('Всего', card['total_points'], card['total_place'], color: AppColors.purpleSoft)),
              ],
            ),
            const SizedBox(height: 10),
            NaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text('Активность за ${activityWeek ? 'неделю' : 'месяц'}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  const SizedBox(height: 8),
                  ClipRRect(
                    borderRadius: BorderRadius.circular(6),
                    child: LinearProgressIndicator(
                      minHeight: 8,
                      value: minActivity == 0 ? 1 : (activityPoints / minActivity).clamp(0, 1).toDouble(),
                      backgroundColor: AppColors.surface2,
                      color: activityPoints >= minActivity ? AppColors.success : AppColors.warning,
                    ),
                  ),
                  const SizedBox(height: 6),
                  Text('${formatNumber(activityPoints)} из ${formatNumber(minActivity)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                ],
              ),
            ),
            const SectionTitle('Награды'),
            Row(
              children: [
                Expanded(
                  child: StatTile(
                    label: 'Недельные ваучеры',
                    value: '${asInt(card['weekly_vouchers'])}',
                    icon: Icons.confirmation_num,
                    color: RewardType.weeklyVoucher.color,
                  ),
                ),
                const SizedBox(width: 10),
                Expanded(
                  child: StatTile(
                    label: 'Месячные ваучеры',
                    value: '${asInt(card['monthly_vouchers'])}',
                    icon: Icons.confirmation_num,
                    color: RewardType.monthlyVoucher.color,
                  ),
                ),
              ],
            ),
            if (asInt(card['vouchers_waiting']) > 0)
              Padding(
                padding: const EdgeInsets.only(top: 8),
                child: Text('Ждут выдачи: ${asInt(card['vouchers_waiting'])}',
                    style: const TextStyle(color: AppColors.warning)),
              ),
            const SizedBox(height: 10),
            if (rewards.isEmpty)
              const NaCard(child: EmptyView(text: 'Наград пока нет', icon: Icons.card_giftcard))
            else
              NaCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final r in rewards)
                      ListTile(
                        dense: true,
                        leading: Icon(Icons.confirmation_num, color: r.type.color),
                        title: Text(r.type.label, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          '${r.periodTitle} · ${formatPoints(r.points)}'
                          '${r.issuedAt != null ? ' · выдан ${formatDate(r.issuedAt)}' : ''}'
                          '${r.cancelledReason != null ? ' · ${r.cancelledReason}' : ''}',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        trailing: Pill(r.status.label, color: r.status.color),
                      ),
                  ],
                ),
              ),
            const SectionTitle('Последние начисления'),
            if (recent.isEmpty)
              const NaCard(child: EmptyView(text: 'Одобренных начислений нет', icon: Icons.bolt))
            else
              NaCard(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Column(
                  children: [
                    for (final p in recent)
                      ListTile(
                        dense: true,
                        leading: Icon(p['kind'] == 'correction' ? Icons.tune : Icons.bolt,
                            color: asInt(p['points']) >= 0 ? AppColors.success : AppColors.danger),
                        title: Text('за ${formatDate(asDate(p['earned_on']))}'),
                        subtitle: Text(
                          [
                            'от ${asString(p['submitted_by_name'])}',
                            if (asStringOrNull(p['comment']) != null) asString(p['comment']),
                          ].join(' · '),
                          maxLines: 2,
                          overflow: TextOverflow.ellipsis,
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        trailing: PointsText(asInt(p['points']), signed: true,
                            color: asInt(p['points']) >= 0 ? AppColors.success : AppColors.danger),
                      ),
                  ],
                ),
              ),
            if (card['pending_requests'] != null && asInt(card['pending_requests']) > 0)
              Padding(
                padding: const EdgeInsets.only(top: 10),
                child: Text('Заявок на одобрении: ${asInt(card['pending_requests'])}',
                    style: const TextStyle(color: AppColors.warning)),
              ),
          ],
        ),
      ),
    );
  }

  Widget _stat(String label, Object? points, Object? place, {Color? color}) {
    final p = asIntOrNull(place);
    return StatTile(
      label: label,
      value: formatNumber(asInt(points)),
      sub: p == null ? '—' : (asInt(points) > 0 ? '$p место' : 'без очков'),
      color: color,
    );
  }

  Widget _info(String label, String value, {bool copy = false}) {
    return Padding(
      padding: const EdgeInsets.symmetric(vertical: 3),
      child: Row(
        children: [
          Text(label, style: const TextStyle(color: AppColors.textSecondary)),
          const Spacer(),
          Flexible(
            child: Text(value,
                textAlign: TextAlign.right,
                overflow: TextOverflow.ellipsis,
                style: const TextStyle(fontWeight: FontWeight.w700)),
          ),
          if (copy)
            InkWell(
              onTap: () {
                Clipboard.setData(ClipboardData(text: value));
                AppMessages.info('Скопировано: $value');
              },
              child: const Padding(
                padding: EdgeInsets.only(left: 8),
                child: Icon(Icons.copy, size: 16, color: AppColors.purpleSoft),
              ),
            ),
        ],
      ),
    );
  }
}
