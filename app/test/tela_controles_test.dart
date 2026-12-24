import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/avancado.dart';
import 'package:motor_editor_app/tela_controles.dart';

void main() {
  test('estado sem tela nem controles fica no padrão e não escreve nada', () {
    final m = TelaControles.deEstado({});
    expect(m.modo, 'caber');
    expect(m.telaJson(), isNull);
    expect(m.controlesJson(), isNull);
    expect(m.problemas(), isEmpty);
  });

  test('lê e escreve tela e controles sem perder campos que o diálogo não edita', () {
    final estado = <String, dynamic>{
      'tela': {
        'modo': 'expandir',
        'resolucoes': [
          [800, 450],
          [1280, 720]
        ],
        'tela_cheia': true,
      },
      'controles': [
        {
          'tipo': 'direcional',
          'x': 0.14,
          'y': 0.74,
          'raio': 0.13,
          'flutuante': true,
          'zona': [0, 0, 0.5, 1],
        },
        {'tipo': 'botao', 'nome': 'pular', 'x': 0.74, 'y': 0.86, 'raio': 0.07, 'opacidade': 0.4, 'cor': [255, 200, 64]},
      ],
    };
    final m = TelaControles.deEstado(estado);
    expect(m.modo, 'expandir');
    expect(m.resolucoes, [(800, 450), (1280, 720)]);
    expect(m.telaCheia, isTrue);
    expect(m.controles, hasLength(2));
    expect(m.controles![0].direcional, isTrue);
    expect(m.controles![0].flutuante, isTrue);
    expect(m.controles![1].nome, 'pular');
    expect(m.problemas(), isEmpty);
    final volta = jsonDecode(jsonEncode({'tela': m.telaJson(), 'controles': m.controlesJson()})) as Map<String, dynamic>;
    expect(volta['tela'], {
      'modo': 'expandir',
      'resolucoes': [
        [800, 450],
        [1280, 720]
      ],
      'tela_cheia': true,
    });
    final c0 = (volta['controles'] as List)[0] as Map<String, dynamic>;
    expect(c0['zona'], [0, 0, 0.5, 1], reason: 'a zona não é editada aqui e precisa voltar igual');
    expect(c0['flutuante'], true);
    expect(c0.containsKey('nome'), isFalse, reason: 'o direcional não tem nome');
    final c1 = (volta['controles'] as List)[1] as Map<String, dynamic>;
    expect(c1['cor'], [255, 200, 64]);
    expect(c1['opacidade'], 0.4);
  });

  test('só escreve a tela se algo saiu do padrão', () {
    expect((TelaControles(modo: 'esticar')).telaJson(), {'modo': 'esticar'});
    expect((TelaControles(telaCheia: true)).telaJson(), {'modo': 'caber', 'tela_cheia': true});
    expect((TelaControles(resolucoes: [(1280, 720)])).telaJson(), {
      'modo': 'caber',
      'resolucoes': [
        [1280, 720]
      ]
    });
  });

  test('as mesmas regras do player: limites, um direcional só, nome do botão', () {
    final m = TelaControles(controles: [ControleToque.novo('direcional'), ControleToque.novo('direcional')]);
    expect(m.problemas().join(' '), contains('um direcional'));
    final n = TelaControles(controles: [ControleToque.novo('botao')..nome = 'tem espaço']);
    expect(n.problemas().join(' '), contains('nome'));
    final r = TelaControles(controles: [ControleToque.novo('botao')..raio = 0.9]);
    expect(r.problemas().join(' '), contains('raio'));
    final x = TelaControles(controles: [ControleToque.novo('botao')..x = 1.5]);
    expect(x.problemas().join(' '), contains('x e y'));
    final muitos = TelaControles(controles: [for (var i = 0; i < 9; i++) ControleToque.novo('botao')]);
    expect(muitos.problemas().join(' '), contains('No máximo 8'));
    final res = TelaControles(resolucoes: [(100, 450)]);
    expect(res.problemas().join(' '), contains('160'));
    // O que o diálogo escreve por padrão passa.
    final ok = TelaControles(controles: [ControleToque.novo('direcional'), ControleToque.novo('botao')]);
    expect(ok.problemas(), isEmpty);
  });

  test('a geometria da prévia segue as contas do player em cada modo', () {
    const caixa = Size(600, 400);
    const cel = 20 / 9;
    // Caber: a tela 16:9 fica inteira no aparelho 20:9, com faixas nos lados.
    var g = geometria('caber', cel, caixa);
    expect(g.area.height, closeTo(g.aparelho.height, 1e-6));
    expect(g.area.width / g.area.height, closeTo(16 / 9, 1e-6));
    expect(g.area.width, lessThan(g.aparelho.width));
    expect(g.area.center.dx, closeTo(g.aparelho.center.dx, 1e-6));
    // Esticar: ocupa o aparelho inteiro e deforma (raio vira elipse).
    g = geometria('esticar', cel, caixa);
    expect(g.area, g.aparelho);
    final r = g.raios(ControleToque.novo('botao'));
    expect(r.dx, isNot(closeTo(r.dy, 1e-3)));
    // Preencher: cobre o aparelho e passa dele.
    g = geometria('preencher', cel, caixa);
    expect(g.area.width, closeTo(g.aparelho.width, 1e-6));
    expect(g.area.height, greaterThan(g.aparelho.height));
    // Expandir: a tela cresce até a proporção do aparelho (aqui 20:9 < 21:9): sem faixas.
    g = geometria('expandir', cel, caixa);
    expect(g.area.width, closeTo(g.aparelho.width, 1e-6));
    expect(g.area.height, closeTo(g.aparelho.height, 1e-6));
    expect(g.largura, closeTo(alturaBase * cel, 1e-6));
    // Expandir num aparelho mais largo que 21:9: para em 21:9 e deixa faixas.
    g = geometria('expandir', 3.0, caixa);
    expect(g.area.width, lessThan(g.aparelho.width));
    expect(g.largura / g.altura, closeTo(21 / 9, 1e-6));
    // Expandir num aparelho mais quadrado que 16:9: fica em 800x450 com faixas em cima e embaixo.
    g = geometria('expandir', 4 / 3, caixa);
    expect(g.largura, larguraBase);
    expect(g.area.height, lessThan(g.aparelho.height));
  });

  test('no celular nunca há faixas, deitado ou em pé', () {
    const caixa = Size(600, 400);
    for (final vertical in [false, true]) {
      for (final a in [20 / 9, 16 / 9, 4 / 3, 2.6]) {
        for (final modo in ['caber', 'inteiro', 'expandir']) {
          final g = geometria(modo, a, caixa, vertical: vertical, celular: true);
          expect(g.area.width, closeTo(g.aparelho.width, 1e-6), reason: '$modo $a $vertical');
          expect(g.area.height, closeTo(g.aparelho.height, 1e-6), reason: '$modo $a $vertical');
          expect(g.aparelho.height > g.aparelho.width, vertical);
          final base = vertical ? const Size(450, 800) : const Size(800, 450);
          expect(g.largura, greaterThanOrEqualTo(base.width - 1e-6));
          expect(g.altura, greaterThanOrEqualTo(base.height - 1e-6));
        }
      }
    }
    // Em pé o raio é fração da largura.
    final g = geometria('caber', 16 / 9, const Size(450, 800), vertical: true, celular: true);
    expect(g.raios(ControleToque(tipo: 'botao', raio: 0.1)).dx, closeTo(45, 1e-6));
  });

  test('vertical: lê, escreve e vira as resoluções', () {
    final m = TelaControles.deEstado({
      'tela': {'orientacao': 'vertical'}
    });
    expect(m.vertical, isTrue);
    expect(m.telaJson(), {'modo': 'caber', 'orientacao': 'vertical'});
    final n = TelaControles(resolucoes: [(1280, 720)])..virar(true);
    expect(n.resolucoes, [(720, 1280)]);
    n.virar(false);
    expect(n.resolucoes, [(1280, 720)]);
    expect(n.telaJson()!.containsKey('orientacao'), isFalse);
    expect(tamanhoDaTela(m.telaJson()), const Size(450, 800));
    expect(tamanhoDaTela(null), const Size(800, 450));
  });

  test('acertar escolhe o controle sob o ponto e a posição volta em frações', () {
    final g = geometria('caber', 16 / 9, const Size(800, 450));
    final a = ControleToque.novo('direcional'); // 0.14, 0.74
    final b = ControleToque.novo('botao'); // 0.88, 0.76
    final lista = [a, b];
    expect(g.acertar(lista, g.centro(a)), 0);
    expect(g.acertar(lista, g.centro(b)), 1);
    expect(g.acertar(lista, const Offset(400, 100)), isNull);
    final f = g.fracao(g.centro(b));
    expect(f.dx, closeTo(0.88, 1e-9));
    expect(f.dy, closeTo(0.76, 1e-9));
  });

  test('os modelos de estado para tela, controles e menus são JSON válido', () {
    for (final nome in ['tela', 'controles', 'menus']) {
      final m = modelosEstado.firstWhere((e) => e.$1 == nome);
      expect(erroDeJson(m.$3), isNull, reason: nome);
    }
    // O modelo de controles é lido pelo mesmo modelo do diálogo e passa nas regras.
    final c = jsonDecode(modelosEstado.firstWhere((e) => e.$1 == 'controles').$3);
    expect(TelaControles.deEstado({'controles': c}).problemas(), isEmpty);
  });

  testWidgets('o diálogo Tela só mexe na tela', (t) async {
    t.view.physicalSize = const Size(1400, 900);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    TelaControles? saida;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => saida = await showDialog<TelaControles>(
            context: c,
            builder: (_) => DialogoTelaControles(inicial: TelaControles()),
          ),
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    expect(find.text('+ Joystick'), findsNothing);
    await t.tap(find.text('Expandir'));
    await t.pump();
    await t.tap(find.text('+ 1280x720'));
    await t.pump();
    await t.tap(find.text('Vertical'));
    await t.pump();
    await t.tap(find.text('Aplicar'));
    await t.pumpAndSettle();
    expect(saida!.modo, 'expandir');
    expect(saida!.vertical, isTrue);
    expect(saida!.resolucoes, [(720, 1280)]);
    expect(saida!.controles, isNull);
  });

  testWidgets('UI: adicionar joystick e botão, arrastar e apagar', (t) async {
    t.view.physicalSize = const Size(1200, 700);
    t.view.devicePixelRatio = 1.0;
    addTearDown(t.view.reset);
    var atual = TelaControles(controles: []);
    await t.pumpWidget(MaterialApp(
      home: StatefulBuilder(
        builder: (_, atualizar) => EdicaoUI(modelo: atual, aoAplicar: (m) => atualizar(() => atual = m.copia())),
      ),
    ));
    await t.tap(find.text('+ Joystick'));
    await t.pump();
    await t.tap(find.text('+ Botão'));
    await t.pump();
    expect(atual.controles!.map((c) => c.tipo).toList(), ['direcional', 'botao']);
    final previa = find.byKey(const ValueKey('previa-ui'));
    final tam = t.getSize(previa);
    final g = geometria('caber', 20 / 9, tam, celular: true);
    final antes = atual.controles!.last.x;
    await t.dragFrom(t.getTopLeft(previa) + g.centro(atual.controles!.last), const Offset(-60, 0));
    await t.pump();
    expect(atual.controles!.last.x, lessThan(antes));
    await t.sendKeyEvent(LogicalKeyboardKey.delete);
    await t.pump();
    expect(atual.controles!.map((c) => c.tipo).toList(), ['direcional']);
  });
}
