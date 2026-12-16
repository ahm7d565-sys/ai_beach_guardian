import 'package:flutter/material.dart';
import 'package:url_launcher/url_launcher.dart';

import 'l10n/l10n.dart';

/// Opens the phone's dialer with [number] filled in. The person presses call.
Future<void> openDialer(BuildContext context, String number) async {
  final opened = await _open(Uri(scheme: 'tel', path: number));
  if (opened || !context.mounted) return;
  _tell(
    context,
    context.tr(
      'This device cannot make calls. Dial $number from a phone.',
      'لا يمكن الاتصال من هذا الجهاز. اتصل بالرقم $number من هاتف.',
    ),
  );
}

/// Plays a video in the YouTube app or the browser. If neither takes the link,
/// a YouTube search for [search] is tried before giving up with a message.
Future<void> openYouTube(
  BuildContext context, {
  required String id,
  required String search,
}) async {
  for (final uri in [
    Uri.https('www.youtube.com', '/watch', {'v': id}),
    youTubeSearch(search),
  ]) {
    if (await _open(uri)) return;
  }
  if (context.mounted) _tellNoYouTube(context);
}

/// More videos about a subject.
Future<void> openYouTubeSearch(BuildContext context, String search) async {
  final opened = await _open(youTubeSearch(search));
  if (!opened && context.mounted) _tellNoYouTube(context);
}

Uri youTubeSearch(String search) =>
    Uri.https('www.youtube.com', '/results', {'search_query': search});

void _tellNoYouTube(BuildContext context) => _tell(
  context,
  context.tr(
    'Could not open YouTube. Check the internet connection.',
    'تعذّر فتح يوتيوب. تحقق من الاتصال بالإنترنت.',
  ),
);

Future<bool> _open(Uri uri) async {
  for (final mode in const [
    LaunchMode.externalApplication,
    LaunchMode.platformDefault,
  ]) {
    try {
      if (await launchUrl(uri, mode: mode)) return true;
    } catch (error) {
      debugPrint('Could not open $uri: $error');
    }
  }
  return false;
}

void _tell(BuildContext context, String message) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: Text(message)));
