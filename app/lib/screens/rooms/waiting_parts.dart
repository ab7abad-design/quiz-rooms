import 'package:brand/brand.dart';
import 'package:flutter/services.dart';
import 'package:game_core/game_core.dart';
import 'package:material_ui/material_ui.dart';
import 'package:share_plus/share_plus.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../../ui/game_icons.dart';
import '../../ui/look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/quiz_bot.dart';
import '../../ui/soft_card.dart';
import '../../ui/speech_bubble.dart';
import '../../ui/tint_text.dart';
import 'room_ui.dart';
import '../../ui/haptics.dart';

/// A team's name and colour: the leader's name for it, else the dashboard's
/// default (teams.tN_name / teams.tN_color), else «الفريق N».
(String, Color) teamLook(BuildContext context, RoomSnapshot room, int team) {
  final cfg = context.app.config;
  final named = room.teamNames[team];
  final fallback = cfg?.setting<String>('teams.t${team}_name', '') ?? '';
  final name = (named?.isNotEmpty ?? false)
      ? named!
      : fallback.isNotEmpty
      ? fallback
      : context.tc('waiting.team_n', {'n': team});
  final tiles = context.palette.tiles;
  final color =
      GamePalette.parseColor(cfg?.settings['teams.t${team}_color']) ??
      tiles[(team - 1) % tiles.length];
  return (name, color);
}

/// One player: bot, name, host crown, ready check, chat bubble above.
class PlayerBadge extends StatelessWidget {
  const PlayerBadge({
    super.key,
    required this.player,
    required this.isHost,
    required this.isMe,
    required this.away,
    this.bubble,
    this.onTap,
    this.size = 52,
    this.leader = false,
  });

  final RoomPlayer player;
  final bool isHost;
  final bool isMe;
  final bool away;
  final String? bubble;
  final VoidCallback? onTap;
  final double size;
  final bool leader;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return Semantics(
      button: onTap != null,
      label: [
        player.name,
        if (isHost) context.t('waiting.host'),
        if (leader) context.t('waiting.leader'),
        if (player.ready) context.t('waiting.ready'),
        if (away) context.t('waiting.away'),
      ].join('، '),
      child: GestureDetector(
        onTap: onTap,
        child: AnimatedOpacity(
          duration: Motion.fast,
          opacity: away ? .4 : 1,
          child: SizedBox(
            width: size + 24,
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                // A bubble may be taller than its slot: it grows upwards.
                SizedBox(
                  height: 44,
                  child: OverflowBox(
                    maxHeight: 120,
                    alignment: Alignment.bottomCenter,
                    child: AnimatedSwitcher(
                      duration: Motion.of(context, Motion.fast),
                      child: bubble == null
                          ? const SizedBox.shrink()
                          : SpeechBubble(
                              key: ValueKey(bubble),
                              text: bubble!,
                              maxWidth: 120,
                            ),
                    ),
                  ),
                ),
                Stack(
                  clipBehavior: Clip.none,
                  children: [
                    Container(
                      width: size,
                      height: size,
                      padding: const EdgeInsets.all(3),
                      decoration: BoxDecoration(
                        color: Colors.white.withValues(alpha: .08),
                        shape: BoxShape.circle,
                        border: Border.all(
                          color: isMe
                              ? Colors.white
                              : Colors.white.withValues(alpha: .12),
                          width: isMe ? 2 : 1,
                        ),
                      ),
                      child: QuizBot(look: BotLook.fromMap(player.bot)),
                    ),
                    if (isHost || leader)
                      PositionedDirectional(
                        top: -8,
                        start: -4,
                        child: Icon(
                          Icons.workspace_premium_rounded,
                          size: 20,
                          color: p.gold,
                        ),
                      ),
                    if (player.ready)
                      PositionedDirectional(
                        bottom: -2,
                        end: -2,
                        child: Container(
                          decoration: BoxDecoration(
                            color: const Color(0xFF2FD279),
                            shape: BoxShape.circle,
                            border: Border.all(color: p.bg2, width: 2),
                          ),
                          child: Icon(
                            Icons.check_rounded,
                            size: 16,
                            color: p.ink,
                          ),
                        ),
                      ),
                  ],
                ),
                const SizedBox(height: AppSpacing.xs),
                TintText(
                  player.name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.labelMedium?.copyWith(
                    color: isMe ? Colors.white : p.sub,
                  ),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

/// The dashed «+» seat that invites friends.
class InviteSlot extends StatelessWidget {
  const InviteSlot({super.key, required this.onTap, this.size = 52});

  final VoidCallback onTap;
  final double size;

  @override
  Widget build(BuildContext context) => Tooltip(
    message: context.t('waiting.invite'),
    child: Pressable(
      onTap: onTap,
      child: SizedBox(
        width: size + 24,
        child: Column(
          children: [
            const SizedBox(height: 44),
            CustomPaint(
              painter: _Dashed(color: Colors.white.withValues(alpha: .4)),
              child: SizedBox(
                width: size,
                height: size,
                child: const Icon(Icons.add_rounded, color: Colors.white70),
              ),
            ),
          ],
        ),
      ),
    ),
  );
}

class _Dashed extends CustomPainter {
  _Dashed({required this.color});

  final Color color;

  @override
  void paint(Canvas canvas, Size size) {
    final paint = Paint()
      ..color = color
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1.6;
    final rect = Offset.zero & size;
    final path = Path()
      ..addRRect(
        RRect.fromRectAndRadius(
          rect.deflate(1),
          Radius.circular(size.shortestSide / 2),
        ),
      );
    for (final m in path.computeMetrics()) {
      for (var d = 0.0; d < m.length; d += 9) {
        canvas.drawPath(m.extractPath(d, d + 5), paint);
      }
    }
  }

  @override
  bool shouldRepaint(_Dashed old) => old.color != color;
}

/// The host's «تكوين الفرق» card: solo/teams, number of teams, joining
/// (free / random), shuffle, and a note about leaders.
class TeamSetupCard extends StatelessWidget {
  const TeamSetupCard({
    super.key,
    required this.room,
    required this.busy,
    required this.maxTeams,
    required this.onTeams,
    required this.onCount,
    required this.onJoin,
    required this.onShuffle,
  });

  final RoomSnapshot room;
  final bool busy;
  final int maxTeams;
  final ValueChanged<bool> onTeams;
  final ValueChanged<int> onCount;
  final ValueChanged<String> onJoin;
  final VoidCallback onShuffle;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    return SoftCard(
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          SegmentedButton<bool>(
            showSelectedIcon: false,
            segments: [
              ButtonSegment(
                value: false,
                label: TintText(context.tc('waiting.solo')),
              ),
              ButtonSegment(
                value: true,
                label: TintText(context.tc('waiting.teams_mode')),
              ),
            ],
            selected: {room.teamsEnabled},
            onSelectionChanged: busy ? null : (s) => onTeams(s.single),
          ),
          if (room.teamsEnabled) ...[
            const SizedBox(height: AppSpacing.md),
            TintText(
              context.tc('waiting.team_setup'),
              style: theme.textTheme.titleSmall,
            ),
            const SizedBox(height: AppSpacing.xs),
            Row(
              children: [
                Expanded(
                  child: Column(
                    crossAxisAlignment: CrossAxisAlignment.start,
                    children: [
                      TintText(context.tc('waiting.teams_count')),
                      TintText(
                        context.tc('waiting.per_team', {
                          'n': room.teamCapacity,
                        }),
                        style: theme.textTheme.bodySmall?.copyWith(
                          color: p.sub,
                        ),
                      ),
                    ],
                  ),
                ),
                IconButton(
                  tooltip: '−',
                  onPressed: busy || room.teamCount <= 2
                      ? null
                      : () => onCount(room.teamCount - 1),
                  icon: const Icon(Icons.remove_circle_outline_rounded),
                ),
                TintText(
                  '${room.teamCount}',
                  style: theme.textTheme.titleLarge,
                ),
                IconButton(
                  tooltip: '+',
                  onPressed: busy || room.teamCount >= maxTeams
                      ? null
                      : () => onCount(room.teamCount + 1),
                  icon: const Icon(Icons.add_circle_outline_rounded),
                ),
              ],
            ),
            const SizedBox(height: AppSpacing.sm),
            SegmentedButton<String>(
              showSelectedIcon: false,
              segments: [
                ButtonSegment(
                  value: 'free',
                  label: TintText(context.tc('waiting.join_free')),
                ),
                ButtonSegment(
                  value: 'random',
                  label: TintText(context.tc('waiting.join_random')),
                ),
              ],
              selected: {room.teamJoin},
              onSelectionChanged: busy ? null : (s) => onJoin(s.single),
            ),
            const SizedBox(height: AppSpacing.sm),
            TextButton.icon(
              onPressed: busy ? null : onShuffle,
              icon: const Icon(Icons.shuffle_rounded),
              label: TintText(context.tc('waiting.shuffle')),
            ),
            TintText(
              context.tc('waiting.leader_note'),
              style: theme.textTheme.bodySmall?.copyWith(color: p.sub),
            ),
          ],
        ],
      ),
    );
  }
}

/// One team: name and colour, count, members (leader crown, ready check)
/// and empty dashed seats to join it.
class TeamCard extends StatelessWidget {
  const TeamCard({
    super.key,
    required this.room,
    required this.team,
    required this.me,
    required this.away,
    required this.bubbleFor,
    required this.onJoin,
    required this.onRename,
    required this.onPlayer,
  });

  final RoomSnapshot room;
  final int team;
  final String me;
  final bool Function(String userId) away;
  final String? Function(String userId) bubbleFor;

  /// null when this player may not move here.
  final VoidCallback? onJoin;

  /// null when this player may not rename the team.
  final VoidCallback? onRename;
  final void Function(RoomPlayer) onPlayer;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final (name, color) = teamLook(context, room, team);
    final members = room.players.where((p) => p.team == team).toList();
    final free = (room.teamCapacity - members.length).clamp(0, 3);
    return Container(
      padding: const EdgeInsets.all(AppSpacing.md),
      decoration: BoxDecoration(
        color: color.withValues(alpha: .16),
        borderRadius: BorderRadius.circular(AppRadius.card),
        border: Border.all(color: color.withValues(alpha: .5)),
      ),
      child: Column(
        crossAxisAlignment: CrossAxisAlignment.stretch,
        children: [
          Row(
            children: [
              Container(
                width: 12,
                height: 12,
                decoration: BoxDecoration(color: color, shape: BoxShape.circle),
              ),
              const SizedBox(width: AppSpacing.sm),
              Expanded(
                child: TintText(
                  name,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: theme.textTheme.titleMedium,
                ),
              ),
              TintText(
                '${members.length}/${room.teamCapacity}',
                textDirection: TextDirection.ltr,
                style: theme.textTheme.labelLarge?.copyWith(
                  color: context.palette.sub,
                ),
              ),
              if (onRename != null)
                IconButton(
                  tooltip: context.t('waiting.team_rename'),
                  visualDensity: VisualDensity.compact,
                  onPressed: onRename,
                  icon: const Icon(Icons.edit_rounded, size: 18),
                ),
            ],
          ),
          SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(
              crossAxisAlignment: CrossAxisAlignment.end,
              children: [
                for (final p in members)
                  PlayerBadge(
                    player: p,
                    isHost: false,
                    leader: p.teamLeader,
                    isMe: p.userId == me,
                    away: away(p.userId),
                    bubble: bubbleFor(p.userId),
                    size: 44,
                    onTap: p.userId == me ? null : () => onPlayer(p),
                  ),
                for (var i = 0; i < free; i++)
                  onJoin == null
                      ? const SizedBox(width: 68)
                      : InviteSlot(size: 44, onTap: onJoin!),
              ],
            ),
          ),
        ],
      ),
    );
  }
}

/// Category groups that fold open, each a 3-column grid of portrait cards.
class CategorySections extends StatefulWidget {
  const CategorySections({
    super.key,
    required this.groups,
    required this.room,
    required this.me,
    required this.canPick,
    required this.onToggle,
  });

  final List<CategoryGroup> groups;
  final RoomSnapshot room;
  final String me;

  /// Whether this player may change picks now (not ready, has a team...).
  final bool canPick;
  final void Function(String categoryId) onToggle;

  @override
  State<CategorySections> createState() => _CategorySectionsState();
}

class _CategorySectionsState extends State<CategorySections> {
  final Set<String> _closed = {};

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final room = widget.room;
    final mine = (room.picks[widget.me] ?? const <String>[]).toSet();
    final pickers = <String, List<RoomPlayer>>{};
    for (final e in room.picks.entries) {
      final who = room.player(e.key);
      if (who == null) continue;
      for (final c in e.value) {
        (pickers[c] ??= []).add(who);
      }
    }
    final account = context.app.account;
    return Column(
      crossAxisAlignment: CrossAxisAlignment.stretch,
      children: [
        for (var gi = 0; gi < widget.groups.length; gi++)
          Builder(
            builder: (context) {
              final g = widget.groups[gi];
              final open = !_closed.contains(g.id);
              final picked = g.categories
                  .where((c) => mine.contains(c.id))
                  .length;
              return Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: Column(
                  crossAxisAlignment: CrossAxisAlignment.stretch,
                  children: [
                    InkWell(
                      borderRadius: BorderRadius.circular(AppRadius.lg),
                      onTap: () => setState(
                        () => open ? _closed.add(g.id) : _closed.remove(g.id),
                      ),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(
                          vertical: AppSpacing.sm,
                        ),
                        child: Row(
                          children: [
                            IconTile(
                              icon: Icons.category_rounded,
                              color: p.tiles[gi % p.tiles.length],
                              size: 36,
                            ),
                            const SizedBox(width: AppSpacing.md),
                            Expanded(
                              child: TintText(
                                g.name,
                                style: theme.textTheme.titleMedium,
                              ),
                            ),
                            TintText(
                              '$picked/${g.categories.length}',
                              textDirection: TextDirection.ltr,
                              style: theme.textTheme.labelLarge?.copyWith(
                                color: p.sub,
                              ),
                            ),
                            AnimatedRotation(
                              turns: open ? .5 : 0,
                              duration: Motion.of(context, Motion.fast),
                              child: const Icon(Icons.expand_more_rounded),
                            ),
                          ],
                        ),
                      ),
                    ),
                    AnimatedSize(
                      duration: Motion.of(context, Motion.fast),
                      curve: Motion.smoothOut,
                      alignment: AlignmentDirectional.topStart,
                      child: !open
                          ? const SizedBox(width: double.infinity)
                          : GridView.count(
                              crossAxisCount: 3,
                              shrinkWrap: true,
                              physics: const NeverScrollableScrollPhysics(),
                              mainAxisSpacing: AppSpacing.sm,
                              crossAxisSpacing: AppSpacing.sm,
                              childAspectRatio: .74,
                              children: [
                                for (var ci = 0; ci < g.categories.length; ci++)
                                  Builder(
                                    builder: (context) {
                                      final c = g.categories[ci];
                                      final locked =
                                          !(account?.testMode ?? false) &&
                                          !c.openTo(account?.tierRank ?? 0);
                                      final others = [
                                        for (final w
                                            in pickers[c.id] ??
                                                const <RoomPlayer>[])
                                          if (w.userId != widget.me) w,
                                      ];
                                      final takenOnBoard =
                                          room.isBoard && others.isNotEmpty;
                                      return CategoryCard(
                                        category: c,
                                        color:
                                            p.tiles[(gi + ci) % p.tiles.length],
                                        mine: mine.contains(c.id),
                                        locked: locked,
                                        pickers: pickers[c.id] ?? const [],
                                        onTap:
                                            locked ||
                                                takenOnBoard ||
                                                !widget.canPick
                                            ? null
                                            : () => widget.onToggle(c.id),
                                      );
                                    },
                                  ),
                              ],
                            ),
                    ),
                  ],
                ),
              );
            },
          ),
      ],
    );
  }
}

/// A portrait category card: picture (or icon), name, ⓘ, white check when
/// mine, the bots of who picked it, and the gold lock when reserved.
class CategoryCard extends StatelessWidget {
  const CategoryCard({
    super.key,
    required this.category,
    required this.color,
    required this.mine,
    required this.locked,
    required this.pickers,
    required this.onTap,
  });

  final CategoryInfo category;
  final Color color;
  final bool mine;
  final bool locked;
  final List<RoomPlayer> pickers;
  final VoidCallback? onTap;

  void _info(BuildContext context) => showModalBottomSheet<void>(
    context: context,
    builder: (context) => SafeArea(
      child: Padding(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.xl,
          0,
          AppSpacing.xl,
          AppSpacing.xl,
        ),
        child: Column(
          mainAxisSize: MainAxisSize.min,
          crossAxisAlignment: CrossAxisAlignment.stretch,
          children: [
            TintText(
              category.name,
              style: Theme.of(context).textTheme.titleLarge,
            ),
            const SizedBox(height: AppSpacing.sm),
            TintText(
              category.description,
              style: Theme.of(context).textTheme.bodyLarge,
            ),
          ],
        ),
      ),
    ),
  );

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final p = context.palette;
    final goldIcon = GameIcons.of(
      context.app.config?.setting<String>('brand.gold_icon', 'crown'),
    );
    return Semantics(
      button: onTap != null,
      selected: mine,
      label: locked
          ? '${category.name} · ${context.t('waiting.tier_only', {'tier': category.requiredTierName})}'
          : category.name,
      child: Pressable(
        onTap: onTap == null
            ? null
            : () {
                Haptics.selection();
                onTap!();
              },
        child: AnimatedContainer(
          duration: Motion.quick,
          clipBehavior: Clip.antiAlias,
          decoration: BoxDecoration(
            color: color.withValues(alpha: .35),
            borderRadius: BorderRadius.circular(AppRadius.lg),
            border: Border.all(
              color: mine ? Colors.white : Colors.white.withValues(alpha: .10),
              width: mine ? 3 : 1,
            ),
          ),
          child: Stack(
            fit: StackFit.expand,
            children: [
              if (category.imageUrl != null)
                Image.network(
                  category.imageUrl!,
                  fit: BoxFit.cover,
                  errorBuilder: (_, _, _) => const SizedBox.shrink(),
                )
              else
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Icon(
                      Icons.quiz_rounded,
                      size: 36,
                      color: Colors.white.withValues(alpha: .7),
                    ),
                  ),
                ),
              // Name banner at the bottom.
              Positioned(
                left: 0,
                right: 0,
                bottom: 0,
                child: Container(
                  padding: const EdgeInsets.symmetric(
                    horizontal: 6,
                    vertical: 6,
                  ),
                  color: Colors.black.withValues(alpha: .45),
                  child: TintText(
                    category.name,
                    maxLines: 2,
                    textAlign: TextAlign.center,
                    overflow: TextOverflow.ellipsis,
                    style: theme.textTheme.labelMedium?.copyWith(
                      color: Colors.white,
                    ),
                  ),
                ),
              ),
              if (pickers.isNotEmpty)
                PositionedDirectional(
                  start: 4,
                  bottom: 40,
                  child: Row(
                    children: [
                      for (final w in pickers.take(3))
                        Container(
                          width: 22,
                          height: 22,
                          margin: const EdgeInsetsDirectional.only(end: 2),
                          decoration: BoxDecoration(
                            color: Colors.white,
                            shape: BoxShape.circle,
                            border: Border.all(color: p.ink, width: 1),
                          ),
                          child: QuizBot(
                            look: BotLook.fromMap(w.bot),
                            size: 20,
                          ),
                        ),
                    ],
                  ),
                ),
              if (mine)
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: Container(
                    decoration: const BoxDecoration(
                      color: Colors.white,
                      shape: BoxShape.circle,
                    ),
                    child: Icon(Icons.check_rounded, size: 20, color: p.ink),
                  ),
                ),
              if (category.description.isNotEmpty)
                PositionedDirectional(
                  top: 0,
                  start: 0,
                  child: IconButton(
                    tooltip: context.t('waiting.info'),
                    visualDensity: VisualDensity.compact,
                    onPressed: () => _info(context),
                    icon: const Icon(
                      Icons.info_outline_rounded,
                      size: 20,
                      color: Colors.white,
                    ),
                  ),
                ),
              if (locked) ...[
                Container(color: Colors.black.withValues(alpha: .55)),
                Center(
                  child: Padding(
                    padding: const EdgeInsets.only(bottom: 28),
                    child: Icon(Icons.lock_rounded, color: p.gold, size: 30),
                  ),
                ),
                PositionedDirectional(
                  top: 6,
                  end: 6,
                  child: Container(
                    padding: const EdgeInsets.symmetric(
                      horizontal: 6,
                      vertical: 2,
                    ),
                    decoration: ShapeDecoration(
                      shape: const StadiumBorder(),
                      color: p.gold,
                    ),
                    child: Row(
                      mainAxisSize: MainAxisSize.min,
                      children: [
                        Icon(goldIcon, size: 12, color: p.ink),
                        const SizedBox(width: 2),
                        TintText(
                          category.requiredTierName ?? context.goldWord,
                          style: theme.textTheme.labelSmall?.copyWith(
                            color: p.ink,
                          ),
                        ),
                      ],
                    ),
                  ),
                ),
              ],
            ],
          ),
        ),
      ),
    );
  }
}

/// The sticky bottom: status line, the big ready button with its fill, the
/// host's «ابدأ الآن», and the small «لعبة | دردشة» pill.
class ReadyPanel extends StatelessWidget {
  const ReadyPanel({
    super.key,
    required this.status,
    required this.button,
    required this.extra,
    required this.tabs,
  });

  final Widget status;
  final Widget? button;
  final List<Widget> extra;
  final Widget tabs;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    return DecoratedBox(
      decoration: BoxDecoration(
        gradient: LinearGradient(
          begin: Alignment.bottomCenter,
          end: Alignment.topCenter,
          colors: [p.bg2, p.bg2.withValues(alpha: 0)],
          stops: const [.75, 1],
        ),
      ),
      child: SafeArea(
        top: false,
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.lg,
            AppSpacing.sm,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              status,
              if (button != null) ...[
                const SizedBox(height: AppSpacing.sm),
                button!,
              ],
              for (final e in extra) ...[
                const SizedBox(height: AppSpacing.sm),
                e,
              ],
              const SizedBox(height: AppSpacing.sm),
              Center(child: tabs),
            ],
          ),
        ),
      ),
    );
  }
}

/// «لعبة | دردشة»: a small pill, with an unread dot on the chat side.
class GameChatPill extends StatelessWidget {
  const GameChatPill({
    super.key,
    required this.chat,
    required this.unread,
    required this.onChanged,
  });

  final bool chat;
  final int unread;
  final ValueChanged<bool> onChanged;

  @override
  Widget build(BuildContext context) {
    final p = context.palette;
    Widget seg(bool isChat, String key, IconData icon) {
      final on = chat == isChat;
      return Semantics(
        button: true,
        selected: on,
        child: InkWell(
          customBorder: const StadiumBorder(),
          onTap: () => onChanged(isChat),
          child: AnimatedContainer(
            duration: Motion.of(context, Motion.fast),
            padding: const EdgeInsets.symmetric(
              horizontal: AppSpacing.lg,
              vertical: 7,
            ),
            decoration: ShapeDecoration(
              shape: const StadiumBorder(),
              color: on ? Colors.white : Colors.transparent,
            ),
            child: Row(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(icon, size: 16, color: on ? p.ink : Colors.white),
                const SizedBox(width: 6),
                TintText(
                  context.tc(key),
                  style: Theme.of(context).textTheme.labelMedium
                      ?.copyWith(color: on ? p.ink : Colors.white),
                ),
                if (isChat && unread > 0) ...[
                  const SizedBox(width: 6),
                  Container(
                    width: 8,
                    height: 8,
                    decoration: BoxDecoration(
                      color: p.accent,
                      shape: BoxShape.circle,
                    ),
                  ),
                ],
              ],
            ),
          ),
        ),
      );
    }

    return Container(
      padding: const EdgeInsets.all(3),
      decoration: ShapeDecoration(
        shape: const StadiumBorder(),
        color: Colors.white.withValues(alpha: .10),
      ),
      child: Row(
        mainAxisSize: MainAxisSize.min,
        children: [
          seg(false, 'room.tab.game', Icons.sports_esports_rounded),
          seg(true, 'room.tab.chat', Icons.chat_bubble_rounded),
        ],
      ),
    );
  }
}

/// «ادعُ أصدقاءك»: the bot, the big code, copy / share, and (public rooms)
/// post the invite card in the public chat.
Future<void> showShareSheet(
  BuildContext context, {
  required RoomSnapshot room,
  required BotLook myLook,
  required Future<void> Function() onShareToChat,
}) {
  final text = context.t('waiting.invite_text', {'code': room.code});
  return showModalBottomSheet<void>(
    context: context,
    isScrollControlled: true,
    builder: (sheet) {
      final theme = Theme.of(sheet);
      final p = sheet.palette;
      return SafeArea(
        child: Padding(
          padding: const EdgeInsets.fromLTRB(
            AppSpacing.xl,
            0,
            AppSpacing.xl,
            AppSpacing.xl,
          ),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            crossAxisAlignment: CrossAxisAlignment.stretch,
            children: [
              Center(child: QuizBot(look: myLook, size: 96)),
              const SizedBox(height: AppSpacing.sm),
              AppText(
                'waiting.share_title',
                textAlign: TextAlign.center,
                style: theme.textTheme.titleLarge,
              ),
              AppText(
                'waiting.share_hint',
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyMedium?.copyWith(color: p.sub),
              ),
              const SizedBox(height: AppSpacing.lg),
              Container(
                padding: const EdgeInsets.symmetric(vertical: AppSpacing.md),
                decoration: BoxDecoration(
                  color: Colors.white,
                  borderRadius: BorderRadius.circular(AppRadius.card),
                ),
                child: TintText(
                  room.code,
                  textAlign: TextAlign.center,
                  textDirection: TextDirection.ltr,
                  style: theme.textTheme.displaySmall?.copyWith(
                    color: p.ink,
                    letterSpacing: 8,
                  ),
                ),
              ),
              const SizedBox(height: AppSpacing.lg),
              Row(
                children: [
                  Expanded(
                    child: PillButton(
                      height: 50,
                      light: true,
                      icon: Icons.copy_rounded,
                      label: sheet.tc('waiting.share_copy'),
                      onPressed: () async {
                        final messenger = ScaffoldMessenger.of(sheet);
                        final done = sheet.tc('waiting.invite_copied');
                        await Clipboard.setData(ClipboardData(text: text));
                        messenger.showSnackBar(
                          SnackBar(content: TintText(done)),
                        );
                      },
                    ),
                  ),
                  const SizedBox(width: AppSpacing.sm),
                  Expanded(
                    child: PillButton(
                      height: 50,
                      icon: Icons.ios_share_rounded,
                      label: sheet.tc('waiting.share_send'),
                      onPressed: () async {
                        try {
                          await SharePlus.instance.share(
                            ShareParams(text: text),
                          );
                        } catch (_) {
                          await Clipboard.setData(ClipboardData(text: text));
                        }
                      },
                    ),
                  ),
                ],
              ),
              if (!room.isPrivate) ...[
                const SizedBox(height: AppSpacing.sm),
                TextButton.icon(
                  onPressed: () async {
                    Navigator.of(sheet).pop();
                    await onShareToChat();
                  },
                  icon: const Icon(Icons.forum_rounded),
                  label: TintText(sheet.tc('waiting.share_chat')),
                ),
              ],
            ],
          ),
        ),
      );
    },
  );
}

/// A running kick vote (after the start); shown in the room.
class VoteBanner extends StatelessWidget {
  const VoteBanner({
    super.key,
    required this.room,
    required this.vote,
    required this.onVote,
  });

  final RoomSnapshot room;
  final KickVoteInfo vote;
  final Future<void> Function(String targetId) onVote;

  @override
  Widget build(BuildContext context) {
    final target = room.player(vote.targetId);
    if (target == null) return const SizedBox.shrink();
    final pct = settingInt(context, 'room.kick_vote_pct', 75);
    final needed = kickVotesNeeded(
      yesVotes: 0,
      eligibleVoters: vote.eligible,
      thresholdPercent: pct,
    );
    final scheme = Theme.of(context).colorScheme;
    return Padding(
      padding: const EdgeInsets.only(bottom: AppSpacing.md),
      child: SoftCard(
        color: scheme.error.withValues(alpha: .2),
        padding: const EdgeInsets.all(AppSpacing.md),
        child: Row(
          children: [
            const Icon(Icons.how_to_vote_rounded),
            const SizedBox(width: AppSpacing.sm),
            Expanded(
              child: TintText(
                context.tc('kick.vote_banner', {
                  'name': target.name,
                  'yes': vote.yes,
                  'needed': needed,
                }),
              ),
            ),
            if (vote.iCanVote && !vote.iVoted)
              FilledButton(
                onPressed: () => onVote(vote.targetId),
                child: TintText(context.tc('kick.vote')),
              )
            else if (vote.iVoted)
              TintText(context.tc('kick.voted')),
          ],
        ),
      ),
    );
  }
}
