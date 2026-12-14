import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/uuid.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/member_picker.dart';
import '../../../core/widgets/messages.dart';
import '../../members/data/member_models.dart';
import '../data/points_repository.dart';

class SubmitPointsScreen extends StatelessWidget {
  const SubmitPointsScreen({super.key, this.memberId, this.memberNickname});

  final String? memberId;
  final String? memberNickname;

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      appBar: naAppBar('Начисление очков'),
      body: SafeArea(
        child: SingleChildScrollView(
          padding: const EdgeInsets.all(16),
          child: SubmitPointsForm(memberId: memberId, memberNickname: memberNickname),
        ),
      ),
    );
  }
}

/// Форма заявки: игрок → очки → дата → комментарий → отправка лидеру.
class SubmitPointsForm extends StatefulWidget {
  const SubmitPointsForm({super.key, this.memberId, this.memberNickname});

  final String? memberId;
  final String? memberNickname;

  @override
  State<SubmitPointsForm> createState() => _SubmitPointsFormState();
}

class _SubmitPointsFormState extends State<SubmitPointsForm> {
  final _formKey = GlobalKey<FormState>();
  final _points = TextEditingController();
  final _comment = TextEditingController();
  String? _memberId;
  String? _memberNickname;
  DateTime? _date;
  bool _autoApprove = true;
  bool _busy = false;

  /// Ключ идемпотентности: живёт до успешной отправки, повтор не создаст дубликат.
  String _clientRequestId = uuidV4();

  static const _repo = PointsRepository();

  @override
  void initState() {
    super.initState();
    _memberId = widget.memberId;
    _memberNickname = widget.memberNickname;
  }

  @override
  void dispose() {
    _points.dispose();
    _comment.dispose();
    super.dispose();
  }

  DateTime _today() => SessionScope.read(context).context?.today ?? dateOnly(DateTime.now());

  Future<void> _pickMember() async {
    final m = await pickMember(
      context,
      title: 'Кому начислить очки?',
      filter: (MemberSummary m) => m.status == MemberStatus.active,
    );
    if (m != null) {
      setState(() {
        _memberId = m.id;
        _memberNickname = m.nickname;
      });
    }
  }

  Future<void> _pickDate() async {
    final today = _today();
    final picked = await showDatePicker(
      context: context,
      initialDate: _date ?? today,
      firstDate: today.subtract(const Duration(days: 62)),
      lastDate: today,
      helpText: 'Дата начисления',
    );
    if (picked != null) setState(() => _date = dateOnly(picked));
  }

  void _addPoints(int value) {
    final current = int.tryParse(_points.text) ?? 0;
    _points.text = '${current + value}';
  }

  Future<void> _submit({bool allowDuplicate = false}) async {
    FocusScope.of(context).unfocus();
    if (_memberId == null) {
      AppMessages.error('Выберите игрока');
      return;
    }
    if (!(_formKey.currentState?.validate() ?? false)) return;
    final session = SessionScope.read(context);
    final points = int.parse(_points.text);
    final date = _date ?? _today();
    final autoApprove = session.isLeader && _autoApprove;
    setState(() => _busy = true);
    try {
      final result = await _repo.submit(
        memberId: _memberId!,
        points: points,
        earnedOn: date,
        comment: _comment.text,
        clientRequestId: _clientRequestId,
        allowDuplicate: allowDuplicate,
        autoApprove: autoApprove,
      );
      AppMessages.success(autoApprove
          ? 'Начислено: ${result.memberNickname} +${formatNumber(points)}'
          : 'Заявка отправлена лидеру: ${result.memberNickname} +${formatNumber(points)}');
      session.notifyDataChanged();
      setState(() {
        _clientRequestId = uuidV4();
        _points.clear();
        _comment.clear();
        if (widget.memberId == null) {
          _memberId = null;
          _memberNickname = null;
        }
      });
    } on AppException catch (e) {
      if (e.isDuplicateSuspected && mounted) {
        final again = await confirmDialog(
          context,
          title: 'Похоже на дубликат',
          message: '${e.message}\n\nОтправить ещё одну такую же заявку?',
          confirmText: 'Отправить',
        );
        if (again && mounted) {
          setState(() => _busy = false);
          await _submit(allowDuplicate: true);
          return;
        }
      } else {
        AppMessages.error(e);
      }
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final session = SessionScope.of(context);
    final date = _date ?? _today();
    return Form(
      key: _formKey,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          NaCard(
            onTap: widget.memberId == null ? _pickMember : null,
            child: Row(
              children: [
                const CircleAvatar(backgroundColor: AppColors.navy, child: Icon(Icons.person, color: AppColors.ice)),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Игрок', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      Text(
                        _memberNickname ?? 'Нажмите, чтобы выбрать',
                        style: TextStyle(
                          fontWeight: FontWeight.w800,
                          fontSize: 16,
                          color: _memberNickname == null ? AppColors.silverDim : AppColors.textPrimary,
                        ),
                      ),
                    ],
                  ),
                ),
                if (widget.memberId == null) const Icon(Icons.expand_more, color: AppColors.silverDim),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _points,
            keyboardType: TextInputType.number,
            inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
            style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800),
            decoration: naInput('Количество очков', icon: Icons.bolt),
            validator: (v) {
              final n = int.tryParse(v ?? '');
              if (n == null || n < 1) return 'Введите число больше нуля';
              if (n > 1000000) return 'Не больше 1 000 000';
              return null;
            },
          ),
          const SizedBox(height: 8),
          Wrap(
            spacing: 8,
            runSpacing: 4,
            children: [
              for (final v in const [100, 500, 1000, 3000])
                ActionChip(label: Text('+${formatNumber(v)}'), onPressed: () => _addPoints(v)),
            ],
          ),
          const SizedBox(height: 14),
          NaCard(
            onTap: _pickDate,
            child: Row(
              children: [
                const Icon(Icons.event, color: AppColors.silver),
                const SizedBox(width: 12),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      const Text('Дата начисления', style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                      Text(formatDateLong(date), style: const TextStyle(fontWeight: FontWeight.w700, fontSize: 16)),
                    ],
                  ),
                ),
                const Text('изменить', style: TextStyle(color: AppColors.purpleSoft)),
              ],
            ),
          ),
          const SizedBox(height: 14),
          TextFormField(
            controller: _comment,
            maxLength: 500,
            maxLines: 3,
            minLines: 1,
            decoration: naInput('Комментарий (необязательно)', icon: Icons.notes),
          ),
          if (session.isLeader)
            SwitchListTile(
              contentPadding: const EdgeInsets.symmetric(horizontal: 4),
              value: _autoApprove,
              onChanged: (v) => setState(() => _autoApprove = v),
              title: const Text('Сразу одобрить'),
              subtitle: const Text('Очки сразу попадут во все рейтинги',
                  style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
          const SizedBox(height: 12),
          FilledButton.icon(
            onPressed: _busy ? null : () => _submit(),
            icon: _busy
                ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2.5))
                : Icon(session.isLeader && _autoApprove ? Icons.check : Icons.send),
            label: Text(session.isLeader && _autoApprove ? 'Начислить' : 'Отправить лидеру'),
          ),
          if (!session.isLeader)
            const Padding(
              padding: EdgeInsets.only(top: 12),
              child: Text(
                'Очки попадут в рейтинг только после одобрения лидером.',
                textAlign: TextAlign.center,
                style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
              ),
            ),
        ],
      ),
    );
  }
}
