import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/dados_do_app.dart';
import 'package:motor_editor_app/exportar.dart';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('veyra_apk_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  Future<DadosDoApp? Function()> abrir(WidgetTester t, DadosDoApp d) async {
    DadosDoApp? r;
    await t.pumpWidget(MaterialApp(
      home: Builder(
        builder: (c) => TextButton(
          onPressed: () async => r = await showDialog<DadosDoApp>(context: c, builder: (_) => DialogoApk(dados: d, assinaturas: Assinaturas(tmp.path))),
          child: const Text('abrir'),
        ),
      ),
    ));
    await t.tap(find.text('abrir'));
    await t.pumpAndSettle();
    return () => r;
  }

  testWidgets('a primeira exportação confere a identificação', (t) async {
    final r = await abrir(t, DadosDoApp.novo('Meu Jogo'));
    await t.enterText(find.byKey(const ValueKey('apk-pacote')), 'Meu Jogo');
    await t.tap(find.byKey(const ValueKey('apk-exportar')));
    await t.pumpAndSettle();
    expect(find.byKey(const ValueKey('apk-aviso')), findsOneWidget);
    await t.enterText(find.byKey(const ValueKey('apk-pacote')), 'com.ana.jogo');
    await t.tap(find.byKey(const ValueKey('apk-exportar')));
    await t.pumpAndSettle();
    expect((r()!.pacote, r()!.versao, r()!.nome), ('com.ana.jogo', '1.0', 'Meu Jogo'));
  });

  testWidgets('sem a assinatura de antes só sai como app novo', (t) async {
    final d = DadosDoApp.novo('Jogo')
      ..codigo = 4
      ..versao = '1.3'
      ..assinatura = 'outra';
    final r = await abrir(t, d);
    expect(find.text('Exportar como app novo'), findsOneWidget);
    await t.tap(find.byKey(const ValueKey('apk-exportar')));
    await t.pumpAndSettle();
    expect(r(), isNull);
    await t.enterText(find.byKey(const ValueKey('apk-pacote')), 'com.veyra.jogo_dois');
    await t.tap(find.byKey(const ValueKey('apk-exportar')));
    await t.pumpAndSettle();
    expect((r()!.codigo, r()!.assinatura, r()!.versao), (0, '', '1.4'));
  });
}
