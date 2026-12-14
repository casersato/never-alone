import '../../../core/models/enums.dart';
import '../../../core/utils/json_utils.dart';

class MemberSummary {
  const MemberSummary({
    required this.id,
    required this.nickname,
    required this.gameId,
    required this.role,
    required this.status,
    required this.joinedOn,
    required this.hasAccount,
    required this.suspendedUntil,
    required this.statusReason,
    required this.weekPoints,
    required this.monthPoints,
    required this.totalPoints,
    required this.weeklyVouchers,
    required this.monthlyVouchers,
  });

  factory MemberSummary.fromJson(Map<String, dynamic> j) => MemberSummary(
        id: asString(j['id']),
        nickname: asString(j['nickname']),
        gameId: asString(j['game_id']),
        role: GuildRole.parse(j['role']),
        status: MemberStatus.parse(j['status']),
        joinedOn: asDate(j['joined_on']),
        hasAccount: asBool(j['has_account']),
        suspendedUntil: asDate(j['suspended_until']),
        statusReason: asStringOrNull(j['status_reason']),
        weekPoints: asInt(j['week_points']),
        monthPoints: asInt(j['month_points']),
        totalPoints: asInt(j['total_points']),
        weeklyVouchers: asInt(j['weekly_vouchers']),
        monthlyVouchers: asInt(j['monthly_vouchers']),
      );

  final String id;
  final String nickname;
  final String gameId;
  final GuildRole role;
  final MemberStatus status;
  final DateTime? joinedOn;
  final bool hasAccount;
  final DateTime? suspendedUntil;
  final String? statusReason;
  final int weekPoints;
  final int monthPoints;
  final int totalPoints;
  final int weeklyVouchers;
  final int monthlyVouchers;

  int get rewardsCount => weeklyVouchers + monthlyVouchers;
  bool get isActive => status == MemberStatus.active;
  bool get isExcluded => status == MemberStatus.excluded;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return nickname.toLowerCase().contains(q) || gameId.contains(q);
  }
}

class AccessRequest {
  const AccessRequest({required this.profile, required this.suggestedMember});

  factory AccessRequest.fromJson(Map<String, dynamic> j) => AccessRequest(
        profile: asMap(j['profile']),
        suggestedMember: asMapOrNull(j['suggested_member']),
      );

  final Map<String, dynamic> profile;
  final Map<String, dynamic>? suggestedMember;

  String get profileId => asString(profile['id']);
  String get nickname => asString(profile['nickname'], '—');
  String get gameId => asString(profile['game_id'], '—');
  String get email => asString(profile['email'], '—');
  DateTime? get createdAt => asTimestamp(profile['created_at']);

  bool get canLinkSuggested =>
      suggestedMember != null &&
      !asBool(suggestedMember!['has_account']) &&
      suggestedMember!['status'] != 'excluded';
}
