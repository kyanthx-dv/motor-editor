import 'dart:async';

import 'package:motor_editor_app/nivel.dart';

/// Os testes mexem em todos os campos: partem do modo completo. O modo simples tem os testes dele.
Future<void> testExecutable(FutureOr<void> Function() testMain) async {
  modoCompleto.value = true;
  await testMain();
}
