import '../../../core/backend/backend.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/json_utils.dart';
import 'point_models.dart';

class PointsRepository {
  const PointsRepository();

  /// Отправить заявку. [clientRequestId] защищает от двойной отправки
  /// (повтор с тем же ключом вернёт ту же заявку, дубликат не создаётся).
  Future<PointRequest> submit({
    required String memberId,
    required int points,
    required DateTime earnedOn,
    String? comment,
    required String clientRequestId,
    bool allowDuplicate = false,
    bool autoApprove = false,
  }) async {
    final r = await Backend.rpcMap('submit_point_request', {
      'p_member_id': memberId,
      'p_points': points,
      'p_earned_on': toIsoDate(earnedOn),
      'p_comment': (comment ?? '').trim().isEmpty ? null : comment!.trim(),
      'p_client_request_id': clientRequestId,
      'p_allow_duplicate': allowDuplicate,
      'p_auto_approve': autoApprove,
    });
    return PointRequest.fromJson(r);
  }

  Future<List<PointRequest>> list({
    String? status,
    String? memberId,
    bool onlyMine = false,
    int limit = 100,
    int offset = 0,
  }) async {
    final rows = await Backend.rpcList('list_point_requests', {
      'p_status': status,
      'p_member_id': memberId,
      'p_only_mine': onlyMine,
      'p_limit': limit,
      'p_offset': offset,
    });
    return rows.map(PointRequest.fromJson).toList();
  }

  Future<void> approve(String requestId, {bool force = false}) =>
      Backend.rpc('approve_point_request', {'p_request_id': requestId, 'p_force': force});

  /// Возвращает (одобрено, пропущено).
  Future<(int, List<String>)> approveMany(List<String> ids) async {
    final r = await Backend.rpcMap('approve_point_requests', {'p_ids': ids});
    final skipped = asMapList(r['skipped']).map((e) => asString(e['reason'])).toList();
    return (asInt(r['approved']), skipped);
  }

  Future<void> reject(String requestId, {String? reason}) =>
      Backend.rpc('reject_point_request', {'p_request_id': requestId, 'p_reason': reason});

  Future<void> cancel(String requestId) => Backend.rpc('cancel_point_request', {'p_request_id': requestId});

  Future<void> edit(String requestId, {required int points, required DateTime earnedOn, String? comment}) =>
      Backend.rpc('edit_point_request', {
        'p_request_id': requestId,
        'p_points': points,
        'p_earned_on': toIsoDate(earnedOn),
        'p_comment': comment,
      });

  Future<void> correct(String requestId, {required int delta, required String reason, bool force = false}) =>
      Backend.rpc('correct_points', {
        'p_request_id': requestId,
        'p_delta': delta,
        'p_reason': reason,
        'p_force': force,
      });
}
