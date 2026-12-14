import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../theme/app_colors.dart';
import 'common.dart';

Future<bool> confirmDialog(
  BuildContext context, {
  required String title,
  required String message,
  String confirmText = 'Подтвердить',
  bool destructive = false,
}) async {
  final result = await showDialog<bool>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.bgElevated,
      surfaceTintColor: Colors.transparent,
      title: Text(title),
      content: Text(message, style: const TextStyle(color: AppColors.textSecondary, height: 1.35)),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(false), child: const Text('Отмена')),
        FilledButton(
          style: destructive
              ? FilledButton.styleFrom(backgroundColor: AppColors.danger, foregroundColor: Colors.black)
              : null,
          onPressed: () => Navigator.of(ctx).pop(true),
          child: Text(confirmText),
        ),
      ],
    ),
  );
  return result ?? false;
}

/// Диалог ввода текста. Возвращает null при отмене.
Future<String?> textInputDialog(
  BuildContext context, {
  required String title,
  required String label,
  String? initial,
  String? hint,
  bool required = false,
  int maxLength = 300,
  int maxLines = 1,
  TextInputType? keyboardType,
  List<TextInputFormatter>? inputFormatters,
  String confirmText = 'Сохранить',
  String? message,
}) async {
  final controller = TextEditingController(text: initial ?? '');
  final formKey = GlobalKey<FormState>();
  final result = await showDialog<String>(
    context: context,
    builder: (ctx) => AlertDialog(
      backgroundColor: AppColors.bgElevated,
      surfaceTintColor: Colors.transparent,
      title: Text(title),
      content: Form(
        key: formKey,
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.start,
          children: [
            if (message != null) ...[
              Text(message, style: const TextStyle(color: AppColors.textSecondary)),
              const SizedBox(height: 12),
            ],
            TextFormField(
              controller: controller,
              autofocus: true,
              maxLength: maxLength,
              maxLines: maxLines,
              keyboardType: keyboardType,
              inputFormatters: inputFormatters,
              decoration: naInput(label, hint: hint),
              validator: (v) => required && (v == null || v.trim().isEmpty) ? 'Заполните поле' : null,
            ),
          ],
        ),
      ),
      actions: [
        TextButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Отмена')),
        FilledButton(
          onPressed: () {
            if (formKey.currentState?.validate() ?? false) {
              Navigator.of(ctx).pop(controller.text.trim());
            }
          },
          child: Text(confirmText),
        ),
      ],
    ),
  );
  // Диалог ещё анимируется при закрытии — освобождаем контроллер чуть позже.
  Future<void>.delayed(const Duration(milliseconds: 500), controller.dispose);
  return result;
}

/// Нижнее меню выбора из вариантов.
Future<T?> pickOption<T>(
  BuildContext context, {
  required String title,
  required List<PickOption<T>> options,
  T? selected,
}) {
  return showModalBottomSheet<T>(
    context: context,
    useSafeArea: true,
    builder: (ctx) => SafeArea(
      child: Column(
        mainAxisSize: MainAxisSize.min,
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
            child: Text(title, style: const TextStyle(fontSize: 18, fontWeight: FontWeight.w800)),
          ),
          for (final o in options)
            ListTile(
              enabled: o.enabled,
              leading: Icon(o.icon ?? (o.value == selected ? Icons.radio_button_checked : Icons.radio_button_off),
                  color: o.color ?? (o.value == selected ? AppColors.purpleSoft : AppColors.silverDim)),
              title: Text(o.label, style: TextStyle(color: o.color)),
              subtitle: o.subtitle == null ? null : Text(o.subtitle!, style: const TextStyle(color: AppColors.textSecondary)),
              onTap: () => Navigator.of(ctx).pop(o.value),
            ),
          const SizedBox(height: 8),
        ],
      ),
    ),
  );
}

class PickOption<T> {
  const PickOption(this.value, this.label, {this.subtitle, this.icon, this.color, this.enabled = true});

  final T value;
  final String label;
  final String? subtitle;
  final IconData? icon;
  final Color? color;
  final bool enabled;
}
