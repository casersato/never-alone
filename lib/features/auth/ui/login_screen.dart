import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../../core/theme/app_colors.dart';
import '../../../core/utils/formatters.dart';
import '../../../core/widgets/common.dart';
import '../../../core/widgets/dialogs.dart';
import '../../../core/widgets/messages.dart';
import '../data/auth_repository.dart';

class LoginScreen extends StatefulWidget {
  const LoginScreen({super.key});

  @override
  State<LoginScreen> createState() => _LoginScreenState();
}

class _LoginScreenState extends State<LoginScreen> {
  final _formKey = GlobalKey<FormState>();
  final _email = TextEditingController();
  final _password = TextEditingController();
  final _nickname = TextEditingController();
  final _gameId = TextEditingController();
  bool _register = false;
  bool _busy = false;
  bool _obscure = true;

  static const _repo = AuthRepository();

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _nickname.dispose();
    _gameId.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    FocusScope.of(context).unfocus();
    if (!(_formKey.currentState?.validate() ?? false)) return;
    setState(() => _busy = true);
    try {
      if (_register) {
        final signedIn = await _repo.signUp(
          email: _email.text,
          password: _password.text,
          nickname: _nickname.text,
          gameId: normalizeGameId(_gameId.text),
        );
        if (!signedIn && mounted) {
          await showDialog<void>(
            context: context,
            builder: (ctx) => AlertDialog(
              backgroundColor: AppColors.bgElevated,
              title: const Text('Проверьте почту'),
              content: const Text(
                'Мы отправили письмо для подтверждения email. Откройте ссылку из письма, '
                'затем вернитесь и войдите. После входа лидер подтвердит ваш доступ.',
                style: TextStyle(color: AppColors.textSecondary),
              ),
              actions: [FilledButton(onPressed: () => Navigator.of(ctx).pop(), child: const Text('Понятно'))],
            ),
          );
          if (mounted) setState(() => _register = false);
        }
      } else {
        await _repo.signIn(_email.text, _password.text);
      }
    } catch (e) {
      AppMessages.error(e);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  Future<void> _forgotPassword() async {
    final email = await textInputDialog(
      context,
      title: 'Восстановление пароля',
      label: 'Email',
      initial: _email.text,
      required: true,
      keyboardType: TextInputType.emailAddress,
      confirmText: 'Отправить код',
      message: 'Мы отправим письмо с кодом для смены пароля.',
    );
    if (email == null || email.isEmpty || !mounted) return;
    try {
      await _repo.sendPasswordReset(email);
    } catch (e) {
      AppMessages.error(e);
      return;
    }
    if (!mounted) return;
    final code = await textInputDialog(
      context,
      title: 'Код из письма',
      label: 'Код',
      required: true,
      keyboardType: TextInputType.number,
      inputFormatters: [FilteringTextInputFormatter.digitsOnly],
      maxLength: 10,
      confirmText: 'Далее',
      message: 'Введите код из письма. Если в письме только ссылка — попросите лидера '
          'добавить {{ .Token }} в шаблон письма (см. инструкцию).',
    );
    if (code == null || code.isEmpty || !mounted) return;
    final newPassword = await textInputDialog(
      context,
      title: 'Новый пароль',
      label: 'Пароль (минимум 6 символов)',
      required: true,
      maxLength: 72,
      confirmText: 'Сменить пароль',
    );
    if (newPassword == null || !mounted) return;
    if (newPassword.length < 6) {
      AppMessages.error('Пароль должен быть не короче 6 символов');
      return;
    }
    try {
      await _repo.resetPasswordWithCode(email: email, code: code, newPassword: newPassword);
      AppMessages.success('Пароль изменён, вы вошли в аккаунт');
    } catch (e) {
      AppMessages.error(e);
    }
  }

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: Container(
        decoration: const BoxDecoration(
          gradient: RadialGradient(
            center: Alignment(0, -0.7),
            radius: 1.2,
            colors: [Color(0xFF16233F), AppColors.bg],
          ),
        ),
        child: SafeArea(
          child: Center(
            child: SingleChildScrollView(
              padding: const EdgeInsets.fromLTRB(24, 16, 24, 24),
              child: ConstrainedBox(
                constraints: const BoxConstraints(maxWidth: 460),
                child: Form(
                  key: _formKey,
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      const Center(child: Emblem(size: 150)),
                      const SizedBox(height: 12),
                      const Text(
                        'NEVER ALONE',
                        textAlign: TextAlign.center,
                        style: TextStyle(fontSize: 30, fontWeight: FontWeight.w900, letterSpacing: 5),
                      ),
                      const Text(
                        'Панель управления гильдией',
                        textAlign: TextAlign.center,
                        style: TextStyle(color: AppColors.textSecondary, letterSpacing: 0.5),
                      ),
                      const SizedBox(height: 24),
                      SegmentedButton<bool>(
                        segments: const [
                          ButtonSegment(value: false, label: Text('Вход'), icon: Icon(Icons.login)),
                          ButtonSegment(value: true, label: Text('Регистрация'), icon: Icon(Icons.person_add)),
                        ],
                        selected: {_register},
                        showSelectedIcon: false,
                        onSelectionChanged: (s) => setState(() => _register = s.first),
                      ),
                      const SizedBox(height: 20),
                      TextFormField(
                        controller: _email,
                        keyboardType: TextInputType.emailAddress,
                        autofillHints: const [AutofillHints.email],
                        textInputAction: TextInputAction.next,
                        decoration: naInput('Email', icon: Icons.alternate_email),
                        validator: (v) {
                          final s = (v ?? '').trim();
                          if (!RegExp(r'^[^@\s]+@[^@\s]+\.[^@\s]+$').hasMatch(s)) return 'Введите корректный email';
                          return null;
                        },
                      ),
                      const SizedBox(height: 14),
                      TextFormField(
                        controller: _password,
                        obscureText: _obscure,
                        autofillHints: const [AutofillHints.password],
                        textInputAction: _register ? TextInputAction.next : TextInputAction.done,
                        onFieldSubmitted: (_) => _register ? null : _submit(),
                        decoration: naInput(
                          'Пароль',
                          icon: Icons.lock_outline,
                          suffix: IconButton(
                            icon: Icon(_obscure ? Icons.visibility : Icons.visibility_off, color: AppColors.silverDim),
                            onPressed: () => setState(() => _obscure = !_obscure),
                          ),
                        ),
                        validator: (v) => (v ?? '').length < 6 ? 'Минимум 6 символов' : null,
                      ),
                      if (_register) ...[
                        const SizedBox(height: 14),
                        TextFormField(
                          controller: _nickname,
                          maxLength: 40,
                          textInputAction: TextInputAction.next,
                          decoration: naInput('Никнейм в игре', icon: Icons.badge_outlined),
                          validator: (v) => (v ?? '').trim().isEmpty ? 'Укажите никнейм' : null,
                        ),
                        const SizedBox(height: 6),
                        TextFormField(
                          controller: _gameId,
                          keyboardType: TextInputType.number,
                          inputFormatters: [FilteringTextInputFormatter.digitsOnly],
                          maxLength: 15,
                          decoration: naInput('Игровой ID', icon: Icons.tag, helper: 'Только цифры, 5–15 символов'),
                          validator: (v) => isValidGameId(normalizeGameId(v ?? '')) ? null : 'ID: 5–15 цифр',
                        ),
                      ],
                      const SizedBox(height: 22),
                      FilledButton(
                        onPressed: _busy ? null : _submit,
                        child: _busy
                            ? const SizedBox(width: 22, height: 22, child: CircularProgressIndicator(strokeWidth: 2.5))
                            : Text(_register ? 'Создать аккаунт' : 'Войти'),
                      ),
                      if (!_register)
                        TextButton(onPressed: _busy ? null : _forgotPassword, child: const Text('Забыли пароль?')),
                      if (_register)
                        const Padding(
                          padding: EdgeInsets.only(top: 12),
                          child: Text(
                            'После регистрации лидер гильдии подтвердит ваш аккаунт и назначит должность.',
                            textAlign: TextAlign.center,
                            style: TextStyle(color: AppColors.textSecondary, fontSize: 13),
                          ),
                        ),
                    ],
                  ),
                ),
              ),
            ),
          ),
        ),
      ),
    );
  }
}
