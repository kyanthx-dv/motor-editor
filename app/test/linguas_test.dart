import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/blocos.dart';
import 'package:motor_editor_app/linguas.dart';
import 'package:motor_editor_app/rankings.dart';

void main() {
  test('acha os textos de uma cena, e nunca o nome dos objetos', () {
    final cena = {
      'estado': {
        'menus': {'telas': {'a': {'titulo': 'Meu jogo', 'botoes': [{'texto': 'Jogar', 'acao': 'jogar'}]}}},
        'interface': [{'id': 'x', 'texto': '{moedas}'}, {'id': 'y', 'texto': 'Moedas: {moedas}'}],
        'itens': {'chave': {'nome': 'Chave', 'icone': 'a.png'}},
      },
      'entidades': [{'nome': 'porta', 'Texto': {'texto': 'Olá'}}],
    };
    expect(textosDaCena(cena).toSet(), {'Meu jogo', 'Jogar', 'Moedas: {moedas}', 'Chave', 'Olá'});
  });

  test('acha os textos dos scripts, escritos à mão ou feitos com blocos', () {
    const lua = '''
-- falar("comentário", "não")
quando('comecar', function(e)
  falar("Ana", 'Oi!\\nTudo?') -- "nem este"
  local r = perguntar("Ana", "Quer " .. n .. " moedas?", "Sim", "Não")
  e:mudar_ui("placar", "texto", "Vamos!")
  e:mudar_ui("placar", "cor", "vermelho")
  e:criar{forma = "circulo", nome = "bola", texto = "Pow"}
  e:objeto("porta"):escrever(traduzir("Vidas: ") .. jogo.vidas)
  tocar("moeda")
end)''';
    expect(textosDoScript(lua).toSet(), {'Ana', 'Oi!\nTudo?', 'Sim', 'Não', 'Vamos!', 'Pow', 'Vidas: '});

    final blocos = [
      {
        't': 'comecar',
        'corpo': [
          {...novoBloco('falar'), 'q': 'Rui', 'v': {'v': 'juntar', 'a': 'Tens ', 'b': {'v': 'juntar', 'a': 3, 'b': ' vidas'}}},
        ],
      },
    ].cast<Map<String, dynamic>>();
    final g = gravarBlocos(blocos);
    expect(g, contains('traduzir("Tens ") .. tostring(3) .. traduzir(" vidas")'));
    expect(textosDoScript(g).toSet(), {'Rui', 'Tens ', ' vidas'});
  });

  test('grava, lê, copia os que faltam e cola de volta', () {
    final d = Directory.systemTemp.createTempSync('linguas_');
    final t = Traducoes.ler(d.path);
    t.gravar(d.path);
    expect(Traducoes.arquivo(d.path).existsSync(), isFalse);

    final jogo = {'Jogar', 'Vidas: ', 'a = b', 'duas\nlinhas'};
    t.por('Jogar', 'en', 'Play');
    expect(t.lista(jogo, 'en'), 'Vidas: = \na = b = \nduas\\nlinhas = ');
    expect(t.colar('Vidas: = Lives:\na = b = c = d\nduas\\nlinhas = two\\nlines\nnão existe = x\nJogar =', jogo, 'en'), 3);
    expect(t.de('Vidas: ', 'en'), 'Lives: ');
    expect(t.de('a = b', 'en'), 'c = d');
    expect(t.de('duas\nlinhas', 'en'), 'two\nlines');
    t.gravar(d.path);
    expect(Traducoes.ler(d.path).textos, t.textos);
    for (final x in jogo) {
      t.por(x, 'en', ' ');
    }
    t.gravar(d.path);
    expect(Traducoes.arquivo(d.path).existsSync(), isFalse);

    Traducoes.arquivo(d.path).writeAsStringSync('{estragado');
    expect(() => Traducoes.ler(d.path), throwsA(isA<FileSystemException>()));
    d.deleteSync(recursive: true);
  });

  test('avisa quando a tradução perde uma variável', () {
    expect(variaveisDiferentes('Moedas: {moedas}', 'Coins: {moedas}'), '');
    expect(variaveisDiferentes('Moedas: {moedas}', 'Coins: {coins}'), 'falta {moedas}; {coins} não existe');
  });

  test('rankings do projeto', () {
    final d = Directory.systemTemp.createTempSync('rankings_');
    expect(lerRankings(d.path), isEmpty);
    expect(garantirRanking(d.path, 'Recorde'), isTrue);
    gravarRankings(d.path, {...lerRankings(d.path), 'Tempo': false});
    expect(lerRankings(d.path), {'Recorde': true, 'Tempo': false});
    for (var i = 0; i < 12; i++) {
      garantirRanking(d.path, 'r$i');
    }
    expect(lerRankings(d.path).length, maxRankings);
    expect(garantirRanking(d.path, 'mais'), isFalse);
    expect(nomeDeRanking('  Fase \n "1"  '), 'Fase 1');
    expect(nomesDaNuvem(['guardar_na_nuvem("nível", 3)', 'if ler_da_nuvem("ouro") ~= nil then']), {'nível', 'ouro'});
    gravarRankings(d.path, {});
    expect(File('${d.path}/assets/rankings.json').existsSync(), isFalse);
    d.deleteSync(recursive: true);
  });
}
