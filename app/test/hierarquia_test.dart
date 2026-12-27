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

  testWidgets('no mapa: o filho ganha do pai, outro clique passa ao de baixo, e a família fica a um clique', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    // O pai é o mais novo e tapa os outros; o filho também tem um filho, do mesmo tamanho.
    final neto = ed.criar(400, 220), filho = ed.criar(400, 220), pai = ed.criar(400, 220);
    ed.definirPai(filho, pai);
    ed.definirPai(neto, filho);
    ed.nome(pai, 'avo');
    ed.nome(filho, 'mae');
    ed.nome(neto, 'bebe');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pumpAndSettle();
    String nome() => t.widget<TextField>(find.descendant(of: find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('nome')), matching: find.byType(TextField)).first).controller!.text;
    final mapa = t.state<State>(find.byType(TelaEditor)) as dynamic;
    Future<void> clicar() async {
      final caixa = t.getTopLeft(find.byWidgetPredicate((w) => w is CustomPaint && w.painter.runtimeType.toString().contains('Viewport')).first);
      await t.tapAt(caixa + (mapa.vp.tela(const Offset(400, 220)) as Offset));
      await t.pumpAndSettle();
    }

    await clicar();
    expect(nome(), 'bebe');
    await clicar();
    expect(nome(), 'mae');
    await clicar();
    expect(nome(), 'avo');
    await clicar();
    expect(nome(), 'bebe');
    await t.ensureVisible(find.byKey(const ValueKey('pai')));
    await t.tap(find.byKey(const ValueKey('pai')));
    await t.pumpAndSettle();
    expect(nome(), 'mae');
    await t.ensureVisible(find.byKey(ValueKey('filho-$neto')));
    await t.tap(find.byKey(ValueKey('filho-$neto')));
    await t.pumpAndSettle();
    expect(nome(), 'bebe');
    await t.pumpWidget(const SizedBox());
  }, skip: lib == null);
}
