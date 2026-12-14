import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/json_utils.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/widgets/messages.dart';
import '../data/member_models.dart';
import '../data/members_repository.dart';

/// Лидер: новые регистрации. Подтвердить (привязать к участнику / создать) или отклонить.
class AccessRequestsScreen extends StatefulWidget {
  const AccessRequestsScreen({super.key});

  @override
  State<AccessRequestsScreen> createState() => _AccessRequestsScreenState();
}

class _AccessRequestsScreenState extends State<AccessRequestsScreen> with DataReloadMixin {
  List<AccessRequest>? _items;
  Object? _error;
  final Set<String> _busy = {};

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
      final list = await _repo.accessRequests();
      if (!mounted) return;
      setState(() {
        _items = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _run(String profileId, Future<void> Function() action, String success) async {
    setState(() => _busy.add(profileId));
    try {
      await action();
      AppMessages.success(success);
      if (mounted) SessionScope.read(context).notifyDataChanged();
      await _load();
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy.remove(profileId));
    }
  }

  Future<void> _approve(AccessRequest r) async {
    final suggested = r.suggestedMember;
    final choice = await pickOption<String>(context, title: 'Подтвердить: ${r.nickname}', options: [
      if (r.canLinkSuggested)
        PickOption('suggested', 'Привязать к участнику «${asString(suggested!['nickname'])}»',
            subtitle: 'Совпадает игровой ID — должность сохранится', icon: Icons.link),
      const PickOption('new', 'Добавить как нового участника', icon: Icons.person_add),
      const PickOption('other', 'Привязать к другому участнику…', icon: Icons.manage_search),
    ]);
    if (choice == null || !mounted) return;
    switch (choice) {
      case 'suggested':
        await _run(r.profileId, () => _repo.approveAccess(profileId: r.profileId, memberId: asString(suggested!['id'])),
            '${r.nickname} подтверждён');
      case 'new':
        final role = await pickOption<GuildRole>(context, title: 'Должность', selected: GuildRole.member, options: [
          for (final opt in const [GuildRole.member, GuildRole.officer, GuildRole.deputy]) PickOption(opt, opt.label),
        ]);
        if (role == null) return;
        await _run(r.profileId, () => _repo.approveAccess(profileId: r.profileId, role: role),
            '${r.nickname} добавлен: ${role.label.toLowerCase()}');
      case 'other':
        final m = await pickMember(
          context,
          title: 'К кому привязать аккаунт?',
          filter: (MemberSummary m) => !m.hasAccount && !m.isExcluded,
          disabledHint: 'уже есть аккаунт',
        );
        if (m == null) return;
        await _run(r.profileId, () => _repo.approveAccess(profileId: r.profileId, memberId: m.id),
            'Аккаунт привязан к ${m.nickname}');
    }
  }

  Future<void> _reject(AccessRequest r) async {
    final reason = await textInputDialog(context,
        title: 'Отклонить ${r.nickname}?', label: 'Причина (необязательно)', confirmText: 'Отклонить');
    if (reason == null) return;
    await _run(r.profileId, () => _repo.rejectAccess(r.profileId, reason: reason.isEmpty ? null : reason),
        'Заявка отклонена');
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: naAppBar('Заявки на доступ'),
      body: items == null
          ? (_error != null
              ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
              : const LoadingView())
          : RefreshIndicator(
              onRefresh: _load,
              child: items.isEmpty
                  ? ListView(children: const [
                      SizedBox(height: 60),
                      EmptyView(text: 'Новых заявок нет', icon: Icons.how_to_reg),
                    ])
                  : ListView.builder(
                      padding: const EdgeInsets.all(16),
                      itemCount: items.length,
                      itemBuilder: (context, i) {
                        final r = items[i];
                        final busy = _busy.contains(r.profileId);
                        final sm = r.suggestedMember;
                        return NaCard(
                          margin: const EdgeInsets.only(bottom: 10),
                          child: Column(
                            crossAxisAlignment: CrossAxisAlignment.start,
                            children: [
                              Text(r.nickname, style: const TextStyle(fontSize: 17, fontWeight: FontWeight.w800)),
                              const SizedBox(height: 4),
                              Text('ID ${r.gameId} · ${r.email}',
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 13)),
                              Text('Зарегистрирован ${formatAgo(r.createdAt)}',
                                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                              if (sm != null) ...[
                                const SizedBox(height: 8),
                                Pill(
                                  asBool(sm['has_account'])
                                      ? 'ID уже занят аккаунтом: ${asString(sm['nickname'])}'
                                      : 'Найден участник: ${asString(sm['nickname'])}',
                                  color: asBool(sm['has_account']) ? AppColors.warning : AppColors.success,
                                  icon: Icons.person_search,
                                ),
                              ],
                              const SizedBox(height: 10),
                              Row(
                                children: [
                                  Expanded(
                                    child: OutlinedButton(
                                      onPressed: busy ? null : () => _reject(r),
                                      style: OutlinedButton.styleFrom(foregroundColor: AppColors.danger),
                                      child: const Text('Отклонить'),
                                    ),
                                  ),
                                  const SizedBox(width: 10),
                                  Expanded(
                                    child: FilledButton(
                                      onPressed: busy ? null : () => _approve(r),
                                      child: busy
                                          ? const SizedBox(
                                              width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                                          : const Text('Подтвердить'),
                                    ),
                                  ),
                                ],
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
