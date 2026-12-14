import '../../../core/backend/backend.dart';
import '../../../core/models/enums.dart';

class SettingsRepository {
  const SettingsRepository();

  Future<void> update({int? minActivityPoints, PeriodType? activityPeriod, String? guildName}) =>
      Backend.rpc('update_settings', {
        'p_min_activity_points': minActivityPoints,
        'p_activity_period': activityPeriod?.name,
        'p_guild_name': guildName,
      });
}
