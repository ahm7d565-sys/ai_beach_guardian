import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import '../../core/l10n/l10n.dart';
import '../../core/theme/app_theme.dart';
import '../../core/widgets/ui.dart';
import 'user_profile.dart';

IconData roleIcon(UserRole role) => switch (role) {
  UserRole.lifeguard => Icons.support,
  UserRole.poolOwner => Icons.villa_outlined,
  UserRole.parent => Icons.family_restroom,
  UserRole.swimmer => Icons.pool,
};

/// Name, age, role and emergency contact; used for the setup step and for
/// editing later.
class ProfileForm extends StatefulWidget {
  const ProfileForm({
    super.key,
    required this.initial,
    required this.submitLabel,
    required this.onSubmit,
  });

  final UserProfile initial;
  final String submitLabel;
  final Future<void> Function(UserProfile profile) onSubmit;

  @override
  State<ProfileForm> createState() => _ProfileFormState();
}

class _ProfileFormState extends State<ProfileForm> {
  final GlobalKey<FormState> _form = GlobalKey();
  late final TextEditingController _name = TextEditingController(
    text: widget.initial.name,
  );
  late final TextEditingController _phone = TextEditingController(
    text: widget.initial.emergencyPhone,
  );
  late int? _age = widget.initial.age;
  late UserRole? _role = widget.initial.role;

  /// Missing choices are pointed out once saving was tried.
  bool _tried = false;
  bool _busy = false;

  @override
  void dispose() {
    _name.dispose();
    _phone.dispose();
    super.dispose();
  }

  Future<void> _submit() async {
    final valid = _form.currentState!.validate();
    setState(() => _tried = true);
    if (!valid || _age == null || _role == null || _busy) return;
    FocusManager.instance.primaryFocus?.unfocus();
    setState(() => _busy = true);
    await widget.onSubmit(
      widget.initial.copyWith(
        name: _name.text.trim(),
        age: _age,
        role: _role,
        emergencyPhone: _phone.text.trim(),
      ),
    );
    if (mounted) setState(() => _busy = false);
  }

  @override
  Widget build(BuildContext context) => Form(
    key: _form,
    child: Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        TextFormField(
          key: const ValueKey('name'),
          controller: _name,
          textCapitalization: TextCapitalization.words,
          textInputAction: TextInputAction.next,
          autofillHints: const [AutofillHints.name],
          inputFormatters: [LengthLimitingTextInputFormatter(60)],
          decoration: InputDecoration(
            labelText: context.tr('Full name', 'الاسم الكامل'),
            prefixIcon: const Icon(Icons.person_outline),
          ),
          validator: (text) => (text ?? '').trim().length < 2
              ? context.tr('Enter your name', 'أدخل اسمك')
              : null,
        ),
        const SizedBox(height: AppSpacing.lg),
        AgeSelector(age: _age, onChanged: (v) => setState(() => _age = v)),
        if (_tried && _age == null)
          _Missing(context.tr('Choose your age', 'اختر عمرك')),
        const SizedBox(height: AppSpacing.lg),
        Text(
          context.tr('Your role', 'دورك'),
          style: Theme.of(context).textTheme.titleMedium,
        ),
        const SizedBox(height: AppSpacing.sm),
        for (final pair in const [
          [UserRole.lifeguard, UserRole.poolOwner],
          [UserRole.parent, UserRole.swimmer],
        ])
          Padding(
            padding: const EdgeInsets.only(bottom: AppSpacing.sm),
            child: IntrinsicHeight(
              child: Row(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  for (final (i, role) in pair.indexed) ...[
                    if (i > 0) const SizedBox(width: AppSpacing.sm),
                    Expanded(
                      child: _RoleCard(
                        role: role,
                        selected: _role == role,
                        onTap: () => setState(() => _role = role),
                      ),
                    ),
                  ],
                ],
              ),
            ),
          ),
        if (_tried && _role == null)
          _Missing(context.tr('Choose your role', 'اختر دورك')),
        const SizedBox(height: AppSpacing.md),
        TextFormField(
          key: const ValueKey('phone'),
          controller: _phone,
          keyboardType: TextInputType.phone,
          textDirection: TextDirection.ltr,
          inputFormatters: [
            FilteringTextInputFormatter.allow(RegExp('[0-9+ ]')),
            LengthLimitingTextInputFormatter(20),
          ],
          decoration: InputDecoration(
            labelText: context.tr(
              'Emergency contact phone (optional)',
              'هاتف جهة اتصال للطوارئ (اختياري)',
            ),
            prefixIcon: const Icon(Icons.contact_phone_outlined),
          ),
        ),
        const SizedBox(height: AppSpacing.xl),
        FilledButton(
          key: const ValueKey('saveProfile'),
          style: FilledButton.styleFrom(minimumSize: const Size.fromHeight(52)),
          onPressed: _busy ? null : _submit,
          child: Text(widget.submitLabel),
        ),
      ],
    ),
  );
}

class _Missing extends StatelessWidget {
  const _Missing(this.text);

  final String text;

  @override
  Widget build(BuildContext context) => Padding(
    padding: const EdgeInsetsDirectional.only(
      start: AppSpacing.md,
      top: AppSpacing.xs,
    ),
    child: Text(
      text,
      style: TextStyle(color: context.palette.alarm, fontSize: 12.5),
    ),
  );
}

/// The age as a large number, set with a slider and fine-tuned with buttons.
class AgeSelector extends StatelessWidget {
  const AgeSelector({super.key, required this.age, required this.onChanged});

  final int? age;
  final ValueChanged<int> onChanged;

  /// Where the slider rests before an age is chosen.
  static const int _start = 25;

  void _set(int value) =>
      onChanged(value.clamp(UserProfile.minAge, UserProfile.maxAge));

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    final value = (age ?? _start).clamp(UserProfile.minAge, UserProfile.maxAge);
    return Container(
      padding: const EdgeInsets.fromLTRB(
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.md,
        AppSpacing.xs,
      ),
      decoration: BoxDecoration(
        color: palette.surfaceHigh,
        border: Border.all(color: palette.border),
        borderRadius: BorderRadius.circular(AppRadius.control),
      ),
      child: Column(
        children: [
          Row(
            children: [
              Icon(Icons.cake_outlined, color: palette.textSecondary),
              const SizedBox(width: AppSpacing.md),
              Expanded(
                child: Text(
                  context.tr('Age', 'العمر'),
                  style: Theme.of(context).textTheme.titleMedium,
                ),
              ),
              IconButton.filledTonal(
                tooltip: context.tr('Younger', 'أصغر'),
                onPressed: () => _set(value - 1),
                icon: const Icon(Icons.remove),
              ),
              SizedBox(
                width: 64,
                child: Text(
                  age == null ? '–' : '$age',
                  key: const ValueKey('ageValue'),
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.headlineMedium?.copyWith(
                    fontWeight: FontWeight.w800,
                    color: age == null ? palette.textSecondary : palette.accent,
                  ),
                ),
              ),
              IconButton.filledTonal(
                key: const ValueKey('ageUp'),
                tooltip: context.tr('Older', 'أكبر'),
                onPressed: () => _set(value + 1),
                icon: const Icon(Icons.add),
              ),
            ],
          ),
          Slider(
            value: value.toDouble(),
            min: UserProfile.minAge.toDouble(),
            max: UserProfile.maxAge.toDouble(),
            onChanged: (v) => _set(v.round()),
          ),
        ],
      ),
    );
  }
}

class _RoleCard extends StatelessWidget {
  const _RoleCard({
    required this.role,
    required this.selected,
    required this.onTap,
  });

  final UserRole role;
  final bool selected;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final palette = context.palette;
    return Semantics(
      button: true,
      selected: selected,
      child: Material(
        color: selected ? palette.accentContainer : palette.surface,
        shape: RoundedRectangleBorder(
          side: BorderSide(
            color: selected ? palette.accent : palette.border,
            width: selected ? 1.5 : 1,
          ),
          borderRadius: BorderRadius.circular(AppRadius.control),
        ),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          key: ValueKey(role),
          onTap: onTap,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.md),
            child: Column(
              mainAxisAlignment: MainAxisAlignment.center,
              children: [
                IconTile(roleIcon(role)),
                const SizedBox(height: AppSpacing.sm),
                Text(
                  role.label.of(context),
                  textAlign: TextAlign.center,
                  style: TextStyle(
                    fontWeight: FontWeight.w600,
                    color: selected ? palette.onAccentContainer : null,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
