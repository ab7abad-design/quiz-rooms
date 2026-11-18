import 'package:material_ui/material_ui.dart';

import '../../backend/backend.dart';
import '../../core/app_state.dart';

/// A room action failed: show the server's reason in the player's language.
void showRoomError(BuildContext context, Object error) {
  final reason = error is BackendFailure ? error.reason : null;
  final key = reason != null
      ? 'room.error.$reason'
      : (error is BackendFailure && error.notAllowed
            ? 'common.not_allowed'
            : 'common.error');
  final text = context.t(key);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: Text(text == key ? context.t('common.error') : text)),
  );
}

/// Integer setting from the dashboard, with a fallback for first launch.
int settingInt(BuildContext context, String key, int fallback) =>
    (context.app.config?.setting<num>(key, fallback) ?? fallback).toInt();
