import 'package:flutter/material.dart';

import '../../../core/session/session_controller.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../approvals/ui/approvals_tab.dart';
import 'requests_list.dart';
import 'submit_points_form.dart';

enum PointsSection {
  approvals('На одобрении'),
  submit('Начислить'),
  requests('Мои заявки'),
  all('Все заявки');

  const PointsSection(this.label);

  final String label;
}

/// Раздел «Начисление очков»: заявки, одобрение (лидер), история.
class PointsHubScreen extends StatelessWidget {
  const PointsHubScreen({super.key, this.initialSection});

  final PointsSection? initialSection;

  List<PointsSection> _sections(SessionController s) {
    if (s.isLeader) return const [PointsSection.approvals, PointsSection.submit, PointsSection.all];
    if (s.isDeputy) return const [PointsSection.submit, PointsSection.requests, PointsSection.all];
    if (s.canSubmitPoints) return const [PointsSection.submit, PointsSection.requests];
    return const [PointsSection.all];
  }

  Widget _page(PointsSection section) {
    switch (section) {
      case PointsSection.approvals:
        return const ApprovalsTab();
      case PointsSection.submit:
        return const SingleChildScrollView(
          padding: EdgeInsets.fromLTRB(16, 16, 16, 32),
          child: SubmitPointsForm(),
        );
      case PointsSection.requests:
        return const RequestsList(onlyMine: true);
      case PointsSection.all:
        return const RequestsList(onlyMine: false);
    }
  }

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    final sections = _sections(s);
    final initial = initialSection != null && sections.contains(initialSection) ? sections.indexOf(initialSection!) : 0;
    return DefaultTabController(
      key: ValueKey(sections.length),
      length: sections.length,
      initialIndex: initial,
      child: Scaffold(
        appBar: naAppBar(
          'Начисление очков',
          bottom: TabBar(
            isScrollable: sections.length > 3,
            indicatorColor: AppColors.purple,
            labelColor: AppColors.ice,
            unselectedLabelColor: AppColors.textSecondary,
            dividerColor: AppColors.border,
            tabs: [
              for (final sec in sections)
                Tab(
                  child: sec == PointsSection.approvals
                      ? ListenableBuilder(
                          listenable: s.counters,
                          builder: (context, _) => Badge(
                            isLabelVisible: s.counters.pendingRequests > 0,
                            label: Text('${s.counters.pendingRequests}'),
                            backgroundColor: AppColors.purple,
                            child: Padding(
                              padding: const EdgeInsets.only(right: 10),
                              child: Text(sec.label),
                            ),
                          ),
                        )
                      : Text(sec.label),
                ),
            ],
          ),
        ),
        body: TabBarView(children: [for (final sec in sections) _page(sec)]),
      ),
    );
  }
}
