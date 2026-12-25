// Luz, neon e o modo simples, contra a biblioteca Rust real.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/interface.dart';
import 'package:motor_editor_app/luz.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/modelos_projeto.dart';
import 'package:motor_editor_app/nivel.dart';
import 'package:motor_editor_app/tela_inicial.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];
  late EditorNativo ed;

  Future<void> abrir(WidgetTester t) async {
    t.view.physicalSize = const Size(1366, 768);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_luz_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    addTearDown(() {
      modoCompleto.value = true;
      maisAbertos.clear();
    });
    await t.runAsync(() async {
      ed = EditorNativo.abrirBiblioteca(caminho: lib);
      await criarDeModelo(ed, tmp.path, 'Jogo', modelosDeProjeto.firstWhere((m) => m.id == 'cima'));
    });
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
  }

  Future<void> tocar(WidgetTester t, String chave) async {
    await t.ensureVisible(find.byKey(ValueKey(chave)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey(chave)));
    await t.pumpAndSettle();
  }

  Finder k(String chave) => find.byKey(ValueKey(chave));
  Map<String, dynamic> estado() => jsonDecode(ed.estadoJson()) as Map<String, dynamic>;
  Map<String, dynamic> comps(int id) => jsonDecode(ed.componentesJson(id)) as Map<String, dynamic>;

  testWidgets('escurece a cena, cria uma luz e põe neon num objeto', (t) async {
    await abrir(t);
    expect(k('ver-noite'), findsNothing);
    await tocar(t, 'cena-escura');
    expect(estado()['luz']['escuro'], 0.85);
    // O botão da barra só clareia o editor.
    await tocar(t, 'ver-noite');
    expect(estado()['luz']['escuro'], 0.85);
    await tocar(t, 'ver-noite');
    await tocar(t, 'criar');
    await tocar(t, 'opcao-luz');
    var q = ed.itensDocumento();
    final luz = q.id(q.n - 1);
    expect(comps(luz)['Luz']['raio'], 150);
    await tocar(t, 'op-$luz-Luz-lanterna');
    expect(comps(luz)['Luz']['abertura'], 60);
    expect(comps(luz)['Luz']['aponta'], 'anda');
    await tocar(t, 'op-$luz-Luz-volta');
    expect(comps(luz)['Luz'].containsKey('abertura'), isFalse);

    await t.tap(find.text('jogador').first);
    await t.pumpAndSettle();
    q = ed.itensDocumento();
    final jogador = q.id(ed.nomesDocumento().indexOf('jogador'));
    await tocar(t, 'neon-mapa');
    expect(comps(jogador)['Brilho'], {'cor': corDoNeon, 'tamanho': 16});
    // Desligar guarda a cor.
    await tocar(t, 'neon-mapa');
    expect(comps(jogador)['Brilho']['ligado'], false);
    expect(comps(jogador)['Brilho']['tamanho'], 16);
    ed.validar();
    expect(t.takeException(), isNull);
  });

  testWidgets('modo simples guarda o raro, mostra o que já mudou e volta com um clique', (t) async {
    await abrir(t);
    await t.tap(find.text('jogador').first);
    await t.pumpAndSettle();
    final q = ed.itensDocumento();
    final id = q.id(ed.nomesDocumento().indexOf('jogador'));
    ed.definirComponente(id, 'Body', '{"w": 20, "h": 20, "massa": 1, "amortecimento": 0}');
    await t.tap(k('nivel'));
    await t.pumpAndSettle();
    expect(modoCompleto.value, isFalse);
    expect(find.text('Velocidade'), findsNothing);
    expect(k('editar-Body'), findsNothing);
    expect(k('campo-$id-Body-semGravidade'), findsNothing);
    expect(k('op-$id-Body-semGravidade'), findsNothing);
    await tocar(t, 'mais-rec:Body');
    expect(k('op-$id-Body-semGravidade'), findsOneWidget);
    await tocar(t, 'op-$id-Body-semGravidade');
    await tocar(t, 'mais-rec:Body');
    // Mudado: já não se esconde.
    expect(k('op-$id-Body-semGravidade'), findsOneWidget);
    await tocar(t, 'mais-secoes');
    expect(find.text('Velocidade'), findsOneWidget);
    // O menu também: o raro fica em Mais.
    await t.tap(k('menu'));
    await t.pumpAndSettle();
    expect(find.text('Validar'), findsNothing);
    await t.tap(find.text('Mais…'));
    await t.pumpAndSettle();
    await t.tap(find.text('Mostrar tudo no editor'));
    await t.pumpAndSettle();
    expect(modoCompleto.value, isTrue);
    expect(k('editar-Body'), findsOneWidget);
    expect(t.takeException(), isNull);
  });

  test('a escolha do modo fica guardada; quem nunca escolheu começa no simples', () {
    final d = Directory.systemTemp.createTempSync('editor_nivel_');
    addTearDown(() => d.deleteSync(recursive: true));
    final f = '${d.path}/layout.json';
    expect(Arrumacao.ler(f).completo, isNull);
    Arrumacao().gravar(f);
    expect(Arrumacao.ler(f).completo, modoCompleto.value);
  });

  test('o escuro segue a variável e o desligado não conta', () {
    expect(escuroDaCena({'escuro': 'noite'}, {'noite': 0.4}), 0.4);
    expect(escuroDaCena({'escuro': 1, 'ligada': false}, const {}), 0);
    expect(escuroDaCena(null, const {}), 0);
    expect(focoDe({'ligada': false}, (o) => o, Offset.zero, 1, 0), isNull);
    expect(focoDe({'raio': 50, 'dx': 10}, (o) => o * 2, Offset.zero, 2, 0)!.centro, const Offset(20, 0));
  });
}
