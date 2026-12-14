import 'package:flutter/material.dart';

import '../../../core/config/app_config.dart';
import '../../../core/session/session_scope.dart';
import '../../../core/theme/app_colors.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/messages.dart';

/// Показывается, только если адрес Supabase не был вшит при сборке.
class ServerSetupScreen extends StatefulWidget {
  const ServerSetupScreen({super.key});

  @override
  State<ServerSetupScreen> createState() => _ServerSetupScreenState();
}

class _ServerSetupScreenState extends State<ServerSetupScreen> {
  final _formKey = GlobalKey<FormState>();
  final _url = TextEditingController();
  final _key = TextEditingController();
  bool _busy = false;

  @override
  void dispose() {
    _url.dispose();
    _key.dispose();
    super.dispose();
  }

  Future<void> _save() async {
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    final session = SessionScope.read(context);
    try {
      final config = await AppConfig.save(_url.text, _key.text);
      await session.configure(config);
    } catch (e) {
      AppMessages.error(e);
      if (mounted) setState(() => _busy = false);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(24),
            child: Form(
              key: _formKey,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  const Center(child: Emblem(size: 120)),
                  const SizedBox(height: 16),
                  const Text('Подключение к серверу',
                      textAlign: TextAlign.center, style: TextStyle(fontSize: 22, fontWeight: FontWeight.w900)),
                  const SizedBox(height: 8),
                  const Text(
                    'Эта сборка без вшитого адреса базы. Введите данные проекта Supabase '
                    '(Project Settings → API). Нужен только публичный anon / publishable ключ.',
                    textAlign: TextAlign.center,
                    style: TextStyle(color: AppColors.textSecondary),
                  ),
                  const SizedBox(height: 24),
                  TextFormField(
                    controller: _url,
                    keyboardType: TextInputType.url,
                    decoration: naInput('Project URL', hint: 'https://xxxx.supabase.co', icon: Icons.link),
                    validator: (v) {
                      final url = AppConfig.normalizeUrl(v ?? '');
                      final uri = Uri.tryParse(url);
                      if (url.isEmpty || uri == null || uri.host.isEmpty) return 'Введите адрес проекта';
                      return null;
                    },
                  ),
                  const SizedBox(height: 14),
                  TextFormField(
                    controller: _key,
                    maxLines: 3,
                    minLines: 1,
                    decoration: naInput('anon / publishable key', icon: Icons.key),
                    validator: (v) {
                      final key = (v ?? '').trim();
                      if (key.length < 20) return 'Вставьте ключ полностью';
                      if (key.startsWith('sb_secret_') || key.contains('service_role')) {
                        return 'Это секретный ключ! Нужен публичный anon / publishable';
                      }
                      return null;
                    },
                  ),
                  const SizedBox(height: 24),
                  FilledButton(
                    onPressed: _busy ? null : _save,
                    child: _busy
                        ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                        : const Text('Подключиться'),
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
