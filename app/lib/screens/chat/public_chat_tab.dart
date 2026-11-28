import 'dart:async';

import 'package:brand/brand.dart';
import 'package:intl/intl.dart' as intl;
import 'package:material_ui/material_ui.dart';

import '../../backend/backend.dart';
import '../../core/app_state.dart';
import '../../core/texts.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import '../rooms/join_identity_screen.dart';
import '../rooms/room_ui.dart' show showRoomError, settingInt;

/// One chat for everyone: who is here, the pinned note, messages with the
/// writers' bots, room invitations, replies, «يكتب الآن», and the slow mode.
/// Guests read only. Tap a message to reply, mute or report.
class PublicChatTab extends StatefulWidget {
  const PublicChatTab({super.key});

  @override
  State<PublicChatTab> createState() => _PublicChatTabState();
}

class _PublicChatTabState extends State<PublicChatTab> {
  final _messages = <PublicMessage>[];
  final _input = TextEditingController();
  final _subs = <StreamSubscription<Object?>>[];
  ChatPresence _presence = const ChatPresence();
  PublicMessage? _replyTo;
  DateTime? _waitUntil;
  Timer? _tick;
  Timer? _typingOff;
  bool _loading = true;

  /// Kept for dispose(), which must not look up inherited widgets.
  Backend? _backend;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _backend = context.app.backend;
  }

  bool _sending = false;
  Object? _error;

  @override
  void initState() {
    super.initState();
    WidgetsBinding.instance.addPostFrameCallback((_) => _start());
  }

  Future<void> _start() async {
    final backend = context.app.backend;
    _subs
      ..add(
        backend.publicChat().listen((event) {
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
        }),
      )
      ..add(
        backend.publicPresence().listen((p) {
          if (mounted) setState(() => _presence = p);
        }),
      );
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
    for (final s in _subs) {
      s.cancel();
    }
    _tick?.cancel();
    _typingOff?.cancel();
    _backend?.setChatTyping(false).ignore();
    _input.dispose();
    super.dispose();
  }

  int get _waitSeconds {
    final until = _waitUntil;
    if (until == null) return 0;
    final left = until.difference(DateTime.now()).inMilliseconds;
    return left <= 0 ? 0 : (left / 1000).ceil();
  }

  void _typed(String text) {
    final backend = context.app.backend;
    _typingOff?.cancel();
    if (text.trim().isEmpty) {
      backend.setChatTyping(false).ignore();
      return;
    }
    backend.setChatTyping(true).ignore();
    _typingOff = Timer(
      const Duration(seconds: 3),
      () => backend.setChatTyping(false).ignore(),
    );
    setState(() {});
  }

  Future<void> _send(String text) async {
    final body = text.trim();
    if (body.isEmpty || _sending) return;
    if (_waitSeconds > 0) {
      gameSay(context, context.tc('chat.wait_note', {'n': _waitSeconds}));
      return;
    }
    final app = context.app;
    final gap = settingInt(context, 'chat.min_interval_ms', 0);
    setState(() => _sending = true);
    try {
      await app.backend.sendPublicChat(body, replyTo: _replyTo?.id);
      _input.clear();
      _typingOff?.cancel();
      app.backend.setChatTyping(false).ignore();
      if (!mounted) return;
      setState(() {
        _replyTo = null;
        _waitUntil = DateTime.now().add(Duration(milliseconds: gap));
      });
      _tick?.cancel();
      _tick = Timer.periodic(const Duration(seconds: 1), (t) {
        if (!mounted) return;
        setState(() {});
        if (_waitSeconds == 0) t.cancel();
      });
    } catch (e) {
      if (mounted) showRoomError(context, e);
    } finally {
      if (mounted) setState(() => _sending = false);
    }
  }

  Future<void> _menu(PublicMessage m, bool canWrite) async {
    final app = context.app;
    final mine = m.userId == app.backend.session?.userId;
    final choice = await showModalBottomSheet<String>(
      context: context,
      showDragHandle: true,
      builder: (sheet) =>
          _MessageSheet(message: m, mine: mine, canReply: canWrite, texts: app),
    );
    if (choice == null || !mounted) return;
    final messenger = ScaffoldMessenger.of(context);
    try {
      switch (choice) {
        case 'reply':
          setState(() => _replyTo = m);
        case 'report':
          await app.backend.reportMessage(m.id);
          messenger.showSnackBar(
            SnackBar(content: TintText(app.texts.tinted('chat.reported'))),
          );
        case 'mute':
          await app.muteUser(m.userId);
          messenger.showSnackBar(
            SnackBar(
              content: TintText(
                app.texts.tinted('chat.muted', {'name': m.name}),
              ),
            ),
          );
      }
    } catch (e) {
      if (mounted) showRoomError(context, e);
    }
  }

  /// Who is typing, by the names in the chat (never this player).
  String? _typingLine() {
    final app = context.app;
    if (!(app.config?.setting<bool>('chat.show_typing', true) ?? true)) {
      return null;
    }
    final me = app.backend.session?.userId;
    final ids = _presence.typing.where((id) => id != me).toList();
    if (ids.isEmpty) return null;
    final names = [
      for (final id in ids)
        ?_messages.reversed.where((m) => m.userId == id).firstOrNull?.name,
    ];
    return names.isEmpty
        ? context.tc('chat.typing_someone')
        : context.tc('chat.typing', {'names': names.take(2).join('، ')});
  }

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    final theme = Theme.of(context);
    final p = context.palette;
    final cfg = app.config;
    final me = app.backend.session?.userId;
    final canWrite =
        app.account?.limits['public_chat_write'] == true &&
        !(app.account?.isGuest ?? true);
    final shown = [
      for (final m in _messages)
        if (!app.muted.contains(m.userId)) m,
    ];
    final online = cfg?.setting<bool>('chat.show_online', true) ?? true;
    final pinTitle = cfg?.setting<String>('chat.pinned_title', '') ?? '';
    final pinText = cfg?.setting<String>('chat.pinned_text', '') ?? '';
    final typing = _typingLine();
    final gap = settingInt(context, 'chat.min_interval_ms', 0);
    final presets = (cfg?.setting<bool>('chat.public_presets', true) ?? true)
        ? [
            for (final x in cfg?.presets ?? const <ChatPreset>[])
              if (!x.exclusive || app.account?.limits['exclusive_chat'] == true)
                x,
          ]
        : const <ChatPreset>[];

    // Oldest first, with a line for each new day; the list draws it upside
    // down so it opens at the newest.
    final items = <Object>[];
    DateTime? day;
    for (final m in shown) {
      final d = m.createdAt.toLocal();
      final today = DateTime(d.year, d.month, d.day);
      if (day != today) {
        items.add(today);
        day = today;
      }
      items.add(m);
    }

    return SafeArea(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.lg,
              AppSpacing.md,
              AppSpacing.lg,
              AppSpacing.sm,
            ),
            child: Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      AppText(
                        'nav.chat',
                        style: theme.textTheme.headlineMedium,
                      ),
                      if (online && _presence.online > 0)
                        Row(
                          children: [
                            const _LiveDot(),
                            const SizedBox(width: AppSpacing.xs + 2),
                            Flexible(
                              child: TintText(
                                context.tc('chat.online', {
                                  'n': _presence.online,
                                }),
                                style: theme.textTheme.labelMedium?.copyWith(
                                  color: p.sub,
                                ),
                              ),
                            ),
                          ],
                        ),
                    ],
                  ),
                ),
                IconButton.filledTonal(
                  tooltip: context.t('chat.rules_title'),
                  style: IconButton.styleFrom(
                    backgroundColor: Colors.white.withValues(alpha: .1),
                    foregroundColor: Colors.white,
                  ),
                  onPressed: () => showDialog<void>(
                    context: context,
                    builder: (dialog) => AlertDialog(
                      title: TintText(context.tc('chat.rules_title')),
                      content: TintText(context.tc('chat.rules')),
                      actions: [
                        TextButton(
                          onPressed: () => Navigator.pop(dialog),
                          child: TintText(context.tc('common.ok')),
                        ),
                      ],
                    ),
                  ),
                  icon: const Icon(Icons.info_rounded),
                ),
              ],
            ),
          ),
          if (pinTitle.isNotEmpty || pinText.isNotEmpty)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: _Pinned(title: pinTitle, text: pinText),
            ),
          Expanded(
            child: _loading
                ? const Center(child: CircularProgressIndicator())
                : _error != null
                ? Center(
                    child: TextButton.icon(
                      onPressed: () {
                        setState(() {
                          _error = null;
                          _loading = true;
                        });
                        for (final s in _subs) {
                          s.cancel();
                        }
                        _subs.clear();
                        _start();
                      },
                      icon: const Icon(Icons.refresh_rounded),
                      label: TintText(context.tc('common.retry')),
                    ),
                  )
                : items.isEmpty
                ? Center(
                    child: TintText(
                      context.tc('chat.empty'),
                      style: theme.textTheme.bodyLarge?.copyWith(color: p.sub),
                    ),
                  )
                : ListView.builder(
                    reverse: true,
                    padding: const EdgeInsets.fromLTRB(
                      AppSpacing.md,
                      AppSpacing.sm,
                      AppSpacing.md,
                      AppSpacing.sm,
                    ),
                    itemCount: items.length,
                    itemBuilder: (context, i) {
                      final item = items[items.length - 1 - i];
                      if (item is DateTime) return _Day(day: item);
                      final m = item as PublicMessage;
                      return Padding(
                        padding: const EdgeInsets.only(bottom: AppSpacing.sm),
                        child: m.kind == 'invite' && m.invite != null
                            ? _InviteCard(message: m)
                            : _Bubble(
                                message: m,
                                mine: m.userId == me,
                                onTap: () => _menu(m, canWrite),
                              ),
                      );
                    },
                  ),
          ),
          if (typing != null)
            Padding(
              padding: const EdgeInsets.symmetric(horizontal: AppSpacing.lg),
              child: Row(
                children: [
                  const _Dots(),
                  const SizedBox(width: AppSpacing.xs + 2),
                  Flexible(
                    child: TintText(
                      typing,
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
                    ),
                  ),
                ],
              ),
            ),
          Padding(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.xs,
              AppSpacing.md,
              AppSpacing.sm,
            ),
            child: !canWrite
                ? TintText(
                    context.tc('chat.guest_read_only'),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(color: p.sub),
                  )
                : Column(
                    mainAxisSize: MainAxisSize.min,
                    crossAxisAlignment: CrossAxisAlignment.stretch,
                    children: [
                      if (_replyTo != null)
                        _ReplyBar(
                          message: _replyTo!,
                          onCancel: () => setState(() => _replyTo = null),
                        ),
                      if (presets.isNotEmpty)
                        SizedBox(
                          height: 40,
                          child: ListView(
                            scrollDirection: Axis.horizontal,
                            children: [
                              for (final x in presets)
                                Padding(
                                  padding: const EdgeInsetsDirectional.only(
                                    end: AppSpacing.xs + 2,
                                  ),
                                  child: ActionChip(
                                    label: TintText(x.text),
                                    onPressed: _sending
                                        ? null
                                        : () => _send(x.text),
                                  ),
                                ),
                            ],
                          ),
                        ),
                      const SizedBox(height: AppSpacing.xs + 2),
                      _InputPill(
                        controller: _input,
                        waiting: _waitSeconds,
                        busy: _sending,
                        maxLength: settingInt(context, 'chat.max_length', 200),
                        onChanged: _typed,
                        onSend: () => _send(_input.text),
                      ),
                      if (gap >= 1000)
                        Padding(
                          padding: const EdgeInsets.only(top: AppSpacing.xs),
                          child: TintText(
                            context.tc('chat.slow', {
                              'n': (gap / 1000).round(),
                            }),
                            textAlign: TextAlign.center,
                            style: theme.textTheme.labelSmall?.copyWith(
                              color: Colors.white.withValues(alpha: .45),
                            ),
                          ),
                        ),
                    ],
                  ),
          ),
        ],
      ),
    );
  }
}

/// A short note at the bottom of the screen.
void gameSay(BuildContext context, String text) =>
    ScaffoldMessenger.of(context)
        .showSnackBar(SnackBar(content: TintText(text)));

class _LiveDot extends StatefulWidget {
  const _LiveDot();

  @override
  State<_LiveDot> createState() => _LiveDotState();
}

class _LiveDotState extends State<_LiveDot>
    with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 800),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c
        ..stop()
        ..value = 1;
    } else if (!_c.isAnimating) {
      _c.repeat(reverse: true);
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => FadeTransition(
    opacity: Tween<double>(begin: .35, end: 1).animate(_c),
    child: Container(
      width: 8,
      height: 8,
      decoration: BoxDecoration(
        color: BrandColors.success,
        shape: BoxShape.circle,
        boxShadow: [
          BoxShadow(
            color: BrandColors.success.withValues(alpha: .8),
            blurRadius: 8,
          ),
        ],
      ),
    ),
  );
}

/// Three dots that hop while someone types.
class _Dots extends StatefulWidget {
  const _Dots();

  @override
  State<_Dots> createState() => _DotsState();
}

class _DotsState extends State<_Dots> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(
    vsync: this,
    duration: const Duration(milliseconds: 1000),
  );

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (Motion.reduced(context)) {
      _c.stop();
    } else if (!_c.isAnimating) {
      _c.repeat();
    }
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => AnimatedBuilder(
    animation: _c,
    builder: (context, _) => Row(
      mainAxisSize: MainAxisSize.min,
      children: [
        for (var i = 0; i < 3; i++)
          Transform.translate(
            offset: Offset(
              0,
              -3 *
                  (1 - ((_c.value - i * .15) * 2 - 1).abs())
                      .clamp(0.0, 1.0)
                      .toDouble(),
            ),
            child: Container(
              width: 5,
              height: 5,
              margin: const EdgeInsets.symmetric(horizontal: 1),
              decoration: BoxDecoration(
                color: context.palette.sub,
                shape: BoxShape.circle,
              ),
            ),
          ),
      ],
    ),
  );
}

class _Pinned extends StatelessWidget {
  const _Pinned({required this.title, required this.text});

  final String title;
  final String text;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg + 4),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            p.title.withValues(alpha: .18),
            p.title.withValues(alpha: .06),
          ],
        ),
        border: Border.all(color: p.title.withValues(alpha: .4)),
      ),
      child: Row(
        children: [
          Container(
            width: 32,
            height: 32,
            decoration: BoxDecoration(
              color: p.title,
              borderRadius: BorderRadius.circular(10),
            ),
            child: Icon(Icons.push_pin_rounded, size: 16, color: p.ink),
          ),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                if (title.isNotEmpty)
                  TintText(
                    title,
                    style: theme.textTheme.titleSmall?.copyWith(color: p.title),
                  ),
                if (text.isNotEmpty)
                  TintText(
                    text,
                    style: theme.textTheme.bodySmall?.copyWith(color: p.sub),
                  ),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

class _Day extends StatelessWidget {
  const _Day({required this.day});

  final DateTime day;

  @override
  Widget build(BuildContext context) {
    final now = DateTime.now();
    final today = DateTime(now.year, now.month, now.day);
    final label = day == today
        ? context.tc('chat.today')
        : day == today.subtract(const Duration(days: 1))
        ? context.tc('chat.yesterday')
        : intl.DateFormat.MMMd('ar').format(day);
    return Center(
      child: Container(
        margin: const EdgeInsets.only(bottom: AppSpacing.sm),
        padding: const EdgeInsets.symmetric(
          horizontal: AppSpacing.md,
          vertical: 2,
        ),
        decoration: ShapeDecoration(
          shape: const StadiumBorder(),
          color: Colors.white.withValues(alpha: .08),
        ),
        child: TintText(
          label,
          style: Theme.of(context).textTheme.labelSmall
              ?.copyWith(color: context.palette.sub),
        ),
      ),
    );
  }
}

/// One message: the writer's bot, a bubble with name (crown for gold, a
/// badge for staff), the quoted reply, the text and the time. Mine sit on
/// the other side in the action colour.
class _Bubble extends StatelessWidget {
  const _Bubble({
    required this.message,
    required this.mine,
    required this.onTap,
  });

  final PublicMessage message;
  final bool mine;
  final VoidCallback onTap;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final m = message;
    final staff = m.badge != null;
    const corner = Radius.circular(18);
    const tail = Radius.circular(6);
    final bg = mine
        ? p.accent
        : staff
        ? BrandColors.success.withValues(alpha: .16)
        : Colors.white.withValues(alpha: .08);
    final nameColor = mine
        ? Colors.white.withValues(alpha: .85)
        : m.gold
        ? p.title
        : Color.lerp(p.sub, p.mode('by_format', index: 1).$1, .4)!;
    final bot = QuizBot(look: BotLook.fromMap(m.bot), size: 36);
    final bubble = Flexible(
      child: Semantics(
        button: true,
        label: AppTexts.plain(
          context.t('chat.message_semantics', {'name': m.name}),
        ),
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: onTap,
          child: Container(
            padding: const EdgeInsets.fromLTRB(
              AppSpacing.md,
              AppSpacing.sm,
              AppSpacing.md,
              AppSpacing.xs + 2,
            ),
            decoration: BoxDecoration(
              color: bg,
              borderRadius: BorderRadiusDirectional.only(
                topStart: corner,
                topEnd: corner,
                bottomStart: mine ? corner : tail,
                bottomEnd: mine ? tail : corner,
              ),
              border: Border.all(
                color: mine
                    ? Colors.transparent
                    : staff
                    ? BrandColors.success.withValues(alpha: .4)
                    : Colors.white.withValues(alpha: .1),
              ),
            ),
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                Wrap(
                  spacing: AppSpacing.xs,
                  crossAxisAlignment: WrapCrossAlignment.center,
                  children: [
                    TintText(
                      mine ? context.tc('game.you') : m.name,
                      style: theme.textTheme.labelSmall?.copyWith(
                        color: nameColor,
                      ),
                    ),
                    if (m.gold)
                      Icon(
                        Icons.workspace_premium_rounded,
                        size: 13,
                        color: p.title,
                        semanticLabel: context.goldWord,
                      ),
                    if (staff)
                      Container(
                        padding: const EdgeInsets.symmetric(horizontal: 6),
                        decoration: const ShapeDecoration(
                          shape: StadiumBorder(),
                          color: BrandColors.success,
                        ),
                        child: Row(
                          mainAxisSize: MainAxisSize.min,
                          children: [
                            const Icon(
                              Icons.shield_rounded,
                              size: 10,
                              color: Colors.white,
                            ),
                            const SizedBox(width: 2),
                            TintText(
                              m.badge!,
                              style: theme.textTheme.labelSmall?.copyWith(
                                color: Colors.white,
                                fontSize: 10,
                              ),
                            ),
                          ],
                        ),
                      ),
                  ],
                ),
                if (m.reply != null)
                  Container(
                    margin: const EdgeInsets.only(top: 3),
                    padding: const EdgeInsets.symmetric(
                      horizontal: AppSpacing.sm,
                      vertical: 3,
                    ),
                    decoration: BoxDecoration(
                      color: Colors.black.withValues(alpha: .18),
                      borderRadius: BorderRadius.circular(6),
                      border: BorderDirectional(
                        start: BorderSide(color: p.title, width: 3),
                      ),
                    ),
                    child: TintText(
                      '${m.reply!.name}: ${m.reply!.body ?? context.tc('chat.reply_deleted')}',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
                    ),
                  ),
                TintText(
                  m.body,
                  style: theme.textTheme.bodyMedium?.copyWith(height: 1.6),
                ),
                Align(
                  alignment: AlignmentDirectional.centerEnd,
                  child: TintText(
                    intl.DateFormat.jm('ar').format(m.createdAt.toLocal()),
                    style: theme.textTheme.labelSmall?.copyWith(
                      color: Colors.white.withValues(alpha: .5),
                      fontSize: 10,
                    ),
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
    return Row(
      mainAxisAlignment: mine ? MainAxisAlignment.end : MainAxisAlignment.start,
      crossAxisAlignment: CrossAxisAlignment.end,
      children: mine
          ? [
              const SizedBox(width: AppSpacing.xxl),
              bubble,
              const SizedBox(width: AppSpacing.sm),
              bot,
            ]
          : [
              bot,
              const SizedBox(width: AppSpacing.sm),
              bubble,
              const SizedBox(width: AppSpacing.xxl),
            ],
    );
  }
}

/// A room shared in the chat, with «انضم».
class _InviteCard extends StatelessWidget {
  const _InviteCard({required this.message});

  final PublicMessage message;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final room = message.invite!;
    return Container(
      padding: const EdgeInsets.all(AppSpacing.sm + 2),
      decoration: BoxDecoration(
        borderRadius: BorderRadius.circular(AppRadius.lg + 4),
        gradient: LinearGradient(
          begin: AlignmentDirectional.topStart,
          end: AlignmentDirectional.bottomEnd,
          colors: [
            p.accent.withValues(alpha: .28),
            p.mode('by_format', index: 1).$1.withValues(alpha: .22),
          ],
        ),
        border: Border.all(color: Colors.white.withValues(alpha: .14)),
      ),
      child: Row(
        children: [
          QuizBot(look: BotLook.fromMap(message.bot), size: 40),
          const SizedBox(width: AppSpacing.sm + 2),
          Expanded(
            child: Column(
              crossAxisAlignment: CrossAxisAlignment.start,
              children: [
                TintText(
                  context.tc('chat.invite_by', {'name': message.name}),
                  style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
                ),
                TintText(
                  room.modeName,
                  style: theme.textTheme.titleSmall,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                ),
                TintText(
                  context.tc('chat.invite_info', {
                    'code': room.code,
                    'n': room.players,
                    'm': room.maxPlayers,
                  }),
                  style: theme.textTheme.labelSmall?.copyWith(color: p.sub),
                ),
              ],
            ),
          ),
          const SizedBox(width: AppSpacing.sm),
          PillButton(
            expand: false,
            height: 40,
            icon: room.open ? Icons.play_arrow_rounded : null,
            color: room.open ? null : Colors.white.withValues(alpha: .12),
            label: context.tc(room.open ? 'chat.join' : 'chat.invite_closed'),
            onPressed: room.open
                ? () => Navigator.of(context).push(
                    MaterialPageRoute<void>(
                      builder: (_) => JoinIdentityScreen(code: room.code),
                    ),
                  )
                : null,
          ),
        ],
      ),
    );
  }
}

class _ReplyBar extends StatelessWidget {
  const _ReplyBar({required this.message, required this.onCancel});

  final PublicMessage message;
  final VoidCallback onCancel;

  @override
  Widget build(BuildContext context) => Container(
    margin: const EdgeInsets.only(bottom: AppSpacing.xs + 2),
    padding: const EdgeInsetsDirectional.only(start: AppSpacing.sm),
    decoration: BoxDecoration(
      color: Colors.white.withValues(alpha: .08),
      borderRadius: BorderRadius.circular(AppRadius.md + 2),
    ),
    child: Row(
      children: [
        const Icon(Icons.reply_rounded, size: 16),
        const SizedBox(width: AppSpacing.xs + 2),
        Expanded(
          child: TintText(
            context.tc('chat.replying', {
              'name': message.name,
              'text': message.body,
            }),
            maxLines: 1,
            overflow: TextOverflow.ellipsis,
            style: Theme.of(context).textTheme.labelMedium
                ?.copyWith(color: context.palette.sub),
          ),
        ),
        IconButton(
          tooltip: context.t('chat.reply_cancel'),
          onPressed: onCancel,
          icon: const Icon(Icons.close_rounded, size: 18),
        ),
      ],
    ),
  );
}

/// The white input pill with the round send button; while the slow mode
/// waits it says how long.
class _InputPill extends StatelessWidget {
  const _InputPill({
    required this.controller,
    required this.waiting,
    required this.busy,
    required this.maxLength,
    required this.onChanged,
    required this.onSend,
  });

  final TextEditingController controller;
  final int waiting;
  final bool busy;
  final int maxLength;
  final ValueChanged<String> onChanged;
  final VoidCallback onSend;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    final hintKey = waiting > 0 ? 'chat.wait' : 'chat.hint';
    final ready = waiting == 0 && !busy;
    return Container(
      height: 50,
      padding: const EdgeInsetsDirectional.only(
        start: AppSpacing.lg,
        end: AppSpacing.xs,
      ),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: Colors.white,
        shadows: [
          BoxShadow(
            color: Colors.black.withValues(alpha: .5),
            blurRadius: 28,
            spreadRadius: -16,
            offset: const Offset(0, 14),
          ),
        ],
      ),
      child: Row(
        children: [
          Expanded(
            child: TextField(
              controller: controller,
              maxLength: maxLength,
              onChanged: onChanged,
              textInputAction: TextInputAction.send,
              onSubmitted: (_) => onSend(),
              style: TextStyle(color: p.ink, fontWeight: FontWeight.w500),
              decoration: InputDecoration(
                hintText: context.t(hintKey, {'n': waiting}),
                hintStyle: TextStyle(
                  color:
                      context.textColor(hintKey) ?? p.ink.withValues(alpha: .5),
                ),
                counterText: '',
                filled: false,
                border: InputBorder.none,
                enabledBorder: InputBorder.none,
                focusedBorder: InputBorder.none,
              ),
            ),
          ),
          IconButton.filled(
            tooltip: context.t('chat.send'),
            style: IconButton.styleFrom(
              backgroundColor: ready ? p.accent : p.ink.withValues(alpha: .35),
              foregroundColor: Colors.white,
              fixedSize: const Size.square(40),
            ),
            onPressed: ready ? onSend : null,
            icon: const Icon(Icons.send_rounded, size: 18),
          ),
        ],
      ),
    );
  }
}

/// Tap on a message: reply, mute or report.
class _MessageSheet extends StatelessWidget {
  const _MessageSheet({
    required this.message,
    required this.mine,
    required this.canReply,
    required this.texts,
  });

  final PublicMessage message;
  final bool mine;
  final bool canReply;
  final AppState texts;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final danger = theme.colorScheme.error;
    String tc(String key, [Map<String, Object?> params = const {}]) =>
        texts.texts.tinted(key, params);
    Widget action(String value, IconData icon, String label, [Color? color]) =>
        Padding(
          padding: const EdgeInsets.only(top: AppSpacing.sm),
          child: SoftCard(
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.md,
              vertical: AppSpacing.md,
            ),
            onTap: () => Navigator.pop(context, value),
            child: Row(
              children: [
                Icon(icon, size: 20, color: color),
                const SizedBox(width: AppSpacing.md),
                Expanded(
                  child: TintText(
                    label,
                    style: theme.textTheme.titleSmall?.copyWith(color: color),
                  ),
                ),
              ],
            ),
          ),
        );
    return SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          0,
          AppSpacing.lg,
          AppSpacing.lg,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            Row(
              children: [
                AppScope(
                  state: texts,
                  child: QuizBot(look: BotLook.fromMap(message.bot), size: 40),
                ),
                const SizedBox(width: AppSpacing.sm + 2),
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TintText(
                        mine ? tc('chat.yours') : message.name,
                        style: theme.textTheme.titleMedium,
                      ),
                      TintText(
                        message.body,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodySmall,
                      ),
                    ],
                  ),
                ),
              ],
            ),
            if (canReply)
              action('reply', Icons.reply_rounded, tc('chat.reply')),
            if (!mine) ...[
              action(
                'mute',
                Icons.volume_off_rounded,
                tc('chat.mute', {'name': message.name}),
              ),
              action('report', Icons.flag_rounded, tc('chat.report'), danger),
            ],
          ],
        ),
      ),
    );
  }
}
