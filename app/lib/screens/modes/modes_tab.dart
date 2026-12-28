import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../core/app_state.dart';
import '../../models/models.dart';
import '../../ui/look.dart';
import '../../ui/mode_look.dart';
import '../../ui/motion.dart';
import '../../ui/pill_button.dart';
import '../../ui/soft_card.dart';
import '../../ui/tint_text.dart';
import '../home_screen.dart';
import '../rooms/create_room_screen.dart';
import '../rooms/quick_join.dart';
import '../war/war_game_screen.dart';

/// Home: the title, «اختر طريقة اللعب», and the game modes as stacked
/// cards. A card opens into a full panel with the whole explanation.
class ModesTab extends StatelessWidget {
  const ModesTab({super.key});

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    final modes = context.app.config?.modes ?? const <GameModeInfo>[];
    return SafeArea(
      child: ListView(
        padding: const EdgeInsets.fromLTRB(
          AppSpacing.lg,
          AppSpacing.xl,
          AppSpacing.lg,
          AppSpacing.xl,
        ),
        children: [
          AppText(
            'app.title',
            textAlign: TextAlign.center,
            style: theme.textTheme.headlineMedium,
          ),
          const SizedBox(height: AppSpacing.xs),
          AppText(
            'modes.subtitle',
            textAlign: TextAlign.center,
            style: theme.textTheme.titleMedium?.copyWith(
              color: context.palette.sub,
            ),
          ),
          const SizedBox(height: AppSpacing.xl),
          // War is an app-native destination; its Unity runtime is being
          // embedded into this same Android application.
          Card(
            clipBehavior: Clip.antiAlias,
            child: InkWell(
              onTap: () => Navigator.of(context).push(
                MaterialPageRoute<void>(
                  builder: (_) => const WarGameScreen(),
                ),
              ),
              child: Padding(
                padding: const EdgeInsets.all(AppSpacing.lg),
                child: Row(
                  children: [
                    Container(
                      width: 54,
                      height: 54,
                      decoration: BoxDecoration(
                        color: theme.colorScheme.primaryContainer,
                        borderRadius: BorderRadius.circular(16),
                      ),
                      child: Icon(
                        Icons.military_tech_rounded,
                        color: theme.colorScheme.onPrimaryContainer,
                        size: 30,
                      ),
                    ),
                    const SizedBox(width: AppSpacing.md),
                    Expanded(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.start,
                        children: [
                          TintText('لعبة الحرب', style: theme.textTheme.titleLarge),
                          const SizedBox(height: 4),
                          TintText(
                            'ساحة قتال ثلاثية الأبعاد',
                            style: theme.textTheme.bodyMedium?.copyWith(
                              color: context.palette.sub,
                            ),
                          ),
                        ],
                      ),
                    ),
                    const Icon(Icons.chevron_left_rounded),
                  ],
                ),
              ),
            ),
          ),
          const SizedBox(height: AppSpacing.md),
          if (modes.isEmpty)
            Padding(
              padding: const EdgeInsets.all(AppSpacing.xxl),
              child: AppText('games.empty', textAlign: TextAlign.center),
            ),
          for (var i = 0; i < modes.length; i++)
            _Rise(
              index: i,
              child: Padding(
                padding: const EdgeInsets.only(bottom: AppSpacing.md),
                child: ModeCard(mode: modes[i]),
              ),
            ),
        ],
      ),
    );
  }
}

/// Cards rise in one after another (40 ms apart) the first time.
class _Rise extends StatelessWidget {
  const _Rise({required this.index, required this.child});

  final int index;
  final Widget child;

  @override
  Widget build(BuildContext context) {
    if (Motion.reduced(context)) return child;
    final delay = Motion.stagger.inMilliseconds * index;
    final total = Motion.slow.inMilliseconds + delay;
    return TweenAnimationBuilder<double>(
      tween: Tween(begin: 0, end: 1),
      duration: Duration(milliseconds: total),
      builder: (_, v, child) {
        final t = Motion.smoothOut.transform(
          ((v * total - delay) / Motion.slow.inMilliseconds).clamp(0, 1),
        );
        return Opacity(
          opacity: t,
          child: Transform.translate(
            offset: Offset(0, 24 * (1 - t)),
            child: child,
          ),
        );
      },
      child: child,
    );
  }
}

/// One mode: its colour, pattern, icon tile, name and the first line of its
/// explanation. Tapping opens [ModePanel] from the card's own position.
class ModeCard extends StatelessWidget {
  const ModeCard({super.key, required this.mode});

  final GameModeInfo mode;

  @override
  Widget build(BuildContext context) {
    final look = ModeLook.of(context, mode);
    final theme = Theme.of(context);
    return Semantics(
      button: true,
      label: mode.name,
      child: Pressable(
        onTap: () => ModePanel.open(context, mode),
        child: _ModeSurface(
          look: look,
          height: 104,
          child: Row(
            children: [
              IconTile(
                icon: look.icon,
                color: Colors.white.withValues(alpha: .22),
                size: 56,
              ),
              const SizedBox(width: AppSpacing.lg),
              Expanded(
                child: Column(
                  mainAxisAlignment: MainAxisAlignment.center,
                  crossAxisAlignment: CrossAxisAlignment.start,
                  children: [
                    TintText(
                      mode.name,
                      style: theme.textTheme.titleLarge?.copyWith(
                        color: Colors.white,
                      ),
                    ),
                    if (mode.description.isNotEmpty)
                      TintText(
                        mode.description,
                        maxLines: 1,
                        overflow: TextOverflow.ellipsis,
                        style: theme.textTheme.bodyMedium?.copyWith(
                          color: Colors.white.withValues(alpha: .85),
                        ),
                      ),
                  ],
                ),
              ),
            ],
          ),
        ),
      ),
    );
  }
}

class _ModeSurface extends StatelessWidget {
  const _ModeSurface({required this.look, required this.child, this.height});

  final ModeLook look;
  final Widget child;
  final double? height;

  @override
  Widget build(BuildContext context) => Container(
    constraints: height == null ? null : BoxConstraints(minHeight: height!),
    clipBehavior: Clip.antiAlias,
    decoration: BoxDecoration(
      borderRadius: BorderRadius.circular(AppRadius.card),
      gradient: LinearGradient(
        begin: AlignmentDirectional.centerStart,
        end: AlignmentDirectional.centerEnd,
        colors: [look.main, Color.lerp(look.main, look.light, .45)!],
      ),
      boxShadow: [
        BoxShadow(
          color: look.main.withValues(alpha: .45),
          blurRadius: 26,
          spreadRadius: -14,
          offset: const Offset(0, 14),
        ),
      ],
    ),
    child: Stack(
      children: [
        Positioned.fill(
          child: ExcludeSemantics(
            child: CustomPaint(
              painter: ModePatternPainter(
                pattern: look.pattern,
                color: Colors.white.withValues(alpha: .13),
              ),
            ),
          ),
        ),
        Padding(padding: const EdgeInsets.all(AppSpacing.lg), child: child),
      ],
    ),
  );
}

/// The full mode panel: whole explanation (scrolls when long) and the three
/// ways in: «إنشاء غرفة», «الغرف», «دخول سريع». ✕ or a tap outside closes it,
/// faster than it opened.
class ModePanel extends StatelessWidget {
  const ModePanel({
    super.key,
    required this.mode,
    required this.onCreate,
    required this.onRooms,
    required this.onQuickJoin,
  });

  final GameModeInfo mode;

  /// Run with the home page's context after the panel closed.
  final VoidCallback onCreate;
  final VoidCallback onRooms;
  final VoidCallback onQuickJoin;

  static Future<void> open(BuildContext context, GameModeInfo mode) {
    final box = context.findRenderObject() as RenderBox?;
    final from = box == null ? null : box.localToGlobal(Offset.zero) & box.size;
    final reduced = Motion.reduced(context);
    final shell = context.findAncestorStateOfType<HomeShell>();
    final nav = Navigator.of(context);
    return showGeneralDialog<void>(
      context: context,
      barrierDismissible: true,
      barrierLabel: context.t('modes.close'),
      barrierColor: Colors.black.withValues(alpha: .55),
      transitionDuration: reduced ? Duration.zero : Motion.slow,
      pageBuilder: (dialog, _, _) {
        void then(VoidCallback run) {
          Navigator.of(dialog).pop();
          run();
        }

        return ModePanel(
          mode: mode,
          onCreate: () => then(
            () => nav.push(
              MaterialPageRoute<void>(
                builder: (_) => CreateRoomScreen(mode: mode),
              ),
            ),
          ),
          onRooms: () => then(() => shell?.openRooms(mode.key)),
          onQuickJoin: () => then(() {
            if (context.mounted) quickJoin(context, mode);
          }),
        );
      },
      transitionBuilder: (context, anim, _, child) {
        // Opens from the card (400 ms), closes faster (the reverse curve is
        // steeper so it reads as ~250 ms).
        final t = CurvedAnimation(
          parent: anim,
          curve: Motion.smoothOut,
          reverseCurve: Curves.easeInCubic,
        );
        final screen = MediaQuery.sizeOf(context);
        final target = Rect.fromLTWH(
          0,
          0,
          screen.width,
          screen.height,
        ).deflate(AppSpacing.lg);
        return AnimatedBuilder(
          animation: t,
          builder: (_, _) {
            final rect = Rect.lerp(from ?? target, target, t.value)!;
            return Stack(
              children: [
                Positioned.fromRect(
                  rect: rect,
                  child: Opacity(
                    opacity: Curves.easeOut.transform(
                      (t.value * 2).clamp(0, 1),
                    ),
                    child: child,
                  ),
                ),
              ],
            );
          },
        );
      },
    );
  }

  @override
  Widget build(BuildContext context) {
    final look = ModeLook.of(context, mode);
    final theme = Theme.of(context);
    return SafeArea(
      child: Material(
        type: MaterialType.transparency,
        child: _ModeSurface(
          look: look,
          child: LayoutBuilder(
            builder: (context, box) => OverflowBox(
              alignment: AlignmentDirectional.topStart,
              minHeight: 0,
              maxHeight: box.maxHeight < 360 ? 360 : box.maxHeight,
              child: Column(
                crossAxisAlignment: CrossAxisAlignment.stretch,
                children: [
                  Row(
                    children: [
                      IconTile(
                        icon: look.icon,
                        color: Colors.white.withValues(alpha: .22),
                        size: 56,
                      ),
                      const SizedBox(width: AppSpacing.lg),
                      Expanded(
                        child: TintText(
                          mode.name,
                          style: theme.textTheme.headlineSmall?.copyWith(
                            color: Colors.white,
                          ),
                        ),
                      ),
                      IconButton(
                        tooltip: context.t('modes.close'),
                        onPressed: () => Navigator.of(context).pop(),
                        icon: const Icon(Icons.close_rounded),
                        color: Colors.white,
                      ),
                    ],
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  Expanded(
                    child: SingleChildScrollView(
                      child: Column(
                        crossAxisAlignment: CrossAxisAlignment.stretch,
                        children: [
                          if (mode.coverUrl != null) ...[
                            ClipRRect(
                              borderRadius: BorderRadius.circular(
                                AppRadius.card,
                              ),
                              child: AspectRatio(
                                aspectRatio: 16 / 9,
                                child: Image.network(
                                  mode.coverUrl!,
                                  fit: BoxFit.cover,
                                  excludeFromSemantics: true,
                                  errorBuilder: (_, _, _) =>
                                      const SizedBox.shrink(),
                                ),
                              ),
                            ),
                            const SizedBox(height: AppSpacing.lg),
                          ],
                          if (mode.howSteps.isNotEmpty) ...[
                            TintText(
                              context.tc('modes.how_to_play'),
                              style: theme.textTheme.titleMedium?.copyWith(
                                color: Colors.white,
                              ),
                            ),
                            const SizedBox(height: AppSpacing.sm),
                            for (final (i, step) in mode.howSteps.indexed)
                              Padding(
                                padding: const EdgeInsets.only(
                                  bottom: AppSpacing.sm,
                                ),
                                child: Row(
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Container(
                                      width: 28,
                                      height: 28,
                                      alignment: Alignment.center,
                                      decoration: BoxDecoration(
                                        color: Colors.white.withValues(
                                          alpha: .22,
                                        ),
                                        shape: BoxShape.circle,
                                      ),
                                      child: TintText(
                                        '${i + 1}',
                                        style: theme.textTheme.labelLarge
                                            ?.copyWith(color: Colors.white),
                                      ),
                                    ),
                                    const SizedBox(width: AppSpacing.sm),
                                    Expanded(
                                      child: TintText(
                                        step,
                                        style: theme.textTheme.bodyLarge
                                            ?.copyWith(
                                              color: Colors.white,
                                              height: 1.6,
                                            ),
                                      ),
                                    ),
                                  ],
                                ),
                              ),
                            const SizedBox(height: AppSpacing.md),
                          ],
                          TintText(
                            mode.description,
                            style: theme.textTheme.bodyLarge?.copyWith(
                              color: Colors.white,
                              height: 1.7,
                            ),
                          ),
                        ],
                      ),
                    ),
                  ),
                  const SizedBox(height: AppSpacing.lg),
                  PillButton(
                    light: true,
                    foreground: look.main,
                    icon: Icons.add_rounded,
                    label: context.tc('modes.create'),
                    onPressed: onCreate,
                  ),
                  const SizedBox(height: AppSpacing.sm),
                  Row(
                    children: [
                      Expanded(
                        child: PillButton(
                          height: 50,
                          color: Colors.white.withValues(alpha: .2),
                          label: context.tc('modes.rooms'),
                          onPressed: onRooms,
                        ),
                      ),
                      const SizedBox(width: AppSpacing.sm),
                      Expanded(
                        child: PillButton(
                          height: 50,
                          color: context.palette.title,
                          foreground: context.palette.ink,
                          icon: Icons.bolt_rounded,
                          label: context.tc('modes.quick_join'),
                          onPressed: onQuickJoin,
                        ),
                      ),
                    ],
                  ),
                ],
              ),
            ),
          ),
        ),
      ),
    );
  }
}
