// "Moedas da floresta": o jogo de exemplo, feito só com blocos. Aqui estão as cenas e os scripts; imagens e sons ficam
// em `exemplo/`. Dart puro, para o teste gerar o mesmo jogo e abrir no player.
import 'dart:convert';
import 'dart:math';

import 'blocos.dart';

const nomeDoExemplo = 'Moedas da floresta';

/// Arquivo de `exemplo/` → pasta em `assets/`.
const arquivosDoExemplo = {
  'jogador.png': 'sprites', 'fazendeira.png': 'sprites', 'lobo.png': 'sprites', 'moeda.png': 'sprites', 'bau.png': 'sprites',
  'pinheiro.png': 'sprites', 'pedra.png': 'sprites', 'tocha.png': 'sprites', 'flor_azul.png': 'sprites', 'flor_amarela.png': 'sprites',
  'dano.wav': 'sons', 'pegar.wav': 'sons', 'vitoria.wav': 'sons', 'tema.ogg': 'sons',
};

Bloco _b(String t, [Map<String, dynamic> campos = const {}, List<Bloco>? corpo, List<Bloco>? senao]) =>
    {...novoBloco(t), ...campos, if (corpo != null) 'corpo': <dynamic>[...corpo], if (senao != null) 'senao': <dynamic>[...senao]};
Bloco _jogo(String n) => {'v': 'var', 'onde': 'jogo', 'n': n};
Bloco _doObjeto(String n) => {'v': 'var', 'onde': 'objeto', 'n': n};
Bloco _cmp(Object a, String op, Object b) => {'v': 'cmp', 'op': op, 'a': a, 'b': b};
Bloco _conta(Object a, String op, Object b) => {'v': 'conta', 'op': op, 'a': a, 'b': b};
const _alvo = {'o': 'var', 'onde': 'local', 'n': 'alvo'};
Bloco _sorteio(num a, num b) => {'v': 'sorteio', 'a': a, 'b': b};
Bloco _y() => {'v': 'attr', 'a': 'y', 'o': {'o': 'eu'}};

const moedasDoExemplo = 8;

Map<String, List<Bloco>> scriptsDoExemplo() => {
      'mapa': [
        _b('comecar', {}, [
          _b('nota', {'texto': 'Roda no mapa, sem precisar de objeto. Mude o texto da fala!'}),
          _b('musica', {'n': 'tema', 'v': 45}),
          _b('falar', {'q': 'Ana', 'v': 'Junte $moedasDoExemplo moedas e venha falar comigo. Cuidado com os lobos! Espaço espanta o mais perto.'}),
          _b('esperar_ate', {'c': _cmp(_jogo('moedas'), '>=', moedasDoExemplo)}),
          _b('particulas', {'n': 'confete', 'o': {'o': 'nome', 'n': 'ana'}}),
          _b('falar', {'q': 'Ana', 'v': 'Você conseguiu! Venha aqui que eu abro a caverna.'}),
        ]),
      ],
      'heroi': [
        _b('quadro', {}, [_b('controle', {'v': 95})]),
        _b('tecla', {}, [_b('usar', {'n': 'espantar'})]),
        _b('botao', {'id': 'espantar'}, [_b('usar', {'n': 'espantar'})]),
        _b('definir', {'n': 'espantar'}, [
          _b('se', {'c': _cmp(_doObjeto('descanso'), '==', 0)}, [
            _b('guardar', {'o': {'o': 'perto', 'f': 'lobo', 'd': 130}, 'g': {'onde': 'local', 'n': 'alvo'}}),
            _b('se', {'c': {'v': 'existe', 'o': _alvo}}, [
              _b('var_mudar', {'n': _doObjeto('descanso'), 'v': 1}),
              _b('particulas', {'n': 'fumaca', 'o': _alvo, 'q': 22}),
              _b('ir', {'o': _alvo, 'x': _sorteio(120, 680), 'y': _sorteio(110, 370), 's': 0.7, 'e': false}),
              _b('esperar', {'s': 3}),
              _b('var_mudar', {'n': _doObjeto('descanso'), 'v': 0}),
            ]),
          ]),
        ]),
      ],
      'moeda': [
        _b('tocar', {'quem': 'jogador'}, [
          _b('var_somar', {'v': 1, 'n': _jogo('moedas')}),
          _b('som', {'n': 'pegar', 'v': 60}),
          _b('particulas', {'n': 'brilho', 'q': 14}),
          _b('destruir'),
        ]),
        _b('comecar', {}, [
          _b('esperar', {'s': _sorteio(0, 1)}),
          _b('sempre', {}, [
            _b('aos_poucos', {'a': 'y', 'v': _conta(_y(), '-', 5), 's': 0.6}),
            _b('aos_poucos', {'a': 'y', 'v': _conta(_y(), '+', 5), 's': 0.6}),
          ]),
        ]),
      ],
      'lobo': [
        _b('quadro', {}, [
          _b('guardar', {'o': {'o': 'perto', 'f': 'jogador', 'd': 120}, 'g': {'onde': 'local', 'n': 'alvo'}}),
          _b('se', {'c': {'v': 'existe', 'o': _alvo}}, [_b('seguir', {'o': _alvo, 'v': 55, 'd': 6})], [_b('parado')]),
        ]),
        _b('tocar', {'quem': 'jogador'}, [
          _b('se', {'c': _cmp(_jogo('protegido'), '==', 0)}, [
            _b('var_mudar', {'n': _jogo('protegido'), 'v': 1}),
            _b('var_somar', {'v': -1, 'n': _jogo('vidas')}),
            _b('som', {'n': 'dano'}),
            _b('tremer', {'f': 6, 's': 0.3}),
            _b('clarao', {'c': '#D02020', 's': 0.3}),
            _b('piscar', {'o': {'o': 'outro'}, 's': 1.2}),
            _b('se', {'c': _cmp(_jogo('vidas'), '<=', 0)}, [
              _b('falar', {'q': '', 'v': 'Os lobos venceram desta vez. Tente de novo!'}),
              _b('recomecar'),
            ]),
            _b('esperar', {'s': 1.2}),
            _b('var_mudar', {'n': _jogo('protegido'), 'v': 0}),
          ]),
        ]),
      ],
      'ana': [
        _b('tocar', {'quem': 'jogador'}, [
          _b('se', {'c': _cmp(_jogo('moedas'), '>=', moedasDoExemplo)}, [
            _b('perguntar', {'q': 'Ana', 'v': 'A caverna guarda um baú. Vamos?', 'a': 'Vamos!', 'b': 'Ainda não'}, [
              _b('lista_por', {'v': 'lanterna', 'n': 'mochila'}),
              _b('cena', {'n': 'caverna', 'f': 'circulo', 's': 0.6}),
            ], [_b('falar', {'q': 'Ana', 'v': 'Quando quiser, é só voltar.'})]),
          ], [
            _b('falar', {
              'q': 'Ana',
              'v': {'v': 'juntar', 'a': 'Moedas que ainda faltam: ', 'b': _conta(moedasDoExemplo, '-', _jogo('moedas'))},
            }),
          ]),
        ]),
      ],
      'lobos': [
        _b('cada', {'s': 2.5}, [
          // Com o baú aberto, os lobos param de vir.
          _b('se', {'c': {'v': 'e_ou', 'op': 'and', 'a': _cmp({'v': 'contar', 'f': 'lobo'}, '<', 5), 'b': _cmp(_jogo('venceu'), '==', 0)}}, [
            _b('copia', {'n': 'lobo', 'x': _sorteio(150, 650), 'y': 90, 'g': {'onde': 'local', 'n': 'novo'}}),
            _b('particulas', {'n': 'fumaca', 'o': {'o': 'var', 'onde': 'local', 'n': 'novo'}}),
          ]),
        ]),
      ],
      'bau': [
        _b('tocar', {'quem': 'jogador'}, [
          _b('se', {'c': _cmp(_doObjeto('aberto'), '==', 0)}, [
            _b('var_mudar', {'n': _doObjeto('aberto'), 'v': 1}),
            _b('var_mudar', {'n': _jogo('venceu'), 'v': 1}),
            _b('para_objeto', {'f': 'lobo'}, [
              _b('particulas', {'n': 'fumaca', 'o': {'o': 'cada'}}),
              _b('destruir', {'o': {'o': 'cada'}}),
            ]),
            _b('sem_musica'),
            _b('cam_zoom', {'z': 300, 's': 0.6}),
            _b('animar', {'n': 'aberto'}),
            _b('som', {'n': 'vitoria'}),
            _b('repetir', {'n': 3}, [
              _b('particulas', {'n': 'confete'}),
              _b('esperar', {'s': 0.4}),
            ]),
            _b('falar', {'q': '', 'v': 'O tesouro da floresta é seu. Você venceu!'}),
            _b('perguntar', {'q': '', 'v': 'Jogar de novo?', 'a': 'Sim', 'b': 'Não'}, [
              _b('var_mudar', {'n': _jogo('moedas'), 'v': 0}),
              _b('var_mudar', {'n': _jogo('vidas'), 'v': 3}),
              _b('lista_limpar', {'n': 'mochila'}),
              _b('cena', {'n': 'principal', 'f': 'fade'}),
            ], [_b('cam_zoom', {'z': 200, 's': 0.6})]),
          ]),
        ]),
      ],
    };

Map<String, dynamic> _sprite(int id, String nome, num x, num y, String arq, int w, int h, [Map<String, dynamic> mais = const {}]) => {
      'id': id,
      'nome': nome,
      'Transform': {'x': x, 'y': y},
      'Retangulo': {'w': w, 'h': h, 'cor': [255, 255, 255]},
      'Sprite': {'arquivo': 'sprites/$arq.png', 'origem': {'x': 0.5, 'y': 0.9}},
      ...mais,
    };

Map<String, dynamic> _texto(String id, String t, String ancora, num x, List<int> cor) =>
    {'id': id, 'tipo': 'texto', 'texto': t, 'ancora': ancora, 'x': x, 'y': 14, 'fonte': 'motor/padrao.ttf', 'tamanho': 20, 'cor': cor};

Map<String, dynamic> _estado(List<int> chao, List<int> manchas, String script, Random r) => {
      'tipo': 'rpg',
      'filtro_imagem': 'nitido',
      'ordenar_por_y': true,
      'scripts': ['scripts/$script.luau'],
      'vars': {'moedas': 0, 'vidas': 3, 'protegido': 0, 'venceu': 0},
      'dados': {'mochila': <dynamic>[]},
      'sons': {'pegar': 'sons/pegar.wav', 'dano': 'sons/dano.wav', 'vitoria': 'sons/vitoria.wav', 'tema': 'sons/tema.ogg'},
      'camera': {'modo': 'restrito', 'seguir': 'jogador', 'x': 400, 'y': 225, 'zoom': 2, 'suavizar': 6, 'limites': {'x0': 0, 'y0': 0, 'x1': 800, 'y1': 450}},
      'camadas': [
        {'id': 'chao', 'fator': 0, 'itens': [{'x': 0, 'y': 0, 'w': 800, 'h': 450, 'cor': chao}]},
        {
          'id': 'manchas',
          'fator': 1,
          'itens': [
            for (var i = 0; i < 40; i++)
              {'forma': 'arredondado', 'x': 30 + r.nextInt(720), 'y': 40 + r.nextInt(380), 'w': 14 + r.nextInt(34), 'h': 5 + r.nextInt(7), 'raio': 5, 'cor': manchas},
          ],
        },
      ],
      'interface': [
        _texto('moedas', 'Moedas: {moedas}', 'topo_esq', 16, [255, 220, 110]),
        _texto('vidas', 'Vidas: {vidas}', 'topo_dir', -16, [255, 130, 130]),
        {
          'id': 'espantar', 'tipo': 'botao', 'ancora': 'base_dir', 'x': -16, 'y': -16, 'w': 120, 'h': 44, 'texto': 'Espantar',
          'fonte': 'motor/padrao.ttf', 'tamanho': 16,
          'estilo': {'cor': [176, 92, 40], 'raio': 12},
        },
      ],
    };

/// As cenas do jogo, pelo nome.
Map<String, Map<String, dynamic>> cenasDoExemplo() {
  final r = Random(7);
  var id = 100;
  const tronco = {'Body': {'w': 14, 'h': 8, 'massa': 0}};
  const corpo = {'Body': {'w': 14, 'h': 10, 'massa': 1}, 'Velocity': {'vx': 0, 'vy': 0}};
  Map<String, dynamic> script(String n) => {'Script': {'arquivo': 'scripts/$n.luau'}};
  Map<String, dynamic> heroi(num x, num y) => _sprite(1, 'jogador', x, y, 'jogador', 24, 24, {'Etiquetas': ['jogador'], ...corpo, ...script('heroi')});
  Map<String, dynamic> lobo(int id, num x, num y) => _sprite(id, 'lobo', x, y, 'lobo', 24, 24, {'Etiquetas': ['lobo'], ...corpo, ...script('lobo')});
  // Moedas e enfeites longe uns dos outros, da Ana e do começo.
  final ocupados = <(num, num)>[(400, 235), (450, 215)];
  (int, int) lugar(num longe) {
    for (var i = 0; i < 400; i++) {
      final p = (70 + r.nextInt(660), 75 + r.nextInt(310));
      if (ocupados.every((o) => sqrt(pow(o.$1 - p.$1, 2) + pow(o.$2 - p.$2, 2)) > longe)) {
        ocupados.add(p);
        return p;
      }
    }
    return (90, 90);
  }

  List<Map<String, dynamic>> borda(String arq, int w, int h) => [
        for (var x = 12; x < 800; x += 24) ...[
          for (final y in [38, 442]) _sprite(id++, arq, x, y + r.nextInt(5), arq, w, h, const {'Body': {'w': 26, 'h': 12, 'massa': 0}}),
        ],
        for (var y = 60; y < 430; y += 20) ...[
          for (final x in [12, 788]) _sprite(id++, arq, x + r.nextInt(5), y, arq, w, h, const {'Body': {'w': 18, 'h': 22, 'massa': 0}}),
        ],
      ];

  final floresta = [
    heroi(400, 240),
    _sprite(2, 'ana', 450, 215, 'fazendeira', 24, 24, {'Body': {'w': 16, 'h': 12, 'massa': 0}, ...script('ana')}),
    for (var i = 0; i < moedasDoExemplo; i++)
      if (lugar(80) case (final x, final y))
        _sprite(10 + i, 'moeda', x, y, 'moeda', 24, 24, {'Body': {'w': 18, 'h': 18, 'massa': 0, 'sensor': true}, ...script('moeda')}),
    lobo(30, 170, 130),
    lobo(31, 640, 140),
    lobo(32, 620, 350),
    for (var i = 0; i < 16; i++)
      if (lugar(38) case (final x, final y)) i % 4 == 3 ? _sprite(id++, 'pedra', x, y, 'pedra', 24, 18, tronco) : _sprite(id++, 'pinheiro', x, y, 'pinheiro', 24, 42, tronco),
    for (var i = 0; i < 14; i++)
      if (lugar(26) case (final x, final y)) _sprite(id++, 'flor', x, y, i.isEven ? 'flor_azul' : 'flor_amarela', 14, 10),
    ...borda('pinheiro', 24, 42),
  ];
  final caverna = [
    heroi(400, 390),
    _sprite(2, 'bau', 400, 90, 'bau', 20, 18, {
      'Body': {'w': 22, 'h': 12, 'massa': 0},
      'Animacao': {
        'atual': 'fechado',
        'animacoes': {'fechado': {'linha': 0, 'quadros': 1, 'fps': 1}, 'aberto': {'linha': 1, 'quadros': 1, 'fps': 1}},
      },
      ...script('bau'),
    }),
    lobo(30, 250, 180),
    lobo(31, 550, 180),
    for (final (x, y) in [(340, 90), (460, 90), (250, 260), (550, 260), (330, 380), (470, 380)]) _sprite(id++, 'tocha', x, y, 'tocha', 12, 26),
    ...borda('pedra', 24, 18),
  ];
  final desenho = caverna[1]['Sprite'] as Map;
  desenho['quadro'] = {'w': 20, 'h': 18};
  // Só para a lista de objetos do editor ficar curta.
  Map<String, dynamic> pastas(List<Map<String, dynamic>> l, Map<String, Set<String>> p) => {
        'pastas': {
          for (final e in p.entries) e.key: [for (final o in l) if (e.value.contains(o['nome'])) o['id']],
        },
      };
  return {
    'principal': {
      'formato': 1,
      'estado': _estado([74, 112, 72], [84, 124, 80], 'mapa', r)
        ..['editor'] = pastas(floresta, const {'Moedas': {'moeda'}, 'Lobos': {'lobo'}, 'Natureza': {'pinheiro', 'pedra', 'flor'}}),
      'entidades': floresta,
    },
    'caverna': {'formato': 1, 'estado': _estado([46, 42, 58], [54, 50, 68], 'lobos', r)
        ..['musica'] = 'tema'
        ..['editor'] = pastas(caverna, const {'Paredes': {'pedra'}, 'Tochas': {'tocha'}}), 'entidades': caverna},
  };
}

/// Todos os textos do projeto: caminho dentro da pasta → conteúdo.
Map<String, String> textosDoExemplo() => {
      for (final c in cenasDoExemplo().entries) 'cenas/${c.key}.json': const JsonEncoder.withIndent('  ').convert(c.value),
      for (final s in scriptsDoExemplo().entries) 'assets/scripts/${s.key}.luau': gravarBlocos(s.value),
    };
