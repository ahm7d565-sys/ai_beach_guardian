import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/app_services.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/saver_logo.dart';
import '../../core/widgets/ui.dart';
import 'auth_messages.dart';

/// Log in, create an account, or carry on as a guest.
class AuthScreen extends StatefulWidget {
  const AuthScreen({super.key});

  @override
  State<AuthScreen> createState() => _AuthScreenState();
}

class _AuthScreenState extends State<AuthScreen> {
  final GlobalKey<FormState> _form = GlobalKey();
  final TextEditingController _email = TextEditingController();
  final TextEditingController _password = TextEditingController();
  final TextEditingController _repeat = TextEditingController();

  bool _creating = false;
  bool _hidden = true;
  bool _busy = false;

  /// Kept as the error, so that its text follows a change of language.
  Object? _error;
  bool _resetSent = false;

  @override
  void dispose() {
    _email.dispose();
    _password.dispose();
    _repeat.dispose();
    super.dispose();
  }

  Future<void> _run(Future<void> Function() action) async {
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() {
      _busy = true;
      _error = null;
      _resetSent = false;
    });
    try {
      await action();
    } catch (error) {
      debugPrint('Account request failed: $error');
      if (mounted) setState(() => _error = error);
    } finally {
      if (mounted) setState(() => _busy = false);
    }
  }

  void _submit() {
    if (_busy || !_form.currentState!.validate()) return;
    final session = AppScope.of(context).session;
    _run(
      () => _creating
          ? session.signUp(_email.text, _password.text)
          : session.signIn(_email.text, _password.text),
    );
  }

  void _resetPassword() {
    final problem = _emailError(_email.text);
    if (problem != null) {
      ScaffoldMessenger.of(context)
          .showSnackBar(SnackBar(content: Text(problem)));
      return;
    }
    final session = AppScope.of(context).session;
    _run(() async {
      await session.sendPasswordReset(_email.text);
      if (mounted) setState(() => _resetSent = true);
    });
  }

  String? _emailError(String? text) =>
      RegExp(r'^[^\s@]+@[^\s@]+\.[^\s@]+$').hasMatch((text ?? '').trim())
      ? null
      : context.tr(
          'Enter a valid email address',
          'أدخل بريداً إلكترونياً صالحاً',
        );

  String? _passwordError(String? text) {
    if ((text ?? '').isEmpty) {
      return context.tr('Enter the password', 'أدخل كلمة المرور');
    }
    return _creating && text!.length < 6
        ? context.tr('At least 6 characters', '6 أحرف على الأقل')
        : null;
  }

  void _switchMode() => setState(() {
    _creating = !_creating;
    _error = null;
    _resetSent = false;
  });

  @override
  Widget build(BuildContext context) => Scaffold(
    body: SingleChildScrollView(
      keyboardDismissBehavior: ScrollViewKeyboardDismissBehavior.onDrag,
      child: Column(
        children: [
          const _Header(),
          Center(
            child: ConstrainedBox(
              constraints: const BoxConstraints(maxWidth: 460),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.xl),
                child: Form(
                  key: _form,
                  child: AutofillGroup(
                    child: Column(
                      crossAxisAlignment: CrossAxisAlignment.stretch,
                      children: [
                        Text(
                          _creating
                              ? context.tr('Create account', 'إنشاء حساب')
                              : context.tr('Welcome back', 'مرحباً بعودتك'),
                          style: Theme.of(context).textTheme.headlineSmall
                              ?.copyWith(fontWeight: FontWeight.w800),
                        ),
                        const SizedBox(height: AppSpacing.lg),
                        ..._fields(context),
                        ..._messages(context),
                        _submitButton(context),
                        TextButton(
                          key: const ValueKey('switchMode'),
                          onPressed: _busy ? null : _switchMode,
                          child: Text(
                            _creating
                                ? context.tr(
                                    'I already have an account',
                                    'لدي حساب بالفعل',
                                  )
                                : context.tr(
                                    'New here? Create an account',
                                    'جديد هنا؟ أنشئ حساباً',
                                  ),
                          ),
                        ),
                        const SizedBox(height: AppSpacing.sm),
                        ..._guest(context),
                      ],
                    ),
                  ),
                ),
              ),
            ),
          ),
        ],
      ),
    ),
  );

  List<Widget> _fields(BuildContext context) => [
    TextFormField(
      key: const ValueKey('email'),
      controller: _email,
      enabled: !_busy,
      keyboardType: TextInputType.emailAddress,
      textInputAction: TextInputAction.next,
      autofillHints: const [AutofillHints.email],
      autocorrect: false,
      textDirection: TextDirection.ltr,
      decoration: InputDecoration(
        labelText: context.tr('Email', 'البريد الإلكتروني'),
        prefixIcon: const Icon(Icons.mail_outline),
      ),
      validator: _emailError,
    ),
    const SizedBox(height: AppSpacing.md),
    TextFormField(
      key: const ValueKey('password'),
      controller: _password,
      enabled: !_busy,
      obscureText: _hidden,
      textDirection: TextDirection.ltr,
      textInputAction: _creating ? TextInputAction.next : TextInputAction.done,
      autofillHints: [
        _creating ? AutofillHints.newPassword : AutofillHints.password,
      ],
      onFieldSubmitted: (_) {
        if (!_creating) _submit();
      },
      decoration: InputDecoration(
        labelText: context.tr('Password', 'كلمة المرور'),
        prefixIcon: const Icon(Icons.lock_outline),
        suffixIcon: IconButton(
          tooltip: _hidden
              ? context.tr('Show password', 'إظهار كلمة المرور')
              : context.tr('Hide password', 'إخفاء كلمة المرور'),
          onPressed: () => setState(() => _hidden = !_hidden),
          icon: Icon(
            _hidden ? Icons.visibility_outlined : Icons.visibility_off_outlined,
          ),
        ),
      ),
      validator: _passwordError,
    ),
    if (_creating) ...[
      const SizedBox(height: AppSpacing.md),
      TextFormField(
        key: const ValueKey('repeat'),
        controller: _repeat,
        enabled: !_busy,
        obscureText: _hidden,
        textDirection: TextDirection.ltr,
        onFieldSubmitted: (_) => _submit(),
        decoration: InputDecoration(
          labelText: context.tr('Repeat password', 'تأكيد كلمة المرور'),
          prefixIcon: const Icon(Icons.lock_outline),
        ),
        validator: (text) => text == _password.text
            ? null
            : context.tr(
                'The passwords do not match',
                'كلمتا المرور غير متطابقتين',
              ),
      ),
      const SizedBox(height: AppSpacing.lg),
    ] else
      Align(
        alignment: AlignmentDirectional.centerEnd,
        child: TextButton(
          onPressed: _busy ? null : _resetPassword,
          child: Text(context.tr('Forgot password?', 'نسيت كلمة المرور؟')),
        ),
      ),
  ];

  List<Widget> _messages(BuildContext context) => [
    if (_error case final error?) ...[
      InfoBanner(
        icon: Icons.error_outline,
        text: cloudFailureText(context, error),
        color: context.palette.alarm,
      ),
      const SizedBox(height: AppSpacing.md),
    ],
    if (_resetSent) ...[
      InfoBanner(
        icon: Icons.mark_email_read_outlined,
        text: context.tr(
          'If this address has an account, a reset link is on its way.',
          'إذا كان لهذا البريد حساب فسيصلك رابط لإعادة التعيين.',
        ),
        color: context.palette.safe,
      ),
      const SizedBox(height: AppSpacing.md),
    ],
  ];

  Widget _submitButton(BuildContext context) => FilledButton(
    key: const ValueKey('submit'),
    style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
    onPressed: _busy ? null : _submit,
    child: _busy
        ? const SizedBox.square(
            dimension: 22,
            child: CircularProgressIndicator(strokeWidth: 2.5),
          )
        : Text(
            _creating
                ? context.tr('Create account', 'إنشاء الحساب')
                : context.tr('Log in', 'تسجيل الدخول'),
          ),
  );

  List<Widget> _guest(BuildContext context) => [
    Row(
      children: [
        const Expanded(child: Divider()),
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.md),
          child: Text(
            context.tr('or', 'أو'),
            style: Theme.of(context).textTheme.bodySmall,
          ),
        ),
        const Expanded(child: Divider()),
      ],
    ),
    const SizedBox(height: AppSpacing.lg),
    FilledButton.tonalIcon(
      key: const ValueKey('guest'),
      style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(56)),
      onPressed: _busy ? null : AppScope.of(context).session.continueAsGuest,
      icon: const Icon(Icons.play_circle_outline),
      label: Text(
        context.tr(
          'Continue as Guest · Demo Mode',
          'المتابعة كضيف · وضع العرض',
        ),
      ),
    ),
    const SizedBox(height: AppSpacing.sm),
    Text(
      context.tr(
        'Works offline, without an account. Everything stays on this phone.',
        'يعمل دون إنترنت وبلا حساب، ويبقى كل شيء على هذا الهاتف.',
      ),
      textAlign: TextAlign.center,
      style: Theme.of(context).textTheme.bodySmall,
    ),
  ];
}

class _Header extends StatelessWidget {
  const _Header();

  @override
  Widget build(BuildContext context) => AnnotatedRegion<SystemUiOverlayStyle>(
    // Light status icons on the dark gradient, in both themes.
    value: SystemUiOverlayStyle.light,
    child: _banner(context),
  );

  Widget _banner(BuildContext context) => Container(
    width: double.infinity,
    decoration: const BoxDecoration(
      gradient: SaverBrand.gradient,
      borderRadius: BorderRadius.vertical(bottom: Radius.circular(32)),
    ),
    clipBehavior: Clip.antiAlias,
    child: CustomPaint(
      painter: const WavePainter(phase: 0.2, color: Color(0x6635C6CC)),
      child: SafeArea(
        bottom: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.sm,
            AppSpacing.xs,
            AppSpacing.sm,
            AppSpacing.xl,
          ),
          child: Column(
            children: [
              Align(
                alignment: AlignmentDirectional.centerEnd,
                child: TextButton.icon(
                  key: const ValueKey('language'),
                  style: TextButton.styleFrom(foregroundColor: Colors.white),
                  onPressed: AppScope.of(context).preferences.toggleLanguage,
                  icon: const Icon(Icons.translate, size: 18),
                  label: Text(context.isArabic ? 'English' : 'العربية'),
                ),
              ),
              const SaverLogo(size: 84),
              const SizedBox(height: AppSpacing.md),
              const Text(
                'SAVER',
                style: TextStyle(
                  color: Colors.white,
                  fontSize: 28,
                  fontWeight: FontWeight.w800,
                  letterSpacing: 5,
                ),
              ),
              Text(
                context.tr(
                  'AI Pool Safety & Rescue',
                  'حماية ذكية لحمامات السباحة',
                ),
                style: const TextStyle(color: Colors.white, fontSize: 15),
              ),
            ],
          ),
        ),
      ),
    ),
  );
}
