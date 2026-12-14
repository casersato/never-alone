import '../../points/data/point_models.dart';
import '../../points/data/points_repository.dart';

/// Одобрение и отклонение заявок — только лидер (проверяется на сервере).
class ApprovalsRepository {
  const ApprovalsRepository();

  static const _points = PointsRepository();

  Future<List<PointRequest>> pending() => _points.list(status: 'pending', limit: 300);

  Future<void> approve(String id, {bool force = false}) => _points.approve(id, force: force);

  Future<(int, List<String>)> approveMany(List<String> ids) => _points.approveMany(ids);

  Future<void> reject(String id, {String? reason}) => _points.reject(id, reason: reason);
}
