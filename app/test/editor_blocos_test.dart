import 'dart:ui' show PointerDeviceKind;

import 'package:flutter/gestures.dart' show kSecondaryButton;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/blocos.dart';
import 'package:motor_editor_app/codigo.dart';
import 'package:motor_editor_app/editor_blocos.dart';
import 'package:motor_editor_app/tema.dart';
import 'package:motor_editor_app/tema_blocos.dart';

void main() {
  late ScriptAberto script;
  late List<String> criadas;
  var virouLua = false;

  Future<void> abrir(WidgetTester t, List<Bloco> blocos, {Size tela = const Size(1280, 760)}) async {
    t.view.physicalSize = tela;
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    script = ScriptAberto('a.luau', gravarBlocos(blocos));
    criadas = [];
    virouLua = false;
    await t.pumpWidget(MaterialApp(
      theme: temaEditor(),
      home: Scaffold(
        body: EditorBlocos(
          script: script,
          aoMudar: () {},
          aoSalvar: () {},
          aoVirarLua: () => virouLua = true,
          nomes: (f) => const {'variavel': ['pontos'], 'objeto': ['moeda'], 'botao': ['atacar']}[f] ?? const [],
          aoCriarVariavel: criadas.add,
          aoCriarLista: (n) => criadas.add('lista $n'),
        ),
      ),
    ));
    await t.pump();
  }

  Finder k(String s) => find.byKey(ValueKey(s));
  Future<void> tocar(WidgetTester t, String chave) async {
    await t.ensureVisible(k(chave));
    await t.tap(k(chave));
    await t.pumpAndSettle();
  }

  List<dynamic> corpo([int i = 0]) => script.blocos![i]['corpo'] as List;
  List<String> tipos(List<dynamic> l) => [for (final b in l) '${b['t']}'];
  String lua() => script.controle.text;

  Future<void> arrastar(WidgetTester t, String de, Finder ate, {double dy = 0}) async {
    final g = await t.startGesture(t.getTopLeft(k(de)) + const Offset(5, 6), kind: PointerDeviceKind.mouse);
    await t.pump();
    await g.moveBy(const Offset(12, 0));
    await t.pump();
    final r = t.getRect(ate);
    final alvo = Offset(r.left + 20, r.center.dy + dy);
    await g.moveTo(alvo - const Offset(2, 0));
    await t.pump();
    await g.moveTo(alvo);
    await t.pump();
    await g.up();
    await t.pumpAndSettle();
  }

  testWidgets('clicar na paleta junta blocos e o Lua acompanha', (t) async {
    await abrir(t, [novoBloco('comecar')]);
    await tocar(t, 'cat-tempo');
    await tocar(t, 'paleta-esperar');
    await tocar(t, 'cat-mover');
    await tocar(t, 'paleta-parado');
    expect(tipos(corpo()), ['esperar', 'parado']);
    expect(lua(), contains('esperar(1)'));
    expect(script.alterado, isTrue);
    await tocar(t, 'blocos-desfazer');
    expect(tipos(corpo()), ['esperar']);
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyY);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(tipos(corpo()), ['esperar', 'parado']);
  });

  testWidgets('arrastar: da paleta para o lugar, reordenar, entrar no "se" e apagar na paleta', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('parado'), novoBloco('se'), novoBloco('fim')]},
    ]);
    await tocar(t, 'cat-tempo');
    // metade de cima do primeiro: entra antes dele
    await arrastar(t, 'paleta-esperar', k('b0.corpo.0'), dy: -8);
    expect(tipos(corpo()), ['esperar', 'parado', 'se', 'fim']);
    // metade de baixo do último: vai para o fim
    await arrastar(t, 'b0.corpo.0', k('b0.corpo.3'), dy: 8);
    expect(tipos(corpo()), ['parado', 'se', 'fim', 'esperar']);
    // para dentro do "se" vazio
    await arrastar(t, 'b0.corpo.0', k('vazio-b0.corpo.1.corpo'));
    expect(tipos(corpo()), ['se', 'fim', 'esperar']);
    expect(tipos(corpo()[0]['corpo'] as List), ['parado']);
    // o "se" não entra nele mesmo
    await arrastar(t, 'b0.corpo.0', k('b0.corpo.0.corpo.0'));
    expect(tipos(corpo()), ['se', 'fim', 'esperar']);
    // soltar na paleta apaga
    await arrastar(t, 'b0.corpo.1', k('busca-bloco'), dy: 200);
    expect(tipos(corpo()), ['se', 'esperar']);
  });

  testWidgets('número, conta dentro de conta e tirar a conta', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('esperar')]},
    ]);
    await tocar(t, 'b0.corpo.0.s');
    await t.enterText(k('campo-bloco'), '2,5');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(lua(), contains('esperar(2.5)'));
    await tocar(t, 'b0.corpo.0.s');
    await t.ensureVisible(k('item-conta-+'));
    await tocar(t, 'item-conta-+');
    expect(lua(), contains('esperar(2.5 + 1)'));
    await tocar(t, 'b0.corpo.0.s.b');
    await tocar(t, 'item-conta-*');
    expect(lua(), contains('esperar(2.5 + (1 * 1))'));
    // trocar o sinal de dentro
    await tocar(t, 'b0.corpo.0.s.b.op');
    await tocar(t, 'item-op--');
    expect(lua(), contains('esperar(2.5 + (1 - 1))'));
    // cada nível tem o seu tom
    Color? cor(String c) => ((t.widget<Container>(find.descendant(of: k(c), matching: find.byType(Container)).first)).decoration as BoxDecoration).color;
    expect(cor('b0.corpo.0.s'), isNot(cor('b0.corpo.0.s.b')));
    expect(cor('b0.corpo.0.s'), cor('b0.corpo.0.s.b.a'));
  });

  testWidgets('variável nova, senão e aviso do que falta', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('var_somar'), novoBloco('chance')]},
    ]);
    expect(k('blocos-problemas'), findsOneWidget);
    await tocar(t, 'b0.corpo.0.n');
    await tocar(t, 'item-nova-variavel');
    await t.enterText(k('nome-variavel'), 'madeira');
    await tocar(t, 'onde-jogo');
    await tocar(t, 'criar-variavel');
    expect(criadas, ['madeira']);
    expect(lua(), contains('jogo.madeira = jogo.madeira + 1'));
    expect(k('blocos-problemas'), findsNothing);
    await tocar(t, 'por-senao-b0.corpo.1');
    expect(lua(), contains('else'));
    await tocar(t, 'tirar-senao-b0.corpo.1');
    expect(lua(), isNot(contains('else')));
  });

  testWidgets('teclado: duplicar e apagar o escolhido', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('parado')]},
    ]);
    await t.tapAt(t.getTopLeft(k('b0.corpo.0')) + const Offset(4, 5));
    await t.pumpAndSettle();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyD);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pump();
    expect(corpo().length, 2);
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pump();
    expect(corpo().length, 1);
  });

  testWidgets('ver e exportar para Lua', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('esperar')]},
    ]);
    await tocar(t, 'blocos-menu');
    await t.tap(find.text('Ver em Lua'));
    await t.pumpAndSettle();
    expect(find.textContaining('esperar(1)', findRichText: true), findsWidgets);
    await t.tapAt(const Offset(5, 5));
    await t.pumpAndSettle();
    await tocar(t, 'blocos-menu');
    await t.tap(find.text('Exportar para Lua…'));
    await t.pumpAndSettle();
    await t.tap(find.text('Exportar'));
    await t.pumpAndSettle();
    expect(virouLua, isTrue);
    expect(script.blocos, isNull);
    expect(ehDeBlocos(lua()), isFalse);
  });

  testWidgets('escrever uma lista nova cria a lista no jogo', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('lista_por')]}
    ]);
    await tocar(t, 'b0.corpo.0.n');
    await t.enterText(find.byType(EditableText).last, 'Minha Mochila');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(corpo().first['n'], 'minha_mochila');
    expect(criadas, ['lista minha_mochila']);
    expect(lua(), contains('e:dados_empurrar("minha_mochila", "chave")'));
  });

  testWidgets('pílula: arrastar encaixa, recusa o que não serve e sair do bloco tira', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('esperar'), novoBloco('se')]},
    ]);
    await tocar(t, 'tipo-numero');
    await arrastar(t, 'pilula-sorteio', k('b0.corpo.0.s'));
    expect(lua(), contains('esperar(math.random(1, 10))'));
    // dentro da outra pílula
    await arrastar(t, 'pilula-contar', k('b0.corpo.0.s.b'));
    expect(lua(), contains('esperar(math.random(1, e:contar("")))'));
    // sim ou não não vira segundos
    await tocar(t, 'tipo-logico');
    await arrastar(t, 'pilula-verdadeiro', k('b0.corpo.0.s.a'));
    expect(lua(), contains('esperar(math.random(1, e:contar("")))'));
    // de um encaixe para o outro
    await arrastar(t, 'b0.corpo.0.s.b', k('b0.corpo.1.c.b'));
    expect(lua(), contains('esperar(math.random(1, 0))'));
    expect(lua(), contains('> e:contar("") then'));
    // solta fora: volta ao vazio
    await arrastar(t, 'b0.corpo.0.s', k('blocos-menu'));
    expect(lua(), contains('esperar(0)'));
    await tocar(t, 'blocos-desfazer');
    expect(lua(), contains('esperar(math.random(1, 0))'));
  });

  testWidgets('pílula com um toque: escolher e tocar no encaixe', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('destruir')]},
    ]);
    await tocar(t, 'tipo-objeto');
    await tocar(t, 'pilula-perto');
    await tocar(t, 'b0.corpo.0.o');
    expect(lua(), contains('e:perto("")'));
    await tocar(t, 'b0.corpo.0.o.d');
    expect(lua(), contains('e:perto("", 200)'));
    await tocar(t, 'b0.corpo.0.o.f');
    await tocar(t, 'item-quem-obj-moeda');
    expect(lua(), contains('e:perto("moeda", 200)'));
  });

  testWidgets('o "+" põe e tira parâmetros', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('particulas')]},
    ]);
    await tocar(t, 'b0.corpo.0.mais');
    await tocar(t, 'item-mais-q');
    expect(lua(), contains('{quantidade = 30}'));
    await tocar(t, 'b0.corpo.0.tirar-q');
    expect(lua(), isNot(contains('quantidade')));
  });

  testWidgets('escrever um nome novo cria a variável ali mesmo; ela aparece na paleta e troca de nome', (t) async {
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('var_somar'), novoBloco('esperar')]},
    ]);
    await tocar(t, 'b0.corpo.0.n');
    await t.enterText(k('campo-bloco'), 'cliques');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(lua(), contains('e.vars.cliques'));
    expect(criadas, isEmpty, reason: 'é só deste script');
    // num encaixe, o nome escrito também oferece criar
    await tocar(t, 'b0.corpo.1.s');
    await t.enterText(k('campo-bloco'), 'pausa');
    await t.pumpAndSettle();
    await tocar(t, 'item-criar-local');
    expect(lua(), contains('local pausa = 0'));
    await tocar(t, 'cat-variaveis');
    expect(k('pilula-var-jogo-pontos'), findsOneWidget);
    await t.tap(k('pilula-var-objeto-cliques'), buttons: kSecondaryButton);
    await t.pumpAndSettle();
    await tocar(t, 'item-var-renomear');
    await t.enterText(k('campo-bloco'), 'toques');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(lua(), allOf(contains('e.vars.toques'), isNot(contains('cliques'))));
    // criada na paleta, antes de qualquer bloco usar
    await tocar(t, 'paleta-nova-variavel');
    await t.enterText(k('nome-variavel'), 'vidas');
    await tocar(t, 'criar-variavel');
    expect(k('pilula-var-objeto-vidas'), findsOneWidget);
  });

  testWidgets('tirar o que está no encaixe: × do bloco escolhido e item da janelinha; botão direito no bloco', (t) async {
    await abrir(t, [
      {
        ...novoBloco('comecar'),
        'corpo': <dynamic>[
          {...novoBloco('esperar'), 's': {'v': 'sorteio', 'a': 1, 'b': 9}},
          {...novoBloco('destruir'), 'o': {'o': 'nome', 'n': 'moeda'}},
        ]
      },
    ]);
    expect(k('b0.corpo.0.s.tirar'), findsNothing);
    await t.tapAt(t.getTopLeft(k('b0.corpo.0')) + const Offset(4, 5));
    await t.pumpAndSettle();
    await tocar(t, 'b0.corpo.0.s.tirar');
    expect(lua(), contains('esperar(0)'));
    await tocar(t, 'b0.corpo.1.o');
    await tocar(t, 'item-tirar');
    expect(corpo()[1]['o'], {'o': 'eu'});
    await t.tapAt(t.getTopLeft(k('b0.corpo.0')) + const Offset(4, 5), buttons: kSecondaryButton);
    await t.pumpAndSettle();
    await tocar(t, 'item-bloco-apagar');
    expect(tipos(corpo()), ['destruir']);
    // a mesa inteira para os blocos
    await tocar(t, 'blocos-paleta');
    expect(k('busca-bloco'), findsNothing);
    await tocar(t, 'blocos-paleta');
    expect(k('busca-bloco'), findsOneWidget);
  });

  testWidgets('copiar e colar com o mouse em cima: bloco, pílula e recusa', (t) async {
    await abrir(t, [
      {
        ...novoBloco('comecar'),
        'corpo': <dynamic>[
          {...novoBloco('esperar'), 's': {'v': 'sorteio', 'a': 1, 'b': 9}},
          novoBloco('tremer'),
          novoBloco('se'),
        ]
      },
    ]);
    final mouse = await t.createGesture(kind: PointerDeviceKind.mouse);
    await mouse.addPointer(location: Offset.zero);
    addTearDown(mouse.removePointer);
    Future<void> em(String c, {bool canto = false}) async {
      await mouse.moveTo(canto ? t.getTopLeft(k(c)) + const Offset(4, 5) : t.getTopLeft(k(c)) + const Offset(6, 8));
      await t.pump();
    }

    Future<void> ctrl(LogicalKeyboardKey tecla) async {
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(tecla);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pump();
    }

    await em('b0.corpo.0.s');
    await ctrl(LogicalKeyboardKey.keyC);
    await em('b0.corpo.1.f');
    await ctrl(LogicalKeyboardKey.keyV);
    expect(corpo()[1]['f'], {'v': 'sorteio', 'a': 1, 'b': 9});
    expect(identical(corpo()[1]['f'], corpo()[0]['s']), isFalse);
    // um número não entra num "sim ou não"
    final antes = lua();
    await em('b0.corpo.2.c');
    await ctrl(LogicalKeyboardKey.keyV);
    expect(lua(), antes);
    await t.pump(const Duration(seconds: 1));
    // Delete na pílula esvazia só ela
    await em('b0.corpo.1.f');
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pump();
    expect(corpo()[1]['f'], 0);
    expect(corpo().length, 3);
    // bloco: copiar um e colar embaixo de outro, sem clicar
    await em('b0.corpo.0', canto: true);
    await ctrl(LogicalKeyboardKey.keyC);
    await em('b0.corpo.1', canto: true);
    await ctrl(LogicalKeyboardKey.keyV);
    expect(tipos(corpo()), ['esperar', 'tremer', 'esperar', 'se']);
    await em('b0.corpo.0', canto: true);
    await ctrl(LogicalKeyboardKey.keyX);
    expect(tipos(corpo()), ['tremer', 'esperar', 'se']);
    // vale para outro script
    await abrir(t, [novoBloco('comecar')]);
    await em('b0', canto: true);
    await ctrl(LogicalKeyboardKey.keyV);
    expect(tipos(corpo()), ['esperar']);
  });

  testWidgets('símbolos: comparação com sinal, e palavras para quem prefere', (t) async {
    addTearDown(() => temaBlocos.value = const TemaBlocos());
    await abrir(t, [
      {...novoBloco('comecar'), 'corpo': <dynamic>[novoBloco('se')]},
    ]);
    expect(find.descendant(of: k('b0.corpo.0.c.op'), matching: find.text('>')), findsOneWidget);
    await tocar(t, 'b0.corpo.0.c.op');
    expect(find.text('≥   maior ou igual a'), findsOneWidget);
    await tocar(t, 'item-op->=');
    expect(find.descendant(of: k('b0.corpo.0.c.op'), matching: find.text('≥')), findsOneWidget);
    trocarTemaBlocos(const TemaBlocos(simbolos: false));
    await t.pumpAndSettle();
    expect(find.descendant(of: k('b0.corpo.0.c.op'), matching: find.text('maior ou igual a')), findsOneWidget);
    expect(TemaBlocos.doJson(temaBlocos.value.json).simbolos, isFalse);
  });

  testWidgets('script pronto entra inteiro e cores próprias valem e voltam', (t) async {
    addTearDown(() => temaBlocos.value = const TemaBlocos());
    await abrir(t, []);
    await tocar(t, 'cat-prontos');
    await tocar(t, 'pronto-moeda');
    expect(lua(), contains('jogo.moedas = jogo.moedas + 1'));
    for (final e in EstiloBlocos.values) {
      trocarTemaBlocos(TemaBlocos(estilo: e, categoria: const {'quando': 0xFF000000}, pilula: const {'numero': 0xFF102030}));
      await t.pumpAndSettle();
      expect(t.takeException(), isNull, reason: e.name);
    }
    final volta = TemaBlocos.doJson(temaBlocos.value.json);
    expect((volta.estilo, volta.categoria['quando'], volta.pilula['numero']), (EstiloBlocos.claro, 0xFF000000, 0xFF102030));
    expect(TemaBlocos.doJson('estragado').estilo, EstiloBlocos.discreto);
    await tocar(t, 'blocos-menu');
    await t.tap(find.text('Aparência dos blocos…'));
    await t.pumpAndSettle();
    await tocar(t, 'estilo-colorido');
    expect(temaBlocos.value.estilo, EstiloBlocos.colorido);
    await tocar(t, 'blocos-padrao');
    expect(temaBlocos.value.categoria, isEmpty);
  });

  testWidgets('todas as categorias cabem numa janela pequena', (t) async {
    await abrir(t, [novoBloco('comecar')], tela: const Size(720, 520));
    for (final c in categorias.keys) {
      await tocar(t, 'cat-$c');
      expect(t.takeException(), isNull, reason: c);
    }
    for (final e in definicoes.entries.where((e) => !e.value.evento)) {
      script.blocos!.first['corpo'] = <dynamic>[...corpo(), novoBloco(e.key)];
    }
    await tocar(t, 'cat-tempo');
    expect(t.takeException(), isNull);
  });
}
