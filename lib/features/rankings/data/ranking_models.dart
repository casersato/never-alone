import '../../../core/models/enums.dart';
import '../../../core/utils/json_utils.dart';

enum RankingPeriod {
  week('week', 'Неделя'),
  month('month', 'Месяц'),
  all('all', 'Всё время');

  const RankingPeriod(this.value, this.label);

  final String value;
  final String label;
}

class RankingRow {
  const RankingRow({
    required this.place,
    required this.memberId,
    required this.nickname,
    required this.gameId,
    required this.role,
    required this.status,
    required this.points,
    required this.isTie,
    required this.belowMin,
  });

  factory RankingRow.fromJson(Map<String, dynamic> j) => RankingRow(
        place: asInt(j['place'], 0),
        memberId: asString(j['member_id']),
        nickname: asString(j['nickname']),
        gameId: asString(j['game_id']),
        role: GuildRole.parse(j['role']),
        status: MemberStatus.parse(j['status']),
        points: asInt(j['points']),
        isTie: asBool(j['is_tie']),
        belowMin: asBool(j['below_min']),
      );

  final int place;
  final String memberId;
  final String nickname;
  final String gameId;
  final GuildRole role;
  final MemberStatus status;
  final int points;
  final bool isTie;
  final bool belowMin;

  bool matches(String query) {
    final q = query.trim().toLowerCase();
    if (q.isEmpty) return true;
    return nickname.toLowerCase().contains(q) || gameId.contains(q);
  }
}

class Ranking {
  const Ranking({
    required this.period,
    required this.periodStart,
    required this.periodEnd,
    required this.today,
    required this.isCurrent,
    required this.minActivityPoints,
    required this.activityPeriod,
    required this.rows,
  });

  factory Ranking.fromJson(Map<String, dynamic> j) => Ranking(
        period: asString(j['period'], 'week'),
        periodStart: asDate(j['period_start']),
        periodEnd: asDate(j['period_end']),
        today: asDate(j['today']) ?? DateTime.now(),
        isCurrent: asBool(j['is_current']),
        minActivityPoints: asInt(j['min_activity_points'], 3000),
        activityPeriod: PeriodType.parse(j['activity_period']),
        rows: asMapList(j['rows']).map(RankingRow.fromJson).toList(),
      );

  final String period;
  final DateTime? periodStart;
  final DateTime? periodEnd;
  final DateTime today;
  final bool isCurrent;
  final int minActivityPoints;
  final PeriodType activityPeriod;
  final List<RankingRow> rows;

  List<RankingRow> get top10 => rows.where((r) => r.place <= 10 && r.points > 0).toList();

  bool get hasPoints => rows.any((r) => r.points > 0);

  int get belowMinCount => rows.where((r) => r.belowMin).length;

  bool get showsActivity => period == activityPeriod.name;
}
