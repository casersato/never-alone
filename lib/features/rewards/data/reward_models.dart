import '../../../core/models/enums.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/utils/json_utils.dart';

class Reward {
  const Reward({
    required this.id,
    required this.memberId,
    required this.nickname,
    required this.gameId,
    required this.type,
    required this.periodStart,
    required this.periodEnd,
    required this.points,
    required this.status,
    required this.approvedAt,
    required this.issuedAt,
    required this.note,
    required this.cancelledReason,
  });

  factory Reward.fromJson(Map<String, dynamic> j) => Reward(
        id: asString(j['id']),
        memberId: asString(j['member_id']),
        nickname: asString(j['nickname'], '—'),
        gameId: asString(j['game_id']),
        type: RewardType.parse(j['reward_type']),
        periodStart: asDate(j['period_start']),
        periodEnd: asDate(j['period_end']),
        points: asInt(j['points']),
        status: RewardStatus.parse(j['status']),
        approvedAt: asTimestamp(j['approved_at']),
        issuedAt: asTimestamp(j['issued_at']),
        note: asStringOrNull(j['note']),
        cancelledReason: asStringOrNull(j['cancelled_reason']),
      );

  final String id;
  final String memberId;
  final String nickname;
  final String gameId;
  final RewardType type;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final int points;
  final RewardStatus status;
  final DateTime? approvedAt;
  final DateTime? issuedAt;
  final String? note;
  final String? cancelledReason;

  String get periodTitle {
    final start = periodStart;
    if (start == null) return '—';
    return type == RewardType.weeklyVoucher ? 'Неделя ${weekTitle(start)}' : monthTitle(start);
  }
}

class PeriodCandidate {
  const PeriodCandidate({required this.memberId, required this.nickname, required this.points});

  factory PeriodCandidate.fromJson(Map<String, dynamic> j) => PeriodCandidate(
        memberId: asString(j['member_id']),
        nickname: asString(j['nickname']),
        points: asInt(j['points']),
      );

  final String memberId;
  final String nickname;
  final int points;
}

class PeriodEntry {
  const PeriodEntry({
    required this.memberId,
    required this.nickname,
    required this.gameId,
    required this.role,
    required this.memberStatus,
    required this.points,
    required this.place,
  });

  factory PeriodEntry.fromJson(Map<String, dynamic> j) => PeriodEntry(
        memberId: asString(j['member_id']),
        nickname: asString(j['nickname']),
        gameId: asString(j['game_id']),
        role: GuildRole.parse(j['role']),
        memberStatus: MemberStatus.parse(j['member_status']),
        points: asInt(j['points']),
        place: asInt(j['place']),
      );

  final String memberId;
  final String nickname;
  final String gameId;
  final GuildRole role;
  final MemberStatus memberStatus;
  final int points;
  final int place;
}

/// Итоги недели или месяца (архив).
class PeriodResult {
  const PeriodResult({
    required this.id,
    required this.type,
    required this.start,
    required this.end,
    required this.isFinalized,
    required this.title,
    required this.topPoints,
    required this.isTie,
    required this.candidates,
    required this.winnerMemberId,
    required this.winnerNickname,
    required this.noAward,
    required this.autoClosed,
    required this.note,
    required this.reward,
    required this.entries,
    required this.finalizedAt,
  });

  factory PeriodResult.fromJson(Map<String, dynamic> j) {
    final type = PeriodType.parse(j['period_type']);
    final start = asDate(j['period_start']);
    return PeriodResult(
      id: asString(j['id']),
      type: type,
      start: start,
      end: asDate(j['period_end']),
      isFinalized: j['status'] == 'finalized',
      title: asStringOrNull(j['title']) ??
          (start == null ? '—' : (type == PeriodType.week ? 'Неделя ${weekTitle(start)}' : monthTitle(start))),
      topPoints: asInt(j['top_points']),
      isTie: asBool(j['is_tie']),
      candidates: asMapList(j['candidates']).map(PeriodCandidate.fromJson).toList(),
      winnerMemberId: asStringOrNull(j['winner_member_id']),
      winnerNickname: asStringOrNull(j['winner_nickname']),
      noAward: asBool(j['no_award']),
      autoClosed: asBool(j['auto_closed']),
      note: asStringOrNull(j['note']),
      reward: j['reward'] is Map ? Reward.fromJson(asMap(j['reward'])) : null,
      entries: asMapList(j['entries']).map(PeriodEntry.fromJson).toList(),
      finalizedAt: asTimestamp(j['finalized_at']),
    );
  }

  final String id;
  final PeriodType type;
  final DateTime? start;
  final DateTime? end;
  final bool isFinalized;
  final String title;
  final int topPoints;
  final bool isTie;
  final List<PeriodCandidate> candidates;
  final String? winnerMemberId;
  final String? winnerNickname;
  final bool noAward;
  final bool autoClosed;
  final String? note;
  final Reward? reward;
  final List<PeriodEntry> entries;
  final DateTime? finalizedAt;

  bool get awaitingDecision => !isFinalized;

  String get statusText {
    if (!isFinalized) return isTie ? 'Ничья — нужно решение лидера' : 'Ждёт утверждения лидером';
    if (noAward) return autoClosed ? 'Нет очков за период' : 'Без награды';
    return 'Победитель утверждён';
  }
}
