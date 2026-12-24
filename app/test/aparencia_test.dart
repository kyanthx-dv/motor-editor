import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/aparencia.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/ui_modelo.dart';

void main() {
  test('o que é padrão não vai para a cena', () {
    expect(limparAparencia({'imagem': quadrado, 'alfa': 1, 'rot': 0, 'modo': 'pintar', 'forca': 0.5}), isEmpty);
    expect(limparAparencia({'modo': 'cobrir', 'forca': 0.5, 'cor': [1, 2, 3]}), {'modo': 'cobrir', 'forca': 0.5, 'cor': [1, 2, 3]});
  });

  testWidgets('as imagens do motor estão no editor e tomam a cor certa', (t) async {
    await t.runAsync(() async {
      for (final (arq, _) in imagensProntas) {
        final b = Uint8List.sublistView(await rootBundle.load(arq));
        final img = (await (await ui.instantiateImageCodec(b)).getNextFrame()).image;
        Future<List<int>> meio(Json a, {List<int>? base}) async {
          final g = ui.PictureRecorder();
          desenharAparencia(Canvas(g), const Rect.fromLTWH(0, 0, 40, 40), a, img: img, base: base);
          final px = (await (await g.endRecording().toImage(40, 40)).toByteData())!;
          return [for (var i = 0; i < 4; i++) px.getUint8((20 * 40 + 20) * 4 + i)];
        }

        if (arq == 'motor/aro.png') continue; // vazado no meio
        expect(await meio({}, base: [160, 60, 220]), [160, 60, 220, 255], reason: arq);
        expect(await meio({'modo': 'cobrir', 'cor': [10, 200, 30]}, base: [0, 0, 0]), [10, 200, 30, 255], reason: arq);
      }
    });
  });

  testWidgets('criar um círculo e mudar a aparência no inspetor', (t) async {
    t.view.physicalSize = const Size(1280, 1400);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ed = EditorNativo.abrirBiblioteca(caminho: Platform.environment['EDITOR_FFI_LIB']);
    ed.abrir('test/cena-jogo.json');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('criar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('opcao-circulo')));
    await t.pumpAndSettle();
    final id = ed.itensDocumento().id(ed.itensDocumento().n - 1);
    Object? ap() => (jsonDecode(ed.componentesJson(id)) as Map)['Aparencia'];
    expect(ap(), {'imagem': 'motor/circulo.png'});
    expect(find.text('APARÊNCIA'), findsOneWidget);

    await t.tap(find.byKey(const ValueKey('ap-forma')));
    await t.pumpAndSettle();
    await t.tap(find.text('Aro').last);
    await t.pumpAndSettle();
    expect(ap(), {'imagem': 'motor/aro.png'});

    // A cor é a do próprio objeto.
    await t.tap(find.byKey(ValueKey('ap-cor-$id')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('cor-hex')), '#A03CDC');
    await t.tap(find.text('Usar'));
    await t.pumpAndSettle();
    final p = ed.propriedades(id);
    expect([p.r, p.g, p.b], [160, 60, 220]);

    // De volta ao quadrado, o componente some.
    await t.tap(find.byKey(const ValueKey('ap-forma')));
    await t.pumpAndSettle();
    await t.tap(find.text('Quadrado').last);
    await t.pumpAndSettle();
    expect(ap(), isNull);
  });
}
