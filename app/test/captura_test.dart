import 'dart:convert';
// Gera imagens das telas do editor (só quando CAPTURA=1; o CI publica como artefato). Não compara nada.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';
import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/blocos.dart';
import 'package:motor_editor_app/dados_do_app.dart';
import 'package:motor_editor_app/exportar.dart';
import 'package:motor_editor_app/ffi.dart';
import 'package:motor_editor_app/main.dart';
import 'package:motor_editor_app/nivel.dart';
import 'package:motor_editor_app/modelos_projeto.dart';
import 'package:motor_editor_app/paisagem.dart';
import 'package:motor_editor_app/tema.dart';
import 'package:motor_editor_app/tema_blocos.dart';
import 'package:motor_editor_app/tela_inicial.dart' show criarDeModelo, criarExemplo;

Future<void> _fonte(String familia, List<String> arquivos) async {
  final l = FontLoader(familia);
  var tem = false;
  for (final a in arquivos) {
    final f = File(a);
    if (!f.existsSync()) continue;
    tem = true;
    l.addFont(Future.value(ByteData.sublistView(f.readAsBytesSync())));
  }
  if (tem) await l.load();
}

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];
  final ligado = Platform.environment['CAPTURA'] == '1';

  testWidgets('capturas das telas', (t) async {
    final raiz = Platform.environment['FLUTTER_ROOT'] ?? '';
    const sistema = '/usr/share/fonts/truetype';
    await t.runAsync(() async {
      await _fonte('Roboto', [
        for (final p in ['Regular', 'Medium', 'Bold']) '$raiz/bin/cache/artifacts/material_fonts/Roboto-$p.ttf',
      ]);
      await _fonte('MaterialIcons', ['$raiz/bin/cache/artifacts/material_fonts/MaterialIcons-Regular.otf']);
      await _fonte('VeyraTexto', ['fonts/LiberationSans-Bold.ttf']);
      await _fonte('VeyraTextoNormal', ['fonts/LiberationSans-Regular.ttf']);
      await _fonte('Consolas', ['$sistema/dejavu/DejaVuSansMono.ttf', '$sistema/dejavu/DejaVuSansMono-Bold.ttf']);
    });

    t.view.physicalSize = const Size(1366, 768);
    t.view.devicePixelRatio = 1;
    addTearDown(t.view.reset);
    final tmp = Directory.systemTemp.createTempSync('editor_cap_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final cfg = '${tmp.path}/recentes.json';

    Future<void> foto(String nome) async {
      await t.pump(const Duration(milliseconds: 400));
      await expectLater(find.byType(MaterialApp), matchesGoldenFile('capturas/$nome.png'));
    }

    await t.pumpWidget(MaterialApp(
      debugShowCheckedModeBanner: false,
      home: Paisagem(inicio: 1.35, passaro: (_, s) => (0.5, 0.36, s.height * 0.42)),
    ));
    await foto('0-abertura');
    final pre = EditorNativo.abrirBiblioteca(caminho: lib);
    pre.recentesConfig(cfg);
    pre.projetoCriar(tmp.path, 'Floresta');
    pre.liberar();
    await t.pumpWidget(EditorApp(arquivoRecentes: cfg, caminhoBiblioteca: lib));
    await t.pump();
    await foto('1-inicial');
    await t.tap(find.byKey(const ValueKey('inicio-novo')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('modelo-plataforma')));
    await t.pump();
    await foto('1b-novo');
    await t.tap(find.byKey(const ValueKey('inicio-aparencia')));
    await t.pump();
    await foto('1c-aparencia');
    await t.tap(find.byKey(const ValueKey('inicio-projetos')));
    await t.pump();

    await t.tap(find.text('Floresta'));
    await t.pump();
    await t.tap(find.text('Abrir'));
    await t.pump();
    await t.pump();
    await foto('2-projeto-vazio');

    for (var i = 0; i < 3; i++) {
      await t.tap(find.byKey(const ValueKey('criar')));
      await t.pumpAndSettle();
      if (i == 2) await foto('3-criar-objeto');
      await t.tap(find.byKey(ValueKey('opcao-${['inimigo', 'jogador', 'chao'][i]}')));
      await t.pumpAndSettle();
    }
    await foto('4-objeto-selecionado');
    // o centro do inspetor, medido antes de rolar (o título sai da lista quando some)
    final inspetor = t.getCenter(find.ancestor(of: find.text('Posição e tamanho'), matching: find.byType(Scrollable)).first);
    final recurso = find.byKey(const ValueKey('adicionar-recurso'));
    for (var i = 0; i < 6 && recurso.hitTestable().evaluate().isEmpty; i++) {
      await t.dragFrom(inspetor, const Offset(0, -150));
      await t.pumpAndSettle();
    }
    await t.tap(recurso);
    await t.pumpAndSettle();
    await foto('4b-adicionar-recurso');
    await t.tapAt(const Offset(10, 700));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pump();
    await foto('4c-arquivos');
    await t.tap(find.byKey(const ValueKey('script-novo')));
    await t.pumpAndSettle();
    await t.tap(find.text('Em Lua').last);
    await t.pumpAndSettle();
    await t.enterText(find.byType(TextField).last, 'heroi');
    await t.tap(find.text('OK'));
    await t.pumpAndSettle();
    await foto('4d-script');
    await t.enterText(find.byKey(const ValueKey('texto-script')), 'function a_cada_passo(e, dt)\n  e:so');
    await t.pump();
    await foto('4e-script-sugestoes');

    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    ed.abrir('test/cena-jogo.json');
    final tela = TelaEditor(key: UniqueKey(), editor: ed);
    await t.pumpWidget(ValueListenableBuilder<Paleta>(
      valueListenable: temaAtual,
      builder: (_, __, ___) => MaterialApp(theme: temaEditor(), home: tela),
    ));
    await t.pump();
    await t.tap(find.text('bloco_a'));
    await foto('5-cena-exemplo');
    await t.tap(find.byKey(const ValueKey('menu')));
    await t.pumpAndSettle();
    await foto('5b-menu');
    await t.tapAt(const Offset(1000, 600));
    await t.pumpAndSettle();
    await t.tap(find.text('espada'));
    await t.pumpAndSettle();
    ed.definirComponente(12, 'Ritmo', '{"valor": 0.5}');
    await t.tap(find.text('bloco_a'));
    await t.pumpAndSettle();
    await t.tap(find.text('espada'));
    await t.pumpAndSettle();
    await foto('5c-filho');
    await t.tap(find.text('bloco_a'));
    await t.pumpAndSettle();
    for (final p in paletas.skip(1)) {
      trocarTema(p);
      // O tema e, depois dele, a cor dos textos mudam em animações seguidas.
      for (var i = 0; i < 4; i++) {
        await t.pump(const Duration(milliseconds: 300));
      }
      await foto('6-tema-${p.id}');
    }
    trocarTema(paletas.first);

    // Modo UI
    await t.tap(find.byKey(const ValueKey('modo-ui')));
    await t.pumpAndSettle();
    await foto('7-ui-vazia');
    await t.tap(find.byKey(const ValueKey('ui-criar')));
    await t.pumpAndSettle();
    await foto('7b-ui-criar');
    await t.tapAt(const Offset(5, 760));
    await t.pumpAndSettle();
    for (final tipo in ['joystick', 'analogico', 'texto', 'barra', 'slider', 'alternar', 'botao']) {
      await t.tap(find.byKey(const ValueKey('ui-criar')));
      await t.pumpAndSettle();
      await t.ensureVisible(find.byKey(ValueKey('opcao-$tipo')));
      await t.tap(find.byKey(ValueKey('opcao-$tipo')));
      await t.pumpAndSettle();
      // espalha os que nascem no meio
      final n = ['texto', 'barra', 'slider', 'alternar'].indexOf(tipo);
      if (n >= 0) {
        for (var i = 0; i < 9 + n * 4; i++) {
          await t.sendKeyDownEvent(LogicalKeyboardKey.shiftLeft);
          await t.sendKeyEvent(LogicalKeyboardKey.arrowUp);
          await t.sendKeyUpEvent(LogicalKeyboardKey.shiftLeft);
        }
        await t.pump();
      }
    }
    await foto('8-ui-botao');
    await t.tap(find.byKey(const ValueKey('ui-nova')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('ui-campo-nome')), 'Loja');
    await t.tap(find.text('Criar'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ui-criar')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('opcao-coluna')));
    await t.tap(find.byKey(const ValueKey('opcao-coluna')));
    await t.pumpAndSettle();
    await foto('9-ui-loja');
    await t.sendKeyEvent(LogicalKeyboardKey.escape);
    await t.pump();
    await foto('9b-ui-interface');

    await t.tap(find.byKey(const ValueKey('ui-aba-@base')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ui-parte-slider-bola')));
    await t.pumpAndSettle();
    await foto('7y-ui-parte');
    await t.tap(find.byKey(const ValueKey('ui-el-botao')));
    await t.pumpAndSettle();
    await t.sendKeyDownEvent(LogicalKeyboardKey.controlLeft);
    await t.sendKeyEvent(LogicalKeyboardKey.keyA);
    await t.sendKeyUpEvent(LogicalKeyboardKey.controlLeft);
    await t.pumpAndSettle();
    await foto('7x-ui-varios');
    await t.tap(find.byKey(const ValueKey('ui-el-botao')));
    await t.pumpAndSettle();
    await foto('7z-ui-inspetor');

    // Blocos
    Bloco b(String t, [Map<String, dynamic> campos = const {}, List<Bloco>? corpo, List<Bloco>? senao]) =>
        {...novoBloco(t), ...campos, if (corpo != null) 'corpo': <dynamic>[...corpo], if (senao != null) 'senao': <dynamic>[...senao]};
    Bloco va(String onde, String n) => {'v': 'var', 'onde': onde, 'n': n};
    final comBlocos = EditorNativo.abrirBiblioteca(caminho: lib);
    comBlocos.projetoCriar(tmp.path, 'Machado');
    comBlocos.definirEstado('vars', '{"energia": 100, "madeira": 0}');
    comBlocos.criarScript('machado.luau', gravarBlocos([
      b('botao', {'id': 'atacar', 'como': 'segurou'}, [
        b('se', {'c': {'v': 'cmp', 'op': '>', 'a': va('jogo', 'energia'), 'b': 10}}, [
          b('var_somar', {'v': -10, 'n': va('jogo', 'energia')}),
          b('aos_poucos', {'v': 1.6, 's': 0.15}),
          b('usar', {'n': 'dar dano', 'v': {'v': 'conta', 'op': '+', 'a': 5, 'b': {'v': 'conta', 'op': '*', 'a': 2, 'b': {'v': 'conta', 'op': '-', 'a': va('jogo', 'madeira'), 'b': 1}}}}),
          b('aos_poucos', {'v': 1, 's': 0.5, 'c': 'elastico', 'e': false}),
        ], [b('texto_ui', {'id': 'dica', 'v': 'Sem energia!'})]),
      ]),
      b('definir', {'n': 'dar dano'}, [b('cor'), b('esperar', {'s': 0.2}), b('sair')]),
    ]));
    comBlocos.definirEstado('dados', '{"mochila": []}');
    comBlocos.criarScript('lobo.luau', gravarBlocos([
      b('quadro', {}, [
        b('guardar', {'o': {'o': 'perto', 'f': 'jogador', 'd': 120}, 'g': {'onde': 'local', 'n': 'alvo'}}),
        b('se', {'c': {'v': 'existe', 'o': {'o': 'var', 'onde': 'local', 'n': 'alvo'}}}, [
          b('seguir', {'o': {'o': 'var', 'onde': 'local', 'n': 'alvo'}, 'v': 55, 'd': 6}),
        ], [b('parado')]),
      ]),
      b('tela', {}, [
        b('se', {'c': {'v': 'cmp', 'op': '<', 'a': {'v': 'contar', 'f': 'lobo'}, 'b': 5}}, [
          b('particulas', {'n': 'fumaca', 'q': 22, 'c': '#8899AA'}),
          b('ir', {'x': {'v': 'toque', 'q': 'x'}, 'y': {'v': 'sorteio', 'a': 110, 'b': 370}, 's': 0.7}),
          b('lista_por', {'v': 'pele', 'n': 'mochila'}),
        ]),
      ]),
    ]));
    comBlocos.criarScript('ana.luau', gravarBlocos([
      b('tocar', {'quem': 'jogador'}, [
        b('falar', {'v': 'Que bom que você veio!'}),
        b('perguntar', {'v': 'Quer entrar na caverna?', 'a': 'Quero!', 'b': 'Agora não'}, [
          b('lista_por', {'v': 'lanterna', 'n': 'mochila'}),
          b('particulas', {'n': 'confete'}),
          b('tremer'),
          b('cena', {'n': 'caverna', 'f': 'circulo'}),
        ], [
          b('se', {'c': {'v': 'lista_tem', 'n': 'mochila', 'a': 'chave'}}, [
            b('falar', {'v': {'v': 'juntar', 'a': 'Itens na mochila: ', 'b': {'v': 'lista_tam', 'n': 'mochila'}}}),
          ]),
        ]),
      ]),
    ]));
    await t.pumpWidget(ValueListenableBuilder<Paleta>(
      valueListenable: temaAtual,
      builder: (_, __, ___) => MaterialApp(theme: temaEditor(), home: TelaEditor(key: const ValueKey('com-blocos'), editor: comBlocos)),
    ));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('script-machado.luau')));
    await t.pumpAndSettle();
    await foto('8-blocos');
    await t.tap(find.byKey(const ValueKey('b0.corpo.0.corpo.2.v')));
    await t.pumpAndSettle();
    await foto('8b-blocos-valor');
    await t.tapAt(const Offset(1360, 760));
    await t.pumpAndSettle();
    trocarTema(paletas.firstWhere((p) => p.id == 'claro'));
    await foto('8c-blocos-claro');
    trocarTema(paletas.first);
    await t.tap(find.byKey(const ValueKey('script-ana.luau')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('cat-camera')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('cat-camera')));
    await t.pumpAndSettle();
    await foto('8d-blocos-conversa');
    // Pílulas, variável de objeto e os outros estilos
    await t.tap(find.byKey(const ValueKey('script-lobo.luau')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('tipo-logico')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('tipo-logico')));
    await t.pumpAndSettle();
    await foto('9-pilulas');
    await t.tap(find.byKey(const ValueKey('cat-variaveis')));
    await t.pumpAndSettle();
    await foto('9e-variaveis');
    await t.tap(find.byKey(const ValueKey('tipo-logico')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('pilula-tecla')));
    await t.pumpAndSettle();
    await foto('9b-pilula-escolhida');
    await t.tap(find.byKey(const ValueKey('pilula-tecla')));
    temaBlocos.value = const TemaBlocos(estilo: EstiloBlocos.colorido);
    await t.pumpAndSettle();
    await foto('9c-colorido');
    temaBlocos.value = const TemaBlocos(estilo: EstiloBlocos.claro);
    await t.tap(find.byKey(const ValueKey('blocos-menu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Aparência dos blocos…'));
    await t.pumpAndSettle();
    await foto('9d-aparencia');
    temaBlocos.value = const TemaBlocos();
    await t.tapAt(const Offset(4, 4));
    await t.pumpAndSettle();
    // Blocos do mapa e modelos
    late final EditorNativo mundo;
    await t.runAsync(() async {
      mundo = EditorNativo.abrirBiblioteca(caminho: lib);
      await criarDeModelo(mundo, tmp.path, 'Mundo', modelosDeProjeto.firstWhere((m) => m.id == 'mundo'));
      mundo.modeloGravar(1, 'ilha');
    });
    await t.pumpWidget(ValueListenableBuilder<Paleta>(
      valueListenable: temaAtual,
      builder: (_, __, ___) => MaterialApp(theme: temaEditor(), home: TelaEditor(key: const ValueKey('mundo'), editor: mundo)),
    ));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('script-mundo.luau')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('cat-mapa')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('cat-mapa')));
    await t.pumpAndSettle();
    await foto('9g-mundo');
    late final EditorNativo guarda;
    await t.runAsync(() async {
      guarda = EditorNativo.abrirBiblioteca(caminho: lib);
      await criarDeModelo(guarda, tmp.path, 'Guarda', modelosDeProjeto.firstWhere((m) => m.id == 'guarda'));
    });
    await t.pumpWidget(ValueListenableBuilder<Paleta>(
      valueListenable: temaAtual,
      builder: (_, __, ___) => MaterialApp(theme: temaEditor(), home: TelaEditor(key: const ValueKey('guarda'), editor: guarda)),
    ));
    await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 400)));
    await t.pumpAndSettle();
    await t.tap(find.text('lanterna').first);
    await t.pumpAndSettle(const Duration(milliseconds: 400));
    await foto('37-guarda-familia');
    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('script-partida.luau')));
    await t.pumpAndSettle();
    await foto('38-guarda-blocos');
    await t.tap(find.byKey(const ValueKey('menu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Línguas…'));
    await t.pumpAndSettle();
    await foto('39-linguas');
    await t.tap(find.byKey(const ValueKey('config-rankings')));
    await t.pumpAndSettle();
    await t.enterText(find.byKey(const ValueKey('ranking-novo')), 'Recorde');
    await t.tap(find.byKey(const ValueKey('ranking-criar')));
    await t.pumpAndSettle();
    await foto('40-rankings');
    expect(t.takeException(), isNull);
    await t.tap(find.byKey(const ValueKey('fechar-config')));
    await t.pumpAndSettle();
    // Jogo de exemplo
    late final EditorNativo exemplo;
    await t.runAsync(() async {
      exemplo = EditorNativo.abrirBiblioteca(caminho: lib);
      await criarExemplo(exemplo, tmp.path, 'Exemplo');
      exemplo.validar();
      exemplo.exportar('${tmp.path}/pacote-exemplo');
    });
    expect(File('${tmp.path}/pacote-exemplo/cenas/caverna.json').existsSync(), isTrue);
    await t.pumpWidget(ValueListenableBuilder<Paleta>(
      valueListenable: temaAtual,
      builder: (_, __, ___) => MaterialApp(theme: temaEditor(), home: TelaEditor(key: const ValueKey('exemplo'), editor: exemplo)),
    ));
    // As imagens abrem fora do relógio do teste.
    for (var i = 0; i < 8; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump();
    }
    await foto('9e-exemplo');
    exemplo.definirEstado('camadas', jsonEncode([
      {'id': 'céu', 'fator': 0, 'itens': [{'x': -10000, 'y': -10000, 'w': 40000, 'h': 40000, 'cor': [70, 110, 80]}]},
      {'id': 'montanhas', 'fator': 0.3},
      {'id': 'folhas', 'fator': 1.4, 'opacidade': 0.6, 'frente': true},
    ]));
    final ana = exemplo.itensDocumento().id(exemplo.nomesDocumento().indexOf('ana'));
    exemplo.definirComponente(ana, 'Camada', '{"nome": "folhas"}');
    await t.tap(find.byKey(const ValueKey('aba-camadas')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('camada-olho-montanhas')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('camada-abrir-folhas')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('camada-folhas')));
    await t.pumpAndSettle();
    await foto('9h-camadas');
    await t.tap(find.byKey(const ValueKey('aba-objetos')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('menu')));
    await t.pumpAndSettle();
    await t.tap(find.text('Armas…'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('nova-espingarda')));
    await t.pumpAndSettle();
    await foto('9f-menus');
    await t.ensureVisible(find.byKey(const ValueKey('arma-imagem')));
    await t.tap(find.byKey(const ValueKey('arma-imagem')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('asset-sprites/pedra.png')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('apagar-arma')));
    await t.pumpAndSettle();
    expect(exemplo.estadoJson(), contains('na_mao'));
    await foto('9j-arma-na-mao');
    // Noite com luzes e neon, e o modo simples.
    await t.tapAt(const Offset(5, 760));
    await t.pumpAndSettle();
    exemplo.definirEstado('camadas', '');
    exemplo.removerComponente(ana, 'Camada');
    exemplo.definirComponente(ana, 'Luz', '{"raio": 170, "cor": [255, 190, 110], "forca": 1.2}');
    final q = exemplo.itensDocumento();
    final neon = exemplo.criar(q.x(q.n > 1 ? 1 : 0) + 120, 180);
    exemplo.definirComponente(neon, 'Aparencia', '{"imagem": "motor/circulo.png", "cor": [120, 230, 255]}');
    exemplo.definirComponente(neon, 'Brilho', '{"cor": [80, 210, 255], "tamanho": 18}');
    // O mesmo editor: fechar a tela libera a biblioteca. Ligar o escuro faz o mapa reler tudo.
    await t.ensureVisible(find.byKey(const ValueKey('cena-escura')));
    await t.tap(find.byKey(const ValueKey('cena-escura')));
    for (var i = 0; i < 6; i++) {
      await t.runAsync(() => Future<void>.delayed(const Duration(milliseconds: 200)));
      await t.pump();
    }
    await foto('35-cena');
    await t.tap(find.text('ana').first);
    await t.pumpAndSettle();
    await foto('32-completo');
    await t.tap(find.byKey(const ValueKey('nivel')));
    await t.pumpAndSettle();
    await foto('31-simples');
    await t.tapAt(const Offset(500, 740));
    await t.pumpAndSettle();
    await foto('30-noite');
    await t.tap(find.byKey(const ValueKey('aba-arquivos')));
    await t.pumpAndSettle();
    final script = find.byWidgetPredicate((w) => w.key is ValueKey && '${(w.key as ValueKey).value}'.startsWith('script-') && '${(w.key as ValueKey).value}'.endsWith('.luau'));
    await t.tap(script.first);
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('cat-objeto')));
    await t.pumpAndSettle();
    await foto('34-blocos-simples');
    await t.ensureVisible(find.byKey(const ValueKey('cat-interface')));
    await t.tap(find.byKey(const ValueKey('cat-interface')));
    await t.pumpAndSettle();
    await foto('34b-blocos-interface');
    final app = DadosDoApp(idJogo: 'x', pacote: 'com.veyra.aventura', nome: 'Aventura', versao: '1.0', codigo: 1);
    showDialog<void>(context: t.element(find.byKey(const ValueKey('modo-ui'))), builder: (_) => DialogoApk(dados: app, assinaturas: Assinaturas('${tmp.path}/a')));
    await t.pumpAndSettle();
    await foto('36-exportar-android');
    await t.tap(find.text('Cancelar'));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('modo-ui')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('ui-criar')));
    await t.pumpAndSettle();
    await t.tap(find.byKey(const ValueKey('opcao-botao')));
    await t.pumpAndSettle();
    await t.ensureVisible(find.byKey(const ValueKey('neon-ui')));
    await t.pump();
    await t.tap(find.byKey(const ValueKey('neon-ui')));
    await t.pumpAndSettle();
    await foto('33-ui-simples');
    modoCompleto.value = true;
  }, skip: !ligado);
}
