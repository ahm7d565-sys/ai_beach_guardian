import 'package:flutter/widgets.dart';

import '../../core/l10n/l10n.dart';
import 'cloud_backend.dart';

String cloudFailureText(BuildContext context, Object error) =>
    failureCodeText(context, error is CloudFailure ? error.code : 'unknown');

/// What a Firebase error code means for the user.
String failureCodeText(BuildContext context, String code) =>
    switch (code.toLowerCase()) {
      'invalid-email' => context.tr(
        'This email address is not valid.',
        'عنوان البريد الإلكتروني غير صالح.',
      ),
      'user-not-found' ||
      'wrong-password' ||
      'invalid-credential' ||
      'invalid-login-credentials' => context.tr(
        'Wrong email or password.',
        'البريد الإلكتروني أو كلمة المرور غير صحيحة.',
      ),
      'email-already-in-use' => context.tr(
        'This email already has an account. Log in instead.',
        'يوجد حساب بهذا البريد. سجّل الدخول بدلاً من ذلك.',
      ),
      'weak-password' => context.tr(
        'Choose a stronger password.',
        'اختر كلمة مرور أقوى.',
      ),
      'user-disabled' => context.tr(
        'This account has been disabled.',
        'تم تعطيل هذا الحساب.',
      ),
      'too-many-requests' => context.tr(
        'Too many attempts. Wait a few minutes and try again.',
        'محاولات كثيرة. انتظر بضع دقائق ثم أعد المحاولة.',
      ),
      'network-request-failed' ||
      'unavailable' ||
      'timeout' ||
      'deadline-exceeded' => context.tr(
        'No answer from the server. Check the internet connection. Guest mode '
            'works without it.',
        'لا يوجد رد من الخادم. تحقق من الاتصال بالإنترنت. وضع الضيف يعمل '
            'بدونه.',
      ),
      'operation-not-allowed' || 'configuration-not-found' => context.tr(
        'Email sign-in is not available yet. Guest mode works.',
        'تسجيل الدخول بالبريد غير متاح بعد. وضع الضيف يعمل.',
      ),
      'permission-denied' => context.tr(
        'The database rules do not allow this. Sign in with an account first.',
        'قواعد قاعدة البيانات لا تسمح بذلك. سجّل الدخول بحساب أولاً.',
      ),
      _ => context.tr(
        'Something went wrong. Please try again.',
        'حدث خطأ ما. أعد المحاولة.',
      ),
    };
