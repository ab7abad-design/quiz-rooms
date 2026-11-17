import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../ui/common.dart';
import 'admin_scope.dart';
import 'sections.dart';

/// Dashboard frame: side menu (or drawer on narrow screens) + current page.
class AdminShell extends StatefulWidget {
  const AdminShell({super.key});

  static const double wideBreakpoint = 900;

  @override
  State<AdminShell> createState() => _AdminShellState();
}

class _AdminShellState extends State<AdminShell> {
  String? _selectedId;

  @override
  Widget build(BuildContext context) {
    final scope = context.scope;
    final l10n = context.l10n;
    final visible = [
      for (final s in allSections)
        if (s.permissions.any(scope.can)) s,
    ];
    final selected = visible
        .where((s) => s.id == _selectedId)
        .followedBy(visible)
        .firstOrNull;
    final wide = MediaQuery.sizeOf(context).width >= AdminShell.wideBreakpoint;

    final menu = _Menu(
      sections: visible,
      selectedId: selected?.id,
      onSelect: (s) {
        setState(() => _selectedId = s.id);
        if (!wide) Navigator.of(context).maybePop();
      },
    );

    final body = selected == null
        ? EmptyState(message: l10n.noSectionsYet, icon: Icons.construction)
        : KeyedSubtree(
            key: ValueKey(selected.id),
            child: selected.builder(context),
          );

    return Scaffold(
      appBar: AppBar(
        title: Text(selected?.label(l10n) ?? l10n.appTitle),
        actions: [
          if (wide)
            Padding(
              padding: const EdgeInsetsDirectional.only(end: AppSpacing.sm),
              child: Center(
                child: Text(
                  scope.isOwner
                      ? l10n.signedInAsOwner(scope.user.email ?? '')
                      : (scope.user.email ?? ''),
                  style: Theme.of(context).textTheme.bodySmall,
                ),
              ),
            ),
          IconButton(
            tooltip: l10n.signOut,
            onPressed: scope.backend.signOut,
            icon: const Icon(Icons.logout),
          ),
          const SizedBox(width: AppSpacing.sm),
        ],
      ),
      drawer: wide ? null : Drawer(child: SafeArea(child: menu)),
      body: wide
          ? Row(
              children: [
                SizedBox(width: 248, child: menu),
                const VerticalDivider(width: 1),
                Expanded(child: body),
              ],
            )
          : body,
    );
  }
}

class _Menu extends StatelessWidget {
  const _Menu({
    required this.sections,
    required this.selectedId,
    required this.onSelect,
  });

  final List<AdminSection> sections;
  final String? selectedId;
  final ValueChanged<AdminSection> onSelect;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    final children = <Widget>[];
    String? lastGroup;
    for (final s in sections) {
      final group = s.group(l10n);
      if (group != lastGroup) {
        children.add(
          Padding(
            padding: const EdgeInsetsDirectional.fromSTEB(
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.lg,
              AppSpacing.xs,
            ),
            child: Text(
              group,
              style: theme.textTheme.labelMedium?.copyWith(
                color: theme.colorScheme.onSurfaceVariant,
              ),
            ),
          ),
        );
        lastGroup = group;
      }
      children.add(
        Padding(
          padding: const EdgeInsets.symmetric(horizontal: AppSpacing.sm),
          child: ListTile(
            dense: true,
            leading: Icon(s.icon),
            title: Text(s.label(l10n)),
            selected: s.id == selectedId,
            selectedTileColor: theme.colorScheme.secondaryContainer,
            shape: RoundedRectangleBorder(
              borderRadius: BorderRadius.circular(AppRadius.md),
            ),
            onTap: () => onSelect(s),
          ),
        ),
      );
    }
    return ListView(
      padding: const EdgeInsets.only(bottom: AppSpacing.lg),
      children: children,
    );
  }
}
