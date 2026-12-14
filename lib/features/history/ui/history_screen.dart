import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/messages.dart';
import '../../points/ui/requests_list.dart';
import '../data/history_repository.dart';

/// Журнал действий (аудит) и полная история начислений. Лидер и заместитель.
/// Записи журнала нельзя изменить или удалить — это гарантирует сервер.
class HistoryScreen extends StatelessWidget {
  const HistoryScreen({super.key});

  @override
  Widget build(BuildContext context) {
    return DefaultTabController(
      length: 2,
      child: Scaffold(
        appBar: naAppBar(
          'История',
          bottom: const TabBar(
            indicatorColor: AppColors.purple,
            labelColor: AppColors.ice,
            unselectedLabelColor: AppColors.textSecondary,
            dividerColor: AppColors.border,
            tabs: [Tab(text: 'Журнал действий'), Tab(text: 'Начисления')],
          ),
        ),
        body: const TabBarView(children: [_AuditTab(), RequestsList(onlyMine: false)]),
      ),
    );
  }
}

class _AuditTab extends StatefulWidget {
  const _AuditTab();

  @override
  State<_AuditTab> createState() => _AuditTabState();
}

class _AuditTabState extends State<_AuditTab> with DataReloadMixin, AutomaticKeepAliveClientMixin {
  static const _filters = <(String?, String)>[
    (null, 'Все'),
    ('points', 'Начисления'),
    ('member', 'Участники'),
    ('access', 'Доступ'),
    ('role', 'Должности'),
    ('period', 'Итоги'),
    ('reward', 'Награды'),
    ('settings', 'Настройки'),
  ];
  static const _pageSize = 60;
  static const _repo = HistoryRepository();

  String? _filter;
  List<AuditEntry>? _items;
  Object? _error;
  bool _hasMore = false;
  bool _loadingMore = false;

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
    final filter = _filter;
    try {
      final list = await _repo.auditLog(actionPrefix: filter, limit: _pageSize);
      if (!mounted || filter != _filter) return;
      setState(() {
        _items = list;
        _hasMore = list.length == _pageSize;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _more() async {
    final items = _items;
    if (items == null || items.isEmpty || _loadingMore) return;
    setState(() => _loadingMore = true);
    try {
      final more = await _repo.auditLog(actionPrefix: _filter, limit: _pageSize, beforeId: items.last.id);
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

  @override
  Widget build(BuildContext context) {
    super.build(context);
    final items = _items;
    return Column(
      children: [
        SizedBox(
          height: 52,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.fromLTRB(16, 8, 16, 4),
            children: [
              for (final f in _filters)
                Padding(
                  padding: const EdgeInsets.only(right: 8),
                  child: ChoiceChip(
                    label: Text(f.$2),
                    selected: _filter == f.$1,
                    onSelected: (_) {
                      setState(() {
                        _filter = f.$1;
                        _items = null;
                      });
                      _load();
                    },
                  ),
                ),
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
                  child: ListView.builder(
                    padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                    itemCount: items.length + 1,
                    itemBuilder: (context, i) {
                      if (i == items.length) {
                        if (items.isEmpty) return const EmptyView(text: 'Записей нет', icon: Icons.history);
                        if (!_hasMore) {
                          return const Padding(
                            padding: EdgeInsets.all(16),
                            child: Text('Записи журнала защищены от изменения и удаления',
                                textAlign: TextAlign.center,
                                style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                          );
                        }
                        return Center(
                          child: TextButton(
                            onPressed: _loadingMore ? null : _more,
                            child: Text(_loadingMore ? 'Загрузка…' : 'Загрузить ещё'),
                          ),
                        );
                      }
                      final e = items[i];
                      return NaCard(
                        margin: const EdgeInsets.only(bottom: 8),
                        padding: const EdgeInsets.fromLTRB(12, 10, 12, 10),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            CircleAvatar(
                              radius: 18,
                              backgroundColor: e.color.fade(0.15),
                              child: Icon(e.icon, size: 18, color: e.color),
                            ),
                            const SizedBox(width: 12),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Row(
                                    children: [
                                      Expanded(
                                        child: Text(e.actionLabel,
                                            style: TextStyle(color: e.color, fontWeight: FontWeight.w700, fontSize: 12)),
                                      ),
                                      Text(formatDateTime(e.createdAt),
                                          style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
                                    ],
                                  ),
                                  const SizedBox(height: 3),
                                  Text(e.summary),
                                  const SizedBox(height: 3),
                                  Text('Кто: ${e.actorName}',
                                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                                ],
                              ),
                            ),
                          ],
                        ),
                      );
                    },
                  ),
                ),
        ),
      ],
    );
  }
}
