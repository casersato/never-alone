import '../../../core/utils/formatters.dart';

/// Строка списка участников из Excel.
class ImportRow {
  const ImportRow({required this.row, required this.nickname, required this.gameId, this.joinedOn, this.error});

  /// Номер строки в Excel (с 1).
  final int row;
  final String nickname;
  final String gameId;

  /// yyyy-MM-dd или null
  final String? joinedOn;

  /// Ошибка проверки или null, если строка корректна.
  final String? error;

  bool get isValid => error == null;

  Map<String, dynamic> toJson() => {
        'row': row,
        'nickname': nickname,
        'game_id': gameId,
        if (joinedOn != null) 'joined_on': joinedOn,
      };
}

class ImportParseResult {
  const ImportParseResult({required this.rows, required this.headerFound, required this.headerRow});

  final List<ImportRow> rows;
  final bool headerFound;

  /// Номер строки заголовка в Excel (с 1) или 0.
  final int headerRow;

  List<ImportRow> get valid => rows.where((r) => r.isValid).toList();
  List<ImportRow> get invalid => rows.where((r) => !r.isValid).toList();
}

/// Разбор таблицы (уже прочитанной в строки) — без зависимости от формата файла.
/// Ищет заголовки «Никнейм», «Игровой ID», «Дата вступления» (рус./англ.),
/// проверяет пустые значения, формат ID и дубликаты.
class ImportParser {
  ImportParser._();

  static const _nickHeaders = {'никнейм', 'ник', 'никнейм в игре', 'nickname', 'nick', 'имя', 'игрок', 'name', 'player'};
  static const _idHeaders = {
    'игровой id', 'игровой ид', 'игровой айди', 'id', 'ид', 'айди', 'game id', 'gameid', 'uid', 'player id', 'id игрока',
  };
  static const _dateHeaders = {'дата вступления', 'дата', 'вступил', 'joined', 'joined on', 'join date', 'дата входа'};

  static String _norm(String s) =>
      s.trim().toLowerCase().replaceAll('ё', 'е').replaceAll(RegExp(r'[\s_]+'), ' ').replaceAll(RegExp(r'[:*]'), '');

  static ImportParseResult parse(List<List<String>> table) {
    var headerIndex = -1;
    var nickCol = 0;
    var idCol = 1;
    var dateCol = -1;

    for (var r = 0; r < table.length && r < 10; r++) {
      final cells = table[r].map(_norm).toList();
      final n = cells.indexWhere(_nickHeaders.contains);
      final i = cells.indexWhere(_idHeaders.contains);
      if (n >= 0 && i >= 0 && n != i) {
        headerIndex = r;
        nickCol = n;
        idCol = i;
        dateCol = cells.indexWhere(_dateHeaders.contains);
        break;
      }
    }

    var start = headerIndex + 1;
    if (headerIndex < 0 && table.isNotEmpty) {
      // Заголовка нет: A — ник, B — ID, C — дата. Первая строка — заголовок, если в B не число.
      final first = table.first;
      final idCell = first.length > idCol ? normalizeGameId(first[idCol]) : '';
      if (idCell.isNotEmpty && !RegExp(r'^\d+$').hasMatch(idCell)) start = 1;
      dateCol = 2;
    }

    final rows = <ImportRow>[];
    final seen = <String, int>{};
    for (var r = start; r < table.length; r++) {
      final line = table[r];
      String cell(int c) => (c >= 0 && c < line.length) ? line[c].trim() : '';
      final nickname = cell(nickCol).replaceAll(RegExp(r'\s+'), ' ');
      final rawId = cell(idCol);
      final rawDate = cell(dateCol);
      if (nickname.isEmpty && rawId.isEmpty) continue;

      final excelRow = r + 1;
      final gameId = normalizeGameId(rawId);
      String? error;
      String? joinedOn;

      if (nickname.isEmpty) {
        error = 'Пустой никнейм';
      } else if (nickname.length > 40) {
        error = 'Никнейм длиннее 40 символов';
      } else if (gameId.isEmpty) {
        error = 'Не указан игровой ID';
      } else if (!isValidGameId(gameId)) {
        error = 'Игровой ID должен состоять из 5–15 цифр';
      } else if (seen.containsKey(gameId)) {
        error = 'Дубликат игрового ID (уже в строке ${seen[gameId]})';
      }

      if (error == null && rawDate.isNotEmpty) {
        final d = parseDateCell(rawDate);
        if (d == null) {
          // В колонке «C» без заголовка может быть что угодно — дату просто игнорируем.
          if (headerIndex >= 0) error = 'Неверная дата вступления: $rawDate';
        } else {
          joinedOn = toIsoDate(d);
        }
      }

      if (error == null) seen[gameId] = excelRow;
      rows.add(ImportRow(row: excelRow, nickname: nickname, gameId: gameId, joinedOn: joinedOn, error: error));
    }
    return ImportParseResult(rows: rows, headerFound: headerIndex >= 0, headerRow: headerIndex + 1);
  }

  /// Дата из ячейки: 2026-12-01, 01.12.2026, 01/12/2026 или число Excel (46000).
  static DateTime? parseDateCell(String raw) {
    final s = raw.trim();
    if (s.isEmpty) return null;
    final iso = RegExp(r'^(\d{4})-(\d{1,2})-(\d{1,2})').firstMatch(s);
    if (iso != null) {
      return _safeDate(int.parse(iso.group(1)!), int.parse(iso.group(2)!), int.parse(iso.group(3)!));
    }
    final ru = RegExp(r'^(\d{1,2})[./](\d{1,2})[./](\d{4})$').firstMatch(s);
    if (ru != null) {
      return _safeDate(int.parse(ru.group(3)!), int.parse(ru.group(2)!), int.parse(ru.group(1)!));
    }
    final serial = double.tryParse(s.replaceAll(',', '.'));
    if (serial != null && serial >= 30000 && serial <= 80000) {
      final d = DateTime.utc(1899, 12, 30).add(Duration(days: serial.floor()));
      return DateTime(d.year, d.month, d.day);
    }
    return null;
  }

  static DateTime? _safeDate(int y, int m, int d) {
    if (y < 2000 || y > 2100 || m < 1 || m > 12 || d < 1 || d > 31) return null;
    final date = DateTime(y, m, d);
    if (date.month != m || date.day != d) return null;
    return date;
  }
}
