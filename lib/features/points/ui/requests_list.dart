import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../data/point_models.dart';
import '../data/points_repository.dart';
import 'request_dialogs.dart';
import 'request_tile.dart';

/// История заявок: свои (офицер) или все (лидер, заместитель) с фильтром статуса.
class RequestsList extends StatefulWidget {
  const RequestsList({super.key, required this.onlyMine, this.memberId});

  final bool onlyMine;
  final String? memberId;

  @override
  State<RequestsList> createState() => _RequestsListState();
}

class _RequestsListState extends State<RequestsList> with DataReloadMixin, AutomaticKeepAliveClientMixin {
  static const _pageSize = 60;
  static const _repo = PointsRepository();

  RequestStatus? _status;
  List<PointRequest>? _items;
  Object? _error;
  bool _hasMore = false;
  bool _loadingMore = false;
  int _requestId = 0;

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
    final id = ++_requestId;
    try {
      final list = await _repo.list(
        status: _status?.name,
        memberId: widget.memberId,
        onlyMine: widget.onlyMine,
        limit: _pageSize,
      );
      if (!mounted || id != _requestId) return;
      setState(() {
        _items = list;
        _hasMore = list.length == _pageSize;
        _error = null;
      });
    } catch (e) {
      if (mounted && id == _requestId) setState(() => _error = e);
    }
  }

  Future<void> _loadMore() async {
    final items = _items;
    if (items == null || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final more = await _repo.list(
        status: _status?.name,
        memberId: widget.memberId,
        onlyMine: widget.onlyMine,
        limit: _pageSize,
        offset: items.length,
      );
      if (!mounted) return;
      setState(() {
        _items = [...items, ...more];
        _hasMore = more.length == _pageSize;
      });
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _loadingMore = false);
    }
  }

  void _setStatus(RequestStatus? s) {
    setState(() {
      _status = s;
      _items = null;
      _error = null;
    });
    _load();
  }

  Future<void> _cancel(PointRequest r) async {
    final ok = await confirmDialog(context,
        title: 'Отменить заявку?',
        message: '${r.memberNickname}: +${r.points}. Заявку нельзя будет вернуть.',
        confirmText: 'Отменить заявку',
        destructive: true);
    if (!ok) return;
    try {
      await _repo.cancel(r.id);
      AppMessages.success('Заявка отменена');
      if (mounted) SessionScope.read(context).notifyDataChanged();
    } catch (e) {
      AppMessages.error(e);
    }
  }

  Future<void> _correct(PointRequest r) async {
    final done = await showCorrectionDialog(context, r);
    if (done && mounted) SessionScope.read(context).notifyDataChanged();
  }

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final session = SessionScope.of(context);
    final uid = session.user?.id;
    final items = _items;

    Widget content;
    if (items == null) {
      content = _error != null
          ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
          : const LoadingView();
      content = ListView(children: [SizedBox(height: 360, child: content)]);
    } else {
      content = ListView.builder(
        padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
        itemCount: items.length + 1,
        itemBuilder: (context, i) {
          if (i == items.length) {
            if (items.isEmpty) return const EmptyView(text: 'Заявок нет', icon: Icons.receipt_long);
            if (!_hasMore) return const SizedBox(height: 8);
            return Center(
              child: TextButton(
                onPressed: _loadingMore ? null : _loadMore,
                child: Text(_loadingMore ? 'Загрузка…' : 'Загрузить ещё'),
              ),
            );
          }
          final r = items[i];
          final canCancel = r.isPending && (r.submittedBy == uid || session.isLeader) && session.isActive;
          final canCorrect = session.isLeader && r.status == RequestStatus.approved && !r.isCorrection;
          return RequestTile(
            request: r,
            actions: [
              if (canCancel)
                TextButton.icon(
                  onPressed: () => _cancel(r),
                  icon: const Icon(Icons.undo, size: 18),
                  label: const Text('Отменить'),
                ),
              if (canCorrect)
                TextButton.icon(
                  onPressed: () => _correct(r),
                  icon: const Icon(Icons.tune, size: 18),
                  label: const Text('Корректировать'),
                ),
            ],
          );
        },
      );
    }

    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            children: [
              _chip('Все', null),
              for (final s in RequestStatus.values) _chip(s.label, s),
            ],
          ),
        ),
        Expanded(child: RefreshIndicator(onRefresh: _load, child: content)),
      ],
    );
  }

  Widget _chip(String label, RequestStatus? status) {
    return Padding(
      padding: const EdgeInsets.only(right: 8),
      child: ChoiceChip(
        label: Text(label),
        selected: _status == status,
        onSelected: (_) => _setStatus(status),
        selectedColor: AppColors.navy,
      ),
    );
  }
}
