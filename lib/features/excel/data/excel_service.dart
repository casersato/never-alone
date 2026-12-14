import 'package:excel/excel.dart' as xl;

import '../../../core/errors/app_exception.dart';
import '../../../core/utils/formatters.dart';

/// Описание листа для выгрузки.
class SheetData {
  const SheetData({required this.title, required this.headers, required this.rows, this.widths = const [], this.caption});

  final String title;
  final List<String> headers;
  final List<List<Object?>> rows;
  final List<double> widths;

  /// Подпись над таблицей (например, период рейтинга).
  final String? caption;
}

/// Запись и чтение XLSX (пакет excel).
class ExcelService {
  ExcelService._();

  static const String mimeType = 'application/vnd.openxmlformats-officedocument.spreadsheetml.sheet';

  static List<int> build(List<SheetData> sheets) {
    if (sheets.isEmpty) throw const AppException('Нет данных для выгрузки');
    final book = xl.Excel.createExcel();
    final defaultName = book.getDefaultSheet() ?? 'Sheet1';
    final used = <String>{};
    final bold = xl.CellStyle(bold: true);

    for (var i = 0; i < sheets.length; i++) {
      final spec = sheets[i];
      final name = _uniqueName(spec.title, used);
      if (i == 0 && name != defaultName) book.rename(defaultName, name);
      final sheet = book[name];

      var headerRow = 0;
      if (spec.caption != null) {
        sheet.appendRow(<xl.CellValue?>[xl.TextCellValue(spec.caption!)]);
        sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: 0, rowIndex: 0)).cellStyle = bold;
        headerRow = 1;
      }
      sheet.appendRow(<xl.CellValue?>[for (final h in spec.headers) xl.TextCellValue(h)]);
      for (var c = 0; c < spec.headers.length; c++) {
        sheet.cell(xl.CellIndex.indexByColumnRow(columnIndex: c, rowIndex: headerRow)).cellStyle = bold;
      }
      for (final row in spec.rows) {
        sheet.appendRow(<xl.CellValue?>[for (final v in row) _cell(v)]);
      }
      for (var c = 0; c < spec.widths.length; c++) {
        sheet.setColumnWidth(c, spec.widths[c]);
      }
    }

    final bytes = book.encode();
    if (bytes == null || bytes.isEmpty) throw const AppException('Не удалось создать файл Excel');
    return bytes;
  }

  /// Первый лист «Участники» (или первый непустой) → таблица строк.
  static List<List<String>> readTable(List<int> bytes) {
    final xl.Excel book;
    try {
      book = xl.Excel.decodeBytes(bytes);
    } catch (_) {
      throw const AppException('Не удалось прочитать файл. Сохраните таблицу в формате .xlsx и попробуйте снова.');
    }
    if (book.tables.isEmpty) throw const AppException('В файле нет листов');
    final sheets = book.tables.values.toList();
    var sheet = book.tables['Участники'];
    sheet ??= sheets.firstWhere((s) => s.maxRows > 0, orElse: () => sheets.first);
    return [
      for (final row in sheet.rows) [for (final c in row) cellText(c?.value)],
    ];
  }

  static String cellText(xl.CellValue? v) {
    if (v == null) return '';
    if (v is xl.IntCellValue) return v.value.toString();
    if (v is xl.DoubleCellValue) {
      final d = v.value;
      if (d.isFinite && d == d.truncateToDouble() && d.abs() < 1e15) return d.toInt().toString();
      return d.toString();
    }
    if (v is xl.DateCellValue) return toIsoDate(DateTime(v.year, v.month, v.day));
    if (v is xl.DateTimeCellValue) return toIsoDate(DateTime(v.year, v.month, v.day));
    if (v is xl.BoolCellValue) return v.value ? 'да' : 'нет';
    if (v is xl.FormulaCellValue) return v.formula;
    return v.toString().trim();
  }

  static xl.CellValue? _cell(Object? v) {
    if (v == null) return null;
    if (v is int) return xl.IntCellValue(v);
    if (v is double) return xl.DoubleCellValue(v);
    if (v is num) return xl.DoubleCellValue(v.toDouble());
    if (v is bool) return xl.TextCellValue(v ? 'да' : '');
    if (v is DateTime) return xl.TextCellValue(formatDate(v));
    return xl.TextCellValue(v.toString());
  }

  /// Excel: имя листа до 31 символа, без []:*?/\
  static String _uniqueName(String title, Set<String> used) {
    var base = title.replaceAll(RegExp(r'[\[\]:*?/\\]'), ' ').trim();
    if (base.isEmpty) base = 'Лист';
    if (base.length > 31) base = base.substring(0, 31);
    var name = base;
    var n = 2;
    while (used.contains(name)) {
      final suffix = ' ($n)';
      name = '${base.substring(0, base.length > 31 - suffix.length ? 31 - suffix.length : base.length)}$suffix';
      n++;
    }
    used.add(name);
    return name;
  }
}
