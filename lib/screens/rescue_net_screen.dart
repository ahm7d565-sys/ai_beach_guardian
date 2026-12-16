import 'package:flutter/material.dart';

import '../core/l10n/l10n.dart';
import '../core/l10n/engine_labels.dart';
import '../state/rescue_net_controller.dart';
import '../theme/app_theme.dart';
import '../widgets/command_ui.dart';
import '../widgets/stats_hud.dart' show kEsp32Status;
import '../widgets/status_badge.dart';

/// The Rescue Net tab: the ESP32 control surface, not yet wired to hardware.
class RescueNetScreen extends StatefulWidget {
  const RescueNetScreen({super.key, required this.net});

  final RescueNetController net;

  @override
  State<RescueNetScreen> createState() => _RescueNetScreenState();
}

class _RescueNetScreenState extends State<RescueNetScreen> {
  final TextEditingController _ip = TextEditingController();

  RescueNetController get _net => widget.net;

  @override
  void initState() {
    super.initState();
    _ip.text = _net.ip;
    _net.addListener(_syncIp);
  }

  @override
  void dispose() {
    _net.removeListener(_syncIp);
    _ip.dispose();
    super.dispose();
  }

  void _syncIp() {
    if (_ip.text != _net.ip) _ip.text = _net.ip;
  }

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context).textTheme;
    return Scaffold(
      appBar: AppBar(title: Text(context.tr('Rescue Net', 'شبكة الإنقاذ'))),
      body: ListenableBuilder(
        listenable: _net,
        builder: (context, _) => SingleChildScrollView(
          padding: const EdgeInsets.all(AppSpacing.lg),
          child: Column(
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              const _SimulationBanner(),
              const SizedBox(height: AppSpacing.md),
              _Section(
                children: [
                  _Heading(
                    title: 'ESP32',
                    badge: StatusBadge(
                      label: context.tr(kEsp32Status, 'غير متصل / جاهز'),
                      color: context.palette.neutral,
                    ),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  TextField(
                    controller: _ip,
                    keyboardType: TextInputType.url,
                    autocorrect: false,
                    decoration: InputDecoration(
                      labelText: context.tr(
                        'ESP32 IP address',
                        'عنوان ESP32 (IP)',
                      ),
                      hintText: '192.168.4.1',
                    ),
                    onChanged: (text) => _net.ip = text,
                    onTapOutside: (_) =>
                        FocusManager.instance.primaryFocus?.unfocus(),
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _Section(
                children: [
                  Text(context.tr('Mode', 'الوضع'), style: theme.titleMedium),
                  const SizedBox(height: AppSpacing.sm),
                  SegmentedButton<bool>(
                    segments: [
                      ButtonSegment(
                        value: false,
                        label: Text(context.tr('Manual', 'يدوي')),
                      ),
                      ButtonSegment(
                        value: true,
                        label: Text(context.tr('Auto', 'تلقائي')),
                      ),
                    ],
                    selected: {_net.auto},
                    onSelectionChanged: (s) => _net.auto = s.single,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Text(
                    _net.auto
                        ? context.tr(
                            'Raise and Lower are disabled.',
                            'الرفع والخفض معطّلان.',
                          )
                        : context.tr(
                            'Raise and Lower are operated by hand.',
                            'الرفع والخفض يدويان.',
                          ),
                    style: theme.bodySmall,
                  ),
                  SwitchListTile(
                    contentPadding: EdgeInsets.zero,
                    title: Text(
                      context.tr(
                        'Auto-trigger on Level 2 alarm',
                        'رفع تلقائي عند إنذار المستوى 2',
                      ),
                    ),
                    subtitle: Text(
                      context.tr(
                        'A new live alarm starts the simulated 10 s countdown. '
                            'Off by default.',
                        'يبدأ كل إنذار حي جديد عداً تنازلياً وهمياً مدته 10 ثوانٍ. متوقف افتراضياً.',
                      ),
                    ),
                    value: _net.autoTrigger,
                    onChanged: (v) => _net.autoTrigger = v,
                  ),
                ],
              ),
              const SizedBox(height: AppSpacing.md),
              _Section(
                children: [
                  _Heading(
                    title: context.tr('Controls', 'التحكم'),
                    badge: StatusBadge(
                      label: _net.state.text(context),
                      color: switch (_net.state) {
                        NetState.lowered => context.palette.neutral,
                        NetState.raised => context.palette.accent,
                        NetState.stopped => context.palette.alarm,
                      },
                    ),
                  ),
                  if (_net.countdown case final seconds?) ...[
                    const SizedBox(height: AppSpacing.md),
                    Text(
                      context.tr(
                        'Alarm: net rises in $seconds s (simulated)',
                        'إنذار: تُرفع الشبكة خلال $seconds ث (محاكاة)',
                      ),
                    ),
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton(
                      onPressed: _net.cancelCountdown,
                      child: Text(
                        context.tr('Cancel net raise', 'إلغاء رفع الشبكة'),
                      ),
                    ),
                  ],
                  const SizedBox(height: AppSpacing.md),
                  HoldToConfirm(
                    label: context.tr('Hold to raise', 'اضغط مطولاً للرفع'),
                    icon: Icons.arrow_upward,
                    onConfirmed: _net.canMove() ? _net.raise : null,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  OutlinedButton.icon(
                    onPressed: _net.canMove() ? _net.lower : null,
                    icon: const Icon(Icons.arrow_downward),
                    label: Text(context.tr('Lower', 'خفض')),
                  ),
                  const SizedBox(height: AppSpacing.md),
                  FilledButton.icon(
                    style: FilledButton.styleFrom(
                      backgroundColor: context.palette.alarm,
                      foregroundColor: Colors.white,
                      minimumSize: const Size.fromHeight(64),
                    ),
                    onPressed: _net.emergencyStop,
                    icon: const Icon(Icons.dangerous),
                    label: Text(context.tr('Emergency Stop', 'إيقاف طارئ')),
                  ),
                  if (_net.state == NetState.stopped) ...[
                    const SizedBox(height: AppSpacing.sm),
                    OutlinedButton(
                      onPressed: _net.resetStop,
                      child: Text(context.tr('Reset stop', 'إلغاء الإيقاف')),
                    ),
                  ],
                ],
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _SimulationBanner extends StatelessWidget {
  const _SimulationBanner();

  @override
  Widget build(BuildContext context) => DecoratedBox(
    decoration: BoxDecoration(
      color: context.palette.warning.withValues(alpha: 0.12),
      border: Border.all(color: context.palette.warning.withValues(alpha: 0.6)),
      borderRadius: BorderRadius.circular(AppRadius.card),
    ),
    child: Padding(
      padding: EdgeInsets.all(AppSpacing.lg),
      child: Row(
        children: [
          Icon(Icons.construction, color: context.palette.warning),
          SizedBox(width: AppSpacing.md),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Text(
                  context.tr(
                    'Simulation / Hardware Pending',
                    'محاكاة / العتاد قيد التجهيز',
                  ),
                  style: TextStyle(fontWeight: FontWeight.w700),
                ),
                Text(
                  context.tr(
                    'These controls move nothing. No net is connected.',
                    'هذه الأزرار لا تحرك شيئاً. لا توجد شبكة متصلة.',
                  ),
                ),
              ],
            ),
          ),
        ],
      ),
    ),
  );
}

class _Section extends StatelessWidget {
  const _Section({required this.children});

  final List<Widget> children;

  @override
  Widget build(BuildContext context) => Card(
    child: Padding(
      padding: const EdgeInsets.all(AppSpacing.lg),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: children,
      ),
    ),
  );
}

/// A section title with its status, which wraps below when space is short.
class _Heading extends StatelessWidget {
  const _Heading({required this.title, required this.badge});

  final String title;
  final Widget badge;

  @override
  Widget build(BuildContext context) => Wrap(
    alignment: WrapAlignment.spaceBetween,
    crossAxisAlignment: WrapCrossAlignment.center,
    spacing: AppSpacing.sm,
    runSpacing: AppSpacing.sm,
    children: [
      Text(title, style: Theme.of(context).textTheme.titleMedium),
      badge,
    ],
  );
}
