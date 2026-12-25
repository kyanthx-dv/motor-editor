import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/editor_blocos.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/inspetor.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/tema.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];
  Finder k(String s) => find.byKey(ValueKey(s));

  testWidgets('seções: abrir, fechar, procurar um campo', (t) async {
    secoesFechadas.clear();
    addTearDown(() => secoesFechadas
      ..clear()
      ..add('Velocidade'));
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Inspetor(itens: [
          const Text('Nome'),
          const TituloSecao('a', 'Posição', Icons.add),
          CampoNum(rotulo: 'largura', valor: 1, onValor: (_) {}),
          const Text('linha'),
          const TituloSecao('b', 'Física', Icons.add, palavras: 'hitbox'),
          const Text('massa'),
        ]),
      ),
    ));
    await t.tap(k('secao-a'));
    await t.pump();
    expect(find.text('largura'), findsNothing);
    // a busca abre a seção e deixa só o campo
    await t.enterText(k('busca-inspetor'), 'LARG');
    await t.pump();
    expect(find.text('largura'), findsOneWidget);
    expect(find.text('linha'), findsNothing);
    expect(find.text('Física'), findsNothing);
    await t.enterText(k('busca-inspetor'), 'fisica');
    await t.pump();
    expect(find.text('massa'), findsOneWidget);
    await t.enterText(k('busca-inspetor'), '');
    await t.pump();
    await t.tap(k('inspetor-tudo'));
    await t.pump();
    expect(find.text('massa'), findsNothing);
    await t.tap(k('inspetor-tudo'));
    await t.pump();
    expect(find.text('massa'), findsOneWidget);
    expect(find.text('largura'), findsOneWidget);
  });

  testWidgets('script do objeto: criar em blocos, tirar e usar de novo', (t) async {
    t.view.physicalSize = const Size(1366, 900);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_insp_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.projetoCriar(tmp.path, 'Jogo');
    final id = ed.criar(100, 80);
    ed.nome(id, 'Árvore');
    Map<String, dynamic> comps() => jsonDecode(ed.componentesJson(id)) as Map<String, dynamic>;
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    await t.tap(find.byType(Draggable<int>).first);
    await t.pumpAndSettle(const Duration(milliseconds: 400));
    Future<void> tocar(String c) async {
      await t.ensureVisible(k(c));
      await t.pumpAndSettle();
      await t.tap(k(c));
      await t.pumpAndSettle();
    }

    await tocar('programar-blocos');
    expect(comps()['Script'], {'arquivo': 'scripts/arvore.luau'});
    expect(find.byType(EditorBlocos), findsOneWidget);
    expect(k('script-de-$id'), findsOneWidget);
    await tocar('tirar-script');
    expect(comps().containsKey('Script'), isFalse);
    expect(k('script-de-$id'), findsNothing);
    await tocar('usar-script');
    await tocar('opcao-arvore.luau');
    expect(comps()['Script'], {'arquivo': 'scripts/arvore.luau'});
    // cada componente é uma seção própria, com o seu botão de tirar
    await tocar('adicionar-recurso');
    expect(k('opcao-Script'), findsNothing);
    await tocar('opcao-vida');
    expect(k('secao-rec:vida'), findsOneWidget);
    await tocar('remover-vida');
    expect(comps().containsKey('vida'), isFalse);
    await t.pump(const Duration(seconds: 5));
  }, skip: lib == null);
}
