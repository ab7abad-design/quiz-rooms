import 'package:flutter_test/flutter_test.dart';
import 'package:quiz_rooms/backend/backend.dart';
import 'package:quiz_rooms/backend/backend_config.dart';
import 'package:quiz_rooms/main.dart';

class FakeBackend implements Backend {
  FakeBackend({this.fail = false});
  final bool fail;

  @override
  String get name => 'Fake';

  @override
  Future<void> init() async {}

  @override
  Future<Duration> ping() async {
    if (fail) throw Exception('down');
    return const Duration(milliseconds: 42);
  }
}

void main() {
  testWidgets('shows connected state with latency', (tester) async {
    await tester.pumpWidget(QuizRoomsApp(backend: FakeBackend()));
    await tester.pumpAndSettle();
    expect(find.textContaining('متصل بـ Fake'), findsOneWidget);
    expect(find.textContaining('42 ms'), findsOneWidget);
  });

  testWidgets('shows error when server is down', (tester) async {
    await tester.pumpWidget(QuizRoomsApp(backend: FakeBackend(fail: true)));
    await tester.pumpAndSettle();
    expect(find.textContaining('تعذّر الاتصال'), findsOneWidget);
  });

  test('config is incomplete without url and key', () {
    const c = BackendConfig(provider: 'supabase', url: '', publicKey: '');
    expect(c.isComplete, isFalse);
  });
}
