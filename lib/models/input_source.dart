import '../services/detector_models.dart';

/// Where video can come from.
enum InputSource {
  phoneCamera(
    title: 'Phone Camera',
    pairedAngle: CameraAngle.side,
    producesFrames: true,
  ),

  /// A one-off run on a recorded file, in its own screen. It keeps whichever
  /// model is selected.
  testVideo(title: 'Test Video', pairedAngle: null, producesFrames: true),

  fixedCamera(
    title: 'Fixed Pool IP Camera',
    pairedAngle: CameraAngle.side,
    producesFrames: false,
    urlSchemes: ['rtsp', 'rtsps', 'http', 'https'],
  ),

  drone(
    title: 'Drone Stream',
    pairedAngle: CameraAngle.overhead,
    producesFrames: false,
    urlSchemes: ['rtmp', 'rtmps', 'rtsp', 'rtsps'],
  );

  const InputSource({
    required this.title,
    required this.pairedAngle,
    required this.producesFrames,
    this.urlSchemes = const [],
  });

  final String title;

  /// The detector selected when switching to this source, or null to keep the
  /// current one. Settings can override it afterwards.
  final CameraAngle? pairedAngle;

  /// False for stream sources, which cannot be decoded yet.
  final bool producesFrames;

  /// Accepted URL schemes; empty for sources without a URL.
  final List<String> urlSchemes;
}

/// What is known about a stream URL. Nothing connects to it yet, so there is
/// deliberately no "connected" state.
enum StreamUrlStatus {
  notConfigured('Not configured'),
  invalid('Invalid URL'),
  saved('Saved · not connected');

  const StreamUrlStatus(this.label);

  final String label;
}

StreamUrlStatus streamUrlStatus(InputSource source, String url) {
  final text = url.trim();
  if (text.isEmpty) return StreamUrlStatus.notConfigured;
  final uri = Uri.tryParse(text);
  return uri != null &&
          source.urlSchemes.contains(uri.scheme) &&
          uri.host.isNotEmpty
      ? StreamUrlStatus.saved
      : StreamUrlStatus.invalid;
}

/// [url] without any user name and password, for showing on screen.
String redactUrl(String url) {
  final uri = Uri.tryParse(url.trim());
  return uri == null || uri.userInfo.isEmpty
      ? url.trim()
      : uri.replace(userInfo: '•••').toString();
}
