import 'package:flutter/material.dart';

import '../../../core/errors/app_exception.dart';
import '../../../core/models/enums.dart';
import '../../../core/session/data_reload.dart';
import '../../../core/utils/nav.dart';
import '../../../core/widgets/common.dart';
import '../data/reward_models.dart';
import '../data/rewards_repository.dart';
import 'period_screen.dart';
import 'reward_widgets.dart';

/// Архив: все завершённые недели и месяцы с победителями.
class ArchiveScreen extends StatefulWidget {
  const ArchiveScreen({super.key, this.initialType = PeriodType.week});

  final PeriodType initialType;

  @override
  State<ArchiveScreen> createState() => _ArchiveScreenState();
}

class _ArchiveScreenState extends State<ArchiveScreen> with DataReloadMixin {
  late PeriodType _type = widget.initialType;
  List<PeriodResult>? _items;
  Object? _error;

  @override
  void initState() {
    super.initState();
    _load();
  }

  @override
  void onDataChanged() => _load();

  Future<void> _load() async {
    final type = _type;
    try {
      final list = await const RewardsRepository().periods(type: type.name, limit: 200);
      if (!mounted || type != _type) return;
      setState(() {
        _items = list;
        _error = null;
      });
    } catch (e) {
      if (mounted) setState(() => _error = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final items = _items;
    return Scaffold(
      appBar: naAppBar('Архив итогов'),
      body: Column(
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(16, 4, 16, 8),
            child: SizedBox(
              width: double.infinity,
              child: SegmentedButton<PeriodType>(
                segments: const [
                  ButtonSegment(value: PeriodType.week, label: Text('Недели')),
                  ButtonSegment(value: PeriodType.month, label: Text('Месяцы')),
                ],
                selected: {_type},
                showSelectedIcon: false,
                onSelectionChanged: (s) {
                  setState(() {
                    _type = s.first;
                    _items = null;
                  });
                  _load();
                },
              ),
            ),
          ),
          Expanded(
            child: items == null
                ? (_error != null
                    ? ErrorView(message: AppException.from(_error!).message, onRetry: _load)
                    : const LoadingView())
                : RefreshIndicator(
                    onRefresh: _load,
                    child: items.isEmpty
                        ? ListView(children: const [
                            EmptyView(
                              text: 'Архив пуст. Итоги появятся после окончания первой недели или месяца.',
                              icon: Icons.inventory_2_outlined,
                            ),
                          ])
                        : ListView.builder(
                            padding: const EdgeInsets.fromLTRB(16, 4, 16, 24),
                            itemCount: items.length,
                            itemBuilder: (context, i) => PeriodCard(
                              period: items[i],
                              onTap: () => pushPage(context, PeriodScreen(periodId: items[i].id)),
                            ),
                          ),
                  ),
          ),
        ],
      ),
    );
  }
}
