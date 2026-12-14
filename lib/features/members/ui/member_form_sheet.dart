import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/models/enums.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/messages.dart';
import '../data/members_repository.dart';

/// Добавление (без [memberId]) или исправление данных участника. Только лидер.
Future<bool> showMemberFormSheet(
  BuildContext context, {
  String? memberId,
  String? nickname,
  String? gameId,
  DateTime? joinedOn,
}) async {
  final result = await showModalBottomSheet<bool>(
    context: context,
    isScrollControlled: true,
    useSafeArea: true,
    builder: (ctx) => Padding(
      padding: EdgeInsets.only(bottom: MediaQuery.of(ctx).viewInsets.bottom),
      child: _MemberForm(memberId: memberId, nickname: nickname, gameId: gameId, joinedOn: joinedOn),
    ),
  );
  return result ?? false;
}

class _MemberForm extends StatefulWidget {
  const _MemberForm({this.memberId, this.nickname, this.gameId, this.joinedOn});

  final String? memberId;
  final String? nickname;
  final String? gameId;
  final DateTime? joinedOn;

  @override
  State<_MemberForm> createState() => _MemberFormState();
}

class _MemberFormState extends State<_MemberForm> {
  final _formKey = GlobalKey<FormState>();
  late final _nickname = TextEditingController(text: widget.nickname ?? '');
  late final _gameId = TextEditingController(text: widget.gameId ?? '');
  late DateTime? _joinedOn = widget.joinedOn;
  GuildRole _role = GuildRole.member;
  bool _busy = false;

  bool get _isEdit => widget.memberId != null;

  @override
  void dispose() {
    _nickname.dispose();
    _gameId.dispose();
    super.dispose();
  }

  Future<void> _pickDate() async {
    final today = SessionScope.read(context).context?.today ?? dateOnly(DateTime.now());
    final picked = await showDatePicker(
      context: context,
      initialDate: _joinedOn ?? today,
      firstDate: DateTime(2017, 1, 1),
      lastDate: today,
      helpText: 'Дата вступления',
    );
    if (picked != null) setState(() => _joinedOn = dateOnly(picked));
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    const repo = MembersRepository();
    try {
      if (_isEdit) {
        await repo.update(
          memberId: widget.memberId!,
          nickname: _nickname.text.trim(),
          gameId: normalizeGameId(_gameId.text),
          joinedOn: _joinedOn,
        );
        AppMessages.success('Данные участника обновлены');
      } else {
        await repo.add(
          nickname: _nickname.text.trim(),
          gameId: normalizeGameId(_gameId.text),
          role: _role,
          joinedOn: _joinedOn,
        );
        AppMessages.success('Участник ${_nickname.text.trim()} добавлен');
      }
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      AppMessages.error(e);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(20, 0, 20, 20),
      child: Form(
        key: _formKey,
        child: Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Text(_isEdit ? 'Изменить данные' : 'Новый участник',
                style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w900)),
            const SizedBox(height: 16),
            TextFormField(
              controller: _nickname,
              maxLength: 40,
              decoration: naInput('Никнейм', icon: Icons.badge_outlined),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Укажите никнейм' : null,
            ),
            const SizedBox(height: 6),
            TextFormField(
              controller: _gameId,
              maxLength: 15,
              keyboardType: TextInputType.number,
              inputFormatters: [FilteringTextInputFormatter.digitsOnly],
              decoration: naInput('Игровой ID', icon: Icons.tag),
              validator: (v) => isValidGameId(normalizeGameId(v ?? '')) ? null : 'ID: 5–15 цифр',
            ),
            const SizedBox(height: 6),
            NaCard(
              onTap: _pickDate,
              padding: const EdgeInsets.symmetric(horizontal: 14, vertical: 12),
              child: Row(
                children: [
                  const Icon(Icons.event, color: AppColors.silverDim),
                  const SizedBox(width: 12),
                  Expanded(
                    child: Text(
                      _joinedOn == null ? 'Дата вступления: сегодня' : 'Дата вступления: ${formatDate(_joinedOn)}',
                    ),
                  ),
                  const Icon(Icons.edit_calendar, color: AppColors.purpleSoft, size: 20),
                ],
              ),
            ),
            if (!_isEdit) ...[
              const SizedBox(height: 16),
              const Text('Должность', style: TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 8),
              Wrap(
                spacing: 8,
                children: [
                  for (final r in const [GuildRole.member, GuildRole.officer, GuildRole.deputy])
                    ChoiceChip(
                      label: Text(r.label),
                      selected: _role == r,
                      onSelected: (_) => setState(() => _role = r),
                    ),
                ],
              ),
            ],
            const SizedBox(height: 20),
            FilledButton(
              onPressed: _busy ? null : _save,
              child: _busy
                  ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                  : Text(_isEdit ? 'Сохранить' : 'Добавить в гильдию'),
            ),
          ],
        ),
      ),
    );
  }
}
