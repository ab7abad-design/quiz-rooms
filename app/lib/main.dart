import 'package:flutter/foundation.dart';
import 'package:material_ui/material_ui.dart';
import 'package:package_info_plus/package_info_plus.dart';

import 'ads/ad_provider.dart';
import 'backend/backend.dart';
import 'backend/backend_config.dart';
import 'backend/backend_factory.dart';
import 'core/app_state.dart';
import 'core/texts.dart';
import 'screens/startup_screen.dart';
import 'ui/game_background.dart';
import 'ui/look.dart';
import 'ui/tint_text.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final texts = await AppTexts.loadDefaults();
  final config = BackendConfig.fromEnvironment();
  if (!config.isComplete) {
    runApp(_ConfigMissing(texts: texts));
    return;
  }
  final backend = createBackend(config);
  final info = await PackageInfo.fromPlatform();
  final state = AppState(
    backend: backend,
    texts: texts,
    appVersion: info.version,
    platform: _platform(),
    ads: createAdProvider(),
  );
  runApp(QuizRoomsApp(state: state));
  try {
    await backend.init();
    await state.start();
  } catch (e) {
    state.fail(e);
  }
}

String _platform() {
  if (kIsWeb) return 'web';
  return switch (defaultTargetPlatform) {
    TargetPlatform.iOS => 'ios',
    _ => 'android',
  };
}

class QuizRoomsApp extends StatelessWidget {
  const QuizRoomsApp({super.key, required this.state});

  final AppState state;

  @override
  Widget build(BuildContext context) {
    return AppScope(
      state: state,
      child: Builder(
        builder: (context) => MaterialApp(
          title: context.t('app.title'),
          debugShowCheckedModeBanner: false,
          locale: const Locale('ar'),
          supportedLocales: const [Locale('ar')],
          localizationsDelegates: GlobalMaterialLocalizations.delegates,
          // The palette chosen in the dashboard (violet until it loads).
          theme: gameThemeFrom(context.app.config),
          themeMode: ThemeMode.dark,
          // One shared background behind every page.
          builder: (context, child) =>
              GameBackground(child: child ?? const SizedBox.shrink()),
          home: const StartupGate(),
        ),
      ),
    );
  }
}

class _ConfigMissing extends StatelessWidget {
  const _ConfigMissing({required this.texts});

  final AppTexts texts;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      locale: const Locale('ar'),
      supportedLocales: const [Locale('ar')],
      localizationsDelegates: GlobalMaterialLocalizations.delegates,
      home: Scaffold(
        body: Center(child: TintText(texts.t('startup.config_missing'))),
      ),
    );
  }
}

/// Exposed for tests: builds the app around an existing backend.
@visibleForTesting
QuizRoomsApp buildTestApp(Backend backend, AppTexts texts) => QuizRoomsApp(
  state: AppState(
    backend: backend,
    texts: texts,
    appVersion: '1.0.0',
    platform: 'android',
  ),
);
