import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/campos.dart';

void main() {
  test('pontos, etiquetas e modos de coleta', () {
    expect(palavras(' jogador, , heroi '), ['jogador', 'heroi']);
    expect(lerPontos('10,20; 30,40;'), [[10, 20], [30, 40]]);
    expect(lerPontos('10;20'), isNull);
    var c = <String, dynamic>{'modo': ['tocar'], 'dar': {'item': 'x'}};
    expect(alternarModoColeta(c, 'tocar'), c); // nunca fica sem modo
    c = alternarModoColeta(c, 'botao');
    expect(c['botao'], 'acao');
    expect(c['dar'], {'item': 'x'});
  });

  testWidgets('o formulário do corpo troca de forma sem perder o resto', (t) async {
    Object? novo;
    await t.pumpWidget(MaterialApp(
        home: Material(
            child: SingleChildScrollView(
                child: FormComponente(
                    chave: '1-Body', nome: 'Body', valor: const {'w': 32, 'h': 48, 'massa': 1, 'extra': 7}, onMudar: (v) => novo = v)))));
    await t.tap(find.byKey(const ValueKey('op-1-Body-circ')));
    expect(novo, {'massa': 1, 'extra': 7, 'raio': 16});
  });
}
