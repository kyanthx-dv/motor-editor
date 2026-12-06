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
}
