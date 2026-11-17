import 'media_pick_stub.dart'
    if (dart.library.js_interop) 'media_pick_web.dart'
    as impl;

/// A file the admin picked, with what the browser could read about it.
class PickedMedia {
  const PickedMedia({
    required this.bytes,
    required this.name,
    required this.mimeType,
    this.width,
    this.height,
    this.durationMs,
  });

  final List<int> bytes;
  final String name;
  final String mimeType;
  final int? width;
  final int? height;
  final int? durationMs;

  bool get isVideo => mimeType.startsWith('video/');

  String get extension {
    final dot = name.lastIndexOf('.');
    return dot < 0 ? '' : name.substring(dot + 1).toLowerCase();
  }
}

/// Opens the browser's file chooser. Returns null if the admin cancels.
Future<PickedMedia?> pickMedia({required bool video}) =>
    impl.pickMedia(video: video);
