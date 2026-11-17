import 'media_pick.dart';

/// Non-web builds (tests) have no file chooser.
Future<PickedMedia?> pickMedia({required bool video}) async => null;
