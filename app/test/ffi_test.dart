// Testa a ligação Dart <-> Rust com a biblioteca real (EDITOR_FFI_LIB aponta para libeditor_ffi.so).
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ffi.dart';

void main() {
  final lib = Platform.environment['EDITOR_FFI_LIB'];

  test('abrir, selecionar, editar, salvar e reabrir pela FFI real', () {
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    addTearDown(ed.liberar);
    final tmp = Directory.systemTemp.createTempSync('editor_ffi_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    ed.abrir('test/cena-jogo.json');
    final q = ed.itensDocumento();
    expect(q.n, 12);
    final nomes = ed.nomesDocumento();
    expect(nomes.length, 12);
    expect(nomes.first, 'bloco_a');
    ed.nome(1, 'caixa ção');
    expect(ed.nomesDocumento().first, 'caixa ção');
    // bloco_a tem centro (200, 330) e 60x40: o retângulo desenhado começa em (170, 310)
    expect([q.x(0), q.y(0), q.w(0), q.h(0)], [170, 310, 60, 40]);
    final id = ed.escolher(210, 340);
    expect(id, 1);
    expect(ed.escolher(1, 1), isNull);

    ed.mover(1, 250, 300);
    ed.cor(1, 255, 0, 10);
    ed.tamanho(1, 70, 50);
    ed.velocidade(1, 5, -5);
    expect(ed.alterado, isTrue);
    ed.validar();

    ed.exportar('${tmp.path}/jogo');
    expect(File('${tmp.path}/jogo/cena.json').existsSync(), isTrue);
    expect(Directory('${tmp.path}/jogo/assets').existsSync(), isTrue);

    final saida = '${tmp.path}/cena.json';
    ed.salvar(saida);
    expect(ed.alterado, isFalse);

    final ed2 = EditorNativo.abrirBiblioteca(caminho: lib);
    addTearDown(ed2.liberar);
    ed2.abrir(saida);
    final p = ed2.propriedades(1);
    expect([p.x, p.y, p.w, p.h, p.r, p.g, p.b, p.vx, p.vy], [250, 300, 70, 50, 255, 0, 10, 5, -5]);
  });

  test('prévia usa o runtime real e a edição é recusada com mensagem legível', () {
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    addTearDown(ed.liberar);
    final id = ed.criar(10, 20);
    ed.velocidade(id, 60, 0);
    ed.previaIniciar();
    expect(ed.previaAtiva, isTrue);
    for (var i = 0; i < 30; i++) {
      ed.previaAvancar(1 / 30);
    }
    final q = ed.itensPrevia();
    expect(q.n, 1);
    // posição = centro: centro x 70 com largura 20 => esquerda 60; no documento, centro 10 => esquerda 0
    expect(q.x(0), closeTo(60, 1.5));
    expect(ed.itensDocumento().x(0), 0);
    ed.previaParar();
    expect(ed.previaAtiva, isFalse);

    expect(() => ed.abrir('/nao/existe.json'), throwsA(isA<ErroEditor>()));
    expect(() => ed.apagar(999), throwsA(isA<ErroEditor>().having((e) => e.mensagem, 'mensagem', isNotEmpty)));
  });

  test('projeto: criar, editar, salvar na cena inicial, fechar, reabrir e recentes', () {
    final tmp = Directory.systemTemp.createTempSync('editor_proj_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    addTearDown(ed.liberar);
    ed.recentesConfig('${tmp.path}/cfg/recentes.json');
    expect(ed.recentes(), isEmpty);
    expect(ed.projetoAtivo, isFalse);

    ed.projetoCriar(tmp.path, 'MeuProjeto');
    expect(ed.projetoAtivo, isTrue);
    expect(ed.projetoTexto(0), 'MeuProjeto');
    expect(ed.projetoTexto(2), 'principal');
    expect(ed.projetoTexto(3), endsWith('principal.json'));
    expect(File('${tmp.path}/MeuProjeto/projeto.json').existsSync(), isTrue);
    expect(Directory('${tmp.path}/MeuProjeto/assets').existsSync(), isTrue);
    expect(File('${tmp.path}/MeuProjeto/cenas/principal.json').existsSync(), isTrue);

    ed.criar(100, 80);
    expect(ed.alterado, isTrue);
    ed.salvar();
    expect(ed.alterado, isFalse);

    ed.projetoFechar();
    expect(ed.projetoAtivo, isFalse);
    expect(ed.itensDocumento().n, 0);
    ed.projetoAbrir(ed.recentes().first.caminho);
    expect(ed.itensDocumento().n, 1);

    final r = ed.recentes();
    expect(r.length, 1);
    expect(r.first.nome, 'MeuProjeto');
    expect(r.first.existe, isTrue);

    expect(() => ed.projetoCriar(tmp.path, 'a/b'), throwsA(isA<ErroEditor>()));
    expect(() => ed.projetoAbrir('${tmp.path}/nao_existe'), throwsA(isA<ErroEditor>()));
    expect(ed.projetoAtivo, isTrue, reason: 'falha ao abrir não derruba o projeto aberto');
  });

  test('cenas do projeto pela FFI real: criar, trocar com pendência, renomear, excluir, inicial', () {
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    addTearDown(ed.liberar);
    final tmp = Directory.systemTemp.createTempSync('editor_cenas_');
    addTearDown(() => tmp.deleteSync(recursive: true));

    ed.projetoCriar(tmp.path, 'Jogo');
    expect(ed.cenas().map((c) => c.nome), ['principal']);
    expect(ed.cenaAtual, 'principal');
    ed.cenaCriar('menu');
    ed.cenaAbrir('principal');
    ed.criar(10, 10);
    expect(() => ed.cenaAbrir('menu'), throwsA(isA<ErroEditor>()), reason: 'há alterações pendentes');
    expect(ed.cenaAtual, 'principal');
    expect(ed.alterado, isTrue);
    ed.cenaAbrir('menu', forcar: true);
    expect(ed.cenaAtual, 'menu');
    expect(ed.alterado, isFalse);
    expect(ed.itensDocumento().n, 0);

    expect(() => ed.cenaCriar('../fora'), throwsA(isA<ErroEditor>()));
    expect(() => ed.cenaExcluir('principal'), throwsA(isA<ErroEditor>()), reason: 'inicial');
    expect(() => ed.cenaExcluir('menu'), throwsA(isA<ErroEditor>()), reason: 'aberta');
    ed.cenaRenomear('principal', 'inicio');
    expect(ed.projetoTexto(2), 'inicio');
    ed.cenaDefinirInicial('menu');
    ed.cenaExcluir('inicio');
    final c = ed.cenas();
    expect(c.length, 1);
    expect([c.first.nome, c.first.inicial, c.first.aberta], ['menu', true, true]);
  });

  test('sprite: importar PNG, definir, editar e desfazer pela FFI real', () {
    final tmp = Directory.systemTemp.createTempSync('editor_sprite_');
    addTearDown(() => tmp.deleteSync(recursive: true));
    final png = File('${tmp.path}/heroi.png')
      ..writeAsBytesSync([
        137, 80, 78, 71, 13, 10, 26, 10, 0, 0, 0, 13, 73, 72, 68, 82, // assinatura + IHDR
        0, 0, 0, 32, 0, 0, 0, 48, 8, 6, 0, 0, 0, 0, 0, 0, 0, // 32x48, RGBA 8 bits
      ]);
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    addTearDown(ed.liberar);
    ed.projetoCriar(tmp.path, 'Jogo');
    final id = ed.criar(100, 200);
    expect(ed.sprite(id), isNull);
    expect(ed.assets(), isEmpty);

    expect(ed.importarAsset(png.path), 'heroi.png');
    expect(ed.assets(), ['heroi.png']);
    expect(() => ed.importarAsset(png.path), throwsA(isA<ErroEditor>()));
    expect(() => ed.spriteDefinir(id, '../heroi.png'), throwsA(isA<ErroEditor>()));

    ed.spriteDefinir(id, 'heroi.png');
    var sp = ed.sprite(id)!;
    expect([sp.arquivo, sp.origemX, sp.origemY, sp.flipX, sp.flipY, sp.escala], ['heroi.png', 0.5, 0.5, false, false, 1.0]);
    expect(ed.itensDocumento().w(0), 32);
    ed.spriteEscala(id, 2);
    ed.spriteOrigem(id, 0.5, 1);
    ed.spriteFlip(id, true, false);
    sp = ed.sprite(id)!;
    expect([sp.origemY, sp.flipX, sp.escala], [1.0, true, 2.0]);
    expect(() => ed.spriteEscala(id, 0), throwsA(isA<ErroEditor>()));

    ed.desfazer(); // flip
    expect(ed.sprite(id)!.flipX, isFalse);

    ed.spriteRemover(id);
    expect(ed.sprite(id), isNull);
  });

  test('modo avançado pela FFI real: componentes, estado e recusas', () {
    final ed = EditorNativo.abrirBiblioteca(caminho: lib);
    addTearDown(ed.liberar);
    ed.abrir('test/cena-jogo.json');
    expect(ed.componentesJson(1), isNot(contains('Transform')));
    ed.definirComponente(1, 'Etiquetas', '["jogador"]');
    expect(ed.componentesJson(1), contains('jogador'));
    expect(() => ed.definirComponente(1, 'Etiquetas', '{quebrado'), throwsA(isA<ErroEditor>()));
    expect(() => ed.definirComponente(1, 'Transform', '{}'), throwsA(isA<ErroEditor>()));
    ed.removerComponente(1, 'Etiquetas');
    ed.definirEstado('vars', '{"pontos": 0}');
    expect(ed.estadoJson(), contains('pontos'));
    ed.definirEstado('vars', '');
    expect(ed.estadoJson(), isNot(contains('pontos')));
    expect(() => ed.scripts(), throwsA(isA<ErroEditor>()), reason: 'sem projeto');
  });
}
