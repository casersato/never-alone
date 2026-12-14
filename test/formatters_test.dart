import 'package:flutter_test/flutter_test.dart';
import 'package:never_alone/core/utils/formatters.dart';
import 'package:never_alone/core/utils/uuid.dart';

void main() {
  group('Числа и склонения', () {
    test('разделитель тысяч', () {
      expect(formatNumber(0), '0');
      expect(formatNumber(950), '950');
      expect(formatNumber(3000), '3 000');
      expect(formatNumber(1234567), '1 234 567');
      expect(formatNumber(-500), '−500');
    });

    test('очко / очка / очков', () {
      expect(pointsWord(1), 'очко');
      expect(pointsWord(2), 'очка');
      expect(pointsWord(5), 'очков');
      expect(pointsWord(11), 'очков');
      expect(pointsWord(21), 'очко');
      expect(pointsWord(112), 'очков');
      expect(pointsWord(1502), 'очка');
      expect(formatPoints(3000), '3 000 очков');
    });

    test('знак у корректировок', () {
      expect(formatSigned(1500), '+1 500');
      expect(formatSigned(-300), '−300');
    });
  });

  group('Даты и периоды', () {
    test('формат даты', () {
      expect(formatDate(DateTime(2026, 12, 7)), '07.12.2026');
      expect(formatDateShort(DateTime(2026, 1, 5)), '05.01');
      expect(toIsoDate(DateTime(2026, 3, 9)), '2026-03-09');
      expect(formatDateLong(DateTime(2026, 12, 14)), '14 декабря 2026');
    });

    test('неделя начинается в понедельник', () {
      expect(weekStartOf(DateTime(2026, 12, 14)), DateTime(2026, 12, 14)); // понедельник
      expect(weekStartOf(DateTime(2026, 12, 20)), DateTime(2026, 12, 14)); // воскресенье
      expect(weekStartOf(DateTime(2026, 12, 21)), DateTime(2026, 12, 21));
      expect(weekStartOf(DateTime(2027, 1, 1)), DateTime(2026, 12, 28));
    });

    test('границы месяца', () {
      expect(monthStartOf(DateTime(2026, 2, 17)), DateTime(2026, 2, 1));
      expect(monthEndOf(DateTime(2026, 2, 17)), DateTime(2026, 2, 28));
      expect(monthEndOf(DateTime(2028, 2, 3)), DateTime(2028, 2, 29));
      expect(monthEndOf(DateTime(2026, 12, 1)), DateTime(2026, 12, 31));
      expect(addMonths(DateTime(2026, 12, 1), 1), DateTime(2027, 1, 1));
      expect(addMonths(DateTime(2026, 1, 1), -1), DateTime(2025, 12, 1));
      expect(monthTitle(DateTime(2026, 12, 1)), 'Декабрь 2026');
      expect(weekTitle(DateTime(2026, 12, 7)), '07.12 – 13.12.2026');
    });
  });

  group('Игровой ID', () {
    test('нормализация и проверка', () {
      expect(normalizeGameId(' 123 456 789 '), '123456789');
      expect(normalizeGameId('1234567890.0'), '1234567890');
      expect(isValidGameId('12345'), isTrue);
      expect(isValidGameId('1234'), isFalse);
      expect(isValidGameId('12345678901234567'), isFalse);
      expect(isValidGameId('12a45'), isFalse);
    });
  });

  test('UUID v4 для защиты от двойной отправки', () {
    final ids = List.generate(500, (_) => uuidV4());
    final pattern = RegExp(r'^[0-9a-f]{8}-[0-9a-f]{4}-4[0-9a-f]{3}-[89ab][0-9a-f]{3}-[0-9a-f]{12}$');
    expect(ids.every(pattern.hasMatch), isTrue);
    expect(ids.toSet().length, ids.length);
  });
}
