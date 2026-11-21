import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';

/// The room's chat tab: every message in order, and the ready-made texts
/// to send (exclusive ones locked unless the tier allows them).
class RoomChatView extends StatelessWidget {
  const RoomChatView({
    super.key,
    required this.messages,
    required this.players,
    required this.onSend,
  });

  final List<RoomChatMessage> messages;
  final List<RoomPlayer> players;
  final ValueChanged<String> onSend;

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final theme = Theme.of(context);
    final presets = app.config?.presets ?? const <ChatPreset>[];
    final textOf = {for (final p in presets) p.id: p.text};
    final nameOf = {for (final p in players) p.userId: p.name};
    final account = app.account;
    final exclusiveOk =
        account?.limits['exclusive_chat'] == true ||
        (account?.testMode ?? false);
    final shown = [
      for (final m in messages)
        if (!app.muted.contains(m.userId)) m,
    ];
    return Column(
      children: [
        Expanded(
          child: shown.isEmpty
              ? Center(child: Text(context.t('chat.room_empty')))
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final m = shown[shown.length - 1 - i];
                    return Padding(
                      padding: const EdgeInsets.symmetric(
                        vertical: AppSpacing.xs,
                      ),
                      child: Text.rich(
                        TextSpan(
                          children: [
                            TextSpan(
                              text: '${nameOf[m.userId] ?? ''}: ',
                              style: theme.textTheme.labelLarge,
                            ),
                            TextSpan(text: m.body ?? textOf[m.presetId] ?? ''),
                          ],
                        ),
                        style: theme.textTheme.bodyLarge,
                      ),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 180),
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: Wrap(
              spacing: AppSpacing.sm,
              runSpacing: AppSpacing.sm,
              children: [
                for (final p in presets)
                  ActionChip(
                    avatar: p.exclusive
                        ? Icon(
                            exclusiveOk ? Icons.workspace_premium : Icons.lock,
                            size: 16,
                          )
                        : null,
                    label: Text(p.text),
                    tooltip: p.exclusive && !exclusiveOk
                        ? context.t('chat.exclusive')
                        : null,
                    onPressed: p.exclusive && !exclusiveOk
                        ? null
                        : () => onSend(p.id),
                  ),
              ],
            ),
          ),
        ),
      ],
    );
  }
}
