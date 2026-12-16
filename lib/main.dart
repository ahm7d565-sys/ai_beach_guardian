import 'dart:async';
import 'dart:ui' show PlatformDispatcher;

import 'package:flutter/material.dart';

import 'app.dart';
import 'core/app_services.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  // A failing plugin or online feature is logged, never fatal.
  PlatformDispatcher.instance.onError = (error, stack) {
    debugPrint('Uncaught: $error\n$stack');
    return true;
  };
  final services = AppServices();
  // So that the first frame already has the right language and theme.
  await services.preferences.load().timeout(
    const Duration(seconds: 1),
    onTimeout: () {},
  );
  unawaited(services.session.load());
  runApp(SaverApp(services: services));
}
