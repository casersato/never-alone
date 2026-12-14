import 'dart:async';

import 'package:flutter/widgets.dart';
import 'package:supabase_flutter/supabase_flutter.dart';

import '../../features/auth/data/auth_repository.dart';
import '../../features/notifications/push/push_service.dart';
import '../backend/backend.dart';
import '../config/app_config.dart';
import '../errors/app_exception.dart';
import '../models/enums.dart';
import '../models/my_context.dart';
import '../realtime/realtime_service.dart';
import '../utils/json_utils.dart';
import '../widgets/messages.dart';
import 'app_counters.dart';

/// Состояние входа и права текущего пользователя. Все проверки прав в UI —
/// только для удобства; настоящие проверки выполняет сервер.
class SessionController extends ChangeNotifier with WidgetsBindingObserver {
  SessionController(this._config);

  AppConfig _config;
  StreamSubscription<AuthState>? _authSub;
  String? _uid;
  MyContext? _context;
  String? _error;
  bool _loading = false;
  RealtimeService? _realtime;
  bool _observing = false;

  final AppCounters counters = AppCounters();

  /// Увеличивается при любом изменении данных на сервере — экраны перезагружаются.
  final ValueNotifier<int> dataVersion = ValueNotifier<int>(0);

  AppConfig get config => _config;
  bool get isConfigured => Backend.isInitialized;
  User? get user => Backend.isInitialized ? Backend.client.auth.currentUser : null;
  MyContext? get context => _context;
  String? get error => _error;
  bool get loading => _loading;

  GuildRole? get role => _context?.role;
  bool get isActive => _context?.isActive ?? false;
  bool get isSuspended => _context?.isSuspended ?? false;
  bool get isLeader => isActive && role == GuildRole.leader;
  bool get isDeputy => isActive && role == GuildRole.deputy;
  bool get canSubmitPoints => isActive && (role?.isStaff ?? false);
  bool get canSeeAll => isActive && (role == GuildRole.leader || role == GuildRole.deputy);
  bool get canManage => isLeader;
  GuildSettings get settings => _context?.settings ?? GuildSettings.defaults;
  String? get memberId => _context?.memberId;

  void start() {
    if (!Backend.isInitialized) return;
    if (!_observing) {
      WidgetsBinding.instance.addObserver(this);
      _observing = true;
    }
    _authSub?.cancel();
    _authSub = Backend.client.auth.onAuthStateChange.listen(_onAuth, onError: (Object _) {});
    final current = user;
    if (current != null && current.id != _uid) {
      _uid = current.id;
      _afterLogin();
    }
  }

  Future<void> configure(AppConfig config) async {
    await Backend.init(config);
    _config = config;
    start();
    notifyListeners();
  }

  void _onAuth(AuthState state) {
    final uid = state.session?.user.id;
    if (uid == null) {
      if (_uid != null) _clear();
      return;
    }
    if (uid != _uid) {
      _uid = uid;
      _afterLogin();
    }
  }

  Future<void> _afterLogin() async {
    _context = null;
    _error = null;
    notifyListeners();
    await refresh();
    final uid = _uid;
    if (uid == null) return;
    await _realtime?.dispose();
    _realtime = RealtimeService(userId: uid, onDataChanged: _bump, onNotification: _onNotification)..start();
    unawaited(PushService.instance.registerForUser());
  }

  Future<void> refresh({bool silent = false}) async {
    if (user == null) return;
    if (!silent) {
      _loading = true;
      notifyListeners();
    }
    try {
      _context = await const AuthRepository().getMyContext();
      _error = null;
    } catch (e) {
      if (_context == null) _error = AppException.from(e).message;
    } finally {
      _loading = false;
      notifyListeners();
    }
  }

  void _onNotification(Map<String, dynamic> record) {
    final type = asString(record['type']);
    counters.incrementUnread();
    AppMessages.banner(asString(record['title'], 'NEVER ALONE'), asString(record['body']));
    const accessTypes = {
      'access_approved',
      'access_rejected',
      'access_revoked',
      'role_changed',
      'member_suspended',
      'member_unsuspended',
      'member_excluded',
      'member_restored',
    };
    if (accessTypes.contains(type)) {
      refresh(silent: true);
    }
  }

  void _bump() => dataVersion.value++;

  /// Принудительно обновить все экраны.
  void notifyDataChanged() => _bump();

  Future<void> signOut() async {
    await PushService.instance.unregister();
    await const AuthRepository().signOut();
    _clear();
  }

  void _clear() {
    _realtime?.dispose();
    _realtime = null;
    _uid = null;
    _context = null;
    _error = null;
    counters.reset();
    notifyListeners();
  }

  @override
  void didChangeAppLifecycleState(AppLifecycleState state) {
    if (state == AppLifecycleState.resumed && user != null) {
      refresh(silent: true);
      _bump();
    }
  }

  @override
  void dispose() {
    if (_observing) WidgetsBinding.instance.removeObserver(this);
    _authSub?.cancel();
    _realtime?.dispose();
    counters.dispose();
    dataVersion.dispose();
    super.dispose();
  }
}
