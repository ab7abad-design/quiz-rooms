import 'dart:async';

import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/tint_text.dart';
import '../account_tab.dart' show PlayerAvatar;
import '../rooms/room_ui.dart' show showRoomError;

/// One free-text chat room for everyone. Guests read only. Long-press a
/// message to report it or mute its writer.
class PublicChatTab extends StatefulWidget {
  const PublicChatTab({super.key});

  @override
  State<PublicChatTab> createState() => _PublicChatTabState();
}

class _PublicChatTabState extends State<PublicChatTab> {
  final _messages = <PublicMessage>[];
  final _input = TextEditingController();
  StreamSubscription<PublicChatEvent>? _sub;
  bool _loading = true;
  bool _sending = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final backend = context.app.backend;
    _sub = backend.publicChat().listen((event) {
      if (!mounted) return;
      setState(() {
        switch (event) {
          case PublicMessageAdded(:final message):
            if (_messages.every((m) => m.id != message.id)) {
              _messages.add(message);
            }
          case PublicMessageDeleted(:final id):
            _messages.removeWhere((m) => m.id == id);
        }
      });
    });
    try {
      final history = await backend.publicChatHistory();
      if (!mounted) return;
      setState(() {
        final live = {for (final m in _messages) m.id};
        _messages.insertAll(0, history.where((m) => !live.contains(m.id)));
        _loading = false;
      });
    } catch (e) {
      if (mounted) {
        setState(() {
          _error = e;
          _loading = false;
        });
      }
    }
  }

  @override
  void dispose() {
    _sub?.cancel();
    _input.dispose();
    super.dispose();
  }

  Future<void> _send() async {
    final text = _input.text.trim();
    if (text.isEmpty) return;
    setState(() => _sending = true);
    try {
      await context.app.backend.sendPublicChat(text);
      _input.clear();
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _messageMenu(PublicMessage m) async {
    final app = context.app;
    if (m.userId == app.backend.session?.userId) return;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheetContext) => SafeArea(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            ListTile(
              leading: const Icon(Icons.flag_outlined),
              title: TintText(context.tc('chat.report')),
              onTap: () => Navigator.pop(sheetContext, 'report'),
            ),
            ListTile(
              leading: const Icon(Icons.volume_off_outlined),
              title: TintText(context.tc('chat.mute', {'name': m.name})),
              onTap: () => Navigator.pop(sheetContext, 'mute'),
            ),
          ],
        ),
      ),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      if (choice == 'report') {
        await app.backend.reportMessage(m.id);
        messenger.showSnackBar(
          SnackBar(content: TintText(app.t('chat.reported'))),
        );
      } else {
        await app.muteUser(m.userId);
        messenger.showSnackBar(
          SnackBar(content: TintText(app.t('chat.muted', {'name': m.name}))),
        );
      }
    } catch (e) {
      if (mounted) showRoomError(context, e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final theme = Theme.of(context);
    final canWrite =
        app.account?.limits['public_chat_write'] == true &&
        !(app.account?.isGuest ?? true);
    final shown = [
      for (final m in _messages)
        if (!app.muted.contains(m.userId)) m,
    ];
    final time = intl.DateFormat.Hm('ar');
    return Column(
      children: [
        Expanded(
          child: _loading
              ? const Center(child: CircularProgressIndicator())
              : _error != null
              ? Center(child: TintText(context.tc('common.error')))
              : shown.isEmpty
              ? Center(child: TintText(context.tc('chat.empty')))
              : ListView.builder(
                  reverse: true,
                  padding: const EdgeInsets.all(AppSpacing.md),
                  itemCount: shown.length,
                  itemBuilder: (context, i) {
                    final m = shown[shown.length - 1 - i];
                    final mine = m.userId == app.backend.session?.userId;
                    return InkWell(
                      onLongPress: () => _messageMenu(m),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.xs,
                        ),
                        child: Row(
                          crossAxisAlignment: CrossAxisAlignment.start,
                          children: [
                            PlayerAvatar(
                              url: m.photoUrl ?? app.avatarUrls[m.avatarId],
                              radius: 18,
                            ),
                            const SizedBox(width: AppSpacing.sm),
                            Expanded(
                              child: Column(
                                crossAxisAlignment: CrossAxisAlignment.start,
                                children: [
                                  Wrap(
                                    spacing: AppSpacing.sm,
                                    crossAxisAlignment:
                                        WrapCrossAlignment.center,
                                    children: [
                                      TintText(
                                        m.name,
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(
                                              color: mine
                                                  ? theme.colorScheme.primary
                                                  : null,
                                            ),
                                      ),
                                      if (m.badge != null)
                                        _Badge(text: m.badge!),
                                      TintText(
                                        time.format(m.createdAt.toLocal()),
                                        style: theme.textTheme.bodySmall,
                                      ),
                                    ],
                                  ),
                                  TintText(
                                    m.body,
                                    style: theme.textTheme.bodyLarge,
                                  ),
                                ],
                              ),
                            ),
                          ],
                        ),
                      ),
                    );
                  },
                ),
        ),
        const Divider(height: 1),
        SafeArea(
          top: false,
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.sm),
            child: canWrite
                ? Row(
                    children: [
                      Expanded(
                        child: TextField(
                          controller: _input,
                          maxLength:
                              (app.config?.setting<num>(
                                        'chat.max_length',
                                        200,
                                      ) ??
                                      200)
                                  .toInt(),
                          minLines: 1,
                          maxLines: 3,
                          textInputAction: TextInputAction.send,
                          onSubmitted: (_) => _send(),
                          decoration: InputDecoration(
                            hintText: context.t('chat.hint'),
                            hintStyle: TextStyle(
                              color: context.textColor('chat.hint'),
                            ),
                            counterText: '',
                          ),
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      IconButton.filled(
                        tooltip: context.t('chat.send'),
                        onPressed: _sending ? null : _send,
                        // Mirrors automatically in RTL.
                        icon: const Icon(Icons.send),
                      ),
                    ],
                  )
                : Padding(
                    padding: const EdgeInsets.all(AppSpacing.sm),
                    child: TintText(
                      context.tc('chat.guest_read_only'),
                      textAlign: TextAlign.center,
                    ),
                  ),
          ),
        ),
      ],
    );
  }
}

class _Badge extends StatelessWidget {
  const _Badge({required this.text});

  final String text;

  @override
  Widget build(BuildContext context) {
    final scheme = Theme.of(context).colorScheme;
    return Container(
      padding: const EdgeInsets.symmetric(
        horizontal: AppSpacing.sm,
        vertical: 2,
      ),
      decoration: BoxDecoration(
        color: scheme.tertiaryContainer,
        borderRadius: BorderRadius.circular(AppRadius.sm),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          Icon(Icons.shield, size: 12, color: scheme.onTertiaryContainer),
          const SizedBox(width: 2),
          TintText(
            text,
            style: Theme.of(context).textTheme.labelSmall
                ?.copyWith(color: scheme.onTertiaryContainer),
          ),
        ],
      ),
    );
  }
}
