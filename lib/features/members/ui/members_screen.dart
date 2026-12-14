import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/nav.dart';
import '../../../core/widgets/common.dart';
import '../data/member_models.dart';
import '../data/members_repository.dart';
import 'access_requests_screen.dart';
import 'member_card_screen.dart';
import 'member_form_sheet.dart';

enum _Filter {
  all('Все'),
  staff('Руководство'),
  officers('Офицеры'),
  members('Участники'),
  suspended('Заблокированы'),
  excluded('Исключённые');

  const _Filter(this.label);

  final String label;
}

class MembersScreen extends StatefulWidget {
  const MembersScreen({super.key});

  @override
  State<MembersScreen> createState() => _MembersScreenState();
}

class _MembersScreenState extends State<MembersScreen> with DataReloadMixin {
  List<MemberSummary>? _members;
  Object? _error;
  String _query = '';
  _Filter _filter = _Filter.all;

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
      final list = await _repo.overview(includeExcluded: true);
      if (!mounted) return;
      setState(() {
        _members = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  bool _passes(MemberSummary m) {
    switch (_filter) {
      case _Filter.all:
        return !m.isExcluded;
      case _Filter.staff:
        return !m.isExcluded && (m.role == GuildRole.leader || m.role == GuildRole.deputy);
      case _Filter.officers:
        return !m.isExcluded && m.role == GuildRole.officer;
      case _Filter.members:
        return !m.isExcluded && m.role == GuildRole.member;
      case _Filter.suspended:
        return m.status == MemberStatus.suspended;
      case _Filter.excluded:
        return m.isExcluded;
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final members = _members;
    final inGuild = members?.where((m) => !m.isExcluded).length ?? 0;
    final max = s.settings.maxMembers;
    final visible = members?.where((m) => _passes(m) && m.matches(_query)).toList() ?? const <MemberSummary>[];

    return Scaffold(
      appBar: naAppBar('Участники', actions: [
        if (s.isLeader)
          ListenableBuilder(
            listenable: s.counters,
            builder: (context, _) => IconButton(
              tooltip: 'Заявки на доступ',
              onPressed: () => pushPage(context, const AccessRequestsScreen()),
              icon: Badge(
                isLabelVisible: s.counters.accessRequests > 0,
                label: Text('${s.counters.accessRequests}'),
                backgroundColor: AppColors.purple,
                child: const Icon(Icons.person_add_alt_1),
              ),
            ),
          ),
      ]),
      floatingActionButton: s.isLeader
          ? FloatingActionButton.extended(
              onPressed: () async {
                final added = await showMemberFormSheet(context);
                if (added) _load();
              },
              icon: const Icon(Icons.person_add),
              label: const Text('Добавить'),
            )
          : null,
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                Text('$inGuild / $max', style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                const SizedBox(width: 8),
                const Text('в гильдии', style: TextStyle(color: AppColors.textSecondary)),
                const Spacer(),
                if (inGuild >= max) const Pill('мест нет', color: AppColors.warning),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.symmetric(horizontal: 16),
            child: TextField(
              onChanged: (v) => setState(() => _query = v),
              decoration: naInput('Поиск по нику или ID', icon: Icons.search),
            ),
          ),
          SizedBox(
            height: 52,
            child: ListView(
              scrollDirection: Axis.horizontal,
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
              children: [
                for (final f in _Filter.values)
                  Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: ChoiceChip(
                      label: Text(f.label),
                      selected: _filter == f,
                      onSelected: (_) => setState(() => _filter = f),
                    ),
                  ),
              ],
            ),
          ),
          Expanded(
            child: RefreshIndicator(
              onRefresh: _load,
              child: members == null
                  ? ListView(children: [
                      SizedBox(
                        height: 320,
                        child: _error != null
                            ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
                            : const LoadingView(),
                      ),
                    ])
                  : visible.isEmpty
                      ? ListView(children: const [EmptyView(text: 'Никого нет', icon: Icons.group_off)])
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 96),
                          itemCount: visible.length,
                          itemBuilder: (context, i) => _MemberTile(
                            member: visible[i],
                            onTap: () => pushPage(context, MemberCardScreen(memberId: visible[i].id)),
                          ),
                        ),
            ),
          ),
        ],
      ),
    );
  }
}

class _MemberTile extends StatelessWidget {
  const _MemberTile({required this.member, required this.onTap});

  final MemberSummary member;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final m = member;
    return NaCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
      onTap: onTap,
      child: Row(
        children: [
          CircleAvatar(
            radius: 22,
            backgroundColor: m.isExcluded ? AppColors.surface2 : AppColors.navy,
            child: Icon(m.role.icon, color: m.isExcluded ? AppColors.silverDim : m.role.color),
          ),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        m.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 15,
                          color: m.isExcluded ? AppColors.textSecondary : AppColors.textPrimary,
                        ),
                      ),
                    ),
                    if (!m.hasAccount && !m.isExcluded) ...[
                      const SizedBox(width: 6),
                      const Tooltip(
                        message: 'Нет аккаунта в приложении',
                        child: Icon(Icons.phonelink_off, size: 14, color: AppColors.silverDim),
                      ),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text('ID ${m.gameId}', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                const SizedBox(height: 4),
                Wrap(
                  spacing: 6,
                  runSpacing: 4,
                  children: [
                    if (m.role != GuildRole.member) RoleBadge(m.role),
                    MemberStatusBadge(m.status),
                    if (m.weeklyVouchers > 0)
                      Pill('${m.weeklyVouchers}× нед.', color: RewardType.weeklyVoucher.color, icon: Icons.confirmation_num),
                    if (m.monthlyVouchers > 0)
                      Pill('${m.monthlyVouchers}× мес.', color: RewardType.monthlyVoucher.color, icon: Icons.confirmation_num),
                  ],
                ),
              ],
            ),
          ),
          Column(
            crossAxisAlignment: CrossAxisAlignment.end,
            children: [
              PointsText(m.weekPoints, size: 16),
              const Text('неделя', style: TextStyle(color: AppColors.textSecondary, fontSize: 10)),
              const SizedBox(height: 4),
              Text(formatNumber(m.totalPoints), style: const TextStyle(color: AppColors.silver, fontSize: 12)),
              const Text('всего', style: TextStyle(color: AppColors.textSecondary, fontSize: 10)),
            ],
          ),
        ],
      ),
    );
  }
}
