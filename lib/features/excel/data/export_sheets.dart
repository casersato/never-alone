import '../../../core/utils/formatters.dart';
import '../../members/data/member_models.dart';
import '../../points/data/point_models.dart';
import '../../rankings/data/ranking_models.dart';
import '../../rewards/data/reward_models.dart';
import 'excel_service.dart';

/// Готовые листы для выгрузки в Excel.
class ExportSheets {
  ExportSheets._();

  static SheetData members(List<MemberSummary> list) => SheetData(
        title: 'Участники',
        headers: const [
          '№', 'Никнейм', 'Игровой ID', 'Должность', 'Статус', 'Дата вступления',
          'Очки (неделя)', 'Очки (месяц)', 'Очки (всего)', 'Недельные ваучеры', 'Месячные ваучеры', 'Всего наград',
        ],
        widths: const [6, 22, 16, 14, 14, 16, 14, 14, 14, 18, 18, 14],
        rows: [
          for (var i = 0; i < list.length; i++)
            [
              i + 1,
              list[i].nickname,
              list[i].gameId,
              list[i].role.label,
              list[i].status.label,
              formatDate(list[i].joinedOn),
              list[i].weekPoints,
              list[i].monthPoints,
              list[i].totalPoints,
              list[i].weeklyVouchers,
              list[i].monthlyVouchers,
              list[i].rewardsCount,
            ],
        ],
      );

  static SheetData ranking(String title, Ranking r) {
    final start = r.periodStart;
    final caption = switch (r.period) {
      'week' => start == null ? title : 'Недельный рейтинг: ${weekTitle(start)}',
      'month' => start == null ? title : 'Месячный рейтинг: ${monthTitle(start)}',
      _ => 'Общий рейтинг (за всё время) на ${formatDate(r.today)}',
    };
    final activity = r.showsActivity;
    return SheetData(
      title: title,
      caption: caption,
      headers: [
        'Место', 'Никнейм', 'Игровой ID', 'Должность', 'Очки', 'Ничья',
        if (activity) 'Ниже минимума (${formatNumber(r.minActivityPoints)})',
      ],
      widths: const [8, 22, 16, 14, 12, 8, 22],
      rows: [
        for (final row in r.rows)
          [
            row.place,
            row.nickname,
            row.gameId,
            row.role.label,
            row.points,
            row.isTie ? 'да' : '',
            if (activity) row.belowMin ? 'да' : '',
          ],
      ],
    );
  }

  static SheetData requests(List<PointRequest> list) => SheetData(
        title: 'История начислений',
        headers: const [
          'Дата начисления', 'Участник', 'Игровой ID', 'Очки', 'Тип', 'Статус', 'Автор заявки', 'Отправлено',
          'Кто одобрил / отклонил', 'Дата решения', 'Комментарий', 'Ответ лидера', 'ID операции',
        ],
        widths: const [16, 20, 16, 10, 14, 14, 18, 18, 20, 18, 30, 30, 38],
        rows: [
          for (final r in list)
            [
              formatDate(r.earnedOn),
              r.memberNickname,
              r.memberGameId,
              r.points,
              r.isCorrection ? 'Корректировка' : 'Начисление',
              r.status.label,
              r.submittedByName,
              formatDateTime(r.submittedAt),
              r.reviewedByName ?? '',
              r.reviewedAt == null ? '' : formatDateTime(r.reviewedAt),
              r.comment ?? '',
              r.reviewComment ?? '',
              r.id,
            ],
        ],
      );

  static SheetData rewards(List<Reward> list) => SheetData(
        title: 'История наград',
        headers: const [
          'Получатель', 'Игровой ID', 'Тип награды', 'Период', 'Очки', 'Статус', 'Дата утверждения', 'Дата выдачи',
          'Примечание',
        ],
        widths: const [20, 16, 20, 26, 12, 14, 18, 18, 30],
        rows: [
          for (final r in list)
            [
              r.nickname,
              r.gameId,
              r.type.label,
              r.periodTitle,
              r.points,
              r.status.label,
              formatDateTime(r.approvedAt),
              r.issuedAt == null ? '' : formatDateTime(r.issuedAt),
              r.cancelledReason ?? r.note ?? '',
            ],
        ],
      );

  /// Шаблон для импорта участников.
  static SheetData importTemplate() => const SheetData(
        title: 'Участники',
        headers: ['Никнейм', 'Игровой ID', 'Дата вступления'],
        widths: [24, 18, 18],
        rows: [
          ['Пример_Игрок', '1234567890', '01.12.2026'],
        ],
      );
}
