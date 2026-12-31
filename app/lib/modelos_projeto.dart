// Os começos prontos da tela "Novo projeto". Dart puro: o teste gera os mesmos jogos e abre no player.
import 'dart:convert';

import 'blocos.dart';
import 'exemplo.dart';

class ModeloProjeto {
  const ModeloProjeto(this.id, this.nome, this.detalhe, this.textos, {this.arquivos = const {}, this.emPe = true});
  final String id, nome, detalhe;

  /// Caminho dentro do projeto → conteúdo; `emPe` = tela vertical (800x450 ou 450x800).
  final Map<String, String> Function(bool vertical) textos;

  /// Arquivo de `exemplo/` → pasta em `assets/`.
  final Map<String, String> arquivos;

  /// Também funciona com a tela em pé.
  final bool emPe;
}

Bloco _b(String t, [Map<String, dynamic> campos = const {}, List<Bloco>? corpo, List<Bloco>? senao]) =>
    {...novoBloco(t), ...campos, if (corpo != null) 'corpo': <dynamic>[...corpo], if (senao != null) 'senao': <dynamic>[...senao]};

typedef _Obj = Map<String, dynamic>;
/// O editor só lê larguras inteiras: com 800.0 o chão não aparecia no mapa.
_Obj _obj(int id, String nome, num x, num y, num w, num h, List<int> cor, [_Obj mais = const {}]) => {
      'id': id,
      'nome': nome,
      'Transform': {'x': x, 'y': y},
      'Retangulo': {'w': w.round(), 'h': h.round(), 'cor': cor},
      ...mais,
    };
_Obj _imagem(String arq, {num pe = 0.95}) => {
      'Sprite': {'arquivo': 'sprites/$arq.png', 'origem': {'x': 0.5, 'y': pe}},
    };
_Obj _fixo(num w, num h) => {'Body': {'w': w, 'h': h, 'massa': 0}};
_Obj _script(String n) => {'Script': {'arquivo': 'scripts/$n.luau'}};
/// Uma cor que cobre a tela em qualquer aparelho (a mesma do painel de camadas).
_Obj _ceu(List<int> cor) => {'x': -10000, 'y': -10000, 'w': 40000, 'h': 40000, 'cor': cor};

/// A câmera segue o jogador sem passar das bordas do mapa.
_Obj _camera(num x, num y, num w, num h) => {
      'x': x, 'y': y, 'zoom': 1, 'seguir': 'jogador', 'suavizar': 6, 'modo': 'restrito', //
      'limites': {'x0': 0, 'y0': 0, 'x1': w.round(), 'y1': h.round()},
    };
const _andar = {'Velocity': {'vx': 0, 'vy': 0}};

Map<String, String> _projeto(_Obj estado, List<_Obj> entidades, bool vertical, [Map<String, List<Bloco>> scripts = const {}]) => {
      'cenas/principal.json': const JsonEncoder.withIndent('  ').convert({
        'formato': 1,
        'estado': {
          'controles': <Object>[],
          ...estado,
          if (vertical) 'tela': {'modo': 'caber', 'orientacao': 'vertical'},
        },
        'entidades': entidades,
      }),
      for (final s in scripts.entries) 'assets/scripts/${s.key}.luau': gravarBlocos(s.value),
    };

_Obj _texto(String id, String t, num x, num y, [num tam = 22]) =>
    {'id': id, 'tipo': 'texto', 'texto': t, 'x': x, 'y': y, 'fonte': 'motor/padrao.ttf', 'tamanho': tam, 'cor': [255, 255, 255]};
/// Preso ao canto de baixo, à direita: num celular comprido fica debaixo do polegar, e não a meio da tela.
_Obj _toque(String id, String t) =>
    {'id': id, 'tipo': 'botao', 'texto': t, 'ancora': 'base_dir', 'x': -30, 'y': -30, 'w': 84, 'h': 60, 'fonte': 'motor/padrao.ttf', 'so_em': 'celular'};
const _joystick = {'id': 'joystick', 'tipo': 'joystick', 'ancora': 'base_esq', 'x': 30, 'y': -30, 'w': 120, 'h': 120, 'mover': true, 'so_em': 'celular'};

Map<String, String> _deCima(bool v) {
  final (w, h) = v ? (900.0, 1600.0) : (1600.0, 900.0);
  const muro = [92, 98, 118];
  return _projeto({
    'tipo': 'rpg',
    'filtro_imagem': 'nitido',
    'ordenar_por_y': true,
    'vars': {'moedas': 0},
    'camera': _camera(w / 2, h / 2, w, h),
    'camadas': [
      {'id': 'fundo', 'itens': [_ceu([86, 128, 84])]},
    ],
    'interface': [_texto('placar', 'Moedas: {moedas}', 16, 14), _joystick],
  }, [
    _obj(1, 'jogador', w / 2, h / 2, 24, 24, [255, 255, 255],
        {..._imagem('jogador'), 'Etiquetas': ['jogador'], 'Body': {'w': 14, 'h': 8, 'massa': 1}, ..._andar, ..._script('jogador')}),
    _obj(2, 'muro', w / 2, 8, w, 16, muro, _fixo(w, 16)),
    _obj(3, 'muro', w / 2, h - 8, w, 16, muro, _fixo(w, 16)),
    _obj(4, 'muro', 8, h / 2, 16, h, muro, _fixo(16, h)),
    _obj(5, 'muro', w - 8, h / 2, 16, h, muro, _fixo(16, h)),
    for (final (i, p) in const [(0.42, 0.4), (0.6, 0.38), (0.36, 0.62), (0.63, 0.65), (0.5, 0.25), (0.15, 0.2), (0.85, 0.18), (0.14, 0.82), (0.86, 0.8)].indexed)
      _obj(10 + i, 'moeda', (w * p.$1).round(), (h * p.$2).round(), 24, 24, [255, 255, 255],
          {..._imagem('moeda', pe: 0.5), 'Body': {'w': 18, 'h': 18, 'massa': 0, 'sensor': true}, ..._script('moeda')}),
    for (final (i, p) in const [(0.4, 0.52), (0.62, 0.5), (0.45, 0.7), (0.56, 0.33), (0.2, 0.35), (0.78, 0.3), (0.24, 0.7), (0.76, 0.72), (0.1, 0.5), (0.9, 0.52)].indexed)
      _obj(20 + i, 'pinheiro', (w * p.$1).round(), (h * p.$2).round(), 24, 42, [255, 255, 255], {..._imagem('pinheiro'), ..._fixo(10, 6)}),
  ], v, {
    'jogador': prontos['andar']!.$2(),
    'moeda': prontos['moeda']!.$2(),
  });
}

Map<String, String> _plataforma(bool v) {
  final (w, h) = v ? (900.0, 800.0) : (1600.0, 450.0);
  const chao = [98, 76, 62], bloco = [128, 100, 78];
  Bloco eu(String a) => {'v': 'attr', 'a': a, 'o': {'o': 'eu'}};
  final pulo = [
    _b('se', {'c': {'v': 'cmp', 'op': '==', 'a': eu('vy'), 'b': 0}}, [
      _b('mudar', {'a': 'vy', 'v': -430}),
      _b('particulas', {'n': 'poeira', 'q': 6}),
    ]),
  ];
  return _projeto({
    'tipo': 'plataforma',
    'filtro_imagem': 'nitido',
    'gravidade': {'x': 0, 'y': 1000},
    'vars': {'moedas': 0},
    'camera': _camera(190, h - 70, w, h),
    'camadas': [
      {'id': 'ceu', 'fator': 0, 'itens': [_ceu([112, 172, 214])]},
      {'id': 'montes', 'fator': 0.3, 'itens': [
        for (final (x, r) in [(0.05, 170), (0.3, 150), (0.52, 190), (0.78, 160), (1.0, 190)]) {'forma': 'circulo', 'x': w * x, 'y': h + 20, 'raio': r, 'cor': [88, 140, 150]},
      ]},
    ],
    'interface': [_texto('placar', 'Moedas: {moedas}', 16, 14), _joystick, _toque('pular', 'Pular')],
  }, [
    _obj(1, 'jogador', 190, h - 70, 24, 24, [255, 255, 255],
        {..._imagem('jogador', pe: 0.5), 'Etiquetas': ['jogador'], 'Body': {'w': 14, 'h': 22, 'massa': 1, 'elasticidade': 0}, ..._andar, ..._script('jogador')}),
    // Fundo de sobra: num celular comprido vê-se para baixo do mapa.
    _obj(2, 'chao', w / 2, h + 118, w, 300, chao, _fixo(w, 300)),
    _obj(3, 'parede', -8, h / 2, 16, h, chao, _fixo(16, h)),
    _obj(4, 'parede', w + 8, h / 2, 16, h, chao, _fixo(16, h)),
    for (final (i, p) in const [(0.18, 100), (0.32, 165), (0.46, 230), (0.62, 120), (0.76, 190), (0.9, 110)].indexed) ...[
      _obj(10 + i, 'plataforma', (w * p.$1).round(), h - p.$2, 120, 18, bloco, _fixo(120, 18)),
      _obj(20 + i, 'moeda', (w * p.$1).round(), h - p.$2 - 34, 24, 24, [255, 255, 255],
          {..._imagem('moeda', pe: 0.5), 'Body': {'w': 18, 'h': 18, 'massa': 0, 'sensor': true}, ..._script('moeda')}),
    ],
  ], v, {
    'jogador': [
      _b('quadro', {}, [
        _b('mudar', {'a': 'vx', 'v': {'v': 'conta', 'op': '*', 'a': {'v': 'controle', 'q': 'x'}, 'b': 170}}),
      ]),
      _b('tecla', {}, [_b('usar', {'n': 'pular'})]),
      _b('botao', {'id': 'pular', 'como': 'apertou'}, [_b('usar', {'n': 'pular'})]),
      _b('definir', {'n': 'pular'}, pulo),
    ],
    'moeda': prontos['moeda']!.$2(),
  });
}

Map<String, String> _mundo(bool v) {
  final (w, h) = v ? (450.0, 800.0) : (800.0, 450.0);
  final c = (w / 16).ceil(), l = (h / 16).ceil();
  final script = prontos['mundo']!.$2();
  ((script.first['corpo'] as List)[2] as Map)['m'] = 'mundo';
  return _projeto({
    'tipo': 'rpg',
    'filtro_imagem': 'nitido',
    'interface': [_texto('dica', 'Toque para pôr pedra. Mude a semente nos blocos!', 14, 10, 18)],
    'scripts': ['scripts/mundo.luau'],
  }, [
    _obj(1, 'mundo', 0, 0, 16, 16, [255, 255, 255], {
      'Tiles': {
        'tamanho': 16,
        'colunas': c,
        'linhas': l,
        'dados': List.filled(c * l, 0),
        'paleta': [
          {'cor': [52, 104, 168], 'solido': true},
          {'cor': [214, 192, 132]},
          {'cor': [88, 142, 78]},
          {'cor': [128, 130, 136], 'solido': true},
        ],
      },
    })
      ..remove('Retangulo'),
  ], v, {
    'mundo': [...script, _b('tela', {}, [_b('tile_por', {'k': 4, 'm': 'mundo'})])],
  });
}

/// "Guarda-Noturno": a lanterna aponta para o mouse no PC e para o joystick da direita no celular. O mesmo jogo serve nos
/// dois, sem blocos à parte.
Map<String, String> _guardaNoturno(bool _) {
  const w = 800.0, h = 450.0, muro = [58, 64, 84];
  Bloco jogo(String n) => {'v': 'var', 'onde': 'jogo', 'n': n};
  Bloco sorteio(num a, num b) => {'v': 'sorteio', 'a': a, 'b': b};
  Bloco cmp(Object a, String op, Object b) => {'v': 'cmp', 'op': op, 'a': a, 'b': b};
  const alvo = {'o': 'var', 'onde': 'local', 'n': 'alvo'};
  const jogador = {'o': 'nome', 'n': 'jogador'};
  const botao = {'cor': [36, 28, 10], 'estilo': {'cor': [255, 214, 90], 'raio': 10}};
  _Obj controle(String id, bool mover) => {
        'id': id, 'tipo': 'joystick', 'ancora': mover ? 'base_esq' : 'base_dir', 'x': mover ? 30 : -30, 'y': -30, 'w': 120, 'h': 120, 'mover': mover, 'so_em': 'celular',
        if (!mover) 'vars': {'forca': 'mirando'},
      };
  _Obj centro(String id, String t, num y, num tam) =>
      {'id': id, 'tipo': 'texto', 'texto': t, 'ancora': 'topo', 'y': y, 'fonte': 'motor/padrao.ttf', 'tamanho': tam, 'cor': [255, 255, 255]};
  final arvores = const [(130, 110), (250, 330), (390, 120), (560, 340), (670, 150), (700, 300), (110, 260), (470, 230)];
  return _projeto({
    'tipo': 'rpg',
    'filtro_imagem': 'nitido',
    'ordenar_por_y': true,
    'luz': {'escuro': 0.93, 'cor': [14, 20, 52]},
    'vars': {'moedas': 0, 'recorde': 0, 'tempo': 60, 'vidas': 3, 'acabou': false, 'protegido': false, 'mirando': 0},
    // Só o recorde passa de uma partida para a outra.
    'persistir': ['recorde'],
    'scripts': ['scripts/partida.luau'],
    'sons': {'pegar': 'sons/pegar.wav', 'dano': 'sons/dano.wav', 'vitoria': 'sons/vitoria.wav'},
    'camadas': [
      {'id': 'chao', 'fator': 1, 'itens': [_ceu([70, 104, 78])]},
    ],
    'interface': [
      _texto('placar', 'Moedas: {moedas}', 24, 22),
      _texto('vidas', 'Vidas: {vidas}', 24, 50, 18),
      centro('relogio', '{tempo}', 20, 30),
      {'id': 'luz', 'tipo': 'botao', 'texto': 'Luz', 'ancora': 'topo_dir', 'x': -24, 'y': 84, 'w': 76, 'h': 44, 'fonte': 'motor/padrao.ttf', 'so_em': 'celular', ...botao},
      controle('andar', true),
      controle('mira', false),
    ],
    'interfaces': {
      'fim': {
        'elementos': [
          {
            'id': 'painel_fim', 'tipo': 'painel', 'ancora': 'centro', 'w': 360, 'h': 240,
            'estilo': {'cor': [28, 34, 58], 'raio': 14, 'borda': {'largura': 2, 'cor': [255, 214, 90]}},
            'filhos': [
              centro('titulo_fim', 'Amanheceu!', 22, 30),
              centro('moedas_fim', 'Moedas: {moedas}', 74, 22),
              centro('recorde_fim', 'Recorde: {recorde}', 106, 22),
              {'id': 'de_novo', 'tipo': 'botao', 'texto': 'Jogar de novo', 'ancora': 'topo', 'y': 160, 'w': 190, 'h': 52, 'fonte': 'motor/padrao.ttf', ...botao},
            ],
          },
        ],
      },
    },
  }, [
    _obj(1, 'jogador', w / 2, h / 2, 24, 24, [255, 255, 255], {
      ..._imagem('jogador'), 'Etiquetas': ['jogador'], 'Body': {'w': 14, 'h': 10, 'massa': 1}, ..._andar, ..._script('jogador'),
    }),
    // A lanterna é filha do jogador: anda com ele.
    _obj(2, 'lanterna', w / 2 + 6, h / 2 - 8, 6, 6, [255, 226, 150], {
      'Pai': {'id': 1, 'dx': 6, 'dy': -8},
      'Luz': {'raio': 260, 'abertura': 62, 'aponta': 'mouse', 'cor': [255, 232, 180], 'forca': 1.2},
    }),
    _obj(3, 'muro', w / 2, 8, w, 16, muro, _fixo(w, 16)),
    _obj(4, 'muro', w / 2, h - 8, w, 16, muro, _fixo(w, 16)),
    _obj(5, 'muro', 8, h / 2, 16, h, muro, _fixo(16, h)),
    _obj(6, 'muro', w - 8, h / 2, 16, h, muro, _fixo(16, h)),
    _obj(7, 'moeda', 560, 150, 24, 24, [255, 255, 255], {
      ..._imagem('moeda', pe: 0.5), 'Etiquetas': ['moedas'], 'Body': {'w': 18, 'h': 18, 'massa': 0, 'sensor': true},
      'Brilho': {'cor': [255, 206, 84], 'tamanho': 10, 'forca': 0.5}, ..._script('moeda'),
    }),
    _obj(8, 'lobo', 90, 80, 24, 24, [255, 255, 255], {
      ..._imagem('lobo'), 'Etiquetas': ['lobos'], 'Body': {'w': 14, 'h': 10, 'massa': 1}, ..._andar, ..._script('lobo'),
    }),
    for (final (i, p) in arvores.indexed) _obj(20 + i, 'pinheiro', p.$1, p.$2, 24, 42, [255, 255, 255], {..._imagem('pinheiro'), ..._fixo(10, 6)}),
  ], false, {
    'partida': [
      _b('comecar', {}, [
        _b('nota', {'texto': 'Este script é da cena: cuida das moedas, do relógio e do fim.'}),
        _b('se', {'c': {'v': 'e_ou', 'op': 'and', 'a': cmp(jogo('recorde'), '==', 0), 'b': {'v': 'tem_save'}}}, [
          _b('jogo_carregar'),
          _b('parar'),
        ]),
        _b('repetir', {'n': 4}, [_b('copia', {'n': 'moeda', 'x': sorteio(60, 740), 'y': sorteio(70, 390)})]),
      ]),
      _b('cada', {'s': 1}, [
        _b('se', {'c': jogo('acabou')}, [_b('parar')]),
        _b('var_somar', {'n': jogo('tempo'), 'v': -1}),
        _b('se', {'c': cmp(jogo('tempo'), '<=', 0)}, [_b('avisar', {'n': 'fim'})]),
      ]),
      _b('cada', {'s': 12}, [
        _b('nota', {'texto': 'Cada 12 segundos chega mais um lobo.'}),
        _b('se', {'c': {'v': 'nao', 'a': jogo('acabou')}}, [_b('copia', {'n': 'lobo', 'x': 740, 'y': sorteio(80, 380)})]),
      ]),
      _b('aviso', {'n': 'fim'}, [
        _b('se', {'c': jogo('acabou')}, [_b('parar')]),
        _b('var_mudar', {'n': jogo('acabou'), 'v': true}),
        _b('som', {'n': 'vitoria', 'v': 60}),
        _b('escurecer', {'v': 0, 's': 1.5}),
        _b('se', {'c': cmp(jogo('moedas'), '>', jogo('recorde'))}, [
          _b('var_mudar', {'n': jogo('recorde'), 'v': jogo('moedas')}),
          _b('jogo_salvar'),
        ]),
        _b('se', {'c': cmp(jogo('vidas'), '<=', 0)}, [_b('texto_ui', {'id': 'titulo_fim', 'v': 'Os lobos te pegaram'})]),
        _b('interface', {'f': 'abrir', 'n': 'fim'}),
      ]),
      _b('botao', {'id': 'de_novo'}, [
        _b('se', {'c': {'v': 'tem_save'}}, [_b('jogo_carregar')], [_b('recomecar')]),
      ]),
    ],
    'jogador': [
      _b('quadro', {}, [
        _b('se', {'c': jogo('acabou')}, [_b('parado')], [_b('controle', {'v': 130})]),
      ]),
      _b('tecla', {'k': 'F'}, [_b('usar', {'n': 'luz'})]),
      _b('botao', {'id': 'luz'}, [_b('usar', {'n': 'luz'})]),
      _b('definir', {'n': 'luz'}, [
        _b('nota', {'texto': 'A lanterna já segue o mouse, ou o joystick da direita no celular. Veja "Luz" no inspetor dela.'}),
        _b('ligar', {'l': 'trocar', 'p': 'luz', 'o': {'o': 'filho', 'n': 'lanterna'}}),
      ]),
    ],
    'moeda': [
      _b('tocar', {'quem': 'jogador'}, [
        _b('var_somar', {'v': 1, 'n': jogo('moedas')}),
        _b('som', {'n': 'pegar', 'v': 60}),
        _b('particulas', {'n': 'brilho', 'q': 14}),
        _b('copia', {'n': 'moeda', 'x': sorteio(60, 740), 'y': sorteio(70, 390)}),
        _b('destruir'),
      ]),
    ],
    'lobo': [
      _b('quadro', {}, [
        _b('guardar', {'o': {'o': 'perto', 'f': 'jogador', 'd': 230}, 'g': {'onde': 'local', 'n': 'alvo'}}),
        _b('se', {'c': {'v': 'e_ou', 'op': 'and', 'a': {'v': 'existe', 'o': alvo}, 'b': {'v': 'nao', 'a': jogo('acabou')}}},
            [_b('seguir', {'o': alvo, 'v': 62, 'd': 6})], [_b('parado')]),
      ]),
      _b('tocar', {'quem': 'jogador'}, [
        _b('se', {'c': {'v': 'e_ou', 'op': 'or', 'a': jogo('protegido'), 'b': jogo('acabou')}}, [_b('parar')]),
        _b('var_mudar', {'n': jogo('protegido'), 'v': true}),
        _b('var_somar', {'v': -1, 'n': jogo('vidas')}),
        _b('som', {'n': 'dano'}),
        _b('tremer', {'f': 6, 's': 0.3}),
        _b('clarao', {'c': '#D02020', 's': 0.3}),
        _b('piscar', {'o': jogador, 's': 1.2}),
        _b('se', {'c': cmp(jogo('vidas'), '<=', 0)}, [_b('avisar', {'n': 'fim'})]),
        _b('esperar', {'s': 1.2}),
        _b('var_mudar', {'n': jogo('protegido'), 'v': false}),
      ]),
    ],
  });
}

final modelosDeProjeto = <ModeloProjeto>[
  ModeloProjeto('vazio', 'Vazio', 'Uma cena em branco. Você põe tudo.', (v) => v ? _projeto({}, [], true) : const {}),
  ModeloProjeto('cima', 'Visão de cima', 'Andar para todos os lados, juntar moedas, árvores que tapam.', _deCima,
      arquivos: const {'jogador.png': 'sprites', 'moeda.png': 'sprites', 'pinheiro.png': 'sprites'}),
  ModeloProjeto('plataforma', 'Plataforma', 'Correr e pular, com gravidade e fundo que anda.', _plataforma,
      arquivos: const {'jogador.png': 'sprites', 'moeda.png': 'sprites'}),
  ModeloProjeto('guarda', 'Guarda-Noturno', 'Lanterna no escuro, moedas, lobos, relógio e recorde. PC e celular.', _guardaNoturno,
      arquivos: const {
        'jogador.png': 'sprites', 'moeda.png': 'sprites', 'lobo.png': 'sprites', 'pinheiro.png': 'sprites', //
        'pegar.wav': 'sons', 'dano.wav': 'sons', 'vitoria.wav': 'sons',
      },
      emPe: false),
  ModeloProjeto('mundo', 'Mundo gerado', 'Água, areia, grama e pedra feitos por uma semente.', _mundo),
  ModeloProjeto('exemplo', nomeDoExemplo, 'Jogo completo só com blocos: lobos, conversa e uma caverna.', (_) => textosDoExemplo(),
      arquivos: arquivosDoExemplo, emPe: false),
];

