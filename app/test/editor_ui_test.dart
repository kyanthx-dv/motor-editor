import 'dart:convert';
import 'dart:io';

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/cor.dart';
import 'package:motor_editor_app/editor_blocos.dart';
import 'package:motor_editor_app/editor_ui.dart';
import 'package:motor_editor_app/tema.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/ui_pintor.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];

  test('a tela cresce no lado que sobra, como no player', () {
    expect(telaNoAparelho(const Size(800, 450), 20 / 9), const Size(1000, 450));
    expect(telaNoAparelho(const Size(800, 450), 4 / 3), const Size(800, 600));
    expect(telaNoAparelho(const Size(450, 800), 20 / 9), const Size(450, 1000));
    expect(telaNoAparelho(const Size(800, 450), null), const Size(800, 450));
  });

  test('cor em #RRGGBB vai e volta', () {
    expect(hexDaCor([255, 136, 0]), '#FF8800');
    expect(corDoHex('#ff8800'), [255, 136, 0]);
    expect(corDoHex('f80'), [255, 136, 0]);
    expect(corDoHex('nada'), isNull);
  });

  test('efeito de entrada começa fora e termina no lugar', () {
    const tela = Size(800, 450);
    for (final e in ['fade', 'deslizar_cima', 'deslizar_dir', 'zoom', 'seco']) {
      expect(quadroDoEfeito(e, 1, tela), (Offset.zero, 1.0, 1.0), reason: e);
    }
    expect(quadroDoEfeito('deslizar_cima', 0, tela).$1, const Offset(0, 450));
    expect(quadroDoEfeito('fade', 0, tela).$3, 0);
  });

  group('modo UI', () {
    late EditorNativo ed;

    Map<String, dynamic> estado() => jsonDecode(ed.estadoJson()) as Map<String, dynamic>;
    List<dynamic> elementos() => estado()['interface'] as List<dynamic>? ?? const [];

    Future<void> abrir(WidgetTester t) async {
      t.view.physicalSize = const Size(1366, 768);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      ed = EditorNativo.abrirBiblioteca(caminho: lib);
      ed.definirEstado('controles', '[]');
      await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('modo-ui')));
      await t.pumpAndSettle();
    }

    Future<void> criar(WidgetTester t, String tipo) async {
      await t.tap(find.byKey(const ValueKey('ui-criar')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(ValueKey('opcao-$tipo')));
      await t.tap(find.byKey(ValueKey('opcao-$tipo')));
      await t.pumpAndSettle();
    }

    PintorUi pintor(WidgetTester t) => t.widget<CustomPaint>(find.byKey(const ValueKey('ui-tela'))).painter! as PintorUi;

    Offset centro(WidgetTester t, int i) {
      final p = pintor(t);
      final c = p.itens[i].caixa;
      return t.getTopLeft(find.byKey(const ValueKey('ui-tela'))) + p.vp.tela(p.origem + Offset(c.cx, c.cy));
    }

    Future<void> fim(WidgetTester t) => t.pump(const Duration(milliseconds: 400));

    testWidgets('troca o editor inteiro e volta', (t) async {
      await abrir(t);
      expect(find.byType(EditorUi), findsOneWidget);
      expect(find.byKey(const ValueKey('painel-objetos')), findsNothing);
      await t.tap(find.byKey(const ValueKey('modo-mapa')));
      await t.pumpAndSettle();
      expect(find.byType(EditorUi), findsNothing);
      expect(find.byKey(const ValueKey('painel-objetos')), findsOneWidget);
      await fim(t);
    });

    testWidgets('criar botão e joystick, arrastar com âncora, desfazer e apagar', (t) async {
      await abrir(t);
      await criar(t, 'joystick');
      await criar(t, 'botao');
      expect([for (final e in elementos()) e['id']], ['joystick', 'botao']);
      expect(elementos()[0]['ancora'], 'base_esq');
      expect((estado()['vars'] as Map).keys, contains('joystick_angulo'));

      final g = await t.startGesture(centro(t, 1), kind: PointerDeviceKind.mouse);
      final k = pintor(t).vp.zoom;
      await g.moveBy(Offset(300 * k, 150 * k));
      await g.moveBy(Offset(10 * k, 5 * k));
      await g.up();
      await t.pumpAndSettle();
      expect(elementos()[1]['ancora'], 'base_dir');
      expect(pintor(t).itens[1].caixa.cx, greaterThan(650));

      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyZ);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(elementos()[1]['ancora'], 'centro', reason: 'o arrasto inteiro é um passo só');

      await t.sendKeyEvent(LogicalKeyboardKey.delete);
      await t.pumpAndSettle();
      expect([for (final e in elementos()) e['id']], ['joystick']);
      await fim(t);
    });

    testWidgets('puxar a alça muda o tamanho', (t) async {
      await abrir(t);
      await criar(t, 'painel');
      final p = pintor(t);
      final c = p.itens.single.caixa;
      final canto = t.getTopLeft(find.byKey(const ValueKey('ui-tela'))) + p.vp.tela(p.origem + Offset(c.dir, c.base));
      final g = await t.startGesture(canto, kind: PointerDeviceKind.mouse);
      await g.moveBy(Offset(37 * p.vp.zoom, 23 * p.vp.zoom));
      await g.up();
      await t.pumpAndSettle();
      final d = pintor(t).itens.single.caixa;
      expect(d.w, closeTo(c.w + 37, 7));
      expect(d.h, closeTo(c.h + 23, 7));
      expect(d.x, closeTo(c.x, 1), reason: 'o canto oposto não anda');
      await fim(t);
    });

    testWidgets('nova interface e abas', (t) async {
      await abrir(t);
      await criar(t, 'botao');
      await t.tap(find.byKey(const ValueKey('ui-nova')));
      await t.pumpAndSettle();
      await t.enterText(find.byKey(const ValueKey('ui-campo-nome')), 'Loja do Zé');
      await t.tap(find.text('Criar'));
      await t.pumpAndSettle();
      expect((estado()['interfaces'] as Map).keys, ['loja_do_ze']);
      await t.tap(find.byKey(const ValueKey('ui-ver-efeito')));
      await t.pumpAndSettle();
      await criar(t, 'texto');
      expect(((estado()['interfaces'] as Map)['loja_do_ze'] as Map)['elementos'], hasLength(1));

      await t.tap(find.byKey(const ValueKey('ui-aba-@base')));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('ui-el-botao')));
      await t.pumpAndSettle();
      await fim(t);
    });

    testWidgets('programar um botão: cria o script da interface, na cena, e volta', (t) async {
      final tmp = Directory.systemTemp.createTempSync('editor_ui_script_');
      addTearDown(() => tmp.deleteSync(recursive: true));
      t.view.physicalSize = const Size(1366, 768);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      ed = EditorNativo.abrirBiblioteca(caminho: lib);
      ed.projetoCriar(tmp.path, 'Jogo');
      ed.definirEstado('controles', '[]');
      // um botão antigo, com a ação feita no inspetor
      ed.definirEstado('interfaces', '{"loja": {"elementos": []}}');
      ed.definirEstado('interface', '[{"id": "velho", "tipo": "botao", "x": 10, "y": 10, "w": 90, "h": 40}]');
      ed.definirEstado('regras', '[{"quando": {"evento": "ui", "nome": "velho"}, "fazer": [{"abrir_interface": {"nome": "loja"}}]}]');
      await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
      await t.pump();
      await t.tap(find.byKey(const ValueKey('modo-ui')));
      await t.pumpAndSettle();
      Future<void> tocar(String k) async {
        await t.ensureVisible(find.byKey(ValueKey(k)));
        await t.pumpAndSettle();
        await t.tap(find.byKey(ValueKey(k)));
        await t.pumpAndSettle();
      }

      await criar(t, 'botao');
      await tocar('programar-blocos');
      final nome = ed.scripts().single;
      expect(estado()['scripts'], ['scripts/$nome']);
      expect(find.byType(EditorBlocos), findsOneWidget);
      expect(find.byKey(const ValueKey('b0.id')), findsOneWidget);
      // de volta à tela: o inspetor mostra o script
      await tocar('ui-aba-@base');
      expect(find.byKey(const ValueKey('ui-tela')), findsOneWidget);
      expect(find.byKey(ValueKey('abrir-script-$nome')), findsOneWidget);

      await tocar('ui-el-velho');
      await tocar('ui-passar-blocos');
      expect(estado()['regras'] ?? const [], isEmpty);
      await t.tap(find.byKey(const ValueKey('blocos-salvar')));
      await t.pumpAndSettle();
      expect(ed.lerScript(nome), allOf(contains('quando("botao", "botao"'), contains('quando("botao", "velho"'), contains('e:abrir_interface("loja")')));

      // um script, dois elementos: o inspetor diz, e dá para tirar só um
      expect(find.textContaining('interface: botao, velho'), findsOneWidget);
      await tocar('ui-aba-@base');
      await tocar('ui-el-velho');
      expect(find.text('Este script também mexe em: botao'), findsOneWidget);
      await tocar('ui-tirar-$nome');
      await t.tap(find.text('Remover'));
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('ui-tirar-$nome')), findsNothing);
      await t.tap(find.byKey(const ValueKey('ui-el-botao')));
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('abrir-script-$nome')), findsOneWidget);
      await tocar('abrir-script-$nome');

      // digitar no script não mexe na tela (H esconderia o elemento)
      await tocar('aba-arquivos');
      expect(find.byKey(ValueKey('script-$nome')), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.keyH);
      await t.pumpAndSettle();
      expect(elementos().where((e) => e['visivel'] == false), isEmpty);
      await t.pump(const Duration(seconds: 5));
    });

    testWidgets('partes do controle: muda a aparência, mas não apaga nem duplica', (t) async {
      await abrir(t);
      await criar(t, 'joystick');
      await t.tap(find.byKey(const ValueKey('ui-parte-joystick-bola')));
      await t.pumpAndSettle();
      expect(find.text('Parte'), findsOneWidget);
      await t.enterText(find.descendant(of: find.byKey(const ValueKey('ui-bola_tamanhoTamanho %-null-0')), matching: find.byType(TextField)), '150');
      await t.testTextInput.receiveAction(TextInputAction.done);
      await t.pumpAndSettle();
      expect(elementos()[0]['bola_tamanho'], 1.5);
      await t.tap(find.byKey(const ValueKey('ui-parte-joystick-bola')));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.delete);
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyD);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(elementos(), hasLength(1));
      await t.tap(find.byKey(const ValueKey('ui-parte-padrao')));
      await t.pumpAndSettle();
      expect((elementos()[0] as Map).keys, isNot(anyElement(startsWith('bola'))));
      // Esc volta ao dono, e aí o Delete vale
      await t.tap(find.byKey(const ValueKey('ui-parte-joystick-bola')));
      await t.pumpAndSettle();
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(find.widgetWithText(TituloPainel, 'Elemento'), findsOneWidget);
      await t.sendKeyEvent(LogicalKeyboardKey.delete);
      await t.pumpAndSettle();
      expect(elementos(), isEmpty);
      await fim(t);
    });

    testWidgets('vários: ctrl+clique, mover juntos, alinhar, retângulo, duplicar e apagar', (t) async {
      await abrir(t);
      ed.definirEstado('interface', jsonEncode([
        for (final (i, id) in ['a', 'b', 'c'].indexed) {'id': id, 'tipo': 'painel', 'x': 100 + i * 150, 'y': 100 + i * 20, 'w': 60, 'h': 40, 'estilo': {'cor': [9, 9, 9]}}
      ]));
      await t.tap(find.byKey(const ValueKey('modo-mapa')));
      await t.pumpAndSettle();
      await t.tap(find.byKey(const ValueKey('modo-ui')));
      await t.pumpAndSettle();
      List<num> xs() => [for (final e in elementos()) e['x'] as num];
      List<num> ys() => [for (final e in elementos()) e['y'] as num];
      Future<void> ctrl(Future<void> Function() f) async {
        await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
        await f();
        await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
        await t.pumpAndSettle();
      }

      await t.tapAt(centro(t, 0));
      await t.pumpAndSettle(const Duration(milliseconds: 400));
      await ctrl(() => t.tapAt(centro(t, 1)));
      expect(find.text('2 elementos'), findsOneWidget);
      // sem encaixe, arrastar um leva os dois
      await t.tap(find.byKey(const ValueKey('ui-encaixe')));
      await t.tap(find.byKey(const ValueKey('ui-ancora')));
      await t.pump(const Duration(milliseconds: 400));
      final k = pintor(t).vp.zoom;
      final g = await t.startGesture(centro(t, 0), kind: PointerDeviceKind.mouse);
      await g.moveBy(Offset(0, 25 * k));
      await g.moveBy(Offset(0, 25 * k));
      await g.up();
      await t.pumpAndSettle();
      expect(ys(), [150, 170, 140]);
      expect(find.text('2 elementos'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('ui-al-topo')));
      await t.pumpAndSettle();
      expect(ys(), [150, 150, 140]);
      // clicar num do grupo, sem arrastar, escolhe só ele
      await t.pump(const Duration(milliseconds: 400));
      await t.tapAt(centro(t, 0));
      await t.pumpAndSettle();
      expect(find.text('2 elementos'), findsNothing);
      expect(pintor(t).sel, [0]);

      // retângulo em volta dos três
      await t.pump(const Duration(milliseconds: 400));
      final o = t.getTopLeft(find.byKey(const ValueKey('ui-tela'))), vp = pintor(t).vp, og = pintor(t).origem;
      final m = await t.startGesture(o + vp.tela(og + const Offset(50, 50)), kind: PointerDeviceKind.mouse);
      await m.moveTo(o + vp.tela(og + const Offset(300, 200)));
      await m.moveTo(o + vp.tela(og + const Offset(600, 300)));
      await m.up();
      await t.pumpAndSettle();
      expect(find.text('3 elementos'), findsOneWidget);
      await ctrl(() => t.sendKeyEvent(LogicalKeyboardKey.keyD));
      expect(elementos(), hasLength(6));
      expect(find.text('3 elementos'), findsOneWidget);
      expect(xs().toSet(), {100, 250, 400, 116, 266, 416});
      await t.sendKeyEvent(LogicalKeyboardKey.delete);
      await t.pumpAndSettle();
      expect(xs(), [100, 250, 400]);
      await ctrl(() => t.sendKeyEvent(LogicalKeyboardKey.keyA));
      expect(find.text('3 elementos'), findsOneWidget);
      await fim(t);
    });

    testWidgets('+ e − mudam o zoom do modo UI, não o do mapa', (t) async {
      await abrir(t);
      final antes = pintor(t).vp.zoom;
      await t.tap(find.text('+').last);
      await t.pumpAndSettle();
      expect(pintor(t).vp.zoom, closeTo(antes * 1.25, 1e-6));
      expect(find.text('${(pintor(t).vp.zoom * 100).round()}%'), findsOneWidget);
      await t.tap(find.byKey(const ValueKey('enquadrar')));
      await t.pumpAndSettle();
      expect(pintor(t).vp.zoom, closeTo(antes, 1e-6));
      await fim(t);
    });

    testWidgets('lista: fechar o grupo e esconder pelo olho', (t) async {
      await abrir(t);
      await criar(t, 'botao');
      final filho = elementos()[0]['filhos'][0]['id'];
      await t.tap(find.byKey(const ValueKey('ui-el-botao')));
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('ui-el-$filho')), findsOneWidget);
      await t.tap(find.byKey(ValueKey('ui-olho-$filho')));
      await t.pumpAndSettle();
      expect(elementos()[0]['filhos'][0]['visivel'], isFalse);
      expect(elementos()[0].containsKey('visivel'), isFalse, reason: 'só o filho');
      await t.tap(find.byKey(ValueKey('ui-olho-$filho')));
      await t.pumpAndSettle();
      expect(elementos()[0]['filhos'][0].containsKey('visivel'), isFalse);
      await t.tap(find.byKey(const ValueKey('ui-abrir-botao')));
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('ui-el-$filho')), findsNothing);
      await t.tap(find.byKey(const ValueKey('ui-abrir-botao')));
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('ui-el-$filho')), findsOneWidget);
      await fim(t);
    });

    testWidgets('texto filho do botão, negrito, cadeado e atalhos', (t) async {
      await abrir(t);
      await criar(t, 'botao');
      expect(elementos()[0]['filhos'][0]['texto'], 'Botão');
      await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
      await t.sendKeyEvent(LogicalKeyboardKey.keyB);
      await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
      await t.pumpAndSettle();
      expect(elementos()[0]['filhos'][0]['fonte'], 'motor/padrao-normal.ttf');
      await t.sendKeyEvent(LogicalKeyboardKey.enter);
      await t.pumpAndSettle();
      expect(pintor(t).sel, [0, 0]);
      await t.sendKeyEvent(LogicalKeyboardKey.escape);
      await t.pumpAndSettle();
      expect(pintor(t).sel, [0]);

      await t.tap(find.byKey(const ValueKey('ui-cadeado-botao')));
      await t.pumpAndSettle();
      expect(estado()['editor'], {
        'travados_ui': ['botao']
      });
      await t.tapAt(centro(t, 0));
      await t.pumpAndSettle();
      expect(pintor(t).sel, isNull);
      await t.tap(find.byKey(const ValueKey('ui-el-botao')));
      await t.pumpAndSettle();
      expect(pintor(t).sel, [0], reason: 'pela lista continua a dar');
      await fim(t);
    });

    testWidgets('modo do texto e sombra que se desliga sem perder os valores', (t) async {
      await abrir(t);
      await criar(t, 'texto');
      await t.tap(find.byKey(const ValueKey('ui-modo-texto')));
      await t.pumpAndSettle();
      await t.tap(find.text('Quebra de linha').last);
      await t.pumpAndSettle();
      expect(elementos()[0]['modo'], 'quebrar');
      expect(elementos()[0]['w'], greaterThanOrEqualTo(60));
      final sombra = find.byKey(const ValueKey('ui-sombra'));
      for (final (liga, chaves) in [(true, false), (false, true), (true, false)]) {
        await t.ensureVisible(sombra);
        await t.pumpAndSettle();
        await t.tap(sombra);
        await t.pumpAndSettle();
        final s = elementos()[0]['estilo']['sombra'] as Map;
        expect((s['suave'], s.containsKey('ligado')), (10, chaves), reason: '$liga');
      }
      await fim(t);
    });

    testWidgets('cadeado no mapa', (t) async {
      t.view.physicalSize = const Size(1366, 768);
      t.view.devicePixelRatio = 1;
      addTearDown(t.view.reset);
      ed = EditorNativo.abrirBiblioteca(caminho: lib);
      final pai = ed.criar(300, 200), filho = ed.criar(330, 200);
      ed.definirPai(filho, pai);
      await t.pumpWidget(MaterialApp(home: TelaEditor(editor: ed)));
      await t.pumpAndSettle();
      await t.tap(find.byType(Draggable<int>).at(1));
      await t.pumpAndSettle();
      expect(find.byKey(ValueKey('cadeado-$filho')), findsNothing, reason: 'só quem tem filhos');
      expect(find.byKey(ValueKey('cadeado-$pai')), findsNothing, reason: 'só no escolhido');
      await t.tap(find.byType(Draggable<int>).first);
      await t.pumpAndSettle(const Duration(milliseconds: 400));
      await t.tap(find.byKey(ValueKey('cadeado-$pai')));
      await t.pumpAndSettle();
      expect(estado()['editor'], {
        'travados': [pai]
      });
      expect(find.byIcon(Icons.lock), findsOneWidget);
      await t.tap(find.byKey(ValueKey('cadeado-$pai')));
      await t.pumpAndSettle();
      expect(estado().containsKey('editor'), isFalse);
      await fim(t);
    });
  }, skip: lib == null ? 'precisa de EDITOR_FFI_LIB' : false);
}
