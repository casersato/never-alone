import 'dart:io';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:path_provider/path_provider.dart';
import 'package:share_plus/share_plus.dart';

import '../../../core/errors/app_exception.dart';

/// Android: системный диалог «Сохранить как…».
Future<bool> saveBytes(String fileName, List<int> bytes, String mimeType) async {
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

/// Android: временный файл + системное меню «Поделиться».
Future<void> shareBytes(String fileName, List<int> bytes, String mimeType) async {
  final dir = await getTemporaryDirectory();
  final file = File('${dir.path}/$fileName');
  await file.writeAsBytes(bytes, flush: true);
  await SharePlus.instance.share(ShareParams(
    files: [XFile(file.path, mimeType: mimeType, name: fileName)],
    subject: fileName,
  ));
}

/// Файл, выбранный без загрузки в память, читается с диска.
Future<List<int>> readPickedPath(PlatformFile f) async {
  if (f.path != null) return File(f.path!).readAsBytes();
  throw const AppException('Не удалось открыть файл');
}
