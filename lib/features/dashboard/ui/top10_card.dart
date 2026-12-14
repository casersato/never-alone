import 'package:flutter/material.dart';

import '../../../core/models/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/json_utils.dart';
import '../../../core/widgets/common.dart';

/// ТОП-10 на главной: места, ники, очки, ничьи.
class Top10Card extends StatelessWidget {
  const Top10Card({super.key, required this.rows, required this.emptyText, this.onMore, this.onTapMember});

  final List<Map<String, dynamic>> rows;
  final String emptyText;
  final VoidCallback? onMore;
  final void Function(String memberId)? onTapMember;

  @override
  Widget build(BuildContext context) {
    if (rows.isEmpty) {
      return NaCard(child: EmptyView(text: emptyText, icon: Icons.leaderboard_outlined));
    }
    return NaCard(
      padding: const EdgeInsets.fromLTRB(12, 8, 12, 4),
      child: Column(
        children: [
          for (final r in rows)
            InkWell(
              borderRadius: BorderRadius.circular(12),
              onTap: onTapMember == null ? null : () => onTapMember!(asString(r['member_id'])),
              child: Padding(
                padding: const EdgeInsets.symmetric(vertical: 6),
                child: Row(
                  children: [
                    PlaceBadge(asInt(r['place']), size: 32),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Row(
                        children: [
                          Flexible(
                            child: Text(
                              asString(r['nickname']),
                              maxLines: 1,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(
                                fontWeight: FontWeight.w700,
                                color: asInt(r['place']) == 1 ? AppColors.gold : AppColors.textPrimary,
                              ),
                            ),
                          ),
                          if (GuildRole.parse(r['role']) != GuildRole.member) ...[
                            const SizedBox(width: 6),
                            Icon(GuildRole.parse(r['role']).icon, size: 14, color: GuildRole.parse(r['role']).color),
                          ],
                          if (asBool(r['is_tie'])) ...[
                            const SizedBox(width: 6),
                            const Pill('ничья', color: AppColors.warning),
                          ],
                        ],
                      ),
                    ),
                    PointsText(asInt(r['points'])),
                  ],
                ),
              ),
            ),
          if (onMore != null)
            Align(
              alignment: Alignment.centerRight,
              child: TextButton(onPressed: onMore, child: const Text('Весь рейтинг →')),
            ),
        ],
      ),
    );
  }
}
