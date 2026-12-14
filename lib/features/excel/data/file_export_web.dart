// ignore_for_file: avoid_web_libraries_in_flutter
import 'dart:js_interop';
import 'dart:typed_data';

import 'package:file_picker/file_picker.dart';
import 'package:share_plus/share_plus.dart';
import 'package:web/web.dart' as web;

import '../../../core/errors/app_exception.dart';

/// Браузер: скачать файл (на iPhone он попадает в приложение «Файлы» → «Загрузки»).
Future<bool> saveBytes(String fileName, List<int> bytes, String mimeType) async {
  try {
    final data = Uint8List.fromList(bytes);
    final blob = web.Blob(<JSUint8Array>[data.toJS].toJS, web.BlobPropertyBag(type: mimeType));
    final url = web.URL.createObjectURL(blob);
    final link = web.HTMLAnchorElement()
      ..href = url
      ..download = fileName;
    link.style.display = 'none';
    web.document.body?.appendChild(link);
    link.click();
    link.remove();
    Future<void>.delayed(const Duration(minutes: 1), () => web.URL.revokeObjectURL(url));
    return true;
  } catch (e) {
    throw AppException('Не удалось скачать файл: $e');
  }
}

/// Браузер: системное меню «Поделиться» (Safari на iPhone умеет отправлять файлы).
/// Если браузер не умеет делиться файлами — файл просто скачивается.
Future<void> shareBytes(String fileName, List<int> bytes, String mimeType) async {
  try {
    final result = await SharePlus.instance.share(ShareParams(
      files: [XFile.fromData(Uint8List.fromList(bytes), mimeType: mimeType, name: fileName)],
      subject: fileName,
    ));
    if (result.status == ShareResultStatus.unavailable) {
      await saveBytes(fileName, bytes, mimeType);
    }
  } catch (_) {
    await saveBytes(fileName, bytes, mimeType);
  }
}

/// В браузере файл всегда читается в память (withData), пути к файлу нет.
Future<List<int>> readPickedPath(PlatformFile f) async {
  throw const AppException('Не удалось открыть файл');
}
