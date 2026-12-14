import 'package:flutter_test/flutter_test.dart';
import 'package:never_alone/features/excel/data/import_parser.dart';

void main() {
  test('находит заголовки в любом месте первых строк', () {
    final r = ImportParser.parse([
      ['Список гильдии NEVER ALONE'],
      [''],
      ['№', 'Игровой ID', 'Никнейм', 'Дата вступления'],
      ['1', '1234567890', 'Alpha', '01.12.2026'],
      ['2', '2234567890', 'Beta', '2026-11-30'],
    ]);
    expect(r.headerFound, isTrue);
    expect(r.headerRow, 3);
    expect(r.valid.length, 2);
    expect(r.rows.first.nickname, 'Alpha');
    expect(r.rows.first.gameId, '1234567890');
    expect(r.rows.first.joinedOn, '2026-12-01');
    expect(r.rows.first.row, 4);
    expect(r.rows[1].joinedOn, '2026-11-30');
  });

  test('ошибки: пустой ник, неверный ID, дубликат, плохая дата', () {
    final r = ImportParser.parse([
      ['Nickname', 'Game ID', 'Joined'],
      ['Alpha', '1234567890', ''],
      ['', '2234567890', ''],
      ['Gamma', '12ab', ''],
      ['Delta', '1234567890', ''],
      ['Echo', '3234567890', '31.02.2026'],
      ['', '', ''],
    ]);
    expect(r.rows.length, 5, reason: 'пустая строка пропускается');
    expect(r.valid.map((e) => e.nickname), ['Alpha']);
    expect(r.rows[1].error, 'Пустой никнейм');
    expect(r.rows[2].error, contains('5–15 цифр'));
    expect(r.rows[3].error, contains('Дубликат'));
    expect(r.rows[3].error, contains('строке 2'));
    expect(r.rows[4].error, contains('Неверная дата'));
  });

  test('без заголовка: A — ник, B — ID; числа из Excel приводятся к строке', () {
    final r = ImportParser.parse([
      ['Alpha', '1234567890'],
      ['Beta', '2234567890.0'],
      ['Gamma', ' 3 234 567 890 '],
    ]);
    expect(r.headerFound, isFalse);
    expect(r.valid.length, 3);
    expect(r.rows[1].gameId, '2234567890');
    expect(r.rows[2].gameId, '3234567890');
  });

  test('без заголовка, но первая строка — подписи', () {
    final r = ImportParser.parse([
      ['Игроки', 'Айдишник'],
      ['Alpha', '1234567890'],
    ]);
    expect(r.rows.length, 1);
    expect(r.rows.first.row, 2);
  });

  test('даты: ISO, точки, слэши, число Excel', () {
    expect(ImportParser.parseDateCell('2026-12-01'), DateTime(2026, 12, 1));
    expect(ImportParser.parseDateCell('1.2.2026'), DateTime(2026, 2, 1));
    expect(ImportParser.parseDateCell('15/03/2026'), DateTime(2026, 3, 15));
    expect(ImportParser.parseDateCell('46357'), DateTime(2026, 12, 1));
    expect(ImportParser.parseDateCell('31.02.2026'), isNull);
    expect(ImportParser.parseDateCell('вчера'), isNull);
  });

  test('toJson для сервера', () {
    final row = ImportParser.parse([
      ['Никнейм', 'Игровой ID'],
      ['Alpha', '1234567890'],
    ]).rows.single;
    expect(row.toJson(), {'row': 2, 'nickname': 'Alpha', 'game_id': '1234567890'});
  });
}
