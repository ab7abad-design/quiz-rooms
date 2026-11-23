import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import 'join_identity_screen.dart';
import 'room_ui.dart';

/// «دخول سريع»: straight into the newest open public room of [mode]; when
/// there is none, the server's reason (no_rooms) says «لا توجد غرف متاحة».
Future<void> quickJoin(BuildContext context, GameModeInfo? mode) async {
  try {
    // No mode: the newest open room of any mode.
    final code = await context.app.backend.quickJoinCode(mode?.key ?? '');
    if (!context.mounted) return;
    await Navigator.of(context).push(
      MaterialPageRoute<void>(builder: (_) => JoinIdentityScreen(code: code)),
    );
  } catch (e) {
    if (context.mounted) showRoomError(context, e);
  }
}
