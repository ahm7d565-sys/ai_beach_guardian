import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ui.dart';
import 'profile_form.dart';

/// The one step after creating an account.
class ProfileSetupScreen extends StatelessWidget {
  const ProfileSetupScreen({super.key});

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return Scaffold(
      appBar: AppBar(
        title: Text(context.tr('Set up your profile', 'إعداد ملفك')),
        actions: [
          TextButton(
            onPressed: session.signOut,
            child: Text(context.tr('Sign out', 'تسجيل الخروج')),
          ),
        ],
      ),
      body: SafeArea(
        child: PageBody(
          children: [
            Text(
              context.tr(
                'One step, so SAVER can greet you and keep your emergency '
                    'contact at hand.',
                'خطوة واحدة ليتعرّف عليك SAVER ويُبقي رقم الطوارئ في متناولك.',
              ),
              style: Theme.of(context).textTheme.bodySmall,
            ),
            const SizedBox(height: AppSpacing.lg),
            ProfileForm(
              initial: session.profile,
              submitLabel: context.tr(
                'Start using SAVER',
                'ابدأ استخدام SAVER',
              ),
              onSubmit: session.saveProfile,
            ),
          ],
        ),
      ),
    );
  }
}
