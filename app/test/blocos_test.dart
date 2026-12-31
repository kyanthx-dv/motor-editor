import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/blocos.dart';

Bloco b(String t, [Map<String, dynamic> campos = const {}, List<Bloco>? corpo, List<Bloco>? senao]) =>
    {...novoBloco(t), ...campos, if (corpo != null) 'corpo': <dynamic>[...corpo], if (senao != null) 'senao': <dynamic>[...senao]};
Bloco va(String onde, String n) => {'v': 'var', 'onde': onde, 'n': n};
Bloco conta(Object a, String op, Object c) => {'v': 'conta', 'op': op, 'a': a, 'b': c};
Bloco cmp(Object a, String op, Object c) => {'v': 'cmp', 'op': op, 'a': a, 'b': c};

/// Um jogo que usa todos os blocos; o texto gerado roda no player nos testes do motor.
List<Bloco> todos() => [
      b('comecar', {}, [
        b('mudar', {'a': 'opaco', 'v': 40}),
        b('ui_mudar', {'id': 'total', 'a': 'opaco', 'v': 30, 's': 0}),
        b('ui_ver', {'f': 'esconder', 'id': 'total'}),
        b('ui_mudar', {'id': 'total', 'a': 'w', 'v': 90, 's': 0.05, 'c': 'sai', 'e': true}),
        b('ui_mudar', {'id': 'total', 'a': 'h', 'v': 40, 's': 0.05, 'vv': true}),
        b('mudar', {'a': 'largura', 'v': 64}),
        b('aos_poucos', {'a': 'altura', 'v': 12, 's': 0.05}),
        b('esperar', {'s': 0.05}),
        b('var_mudar', {'n': va('jogo', 'largo'), 'v': {'v': 'attr', 'a': 'largura', 'o': {'o': 'eu'}}}),
        b('var_mudar', {'n': va('jogo', 'largo_ui'), 'v': {'v': 'ui', 'a': 'w', 'n': 'total'}}),
        b('virar', {'g': 90}),
        b('virar', {'o': {'o': 'nome', 'n': 'chao'}, 'p': 'anda'}),
        b('virar_para', {'d': {'o': 'nome', 'n': 'chao'}}),
        b('atirar', {'n': 'alvo', 'p': 'frente', 'd': 5}),
        b('luz', {'r': 60}),
        b('esperar', {'s': 0.05}),
        b('se', {'c': {'v': 'e_ou', 'op': 'and', 'a': {'v': 'ligado', 'p': 'luz', 'o': {'o': 'eu'}}, 'b': {'v': 'nao', 'a': {'v': 'celular'}}}}, [
          b('ligar', {'l': 'trocar', 'p': 'luz'}),
        ]),
        b('esperar', {'s': 0.05}),
        b('var_mudar', {'n': va('jogo', 'apagou'), 'v': cmp({'v': 'ligado', 'p': 'luz', 'o': {'o': 'eu'}}, '==', false)}),
        b('var_mudar', {'n': va('jogo', 'angulos'), 'v': conta({'v': 'mira'}, '*', {'v': 'angulo_ate', 'o': {'o': 'nome', 'n': 'chao'}})}),
        b('jogo_salvar'),
        b('se', {'c': {'v': 'tem_save'}}, [b('jogo_carregar'), b('jogo_novo')]),
        b('somar', {'a': 'opaco', 'v': -10}),
        b('esperar', {'s': 0.05}),
        b('var_mudar', {'n': va('jogo', 'opaco'), 'v': {'v': 'attr', 'a': 'opaco', 'o': {'o': 'eu'}}}),
        b('var_mudar', {'n': va('jogo', 'opaco_ui'), 'v': {'v': 'ui', 'a': 'opaco', 'n': 'total'}}),
        b('var_mudar', {'n': va('jogo', 'curto'), 'v': {'v': 'abreviar', 'a': 1540}}),
      ]),
      b('criado', {'quem': 'bola'}, [b('var_somar', {'n': va('jogo', 'nasceu'), 'v': 1})]),
      b('sumiu', {'quem': 'alvo'}, [b('var_somar', {'n': va('jogo', 'morreu'), 'v': 1})]),
      b('destruido', {}, [b('var_somar', {'n': va('jogo', 'fui'), 'v': 1})]),
      b('cena_fim', {}, [b('var_somar', {'n': va('jogo', 'acabou'), 'v': 1})]),
      {...b('comecar', {}, [b('fim')]), 'dorme': true},
      b('clicado', {'quem': 'heroi'}, [b('mudar', {'a': 'tamanho', 'o': {'o': 'outro'}, 'v': 2})]),
      b('comecar', {}, [
        b('nota', {'texto': 'fecha ]==] e "aspas"\nduas linhas'}),
        b('var_mudar', {'n': va('local', 'força total'), 'v': conta(2, '+', conta(3, '*', 4))}),
        b('var_mudar', {'n': va('objeto', 'n'), 'v': va('local', 'força total')}),
        b('var_somar', {'n': va('objeto', 'n'), 'v': -4}),
        b('var_mudar', {'n': va('jogo', 'pontos'), 'v': va('objeto', 'n')}),
        b('repetir', {'n': 3}, [
          b('var_somar', {'n': va('jogo', 'pontos'), 'v': 1}),
          b('esperar', {'s': 0.05}),
        ]),
        b('repetir', {'n': 9}, [b('sair')]),
        b('repetir_ate', {'c': cmp(va('jogo', 'pontos'), '>=', 15)}, [b('var_somar', {'n': va('jogo', 'pontos'), 'v': 1})]),
        b('se', {'c': {'v': 'e_ou', 'op': 'and', 'a': cmp(va('jogo', 'pontos'), '==', 15), 'b': {'v': 'nao', 'a': false}}},
            [b('usar', {'n': 'dar dano', 'v': 5})], [b('var_mudar', {'n': va('jogo', 'pontos'), 'v': -1})]),
        b('chance', {'p': 100}, [b('var_somar', {'n': va('jogo', 'pontos'), 'v': 100})], [b('fim')]),
        b('mudar', {'a': 'x', 'v': {'v': 'attr', 'a': 'x', 'o': {'o': 'nome', 'n': 'alvo'}}}),
        b('somar', {'a': 'y', 'v': 10}),
        b('somar', {'a': 'vida', 'v': -10}),
        b('somar', {'a': 'vida', 'v': -10}),
        b('mudar', {'a': 'y', 'o': {'o': 'nome', 'n': 'alvo'}, 'v': 33}),
        b('somar', {'a': 'x', 'o': {'o': 'nome', 'n': 'alvo'}, 'v': 7}),
        b('mudar', {'a': 'x', 'o': {'o': 'nome', 'n': 'não existe'}, 'v': 1}),
        b('mudar', {'a': 'angulo', 'v': 90}),
        b('mudar', {'a': 'opaco', 'v': 50}),
        b('camada', {'n': 'fundo'}),
        b('camada', {'o': {'o': 'nome', 'n': 'alvo'}}),
        b('esperar', {'s': 0.05}),
        b('somar', {'a': 'opaco', 'v': -10}),
        b('somar', {'a': 'angulo', 'v': 5, 'o': {'o': 'nome', 'n': 'alvo'}}),
        b('mudar', {'a': 'tamanho', 'o': {'o': 'nome', 'n': 'alvo'}, 'v': conta({'v': 'attr', 'a': 'opaco', 'o': {'o': 'eu'}}, '/', 50)}),
        b('escrever', {'v': {'v': 'juntar', 'a': 'n: ', 'b': va('jogo', 'pontos')}, 'o': {'o': 'nome', 'n': 'alvo'}}),
        b('aos_poucos', {'v': 2, 's': 0.05, 'c': 'elastico'}),
        b('aos_poucos', {'v': 1, 's': 0.05, 'e': false}),
        b('cor', {'c': '#EB5A5A', 's': 0.1}),
        b('ligar'),
        b('luz', {'r': 200, 'c': '#FFC878', 'f': 150, 'tr': 20}),
        b('ligar', {'p': 'luz', 'o': {'o': 'nome', 'n': 'chao'}}),
        b('neon', {'o': {'o': 'nome', 'n': 'chao'}, 'w': 10, 'f': 80, 'p': 1}),
        b('ligar', {'p': 'brilho', 'o': {'o': 'nome', 'n': 'chao'}}),
        b('escurecer', {'v': 80, 's': 0.05}),
        b('ir', {'x': 300, 'y': 120, 's': 0.05}),
        b('angulo', {'g': 90}),
        b('parado'),
        b('controle'),
        b('seguir', {'o': {'o': 'nome', 'n': 'alvo'}}),
        b('parado'),
        b('copia', {'n': 'alvo', 'x': {'v': 'sorteio', 'a': 1, 'b': 9}}),
        b('lenta', {'p': 50, 's': 0.01}),
        b('se', {'c': {'v': 'cmp', 'op': '==', 'a': {'v': 'lingua'}, 'b': 'en'}}, [
          b('var_mudar', {'n': va('jogo', 'nota'), 'v': {'v': 'traduzir', 'a': 'Boa!'}}),
        ]),
        b('ranking_enviar', {'v': va('jogo', 'pontos'), 'n': 'Recorde'}),
        b('nuvem_guardar', {'v': 3, 'k': 'nível'}),
        b('nuvem_ler', {'k': 'nível', 'n': va('jogo', 'nota')}),
        b('nuvem_ler', {'k': 'nada', 'n': va('jogo', 'nota')}),
        b('se', {'c': {'v': 'e_ou', 'op': 'and', 'a': {'v': 'na_app'}, 'b': {'v': 'internet'}}}, [
          b('var_mudar', {'n': va('jogo', 'nota'), 'v': {'v': 'nome_jogador'}}),
        ]),
        b('ranking_mostrar', {'n': 'Recorde'}),
        b('texto_ui', {'id': 'total', 'v': {'v': 'juntar', 'a': 'Total: ', 'b': va('jogo', 'pontos')}}),
        b('som', {'n': 'moeda'}),
        b('interface', {'n': 'loja'}),
        b('interface', {'f': 'fechar', 'n': 'loja'}),
        b('var_mudar', {'n': va('jogo', 'nota'), 'v': {'v': 'fun', 'f': 'round', 'a': {'v': 'distancia', 'o': {'o': 'nome', 'n': 'alvo'}}}}),
        b('avisar', {'n': 'pronto'}),
        b('guardar', {'o': {'o': 'perto', 'f': 'bicho', 'd': 900}, 'g': {'onde': 'local', 'n': 'alvo dele'}}),
        b('guardar', {'o': {'o': 'var', 'onde': 'local', 'n': 'alvo dele'}, 'g': {'onde': 'jogo', 'n': 'alvo'}}),
        b('guardar', {'o': {'o': 'sorteado', 'f': 'bicho'}, 'g': {'onde': 'objeto', 'n': 'alvo'}}),
        b('esperar', {'s': 0.05}),
        b('se', {'c': {'v': 'existe', 'o': {'o': 'var', 'onde': 'jogo', 'n': 'alvo'}}}, [
          b('mudar', {'a': 'vx', 'o': {'o': 'var', 'onde': 'jogo', 'n': 'alvo'}, 'v': 12}),
          b('somar', {'a': 'vx', 'o': {'o': 'var', 'onde': 'objeto', 'n': 'alvo'}, 'v': 3}),
          b('piscar', {'o': {'o': 'var', 'onde': 'local', 'n': 'alvo dele'}}),
        ]),
        b('para_objeto', {'f': 'bicho'}, [
          b('var_somar', {'n': va('jogo', 'bichos'), 'v': {'v': 'contar', 'f': 'bicho'}}),
          b('ligar', {'o': {'o': 'cada'}}),
        ]),
        b('copia', {'n': 'bicho', 'x': 70, 'y': 80, 'vx': 5, 'vy': 6, 'g': {'onde': 'local', 'n': 'novo'}}),
        b('mudar', {'a': 'x', 'o': {'o': 'var', 'onde': 'local', 'n': 'novo'}, 'v': 77}),
        b('aos_poucos', {'s': 0.05, 'r': 2, 'vv': true}),
        b('seguir', {'o': {'o': 'var', 'onde': 'local', 'n': 'novo'}, 'd': 40}),
        b('parado'),
        b('som', {'n': 'moeda', 'v': 40}),
        b('musica', {'n': 'moeda', 'v': 60}),
        b('sem_musica'),
        b('particulas', {'q': 12, 'c': '#FF0000', 'tam': 5}),
        b('cena', {'n': 'fase2', 's': 0.3}),
        b('perguntar', {'c': 'Talvez', 'd': 'Depois', 'r': va('jogo', 'resposta')}, []),
        b('lista_por', {'v': 'pedra', 'n': 'mochila'}),
        b('lista_por', {'v': 'chave', 'n': 'mochila'}),
        b('lista_por', {'v': 7, 'n': 'mochila'}),
        b('lista_tirar', {'i': 1, 'n': 'mochila'}),
        b('lista_mudar', {'i': 2, 'n': 'mochila', 'v': 30}),
        b('se', {'c': {'v': 'lista_tem', 'n': 'mochila', 'a': 'chave'}}, [
          b('var_mudar', {'n': va('jogo', 'itens'), 'v': conta({'v': 'lista_tam', 'n': 'mochila'}, '+', {'v': 'lista_item', 'n': 'mochila', 'i': 2})}),
        ]),
        b('para_cada', {'n': 'mochila'}, [
          b('se', {'c': cmp({'v': 'item'}, '==', 'chave')}, [b('var_somar', {'n': va('jogo', 'itens'), 'v': 100})]),
        ]),
        b('lista_limpar', {'n': 'gastos'}),
        b('falar', {'v': {'v': 'juntar', 'a': 'Itens: ', 'b': va('jogo', 'itens')}}),
        b('perguntar', {}, [b('fim')], [b('var_somar', {'n': va('jogo', 'itens'), 'v': 1000})]),
        b('dialogo', {'n': 'velho'}),
        b('missao', {'n': 'moedas'}),
        b('cam_seguir'),
        b('cam_zoom', {'s': 0.05}),
        b('cam_parar'),
        b('tremer'),
        b('clarao'),
        b('particulas', {'o': {'o': 'nome', 'n': 'alvo'}}),
        b('particulas_em', {'n': 'confete'}),
        b('animar', {'n': 'auto'}),
        b('ritmo', {'p': 50, 's': 0.05}),
        b('ritmo', {'o': {'o': 'nome', 'n': 'alvo'}, 'p': 100}),
        b('pausar'),
        b('cena', {'n': 'fase2', 'f': 'circulo'}),
        b('recomecar'),
        b('esperar_ate', {'c': cmp(va('jogo', 'recebi'), '==', 1)}),
        b('destruir', {'o': {'o': 'nome', 'n': 'alvo'}}),
        b('var_mudar', {'n': va('jogo', 'fim'), 'v': 1}),
        b('parar'),
        b('var_mudar', {'n': va('jogo', 'fim'), 'v': 2}),
      ]),
      b('comecar', {}, [
        b('guardar', {'o': {'o': 'nome', 'n': 'some'}, 'g': {'onde': 'local', 'n': 'velho'}}),
        b('esperar', {'s': 0.05}),
        b('destruir', {'o': {'o': 'var', 'onde': 'local', 'n': 'velho'}}),
        b('esperar', {'s': 0.05}),
        b('copia_de', {
          'o': {'o': 'var', 'onde': 'local', 'n': 'velho'},
          'x': conta({'v': 'attr', 'a': 'x', 'o': {'o': 'var', 'onde': 'local', 'n': 'velho'}}, '+', 5),
          'y': 60,
          'vx': 3,
        }),
        b('criar', {
          'f': 'circulo', 'x': 1, 'y': 2, 'c': '#00FF00', 'w': 20, 'h': 20, 'nome': 'bola', 'et': 'bolas', 'co': 'sensor', 'vx': 1, 'vy': 2,
          'vida': 10, 'txt': {'v': 'juntar', 'a': 'n', 'b': 1}, 'g': {'onde': 'local', 'n': 'bola'},
        }),
        b('mudar', {'a': 'y', 'o': {'o': 'var', 'onde': 'local', 'n': 'bola'}, 'v': 44}),
        b('semente', {'n': 7}),
        b('para_tile', {'m': 'chao'}, [
          b('se', {'c': cmp({'v': 'ruido', 'x': {'v': 'do_tile', 'q': 'coluna'}, 'y': {'v': 'do_tile', 'q': 'y'}, 's': 9}, '>=', 0)}, [b('tile_celula', {'k': 1})]),
        ]),
        b('tile_por', {'m': 'chao', 'k': 2, 'x': 25, 'y': 5}),
        b('esperar', {'s': 0.05}),
        b('var_mudar', {'n': va('jogo', 'tile'), 'v': conta({'v': 'tile_em', 'm': 'chao', 'x': 25, 'y': 5}, '+', {'v': 'tile_em', 'm': 'chao', 'x': 5, 'y': 5})}),
      ]),
      b('definir', {'n': 'dar dano'}, [
        b('var_somar', {'n': va('jogo', 'pontos'), 'v': {'v': 'param'}}),
        b('esperar', {'s': 0.05}),
      ]),
      b('aviso', {'n': 'pronto'}, [b('var_mudar', {'n': va('jogo', 'recebi'), 'v': 1})]),
      b('recado', {'n': 'aceitou'}, [b('missao', {'n': 'moedas', 'f': 'recomecar'})]),
      b('missao_fim', {'n': 'moedas'}, [b('var_mudar', {'n': va('jogo', 'premio'), 'v': 1})]),
      b('quadro', {}, [b('var_somar', {'n': va('jogo', 'passos'), 'v': 1})]),
      b('cada', {'s': 0.5}, [b('var_somar', {'n': va('jogo', 'meios'), 'v': 1})]),
      b('botao', {'id': 'total'}, [b('var_somar', {'n': va('jogo', 'pontos'), 'v': 1})]),
      b('tecla', {}, [
        b('sempre', {}, [b('sair')])
      ]),
      b('tela', {}, [
        b('se', {'c': {'v': 'e_ou', 'op': 'or', 'a': {'v': 'tela'}, 'b': {'v': 'tecla', 'k': 'W'}}}, [
          b('var_mudar', {'n': va('jogo', 'toque'), 'v': conta({'v': 'toque', 'q': 'x'}, '+', {'v': 'toque', 'q': 'y'})}),
        ]),
      ]),
      b('clicado', {}, [b('destruir')]),
      b('tocar', {'quem': 'alvo'}, [b('destruir', {'o': {'o': 'outro'}})]),
    ];

void main() {
  test('pílula só encaixa onde faz sentido', () {
    expect(encaixa(Cabe.numero, Cabe.texto), isTrue);
    expect(encaixa(Cabe.texto, Cabe.numero), isFalse);
    expect(encaixa(Cabe.logico, Cabe.numero), isFalse);
    expect(encaixa(Cabe.variavel, Cabe.logico), isTrue);
    expect(encaixa(Cabe.objeto, Cabe.tudo), isFalse);
    expect(encaixa(Cabe.objeto, Cabe.objeto), isTrue);
    expect(cabeEm(definicoes['esperar']!.campos['s']!), Cabe.numero);
    expect(cabeEm(definicoes['lista_por']!.campos['n']!), Cabe.lista);
    expect(tipoDe({'o': 'perto', 'f': ''}), Cabe.objeto);
    expect(tipoDe({'v': 'existe', 'o': {'o': 'eu'}}), Cabe.logico);
  });

  test('script antigo sem um campo novo continua abrindo', () {
    final l = lerBlocos('--[==[VEYRA_BLOCOS {"versao":1,"blocos":[{"t":"comecar","corpo":[{"t":"ligar","l":"ligar","p":"contorno"}]}]}]==]')!;
    expect((l.first['corpo'] as List).first['o'], {'o': 'eu'});
  });

  test('scripts prontos geram Lua; só fica por escolher o que depende do jogo', () {
    for (final p in prontos.entries) {
      final g = gerarLua(p.value.$2());
      expect(g.problemas.length, const {'gerador', 'mundo', 'construir'}.contains(p.key) ? 1 : 0, reason: '${p.key}: ${g.problemas.values}');
    }
  });

  test('nome de lista vira um que o motor aceita', () {
    expect(nomeDeLista(' Itens da Mochila '), 'itens_da_mochila');
    expect(nomeDeLista('Poções'), 'pocoes');
    expect(nomeDeLista('2ª'), startsWith('v_2'));
  });

  test('todos os blocos geram Lua sem problemas', () {
    final g = gerarLua(todos());
    expect(g.problemas.values.toList(), isEmpty);
    // Para conferir no player de verdade: BLOCOS_SAIDA=arquivo flutter test ...
    final saida = Platform.environment['BLOCOS_SAIDA'];
    if (saida != null) File(saida).writeAsStringSync(gravarBlocos(todos()));
    final usadosAqui = <String>{};
    void ver(List<dynamic> l) {
      for (final x in l) {
        usadosAqui.add('${x['t']}');
        ver(x['corpo'] as List? ?? const []);
        ver(x['senao'] as List? ?? const []);
      }
    }

    ver(todos());
    expect(definicoes.keys.toSet().difference(usadosAqui), isEmpty);
  });

  test('conta dentro de conta leva parênteses e local ganha nome que o Lua aceita', () {
    final t = gerarLua([
      b('comecar', {}, [b('var_mudar', {'n': va('local', 'força total'), 'v': conta(2, '*', conta(3, '+', -4))})])
    ]).texto;
    expect(t, contains('local forca_total = 0'));
    expect(t, contains('forca_total = 2 * (3 + (-4))'));
  });

  test('mudar a largura de um elemento aos poucos', () {
    String lua(Map<String, dynamic> c) => soLua([
          b('comecar', {}, [b('ui_mudar', {'id': 'barra', ...c})])
        ]);
    expect(lua({}), contains('e:mudar_ui("barra", "w", 200, 0.3)'));
    final t = lua({'a': 'h', 'v': 5, 's': 2, 'c': 'quica', 'r': 3, 'vv': true, 'e': true});
    expect(t, contains('e:interpolar("ui." .. "barra" .. ".h", 5, 2, {curva = "quica", repetir = 3, vai_e_volta = true})'));
    expect(t, contains('esperar(2 * 3 * 2)'));
  });

  test('verdadeiro e falso: "maior que" avisa e vale como igual; variável vazia é falso', () {
    Gerado g(Object c) => gerarLua([
          b('comecar', {}, [b('se', {'c': c}, [b('jogo_salvar')])])
        ]);
    final ruim = g(cmp(va('objeto', 'lanterna'), '>', true));
    expect(ruim.problemas.values.single, contains('igual a'));
    expect(ruim.texto, contains('if sim((e.vars.lanterna or 0)) == true then'));
    expect(g(cmp(va('jogo', 'x'), '==', false)).problemas, isEmpty);
    expect(g(va('jogo', 'x')).texto, contains('if sim(jogo.x) then'));
    expect(g(cmp(va('jogo', 'x'), '>', 3)).texto, contains('if jogo.x > 3 then'));
  });

  test('avisa quando a cena não deixa o bloco funcionar', () {
    String? aviso(Bloco x, {List<String> donos = const [], Set<String> sem = const {}, (double, double)? tela = (800, 450)}) =>
        avisoDaCena(x, donosSemFisica: donos, semFisica: sem, tela: tela);
    expect(aviso(b('tocar', {'quem': 'jogador'}), donos: ['Moeda']), contains('Moeda não tem Física'));
    expect(aviso(b('tocar', {'quem': 'jogador'}), sem: {'jogador'}), contains('jogador não tem Física'));
    expect(aviso(b('tocar', {'quem': 'jogador'})), isNull);
    Bloco copia(Object x, Object y, [Map<String, dynamic> mais = const {}]) => b('copia', {'n': 'Moeda', 'x': x, 'y': y, ...mais});
    Bloco sorteio(num a, num c) => {'v': 'sorteio', 'a': a, 'b': c};
    expect(aviso(copia(sorteio(0, 50), sorteio(0, -20))), contains('fora da tela'));
    expect(aviso(copia(900, 10)), contains('x vai de 0 a 800'));
    expect(aviso(copia(sorteio(0, 50), sorteio(0, 20))), isNull);
    expect(aviso(copia(-20, 100, {'vx': 50})), isNull, reason: 'entra a andar');
    expect(aviso(copia(900, 10), tela: null), isNull, reason: 'a câmera anda');
  });

  test('guarda e lê igual, mesmo com o fim do comentário dentro de um texto', () {
    final l = todos();
    final t = gravarBlocos(l);
    expect(ehDeBlocos(t), isTrue);
    expect(lerBlocos(t).toString(), l.toString());
    expect(ehDeBlocos(soLua(l)), isFalse);
    expect(gravarBlocos(lerBlocos(t)!), t);
  });

  test('arquivo estragado ou de outro tipo não vira blocos', () {
    expect(lerBlocos('function a_cada_passo(e, dt)\nend\n'), isNull);
    expect(lerBlocos('--[==[VEYRA_BLOCOS {"versao":1,"blocos":[{"t":"nada"}]}]==]'), isNull);
    expect(lerBlocos('--[==[VEYRA_BLOCOS {"versao":1,'), isNull);
    expect(lerBlocos('--[==[VEYRA_BLOCOS {"versao":1,"blocos":[{"t":"esperar","s":1}]}]==]'), isNull);
  });

  test('o que falta ou não cabe é apontado no bloco e não quebra o Lua', () {
    String? erro(Bloco evento, Bloco dentro) {
      final x = {...evento, 'corpo': <dynamic>[dentro]};
      return gerarLua([x]).problemas[dentro];
    }

    expect(erro(b('quadro'), b('esperar')), contains('não pode esperar'));
    expect(erro(b('comecar'), b('sair')), contains('repetição'));
    expect(erro(b('comecar'), b('var_mudar')), contains('variável'));
    expect(erro(b('comecar'), b('destruir', {'o': {'o': 'outro'}})), contains('encostar'));
    expect(erro(b('comecar'), b('usar')), contains('não existe'));
    expect(erro(b('quadro'), b('falar')), contains('conversar'));
    expect(erro(b('comecar'), b('cena', {'n': 'Fase 2'})), contains('minúsculas'));
    expect(erro(b('comecar'), b('lista_por')), contains('lista'));
    expect(erro(b('comecar'), b('var_mudar', {'n': va('jogo', 'a'), 'v': {'v': 'item'}})), contains('para cada'));
    // botão sem nome: o evento fica de fora, senão o jogo nem abriria
    final g = gerarLua([b('botao', {}, [b('parado')])]);
    expect(g.texto, isNot(contains('quando')));
    expect(g.problemas, isNotEmpty);
  });

  test('meu bloco usado em "O tempo todo" não pode esperar', () {
    final espera = b('esperar');
    final g = gerarLua([
      b('definir', {'n': 'a'}, [espera]),
      b('definir', {'n': 'b'}, [b('usar', {'n': 'a'})]),
      b('quadro', {}, [b('usar', {'n': 'b'})]),
    ]);
    expect(g.problemas[espera], isNotNull);
  });

  test('mover: muda de lugar, entra em outro e recusa entrar em si mesmo', () {
    final x = b('esperar'), y = b('parado'), se = b('se', {}, []);
    final ev = b('comecar', {}, [x, y, se]);
    final raiz = <dynamic>[ev];
    final l = ev['corpo'] as List;
    expect(mover(raiz, x, l, 2), isTrue);
    expect([for (final i in l) i['t']], ['parado', 'esperar', 'se']);
    expect(mover(raiz, x, se['corpo'] as List, 0), isTrue);
    expect([for (final i in l) i['t']], ['parado', 'se']);
    expect(mover(raiz, se, se['corpo'] as List, 0), isFalse);
    expect(l.length, 2);
  });

  test('renomear variável troca só a daquele lugar', () {
    final l = [
      b('comecar', {}, [
        b('var_somar', {'n': va('objeto', 'a'), 'v': va('local', 'a')}),
        b('esperar', {'s': conta(va('objeto', 'a'), '+', 1)}),
      ])
    ];
    renomearVariavel(l, 'objeto', 'a', 'cliques');
    expect(usados(l, 'objeto'), {'cliques'});
    expect(usados(l, 'local'), {'a'});
  });

  test('contador de cliques: um script só, sem nada na cena', () {
    final g = gerarLua(prontos['contador']!.$2());
    expect(g.problemas, isEmpty);
    expect(g.texto, contains(':escrever('));
    final saida = Platform.environment['CONTADOR_SAIDA'];
    if (saida != null) File(saida).writeAsStringSync(g.texto);
  });

  test('opacidade antiga (0 a 1) vira %, e 50 continua 50', () {
    String antigo(Object v) => '--[==[VEYRA_BLOCOS {"versao":1,"blocos":[{"t":"comecar","corpo":[{"t":"mudar","a":"opacidade","o":{"o":"eu"},"v":$v}]}]}]==]';
    Bloco ler(Object v) => (lerBlocos(antigo(v))!.first['corpo'] as List).first as Bloco;
    expect((ler(0.5)['a'], ler(0.5)['v'], ler(50)['v']), ('opaco', 50, 50));
    expect(gerarLua([b('comecar', {}, [ler(50)])]).texto, contains('e:interpolar("Sprite.alfa", 0.5, 0)'));
  });

  test('remover um elemento da interface leva só os blocos dele', () {
    final l = [
      b('botao', {'id': 'mais', 'como': 'tocado'}, [b('texto_ui', {'id': 'total', 'v': 1}), b('fim')]),
      b('comecar', {}, [
        b('se', {'c': cmp({'v': 'ui', 'a': 'x', 'n': 'total'}, '>', 0)}, [b('ui_ver', {'id': 'total'})]),
      ]),
    ];
    expect([for (final x in doElemento(l, 'total')) x['t']], ['texto_ui', 'ui_ver']);
    expect(fraseCurta(doElemento(l, 'total').first), 'mudar o texto de total para 1');
    soltarElemento(l, 'total');
    expect('$l', isNot(contains('total')));
    expect((l.first['corpo'] as List).single['t'], 'fim');
    expect([for (final x in doElemento(l, 'mais')) x['t']], ['botao']);
  });
}
