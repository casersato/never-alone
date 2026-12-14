import 'package:flutter/material.dart';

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
import '../../excel/ui/excel_screen.dart';
import '../../history/ui/history_screen.dart';
import '../../members/ui/access_requests_screen.dart';
import '../../members/ui/member_card_screen.dart';
import '../../notifications/ui/notifications_screen.dart';
import '../../points/ui/points_hub_screen.dart';
import '../../points/ui/submit_points_form.dart';
import '../../rankings/data/ranking_models.dart';
import '../../rewards/ui/archive_screen.dart';
import '../../rewards/ui/rewards_screen.dart';
import '../../settings/ui/settings_screen.dart';
import '../data/dashboard_repository.dart';
import 'home_shell.dart';
import 'top10_card.dart';

class DashboardScreen extends StatefulWidget {
  const DashboardScreen({super.key});

  @override
  State<DashboardScreen> createState() => _DashboardScreenState();
}

class _DashboardScreenState extends State<DashboardScreen> with DataReloadMixin {
  Map<String, dynamic>? _data;
  Object? _error;
  bool _loading = false;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    if (_loading) return;
    _loading = true;
    try {
      final d = await const DashboardRepository().load();
      if (!mounted) return;
      SessionScope.read(context).counters.updateFromDashboard(d);
      setState(() {
        _data = d;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    } finally {
      _loading = false;
    }
  }

  void _openMember(String id) => pushPage(context, MemberCardScreen(memberId: id));

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final d = _data;
    Widget body;
    if (d == null) {
      body = _error != null
          ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
          : const LoadingView(text: 'Загружаем гильдию…');
    } else {
      final shell = HomeShellScope.maybeOf(context);
      body = RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            _Header(data: d, session: s),
            if (s.isSuspended) ...[
              const SizedBox(height: 12),
              NaCard(
                borderColor: AppColors.warning.fade(0.6),
                child: const Row(
                  children: [
                    Icon(Icons.lock_clock, color: AppColors.warning),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text('Ваш аккаунт временно заблокирован: доступен только просмотр.',
                          style: TextStyle(color: AppColors.textSecondary)),
                    ),
                  ],
                ),
              ),
            ],
            const SizedBox(height: 14),
            _MyStats(my: asMap(d['my'])),
            if (s.canSeeAll || s.canSubmitPoints) ...[
              SectionTitle(s.isLeader ? 'Панель лидера' : 'Управление'),
              _ControlPanel(data: d, session: s),
            ],
            SectionTitle(
              'ТОП-10 недели',
              trailing: Text(_range(d['week_start'], d['week_end']), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
            Top10Card(
              rows: asMapList(d['top_week']),
              emptyText: 'На этой неделе ещё нет одобренных очков',
              onMore: shell == null ? null : () => shell.goTo(HomeTab.rankings, period: RankingPeriod.week),
              onTapMember: _openMember,
            ),
            SectionTitle(
              'ТОП-10 месяца',
              trailing: Text(_monthLabel(d['month_start']), style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
            Top10Card(
              rows: asMapList(d['top_month']),
              emptyText: 'В этом месяце ещё нет одобренных очков',
              onMore: shell == null ? null : () => shell.goTo(HomeTab.rankings, period: RankingPeriod.month),
              onTapMember: _openMember,
            ),
            const SectionTitle('Последние начисления'),
            _RecentPoints(rows: asMapList(d['recent_points']), onTapMember: _openMember),
            const SectionTitle('Последние награды'),
            _RecentRewards(rows: asMapList(d['recent_rewards']), onTapMember: _openMember),
            const SectionTitle('Разделы'),
            _Sections(session: s),
          ],
        ),
      );
    }
    return Scaffold(body: SafeArea(child: body));
  }

  static String _range(Object? start, Object? end) {
    final s = asDate(start);
    final e = asDate(end);
    if (s == null || e == null) return '';
    return '${formatDateShort(s)} – ${formatDateShort(e)}';
  }

  static String _monthLabel(Object? start) {
    final s = asDate(start);
    return s == null ? '' : monthTitle(s);
  }
}

class _Header extends StatelessWidget {
  const _Header({required this.data, required this.session});

  final Map<String, dynamic> data;
  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final counts = asMap(data['counts']);
    final total = asInt(counts['total']);
    final max = asInt(counts['max_members'], 55);
    final role = session.role;
    return Container(
      padding: const EdgeInsets.all(16),
      decoration: BoxDecoration(
        gradient: AppColors.heroGradient,
        borderRadius: BorderRadius.circular(22),
        border: Border.all(color: AppColors.borderStrong),
        boxShadow: [BoxShadow(color: AppColors.purple.fade(0.12), blurRadius: 24, offset: const Offset(0, 8))],
      ),
      child: Column(
        children: [
          Row(
            children: [
              const Emblem(size: 64),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(
                      asString(data['guild_name'], 'NEVER ALONE').toUpperCase(),
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900, letterSpacing: 2.5),
                    ),
                    const SizedBox(height: 2),
                    Text('Участников: $total / $max',
                        style: const TextStyle(color: AppColors.silver, fontWeight: FontWeight.w600)),
                  ],
                ),
              ),
              ListenableBuilder(
                listenable: session.counters,
                builder: (context, _) => IconButton(
                  tooltip: 'Уведомления',
                  onPressed: () => pushPage(context, const NotificationsScreen()),
                  icon: Badge(
                    isLabelVisible: session.counters.unreadNotifications > 0,
                    label: Text('${session.counters.unreadNotifications}'),
                    backgroundColor: AppColors.purple,
                    child: const Icon(Icons.notifications_outlined),
                  ),
                ),
              ),
            ],
          ),
          const SizedBox(height: 12),
          ClipRRect(
            borderRadius: BorderRadius.circular(6),
            child: LinearProgressIndicator(
              value: max == 0 ? 0 : (total / max).clamp(0, 1).toDouble(),
              minHeight: 6,
              backgroundColor: AppColors.surface2,
              color: total >= max ? AppColors.warning : AppColors.silver,
            ),
          ),
          const SizedBox(height: 10),
          Row(
            children: [
              if (role != null) RoleBadge(role),
              const SizedBox(width: 8),
              Expanded(
                child: Text(session.context?.nickname ?? '',
                    maxLines: 1,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textSecondary)),
              ),
              Text(
                'Лидер 1 · Зам ${asInt(counts['deputies'])} · Офицеры ${asInt(counts['officers'])}/${asInt(counts['max_officers'], 3)}',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
              ),
            ],
          ),
        ],
      ),
    );
  }
}

class _MyStats extends StatelessWidget {
  const _MyStats({required this.my});

  final Map<String, dynamic> my;

  String _sub(Map<String, dynamic>? row) {
    if (row == null) return '—';
    final place = asInt(row['place']);
    final pts = asInt(row['points']);
    return pts > 0 ? '$place место' : 'без очков';
  }

  @override
  Widget build(BuildContext context) {
    final week = asMapOrNull(my['week']);
    final month = asMapOrNull(my['month']);
    final all = asMapOrNull(my['all']);
    return Row(
      children: [
        Expanded(
          child: StatTile(
            label: 'Моя неделя',
            value: formatNumber(asInt(week?['points'])),
            sub: _sub(week),
            icon: Icons.calendar_view_week,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StatTile(
            label: 'Мой месяц',
            value: formatNumber(asInt(month?['points'])),
            sub: _sub(month),
            icon: Icons.calendar_month,
          ),
        ),
        const SizedBox(width: 10),
        Expanded(
          child: StatTile(
            label: 'Всего',
            value: formatNumber(asInt(all?['points'])),
            sub: _sub(all),
            icon: Icons.all_inclusive,
            color: AppColors.purpleSoft,
          ),
        ),
      ],
    );
  }
}

class _ControlPanel extends StatelessWidget {
  const _ControlPanel({required this.data, required this.session});

  final Map<String, dynamic> data;
  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final pending = asInt(data['pending_requests']);
    final reviews = asInt(data['pending_reviews']);
    final toIssue = asInt(data['rewards_to_issue']);
    final access = asInt(data['access_requests']);
    final tiles = <Widget>[
      _CounterTile(
        label: session.canSeeAll ? 'Заявки на одобрение' : 'Мои заявки ждут',
        count: pending,
        icon: Icons.fact_check,
        highlight: session.isLeader && pending > 0,
        onTap: () => pushPage(
          context,
          PointsHubScreen(initialSection: session.isLeader ? PointsSection.approvals : PointsSection.requests),
        ),
      ),
      if (session.canSeeAll)
        _CounterTile(
          label: 'Итоги к утверждению',
          count: reviews,
          icon: Icons.emoji_events,
          highlight: session.isLeader && reviews > 0,
          onTap: () => pushPage(context, const RewardsScreen(initialTab: 0)),
        ),
      if (session.canSeeAll)
        _CounterTile(
          label: 'Награды к выдаче',
          count: toIssue,
          icon: Icons.card_giftcard,
          highlight: session.isLeader && toIssue > 0,
          onTap: () => pushPage(context, const RewardsScreen(initialTab: 1)),
        ),
      if (session.isLeader)
        _CounterTile(
          label: 'Заявки на доступ',
          count: access,
          icon: Icons.person_add_alt_1,
          highlight: access > 0,
          onTap: () => pushPage(context, const AccessRequestsScreen()),
        ),
    ];
    return Column(
      children: [
        GridView.count(
          crossAxisCount: 2,
          shrinkWrap: true,
          physics: const NeverScrollableScrollPhysics(),
          mainAxisSpacing: 10,
          crossAxisSpacing: 10,
          childAspectRatio: 1.9,
          children: tiles,
        ),
        if (session.canSubmitPoints) ...[
          const SizedBox(height: 12),
          SizedBox(
            width: double.infinity,
            child: FilledButton.icon(
              onPressed: () => pushPage(context, const SubmitPointsScreen()),
              icon: const Icon(Icons.add_circle_outline),
              label: Text(session.isLeader ? 'Начислить очки' : 'Отправить заявку на очки'),
            ),
          ),
        ],
      ],
    );
  }
}

class _CounterTile extends StatelessWidget {
  const _CounterTile({
    required this.label,
    required this.count,
    required this.icon,
    required this.onTap,
    this.highlight = false,
  });

  final String label;
  final int count;
  final IconData icon;
  final VoidCallback onTap;
  final bool highlight;

  @override
  Widget build(BuildContext context) {
    return NaCard(
      onTap: onTap,
      padding: const EdgeInsets.all(12),
      borderColor: highlight ? AppColors.purple.fade(0.8) : null,
      gradient: highlight
          ? const LinearGradient(colors: [Color(0xFF1D1840), Color(0xFF0D1428)])
          : null,
      child: Row(
        children: [
          Icon(icon, color: highlight ? AppColors.purpleSoft : AppColors.silver),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text('$count', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                Text(label,
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _RecentPoints extends StatelessWidget {
  const _RecentPoints({required this.rows, required this.onTapMember});

  final List<Map<String, dynamic>> rows;
  final void Function(String id) onTapMember;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const NaCard(child: EmptyView(text: 'Одобренных начислений пока нет', icon: Icons.bolt));
    }
    return NaCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final r in rows)
            ListTile(
              dense: true,
              onTap: () => onTapMember(asString(r['member_id'])),
              leading: CircleAvatar(
                radius: 18,
                backgroundColor: AppColors.navy,
                child: Icon(r['kind'] == 'correction' ? Icons.tune : Icons.bolt, size: 18, color: AppColors.ice),
              ),
              title: Text(asString(r['nickname']), style: const TextStyle(fontWeight: FontWeight.w700)),
              subtitle: Text(
                'за ${formatDate(asDate(r['earned_on']))} · ${asString(r['submitted_by_name'])}',
                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
              ),
              trailing: PointsText(
                asInt(r['points']),
                signed: true,
                color: asInt(r['points']) >= 0 ? AppColors.success : AppColors.danger,
              ),
            ),
        ],
      ),
    );
  }
}

class _RecentRewards extends StatelessWidget {
  const _RecentRewards({required this.rows, required this.onTapMember});

  final List<Map<String, dynamic>> rows;
  final void Function(String id) onTapMember;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return const NaCard(child: EmptyView(text: 'Наград пока не было', icon: Icons.card_giftcard));
    }
    return NaCard(
      padding: const EdgeInsets.symmetric(vertical: 6),
      child: Column(
        children: [
          for (final r in rows)
            Builder(builder: (context) {
              final type = RewardType.parse(r['reward_type']);
              final status = RewardStatus.parse(r['status']);
              final start = asDate(r['period_start']);
              final period = start == null
                  ? ''
                  : (type == RewardType.weeklyVoucher ? 'неделя ${weekTitle(start)}' : monthTitle(start));
              return ListTile(
                dense: true,
                onTap: () => onTapMember(asString(r['member_id'])),
                leading: CircleAvatar(
                  radius: 18,
                  backgroundColor: type.color.fade(0.18),
                  child: Icon(Icons.confirmation_num, size: 18, color: type.color),
                ),
                title: Text(asString(r['nickname']), style: const TextStyle(fontWeight: FontWeight.w700)),
                subtitle: Text('${type.label} · $period',
                    style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                trailing: Pill(status.label, color: status.color),
              );
            }),
        ],
      ),
    );
  }
}

class _Sections extends StatelessWidget {
  const _Sections({required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    final shell = HomeShellScope.maybeOf(context);
    final tiles = <Widget>[
      if (session.canSubmitPoints)
        ActionTile(
            icon: Icons.add_circle_outline,
            label: 'Начислить очки',
            onTap: () => pushPage(context, const SubmitPointsScreen())),
      ActionTile(
          icon: Icons.leaderboard,
          label: 'Рейтинги',
          onTap: () => shell?.goTo(HomeTab.rankings, period: RankingPeriod.week)),
      ActionTile(icon: Icons.groups, label: 'Участники', onTap: () => shell?.goTo(HomeTab.members)),
      ActionTile(icon: Icons.card_giftcard, label: 'Награды', onTap: () => shell?.goTo(HomeTab.rewards)),
      ActionTile(icon: Icons.inventory_2_outlined, label: 'Архив итогов', onTap: () => pushPage(context, const ArchiveScreen())),
      if (session.canSeeAll)
        ActionTile(icon: Icons.history, label: 'Журнал действий', onTap: () => pushPage(context, const HistoryScreen())),
      if (session.canSeeAll)
        ActionTile(icon: Icons.table_view, label: 'Excel', onTap: () => pushPage(context, const ExcelScreen())),
      ActionTile(
          icon: Icons.notifications_outlined,
          label: 'Уведомления',
          onTap: () => pushPage(context, const NotificationsScreen())),
      ActionTile(icon: Icons.settings_outlined, label: 'Настройки', onTap: () => pushPage(context, const SettingsScreen())),
    ];
    return GridView.count(
      crossAxisCount: 3,
      shrinkWrap: true,
      physics: const NeverScrollableScrollPhysics(),
      mainAxisSpacing: 10,
      crossAxisSpacing: 10,
      childAspectRatio: 1.05,
      children: tiles,
    );
  }
}
