import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';

import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/nav.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/messages.dart';
import '../../members/data/members_repository.dart';
import '../../points/data/points_repository.dart';
import '../../rankings/data/ranking_models.dart';
import '../../rankings/data/rankings_repository.dart';
import '../../rewards/data/rewards_repository.dart';
import '../data/excel_service.dart';
import '../data/export_sheets.dart';
import '../data/file_export.dart';
import '../data/import_parser.dart';
import 'import_preview_screen.dart';

enum _Export {
  members('Участники', 'Ники, ID, должности, очки, награды', Icons.groups, 'members'),
  week('Недельный рейтинг', 'Текущая неделя, все места', Icons.calendar_view_week, 'weekly'),
  month('Месячный рейтинг', 'Текущий месяц, все места', Icons.calendar_month, 'monthly'),
  overall('Общий рейтинг', 'Очки за всё время', Icons.all_inclusive, 'overall'),
  history('История начислений', 'Все операции и статусы', Icons.receipt_long, 'points_history'),
  rewards('История наград', 'Ваучеры, периоды, выдача', Icons.card_giftcard, 'rewards'),
  all('Всё в одном файле', 'Каждый раздел на отдельном листе', Icons.library_books, 'full');

  const _Export(this.title, this.subtitle, this.icon, this.slug);

  final String title;
  final String subtitle;
  final IconData icon;
  final String slug;
}

/// Выгрузка и загрузка таблиц XLSX.
class ExcelScreen extends StatefulWidget {
  const ExcelScreen({super.key});

  @override
  State<ExcelScreen> createState() => _ExcelScreenState();
}

class _ExcelScreenState extends State<ExcelScreen> {
  _Export? _busy;
  bool _importBusy = false;

  Future<List<SheetData>> _sheets(_Export kind) async {
    const rankings = RankingsRepository();
    switch (kind) {
      case _Export.members:
        return [ExportSheets.members(await const MembersRepository().overview(includeExcluded: true))];
      case _Export.week:
        return [ExportSheets.ranking('Недельный рейтинг', await rankings.get(RankingPeriod.week))];
      case _Export.month:
        return [ExportSheets.ranking('Месячный рейтинг', await rankings.get(RankingPeriod.month))];
      case _Export.overall:
        return [ExportSheets.ranking('Общий рейтинг', await rankings.get(RankingPeriod.all))];
      case _Export.history:
        return [ExportSheets.requests(await const PointsRepository().list(limit: 5000))];
      case _Export.rewards:
        return [ExportSheets.rewards(await const RewardsRepository().rewards(limit: 5000))];
      case _Export.all:
        // Запросы идут параллельно, результаты собираются по порядку
        final membersF = const MembersRepository().overview(includeExcluded: true);
        final weekF = rankings.get(RankingPeriod.week);
        final monthF = rankings.get(RankingPeriod.month);
        final allF = rankings.get(RankingPeriod.all);
        final historyF = const PointsRepository().list(limit: 5000);
        final rewardsF = const RewardsRepository().rewards(limit: 5000);
        return [
          ExportSheets.members(await membersF),
          ExportSheets.ranking('Недельный рейтинг', await weekF),
          ExportSheets.ranking('Месячный рейтинг', await monthF),
          ExportSheets.ranking('Общий рейтинг', await allF),
          ExportSheets.requests(await historyF),
          ExportSheets.rewards(await rewardsF),
        ];
    }
  }

  Future<void> _export(_Export kind) async {
    final today = SessionScope.read(context).context?.today ?? DateTime.now();
    final fileName = 'never_alone_${kind.slug}_${toIsoDate(today)}.xlsx';
    setState(() => _busy = kind);
    try {
      final sheets = await _sheets(kind);
      final bytes = ExcelService.build(sheets);
      if (!mounted) return;
      await _deliver(fileName, bytes);
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy = null);
    }
  }

  Future<void> _deliver(String fileName, List<int> bytes) async {
    final action = await showModalBottomSheet<String>(
      context: context,
      useSafeArea: true,
      builder: (ctx) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 4),
              child: Text(fileName, style: const TextStyle(fontWeight: FontWeight.w800)),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(24, 0, 24, 8),
              child: Text('Размер: ${(bytes.length / 1024).toStringAsFixed(1)} КБ',
                  style: const TextStyle(color: AppColors.textSecondary)),
            ),
            ListTile(
              leading: const Icon(Icons.save_alt),
              title: Text(kIsWeb ? 'Скачать файл' : 'Сохранить на телефон'),
              onTap: () => Navigator.of(ctx).pop('save'),
            ),
            ListTile(
              leading: const Icon(Icons.share),
              title: const Text('Поделиться'),
              subtitle: const Text('Telegram, WhatsApp, Google Диск…', style: TextStyle(color: AppColors.textSecondary)),
              onTap: () => Navigator.of(ctx).pop('share'),
            ),
            const SizedBox(height: 8),
          ],
        ),
      ),
    );
    try {
      if (action == 'save') {
        final saved = await FileExport.saveAs(fileName, bytes);
        if (saved) AppMessages.success(kIsWeb ? 'Файл скачан: $fileName' : 'Файл сохранён: $fileName');
      } else if (action == 'share') {
        await FileExport.share(fileName, bytes);
      }
    } catch (e) {
      AppMessages.error(e);
    }
  }

  Future<void> _downloadTemplate() async {
    try {
      final bytes = ExcelService.build([ExportSheets.importTemplate()]);
      await _deliver('never_alone_import_template.xlsx', bytes);
    } catch (e) {
      AppMessages.error(e);
    }
  }

  Future<void> _import() async {
    setState(() => _importBusy = true);
    try {
      final bytes = await FileExport.pickXlsx();
      if (bytes == null) return;
      final table = ExcelService.readTable(bytes);
      final parsed = ImportParser.parse(table);
      if (parsed.rows.isEmpty) {
        AppMessages.error('В файле не найдено ни одной строки с игроками');
        return;
      }
      if (!mounted) return;
      final imported = await pushPage<bool>(context, ImportPreviewScreen(parsed: parsed));
      if (imported == true && mounted) SessionScope.read(context).notifyDataChanged();
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _importBusy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    return Scaffold(
      appBar: naAppBar('Excel'),
      body: ListView(
        padding: const EdgeInsets.fromLTRB(16, 8, 16, 32),
        children: [
          const SectionTitle('Экспорт в XLSX', padding: EdgeInsets.fromLTRB(4, 4, 4, 10)),
          NaCard(
            padding: const EdgeInsets.symmetric(vertical: 6),
            child: Column(
              children: [
                for (final kind in _Export.values)
                  ListTile(
                    enabled: _busy == null,
                    leading: Icon(kind.icon, color: kind == _Export.all ? AppColors.purpleSoft : AppColors.silver),
                    title: Text(kind.title, style: const TextStyle(fontWeight: FontWeight.w700)),
                    subtitle: Text(kind.subtitle, style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                    trailing: _busy == kind
                        ? const SizedBox(width: 20, height: 20, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.download, color: AppColors.purpleSoft),
                    onTap: () => _export(kind),
                  ),
              ],
            ),
          ),
          if (s.isLeader) ...[
            const SectionTitle('Импорт участников'),
            NaCard(
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Text(
                    'Загрузите .xlsx со столбцами «Никнейм», «Игровой ID» и (необязательно) «Дата вступления». '
                    'Перед импортом приложение проверит дубликаты, формат ID и лимит в 55 мест.',
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 14),
                  FilledButton.icon(
                    onPressed: _importBusy ? null : _import,
                    icon: _importBusy
                        ? const SizedBox(width: 18, height: 18, child: CircularProgressIndicator(strokeWidth: 2))
                        : const Icon(Icons.upload_file),
                    label: const Text('Выбрать файл .xlsx'),
                  ),
                  const SizedBox(height: 8),
                  OutlinedButton.icon(
                    onPressed: _downloadTemplate,
                    icon: const Icon(Icons.description_outlined),
                    label: const Text('Скачать шаблон'),
                  ),
                ],
              ),
            ),
          ],
        ],
      ),
    );
  }
}
