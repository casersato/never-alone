import 'package:flutter/widgets.dart';

import 'session_scope.dart';

/// Экран автоматически перезагружается, когда данные изменились на сервере
/// (realtime) или пользователь вернулся в приложение.
mixin DataReloadMixin<T extends StatefulWidget> on State<T> {
  ValueNotifier<int>? _dataVersion;

  void onDataChanged();

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    final version = SessionScope.read(context).dataVersion;
    if (!identical(version, _dataVersion)) {
      _dataVersion?.removeListener(_handleDataChanged);
      _dataVersion = version..addListener(_handleDataChanged);
    }
  }

  void _handleDataChanged() {
    if (mounted) onDataChanged();
  }

  @override
  void dispose() {
    _dataVersion?.removeListener(_handleDataChanged);
    super.dispose();
  }
}
