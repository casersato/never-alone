import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/app_exception.dart';
import 'excel_service.dart';

/// Сохранение файла на телефон, отправка в мессенджеры и выбор файла для импорта.
class FileExport {
  FileExport._();

  /// Системный диалог «Сохранить как…». true — файл сохранён.
  static Future<bool> saveAs(String fileName, List<int> bytes) async {
    try {
      final path = await FilePicker.platform.saveFile(
        dialogTitle: 'Сохранить Excel',
        fileName: fileName,
        type: FileType.custom,
        allowedExtensions: const ['xlsx'],
        bytes: Uint8List.fromList(bytes),
      );
      return path != null;
    } catch (e) {
      throw AppException('Не удалось сохранить файл: $e');
    }
  }

  /// Поделиться файлом (Telegram, WhatsApp, Google Диск и т. д.).
  static Future<void> share(String fileName, List<int> bytes) async {
    final dir = await getTemporaryDirectory();
    final file = File('${dir.path}/$fileName');
    await file.writeAsBytes(bytes, flush: true);
    await SharePlus.instance.share(ShareParams(
      files: [XFile(file.path, mimeType: ExcelService.mimeType, name: fileName)],
      subject: fileName,
    ));
  }

  /// Выбрать .xlsx на телефоне. null — пользователь отменил.
  static Future<List<int>?> pickXlsx() async {
    final result = await FilePicker.platform.pickFiles(
      type: FileType.custom,
      allowedExtensions: const ['xlsx'],
      withData: true,
    );
    if (result == null || result.files.isEmpty) return null;
    final f = result.files.first;
    if (f.bytes != null) return f.bytes!;
    if (f.path != null) return File(f.path!).readAsBytes();
    throw const AppException('Не удалось открыть файл');
  }
}
