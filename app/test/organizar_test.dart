// Pastas da lista, modelos, copiar e colar, menus, armas e textos no mapa, contra a biblioteca Rust real.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/gestures.dart' show PointerDeviceKind, kSecondaryButton;
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/conversas.dart';
import 'package:motor_editor_app/forms_jogo.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/modelos_projeto.dart';
import 'package:motor_editor_app/tela_inicial.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];
  late EditorNativo ed;
  late Directory tmp;

  Future<void> abrir(WidgetTester t, String modelo) async {
    t.view.physicalSize = const Size(1366, 768);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    tmp = Directory.systemTemp.createTempSync('editor_org_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    await t.runAsync(() async {
      ed = EditorNativo.abrirBiblioteca(caminho: lib);
      await criarDeModelo(ed, tmp.path, 'Jogo', modelosDeProjeto.firstWhere((m) => m.id == modelo));
    });
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
  }

  Map<String, dynamic> estado() => jsonDecode(ed.estadoJson()) as Map<String, dynamic>;
  Future<void> tocar(WidgetTester t, String chave) async {
    await t.ensureVisible(find.byKey(ValueKey(chave)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(ValueKey(chave)));
    await t.pumpAndSettle();
  }

  Future<void> menuDe(WidgetTester t, String nome, String item) async {
    await t.tap(find.text(nome).first, buttons: kSecondaryButton);
    await t.pumpAndSettle();
    await t.tap(find.text(item));
    await t.pumpAndSettle();
  }

  testWidgets('todos os começos prontos são aceitos pelo contrato', (t) async {
    tmp = Directory.systemTemp.createTempSync('editor_mod_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    await t.runAsync(() async {
      for (final m in modelosDeProjeto) {
        final e = EditorNativo.abrirBiblioteca(caminho: lib);
        await criarDeModelo(e, tmp.path, m.id, m, vertical: m.emPe, renderer: 'opengl');
        e.validar();
        expect((jsonDecode(e.estadoJson()) as Map)['tela']['renderer'], 'opengl');
        e.liberar();
      }
    });
  });

  testWidgets('pasta: criar pelo menu, abrir, esconder e desfazer', (t) async {
    await abrir(t, 'cima');
    await menuDe(t, 'jogador', 'Pôr numa pasta…');
    await t.tap(find.text('Nova pasta…'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'Gente');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(estado()['editor']['pastas'], {'Gente': [1]});
    expect(find.widgetWithText(Draggable<int>, 'jogador'), findsNothing, reason: 'a pasta nasce fechada');
    await tocar(t, 'pasta-Gente');
    expect(find.widgetWithText(Draggable<int>, 'jogador'), findsWidgets);
    await t.tap(find.byKey(const ValueKey('pasta-Gente')), buttons: kSecondaryButton);
    await t.pumpAndSettle();
    await t.tap(find.text('Desfazer a pasta'));
    await t.pumpAndSettle();
    expect(estado().containsKey('editor'), isFalse);
    expect(find.widgetWithText(Draggable<int>, 'jogador'), findsWidgets);
  });

  testWidgets('arquivos: procurar, renomear acertando quem usa e apagar', (t) async {
    await abrir(t, 'cima');
    ed.criarScript('nave.luau', 'e:trocar_sprite("sprites/pinheiro.png")');
    await tocar(t, 'aba-arquivos');
    await tocar(t, 'script-nave.luau');
    await t.enterText(find.byKey(const ValueKey('busca-arquivo')), 'pinh');
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('script-nave.luau')), findsNothing);
    Future<void> menu(String chave, String item) async {
      await t.tap(find.byKey(ValueKey(chave)), buttons: kSecondaryButton);
      await t.pumpAndSettle();
      await t.tap(find.text(item));
      await t.pumpAndSettle();
    }

    await menu('imagem-sprites/pinheiro.png', 'Renomear…');
    await t.enterText(find.byType(TextField).last, 'arvore');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    if (find.text('Salvar e continuar').evaluate().isNotEmpty) {
      await t.tap(find.text('Salvar e continuar'));
      await t.pumpAndSettle();
    }
    expect(ed.arquivos(), allOf(contains('sprites/arvore.png'), isNot(contains('sprites/pinheiro.png'))));
    expect(ed.cenaJson(), isNot(contains('pinheiro.png')));
    expect(ed.lerScript('nave.luau'), contains('sprites/arvore.png'));
    expect(ed.alterado, isFalse, reason: 'o disco e a cena combinam');
    ed.validar();
    // O script aberto fecha junto com o arquivo, que vai para a lixeira.
    await t.enterText(find.byKey(const ValueKey('busca-arquivo')), 'nave');
    await t.pumpAndSettle();
    await menu('script-nave.luau', 'Apagar…');
    await t.tap(find.text('Apagar'));
    await t.pumpAndSettle();
    expect(ed.scripts(), isNot(contains('nave.luau')));
    expect(find.byKey(const ValueKey('fechar-aba-nave.luau')), findsNothing);
    expect(File('${ed.projetoTexto(1)}/.lixeira/1-scripts-nave.luau').existsSync(), isTrue);
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('camadas: criar, pôr objeto, paralaxe, esconder, renomear e apagar', (t) async {
    await abrir(t, 'cima');
    ed.definirEstado('camadas', '');
    await tocar(t, 'aba-camadas');
    expect(find.byKey(const ValueKey('camada-@mundo')), findsOneWidget);
    await tocar(t, 'camada-nova');
    expect(estado()['camadas'], [{'id': 'camada'}]);
    await tocar(t, 'camada-distancia-0.3');
    expect(estado()['camadas'], [{'id': 'camada', 'fator': 0.3}]);

    // um objeto do mundo vai para ela, arrastado
    final id = ed.itensDocumento().id(ed.nomesDocumento().indexOf('jogador'));
    Object? doObjeto() => (jsonDecode(ed.componentesJson(id)) as Map)['Camada'];
    Future<void> arrastar(String de, String ate) async {
      final g = await t.startGesture(t.getCenter(find.byKey(ValueKey(de))), kind: PointerDeviceKind.mouse);
      await t.pump();
      await g.moveBy(const Offset(0, 12));
      await t.pump();
      await g.moveTo(t.getCenter(find.byKey(ValueKey(ate))));
      await t.pump();
      await g.up();
      await t.pumpAndSettle();
    }

    // para cima do mundo = na frente dele
    await arrastar('camada-camada', 'camada-@mundo');
    expect((estado()['camadas'] as List).single['frente'], isTrue);
    await tocar(t, 'camada-abrir-@mundo');
    await arrastar('camada-objeto-$id', 'camada-camada');
    expect(doObjeto(), {'nome': 'camada'});
    expect(find.byKey(const ValueKey('objeto-camada')), findsOneWidget, reason: 'o inspetor também diz');

    await tocar(t, 'camada-olho-camada');
    expect((estado()['camadas'] as List).single['ativa'], isFalse);
    await tocar(t, 'camada-olho-camada');
    await tocar(t, 'camada-cadeado-camada');
    expect(estado()['editor']['camadas_travadas'], ['camada']);

    await t.enterText(find.descendant(of: find.byKey(const ValueKey('camada-nome-camada')), matching: find.byType(TextField)), 'fundo');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect((estado()['camadas'] as List).single['id'], 'fundo');
    expect(doObjeto(), {'nome': 'fundo'});
    expect(estado()['editor']['camadas_travadas'], ['fundo']);
    ed.validar();

    await tocar(t, 'camada-apagar');
    expect(estado().containsKey('camadas'), isFalse);
    expect(doObjeto(), isNull);
    // pelo menu do objeto dá para criar a camada e entrar nela de uma vez
    await tocar(t, 'aba-objetos');
    await menuDe(t, 'jogador', 'Mudar de camada…');
    await t.tap(find.text('Nova camada…'));
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'frente');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(doObjeto(), {'nome': 'frente'});
    await t.pump(const Duration(seconds: 5));
  });

  testWidgets('modelo: guardar, pôr no mapa e atualizar as cópias', (t) async {
    await abrir(t, 'cima');
    await menuDe(t, 'pinheiro', 'Guardar como modelo…');
    await t.enterText(find.byType(TextField).last, 'arvore');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    expect(ed.modelos(), ['arvore']);
    final antes = ed.itensDocumento().n;
    await tocar(t, 'aba-arquivos');
    await tocar(t, 'modelo-arvore');
    await tocar(t, 'modelo-arvore');
    expect(ed.itensDocumento().n, antes + 2);
    expect(ed.modeloCopias('arvore'), 2);
    expect(find.textContaining('Cópia do modelo'), findsOneWidget);
    await tocar(t, 'menu-modelo-arvore');
    await t.tap(find.text('Atualizar as cópias desta cena…'));
    await t.pumpAndSettle();
    await t.tap(find.text('Atualizar'));
    await t.pumpAndSettle();
    expect(ed.itensDocumento().n, antes + 2);
    // O arquivo leva a imagem junto.
    ed.modeloExportar('arvore', '${tmp.path}/a.veyra');
    expect(File('${tmp.path}/a.veyra').readAsStringSync(), contains('sprites/pinheiro.png'));
    expect(ed.modeloImportar('${tmp.path}/a.veyra'), 'arvore_2');
    ed.exportar('${tmp.path}/saida');
    expect((jsonDecode(ed.cenaJson()) as Map)['entidades'], hasLength(antes + 2));
    expect(File('${tmp.path}/saida/cena.json').readAsStringSync(), contains('"modelos"'));
  });

  testWidgets('copiar e colar; objeto de texto nasce pronto', (t) async {
    await abrir(t, 'cima');
    final antes = ed.itensDocumento().n;
    await t.tap(find.text('jogador').first);
    await t.pump();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyC);
    await t.sendKeyEvent(LogicalKeyboardKey.keyV);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    expect(ed.itensDocumento().n, antes + 1);
    await tocar(t, 'criar');
    await tocar(t, 'opcao-texto');
    final q = ed.itensDocumento();
    final id = q.id(q.n - 1);
    expect((jsonDecode(ed.componentesJson(id)) as Map)['Texto']['texto'], 'Olá!');
    ed.validar();
    expect(t.takeException(), isNull);
  });

  testWidgets('menus e armas sem JSON', (t) async {
    await abrir(t, 'cima');
    await tocar(t, 'menu');
    await t.tap(find.text('Menus…'));
    await t.pumpAndSettle();
    await tocar(t, 'menu-principal');
    await tocar(t, 'menu-pausa');
    await tocar(t, 'menu-mais');
    var m = estado()['menus'] as Map;
    expect((m['inicio'], m['pausa']), ('principal', 'pausa'));
    expect((m['telas']['pausa']['botoes'] as List).length, 4);
    await tocar(t, 'menu-apagar');
    m = estado()['menus'] as Map;
    expect(m.containsKey('pausa'), isFalse);
    await tocar(t, 'config-armas');
    for (final a in armasProntas) {
      await tocar(t, 'nova-${a.$1}');
    }
    expect((estado()['armas'] as Map).length, armasProntas.length);
    expect((estado()['acoes'] as Map).containsKey('atacar'), isTrue);
    await tocar(t, 'fechar-config');
    ed.validar();
    expect(t.takeException(), isNull);
  });

  testWidgets('diálogos e missões sem JSON', (t) async {
    await abrir(t, 'cima');
    await tocar(t, 'menu');
    await t.tap(find.text('Diálogos…'));
    await t.pumpAndSettle();
    Future<void> criar(String chave, String nome) async {
      final campo = find.descendant(of: find.byKey(ValueKey(chave)), matching: find.byType(TextField));
      await t.enterText(campo, nome);
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
    }

    await criar('novo-dialogo', 'velho');
    await tocar(t, 'mais-fala');
    await tocar(t, 'fala-0-mais');
    await tocar(t, 'fala-0-mais');
    final d = estado()['dialogos'] as Map;
    final falas = (d['falas'] as Map)['velho'] as List;
    expect(falas.length, 2);
    expect([for (final e in falas[0]['escolhas'] as List) e['texto']], ['Sim', 'Não']);
    expect(d['fonte'], 'motor/padrao.ttf');
    await tocar(t, 'config-missoes');
    await criar('nova-missao', 'Moedas do Velho');
    final m = (estado()['quests'] as Map)['moedas_do_velho'] as Map;
    expect((m['nome'], (m['objetivos'] as List).length), ('Moedas do Velho', 1));
    expect((estado()['vars'] as Map).containsKey('moedas'), isTrue);
    await tocar(t, 'fechar-config');
    ed.validar();
    expect(t.takeException(), isNull);
  });

  test('fala grande vira várias que cabem na caixa', () {
    final p = partirFala(List.filled(60, 'palavra').join(' '));
    expect(p.length, 3);
    expect(p.every((x) => partirFala(x).length == 1), isTrue);
    expect(p.join(' ').split(' ').length, 60);
    expect(partirFala('   '), isEmpty);
    expect(idDeMissao('Moedas do Velho', const []), 'moedas_do_velho');
    expect(idDeMissao('Moedas do Velho', const ['moedas_do_velho']), 'moedas_do_velho_2');
  });

  test('munição 0 é sem fim', () {
    expect(armasParaOJogo({'a': {'municao': 0, 'dano': 1}, 'b': {'municao': 3}}), {'a': {'dano': 1}, 'b': {'municao': 3}});
  });

  test('há quanto tempo', () {
    final agora = DateTime(2026, 12, 25, 12);
    String q(Duration d) => quandoFoi(agora.subtract(d), agora);
    expect(q(Duration.zero), 'agora mesmo');
    expect(q(const Duration(minutes: 5)), 'há 5 minutos');
    expect(q(const Duration(hours: 5)), 'há 5 horas');
    expect(q(const Duration(days: 1, hours: 2)), 'ontem');
    expect(q(const Duration(days: 40)), '15/11/2026');
  });
}
