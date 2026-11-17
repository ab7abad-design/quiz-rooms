import 'package:material_ui/material_ui.dart';

import '../features/game/lifelines_screen.dart';
import '../features/game/modes_screen.dart';
import '../features/game/rules_screen.dart';
import '../features/game/transitions_screen.dart';
import '../features/settings/settings_screen.dart';
import '../features/staff/audit_screen.dart';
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
    required this.permission,
    required this.icon,
    required this.label,
    required this.group,
    required this.builder,
  });

  final String id;
  final String permission;
  final IconData icon;
  final String Function(AppLocalizations l10n) label;
  final String Function(AppLocalizations l10n) group;
  final WidgetBuilder builder;
}

String _game(AppLocalizations l) => l.groupGame;
String _accounts(AppLocalizations l) => l.groupAccounts;
String _general(AppLocalizations l) => l.groupGeneral;
String _staff(AppLocalizations l) => l.groupStaff;

/// Every section, in menu order. Later steps add their sections here.
final List<AdminSection> allSections = [
  AdminSection(
    id: 'modes',
    permission: 'game.config',
    icon: Icons.sports_esports,
    label: (l) => l.sectionModes,
    group: _game,
    builder: (_) => const ModesScreen(),
  ),
  AdminSection(
    id: 'rules',
    permission: 'game.config',
    icon: Icons.rule,
    label: (l) => l.sectionRules,
    group: _game,
    builder: (_) => const RulesScreen(),
  ),
  AdminSection(
    id: 'lifelines',
    permission: 'game.config',
    icon: Icons.support,
    label: (l) => l.sectionLifelines,
    group: _game,
    builder: (_) => const LifelinesScreen(),
  ),
  AdminSection(
    id: 'transitions',
    permission: 'game.config',
    icon: Icons.animation,
    label: (l) => l.sectionTransitions,
    group: _game,
    builder: (_) => const TransitionsScreen(),
  ),
  AdminSection(
    id: 'tiers',
    permission: 'tiers.manage',
    icon: Icons.workspace_premium,
    label: (l) => l.sectionTiers,
    group: _accounts,
    builder: (_) => const TiersScreen(),
  ),
  AdminSection(
    id: 'products',
    permission: 'pricing.manage',
    icon: Icons.sell,
    label: (l) => l.sectionProducts,
    group: _accounts,
    builder: (_) => const ProductsScreen(),
  ),
  AdminSection(
    id: 'grants',
    permission: 'tiers.grant',
    icon: Icons.card_giftcard,
    label: (l) => l.sectionGrants,
    group: _accounts,
    builder: (_) => const GrantsScreen(),
  ),
  AdminSection(
    id: 'settings',
    permission: 'settings.manage',
    icon: Icons.tune,
    label: (l) => l.sectionSettings,
    group: _general,
    builder: (_) => const SettingsScreen(),
  ),
  AdminSection(
    id: 'texts',
    permission: 'texts.manage',
    icon: Icons.translate,
    label: (l) => l.sectionTexts,
    group: _general,
    builder: (_) => const TextsScreen(),
  ),
  AdminSection(
    id: 'roles',
    permission: 'staff.manage',
    icon: Icons.badge,
    label: (l) => l.sectionRoles,
    group: _staff,
    builder: (_) => const RolesScreen(),
  ),
  AdminSection(
    id: 'members',
    permission: 'staff.manage',
    icon: Icons.groups,
    label: (l) => l.sectionMembers,
    group: _staff,
    builder: (_) => const MembersScreen(),
  ),
  AdminSection(
    id: 'audit',
    permission: 'audit.view',
    icon: Icons.history,
    label: (l) => l.sectionAudit,
    group: _staff,
    builder: (_) => const AuditScreen(),
  ),
];
