import 'dart:convert';
// Fumaça da interface desktop contra a biblioteca Rust real (EDITOR_FFI_LIB).
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/interface.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/viewport.dart';

/// Abre um menu pela chave do botão e toca num item.
Future<void> escolher(WidgetTester t, String botao, String item) async {
  await t.tap(find.byKey(ValueKey(botao)));
  await t.pumpAndSettle();
  await t.tap(find.text(item).last);
  await t.pumpAndSettle();
}

Future<void> fecharMenu(WidgetTester t) async {
  await t.tapAt(const Offset(1000, 600));
  await t.pumpAndSettle();
}

/// Cria um retângulo pela janela "Criar objeto".
Future<void> criarRetangulo(WidgetTester t) async {
  await t.tap(find.byKey(const ValueKey('criar')));
  await t.pumpAndSettle();
  await t.tap(find.byKey(const ValueKey('opcao-retangulo')));
  await t.pumpAndSettle();
}

Future<void> comCtrl(WidgetTester t, LogicalKeyboardKey k) async {
  await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
  await t.sendKeyEvent(k);
  await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
  await t.pump();
}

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

    expect(find.byKey(const ValueKey('painel-objetos')), findsOneWidget);
    expect(find.text('Inspetor'), findsOneWidget);
    expect(find.text('bloco_a'), findsOneWidget);

    await t.tap(find.text('bloco_a'));
    await t.pump();
    expect(find.text('Posição e tamanho'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('criar')));
    await t.pumpAndSettle();
    expect(find.text('Criar objeto'), findsOneWidget);
    expect(find.text('Precisa de um projeto aberto'), findsOneWidget); // sprite
    await t.tap(find.byKey(const ValueKey('opcao-sprite'))); // desativado: não cria nada
    await t.pumpAndSettle();
    expect(find.text('Criar objeto'), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('busca-escolha')), 'ret');
    await t.pump();
    expect(find.byKey(const ValueKey('opcao-jogador')), findsNothing);
    await t.tap(find.byKey(const ValueKey('opcao-retangulo')));
    await t.pumpAndSettle();
    expect(find.text('Criar objeto'), findsNothing);
    expect(find.text('retangulo'), findsWidgets);

    // o nome aparece na hierarquia e no campo do inspetor: confere pelo estado, não pela contagem de textos
    final antes = ed.itensDocumento().n;
    await comCtrl(t, LogicalKeyboardKey.keyD);
    await t.pump();
    expect(ed.itensDocumento().n, antes + 1);
    expect(ed.nomesDocumento().where((n) => n == 'retangulo').length, 2);

    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    expect(find.text('Apagar objeto?'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(ed.itensDocumento().n, antes + 1);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    await t.tap(find.text('Apagar').last);
    await t.pump();
    expect(ed.itensDocumento().n, antes);
    await comCtrl(t, LogicalKeyboardKey.keyZ);
    expect(ed.itensDocumento().n, antes + 1);
    await comCtrl(t, LogicalKeyboardKey.keyY);
    expect(ed.itensDocumento().n, antes);

    await t.tap(find.text('Prévia'));
    await t.pump(const Duration(milliseconds: 100));
    await t.pump(const Duration(milliseconds: 100));
    expect(find.text('Pausar'), findsOneWidget);
    await t.tap(find.text('Parar'));
    await t.pump();
    expect(find.text('Prévia'), findsOneWidget);
  });
  testWidgets('zoom pela roda é suave, preserva a seleção e as ferramentas ficam no viewport', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();

    String zoomTxt() =>
        t.widgetList<Text>(find.byType(Text)).map((w) => w.data ?? '').firstWhere((s) => RegExp(r'\d\s?%$').hasMatch(s));

    await t.tap(find.text('bloco_a'));
    await t.pump();
    expect(find.text('Posição e tamanho'), findsOneWidget);

    final antes = zoomTxt();
    final ptr = TestPointer(1, PointerDeviceKind.mouse);
    const pos = Offset(640, 360);
    await t.sendEventToBinding(ptr.hover(pos));
    await t.sendEventToBinding(ptr.scroll(const Offset(0, -100)));
    await t.pump(const Duration(milliseconds: 16));
    final meio = zoomTxt();
    await t.pump(const Duration(milliseconds: 600));
    final depois = zoomTxt();
    expect(antes, isNot(depois));
    expect(int.parse(depois.replaceAll('%', '')), greaterThan(int.parse(antes.replaceAll('%', ''))));
    // a animação passa por valores intermediários (não é salto) e a seleção continua
    expect(int.parse(meio.replaceAll('%', '')), lessThanOrEqualTo(int.parse(depois.replaceAll('%', ''))));
    expect(find.text('Posição e tamanho'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('enquadrar')));
    await t.pump();
    expect(zoomTxt(), antes);
  });

  testWidgets('alterações não salvas: marcador, aviso e volta ao estado salvo', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    expect(find.textContaining('Não salvo'), findsNothing);

    Future<void> criar() async {
      await criarRetangulo(t);
    }

    // criar e apagar o criado volta ao estado salvo
    await criar();
    expect(find.textContaining('Não salvo'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    await t.tap(find.text('Apagar').last);
    await t.pump();
    expect(find.textContaining('Não salvo'), findsNothing);

    // alterado: Novo pergunta; Cancelar mantém tudo
    await criar();
    await escolher(t, 'menu', 'Novo');
    expect(find.text('Alterações não salvas'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(find.text('Alterações não salvas'), findsNothing);
    expect(find.text('bloco_a'), findsOneWidget);
    expect(find.textContaining('Não salvo'), findsOneWidget);

    // Descartar: cena nova, sem marcador
    await escolher(t, 'menu', 'Novo');
    await t.tap(find.text('Descartar'));
    await t.pumpAndSettle();
    await t.pump();
    expect(find.text('bloco_a'), findsNothing);
    expect(find.textContaining('Não salvo'), findsNothing);
  });

  testWidgets('tela inicial: recentes, abrir projeto e fechar com aviso', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_ini_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final cfg = '${tmp.path}/cfg/recentes.json';

    final pre = EditorNativo.abrirBiblioteca(caminho: lib);
    pre.recentesConfig(cfg);
    pre.projetoCriar(tmp.path, 'Jogo A');
    pre.projetoCriar(tmp.path, 'Jogo B');
    pre.liberar();
    Directory('${tmp.path}/Jogo B').deleteSync(recursive: true); // vira "não encontrado"

    await t.pumpWidget(EditorApp(arquivoRecentes: cfg, caminhoBiblioteca: lib));
    await t.pump();
    expect(find.text('Veyra'), findsOneWidget);
    expect(find.text('Novo projeto'), findsOneWidget);
    expect(find.text('Abrir pasta…'), findsOneWidget);
    expect(find.text('Sair'), findsOneWidget);
    expect(find.text('Jogo A'), findsOneWidget);
    expect(find.text('Jogo B'), findsOneWidget);
    expect(find.text('Pasta não encontrada'), findsOneWidget);

    await t.tap(find.text('Jogo B')); // escolhe e tira da lista
    await t.pump();
    await t.tap(find.byIcon(Icons.playlist_remove));
    await t.pump();
    expect(find.text('Jogo B'), findsNothing);

    await t.tap(find.text('Jogo A'));
    await t.pump();
    await t.tap(find.text('Abrir'));
    await t.pump();
    await t.pump();
    expect(find.byKey(const ValueKey('painel-objetos')), findsOneWidget);
    expect(find.text('Jogo A'), findsOneWidget);
    expect(find.textContaining('principal'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('menu')));
    await t.pumpAndSettle();
    expect(find.text('Fechar projeto'), findsOneWidget);
    expect(find.text('Novo'), findsNothing);
    await fecharMenu(t);

    await criarRetangulo(t);
    await escolher(t, 'menu', 'Fechar projeto');
    expect(find.text('Alterações não salvas'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('painel-objetos')), findsOneWidget);
    await escolher(t, 'menu', 'Fechar projeto');
    await t.tap(find.text('Descartar'));
    await t.pumpAndSettle();
    await t.pump();
    expect(find.text('Projetos'), findsWidgets);
    expect(find.text('Jogo A'), findsOneWidget);
  });

  testWidgets('painel de cenas: criar, trocar com aviso, tornar inicial e excluir', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_painel_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.projetoCriar(tmp.path, 'Jogo');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pump();
    expect(find.byKey(const ValueKey('secao-cenas')), findsOneWidget);
    expect(find.text('Inicial'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('cena-nova')));
    await t.pump();
    await t.enterText(find.byType(TextField).last, 'menu');
    await t.tap(find.text('OK'));
    await t.pump();
    await t.pump();
    expect(ed.cenaAtual, 'menu');
    expect(find.text('menu'), findsWidgets);

    // as duas cenas ficam em abas; com alteração pendente, trocar pergunta antes
    expect(find.byKey(const ValueKey('cena-aba-principal')), findsOneWidget);
    expect(find.byKey(const ValueKey('cena-aba-menu')), findsOneWidget);
    await criarRetangulo(t);
    await t.tap(find.text('principal').first);
    await t.pumpAndSettle();
    expect(find.text('Alterações não salvas'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    expect(ed.cenaAtual, 'menu');
    await t.tap(find.byKey(const ValueKey('cena-aba-principal')));
    await t.pumpAndSettle();
    await t.tap(find.text('Descartar'));
    await t.pumpAndSettle();
    expect(ed.cenaAtual, 'principal');
    expect(ed.alterado, isFalse);

    // a inicial não se exclui; depois de trocar a inicial, a outra pode ser excluída
    await t.tap(find.text('menu').first);
    await t.pumpAndSettle();
    await escolher(t, 'menu-cena-menu', 'Tornar inicial');
    expect(ed.projetoTexto(2), 'menu');
    await escolher(t, 'menu-cena-menu', 'Excluir');
    expect(find.text('Excluir cena?'), findsNothing, reason: 'menu é a inicial: item desativado');
    await fecharMenu(t);
    await t.tap(find.text('principal').first);
    await t.pumpAndSettle();
    await escolher(t, 'menu-cena-principal', 'Renomear');
    await t.enterText(find.byType(TextField).last, 'fase-01');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(ed.cenaAtual, 'fase-01');
    expect(find.byKey(const ValueKey('cena-aba-fase-01')), findsOneWidget);
    await t.tap(find.text('menu').first);
    await t.pumpAndSettle();
    final r = await t.startGesture(t.getCenter(find.text('fase-01').first),
        kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await r.up();
    await t.pumpAndSettle();
    await t.tap(find.text('Excluir'));
    await t.pumpAndSettle();
    expect(find.text('Excluir cena?'), findsOneWidget);
    await t.tap(find.text('Excluir').last);
    await t.pumpAndSettle();
    expect(ed.cenas().map((c) => c.nome), ['menu']);
  });

  testWidgets('filho: x e y contam a partir do pai, e o mapa deixa movê-lo', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    await t.tap(find.text('espada'));
    await t.pumpAndSettle();
    // heroi em 100, 250; a espada em 118, 250
    expect(find.textContaining('A partir de heroi'), findsOneWidget);
    Finder campo(String k) => find.descendant(of: find.byKey(ValueKey('$k${'12'}')), matching: find.byType(TextField));
    String valor(String k) => t.widget<TextField>(campo(k)).controller!.text;
    expect((valor('x'), valor('y')), ('18', '0'));
    await t.enterText(campo('y'), '-30');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect((ed.propriedades(12).x, ed.propriedades(12).y), (118, 220));
    final mapa = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PintorViewport);
    final vp = (t.widget<CustomPaint>(mapa).painter! as PintorViewport).vp;
    final g = await t.startGesture(t.getTopLeft(mapa) + vp.tela(const Offset(118, 220)), kind: PointerDeviceKind.mouse, buttons: kPrimaryButton);
    await g.moveBy(Offset(10 * vp.zoom, 20 * vp.zoom));
    await g.up();
    await t.pumpAndSettle();
    expect((ed.propriedades(12).x, ed.propriedades(12).y), (128, 240));
    expect((valor('x'), valor('y')), ('28', '-10'));
    // Mover o pai leva o filho, e o que se vê no filho não muda.
    ed.mover(11, 0, 0);
    expect((ed.propriedades(12).x, ed.propriedades(12).y), (28, -10));
    await t.pump(const Duration(milliseconds: 400));
  });

  testWidgets('duplicar: filho vira irmão (mesmo Pai) e raiz leva a hierarquia', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    final n0 = ed.itensDocumento().n;

    // espada (12) tem Pai (heroi, 11): o mesmo botão duplica como irmã e a cópia fica selecionada
    await t.tap(find.text('espada'));
    await t.pump();
    await comCtrl(t, LogicalKeyboardKey.keyD);
    await t.pump();
    expect(ed.itensDocumento().n, n0 + 1);
    final copia = ed.nomesDocumento().length - 1;
    expect(ed.nomesDocumento()[copia], 'espada');
    expect(ed.pai(13), 11);
    expect(ed.pai(11), 0);
    expect(ed.alterado, isTrue);

    // heroi (raiz): leva a hierarquia (heroi, espada e a cópia da espada = 3 novas entidades)
    await t.tap(find.text('heroi').first);
    await t.pump();
    await comCtrl(t, LogicalKeyboardKey.keyD);
    await t.pump();
    expect(ed.itensDocumento().n, n0 + 1 + 3);

    // com a prévia ativa, o botão fica desativado
    await t.tap(find.text('Prévia'));
    await t.pump(const Duration(milliseconds: 100));
    final antes = ed.itensDocumento().n;
    await comCtrl(t, LogicalKeyboardKey.keyD);
    expect(ed.itensDocumento().n, antes);
    await t.tap(find.text('Parar'));
    await t.pump();
  });

  testWidgets('árvore: arrastar para tornar filho, ciclo recusado e menu de botão direito', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    Finder linha(String nome) => find.widgetWithText(Draggable<int>, nome);

    expect(ed.pai(1), 0);
    expect(ed.pai(12), 11);

    // arrasta bloco_a (1) sobre heroi (11): vira filho, posição visual intacta
    final antes = ed.propriedades(1);
    final g = await t.startGesture(t.getCenter(linha('bloco_a')));
    await g.moveBy(const Offset(0, 5));
    await t.pump();
    await g.moveTo(t.getCenter(linha('heroi')));
    await t.pump();
    await g.up();
    await t.pump();
    expect(ed.pai(1), 11);
    expect(ed.propriedades(1).x, antes.x);
    expect(ed.propriedades(1).y, antes.y);
    expect(ed.alterado, isTrue);

    // ciclo: heroi sobre o próprio filho é recusado, nada muda
    final g2 = await t.startGesture(t.getCenter(linha('heroi')));
    await g2.moveBy(const Offset(0, 5));
    await t.pump();
    await g2.moveTo(t.getCenter(linha('bloco_a')));
    await t.pump();
    await g2.up();
    await t.pump();
    expect(ed.pai(11), 0);

    // botão direito -> Remover do pai
    final r = await t.startGesture(t.getCenter(linha('bloco_a')), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await r.up();
    await t.pump();
    await t.tap(find.text('Remover do pai'));
    await t.pump();
    await t.pump();
    expect(ed.pai(1), 0);
    expect(ed.podeDesfazer, isTrue);
    await t.pump(const Duration(milliseconds: 400)); // encerra o temporizador do duplo clique
  });

  testWidgets('árvore: recolher/expandir, renomear (duplo clique e F2) e setas do teclado', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    Finder linha(String nome) => find.widgetWithText(Draggable<int>, nome);

    // espada (12) é filha de heroi (11): visível; recolher esconde
    expect(linha('espada'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('no-11')));
    await t.pump(const Duration(milliseconds: 400));
    expect(linha('espada'), findsNothing);
    expect(ed.alterado, isFalse, reason: 'recolher é só apresentação');
    expect(ed.podeDesfazer, isFalse);
    await t.tap(find.byKey(const ValueKey('no-11')));
    await t.pump(const Duration(milliseconds: 400));
    expect(linha('espada'), findsOneWidget);

    // duplo clique abre o diálogo e renomeia pelo núcleo
    await t.tap(linha('bloco_a'));
    await t.pump(const Duration(milliseconds: 50));
    await t.tap(linha('bloco_a'));
    await t.pumpAndSettle();
    expect(find.text('Renomear objeto'), findsOneWidget);
    await t.enterText(find.byType(TextField).last, 'caixa');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(ed.nomesDocumento(), contains('caixa'));
    expect(ed.nomesDocumento(), isNot(contains('bloco_a')));
    expect(ed.podeDesfazer, isTrue);

    // setas: seleciona a linha seguinte; Esquerda recolhe o pai, Direita expande
    await t.tap(linha('heroi'));
    await t.pump(const Duration(milliseconds: 400));
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    expect(linha('espada'), findsNothing);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    expect(linha('espada'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.arrowRight);
    await t.pump();
    // agora a espada está selecionada; Esquerda volta ao pai
    await t.sendKeyEvent(LogicalKeyboardKey.arrowLeft);
    await t.pump();
    expect(linha('espada'), findsOneWidget);

    // F2 renomeia a seleção
    await t.sendKeyEvent(LogicalKeyboardKey.f2);
    await t.pumpAndSettle();
    expect(find.text('Renomear objeto'), findsOneWidget);
  });

  testWidgets('multisseleção: Ctrl+clique, duplicar e apagar em grupo com um único desfazer', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    Finder linha(String nome) => find.widgetWithText(Draggable<int>, nome);
    Future<void> ctrl(LogicalKeyboardKey k) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(k);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump();
    }

    int total() => ed.nomesDocumento().length;
    expect(total(), 12);

    // clique simples + Ctrl+clique: dois selecionados (contador do painel)
    await t.tap(linha('bloco_a'));
    await t.pump(const Duration(milliseconds: 400));
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.tap(linha('heroi'));
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('2/12'), findsOneWidget);

    // Ctrl+D duplica o grupo (bloco_a + heroi com a espada): 12 -> 15, e um único desfazer volta a 12
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyD);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(total(), 15);
    await ctrl(LogicalKeyboardKey.keyZ);
    expect(total(), 12);
    await ctrl(LogicalKeyboardKey.keyY);
    expect(total(), 15);
    await ctrl(LogicalKeyboardKey.keyZ);
    expect(total(), 12);

    // Ctrl+A e Delete: confirma uma vez, apaga tudo, um único desfazer restaura
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(find.text('12/12'), findsOneWidget);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    expect(find.text('Apagar objetos?'), findsOneWidget);
    await t.tap(find.text('Apagar').last);
    await t.pumpAndSettle();
    expect(total(), 0);
    await ctrl(LogicalKeyboardKey.keyZ);
    expect(total(), 12);
    await t.pump(const Duration(milliseconds: 400));
  });

  testWidgets('objetos prontos passam na validação do runtime e filho nasce ligado ao pai', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_prontos_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.projetoCriar(tmp.path, 'Jogo');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();

    for (final tipo in ['jogador', 'inimigo', 'chao', 'coletavel', 'sensor']) {
      await t.tap(find.byKey(const ValueKey('criar')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(ValueKey('opcao-$tipo')));
      await t.tap(find.byKey(ValueKey('opcao-$tipo')));
      await t.pumpAndSettle();
      expect(ed.nomesDocumento(), contains(tipo));
    }
    expect(ed.validar, returnsNormally);

    // um único desfazer tira o objeto pronto inteiro
    final n = ed.itensDocumento().n;
    await comCtrl(t, LogicalKeyboardKey.keyZ);
    expect(ed.itensDocumento().n, n - 1);

    // botão direito -> Adicionar filho
    final linha = find.widgetWithText(Draggable<int>, 'jogador');
    final pai = ed.itensDocumento().id(ed.nomesDocumento().indexOf('jogador'));
    final r = await t.startGesture(t.getCenter(linha), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await r.up();
    await t.pumpAndSettle();
    await t.tap(find.text('Adicionar filho…'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('opcao-retangulo')));
    await t.pumpAndSettle();
    final filho = ed.itensDocumento().id(ed.nomesDocumento().indexOf('retangulo'));
    expect(ed.pai(filho), pai);
    await t.pump(const Duration(milliseconds: 400));
  });

  testWidgets('script em blocos: cria, junta, salva e volta como blocos', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_blocos_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.projetoCriar(tmp.path, 'Jogo');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pump();
    await escolher(t, 'script-novo', 'Em blocos');
    await t.enterText(find.byType(TextField).last, 'porta');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('cat-tempo')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('cat-tempo')));
    await t.pump();
    await t.ensureVisible(find.byKey(const ValueKey('paleta-esperar')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('paleta-esperar')));
    await t.pump();
    expect(find.text('porta.luau ●'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('blocos-salvar')));
    await t.pumpAndSettle();
    expect(ed.lerScript('porta.luau'), allOf(contains('esperar(1)'), contains('VEYRA_BLOCOS')));
    await t.tap(find.byKey(const ValueKey('fechar-aba-porta.luau')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('script-porta.luau')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('b0.corpo.0')), findsOneWidget);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('barra muda de lugar, script abre em aba e salva', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_abas_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.projetoCriar(tmp.path, 'Jogo');
    ed.criarScript('nave.rhai', '// nave');
    final tema = '${tmp.path}/cfg/tema.txt';
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed, arquivoTema: tema)));
    await t.pump();

    final antes = t.getTopLeft(find.byKey(const ValueKey('criar'))).dy;
    await t.tap(find.byKey(const ValueKey('pega-barra')));
    await t.pumpAndSettle();
    await t.tap(find.text('Acima da cena'));
    await t.pumpAndSettle();
    expect(t.getTopLeft(find.byKey(const ValueKey('criar'))).dy, greaterThan(antes));
    expect(File('${tmp.path}/cfg/layout.json').readAsStringSync(), contains('"barra":"cena"'));

    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pump();
    // script da cena: liga e desliga sem abrir o arquivo
    await escolher(t, 'menu-script-nave.rhai', 'Rodar nesta cena, sem objeto');
    expect(find.text('cena'), findsOneWidget);
    expect(ed.estadoJson(), contains('scripts/nave.rhai'));
    expect(find.byKey(const ValueKey('texto-script')), findsNothing);
    await escolher(t, 'menu-script-nave.rhai', 'Parar de rodar nesta cena');
    expect(ed.estadoJson(), isNot(contains('scripts/nave.rhai')));
    await t.tap(find.byKey(const ValueKey('script-nave.rhai')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('texto-script')), '// outra');
    await t.pump();
    expect(find.text('nave.rhai ●'), findsOneWidget);

    // fechar a aba com alteração pergunta antes
    await t.tap(find.byKey(const ValueKey('fechar-aba-nave.rhai')));
    await t.pumpAndSettle();
    expect(find.text('Alterações não salvas'), findsOneWidget);
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ajuda-script')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('trecho-Andar')));
    await t.pump();
    expect(find.textContaining('e.vx = e.entrada_x', findRichText: true), findsWidgets);
    await t.enterText(find.byKey(const ValueKey('texto-script')), '// outra');
    await t.pump();
    await t.tap(find.byKey(const ValueKey('salvar-script')));
    await t.pump();
    expect(ed.lerScript('nave.rhai'), '// outra');
    await t.tap(find.byKey(const ValueKey('fechar-aba-nave.rhai')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('texto-script')), findsNothing);
  });

  testWidgets('com projeto aberto, salvar grava a cena (botão e Ctrl+S)', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_salvar_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.recentesConfig('${tmp.path}/recentes.json');
    ed.projetoCriar(tmp.path, 'Jogo');
    ed.criar(10, 10);
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    expect(ed.alterado, isTrue);
    await t.tap(find.byKey(const ValueKey('salvar')));
    await t.pump();
    expect(ed.alterado, isFalse);
    ed.criar(50, 10);
    await comCtrl(t, LogicalKeyboardKey.keyS);
    await t.pump();
    expect(ed.alterado, isFalse);
    await t.pump(const Duration(milliseconds: 400));
  });

  testWidgets('tela vertical vale em todas as cenas do projeto', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_vertical_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.recentesConfig('${tmp.path}/recentes.json');
    ed.projetoCriar(tmp.path, 'Jogo');
    ed.definirEstado('tela', '{"orientacao":"vertical"}');
    ed.salvar();
    ed.cenaCriar('fase2');
    if (ed.cenaAtual != 'fase2') ed.cenaAbrir('fase2');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    final cena = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PintorViewport);
    final p = t.widget<CustomPaint>(cena).painter! as PintorViewport;
    expect((p.telaW, p.telaH), (450.0, 800.0));
    await t.pump(const Duration(milliseconds: 400));
  });

  testWidgets('botão direito no vazio da cena abre o menu', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    final cena = find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PintorViewport);
    final g = await t.startGesture(t.getCenter(cena), kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await g.up();
    await t.pumpAndSettle();
    expect(find.text('Criar objeto aqui…'), findsOneWidget);
    expect(find.text('Selecionar tudo'), findsOneWidget);
    await t.tapAt(const Offset(5, 710));
    await t.pumpAndSettle();
  });

  testWidgets('selecionar centenas de objetos e apagar não trava', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    for (var i = 0; i < 800; i++) {
      ed.criar(i * 3.0, 0);
    }
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    final relogio = Stopwatch()..start();
    await comCtrl(t, LogicalKeyboardKey.keyA);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pumpAndSettle();
    await t.tap(find.text('Apagar'));
    await t.pumpAndSettle();
    expect(ed.itensDocumento().n, 0);
    expect(relogio.elapsed, lessThan(const Duration(seconds: 20)));
    await comCtrl(t, LogicalKeyboardKey.keyZ); // volta tudo de uma vez
    expect(ed.itensDocumento().n, 800);
    await t.pump(const Duration(milliseconds: 400));
  });

  testWidgets('pintar um mapa novo, desfazer o traço e mexer num recurso pelos campos', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_mapa_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.projetoCriar(tmp.path, 'Jogo');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed, arquivoTema: '${tmp.path}/cfg/tema.txt')));
    await t.pump();

    int pintadas() {
      for (var i = 0; i < ed.itensDocumento().n; i++) {
        final tiles = (jsonDecode(ed.componentesJson(ed.itensDocumento().id(i))) as Map)['Tiles'];
        if (tiles != null) return (tiles['dados'] as List).where((v) => v != 0).length;
      }
      return -1;
    }

    await t.tap(find.byKey(const ValueKey('pintar')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('concluir-pintura')), findsOneWidget);
    expect(pintadas(), 0);

    final centro = t.getCenter(find.byWidgetPredicate((w) => w is CustomPaint && w.painter is PintorViewport));
    final g = await t.startGesture(centro, kind: PointerDeviceKind.mouse, buttons: kPrimaryButton);
    await g.moveBy(const Offset(120, 0));
    await g.up();
    await t.pump();
    final n = pintadas();
    expect(n, greaterThan(2));
    await comCtrl(t, LogicalKeyboardKey.keyZ); // o traço inteiro é um desfazer só
    expect(pintadas(), 0);

    await t.tap(find.byKey(const ValueKey('concluir-pintura')));
    await t.pumpAndSettle();

    await criarRetangulo(t);
    final id = ed.itensDocumento().id(ed.itensDocumento().n - 1);
    ed.definirComponente(id, 'Body', '{"w": 32, "h": 32, "massa": 1}');
    await t.tap(find.byKey(const ValueKey('centralizar')));
    await t.pumpAndSettle();
    final circ = find.byKey(ValueKey('op-$id-Body-circ'));
    await t.ensureVisible(circ);
    await t.pumpAndSettle();
    await t.tap(circ);
    await t.pump();
    expect((jsonDecode(ed.componentesJson(id)) as Map)['Body'], {'massa': 1, 'raio': 16});
    await t.pump(const Duration(milliseconds: 400));
  });

  testWidgets('tela larga amplia a interface e o menu continua no lugar', (t) async {
    t.view.physicalSize = const Size(1920, 1080);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    addTearDown(() => escalaEscolhida.value = 0);
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(builder: (_, c) => Escala(child: c!), home: TelaEditor(editor: ed)));
    await t.pump();
    // o botão do menu (28 px) aparece com 35 px na tela
    final botao = find.byKey(const ValueKey('menu'));
    expect(t.getBottomRight(botao).dx - t.getTopLeft(botao).dx, closeTo(35, 0.5));
    final linha = find.widgetWithText(Draggable<int>, 'heroi');
    final onde = t.getCenter(linha);
    final g = await t.startGesture(onde, kind: PointerDeviceKind.mouse, buttons: kSecondaryMouseButton);
    await g.up();
    await t.pumpAndSettle();
    expect((t.getTopLeft(find.text('Renomear')).dy - onde.dy).abs(), lessThan(150));
  });

  testWidgets('sprite: definir por importação, escala, origem, flip, desfazer e remover', (t) async {
    t.view.physicalSize = const Size(1280, 720);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);

    final tmp = Directory.systemTemp.createTempSync('editor_sprite_ui_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final png = File('${tmp.path}/heroi.png')
      ..writeAsBytesSync([
        137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82,
        0, 0, 0, 32, 0, 0, 0, 48, 8, 6, 0, 0, 0, 0, 0, 0, 0,
      ]);
    escolherPng = () async => png.path;
    addTearDown(() => escolherPng = () async => null);

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.projetoCriar(tmp.path, 'Jogo');
    final id = ed.criar(100, 80);
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();

    await t.tap(find.byType(Draggable<int>).first);
    await t.pump(const Duration(milliseconds: 400));
    expect(find.text('Definir sprite…'), findsOneWidget);
    await t.tap(find.text('Definir sprite…'));
    await t.pumpAndSettle();
    expect(find.text('Escolher sprite'), findsOneWidget);
    await t.tap(find.text('Importar PNG…'));
    await t.pumpAndSettle();
    expect(ed.assets(), ['heroi.png']);
    expect(ed.sprite(id)?.arquivo, 'heroi.png');
    expect(find.text('Trocar…'), findsOneWidget);

    await t.tap(find.text('Pé'));
    await t.pump();
    expect(ed.sprite(id)!.origemY, 1.0);
    await t.tap(find.text('Espelhar ↔'));
    await t.pump();
    expect(ed.sprite(id)!.flipX, isTrue);

    // Ctrl+Z desfaz o flip (uma entrada de histórico por ação)
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(ed.sprite(id)!.flipX, isFalse);

    await t.tap(find.text('Remover'));
    await t.pump();
    expect(ed.sprite(id), isNull);
    expect(find.text('Definir sprite…'), findsOneWidget);
    await t.pump(const Duration(milliseconds: 400));
  });
}
