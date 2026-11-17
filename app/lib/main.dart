import 'package:material_ui/material_ui.dart';

import 'backend/backend.dart';
import 'backend/backend_config.dart';
import 'backend/backend_factory.dart';

Future<void> main() async {
  WidgetsFlutterBinding.ensureInitialized();
  final config = BackendConfig.fromEnvironment();
  Backend? backend;
  Object? startupError;
  if (!config.isComplete) {
    startupError = 'ملف الإعدادات ناقص: شغّل التطبيق مع config/dev.json';
  } else {
    try {
      backend = createBackend(config);
      await backend.init();
    } catch (e) {
      startupError = e;
    }
  }
  runApp(QuizRoomsApp(backend: backend, startupError: startupError));
}

class QuizRoomsApp extends StatelessWidget {
  const QuizRoomsApp({super.key, this.backend, this.startupError});

  final Backend? backend;
  final Object? startupError;

  @override
  Widget build(BuildContext context) {
    return MaterialApp(
      title: 'غرف المسابقات',
      debugShowCheckedModeBanner: false,
      theme: ThemeData(colorSchemeSeed: Colors.teal, useMaterial3: true),
      builder: (context, child) =>
          Directionality(textDirection: TextDirection.rtl, child: child!),
      home: ConnectionCheckScreen(backend: backend, startupError: startupError),
    );
  }
}

/// Temporary screen for step 6: proves the app reaches the server.
class ConnectionCheckScreen extends StatefulWidget {
  const ConnectionCheckScreen({super.key, this.backend, this.startupError});

  final Backend? backend;
  final Object? startupError;

  @override
  State<ConnectionCheckScreen> createState() => _ConnectionCheckScreenState();
}

class _ConnectionCheckScreenState extends State<ConnectionCheckScreen> {
  String _status = 'جارٍ الاتصال بالخادم...';
  bool? _ok;

  @override
  void initState() {
    super.initState();
    _check();
  }

  Future<void> _check() async {
    final backend = widget.backend;
    if (backend == null) {
      setState(() {
        _ok = false;
        _status = 'تعذّر التشغيل: ${widget.startupError}';
      });
      return;
    }
    setState(() {
      _ok = null;
      _status = 'جارٍ الاتصال بالخادم...';
    });
    try {
      final t = await backend.ping();
      setState(() {
        _ok = true;
        _status = 'متصل بـ ${backend.name}\nزمن الاستجابة: ${t.inMilliseconds} ms';
      });
    } catch (e) {
      setState(() {
        _ok = false;
        _status = 'تعذّر الاتصال: $e';
      });
    }
  }

  @override
  Widget build(BuildContext context) {
    final icon = switch (_ok) {
      true => const Icon(Icons.check_circle, color: Colors.green, size: 72),
      false => const Icon(Icons.error, color: Colors.red, size: 72),
      null => const CircularProgressIndicator(),
    };
    return Scaffold(
      appBar: AppBar(title: const Text('غرف المسابقات')),
      body: Center(
        child: Padding(
          padding: const EdgeInsets.all(24),
          child: Column(
            mainAxisSize: MainAxisSize.min,
            children: [
              icon,
              const SizedBox(height: 16),
              Text(_status,
                  textAlign: TextAlign.center,
                  style: Theme.of(context).textTheme.titleMedium),
              const SizedBox(height: 24),
              FilledButton(onPressed: _check, child: const Text('أعد الفحص')),
            ],
          ),
        ),
      ),
    );
  }
}
