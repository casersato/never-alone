import 'package:flutter/foundation.dart';
import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/session/session_controller.dart';
import 'core/session/session_scope.dart';
import 'core/theme/app_colors.dart';
import 'core/theme/app_theme.dart';
import 'core/widgets/messages.dart';
import 'features/auth/ui/auth_gate.dart';

class NeverAloneApp extends StatelessWidget {
  const NeverAloneApp({super.key, required this.session});

  final SessionController session;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'NEVER ALONE',
      debugShowCheckedModeBanner: false,
      theme: AppTheme.dark(),
      darkTheme: AppTheme.dark(),
      themeMode: ThemeMode.dark,
      locale: const Locale('ru'),
      supportedLocales: const [Locale('ru'), Locale('en')],
      localizationsDelegates: const [
        GlobalMaterialLocalizations.delegate,
        GlobalWidgetsLocalizations.delegate,
        GlobalCupertinoLocalizations.delegate,
      ],
      scaffoldMessengerKey: scaffoldMessengerKey,
      navigatorKey: navigatorKey,
      builder: (context, child) {
        final app = SessionScope(controller: session, child: child ?? const SizedBox.shrink());
        if (!kIsWeb) return app;
        // Браузер на компьютере: колонка шириной с планшет по центру экрана.
        return ColoredBox(
          color: AppColors.bg,
          child: Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 720),
              child: LayoutBuilder(
                builder: (ctx, box) => MediaQuery(
                  data: MediaQuery.of(ctx).copyWith(size: Size(box.maxWidth, box.maxHeight)),
                  child: app,
                ),
              ),
            ),
          ),
        );
      },
      home: const AuthGate(),
    );
  }
}
