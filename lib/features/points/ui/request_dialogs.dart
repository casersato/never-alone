import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../data/point_models.dart';
import '../data/points_repository.dart';

/// Действие с повтором при «периоде уже утверждён» (с подтверждением лидера).
Future<bool> runWithPeriodConfirm(
  BuildContext context,
  Future<void> Function(bool force) action, {
  String confirmText = 'Всё равно применить',
}) async {
  try {
    await action(false);
    return true;
  } on AppException catch (e) {
    if (!e.isPeriodFinalized || !context.mounted) {
      AppMessages.error(e);
      return false;
    }
    final ok = await confirmDialog(context, title: 'Период уже подведён', message: e.message, confirmText: confirmText);
    if (!ok) return false;
    try {
      await action(true);
      return true;
    } catch (e2) {
      AppMessages.error(e2);
      return false;
    }
  } catch (e) {
    AppMessages.error(e);
    return false;
  }
}

/// Лидер исправляет заявку до одобрения.
Future<bool> showEditRequestDialog(BuildContext context, PointRequest r, DateTime today) async {
  final points = TextEditingController(text: '${r.points}');
  final comment = TextEditingController(text: r.comment ?? '');
  var date = r.earnedOn ?? today;
  final formKey = GlobalKey<FormState>();
  final saved = await showDialog<bool>(
    context: context,
    builder: (ctx) => StatefulBuilder(
      builder: (ctx, setLocal) => AlertDialog(
        backgroundColor: AppColors.bgElevated,
        title: Text('Исправить: ${r.memberNickname}'),
        content: Form(
          key: formKey,
          child: SingleChildScrollView(
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                TextFormField(
                  controller: points,
                  keyboardType: TextInputType.number,
                  inputFormatters: [FilteringTextInputFormatter.digitsOnly, LengthLimitingTextInputFormatter(7)],
                  decoration: naInput('Очки', icon: Icons.bolt),
                  validator: (v) {
                    final n = int.tryParse(v ?? '');
                    if (n == null || n < 1 || n > 1000000) return 'От 1 до 1 000 000';
                    return null;
                  },
                ),
                const SizedBox(height: 12),
                OutlinedButton.icon(
                  onPressed: () async {
                    final picked = await showDatePicker(
                      context: ctx,
                      initialDate: date,
                      firstDate: today.subtract(const Duration(days: 62)),
                      lastDate: today,
                    );
                    if (picked != null) setLocal(() => date = dateOnly(picked));
                  },
                  icon: const Icon(Icons.event),
                  label: Text('Дата: ${formatDate(date)}'),
                ),
                const SizedBox(height: 12),
                TextFormField(
                  controller: comment,
                  maxLength: 500,
                  maxLines: 2,
                  decoration: naInput('Комментарий'),
                ),
              ],
            ),
          ),
        ),
        actions: [
          TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Отмена')),
          FilledButton(
            onPressed: () {
              if (formKey.currentState?.validate() ?? false) Navigator.of(ctx).pop(true);
            },
            child: const Text('Сохранить'),
          ),
        ],
      ),
    ),
  );
  if (saved != true) return false;
  try {
    await const PointsRepository().edit(r.id, points: int.parse(points.text), earnedOn: date, comment: comment.text);
    AppMessages.success('Заявка исправлена');
    return true;
  } catch (e) {
    AppMessages.error(e);
    return false;
  }
}

/// Лидер корректирует уже одобренное начисление (создаётся отдельная операция).
Future<bool> showCorrectionDialog(BuildContext context, PointRequest r) async {
  final delta = TextEditingController();
  final reason = TextEditingController();
  final formKey = GlobalKey<FormState>();
  final ok = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.bgElevated,
      title: Text('Корректировка: ${r.memberNickname}'),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Text(
              'Исходная операция: +${formatNumber(r.points)} за ${formatDate(r.earnedOn)}. '
              'Укажите изменение: например −500 или 300. История не переписывается — '
              'создаётся отдельная запись.',
              style: const TextStyle(color: AppColors.textSecondary),
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: delta,
              keyboardType: const TextInputType.numberWithOptions(signed: true),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'^-?\d{0,7}'))],
              decoration: naInput('Изменение очков (±)', icon: Icons.tune),
              validator: (v) {
                final n = int.tryParse(v ?? '');
                if (n == null || n == 0) return 'Введите число, не ноль';
                return null;
              },
            ),
            const SizedBox(height: 12),
            TextFormField(
              controller: reason,
              maxLength: 300,
              decoration: naInput('Причина'),
              validator: (v) => (v ?? '').trim().isEmpty ? 'Укажите причину' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Отмена')),
        FilledButton(
          onPressed: () {
            if (formKey.currentState?.validate() ?? false) Navigator.of(ctx).pop(true);
          },
          child: const Text('Применить'),
        ),
      ],
    ),
  );
  if (ok != true || !context.mounted) return false;
  final value = int.parse(delta.text);
  final reasonText = reason.text.trim();
  final done = await runWithPeriodConfirm(
    context,
    (force) => const PointsRepository().correct(r.id, delta: value, reason: reasonText, force: force),
  );
  if (done) AppMessages.success('Корректировка применена');
  return done;
}
