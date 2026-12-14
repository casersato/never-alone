import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/nav.dart';
import '../../../core/widgets/common.dart';
import '../../members/ui/member_card_screen.dart';
import '../data/reward_models.dart';
import '../data/rewards_repository.dart';
import 'archive_screen.dart';
import 'period_screen.dart';
import 'reward_widgets.dart';

/// Награды: итоги к утверждению → награды к выдаче → история.
class RewardsScreen extends StatelessWidget {
  const RewardsScreen({super.key, this.initialTab = 0});

  final int initialTab;

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return DefaultTabController(
      length: 3,
      initialIndex: initialTab < 0 ? 0 : (initialTab > 2 ? 2 : initialTab),
      child: Scaffold(
        appBar: naAppBar(
          'Награды',
          actions: [
            IconButton(
              tooltip: 'Архив итогов',
              icon: const Icon(Icons.inventory_2_outlined),
              onPressed: () => pushPage(context, const ArchiveScreen()),
            ),
          ],
          bottom: TabBar(
            indicatorColor: AppColors.purple,
            labelColor: AppColors.ice,
            unselectedLabelColor: AppColors.textSecondary,
            dividerColor: AppColors.border,
            tabs: [
              ListenableBuilder(
                listenable: s.counters,
                builder: (context, _) => Tab(
                  child: Badge(
                    isLabelVisible: s.canSeeAll && s.counters.pendingReviews > 0,
                    label: Text('${s.counters.pendingReviews}'),
                    backgroundColor: AppColors.purple,
                    child: const Padding(padding: EdgeInsets.only(right: 10), child: Text('К решению')),
                  ),
                ),
              ),
              ListenableBuilder(
                listenable: s.counters,
                builder: (context, _) => Tab(
                  child: Badge(
                    isLabelVisible: s.canSeeAll && s.counters.rewardsToIssue > 0,
                    label: Text('${s.counters.rewardsToIssue}'),
                    backgroundColor: AppColors.purple,
                    child: const Padding(padding: EdgeInsets.only(right: 10), child: Text('К выдаче')),
                  ),
                ),
              ),
              const Tab(text: 'Все'),
            ],
          ),
        ),
        body: const TabBarView(
          children: [
            _PendingPeriodsTab(),
            _RewardsTab(status: RewardStatus.approved),
            _RewardsTab(),
          ],
        ),
      ),
    );
  }
}

class _PendingPeriodsTab extends StatefulWidget {
  const _PendingPeriodsTab();

  @override
  State<_PendingPeriodsTab> createState() => _PendingPeriodsTabState();
}

class _PendingPeriodsTabState extends State<_PendingPeriodsTab>
    with DataReloadMixin, AutomaticKeepAliveClientMixin {
  List<PeriodResult>? _items;
  Object? _error;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    try {
      final list = await const RewardsRepository().periods(status: 'pending_review', limit: 100);
      if (!mounted) return;
      setState(() {
        _items = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = SessionScope.of(context);
    final items = _items;
    if (items == null) {
      return _error != null
          ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
          : const LoadingView();
    }
    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.all(16),
        children: [
          NaCard(
            child: Text(
              s.isLeader
                  ? 'После окончания недели или месяца приложение определяет предварительного победителя. '
                      'Проверьте результаты и утвердите победителя — награда будет зарегистрирована.'
                  : 'Итоги завершённых периодов ждут решения лидера.',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
          ),
          const SizedBox(height: 12),
          if (items.isEmpty) const EmptyView(text: 'Нет периодов, ожидающих решения', icon: Icons.task_alt),
          for (final p in items)
            PeriodCard(
              period: p,
              onTap: () async {
                await pushPage(context, PeriodScreen(periodId: p.id));
                _load();
              },
            ),
        ],
      ),
    );
  }
}

class _RewardsTab extends StatefulWidget {
  const _RewardsTab({this.status});

  final RewardStatus? status;

  @override
  State<_RewardsTab> createState() => _RewardsTabState();
}

class _RewardsTabState extends State<_RewardsTab> with DataReloadMixin, AutomaticKeepAliveClientMixin {
  List<Reward>? _items;
  Object? _error;
  RewardType? _type;

  @override
  bool get wantKeepAlive => true;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    try {
      final list = await const RewardsRepository().rewards(status: widget.status?.name, type: _type?.value, limit: 500);
      if (!mounted) return;
      setState(() {
        _items = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _setType(RewardType? t) {
    setState(() {
      _type = t;
      _items = null;
    });
    _load();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final s = SessionScope.of(context);
    final items = _items;
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            children: [
              _chip('Все', null),
              _chip('Недельные', RewardType.weeklyVoucher),
              _chip('Месячные', RewardType.monthlyVoucher),
            ],
          ),
        ),
        Expanded(
          child: items == null
              ? (_error != null
                  ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
                  : const LoadingView())
              : RefreshIndicator(
                  onRefresh: _load,
                  child: items.isEmpty
                      ? ListView(children: [
                          EmptyView(
                            text: widget.status == RewardStatus.approved ? 'Нет наград, ожидающих выдачи' : 'Наград пока нет',
                            icon: Icons.card_giftcard,
                          ),
                        ])
                      : ListView.builder(
                          padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                          itemCount: items.length,
                          itemBuilder: (context, i) => RewardTile(
                            reward: items[i],
                            canManage: s.isLeader,
                            onChanged: () {
                              s.notifyDataChanged();
                              _load();
                            },
                            onTap: () => pushPage(context, MemberCardScreen(memberId: items[i].memberId)),
                          ),
                        ),
                ),
        ),
      ],
    );
  }

  Widget _chip(String label, RewardType? type) => Padding(
        padding: const EdgeInsets.only(right: 8),
        child: ChoiceChip(label: Text(label), selected: _type == type, onSelected: (_) => _setType(type)),
      );
}
