import 'package:material_ui/material_ui.dart';

/// Filled icons the dashboard can name by key (mode icons, the gold tier's
/// icon, ...). Unknown keys fall back to [fallback], so a new dashboard
/// choice never breaks a screen.
abstract final class GameIcons {
  static const fallback = Icons.bolt_rounded;

  static const _byKey = <String, IconData>{
    'bolt': Icons.bolt_rounded,
    'cup': Icons.emoji_events_rounded,
    'grid': Icons.grid_view_rounded,
    'star': Icons.star_rounded,
    'target': Icons.track_changes_rounded,
    'brain': Icons.psychology_rounded,
    'flag': Icons.flag_rounded,
    'crown': Icons.workspace_premium_rounded,
    'gem': Icons.diamond_rounded,
    'heart': Icons.favorite_rounded,
  };

  static IconData of(String? key) => _byKey[key] ?? fallback;
}
