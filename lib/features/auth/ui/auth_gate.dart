import 'package:flutter/material.dart';

import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../dashboard/ui/home_shell.dart';
import 'login_screen.dart';
import 'pending_screen.dart';
import 'server_setup_screen.dart';

/// Выбирает экран по состоянию: нет сервера → вход → ожидание → приложение.
class AuthGate extends StatelessWidget {
  const AuthGate({super.key});

  @override
  Widget build(BuildContext context) {
    final s = SessionScope.of(context);
    if (!s.isConfigured) return const ServerSetupScreen();
    final user = s.user;
    if (user == null) return const LoginScreen();
    final ctx = s.context;
    if (ctx == null) {
      if (s.error != null) {
        return Scaffold(
          body: SafeArea(
            child: Column(
              children: [
                Expanded(child: ErrorView(message: s.error!, onRetry: () => s.refresh())),
                TextButton.icon(onPressed: s.signOut, icon: const Icon(Icons.logout), label: const Text('Выйти')),
                const SizedBox(height: 16),
              ],
            ),
          ),
        );
      }
      return const _Splash();
    }
    if (ctx.hasGuildAccess) return HomeShell(key: ValueKey(user.id));
    return const PendingScreen();
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    return const Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Emblem(size: 140),
            SizedBox(height: 24),
            SizedBox(width: 28, height: 28, child: CircularProgressIndicator(strokeWidth: 3)),
            SizedBox(height: 12),
            Text('Загрузка…', style: TextStyle(color: AppColors.textSecondary)),
          ],
        ),
      ),
    );
  }
}
