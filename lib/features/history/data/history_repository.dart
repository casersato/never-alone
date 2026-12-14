import 'package:flutter/material.dart';

import '../../../core/backend/backend.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/utils/json_utils.dart';

class AuditEntry {
  const AuditEntry({
    required this.id,
    required this.createdAt,
    required this.actorName,
    required this.action,
    required this.entityType,
    required this.summary,
    required this.details,
  });

  factory AuditEntry.fromJson(Map<String, dynamic> j) => AuditEntry(
        id: asInt(j['id']),
        createdAt: asTimestamp(j['created_at']),
        actorName: asString(j['actor_name'], 'Система'),
        action: asString(j['action']),
        entityType: asString(j['entity_type']),
        summary: asString(j['summary']),
        details: asMap(j['details']),
      );

  final int id;
  final DateTime? createdAt;
  final String actorName;
  final String action;
  final String entityType;
  final String summary;
  final Map<String, dynamic> details;

  String get actionLabel => switch (action) {
        'points_submitted' => 'Заявка на очки',
        'points_approved' => 'Одобрение',
        'points_rejected' => 'Отклонение',
        'points_cancelled' => 'Отмена заявки',
        'points_edited' => 'Исправление заявки',
        'points_corrected' => 'Корректировка очков',
        'member_added' => 'Новый участник',
        'member_updated' => 'Исправление данных',
        'member_excluded' => 'Исключение',
        'member_restored' => 'Возвращение',
        'member_suspended' => 'Блокировка',
        'member_unsuspended' => 'Разблокировка',
        'members_imported' => 'Импорт из Excel',
        'role_changed' => 'Смена должности',
        'leadership_transferred' => 'Передача лидерства',
        'leader_assigned' => 'Назначен лидер',
        'access_approved' => 'Доступ подтверждён',
        'access_rejected' => 'Доступ отклонён',
        'access_revoked' => 'Аккаунт отвязан',
        'period_closed' => 'Итоги периода',
        'period_finalized' => 'Утверждение итогов',
        'reward_approved' => 'Награда утверждена',
        'reward_issued' => 'Награда выдана',
        'reward_cancelled' => 'Награда отменена',
        'settings_changed' => 'Настройки',
        _ => action,
      };

  IconData get icon {
    if (action.startsWith('points_approved')) return Icons.check_circle;
    if (action.startsWith('points_rejected')) return Icons.cancel;
    if (action.startsWith('points')) return Icons.bolt;
    if (action.startsWith('reward')) return Icons.card_giftcard;
    if (action.startsWith('period')) return Icons.emoji_events;
    if (action.startsWith('role') || action.startsWith('leader')) return Icons.military_tech;
    if (action.startsWith('access')) return Icons.key;
    if (action.startsWith('settings')) return Icons.settings;
    if (action == 'member_excluded') return Icons.person_remove;
    if (action.startsWith('member')) return Icons.person;
    return Icons.history;
  }

  Color get color {
    if (action == 'points_approved' || action == 'reward_issued' || action == 'access_approved') return AppColors.success;
    if (action == 'points_rejected' || action == 'member_excluded' || action.endsWith('cancelled')) return AppColors.danger;
    if (action.startsWith('reward') || action.startsWith('period')) return AppColors.gold;
    if (action.startsWith('role') || action.startsWith('leader')) return AppColors.purpleSoft;
    return AppColors.silver;
  }
}

class HistoryRepository {
  const HistoryRepository();

  Future<List<AuditEntry>> auditLog({String? actionPrefix, int limit = 60, int? beforeId}) async {
    final rows = await Backend.rpcList('list_audit_log', {
      'p_action': actionPrefix,
      'p_limit': limit,
      'p_before_id': beforeId,
    });
    return rows.map(AuditEntry.fromJson).toList();
  }
}
