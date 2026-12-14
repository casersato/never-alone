import 'package:flutter/material.dart';

import '../../../core/backend/backend.dart';
import '../../../core/errors/app_exception.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/json_utils.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../data/import_parser.dart';

/// Проверка перед импортом: сервер сверяет с базой (дубликаты, исключённые, лимит 55).
class ImportPreviewScreen extends StatefulWidget {
  const ImportPreviewScreen({super.key, required this.parsed});

  final ImportParseResult parsed;

  @override
  State<ImportPreviewScreen> createState() => _ImportPreviewScreenState();
}

class _ImportPreviewScreenState extends State<ImportPreviewScreen> {
  Map<String, dynamic>? _report;
  Object? _error;
  bool _updateExisting = false;
  bool _busy = false;

  List<Map<String, dynamic>> get _payload => widget.parsed.valid.map((r) => r.toJson()).toList();

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    if (_payload.isEmpty) {
      await Future<void>.delayed(Duration.zero);
      if (mounted) {
        setState(() => _report = {'ok': true, 'to_insert': [], 'to_update': [], 'skipped': [], 'errors': []});
      }
      return;
    }
    try {
      final r = await Backend.rpcMap('import_members', {
        'p_rows': _payload,
        'p_update_existing': _updateExisting,
        'p_dry_run': true,
      });
      if (mounted) setState(() => _report = r);
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  Future<void> _import() async {
    final report = _report;
    if (report == null) return;
    final inserts = asMapList(report['to_insert']).length;
    final updates = asMapList(report['to_update']).length;
    final ok = await confirmDialog(context,
        title: 'Импортировать?',
        message: 'Добавить: $inserts, обновить ники: $updates. Строки с ошибками будут пропущены.',
        confirmText: 'Импортировать');
    if (!ok) return;
    setState(() => _busy = true);
    try {
      final r = await Backend.rpcMap('import_members', {
        'p_rows': _payload,
        'p_update_existing': _updateExisting,
        'p_dry_run': false,
      });
      AppMessages.success('Импорт завершён: добавлено ${asInt(r['inserted'])}, обновлено ${asInt(r['updated'])}');
      if (mounted) Navigator.of(context).pop(true);
    } catch (e) {
      AppMessages.error(e);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final report = _report;
    final localErrors = widget.parsed.invalid;
    final serverErrors = asMapList(report?['errors']);
    final toInsert = asMapList(report?['to_insert']);
    final toUpdate = asMapList(report?['to_update']);
    final skipped = asMapList(report?['skipped']);
    final capacityError = asStringOrNull(report?['error']);
    final canImport = report != null && asBool(report['ok']) && (toInsert.isNotEmpty || toUpdate.isNotEmpty) && !_busy;

    return Scaffold(
      appBar: naAppBar('Проверка импорта'),
      bottomNavigationBar: SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(16, 8, 16, 12),
          child: FilledButton.icon(
            onPressed: canImport ? _import : null,
            icon: _busy
                ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                : const Icon(Icons.download_done),
            label: Text('Импортировать (${toInsert.length + toUpdate.length})'),
          ),
        ),
      ),
      body: report == null
          ? (_error != null
              ? ErrorView(
                  message: AppException.from(_error!).message,
                  onRetry: () {
                    setState(() => _error = null);
                    _check();
                  },
                )
              : const LoadingView(text: 'Проверяем данные на сервере…'))
          : ListView(
              padding: const EdgeInsets.fromLTRB(16, 8, 16, 24),
              children: [
                Row(
                  children: [
                    Expanded(child: StatTile(label: 'Новые', value: '${toInsert.length}', color: AppColors.success)),
                    const SizedBox(width: 8),
                    Expanded(child: StatTile(label: 'Обновить', value: '${toUpdate.length}', color: AppColors.purpleSoft)),
                    const SizedBox(width: 8),
                    Expanded(child: StatTile(label: 'Пропуск', value: '${skipped.length}', color: AppColors.silver)),
                    const SizedBox(width: 8),
                    Expanded(
                      child: StatTile(
                        label: 'Ошибки',
                        value: '${localErrors.length + serverErrors.length}',
                        color: AppColors.danger,
                      ),
                    ),
                  ],
                ),
                const SizedBox(height: 10),
                Text(
                  widget.parsed.headerFound
                      ? 'Заголовки найдены в строке ${widget.parsed.headerRow}. '
                          'В гильдии сейчас ${asInt(report['current_count'])} из ${asInt(report['max_members'], 55)}.'
                      : 'Заголовки не найдены: столбец A — никнейм, B — игровой ID, C — дата вступления.',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                if (capacityError != null) ...[
                  const SizedBox(height: 10),
                  NaCard(
                    borderColor: AppColors.danger,
                    child: Text(capacityError, style: const TextStyle(color: AppColors.danger)),
                  ),
                ],
                SwitchListTile(
                  contentPadding: EdgeInsets.zero,
                  value: _updateExisting,
                  onChanged: (v) {
                    setState(() {
                      _updateExisting = v;
                      _report = null;
                      _error = null;
                    });
                    _check();
                  },
                  title: const Text('Обновлять никнеймы существующих игроков'),
                  subtitle: const Text('Если ID уже есть в гильдии, а ник в файле другой',
                      style: TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                ),
                if (localErrors.isNotEmpty || serverErrors.isNotEmpty) ...[
                  const SectionTitle('Ошибки — будут пропущены'),
                  for (final e in localErrors) _line('Строка ${e.row}', '${e.nickname} · ${e.gameId}', e.error ?? '', AppColors.danger),
                  for (final e in serverErrors)
                    _line('Строка ${asInt(e['row'])}', '${asString(e['nickname'])} · ${asString(e['game_id'])}',
                        asString(e['error']), AppColors.danger),
                ],
                if (toInsert.isNotEmpty) ...[
                  const SectionTitle('Будут добавлены'),
                  for (final r in toInsert)
                    _line('Строка ${asInt(r['row'])}', asString(r['nickname']), 'ID ${asString(r['game_id'])}', AppColors.success),
                ],
                if (toUpdate.isNotEmpty) ...[
                  const SectionTitle('Обновятся никнеймы'),
                  for (final r in toUpdate)
                    _line('Строка ${asInt(r['row'])}', '${asString(r['old_nickname'])} → ${asString(r['nickname'])}',
                        'ID ${asString(r['game_id'])}', AppColors.purpleSoft),
                ],
                if (skipped.isNotEmpty) ...[
                  const SectionTitle('Пропущены'),
                  for (final r in skipped)
                    _line('Строка ${asInt(r['row'])}', '${asString(r['nickname'])} · ${asString(r['game_id'])}',
                        asString(r['reason']), AppColors.silverDim),
                ],
              ],
            ),
    );
  }

  Widget _line(String row, String title, String detail, Color color) {
    return NaCard(
      margin: const EdgeInsets.only(bottom: 6),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      child: Row(
        children: [
          Container(width: 4, height: 34, color: color),
          const SizedBox(width: 10),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(title, style: const TextStyle(fontWeight: FontWeight.w700)),
                Text(detail, style: TextStyle(color: color, fontSize: 12)),
              ],
            ),
          ),
          Text(row, style: const TextStyle(color: AppColors.textSecondary, fontSize: 11)),
        ],
      ),
    );
  }
}
