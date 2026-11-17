import 'dart:async';
import 'dart:js_interop';

import 'package:web/web.dart' as web;

import 'media_pick.dart';

/// Browser file chooser + reading image size / video length before upload.
Future<PickedMedia?> pickMedia({required bool video}) async {
  final input = web.HTMLInputElement()
    ..type = 'file'
    ..accept = video
        ? 'video/mp4,video/webm'
        : 'image/png,image/jpeg,image/webp,image/gif';
  final chosen = Completer<web.File?>();
  input.addEventListener(
    'change',
    ((web.Event _) {
      if (!chosen.isCompleted) chosen.complete(input.files?.item(0));
    }).toJS,
  );
  input.addEventListener(
    'cancel',
    ((web.Event _) {
      if (!chosen.isCompleted) chosen.complete(null);
    }).toJS,
  );
  input.click();
  final file = await chosen.future;
  if (file == null) return null;

  final buffer = await file.arrayBuffer().toDart;
  final bytes = buffer.toDart.asUint8List();
  final url = web.URL.createObjectURL(file);
  try {
    if (file.type.startsWith('video/')) {
      final v = web.HTMLVideoElement()..preload = 'metadata';
      await _waitFor(v, 'loadedmetadata', () => v.src = url);
      return PickedMedia(
        bytes: bytes,
        name: file.name,
        mimeType: file.type,
        width: v.videoWidth,
        height: v.videoHeight,
        durationMs: (v.duration * 1000).round(),
      );
    }
    final img = web.HTMLImageElement();
    await _waitFor(img, 'load', () => img.src = url);
    return PickedMedia(
      bytes: bytes,
      name: file.name,
      mimeType: file.type,
      width: img.naturalWidth,
      height: img.naturalHeight,
    );
  } finally {
    web.URL.revokeObjectURL(url);
  }
}

/// Waits for [event] (or 'error') on [target] after [start] runs.
Future<void> _waitFor(
  web.EventTarget target,
  String event,
  void Function() start,
) {
  final done = Completer<void>();
  target.addEventListener(
    event,
    ((web.Event _) {
      if (!done.isCompleted) done.complete();
    }).toJS,
  );
  target.addEventListener(
    'error',
    ((web.Event _) {
      if (!done.isCompleted) {
        done.completeError(const FormatException('unreadable media file'));
      }
    }).toJS,
  );
  start();
  return done.future;
}
