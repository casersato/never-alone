import 'package:flutter/material.dart';

import '../../../core/models/enums.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../data/reward_models.dart';
import '../data/rewards_repository.dart';

class RewardTile extends StatelessWidget {
  const RewardTile({super.key, required this.reward, this.canManage = false, this.onChanged, this.onTap});

  final Reward reward;
  final bool canManage;
  final VoidCallback? onChanged;
  final VoidCallback? onTap;

  Future<void> _issue(BuildContext context) async {
    final note = await textInputDialog(
      context,
      title: 'Награда выдана?',
      label: 'Примечание (необязательно)',
      message: '${reward.type.label} для ${reward.nickname} за ${reward.periodTitle.toLowerCase()}. '
          'Отметьте, только когда ваучер действительно выдан в игре.',
      confirmText: 'Отметить выданной',
    );
    if (note == null) return;
    try {
      await const RewardsRepository().markIssued(reward.id, note: note.isEmpty ? null : note);
      AppMessages.success('Награда отмечена выданной');
      onChanged?.call();
    } catch (e) {
      AppMessages.error(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final r = reward;
    return NaCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.start,
        children: [
          Row(
            children: [
              Container(
                width: 44,
                height: 44,
                decoration: BoxDecoration(
                  color: r.type.color.fade(0.15),
                  borderRadius: BorderRadius.circular(12),
                  border: Border.all(color: r.type.color.fade(0.5)),
                ),
                child: Icon(Icons.confirmation_num, color: r.type.color),
              ),
              const SizedBox(width: 12),
              Expanded(
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    Text(r.nickname, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 16)),
                    Text('${r.type.label} · ${r.periodTitle}',
                        style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
                  ],
                ),
              ),
              Pill(r.status.label, color: r.status.color),
            ],
          ),
          const SizedBox(height: 8),
          Text(
            [
              formatPoints(r.points),
              'утверждена ${formatDate(r.approvedAt)}',
              if (r.issuedAt != null) 'выдана ${formatDate(r.issuedAt)}',
            ].join(' · '),
            style: const TextStyle(color: AppColors.silver, fontSize: 12),
          ),
          if (r.note != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('«${r.note}»', style: const TextStyle(color: AppColors.textSecondary, fontSize: 12)),
            ),
          if (r.cancelledReason != null)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Text('Отменена: ${r.cancelledReason}', style: const TextStyle(color: AppColors.danger, fontSize: 12)),
            ),
          if (canManage && r.status == RewardStatus.approved) ...[
            const SizedBox(height: 10),
            SizedBox(
              width: double.infinity,
              child: FilledButton.icon(
                onPressed: () => _issue(context),
                style: FilledButton.styleFrom(backgroundColor: AppColors.success, foregroundColor: Colors.black),
                icon: const Icon(Icons.redeem),
                label: const Text('Отметить выданной'),
              ),
            ),
          ],
        ],
      ),
    );
  }
}

class PeriodCard extends StatelessWidget {
  const PeriodCard({super.key, required this.period, this.onTap});

  final PeriodResult period;
  final VoidCallback? onTap;

  @override
  Widget build(BuildContext context) {
    final p = period;
    final color = p.type == PeriodType.week ? RewardType.weeklyVoucher.color : RewardType.monthlyVoucher.color;
    final candidates = p.candidates.map((c) => c.nickname).join(', ');
    return NaCard(
      margin: const EdgeInsets.only(bottom: 10),
      onTap: onTap,
      borderColor: p.awaitingDecision ? AppColors.purple.fade(0.6) : null,
      child: Row(
        children: [
          Icon(p.awaitingDecision ? Icons.hourglass_top : Icons.emoji_events,
              color: p.awaitingDecision ? AppColors.purpleSoft : color, size: 30),
          const SizedBox(width: 12),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(p.title, style: const TextStyle(fontWeight: FontWeight.w800, fontSize: 15)),
                const SizedBox(height: 2),
                Text(p.statusText,
                    style: TextStyle(
                        color: p.awaitingDecision ? AppColors.purpleSoft : AppColors.textSecondary, fontSize: 12)),
                const SizedBox(height: 4),
                if (p.winnerNickname != null)
                  Text('🏆 ${p.winnerNickname} — ${formatPoints(p.topPoints)}',
                      style: const TextStyle(fontWeight: FontWeight.w700))
                else if (p.awaitingDecision && candidates.isNotEmpty)
                  Text('${p.isTie ? 'Ничья' : 'Лидирует'}: $candidates — ${formatPoints(p.topPoints)}',
                      style: const TextStyle(fontWeight: FontWeight.w600)),
              ],
            ),
          ),
          const Icon(Icons.chevron_right, color: AppColors.silverDim),
        ],
      ),
    );
  }
}
