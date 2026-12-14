import '../../../core/backend/backend.dart';
import '../../../core/models/enums.dart';
import '../../../core/utils/formatters.dart';
import 'member_models.dart';

class MembersRepository {
  const MembersRepository();

  Future<List<MemberSummary>> overview({bool includeExcluded = false}) async {
    final rows = await Backend.rpcList('get_members_overview', {'p_include_excluded': includeExcluded});
    return rows.map(MemberSummary.fromJson).toList();
  }

  Future<Map<String, dynamic>> card(String memberId) =>
      Backend.rpcMap('get_member_card', {'p_member_id': memberId});

  Future<void> add({required String nickname, required String gameId, GuildRole role = GuildRole.member, DateTime? joinedOn}) =>
      Backend.rpc('add_member', {
        'p_nickname': nickname,
        'p_game_id': gameId,
        'p_role': role.name,
        'p_joined_on': joinedOn == null ? null : toIsoDate(joinedOn),
      });

  Future<void> update({required String memberId, required String nickname, required String gameId, DateTime? joinedOn}) =>
      Backend.rpc('update_member', {
        'p_member_id': memberId,
        'p_nickname': nickname,
        'p_game_id': gameId,
        'p_joined_on': joinedOn == null ? null : toIsoDate(joinedOn),
      });

  Future<void> setRole(String memberId, GuildRole role) =>
      Backend.rpc('set_member_role', {'p_member_id': memberId, 'p_role': role.name});

  Future<void> transferLeadership(String memberId) =>
      Backend.rpc('transfer_leadership', {'p_member_id': memberId});

  Future<void> suspend(String memberId, {DateTime? until, String? reason}) => Backend.rpc('suspend_member', {
        'p_member_id': memberId,
        'p_until': until == null ? null : toIsoDate(until),
        'p_reason': reason,
      });

  Future<void> unsuspend(String memberId) => Backend.rpc('unsuspend_member', {'p_member_id': memberId});

  Future<void> exclude(String memberId, {String? reason}) =>
      Backend.rpc('exclude_member', {'p_member_id': memberId, 'p_reason': reason});

  Future<void> restore(String memberId) => Backend.rpc('restore_member', {'p_member_id': memberId});

  Future<void> unlinkAccount(String memberId) => Backend.rpc('unlink_member_account', {'p_member_id': memberId});

  Future<List<AccessRequest>> accessRequests() async {
    final rows = await Backend.rpcList('list_access_requests');
    return rows.map(AccessRequest.fromJson).toList();
  }

  Future<void> approveAccess({
    required String profileId,
    String? memberId,
    GuildRole? role,
    String? nickname,
    String? gameId,
  }) =>
      Backend.rpc('approve_access', {
        'p_profile_id': profileId,
        'p_member_id': memberId,
        'p_role': role?.name,
        'p_nickname': nickname,
        'p_game_id': gameId,
      });

  Future<void> rejectAccess(String profileId, {String? reason}) =>
      Backend.rpc('reject_access', {'p_profile_id': profileId, 'p_reason': reason});
}
