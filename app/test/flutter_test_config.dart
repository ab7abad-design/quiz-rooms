import 'dart:async';

import 'package:flutter_test/flutter_test.dart';

/// Runs around every test file: a tap that misses its widget fails the test
/// (it used to print a warning and let the test pass).
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  WidgetController.hitTestWarningShouldBeFatal = true;
  await testMain();
}
