import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/nav.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../../members/ui/member_card_screen.dart';
import '../data/reward_models.dart';
import '../data/rewards_repository.dart';
import 'reward_widgets.dart';

/// Итоги периода: предварительный победитель, ничья, решение лидера, полная таблица.
class PeriodScreen extends StatefulWidget {
  const PeriodScreen({super.key, required this.periodId});

  final String periodId;

  @override
  State<PeriodScreen> createState() => _PeriodScreenState();
}

class _PeriodScreenState extends State<PeriodScreen> with DataReloadMixin {
  PeriodResult? _period;
  Object? _error;
  String? _selected;
  bool _busy = false;

  static const _repo = RewardsRepository();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    try {
      final p = await _repo.period(widget.periodId);
      if (!mounted) return;
      setState(() {
        _period = p;
        _error = null;
        if (p.candidates.length == 1) _selected ??= p.candidates.first.memberId;
        if (_selected != null && !p.candidates.any((c) => c.memberId == _selected)) _selected = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(Future<PeriodResult> Function() action, String success) async {
    setState(() => _busy = true);
    try {
      final p = await action();
      AppMessages.success(success);
      if (!mounted) return;
      setState(() => _period = p);
      SessionScope.read(context).notifyDataChanged();
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _finalizeWinner(PeriodResult p) async {
    final winner = p.candidates.where((c) => c.memberId == _selected).firstOrNull;
    if (winner == null) return;
    final reward = p.type == PeriodType.week ? 'недельный ваучер' : 'месячный ваучер';
    final note = await textInputDialog(
      context,
      title: 'Утвердить победителя?',
      label: 'Комментарий (необязательно)',
      message: '${winner.nickname} — ${formatPoints(winner.points)}. '
          'Будет зарегистрирован $reward.${p.isTie ? ' Это решение при ничьей.' : ''}',
      confirmText: 'Утвердить',
    );
    if (note == null) return;
    await _run(
      () => _repo.finalize(p.id, winnerMemberId: winner.memberId, note: note.isEmpty ? null : note),
      'Победитель утверждён: ${winner.nickname}',
    );
  }

  Future<void> _finalizeNoAward(PeriodResult p) async {
    final note = await textInputDialog(
      context,
      title: 'Закрыть без награды?',
      label: 'Причина',
      required: true,
      confirmText: 'Закрыть период',
    );
    if (note == null) return;
    await _run(() => _repo.finalize(p.id, note: note), 'Период закрыт без награды');
  }

  Future<void> _cancelReward(Reward r) async {
    final reason = await textInputDialog(
      context,
      title: 'Отменить награду?',
      label: 'Причина',
      required: true,
      message: 'Период снова будет ждать решения лидера.',
      confirmText: 'Отменить награду',
    );
    if (reason == null) return;
    setState(() => _busy = true);
    try {
      await _repo.cancel(r.id, reason);
      AppMessages.success('Награда отменена');
      if (mounted) SessionScope.read(context).notifyDataChanged();
      await _load();
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final p = _period;
    if (p == null) {
      return Scaffold(
        appBar: naAppBar('Итоги периода'),
        body: _error != null
            ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
            : const LoadingView(),
      );
    }
    final canDecide = s.isLeader && p.awaitingDecision;
    return Scaffold(
      appBar: naAppBar(p.type == PeriodType.week ? 'Итоги недели' : 'Итоги месяца', actions: [
        if (canDecide)
          IconButton(
            tooltip: 'Пересчитать',
            onPressed: _busy ? null : () => _run(() => _repo.refreshPeriod(p.id), 'Итоги пересчитаны'),
            icon: const Icon(Icons.refresh),
          ),
      ]),
      body: RefreshIndicator(
        onRefresh: _load,
        child: ListView(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
          children: [
            NaCard(
              gradient: AppColors.heroGradient,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.start,
                children: [
                  Text(p.title, style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 6),
                  Pill(p.statusText, color: p.awaitingDecision ? AppColors.purpleSoft : AppColors.success),
                  const SizedBox(height: 10),
                  Text('Лучший результат: ${formatPoints(p.topPoints)}',
                      style: const TextStyle(fontWeight: FontWeight.w700)),
                  if (p.finalizedAt != null)
                    Text('Утверждено: ${formatDateTime(p.finalizedAt)}',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  if (p.note != null) ...[
                    const SizedBox(height: 6),
                    Text('«${p.note}»', style: const TextStyle(color: AppColors.silver)),
                  ],
                ],
              ),
            ),
            if (p.awaitingDecision && p.candidates.isNotEmpty) ...[
              SectionTitle(p.isTie ? 'Ничья — выберите победителя' : 'Предварительный победитель'),
              for (final c in p.candidates)
                NaCard(
                  margin: const EdgeInsets.only(bottom: 8),
                  onTap: canDecide ? () => setState(() => _selected = c.memberId) : null,
                  borderColor: _selected == c.memberId ? AppColors.purple : null,
                  child: Row(
                    children: [
                      Icon(
                        canDecide
                            ? (_selected == c.memberId ? Icons.radio_button_checked : Icons.radio_button_off)
                            : Icons.emoji_events,
                        color: _selected == c.memberId || !canDecide ? AppColors.gold : AppColors.silverDim,
                      ),
                      const SizedBox(width: 12),
                      Expanded(
                        child: Text(c.nickname, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                      ),
                      PointsText(c.points, size: 18),
                    ],
                  ),
                ),
              if (canDecide) ...[
                const SizedBox(height: 8),
                FilledButton.icon(
                  onPressed: _busy || _selected == null ? null : () => _finalizeWinner(p),
                  icon: const Icon(Icons.verified),
                  label: const Text('Утвердить победителя'),
                ),
                const SizedBox(height: 8),
                OutlinedButton(
                  onPressed: _busy ? null : () => _finalizeNoAward(p),
                  child: const Text('Без награды'),
                ),
              ] else
                const Padding(
                  padding: EdgeInsets.only(top: 6),
                  child: Text('Победителя утверждает лидер.', style: TextStyle(color: AppColors.textSecondary)),
                ),
            ],
            if (p.awaitingDecision && p.candidates.isEmpty && canDecide) ...[
              const SizedBox(height: 12),
              OutlinedButton(onPressed: _busy ? null : () => _finalizeNoAward(p), child: const Text('Закрыть без награды')),
            ],
            if (p.reward != null) ...[
              const SectionTitle('Награда'),
              RewardTile(
                reward: p.reward!,
                canManage: s.isLeader,
                onChanged: () {
                  s.notifyDataChanged();
                  _load();
                },
              ),
              if (s.isLeader && p.reward!.status != RewardStatus.cancelled)
                TextButton.icon(
                  onPressed: _busy ? null : () => _cancelReward(p.reward!),
                  style: TextButton.styleFrom(foregroundColor: AppColors.danger),
                  icon: const Icon(Icons.undo),
                  label: const Text('Отменить награду (исправление ошибки)'),
                ),
            ],
            SectionTitle('Таблица периода (${p.entries.length})'),
            if (p.entries.isEmpty)
              const NaCard(child: EmptyView(text: 'Нет данных', icon: Icons.table_rows))
            else
              NaCard(
                padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 8),
                child: Column(
                  children: [
                    for (final e in p.entries)
                      ListTile(
                        dense: true,
                        onTap: () => pushPage(context, MemberCardScreen(memberId: e.memberId)),
                        leading: PlaceBadge(e.place, size: 30),
                        title: Text(e.nickname, style: const TextStyle(fontWeight: FontWeight.w700)),
                        subtitle: Text(
                          'ID ${e.gameId}${e.memberStatus != MemberStatus.active ? ' · ${e.memberStatus.label}' : ''}',
                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                        ),
                        trailing: PointsText(e.points, size: 15),
                      ),
                  ],
                ),
              ),
          ],
        ),
      ),
    );
  }
}
