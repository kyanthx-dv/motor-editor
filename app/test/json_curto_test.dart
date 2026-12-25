import 'dart:convert';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/json_curto.dart';
import 'package:motor_editor_app/ui_modelo.dart';

void main() {
  test('tudo o que o editor cria vai para a forma curta e volta igual', () {
    final m = ModeloUi({'controles': []});
    for (final t in tiposUi) {
      final e = m.novo(t.$1, arquivo: 'ui/a.png');
      expect(abrirElemento(jsonDecode(compacto(curtoElemento(e))) as Json), e, reason: t.$1);
    }
  });

  test('um botão novo fica curto', () {
    final b = ModeloUi({'controles': []}).novo('botao');
    final c = curtoElemento(b);
    expect(c['estilo'], {'imagem': 'arredondado', 'cor': '#3A60BE', 'canto': 12});
    expect(c['hover'], {'cor': '#4C74D6'});
    expect((c['filhos'] as List).single['fonte'], 'negrito');
    expect(compacto(c).split('\n').length < 14, true);
  });

  test('não encurta o que não daria para voltar igual', () {
    for (final e in <Json>[
      {'tipo': 'painel', 'estilo': {'cor': [1, 2, 3], 'imagem': {'arquivo': 'motor/bola.png', 'cor': [4, 5, 6]}}},
      {'tipo': 'painel', 'estilo': {'imagem': {'arquivo': 'motor/arredondado.png', 'fatias': 10}}},
      {'tipo': 'painel', 'estilo': {'imagem': {'arquivo': 'a.png', 'ligado': false}}, 'hover': {'cor': [1, 1, 1]}},
      {'tipo': 'painel', 'estilo': {'imagem': {'arquivo': 'a.png'}}, 'hover': {'cor': [1, 1, 1]}},
      {'tipo': 'texto', 'texto': '#000000', 'cor': [0, 0, 0], 'fonte': 'fontes/x.ttf'},
    ]) {
      expect(abrirElemento(curtoElemento(e)), e);
    }
  });

  test('variáveis e dados do dev não são cores; nome errado avisa', () {
    final v = {'vars': {'cor': '#112233'}, 'cor': '#112233'};
    expect(abrirCores(v), {'vars': {'cor': '#112233'}, 'cor': [17, 34, 51]});
    expect(erroNoElemento({'tipo': 'painel', 'estilo': {'imagem': 'redondo'}})!.contains('arredondado'), true);
    expect(erroNoElemento({'tipo': 'painel', 'estilo': {'imagem': 'ui/a.png'}}), null);
  });
}
