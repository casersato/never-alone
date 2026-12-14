import 'package:flutter/material.dart';

import '../../../core/models/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../data/ranking_models.dart';

class RankingTile extends StatelessWidget {
  const RankingTile({super.key, required this.row, this.onTap, this.showActivity = false});

  final RankingRow row;
  final VoidCallback? onTap;
  final bool showActivity;

  @override
  Widget build(BuildContext context) {
    final top = row.points > 0 && row.place <= 3;
    return NaCard(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
      onTap: onTap,
      borderColor: top ? AppColors.placeColor(row.place).fade(0.45) : null,
      child: Row(
        children: [
          PlaceBadge(row.place),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Row(
                  children: [
                    Flexible(
                      child: Text(
                        row.nickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15),
                      ),
                    ),
                    if (row.role != GuildRole.member) ...[
                      const SizedBox(width: 6),
                      Icon(row.role.icon, size: 15, color: row.role.color),
                    ],
                    if (row.isTie) ...[
                      const SizedBox(width: 6),
                      const Pill('ничья', color: AppColors.warning),
                    ],
                  ],
                ),
                const SizedBox(height: 2),
                Text(
                  'ID ${row.gameId}${row.status != MemberStatus.active ? ' · ${row.status.label}' : ''}',
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                ),
                if (showActivity && row.belowMin)
                  const Padding(
                    padding: EdgeInsets.only(top: 2),
                    child: Text('ниже минимума активности',
                        style: TextStyle(color: AppColors.danger, fontSize: 11, fontWeight: FontWeight.w600)),
                  ),
              ],
            ),
          ),
          const SizedBox(width: 8),
          PointsText(row.points, size: 18, color: row.points > 0 ? AppColors.ice : AppColors.silverDim),
        ],
      ),
    );
  }
}

/// Пьедестал для первых трёх мест.
class Podium extends StatelessWidget {
  const Podium({super.key, required this.rows, required this.onTap});

  final List<RankingRow> rows;
  final void Function(RankingRow row) onTap;

  @override
  Widget build(BuildContext context) {
    RankingRow? at(int i) => rows.length > i ? rows[i] : null;
    return Padding(
      padding: const EdgeInsets.only(top: 8, bottom: 16),
      child: Row(
        crossAxisAlignment: CrossAxisAlignment.end,
        children: [
          Expanded(child: _column(at(1), 84)),
          const SizedBox(width: 8),
          Expanded(child: _column(at(0), 116, crown: true)),
          const SizedBox(width: 8),
          Expanded(child: _column(at(2), 64)),
        ],
      ),
    );
  }

  Widget _column(RankingRow? row, double height, {bool crown = false}) {
    if (row == null) return const SizedBox.shrink();
    final color = AppColors.placeColor(row.place);
    return GestureDetector(
      onTap: () => onTap(row),
      child: Column(
        mainAxisSize: MainAxisSize.min,
        children: [
          if (crown) const Icon(Icons.emoji_events, color: AppColors.gold, size: 30),
          PlaceBadge(row.place, size: crown ? 46 : 40),
          const SizedBox(height: 6),
          Text(
            row.nickname,
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            textAlign: TextAlign.center,
            style: TextStyle(fontWeight: FontWeight.w800, color: crown ? AppColors.gold : AppColors.textPrimary),
          ),
          PointsText(row.points, size: 15),
          if (row.isTie) const Text('ничья', style: TextStyle(color: AppColors.warning, fontSize: 11)),
          const SizedBox(height: 6),
          Container(
            height: height,
            decoration: BoxDecoration(
              borderRadius: const BorderRadius.vertical(top: Radius.circular(14)),
              gradient: LinearGradient(
                begin: Alignment.topCenter,
                end: Alignment.bottomCenter,
                colors: [color.fade(0.45), color.fade(0.05)],
              ),
              border: Border.all(color: color.fade(0.6)),
            ),
            alignment: Alignment.center,
            child: Text('${row.place}',
                style: TextStyle(fontSize: 28, fontWeight: FontWeight.w900, color: AppColors.ice.fade(0.9))),
          ),
        ],
      ),
    );
  }
}
