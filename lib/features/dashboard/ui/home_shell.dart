import 'package:flutter/material.dart';

import '../../../core/session/session_controller.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../members/ui/members_screen.dart';
import '../../points/ui/points_hub_screen.dart';
import '../../rankings/data/ranking_models.dart';
import '../../rankings/ui/rankings_screen.dart';
import '../../rewards/ui/rewards_screen.dart';
import 'dashboard_screen.dart';

enum HomeTab { dashboard, rankings, points, members, rewards }

/// Позволяет переключать вкладки нижнего меню из любого экрана внутри.
class HomeShellScope extends InheritedWidget {
  const HomeShellScope({super.key, required this.goTo, required super.child});

  final void Function(HomeTab tab, {RankingPeriod? period}) goTo;

  static HomeShellScope? maybeOf(BuildContext context) =>
      context.getInheritedWidgetOfExactType<HomeShellScope>();

  @override
  bool updateShouldNotify(HomeShellScope oldWidget) => false;
}

class HomeShell extends StatefulWidget {
  const HomeShell({super.key});

  @override
  State<HomeShell> createState() => _HomeShellState();
}

class _HomeShellState extends State<HomeShell> {
  HomeTab _tab = HomeTab.dashboard;
  final ValueNotifier<RankingPeriod> _rankingPeriod = ValueNotifier<RankingPeriod>(RankingPeriod.week);

  @override
  void dispose() {
    _rankingPeriod.dispose();
    super.dispose();
  }

  List<HomeTab> _tabsFor(SessionController s) => [
        HomeTab.dashboard,
        HomeTab.rankings,
        if (s.canSubmitPoints) HomeTab.points,
        HomeTab.members,
        HomeTab.rewards,
      ];

  Widget _page(HomeTab t) {
    switch (t) {
      case HomeTab.dashboard:
        return const DashboardScreen();
      case HomeTab.rankings:
        return RankingsScreen(periodListenable: _rankingPeriod);
      case HomeTab.points:
        return const PointsHubScreen();
      case HomeTab.members:
        return const MembersScreen();
      case HomeTab.rewards:
        return const RewardsScreen();
    }
  }

  void _goTo(HomeTab tab, {RankingPeriod? period}) {
    if (period != null) _rankingPeriod.value = period;
    setState(() => _tab = tab);
  }

  NavigationDestination _destination(HomeTab t, SessionController s) {
    final c = s.counters;
    final (IconData icon, IconData selected, String label, int badge) = switch (t) {
      HomeTab.dashboard => (Icons.space_dashboard_outlined, Icons.space_dashboard, 'Главная', 0),
      HomeTab.rankings => (Icons.leaderboard_outlined, Icons.leaderboard, 'Рейтинг', 0),
      HomeTab.points => (Icons.bolt_outlined, Icons.bolt, 'Очки', c.pendingRequests),
      HomeTab.members => (Icons.groups_outlined, Icons.groups, 'Участники', s.isLeader ? c.accessRequests : 0),
      HomeTab.rewards => (
          Icons.card_giftcard_outlined,
          Icons.card_giftcard,
          'Награды',
          s.canSeeAll ? c.pendingReviews + c.rewardsToIssue : 0
        ),
    };
    Widget withBadge(IconData i) => Badge(
          isLabelVisible: badge > 0,
          label: Text('$badge'),
          backgroundColor: AppColors.purple,
          child: Icon(i),
        );
    return NavigationDestination(icon: withBadge(icon), selectedIcon: withBadge(selected), label: label);
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final tabs = _tabsFor(s);
    if (!tabs.contains(_tab)) _tab = HomeTab.dashboard;
    final index = tabs.indexOf(_tab);

    return HomeShellScope(
      goTo: _goTo,
      child: Scaffold(
        body: IndexedStack(
          index: index,
          children: [for (final t in tabs) KeyedSubtree(key: ValueKey(t), child: _page(t))],
        ),
        bottomNavigationBar: ListenableBuilder(
          listenable: s.counters,
          builder: (context, _) => DecoratedBox(
            decoration: const BoxDecoration(border: Border(top: BorderSide(color: AppColors.border))),
            child: NavigationBar(
              selectedIndex: index,
              onDestinationSelected: (i) => setState(() => _tab = tabs[i]),
              destinations: [for (final t in tabs) _destination(t, s)],
            ),
          ),
        ),
      ),
    );
  }
}
