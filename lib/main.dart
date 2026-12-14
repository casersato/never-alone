import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'app.dart';
import 'core/backend/backend.dart';
import 'core/config/app_config.dart';
import 'core/session/session_controller.dart';
import 'features/notifications/push/push_service.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  await SystemChrome.setPreferredOrientations([DeviceOrientation.portraitUp]);

  final config = await AppConfig.load();
  if (config.isConfigured) {
    try {
      await Backend.init(config);
    } catch (e) {
      debugPrint('Supabase init failed: $e');
    }
  }
  await PushService.instance.initFirebase();

  final session = SessionController(config)..start();
  runApp(NeverAloneApp(session: session));
}
