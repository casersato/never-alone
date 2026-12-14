import 'package:flutter/material.dart';

import '../theme/app_colors.dart';

enum GuildRole {
  leader,
  deputy,
  officer,
  member;

  static GuildRole? tryParse(Object? v) {
    for (final r in GuildRole.values) {
      if (r.name == v) return r;
    }
    return null;
  }

  static GuildRole parse(Object? v) => tryParse(v) ?? GuildRole.member;

  String get label => switch (this) {
        GuildRole.leader => 'Лидер',
        GuildRole.deputy => 'Заместитель',
        GuildRole.officer => 'Офицер',
        GuildRole.member => 'Участник',
      };

  bool get isStaff => this != GuildRole.member;

  Color get color => switch (this) {
        GuildRole.leader => AppColors.purpleSoft,
        GuildRole.deputy => const Color(0xFF7DB3FF),
        GuildRole.officer => AppColors.silver,
        GuildRole.member => AppColors.textSecondary,
      };

  IconData get icon => switch (this) {
        GuildRole.leader => Icons.workspace_premium,
        GuildRole.deputy => Icons.shield,
        GuildRole.officer => Icons.military_tech,
        GuildRole.member => Icons.person,
      };
}

enum MemberStatus {
  active,
  suspended,
  excluded;

  static MemberStatus parse(Object? v) {
    for (final s in MemberStatus.values) {
      if (s.name == v) return s;
    }
    return MemberStatus.active;
  }

  String get label => switch (this) {
        MemberStatus.active => 'Активен',
        MemberStatus.suspended => 'Заблокирован',
        MemberStatus.excluded => 'Исключён',
      };

  Color get color => switch (this) {
        MemberStatus.active => AppColors.success,
        MemberStatus.suspended => AppColors.warning,
        MemberStatus.excluded => AppColors.danger,
      };
}

enum RequestStatus {
  pending,
  approved,
  rejected,
  cancelled;

  static RequestStatus parse(Object? v) {
    for (final s in RequestStatus.values) {
      if (s.name == v) return s;
    }
    return RequestStatus.pending;
  }

  String get label => switch (this) {
        RequestStatus.pending => 'На одобрении',
        RequestStatus.approved => 'Одобрена',
        RequestStatus.rejected => 'Отклонена',
        RequestStatus.cancelled => 'Отменена',
      };

  Color get color => switch (this) {
        RequestStatus.pending => AppColors.warning,
        RequestStatus.approved => AppColors.success,
        RequestStatus.rejected => AppColors.danger,
        RequestStatus.cancelled => AppColors.textSecondary,
      };

  IconData get icon => switch (this) {
        RequestStatus.pending => Icons.hourglass_top,
        RequestStatus.approved => Icons.check_circle,
        RequestStatus.rejected => Icons.cancel,
        RequestStatus.cancelled => Icons.remove_circle_outline,
      };
}

enum PeriodType {
  week,
  month;

  static PeriodType parse(Object? v) => v == 'month' ? PeriodType.month : PeriodType.week;

  String get label => this == PeriodType.week ? 'Неделя' : 'Месяц';

  String get labelPlural => this == PeriodType.week ? 'Недели' : 'Месяцы';
}

enum RewardType {
  weeklyVoucher('weekly_voucher', 'Недельный ваучер'),
  monthlyVoucher('monthly_voucher', 'Месячный ваучер');

  const RewardType(this.value, this.label);

  final String value;
  final String label;

  static RewardType parse(Object? v) => v == 'monthly_voucher' ? RewardType.monthlyVoucher : RewardType.weeklyVoucher;

  PeriodType get periodType => this == RewardType.weeklyVoucher ? PeriodType.week : PeriodType.month;

  Color get color => this == RewardType.weeklyVoucher ? const Color(0xFF7DB3FF) : AppColors.gold;
}

enum RewardStatus {
  approved,
  issued,
  cancelled;

  static RewardStatus parse(Object? v) {
    for (final s in RewardStatus.values) {
      if (s.name == v) return s;
    }
    return RewardStatus.approved;
  }

  String get label => switch (this) {
        RewardStatus.approved => 'Ждёт выдачи',
        RewardStatus.issued => 'Выдана',
        RewardStatus.cancelled => 'Отменена',
      };

  Color get color => switch (this) {
        RewardStatus.approved => AppColors.warning,
        RewardStatus.issued => AppColors.success,
        RewardStatus.cancelled => AppColors.textSecondary,
      };
}
