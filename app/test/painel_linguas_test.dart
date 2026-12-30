import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/linguas.dart';
import 'package:motor_editor_app/painel_linguas.dart';

void main() {
  testWidgets('traduz, avisa da variável que falta, copia e cola', (t) async {
    final d = Directory.systemTemp.createTempSync('painel_linguas_');
    addTearDown(() => d.deleteSync(recursive: true));
    var copiado = '';
    t.binding.defaultBinaryMessenger.setMockMethodCallHandler(SystemChannels.platform, (c) async {
      if (c.method == 'Clipboard.setData') copiado = (c.arguments as Map)['text'] as String;
      if (c.method == 'Clipboard.getData') return {'text': copiado};
      return null;
    });
    final avisos = <String>[];
    String? jogou;
    await t.pumpWidget(MaterialApp(
      home: Scaffold(
        body: Center(
          child: SizedBox(
            width: 564,
            child: SingleChildScrollView(
              child: PainelLinguas(
                raiz: d.path,
                cena: () => '{"estado": {"interface": [{"texto": "Moedas: {moedas}"}, {"texto": "Jogar"}]}}',
                aoJogar: (l) => jogou = l,
                aviso: (x, {erro = false}) => avisos.add(x),
              ),
            ),
          ),
        ),
      ),
    ));
    expect(find.text('0 de 2 traduzidos'), findsOneWidget);
    Finder campo(String k) => find.descendant(of: find.byKey(ValueKey('texto-en-0-$k')), matching: find.byType(TextField));
    await t.enterText(campo('Moedas: {moedas}'), 'Coins: {moeda}');
    await t.pump();
    expect(find.text('falta {moedas}; {moeda} não existe'), findsOneWidget);
    await t.enterText(campo('Moedas: {moedas}'), 'Coins: {moedas}');
    await t.pump();
    expect(find.textContaining('não existe'), findsNothing);
    expect(Traducoes.ler(d.path).de('Moedas: {moedas}', 'en'), 'Coins: {moedas}');

    await t.tap(find.byKey(const ValueKey('lingua-copiar')));
    await t.pump();
    expect(copiado, 'Jogar = ');
    copiado = 'Jogar = Play';
    await t.tap(find.byKey(const ValueKey('lingua-colar')));
    await t.pump();
    expect(find.text('Tudo traduzido'), findsOneWidget);
    expect(find.text('Play'), findsOneWidget);
    expect(avisos.last, '1 tradução colada.');

    await t.tap(find.byKey(const ValueKey('lingua-es')));
    await t.pump();
    expect(find.text('0 de 2 traduzidos'), findsOneWidget);
    await t.ensureVisible(find.byKey(const ValueKey('lingua-jogar')));
    await t.tap(find.byKey(const ValueKey('lingua-jogar')));
    expect(jogou, 'es');
    expect(t.takeException(), isNull);
  });
}
