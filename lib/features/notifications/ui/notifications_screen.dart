import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/messages.dart';
import '../data/notifications_repository.dart';

class NotificationsScreen extends StatefulWidget {
  const NotificationsScreen({super.key});

  @override
  State<NotificationsScreen> createState() => _NotificationsScreenState();
}

class _NotificationsScreenState extends State<NotificationsScreen> with DataReloadMixin {
  List<AppNotification>? _items;
  Object? _error;

  static const _repo = NotificationsRepository();

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    try {
      final list = await _repo.list();
      if (!mounted) return;
      setState(() {
        _items = list;
        _error = null;
      });
      SessionScope.read(context).counters.setUnread(list.where((n) => !n.isRead).length);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _markAll() async {
    try {
      await _repo.markRead();
      if (!mounted) return;
      SessionScope.read(context).counters.setUnread(0);
      await _load();
    } catch (e) {
      AppMessages.error(e);
    }
  }

  Future<void> _markOne(AppNotification n) async {
    if (n.isRead) return;
    try {
      await _repo.markRead([n.id]);
      await _load();
    } catch (_) {}
  }

  IconData _icon(String type) {
    if (type.startsWith('request_approved')) return Icons.check_circle;
    if (type.startsWith('request_rejected')) return Icons.cancel;
    if (type.startsWith('request')) return Icons.fact_check;
    if (type.startsWith('reward')) return Icons.card_giftcard;
    if (type.contains('closed') || type.contains('winner')) return Icons.emoji_events;
    if (type.startsWith('access')) return Icons.key;
    if (type.startsWith('role')) return Icons.military_tech;
    return Icons.notifications;
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    final unread = items?.where((n) => !n.isRead).length ?? 0;
    return Scaffold(
      appBar: naAppBar('Уведомления', actions: [
        if (unread > 0) TextButton(onPressed: _markAll, child: const Text('Прочитать все')),
      ]),
      body: items == null
          ? (_error != null
              ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
              : const LoadingView())
          : RefreshIndicator(
              onRefresh: _load,
              child: items.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 60),
                      EmptyView(text: 'Уведомлений пока нет', icon: Icons.notifications_none),
                    ])
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final n = items[i];
                        return NaCard(
                          margin: const EdgeInsets.only(bottom: 8),
                          onTap: () => _markOne(n),
                          borderColor: n.isRead ? null : AppColors.purple.fade(0.6),
                          child: Row(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Icon(_icon(n.type), color: n.isRead ? AppColors.silverDim : AppColors.purpleSoft),
                              const SizedBox(width: 12),
                              Expanded(
                                child: Column(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(n.title,
                                        style: TextStyle(
                                            fontWeight: n.isRead ? FontWeight.w600 : FontWeight.w800, fontSize: 15)),
                                    const SizedBox(height: 3),
                                    Text(n.body, style: const TextStyle(color: AppColors.textSecondary)),
                                    const SizedBox(height: 4),
                                    Text(formatAgo(n.createdAt),
                                        style: const TextStyle(color: AppColors.silverDim, fontSize: 11)),
                                  ],
                                ),
                              ),
                              if (!n.isRead)
                                Container(
                                  width: 8,
                                  height: 8,
                                  margin: const EdgeInsets.only(top: 6),
                                  decoration: const BoxDecoration(color: AppColors.purple, shape: BoxShape.circle),
                                ),
                            ],
                          ),
                        );
                      },
                    ),
            ),
    );
  }
}
