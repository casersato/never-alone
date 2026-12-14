import 'dart:io';

import 'package:excel/excel.dart' as xl;
import 'package:flutter_test/flutter_test.dart';
import 'package:never_alone/features/excel/data/excel_service.dart';
import 'package:never_alone/features/excel/data/export_sheets.dart';
import 'package:never_alone/features/excel/data/import_parser.dart';
import 'package:never_alone/features/members/data/member_models.dart';
import 'package:never_alone/features/rankings/data/ranking_models.dart';

void main() {
  final members = [
    MemberSummary.fromJson({
      'id': 'a',
      'nickname': 'Eldar',
      'game_id': '1000000001',
      'role': 'leader',
      'status': 'active',
      'joined_on': '2026-11-30',
      'has_account': true,
      'week_points': 2500,
      'month_points': 9000,
      'total_points': 12000,
      'weekly_vouchers': 1,
      'monthly_vouchers': 1,
    }),
    MemberSummary.fromJson({
      'id': 'b',
      'nickname': 'Игрок_2',
      'game_id': '2000000002',
      'role': 'member',
      'status': 'suspended',
      'joined_on': '2026-12-01',
      'has_account': false,
      'week_points': 0,
      'month_points': 100,
      'total_points': 100,
      'weekly_vouchers': 0,
      'monthly_vouchers': 0,
    }),
  ];

  final ranking = Ranking.fromJson({
    'period': 'week',
    'period_start': '2026-12-07',
    'period_end': '2026-12-13',
    'today': '2026-12-09',
    'is_current': true,
    'min_activity_points': 3000,
    'activity_period': 'week',
    'rows': [
      {'place': 1, 'member_id': 'a', 'nickname': 'Eldar', 'game_id': '1000000001', 'role': 'leader', 'status': 'active', 'points': 2500, 'is_tie': true, 'below_min': true},
      {'place': 1, 'member_id': 'c', 'nickname': 'Zed', 'game_id': '3000000003', 'role': 'officer', 'status': 'active', 'points': 2500, 'is_tie': true, 'below_min': true},
      {'place': 3, 'member_id': 'b', 'nickname': 'Игрок_2', 'game_id': '2000000002', 'role': 'member', 'status': 'suspended', 'points': 0, 'is_tie': false, 'below_min': true},
    ],
  });

  test('ТОП-10 содержит только игроков с очками, ничьи сохраняются', () {
    expect(ranking.top10.length, 2);
    expect(ranking.top10.every((r) => r.place == 1 && r.isTie), isTrue);
    expect(ranking.belowMinCount, 3);
    expect(ranking.showsActivity, isTrue);
  });

  test('XLSX: запись нескольких листов и чтение обратно', () {
    final bytes = ExcelService.build([
      ExportSheets.members(members),
      ExportSheets.ranking('Недельный рейтинг', ranking),
      ExportSheets.importTemplate(),
    ]);
    expect(bytes.length, greaterThan(1000));

    final out = Directory('build/test-output')..createSync(recursive: true);
    File('${out.path}/roundtrip.xlsx').writeAsBytesSync(bytes);

    final book = xl.Excel.decodeBytes(bytes);
    expect(book.tables.keys, containsAll(<String>['Участники', 'Недельный рейтинг', 'Участники (2)']));

    final table = ExcelService.readTable(bytes);
    expect(table.first.take(3).toList(), ['№', 'Никнейм', 'Игровой ID']);
    expect(table[1][1], 'Eldar');
    expect(table[1][2], '1000000001');
    expect(table[1][3], 'Лидер');
    expect(table[1][8], '12000');
    expect(table[2][1], 'Игрок_2');
    expect(table[2][4], 'Заблокирован');

    final week = book.tables['Недельный рейтинг']!;
    final caption = ExcelService.cellText(week.rows.first.first?.value);
    expect(caption, 'Недельный рейтинг: 07.12 – 13.12.2026');
    final header = week.rows[1].map((c) => ExcelService.cellText(c?.value)).toList();
    expect(header.first, 'Место');
    expect(header.last, startsWith('Ниже минимума'));
  });

  test('экспорт участников можно сразу импортировать обратно', () {
    final bytes = ExcelService.build([ExportSheets.members(members)]);
    final parsed = ImportParser.parse(ExcelService.readTable(bytes));
    expect(parsed.headerFound, isTrue);
    expect(parsed.valid.map((r) => r.gameId), ['1000000001', '2000000002']);
    expect(parsed.valid.map((r) => r.nickname), ['Eldar', 'Игрок_2']);
  });
}
