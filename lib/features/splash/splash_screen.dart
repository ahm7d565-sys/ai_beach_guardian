import 'package:flutter/material.dart';

import '../../core/app_services.dart';
import '../../core/widgets/saver_logo.dart';
import '../auth/auth_screen.dart';
import '../auth/profile_setup_screen.dart';
import '../auth/session_controller.dart';
import '../home/home_shell.dart';

/// The first screen: the animated logo while the session loads, then sign-in,
/// the profile step or the app itself, whichever applies.
class SessionGate extends StatefulWidget {
  const SessionGate({super.key, this.home = _home});

  /// The app itself; replaced in tests, which have no camera or models.
  final Widget Function(BuildContext context) home;

  static Widget _home(BuildContext context) => const HomeShell();

  /// Time for the logo animation, short enough not to be in the way.
  static const Duration splashTime = Duration(milliseconds: 1600);

  @override
  State<SessionGate> createState() => _SessionGateState();
}

class _SessionGateState extends State<SessionGate> {
  bool _splashDone = false;

  @override
  void initState() {
    super.initState();
    Future<void>.delayed(SessionGate.splashTime, () {
      if (mounted) setState(() => _splashDone = true);
    });
  }

  @override
  Widget build(BuildContext context) {
    final session = AppScope.of(context).session;
    return ListenableBuilder(
      listenable: session,
      builder: (context, _) => AnimatedSwitcher(
        duration: const Duration(milliseconds: 350),
        child: !_splashDone
            ? const SplashScreen()
            : switch (session.status) {
                SessionStatus.loading => const SplashScreen(),
                SessionStatus.signedOut => const AuthScreen(),
                SessionStatus.needsProfile => const ProfileSetupScreen(),
                SessionStatus.guest || SessionStatus.signedIn => KeyedSubtree(
                  // Another account starts afresh.
                  key: ValueKey('home-${session.uid}'),
                  child: widget.home(context),
                ),
              },
      ),
    );
  }
}

class SplashScreen extends StatefulWidget {
  const SplashScreen({super.key});

  @override
  State<SplashScreen> createState() => _SplashScreenState();
}

class _SplashScreenState extends State<SplashScreen>
    with TickerProviderStateMixin {
  late final AnimationController _intro = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1200),
  )..forward();
  late final AnimationController _waves = AnimationController(
    vsync: this,
    duration: const Duration(seconds: 5),
  )..repeat();

  @override
  void dispose() {
    _intro.dispose();
    _waves.dispose();
    super.dispose();
  }

  /// Progress of the part of the intro between [from] and [to].
  static double _part(double t, double from, double to) =>
      Curves.easeOutCubic.transform(((t - from) / (to - from)).clamp(0, 1));

  @override
  Widget build(BuildContext context) => Material(
    child: DecoratedBox(
      decoration: const BoxDecoration(gradient: SaverBrand.gradient),
      child: Stack(
        fit: StackFit.expand,
        children: [
          Align(
            alignment: Alignment.bottomCenter,
            child: SizedBox(
              height: 220,
              width: double.infinity,
              child: AnimatedBuilder(
                animation: _waves,
                builder: (context, _) => CustomPaint(
                  painter: WavePainter(
                    phase: _waves.value,
                    color: const Color(0x9935C6CC),
                  ),
                ),
              ),
            ),
          ),
          Center(
            child: AnimatedBuilder(
              animation: _intro,
              builder: (context, _) {
                final t = _intro.value;
                final text = _part(t, 0.35, 0.8);
                return Column(
                  mainAxisSize: MainAxisSize.min,
                  children: [
                    Transform.scale(
                      scale: 0.8 + 0.2 * _part(t, 0, 0.5),
                      child: Opacity(
                        opacity: _part(t, 0, 0.35),
                        child: SaverLogo(size: 124, progress: _part(t, 0.2, 1)),
                      ),
                    ),
                    const SizedBox(height: 28),
                    Opacity(
                      opacity: text,
                      child: Transform.translate(
                        offset: Offset(0, 14 * (1 - text)),
                        child: const _Titles(),
                      ),
                    ),
                  ],
                );
              },
            ),
          ),
        ],
      ),
    ),
  );
}

/// Always in both languages: the language may not have been chosen yet.
class _Titles extends StatelessWidget {
  const _Titles();

  @override
  Widget build(BuildContext context) => const Column(
    children: [
      Text(
        'SAVER',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          color: Colors.white,
          fontSize: 38,
          fontWeight: FontWeight.w800,
          letterSpacing: 8,
        ),
      ),
      SizedBox(height: 10),
      Text(
        'AI Pool Safety & Rescue',
        textDirection: TextDirection.ltr,
        style: TextStyle(
          color: Colors.white,
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 0.2,
        ),
      ),
      SizedBox(height: 4),
      Text(
        'حماية ذكية لحمامات السباحة',
        textDirection: TextDirection.rtl,
        style: TextStyle(
          color: Color(0xE6FFFFFF),
          fontSize: 16,
          fontWeight: FontWeight.w600,
          letterSpacing: 0,
        ),
      ),
    ],
  );
}
