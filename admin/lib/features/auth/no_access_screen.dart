import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../../backend/admin_backend.dart';
import '../../ui/common.dart';

/// Shown to a signed-in account that holds no dashboard permission.
class NoAccessScreen extends StatelessWidget {
  const NoAccessScreen({super.key, required this.backend, required this.user});

  final AdminBackend backend;
  final AdminUser user;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(AppSpacing.xl),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              Icon(
                Icons.lock_outline,
                size: 48,
                color: theme.colorScheme.error,
              ),
              const SizedBox(height: AppSpacing.md),
              Text(l10n.noAccessTitle, style: theme.textTheme.headlineSmall),
              const SizedBox(height: AppSpacing.sm),
              Text(
                l10n.noAccessBody(user.email ?? user.id),
                textAlign: TextAlign.center,
                style: theme.textTheme.bodyLarge,
              ),
              const SizedBox(height: AppSpacing.xl),
              OutlinedButton.icon(
                onPressed: backend.signOut,
                icon: const Icon(Icons.logout),
                label: Text(l10n.signOut),
              ),
            ],
          ),
        ),
      ),
    );
  }
}
