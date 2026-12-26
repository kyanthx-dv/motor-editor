// Troca de tema pelo menu: muda as cores na hora e a escolha fica salva.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/tema.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];

  testWidgets('menu troca o tema, guarda a escolha e carrega de volta', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => temaAtual.value = paletas.first);
    final tmp = Directory.systemTemp.createTempSync('editor_tema_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final arquivo = '${tmp.path}/tema.txt';

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed, arquivoTema: arquivo)));
    await t.pump();

    await t.tap(find.byKey(const ValueKey('menu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Configurações…'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('tema-claro')));
    await t.pumpAndSettle();
    expect(temaAtual.value.id, 'claro');
    expect(File(arquivo).readAsStringSync(), 'claro');

    temaAtual.value = paletas.first;
    carregarTema(arquivo);
    expect(Cores.painel, paletas.firstWhere((p) => p.id == 'claro').painel);
  });
}
