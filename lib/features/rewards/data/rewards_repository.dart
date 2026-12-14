import '../../../core/backend/backend.dart';
import 'reward_models.dart';

class RewardsRepository {
  const RewardsRepository();

  Future<List<PeriodResult>> periods({String? type, String? status, int limit = 60}) async {
    final rows = await Backend.rpcList('list_periods', {'p_type': type, 'p_status': status, 'p_limit': limit});
    return rows.map(PeriodResult.fromJson).toList();
  }

  Future<PeriodResult> period(String id) async =>
      PeriodResult.fromJson(await Backend.rpcMap('get_period', {'p_period_id': id}));

  Future<PeriodResult> refreshPeriod(String id) async =>
      PeriodResult.fromJson(await Backend.rpcMap('refresh_period', {'p_period_id': id}));

  /// [winnerMemberId] == null → «без награды».
  Future<PeriodResult> finalize(String periodId, {String? winnerMemberId, String? note}) async =>
      PeriodResult.fromJson(await Backend.rpcMap('finalize_period', {
        'p_period_id': periodId,
        'p_winner_member_id': winnerMemberId,
        'p_note': note,
      }));

  Future<List<Reward>> rewards({String? status, String? type, String? memberId, int limit = 200}) async {
    final rows = await Backend.rpcList('list_rewards', {
      'p_status': status,
      'p_type': type,
      'p_member_id': memberId,
      'p_limit': limit,
    });
    return rows.map(Reward.fromJson).toList();
  }

  Future<void> markIssued(String rewardId, {String? note}) =>
      Backend.rpc('mark_reward_issued', {'p_reward_id': rewardId, 'p_note': note});

  Future<void> cancel(String rewardId, String reason) =>
      Backend.rpc('cancel_reward', {'p_reward_id': rewardId, 'p_reason': reason});
}
