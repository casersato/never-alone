import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/nav.dart';
import '../../../core/widgets/common.dart';
import '../../members/ui/member_card_screen.dart';
import '../../rewards/ui/archive_screen.dart';
import '../data/ranking_models.dart';
import '../data/rankings_repository.dart';
import 'ranking_widgets.dart';

/// Три рейтинга: недельный (пн–вс), месячный (календарный) и общий.
class RankingsScreen extends StatefulWidget {
  const RankingsScreen({super.key, this.periodListenable, this.initialPeriod = RankingPeriod.week});

  final ValueNotifier<RankingPeriod>? periodListenable;
  final RankingPeriod initialPeriod;

  @override
  State<RankingsScreen> createState() => _RankingsScreenState();
}

class _RankingsScreenState extends State<RankingsScreen> with DataReloadMixin {
  late RankingPeriod _period = widget.periodListenable?.value ?? widget.initialPeriod;
  DateTime? _ref;
  bool _top10 = true;
  String _query = '';
  Ranking? _data;
  Object? _error;
  bool _loading = false;
  int _requestId = 0;
  final _search = TextEditingController();

  static const _repo = RankingsRepository();

  @override
  void initState() {
    super.initState();
    widget.periodListenable?.addListener(_onExternalPeriod);
    _load();
  }

  @override
  void dispose() {
    widget.periodListenable?.removeListener(_onExternalPeriod);
    _search.dispose();
    super.dispose();
  }

  @override
  void onDataChanged() => _load();

  void _onExternalPeriod() {
    final p = widget.periodListenable!.value;
    if (p == _period && _ref == null) return;
    setState(() {
      _period = p;
      _ref = null;
    });
    _load();
  }

  Future<void> _load() async {
    final id = ++_requestId;
    if (_data != null) setState(() => _loading = true);
    try {
      final data = await _repo.get(_period, refDate: _period == RankingPeriod.all ? null : _ref);
      if (!mounted || id != _requestId) return;
      setState(() {
        _data = data;
        _error = null;
      });
    } catch (e) {
      if (!mounted || id != _requestId) return;
      setState(() => _error = e);
    } finally {
      if (mounted && id == _requestId) setState(() => _loading = false);
    }
  }

  void _select(RankingPeriod p) {
    setState(() {
      _period = p;
      _ref = null;
      _data = null;
      _error = null;
    });
    _load();
  }

  void _shift(int direction) {
    final base = _data?.periodStart ?? _ref ?? DateTime.now();
    final next = _period == RankingPeriod.week ? base.add(Duration(days: 7 * direction)) : addMonths(base, direction);
    setState(() => _ref = next);
    _load();
  }

  String _periodTitle() {
    final start = _data?.periodStart;
    if (start == null) return '…';
    return _period == RankingPeriod.week ? weekTitle(start) : monthTitle(start);
  }

  void _open(RankingRow r) => pushPage(context, MemberCardScreen(memberId: r.memberId));

  @override
  Widget build(BuildContext context) {
    final data = _data;
    return Scaffold(
      appBar: naAppBar('Рейтинги', actions: [
        IconButton(
          tooltip: 'Архив итогов',
          icon: const Icon(Icons.inventory_2_outlined),
          onPressed: () => pushPage(
            context,
            ArchiveScreen(initialType: _period == RankingPeriod.month ? PeriodType.month : PeriodType.week),
          ),
        ),
      ]),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<RankingPeriod>(
                segments: [for (final p in RankingPeriod.values) ButtonSegment(value: p, label: Text(p.label))],
                selected: {_period},
                showSelectedIcon: false,
                onSelectionChanged: (s) => _select(s.first),
              ),
            ),
          ),
          if (_period != RankingPeriod.all)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: 8),
              child: Row(
                children: [
                  IconButton(onPressed: data == null ? null : () => _shift(-1), icon: const Icon(Icons.chevron_left)),
                  Expanded(
                    child: Column(
                      children: [
                        Text(_periodTitle(), style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                        Text(
                          (data?.isCurrent ?? true) ? 'текущий период' : 'прошедший период',
                          style: TextStyle(
                            fontSize: 12,
                            color: (data?.isCurrent ?? true) ? AppColors.success : AppColors.textSecondary,
                          ),
                        ),
                      ],
                    ),
                  ),
                  IconButton(
                    onPressed: data == null || data.isCurrent ? null : () => _shift(1),
                    icon: const Icon(Icons.chevron_right),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: Row(
              children: [
                ChoiceChip(
                  label: const Text('ТОП-10'),
                  selected: _top10,
                  onSelected: (_) => setState(() => _top10 = true),
                ),
                const SizedBox(width: 8),
                ChoiceChip(
                  label: Text('Все${data == null ? '' : ' (${data.rows.length})'}'),
                  selected: !_top10,
                  onSelected: (_) => setState(() => _top10 = false),
                ),
                const Spacer(),
                if (_loading) const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2)),
              ],
            ),
          ),
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
            child: TextField(
              controller: _search,
              onChanged: (v) => setState(() => _query = v),
              decoration: naInput(
                'Поиск по нику или ID',
                icon: Icons.search,
                suffix: _query.isEmpty
                    ? null
                    : IconButton(
                        icon: const Icon(Icons.close, color: AppColors.silverDim),
                        onPressed: () {
                          _search.clear();
                          setState(() => _query = '');
                        },
                      ),
              ),
            ),
          ),
          Expanded(child: _list(data)),
        ],
      ),
    );
  }

  Widget _list(Ranking? data) {
    if (data == null) {
      final child = _error != null
          ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
          : const LoadingView();
      return RefreshIndicator(
        onRefresh: _load,
        child: ListView(children: [SizedBox(height: 320, child: child)]),
      );
    }
    final searching = _query.trim().isNotEmpty;
    final rows = searching
        ? data.rows.where((r) => r.matches(_query)).toList()
        : (_top10 ? data.top10 : data.rows);
    final showPodium = !searching && _top10 && rows.length >= 3;
    final listRows = showPodium ? rows.sublist(3) : rows;

    return RefreshIndicator(
      onRefresh: _load,
      child: ListView(
        padding: const EdgeInsets.fromLTRB(16, 0, 16, 24),
        children: [
          if (rows.isEmpty)
            EmptyView(
              text: searching
                  ? 'Никого не нашли'
                  : (_top10 ? 'Пока нет одобренных очков за этот период' : 'В гильдии пока нет участников'),
              icon: searching ? Icons.search_off : Icons.leaderboard_outlined,
            ),
          if (showPodium) Podium(rows: rows.take(3).toList(), onTap: _open),
          for (final r in listRows) RankingTile(row: r, onTap: () => _open(r), showActivity: data.showsActivity),
          if (data.showsActivity) ...[
            const SizedBox(height: 8),
            NaCard(
              child: Row(
                children: [
                  const Icon(Icons.speed, color: AppColors.silver),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      'Минимум активности: ${formatPoints(data.minActivityPoints)} '
                      'за ${data.activityPeriod == PeriodType.week ? 'неделю' : 'месяц'}. '
                      'Ниже минимума: ${data.belowMinCount}.',
                      style: const TextStyle(color: AppColors.textSecondary),
                    ),
                  ),
                ],
              ),
            ),
          ],
          if (data.rows.any((r) => r.isTie && r.place == 1))
            Padding(
              padding: const EdgeInsets.only(top: 10),
              child: NaCard(
                borderColor: AppColors.warning.fade(0.5),
                child: const Row(
                  children: [
                    Icon(Icons.balance, color: AppColors.warning),
                    SizedBox(width: 12),
                    Expanded(
                      child: Text('Ничья за первое место. Победителя утверждает лидер после окончания периода.',
                          style: TextStyle(color: AppColors.textSecondary)),
                    ),
                  ],
                ),
              ),
            ),
        ],
      ),
    );
  }
}
