import 'package:flutter/material.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../data/point_models.dart';

/// Карточка заявки: игрок, очки, дата, автор, статус, комментарии.
class RequestTile extends StatelessWidget {
  const RequestTile({
    super.key,
    required this.request,
    this.actions = const [],
    this.leading,
    this.onTap,
    this.showStatus = true,
  });

  final PointRequest request;
  final List<Widget> actions;
  final Widget? leading;
  final VoidCallback? onTap;
  final bool showStatus;

  @override
  Widget build(BuildContext context) {
    final r = request;
    final positive = r.points >= 0;
    return NaCard(
      margin: const EdgeInsets.only(bottom: 10),
      padding: const EdgeInsets.fromLTRB(14, 12, 14, 10),
      onTap: onTap,
      borderColor: r.isPending ? AppColors.warning.fade(0.35) : null,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              if (leading != null) ...[leading!, const SizedBox(width: 8)],
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.memberNickname,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text(
                      'за ${formatDate(r.earnedOn)} · от ${r.submittedByName}',
                      style: const TextStyle(color: AppColors.textSecondary, fontSize: 12),
                    ),
                  ],
                ),
              ),
              PointsText(r.points, signed: true, size: 20, color: positive ? AppColors.success : AppColors.danger),
            ],
          ),
          if (r.isCorrection)
            const Padding(
              padding: EdgeInsets.only(top: 6),
              child: Pill('корректировка', color: AppColors.purpleSoft, icon: Icons.tune),
            ),
          if (r.comment != null) ...[
            const SizedBox(height: 6),
            Text('«${r.comment}»', style: const TextStyle(color: AppColors.silver, fontStyle: FontStyle.italic)),
          ],
          if (r.reviewComment != null) ...[
            const SizedBox(height: 6),
            Text('Ответ: ${r.reviewComment}', style: TextStyle(color: r.status.color, fontSize: 13)),
          ],
          const SizedBox(height: 8),
          Row(
            children: [
              if (showStatus) Pill(r.status.label, color: r.status.color, icon: r.status.icon),
              const SizedBox(width: 8),
              Expanded(
                child: Text(
                  r.reviewedAt != null
                      ? '${r.reviewedByName ?? ''} · ${formatDateTime(r.reviewedAt)}'
                      : 'отправлено ${formatAgo(r.submittedAt)}',
                  textAlign: TextAlign.right,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: const TextStyle(color: AppColors.textSecondary, fontSize: 11),
                ),
              ),
            ],
          ),
          if (actions.isNotEmpty) ...[
            const SizedBox(height: 8),
            Wrap(alignment: WrapAlignment.end, spacing: 8, runSpacing: 6, children: actions),
          ],
        ],
      ),
    );
  }
}
