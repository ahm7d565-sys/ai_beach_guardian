import 'package:flutter/material.dart';

import '../core/app_services.dart';
import '../core/external_links.dart';
import '../core/l10n/l10n.dart';
import '../state/rescue_net_controller.dart';
import '../theme/app_theme.dart';

/// What the red Emergency button offers. The app never calls on its own: the
/// dialer opens with the number, and the net is simulated.
class EmergencySheet extends StatelessWidget {
  const EmergencySheet({
    super.key,
    required this.siren,
    required this.net,
    required this.onFirstAid,
  });

  final ValueNotifier<bool> siren;
  final RescueNetController net;
  final VoidCallback onFirstAid;

  @override
  Widget build(BuildContext context) => ListenableBuilder(
    listenable: Listenable.merge([siren, net]),
    builder: (context, _) => SingleChildScrollView(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.lg,
        0,
        AppSpacing.lg,
        AppSpacing.xl,
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Text(
            context.tr('Emergency', 'طوارئ'),
            style: Theme.of(context).textTheme.titleLarge,
          ),
          const SizedBox(height: AppSpacing.md),
          const EmergencyCallButtons(),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: onFirstAid,
            icon: const Icon(Icons.medical_services_outlined),
            label: Text(
              context.tr('First aid & CPR guide', 'دليل الإسعاف والإنعاش'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed: () => siren.value = !siren.value,
            icon: Icon(siren.value ? Icons.volume_off : Icons.campaign),
            label: Text(
              siren.value
                  ? context.tr('Stop siren', 'إيقاف الصفارة')
                  : context.tr('Sound siren', 'تشغيل الصفارة'),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          OutlinedButton.icon(
            style: OutlinedButton.styleFrom(
              minimumSize: const Size.fromHeight(52),
            ),
            onPressed:
                net.canMove(override: true) && net.state != NetState.raised
                ? () => net.raise(override: true)
                : null,
            icon: const Icon(Icons.arrow_upward),
            label: Text(switch (net.state) {
              NetState.lowered => context.tr(
                'Raise net (simulation only)',
                'رفع الشبكة (محاكاة فقط)',
              ),
              NetState.raised => context.tr(
                'Net raised (simulated)',
                'الشبكة مرفوعة (محاكاة)',
              ),
              NetState.stopped => context.tr(
                'Net is emergency stopped',
                'الشبكة في إيقاف طارئ',
              ),
            }),
          ),
        ],
      ),
    ),
  );
}

/// Opens the dialer for the emergency number and, if one is saved, for the
/// user's own emergency contact.
class EmergencyCallButtons extends StatelessWidget {
  const EmergencyCallButtons({super.key});

  @override
  Widget build(BuildContext context) {
    final services = AppScope.of(context);
    return ListenableBuilder(
      listenable: Listenable.merge([services.preferences, services.session]),
      builder: (context, _) {
        final number = services.preferences.emergencyNumber;
        final contact = services.session.profile.emergencyPhone;
        return Column(
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            FilledButton.icon(
              key: const ValueKey('callEmergency'),
              style: FilledButton.styleFrom(
                backgroundColor: context.palette.alarm,
                foregroundColor: Colors.white,
                minimumSize: const Size.fromHeight(60),
                textStyle: const TextStyle(
                  fontSize: 18,
                  fontWeight: FontWeight.w800,
                ),
              ),
              onPressed: () => openDialer(context, number),
              icon: const Icon(Icons.call),
              label: Text(
                context.tr(
                  'Call emergency · $number',
                  'اتصل بالطوارئ · $number',
                ),
              ),
            ),
            if (contact.isNotEmpty) ...[
              const SizedBox(height: AppSpacing.sm),
              OutlinedButton.icon(
                onPressed: () => openDialer(context, contact),
                icon: const Icon(Icons.contact_phone_outlined),
                label: Text(
                  context.tr(
                    'Call my emergency contact',
                    'اتصل بجهة الطوارئ الخاصة بي',
                  ),
                ),
              ),
            ],
          ],
        );
      },
    );
  }
}
