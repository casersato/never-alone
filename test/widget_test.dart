import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:never_alone/core/models/enums.dart';
import 'package:never_alone/core/theme/app_theme.dart';
import 'package:never_alone/core/widgets/common.dart';
import 'package:never_alone/features/auth/ui/login_screen.dart';
import 'package:never_alone/features/dashboard/ui/top10_card.dart';
import 'package:never_alone/features/rankings/data/ranking_models.dart';
import 'package:never_alone/features/rankings/ui/ranking_widgets.dart';
import 'package:never_alone/features/rewards/data/reward_models.dart';

Widget _wrap(Widget child) => MaterialApp(theme: AppTheme.dark(), home: Scaffold(body: child));

void main() {
  testWidgets('экран входа: название, вход и регистрация', (tester) async {
    await tester.pumpWidget(MaterialApp(theme: AppTheme.dark(), home: const LoginScreen()));
    expect(find.text('NEVER ALONE'), findsOneWidget);
    expect(find.text('Войти'), findsOneWidget);
    await tester.tap(find.text('Регистрация'));
    await tester.pumpAndSettle();
    expect(find.text('Создать аккаунт'), findsOneWidget);
    expect(find.text('Игровой ID'), findsOneWidget);
  });

  testWidgets('ТОП-10: места, ничья, пустое состояние', (tester) async {
    await tester.pumpWidget(_wrap(Top10Card(
      rows: const [
        {'place': 1, 'member_id': 'a', 'nickname': 'Alpha', 'role': 'leader', 'points': 5000, 'is_tie': true},
        {'place': 1, 'member_id': 'b', 'nickname': 'Beta', 'role': 'member', 'points': 5000, 'is_tie': true},
        {'place': 3, 'member_id': 'c', 'nickname': 'Gamma', 'role': 'officer', 'points': 1200, 'is_tie': false},
      ],
      emptyText: 'Пусто',
      onMore: () {},
    )));
    expect(find.text('Alpha'), findsOneWidget);
    expect(find.text('ничья'), findsNWidgets(2));
    expect(find.text('Весь рейтинг →'), findsOneWidget);

    await tester.pumpWidget(_wrap(const Top10Card(rows: [], emptyText: 'Пока нет очков')));
    expect(find.text('Пока нет очков'), findsOneWidget);
  });

  testWidgets('строка рейтинга и пьедестал', (tester) async {
    final rows = [
      for (var i = 0; i < 4; i++)
        RankingRow.fromJson({
          'place': i + 1,
          'member_id': '$i',
          'nickname': 'Player$i',
          'game_id': '100000000$i',
          'role': i == 0 ? 'leader' : 'member',
          'status': i == 3 ? 'suspended' : 'active',
          'points': 4000 - i * 1000,
          'is_tie': false,
          'below_min': i >= 2,
        }),
    ];
    await tester.pumpWidget(_wrap(ListView(children: [
      Podium(rows: rows.take(3).toList(), onTap: (_) {}),
      RankingTile(row: rows[3], showActivity: true),
    ])));
    expect(find.text('Player0'), findsOneWidget);
    expect(find.text('ниже минимума активности'), findsOneWidget);
    expect(find.textContaining('Заблокирован'), findsOneWidget);
  });

  test('итоги периода: статусы', () {
    final pending = PeriodResult.fromJson({
      'id': 'p',
      'period_type': 'week',
      'period_start': '2026-12-07',
      'period_end': '2026-12-13',
      'status': 'pending_review',
      'top_points': 5000,
      'is_tie': true,
      'candidates': [
        {'member_id': 'a', 'nickname': 'A', 'points': 5000},
        {'member_id': 'b', 'nickname': 'B', 'points': 5000},
      ],
    });
    expect(pending.awaitingDecision, isTrue);
    expect(pending.statusText, contains('Ничья'));
    expect(pending.title, 'Неделя 07.12 – 13.12.2026');

    final done = PeriodResult.fromJson({
      'id': 'q',
      'period_type': 'month',
      'period_start': '2026-11-01',
      'status': 'finalized',
      'no_award': true,
      'auto_closed': true,
    });
    expect(done.statusText, 'Нет очков за период');
    expect(done.title, 'Ноябрь 2026');
  });

  testWidgets('значки должностей', (tester) async {
    await tester.pumpWidget(_wrap(const Row(children: [RoleBadge(GuildRole.leader), PlaceBadge(1)])));
    expect(find.text('Лидер'), findsOneWidget);
    expect(find.text('1'), findsOneWidget);
  });
}
