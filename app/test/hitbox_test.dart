import 'dart:convert';
import 'dart:io';
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/contorno.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/hitbox.dart';
import 'package:motor_editor_app/main.dart';

void main() {
  test('a hitbox copia a forma do desenho e guarda o resto', () {
    const circulo = {'imagem': 'motor/circulo.png'};
    expect(corpoDoDesenho({'w': 9, 'h': 9, 'massa': 2}, 40, 60), {'w': 40, 'h': 60, 'massa': 2});
    expect(corpoDoDesenho({'w': 9, 'h': 9, 'massa': 2}, 40, 60, aparencia: circulo), {'raio': 20, 'massa': 2});
    expect(corpoDoDesenho({'raio': 9}, 40, 60, aparencia: circulo, temSprite: true), {'w': 40, 'h': 60});
    expect(corpoIgualAoDesenho({'raio': 20}, 40, 40, aparencia: circulo), isTrue);
    expect(corpoIgualAoDesenho({'raio': 20}, 40, 40), isFalse);
  });

  testWidgets('o contorno fica do lado pedido', (t) async {
    await t.runAsync(() async {
      Future<int> alfa(String lado, int x) async {
        final g = ui.PictureRecorder();
        const r = Rect.fromLTWH(20, 20, 60, 60);
        desenharContorno(Canvas(g), r, {'grossura': 8, 'lado': lado}, 1, (c, cor) => c.drawRect(r, Paint()..colorFilter = cor));
        final px = (await (await g.endRecording().toImage(100, 100)).toByteData())!;
        return px.getUint8((50 * 100 + x) * 4 + 3);
      }

      // 15 = fora, 25 = dentro perto da borda, 50 = miolo
      expect([await alfa('interno', 15), await alfa('interno', 25), await alfa('interno', 50)], [0, 255, 0]);
      expect(await alfa('externo', 15), 255);
      expect([await alfa('centro', 13), await alfa('centro', 18), await alfa('centro', 22), await alfa('centro', 50)], [0, 255, 255, 0]);
    });
  });

  testWidgets('círculo com Física nasce redondo e cresce junto; contorno liga e desliga', (t) async {
    t.view.physicalSize = const Size(1280, 2200);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final ed = EditorNativo.abrirBiblioteca(caminho: Platform.environment['EDITOR_FFI_LIB']);
    final tmp = Directory.systemTemp.createTempSync('editor_hit_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    ed.projetoCriar(tmp.path, 'Teste');
    await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('criar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('opcao-circulo')));
    await t.pumpAndSettle();
    final id = ed.itensDocumento().id(ed.itensDocumento().n - 1);
    Map<String, dynamic> comps() => jsonDecode(ed.componentesJson(id)) as Map<String, dynamic>;

    await t.tap(find.byKey(const ValueKey('contorno-mapa')));
    await t.pumpAndSettle();
    expect(comps()['Contorno'], {'grossura': 3, 'cor': [0, 0, 0]});
    await t.tap(find.byKey(const ValueKey('contorno-mapa')));
    await t.pumpAndSettle();
    expect(comps()['Contorno']['ligado'], isFalse);

    await t.tap(find.byKey(const ValueKey('adicionar-recurso')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('opcao-Body')));
    await t.pumpAndSettle();
    expect(comps()['Body']['raio'], 20);

    await t.enterText(find.descendant(of: find.byKey(ValueKey('w$id')), matching: find.byType(TextField)), '80');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(comps()['Body']['raio'], 20, reason: 'o lado menor ainda é 40');
    await t.enterText(find.descendant(of: find.byKey(ValueKey('h$id')), matching: find.byType(TextField)), '80');
    await t.testTextInput.receiveAction(TextInputAction.done);
    await t.pumpAndSettle();
    expect(comps()['Body']['raio'], 40);
  });
}
