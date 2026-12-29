import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import '../core/app_state.dart';
import '../ui/tint_text.dart';
import 'home_screen.dart';

/// Shows the right screen for the app's start-up state.
class StartupGate extends StatelessWidget {
  const StartupGate({super.key});

  @override
  Widget build(BuildContext context) {
    final app = context.app;
    return switch (app.status) {
      AppStatus.ready => const HomeScreen(),
      AppStatus.starting => const _Splash(),
      AppStatus.updateRequired => const _ForceUpdate(),
      AppStatus.failed => _Problem(onRetry: app.start),
    };
  }
}

class _Splash extends StatelessWidget {
  const _Splash();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: Center(
        child: Column(
          mainAxisSize: MainAxisSize.min,
          children: [
            Icon(Icons.quiz, size: 72, color: theme.colorScheme.primary),
            const SizedBox(height: AppSpacing.lg),
            TintText(
              context.tc('app.title'),
              style: theme.textTheme.headlineSmall,
            ),
            const SizedBox(height: AppSpacing.xl),
            SizedBox(
              width: 160,
              child: LinearProgressIndicator(
                semanticsLabel: context.t('common.loading'),
              ),
            ),
          ],
        ),
      ),
    );
  }
}

class _Problem extends StatelessWidget {
  const _Problem({required this.onRetry});

  final VoidCallback onRetry;

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(Icons.wifi_off, size: 56, color: theme.colorScheme.error),
                const SizedBox(height: AppSpacing.lg),
                TintText(
                  context.tc('startup.error'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
                if (context.app.error != null) ...[
                  const SizedBox(height: AppSpacing.md),
                  SelectableText(
                    context.app.error.toString(),
                    textAlign: TextAlign.center,
                    style: theme.textTheme.bodySmall?.copyWith(
                      color: theme.colorScheme.error,
                    ),
                  ),
                ],
                const SizedBox(height: AppSpacing.xl),
                FilledButton.icon(
                  onPressed: onRetry,
                  icon: const Icon(Icons.refresh),
                  label: TintText(context.tc('common.retry')),
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}

class _ForceUpdate extends StatelessWidget {
  const _ForceUpdate();

  @override
  Widget build(BuildContext context) {
    final theme = Theme.of(context);
    return Scaffold(
      body: SafeArea(
        child: Center(
          child: Padding(
            padding: const EdgeInsets.all(AppSpacing.xl),
            child: Column(
              mainAxisSize: MainAxisSize.min,
              children: [
                Icon(
                  Icons.system_update,
                  size: 64,
                  color: theme.colorScheme.primary,
                ),
                const SizedBox(height: AppSpacing.lg),
                TintText(
                  context.tc('app.force_update.title'),
                  style: theme.textTheme.headlineSmall,
                ),
                const SizedBox(height: AppSpacing.sm),
                TintText(
                  context.tc('app.force_update.body'),
                  textAlign: TextAlign.center,
                  style: theme.textTheme.bodyLarge,
                ),
              ],
            ),
          ),
        ),
      ),
    );
  }
}
