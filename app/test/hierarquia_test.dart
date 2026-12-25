// Busca da hierarquia e seções recolhíveis do inspetor, contra a biblioteca Rust real.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/main.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];

  testWidgets('busca filtra a hierarquia e seção recolhida esconde os campos', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();

    await t.enterText(find.byKey(const ValueKey('campo-busca')), 'não existe isso');
    await t.pump();
    expect(find.text('bloco_a'), findsNothing);
    await t.enterText(find.byKey(const ValueKey('campo-busca')), 'BLOCO_A');
    await t.pump();
    expect(find.text('bloco_a'), findsOneWidget);
    final n = find.byType(Draggable<int>).evaluate().length;
    await t.tap(find.byKey(const ValueKey('campo-busca-limpar')));
    await t.pump();
    expect(find.byType(Draggable<int>).evaluate().length, greaterThan(n));

    await t.tap(find.text('bloco_a'));
    await t.pump();
    expect(find.text('x'), findsWidgets);
    final antes = find.text('x').evaluate().length;
    await t.tap(find.byKey(const ValueKey('secao-Transform')));
    await t.pump();
    expect(find.text('Posição e tamanho'), findsOneWidget);
    expect(find.text('x').evaluate().length, lessThan(antes));
    await t.pump(const Duration(milliseconds: 400));
  });
}
