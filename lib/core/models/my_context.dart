import '../utils/json_utils.dart';
import 'enums.dart';

class GuildSettings {
  const GuildSettings({
    required this.guildName,
    required this.timezone,
    required this.minActivityPoints,
    required this.activityPeriod,
    required this.maxMembers,
    required this.maxOfficers,
  });

  factory GuildSettings.fromJson(Map<String, dynamic> j) => GuildSettings(
        guildName: asString(j['guild_name'], 'NEVER ALONE'),
        timezone: asString(j['timezone'], 'Asia/Almaty'),
        minActivityPoints: asInt(j['min_activity_points'], 3000),
        activityPeriod: PeriodType.parse(j['activity_period']),
        maxMembers: asInt(j['max_members'], 55),
        maxOfficers: asInt(j['max_officers'], 3),
      );

  static const GuildSettings defaults = GuildSettings(
    guildName: 'NEVER ALONE',
    timezone: 'Asia/Almaty',
    minActivityPoints: 3000,
    activityPeriod: PeriodType.week,
    maxMembers: 55,
    maxOfficers: 3,
  );

  final String guildName;
  final String timezone;
  final int minActivityPoints;
  final PeriodType activityPeriod;
  final int maxMembers;
  final int maxOfficers;
}

/// Ответ get_my_context(): кто вошёл, доступ, должность, настройки.
class MyContext {
  const MyContext({
    required this.userId,
    required this.access,
    required this.role,
    required this.member,
    required this.profile,
    required this.hasLeader,
    required this.today,
    required this.settings,
  });

  factory MyContext.fromJson(Map<String, dynamic> j) => MyContext(
        userId: asString(j['user_id']),
        access: asString(j['access'], 'pending'),
        role: GuildRole.tryParse(j['role']),
        member: asMapOrNull(j['member']),
        profile: asMapOrNull(j['profile']),
        hasLeader: asBool(j['has_leader']),
        today: asDate(j['today']) ?? DateTime.now(),
        settings: j['settings'] is Map ? GuildSettings.fromJson(asMap(j['settings'])) : GuildSettings.defaults,
      );

  final String userId;

  /// pending | rejected | active | suspended | excluded
  final String access;
  final GuildRole? role;
  final Map<String, dynamic>? member;
  final Map<String, dynamic>? profile;
  final bool hasLeader;
  final DateTime today;
  final GuildSettings settings;

  String? get memberId => asStringOrNull(member?['id']);

  String get nickname =>
      asStringOrNull(member?['nickname']) ?? asStringOrNull(profile?['nickname']) ?? asStringOrNull(profile?['email']) ?? 'Игрок';

  String? get gameId => asStringOrNull(member?['game_id']) ?? asStringOrNull(profile?['game_id']);

  String? get email => asStringOrNull(profile?['email']);

  String? get reviewNote => asStringOrNull(profile?['review_note']);

  bool get isActive => access == 'active';
  bool get isSuspended => access == 'suspended';
  bool get hasGuildAccess => access == 'active' || access == 'suspended';
}
