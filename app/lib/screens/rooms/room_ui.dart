import 'dart:convert';

import 'package:flutter/services.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../backend/backend.dart';
import '../../core/app_state.dart';
import '../../ui/tint_text.dart';

/// A room action failed: show the server's reason in the player's language.
void showRoomError(BuildContext context, Object error) {
  final reason = error is BackendFailure ? error.reason : null;
  if (error is BackendFailure && reason == 'account_banned') {
    ScaffoldMessenger.of(context).showSnackBar(
      SnackBar(content: TintText(bannedText(context, error.details))),
    );
    return;
  }
  final key = reason != null
      ? 'room.error.$reason'
      : (error is BackendFailure && error.notAllowed
            ? 'common.not_allowed'
            : 'common.error');
  final text = context.t(key);
  ScaffoldMessenger.of(context).showSnackBar(
    SnackBar(content: TintText(context.tc(text == key ? 'common.error' : key))),
  );
}

/// The banned-account message: until when, and why (from the server's ban
/// JSON in the error details).
String bannedText(BuildContext context, String? details) {
  Map<String, dynamic> ban = const {};
  try {
    final decoded = jsonDecode(details ?? '');
    if (decoded is Map) ban = decoded.cast<String, dynamic>();
  } catch (_) {}
  final until = DateTime.tryParse('${ban['until'] ?? ''}')?.toLocal();
  String two(int v) => v.toString().padLeft(2, '0');
  final when = until == null
      ? context.t('ban.forever')
      : context.t('ban.until', {
          'date':
              '${until.year}-${two(until.month)}-${two(until.day)} '
              '${two(until.hour)}:${two(until.minute)}',
        });
  final why = (ban['reason'] as String?)?.trim() ?? '';
  return [
    context.tc('room.error.account_banned', {'until': when}),
    if (why.isNotEmpty) context.t('ban.reason', {'reason': why}),
  ].join('\n');
}

/// Hands the room's invitation to the phone's share sheet; where there is
/// none it is copied instead.
Future<void> shareInvite(BuildContext context, String code) async {
  final text = context.t('waiting.invite_text', {'code': code});
  final copied = context.tc('waiting.invite_copied');
  final messenger = ScaffoldMessenger.of(context);
  try {
    await SharePlus.instance.share(ShareParams(text: text));
  } catch (_) {
    await Clipboard.setData(ClipboardData(text: text));
    messenger.showSnackBar(SnackBar(content: TintText(copied)));
  }
}

/// Integer setting from the dashboard, with a fallback for first launch.
int settingInt(BuildContext context, String key, int fallback) =>
    (context.app.config?.setting<num>(key, fallback) ?? fallback).toInt();
