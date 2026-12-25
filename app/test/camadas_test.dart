import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/camadas.dart';

void main() {
  List<Camada> tres() => lerCamadas([
        {'id': 'ceu'},
        {'id': 'montes'},
        {'id': 'folhas', 'frente': true},
      ]);

  test('a ordem do painel é da frente para o fundo, com o mundo no meio', () {
    expect(ordemVisual(tres()), ['folhas', mundo, 'montes', 'ceu']);
    expect(ordemVisual([]), [mundo]);
  });

  test('arrastar muda a ordem e o lado do mundo', () {
    var l = reordenar(tres(), 'ceu', mundo);
    expect(ordemVisual(l), ['folhas', 'ceu', mundo, 'montes']);
    expect(l.map((c) => c['frente']), [null, true, true]);
    l = reordenar(l, 'folhas', null);
    expect(ordemVisual(l), ['ceu', mundo, 'montes', 'folhas']);
    l = reordenar(l, mundo, 'ceu');
    expect(ordemVisual(l), [mundo, 'ceu', 'montes', 'folhas']);
    expect(l.any((c) => c.containsKey('frente')), isFalse);
    expect(ordemVisual(reordenar(l, 'montes', 'montes')), ordemVisual(l));
  });

  test('camada sem nome ou com nome repetido ganha um', () {
    final l = lerCamadas([
      {},
      {'id': 'a'},
      {'id': 'a'},
      'estragada',
    ]);
    expect([for (final c in l) c['id']], ['camada', 'a', 'camada 2']);
    expect(lerCamadas('nada'), isEmpty);
  });

  test('cor e imagem de fundo não mexem nas formas escritas à mão', () {
    final forma = {'x': 0, 'y': 0, 'w': 10, 'h': 10, 'cor': [1, 2, 3]};
    final c = lerCamadas([
      {'id': 'a', 'itens': [forma]}
    ]).single;
    porCorNaCamada(c, [9, 8, 7]);
    porImagemNaCamada(c, 'sprites/ceu.png', largura: 100, altura: 50);
    expect(corDaCamada(c), [9, 8, 7]);
    expect((imagemDaCamada(c), formasDaCamada(c)), ('sprites/ceu.png', 1));
    final img = (c['itens'] as List)[1] as Map;
    expect((img['w'], img['h'], c['repetir']), (900, 450, 900), reason: 'a altura da tela, repetindo');
    porImagemNaCamada(c, null);
    porCorNaCamada(c, null);
    expect(c, {'id': 'a', 'itens': [forma]});
  });

  test('imagem estreita sem repetir cobre a largura da tela', () {
    final c = <String, dynamic>{'id': 'a'};
    porImagemNaCamada(c, 'a.png', largura: 100, altura: 100);
    c.remove('repetir');
    porImagemNaCamada(c, 'b.png', largura: 100, altura: 100);
    expect((c['itens'] as List).single['w'], 800);
    expect(c.containsKey('repetir'), isFalse);
  });

  test('paralaxe: número, dois valores, desligada e por variável', () {
    final c = <String, dynamic>{'id': 'a'};
    expect(paralaxeDa(c), (1, 1));
    porParalaxe(c, 0.3, 0.3);
    expect(c['fator'], 0.3);
    porParalaxe(c, 0.3, 0);
    expect(c['fator'], [0.3, 0]);
    expect(paralaxeDa(c), (0.3, 0.0));
    porParalaxe(c, 1, 1);
    expect(c, {'id': 'a'});
    expect(paralaxeDa({'fator': 'vel'}), isNull);
    expect(paralaxeDa({'fator': 0, 'paralaxe': false}), (1, 1));
  });

  test('os filhos seguem o pai, e nome que não existe fica no mundo', () {
    const pais = {1: 0, 2: 1, 3: 1, 4: 0, 5: 0};
    expect(camadasDosObjetos(pais.keys, const {1: 'ceu', 3: 'folhas', 4: 'nada'}, (i) => pais[i]!, tres()), {1: 'ceu', 2: 'ceu', 3: 'folhas'});
    expect(camadasDosObjetos(pais.keys, const {1: 'ceu', 3: ''}, (i) => pais[i]!, tres()), {1: 'ceu', 2: 'ceu'}, reason: 'vazio é o mundo');
  });
}
