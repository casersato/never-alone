import '../../../core/backend/backend.dart';

class DashboardRepository {
  const DashboardRepository();

  /// Закрывает завершившиеся недели/месяцы (идемпотентно) и возвращает панель.
  Future<Map<String, dynamic>> load() async {
    try {
      await Backend.rpc('close_due_periods');
    } catch (_) {
      // Не мешаем показу панели, если закрытие периодов не удалось
    }
    return Backend.rpcMap('get_dashboard');
  }
}
