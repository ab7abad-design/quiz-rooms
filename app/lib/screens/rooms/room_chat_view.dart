import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/tint_text.dart';
import 'room_ui.dart';

/// The room's chat: messages as bubbles (mine on the start side), the
/// quick messages as chips (exclusive ones locked unless the tier allows
/// them) and, where the mode allows typing, a text field.
class RoomChatView extends StatefulWidget {
  const RoomChatView({
    super.key,
    required this.messages,
    required this.players,
    required this.me,
    required this.onSend,
    this.onSendText,
  });

  final List<RoomChatMessage> messages;
  final List<RoomPlayer> players;
  final String me;
  final ValueChanged<String> onSend;

  /// null when the mode does not allow typed messages.
  final Future<bool> Function(String text)? onSendText;

  @override
  State<RoomChatView> createState() => _RoomChatViewState();
}

class _RoomChatViewState extends State<RoomChatView> {
  final _text = TextEditingController();

  @override
  void dispose() {
    _text.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final t = _text.text.trim();
    final send = widget.onSendText;
    if (t.isEmpty || send == null) return;
    if (await send(t) && mounted) _text.clear();
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final theme = Theme.of(context);
    final p = context.palette;
    final presets = app.config?.presets ?? const <ChatPreset>[];
    final textOf = {for (final x in presets) x.id: x.text};
    final byId = {for (final x in widget.players) x.userId: x};
    final account = app.account;
    final exclusiveOk =
        account?.limits['exclusive_chat'] == true ||
        (account?.testMode ?? false);
    final shown = [
      for (final m in widget.messages)
        if (!app.muted.contains(m.userId)) m,
    ];
    return Column(
      children: [
        Expanded(
          child: shown.isEmpty
              ? Center(
                  child: AppText(
                    'chat.room_empty',
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodyMedium?.copyWith(color: p.sub),
                  ),
                )
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final m = shown[shown.length - 1 - i];
                    final mine = m.userId == widget.me;
                    final who = byId[m.userId];
                    final bubble = Container(
                      constraints: const BoxConstraints(maxWidth: 260),
                      padding: const EdgeInsets.symmetric(
                        horizontal: AppSpacing.md,
                        vertical: AppSpacing.sm,
                      ),
                      decoration: BoxDecoration(
                        color: mine
                            ? p.accent
                            : Colors.white.withValues(alpha: .10),
                        borderRadius: BorderRadius.circular(AppRadius.lg),
                      ),
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          if (!mine)
                            TintText(
                              who?.name ?? '',
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: p.title,
                              ),
                            ),
                          TintText(
                            m.body ?? textOf[m.presetId] ?? '',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: Colors.white,
                            ),
                          ),
                        ],
                      ),
                    );
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      child: Row(
                        mainAxisAlignment: mine
                            ? MainAxisAlignment.start
                            : MainAxisAlignment.end,
                        crossAxisAlignment: CrossAxisAlignment.end,
                        children: [
                          if (!mine) ...[
                            bubble,
                            const SizedBox(width: AppSpacing.xs),
                            QuizBot(look: BotLook.fromMap(who?.bot), size: 30),
                          ] else
                            bubble,
                        ],
                      ),
                    );
                  },
                ),
        ),
        SizedBox(
          height: 48,
          child: ListView(
            scrollDirection: Axis.horizontal,
            padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
            children: [
              for (final x in presets)
                Padding(
                  padding: const EdgeInsetsDirectional.only(end: AppSpacing.xs),
                  child: ActionChip(
                    avatar: x.exclusive
                        ? Icon(
                            exclusiveOk
                                ? Icons.workspace_premium_rounded
                                : Icons.lock_rounded,
                            size: 16,
                            color: p.gold,
                          )
                        : null,
                    label: TintText(x.text),
                    tooltip: x.exclusive && !exclusiveOk
                        ? context.t('chat.exclusive')
                        : null,
                    onPressed: x.exclusive && !exclusiveOk
                        ? null
                        : () => widget.onSend(x.id),
                  ),
                ),
            ],
          ),
        ),
        if (widget.onSendText != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.xs,
            ),
            child: Row(
              children: [
                Expanded(
                  child: TextField(
                    controller: _text,
                    textInputAction: TextInputAction.send,
                    onSubmitted: (_) => _send(),
                    maxLength: settingInt(context, 'chat.max_length', 200),
                    decoration: InputDecoration(
                      counterText: '',
                      hintText: context.t('chat.type_hint'),
                      hintStyle: TextStyle(
                        color: context.textColor('chat.type_hint'),
                      ),
                      isDense: true,
                    ),
                  ),
                ),
                const SizedBox(width: AppSpacing.sm),
                IconButton.filled(
                  tooltip: context.t('chat.send'),
                  onPressed: _send,
                  icon: const Icon(Icons.send_rounded),
                ),
              ],
            ),
          ),
      ],
    );
  }
}
