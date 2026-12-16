import 'package:flutter/material.dart';
import 'package:flutter_localizations/flutter_localizations.dart';

import 'core/app_services.dart';
import 'core/l10n/l10n.dart';
import 'core/theme/app_theme.dart';
import 'features/splash/splash_screen.dart';

class SaverApp extends StatelessWidget {
  const SaverApp({
    super.key,
    required this.services,
    this.home = const SessionGate(),
  });

  final AppServices services;

  /// Replaced in tests.
  final Widget home;

  @override
  Widget build(BuildContext context) => AppScope(
    services: services,
    child: ListenableBuilder(
      listenable: services.preferences,
      builder: (context, _) {
        final preferences = services.preferences;
        final arabic = preferences.locale.languageCode == 'ar';
        return MaterialApp(
          title: 'SAVER',
          debugShowCheckedModeBanner: false,
          locale: preferences.locale,
          supportedLocales: kAppLocales,
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          theme: buildAppTheme(brightness: Brightness.light, arabic: arabic),
          darkTheme: buildAppTheme(arabic: arabic),
          themeMode: preferences.themeMode,
          home: home,
        );
      },
    ),
  );
}
