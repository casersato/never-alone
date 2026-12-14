import '../../../core/backend/backend.dart';
import '../../../core/utils/formatters.dart';
import 'ranking_models.dart';

class RankingsRepository {
  const RankingsRepository();

  Future<Ranking> get(RankingPeriod period, {DateTime? refDate, bool includeExcluded = false}) async {
    final r = await Backend.rpcMap('get_ranking', {
      'p_period': period.value,
      'p_ref_date': refDate == null ? null : toIsoDate(refDate),
      'p_include_excluded': includeExcluded,
    });
    return Ranking.fromJson(r);
  }
}
