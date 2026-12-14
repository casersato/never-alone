import 'package:flutter/material.dart';

import '../../features/members/data/member_models.dart';
import '../../features/members/data/members_repository.dart';
import '../errors/app_exception.dart';
import '../models/enums.dart';
import '../theme/app_colors.dart';
import '../utils/formatters.dart';
import 'common.dart';

/// Выбор участника с поиском (по нику или игровому ID).
Future<MemberSummary?> pickMember(
  BuildContext context, {
  String title = 'Выберите игрока',
  bool Function(MemberSummary m)? filter,
  String? disabledHint,
}) {
  return showModalBottomSheet<MemberSummary>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (_) => _MemberPickerSheet(title: title, filter: filter, disabledHint: disabledHint),
  );
}

class _MemberPickerSheet extends StatefulWidget {
  const _MemberPickerSheet({required this.title, this.filter, this.disabledHint});

  final String title;
  final bool Function(MemberSummary m)? filter;
  final String? disabledHint;

  @override
  State<_MemberPickerSheet> createState() => _MemberPickerSheetState();
}

class _MemberPickerSheetState extends State<_MemberPickerSheet> {
  List<MemberSummary>? _members;
  Object? _error;
  String _query = '';

  @override
  void initState() {
    super.initState();
    _load();
  }

  Future<void> _load() async {
    try {
      final list = await const MembersRepository().overview();
      if (mounted) setState(() => _members = list);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return DraggableScrollableSheet(
      expand: false,
      initialChildSize: 0.88,
      minChildSize: 0.5,
      maxChildSize: 0.95,
      builder: (context, scroll) {
        final members = _members;
        final list = members?.where((m) => m.matches(_query)).toList() ?? const <MemberSummary>[];
        return Column(
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(20, 0, 20, 10),
              child: Text(widget.title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(16, 0, 16, 8),
              child: TextField(
                autofocus: false,
                onChanged: (v) => setState(() => _query = v),
                decoration: naInput('Ник или игровой ID', icon: Icons.search),
              ),
            ),
            Expanded(
              child: members == null
                  ? (_error != null
                      ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
                      : const LoadingView())
                  : list.isEmpty
                      ? const EmptyView(text: 'Никого не нашли', icon: Icons.search_off)
                      : ListView.builder(
                          controller: scroll,
                          itemCount: list.length,
                          itemBuilder: (context, i) {
                            final m = list[i];
                            final enabled = widget.filter?.call(m) ?? true;
                            return ListTile(
                              enabled: enabled,
                              onTap: enabled ? () => Navigator.of(context).pop(m) : null,
                              leading: CircleAvatar(
                                backgroundColor: AppColors.navy,
                                child: Icon(m.role.icon, color: m.role.color, size: 20),
                              ),
                              title: Text(m.nickname, style: const TextStyle(fontWeight: FontWeight.w700)),
                              subtitle: Text(
                                enabled
                                    ? 'ID ${m.gameId} · неделя ${formatNumber(m.weekPoints)}'
                                    : (m.status != MemberStatus.active
                                        ? m.status.label
                                        : (widget.disabledHint ?? 'недоступен')),
                                style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                              ),
                              trailing: m.role != GuildRole.member ? RoleBadge(m.role) : null,
                            );
                          },
                        ),
            ),
          ],
        );
      },
    );
  }
}
