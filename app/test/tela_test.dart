// Fumaça da interface desktop contra a biblioteca Rust real (EDITOR_FFI_LIB).
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/main.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];

  testWidgets('abre, mostra a hierarquia, cria e apaga retângulos, roda a prévia', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();

    expect(find.text('HIERARQUIA'), findsOneWidget);
    expect(find.text('INSPETOR'), findsOneWidget);
    expect(find.text('bloco_a'), findsOneWidget);

    await t.tap(find.text('bloco_a'));
    await t.pump();
    expect(find.text('TRANSFORM'), findsOneWidget);

    await t.tap(find.text('+ Adicionar objeto'));
    await t.pump();
    expect(find.text('ADICIONAR OBJETO'), findsOneWidget);
    expect(find.text('FUTURO'), findsNWidgets(3)); // sprite, texto, corpo físico: ainda desativados
    await t.tap(find.text('Sprite')); // desativado: não cria nada
    await t.pump();
    expect(find.text('ADICIONAR OBJETO'), findsOneWidget);
    await t.tap(find.text('Retângulo'));
    await t.pump();
    expect(find.text('ADICIONAR OBJETO'), findsNothing);
    expect(find.text('retangulo'), findsWidgets);

    await t.tap(find.text('Apagar'));
    await t.pump();

    await t.tap(find.text('Prévia'));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Pausar'), findsOneWidget);
    await t.tap(find.text('Parar'));
    await t.pump();
    expect(find.text('Prévia'), findsOneWidget);
  });
}
