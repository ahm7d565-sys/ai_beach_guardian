import 'package:flutter/widgets.dart';

/// The app's two languages. Every text is written as an English and Arabic pair
/// at the place it is used, `context.tr('Safe', 'آمن')`, so a screen cannot be
/// left half translated. Without a `Localizations` ancestor it is English.
const List<Locale> kAppLocales = [Locale('en'), Locale('ar')];

extension AppL10n on BuildContext {
  bool get isArabic => Localizations.maybeLocaleOf(this)?.languageCode == 'ar';

  String tr(String english, String arabic) => isArabic ? arabic : english;

  /// Letter spacing for Latin capitals; Arabic letters must stay joined.
  double tracking(double value) => isArabic ? 0 : value;
}

/// The direction a text reads in by its own letters, for text that is not in the
/// interface language, such as the AI's.
TextDirection directionOf(String text) =>
    RegExp('[\u0621-\u064A]').hasMatch(text)
    ? TextDirection.rtl
    : TextDirection.ltr;

/// A text in both languages, for constant data.
@immutable
class Bilingual {
  const Bilingual(this.english, this.arabic);

  final String english;
  final String arabic;

  String of(BuildContext context) => context.tr(english, arabic);
}
