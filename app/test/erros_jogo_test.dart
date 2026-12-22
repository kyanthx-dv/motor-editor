import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/erros_jogo.dart';

void main() {
  test('lê o JSON do player (total, itens e contagem)', () {
    final e = ErrosJogo.ler(
      '{"total": 14, "erros": [{"cena": "principal", "origem": "script", "mensagem": "script a.rhai (line 3)", "contagem": 12},'
      '{"cena": "principal", "origem": "regras", "mensagem": "regra 2", "contagem": 2}]}',
    )!;
    expect(e.total, 14);
    expect(e.itens, hasLength(2));
    expect(e.itens.first.origem, 'script');
    expect(e.itens.first.contagem, 12);
    expect(e.rotuloBotao, '⚠ Erros: 14');
  });

  test('total maior que a soma dos itens (limite de 64 do player) é mantido', () {
    final e = ErrosJogo.ler('{"total": 500, "erros": [{"cena": "a", "origem": "script", "mensagem": "m", "contagem": 3}]}')!;
    expect(e.total, 500);
  });

  test('sem total usa a soma; item sem contagem vale 1', () {
    final e = ErrosJogo.ler('{"erros": [{"cena": "a", "origem": "script", "mensagem": "m"}]}')!;
    expect(e.total, 1);
  });

  test('arquivo vazio, cortado ou de outro tipo vira null (mantém o que já se mostrava)', () {
    expect(ErrosJogo.ler(''), isNull);
    expect(ErrosJogo.ler('{"total": 3, "erros": [{'), isNull);
    expect(ErrosJogo.ler('[1,2]'), isNull);
  });

  test('sem erros: rótulo neutro', () {
    final e = ErrosJogo.ler('{"total": 0, "erros": []}')!;
    expect(e.temErros, isFalse);
    expect(e.rotuloBotao, 'Erros: 0');
    expect(ErrosJogo.vazio.temErros, isFalse);
  });

  testWidgets('diálogo lista origem, cena, contagem e mensagem', (t) async {
    final e = ErrosJogo.ler(
      '{"total": 2, "erros": [{"cena": "mapa", "origem": "script", "mensagem": "falhou aqui", "contagem": 2}]}',
    )!;
    await t.pumpWidget(MaterialApp(home: Scaffold(body: DialogoErros(erros: e, jogoAberto: false))));
    expect(find.textContaining('SCRIPT · cena “mapa” · 2×'), findsOneWidget);
    expect(find.text('falhou aqui'), findsOneWidget);
    expect(find.textContaining('Total: 2'), findsOneWidget);
  });
}
