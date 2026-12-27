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
    'puzzle': Icons.extension_rounded,
  };

  static IconData of(String? key) => _byKey[key] ?? fallback;

  /// Icons for the bottom bar's places (settings theme.nav_icon_*).
  static const _nav = <String, IconData>{
    'person': Icons.person_rounded,
    'face': Icons.face_rounded,
    'star': Icons.star_rounded,
    'grid': Icons.grid_view_rounded,
    'door': Icons.meeting_room_rounded,
    'home': Icons.home_rounded,
    'gamepad': Icons.sports_esports_rounded,
    'trophy': Icons.emoji_events_rounded,
    'bolt': Icons.bolt_rounded,
    'puzzle': Icons.extension_rounded,
    'chat': Icons.chat_bubble_rounded,
    'forum': Icons.forum_rounded,
    'megaphone': Icons.campaign_rounded,
    'news': Icons.newspaper_rounded,
    'bell': Icons.notifications_rounded,
  };

  static IconData nav(String? key, String fallback) =>
      _nav[key] ?? _nav[fallback] ?? Icons.circle;
}
