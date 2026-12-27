import 'package:material_ui/material_ui.dart';

import '../features/accounts/accounts_screen.dart';
import '../features/bank/bank_tree_screen.dart';
import '../features/bank/questions_screen.dart';
import '../features/chat/banned_words_screen.dart';
import '../features/chat/chat_moderation_screen.dart';
import '../features/chat/chat_presets_screen.dart';
import '../features/game/lifelines_screen.dart';
import '../features/game/modes_screen.dart';
import '../features/game/puzzle_images_screen.dart';
import '../features/game/rules_screen.dart';
import '../features/game/transitions_screen.dart';
import '../features/look/character_parts_screen.dart';
import '../features/look/palettes_screen.dart';
import '../features/news/news_screen.dart';
import '../features/settings/avatars_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/staff/audit_screen.dart';
import '../features/stats/stats_screen.dart';
import '../features/staff/members_screen.dart';
import '../features/staff/roles_screen.dart';
import '../features/texts/texts_screen.dart';
import '../features/tiers/grants_screen.dart';
import '../features/tiers/products_screen.dart';
import '../features/tiers/tiers_screen.dart';
import '../l10n/app_localizations.dart';

/// One page of the dashboard and the permission that unlocks it.
class AdminSection {
  const AdminSection({
    required this.id,
    required this.permissions,
    required this.icon,
    required this.label,
    required this.group,
    required this.builder,
  });

  final String id;

  /// The section shows if the user holds any of these.
  final List<String> permissions;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;
  final String Function(AppLocalizations l10n) group;
  final WidgetBuilder builder;
}

String _bank(AppLocalizations l) => l.groupBank;
String _game(AppLocalizations l) => l.groupGame;
String _accounts(AppLocalizations l) => l.groupAccounts;
String _chat(AppLocalizations l) => l.groupChat;
String _general(AppLocalizations l) => l.groupGeneral;
String _look(AppLocalizations l) => l.groupLook;
String _staff(AppLocalizations l) => l.groupStaff;

/// Every section, in menu order. Later steps add their sections here.
final List<AdminSection> allSections = [
  AdminSection(
    id: 'questions',
    permissions: ['questions.write', 'questions.review'],
    icon: Icons.quiz,
    label: (l) => l.sectionQuestions,
    group: _bank,
    builder: (_) => const QuestionsScreen(),
  ),
  AdminSection(
    id: 'bank',
    permissions: ['bank.manage'],
    icon: Icons.account_tree,
    label: (l) => l.sectionBank,
    group: _bank,
    builder: (_) => const BankTreeScreen(),
  ),
  AdminSection(
    id: 'modes',
    permissions: ['game.config'],
    icon: Icons.sports_esports,
    label: (l) => l.sectionModes,
    group: _game,
    builder: (_) => const ModesScreen(),
  ),
  AdminSection(
    id: 'puzzle_images',
    permissions: ['game.config', 'media.upload'],
    icon: Icons.extension_rounded,
    label: (l) => l.sectionPuzzleImages,
    group: _game,
    builder: (_) => const PuzzleImagesScreen(),
  ),
  AdminSection(
    id: 'rules',
    permissions: ['game.config'],
    icon: Icons.rule,
    label: (l) => l.sectionRules,
    group: _game,
    builder: (_) => const RulesScreen(),
  ),
  AdminSection(
    id: 'lifelines',
    permissions: ['game.config'],
    icon: Icons.support,
    label: (l) => l.sectionLifelines,
    group: _game,
    builder: (_) => const LifelinesScreen(),
  ),
  AdminSection(
    id: 'transitions',
    permissions: ['game.config'],
    icon: Icons.animation,
    label: (l) => l.sectionTransitions,
    group: _game,
    builder: (_) => const TransitionsScreen(),
  ),
  AdminSection(
    id: 'stats',
    permissions: ['stats.view'],
    icon: Icons.insights,
    label: (l) => l.sectionStats,
    group: _accounts,
    builder: (_) => const StatsScreen(),
  ),
  AdminSection(
    id: 'accounts',
    permissions: ['accounts.manage'],
    icon: Icons.manage_accounts,
    label: (l) => l.sectionAccounts,
    group: _accounts,
    builder: (_) => const AccountsScreen(),
  ),
  AdminSection(
    id: 'tiers',
    permissions: ['tiers.manage'],
    icon: Icons.workspace_premium,
    label: (l) => l.sectionTiers,
    group: _accounts,
    builder: (_) => const TiersScreen(),
  ),
  AdminSection(
    id: 'products',
    permissions: ['pricing.manage'],
    icon: Icons.sell,
    label: (l) => l.sectionProducts,
    group: _accounts,
    builder: (_) => const ProductsScreen(),
  ),
  AdminSection(
    id: 'grants',
    permissions: ['tiers.grant'],
    icon: Icons.card_giftcard,
    label: (l) => l.sectionGrants,
    group: _accounts,
    builder: (_) => const GrantsScreen(),
  ),
  AdminSection(
    id: 'chat_moderation',
    permissions: ['chat.moderate'],
    icon: Icons.shield,
    label: (l) => l.sectionChatModeration,
    group: _chat,
    builder: (_) => const ChatModerationScreen(),
  ),
  AdminSection(
    id: 'chat_presets',
    permissions: ['chat.config'],
    icon: Icons.chat,
    label: (l) => l.sectionChatPresets,
    group: _chat,
    builder: (_) => const ChatPresetsScreen(),
  ),
  AdminSection(
    id: 'banned_words',
    permissions: ['chat.config'],
    icon: Icons.block,
    label: (l) => l.sectionBannedWords,
    group: _chat,
    builder: (_) => const BannedWordsScreen(),
  ),
  AdminSection(
    id: 'news',
    permissions: ['news.manage'],
    icon: Icons.campaign,
    label: (l) => l.sectionNews,
    group: _general,
    builder: (_) => const NewsScreen(),
  ),
  AdminSection(
    id: 'settings',
    permissions: ['settings.manage'],
    icon: Icons.tune,
    label: (l) => l.sectionSettings,
    group: _general,
    builder: (_) => const SettingsScreen(),
  ),
  AdminSection(
    id: 'avatars',
    permissions: ['settings.manage'],
    icon: Icons.face,
    label: (l) => l.sectionAvatars,
    group: _general,
    builder: (_) => const AvatarsScreen(),
  ),
  AdminSection(
    id: 'palettes',
    permissions: ['settings.manage'],
    icon: Icons.palette,
    label: (l) => l.sectionPalettes,
    group: _look,
    builder: (_) => const PalettesScreen(),
  ),
  AdminSection(
    id: 'character_parts',
    permissions: ['settings.manage'],
    icon: Icons.smart_toy,
    label: (l) => l.sectionCharacterParts,
    group: _look,
    builder: (_) => const CharacterPartsScreen(),
  ),
  AdminSection(
    id: 'texts',
    permissions: ['texts.manage'],
    icon: Icons.translate,
    label: (l) => l.sectionTexts,
    group: _general,
    builder: (_) => const TextsScreen(),
  ),
  AdminSection(
    id: 'roles',
    permissions: ['staff.manage'],
    icon: Icons.badge,
    label: (l) => l.sectionRoles,
    group: _staff,
    builder: (_) => const RolesScreen(),
  ),
  AdminSection(
    id: 'members',
    permissions: ['staff.manage'],
    icon: Icons.groups,
    label: (l) => l.sectionMembers,
    group: _staff,
    builder: (_) => const MembersScreen(),
  ),
  AdminSection(
    id: 'audit',
    permissions: ['audit.view'],
    icon: Icons.history,
    label: (l) => l.sectionAudit,
    group: _staff,
    builder: (_) => const AuditScreen(),
  ),
];
