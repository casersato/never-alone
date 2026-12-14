import 'package:file_picker/file_picker.dart';

import 'excel_service.dart';
import 'file_export_io.dart' if (dart.library.js_interop) 'file_export_web.dart' as platform;

/// Сохранение файла, отправка в мессенджеры и выбор файла для импорта.
/// На телефоне (Android) — системные диалоги; в браузере (iPhone, ПК) — скачивание
/// и меню «Поделиться» Safari/Chrome.
class FileExport {
  FileExport._();

  /// Android: диалог «Сохранить как…». Браузер: скачивание файла.
  /// true — файл сохранён / скачивание запущено.
  static Future<bool> saveAs(String fileName, List<int> bytes) =>
      platform.saveBytes(fileName, bytes, ExcelService.mimeType);

  /// Поделиться файлом (Telegram, WhatsApp, Google Диск, «Файлы» на iPhone…).
  static Future<void> share(String fileName, List<int> bytes) =>
      platform.shareBytes(fileName, bytes, ExcelService.mimeType);

  /// Выбрать .xlsx. null — пользователь отменил.
  static Future<List<int>?> pickXlsx() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final f = result.files.first;
    if (f.bytes != null) return f.bytes!;
    return platform.readPickedPath(f);
  }
}
