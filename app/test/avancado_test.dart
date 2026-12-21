import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/avancado.dart';

void main() {
  test('erroDeJson aceita JSON e explica o erro', () {
    expect(erroDeJson('{"a": 1}'), isNull);
    expect(erroDeJson('[1, 2]'), isNull);
    expect(erroDeJson('{a: 1}'), isNotNull);
    expect(erroDeJson('   '), isNotNull);
  });

  test('os modelos de componente e de estado são JSON válido', () {
    for (final m in [...modelosComponente, ...modelosEstado]) {
      expect(erroDeJson(m.$3), isNull, reason: m.$1);
    }
  });

  test('bonito indenta JSON e deixa outro texto como está', () {
    expect(bonito('{"a":1}'), '{\n  "a": 1\n}');
    expect(bonito('nao e json'), 'nao e json');
  });

  testWidgets('o editor de código só deixa aplicar JSON válido', (t) async {
    String? saida;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => saida = await showDialog<String>(
            context: c,
            builder: (_) => const DialogoCodigo(titulo: 'x', inicial: '{"a": 1}', validar: erroDeJson),
          ),
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('codigo')), '{quebrado');
    await t.pump();
    expect(find.textContaining('JSON inválido'), findsOneWidget);
    await t.tap(find.text('Aplicar'));
    await t.pumpAndSettle();
    expect(saida, isNull, reason: 'botão desabilitado: o diálogo continua aberto');
    await t.enterText(find.byKey(const ValueKey('codigo')), '{"b": 2}');
    await t.pump();
    await t.tap(find.text('Aplicar'));
    await t.pumpAndSettle();
    expect(saida, '{"b": 2}');
  });
}
