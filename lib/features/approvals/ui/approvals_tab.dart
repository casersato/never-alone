import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../../points/data/point_models.dart';
import '../../points/ui/request_dialogs.dart';
import '../../points/ui/request_tile.dart';
import '../data/approvals_repository.dart';

/// Лидер: заявки на одобрение. Одобрить / отклонить / исправить / массово.
class ApprovalsTab extends StatefulWidget {
  const ApprovalsTab({super.key});

  @override
  State<ApprovalsTab> createState() => _ApprovalsTabState();
}

class _ApprovalsTabState extends State<ApprovalsTab> with DataReloadMixin, AutomaticKeepAliveClientMixin {
  static const _repo = ApprovalsRepository();

  List<PointRequest>? _items;
  Object? _error;
  final Set<String> _selected = {};
  final Set<String> _busyIds = {};
  bool _bulkBusy = false;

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
      final list = await _repo.pending();
      if (!mounted) return;
      setState(() {
        _items = list;
        _error = null;
        _selected.removeWhere((id) => !list.any((r) => r.id == id));
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  void _changed() {
    SessionScope.read(context).notifyDataChanged();
    _load();
  }

  Future<void> _approve(PointRequest r) async {
    setState(() => _busyIds.add(r.id));
    final ok = await runWithPeriodConfirm(context, (force) => _repo.approve(r.id, force: force), confirmText: 'Одобрить');
    if (!mounted) return;
    setState(() => _busyIds.remove(r.id));
    if (ok) {
      AppMessages.success('Одобрено: ${r.memberNickname} +${formatNumber(r.points)}');
      _changed();
    }
  }

  Future<void> _reject(PointRequest r) async {
    final reason = await textInputDialog(
      context,
      title: 'Отклонить заявку',
      label: 'Причина (необязательно)',
      message: '${r.memberNickname}: +${formatNumber(r.points)} за ${formatDate(r.earnedOn)}',
      confirmText: 'Отклонить',
    );
    if (reason == null || !mounted) return;
    setState(() => _busyIds.add(r.id));
    try {
      await _repo.reject(r.id, reason: reason.isEmpty ? null : reason);
      AppMessages.success('Заявка отклонена');
      _changed();
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busyIds.remove(r.id));
    }
  }

  Future<void> _edit(PointRequest r) async {
    final today = SessionScope.read(context).context?.today ?? dateOnly(DateTime.now());
    final done = await showEditRequestDialog(context, r, today);
    if (done && mounted) _changed();
  }

  Future<void> _approveSelected() async {
    final ids = _selected.toList();
    if (ids.isEmpty) return;
    final total = (_items ?? const <PointRequest>[])
        .where((r) => _selected.contains(r.id))
        .fold<int>(0, (sum, r) => sum + r.points);
    final ok = await confirmDialog(context,
        title: 'Одобрить ${ids.length} заявок?',
        message: 'Всего ${formatPoints(total)}. Заявки за уже подведённые периоды будут пропущены.',
        confirmText: 'Одобрить');
    if (!ok) return;
    setState(() => _bulkBusy = true);
    try {
      final (approved, skipped) = await _repo.approveMany(ids);
      if (skipped.isEmpty) {
        AppMessages.success('Одобрено заявок: $approved');
      } else {
        AppMessages.info('Одобрено: $approved, пропущено: ${skipped.length}. ${skipped.first}');
      }
      setState(() => _selected.clear());
      _changed();
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _bulkBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    if (items == null) {
      return _error != null
          ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
          : const LoadingView();
    }
    final allSelected = items.isNotEmpty && _selected.length == items.length;
    return Column(
      children: [
        if (items.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 10, 16, 4),
            child: Row(
              children: [
                Text('На одобрении: ${items.length}', style: const TextStyle(fontWeight: FontWeight.w800)),
                const Spacer(),
                TextButton.icon(
                  onPressed: () => setState(() {
                    if (allSelected) {
                      _selected.clear();
                    } else {
                      _selected
                        ..clear()
                        ..addAll(items.map((r) => r.id));
                    }
                  }),
                  icon: Icon(allSelected ? Icons.deselect : Icons.select_all, size: 18),
                  label: Text(allSelected ? 'Снять выбор' : 'Выбрать все'),
                ),
              ],
            ),
          ),
        Expanded(
          child: RefreshIndicator(
            onRefresh: _load,
            child: items.isEmpty
                ? ListView(children: const [
                    SizedBox(height: 60),
                    EmptyView(text: 'Все заявки обработаны 👍', icon: Icons.task_alt),
                  ])
                : ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 100),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final r = items[i];
                      final busy = _busyIds.contains(r.id) || _bulkBusy;
                      return RequestTile(
                        request: r,
                        showStatus: false,
                        leading: Checkbox(
                          value: _selected.contains(r.id),
                          onChanged: busy
                              ? null
                              : (v) => setState(() => v == true ? _selected.add(r.id) : _selected.remove(r.id)),
                        ),
                        actions: [
                          OutlinedButton(
                            onPressed: busy ? null : () => _reject(r),
                            style: OutlinedButton.styleFrom(
                              foregroundColor: AppColors.danger,
                              side: BorderSide(color: AppColors.danger.fade(0.5)),
                              minimumSize: const Size(0, 40),
                            ),
                            child: const Text('Отклонить'),
                          ),
                          OutlinedButton(
                            onPressed: busy ? null : () => _edit(r),
                            style: OutlinedButton.styleFrom(minimumSize: const Size(0, 40)),
                            child: const Text('Изменить'),
                          ),
                          FilledButton.icon(
                            onPressed: busy ? null : () => _approve(r),
                            style: FilledButton.styleFrom(
                              backgroundColor: AppColors.success,
                              foregroundColor: Colors.black,
                              minimumSize: const Size(0, 40),
                            ),
                            icon: busy
                                ? const SizedBox(width: 16, height: 16, child: CircularProgressIndicator(strokeWidth: 2))
                                : const Icon(Icons.check, size: 18),
                            label: const Text('Одобрить'),
                          ),
                        ],
                      );
                    },
                  ),
          ),
        ),
        if (_selected.isNotEmpty)
          SafeArea(
            top: false,
            child: Padding(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
              child: SizedBox(
                width: double.infinity,
                child: FilledButton.icon(
                  onPressed: _bulkBusy ? null : _approveSelected,
                  style: FilledButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.black),
                  icon: _bulkBusy
                      ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                      : const Icon(Icons.done_all),
                  label: Text('Одобрить выбранные (${_selected.length})'),
                ),
              ),
            ),
          ),
      ],
    );
  }
}
