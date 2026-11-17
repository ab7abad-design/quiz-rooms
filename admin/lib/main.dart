import 'package:brand/brand.dart';
import 'package:material_ui/material_ui.dart';

import 'app/auth_gate.dart';
import 'backend/admin_backend.dart';
import 'backend/backend_config.dart';
import 'backend/backend_factory.dart';
import 'l10n/app_localizations.dart';
import 'ui/common.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = BackendConfig.fromEnvironment();
  AdminBackend? backend;
  Object? startupError;
  if (config.isComplete) {
    try {
      backend = createAdminBackend(config);
      await backend.init();
    } catch (e) {
      startupError = e;
    }
  }
  runApp(AdminApp(backend: backend, startupError: startupError));
}

class AdminApp extends StatelessWidget {
  const AdminApp({super.key, required this.backend, this.startupError});

  /// Null when the config file is missing or the server could not start.
  final AdminBackend? backend;
  final Object? startupError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      onGenerateTitle: (context) => context.l10n.appTitle,
      debugShowCheckedModeBanner: false,
      locale: const Locale('ar'),
      supportedLocales: AppLocalizations.supportedLocales,
      localizationsDelegates: const [
        AppLocalizations.delegate,
        ...GlobalMaterialLocalizations.delegates,
      ],
      theme: buildBrandTheme(Brightness.light, dense: true),
      darkTheme: buildBrandTheme(Brightness.dark, dense: true),
      home: backend == null
          ? _StartupProblem(error: startupError)
          : AuthGate(backend: backend!),
    );
  }
}

class _StartupProblem extends StatelessWidget {
  const _StartupProblem({this.error});

  final Object? error;

  @override
  Widget build(BuildContext context) {
    final l10n = context.l10n;
    return Scaffold(
      body: EmptyState(
        icon: Icons.settings_suggest,
        message: error == null
            ? l10n.configMissing
            : l10n.startupFailed(error.toString()),
      ),
    );
  }
}
