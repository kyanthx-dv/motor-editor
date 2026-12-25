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
_Obj _obj(int id, String nome, num x, num y, num w, num h, List<int> cor, [_Obj mais = const {}]) => {
      'id': id,
      'nome': nome,
      'Transform': {'x': x, 'y': y},
      'Retangulo': {'w': w, 'h': h, 'cor': cor},
      ...mais,
    };
_Obj _imagem(String arq, {num pe = 0.95}) => {
      'Sprite': {'arquivo': 'sprites/$arq.png', 'origem': {'x': 0.5, 'y': pe}},
    };
_Obj _fixo(num w, num h) => {'Body': {'w': w, 'h': h, 'massa': 0}};
_Obj _script(String n) => {'Script': {'arquivo': 'scripts/$n.luau'}};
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
_Obj _toque(String id, String t, num x, num y) =>
    {'id': id, 'tipo': 'botao', 'texto': t, 'x': x, 'y': y, 'w': 84, 'h': 60, 'fonte': 'motor/padrao.ttf', 'so_em': 'celular'};
_Obj _joystick(double h) => {'id': 'joystick', 'tipo': 'joystick', 'x': 30, 'y': h - 150, 'w': 120, 'h': 120, 'mover': true, 'so_em': 'celular'};

Map<String, String> _deCima(bool v) {
  final (w, h) = v ? (450.0, 800.0) : (800.0, 450.0);
  const muro = [92, 98, 118];
  return _projeto({
    'tipo': 'rpg',
    'filtro_imagem': 'nitido',
    'ordenar_por_y': true,
    'vars': {'moedas': 0},
    'camadas': [
      {'id': 'chao', 'fator': 1, 'itens': [{'x': 0, 'y': 0, 'w': w, 'h': h, 'cor': [86, 128, 84]}]},
    ],
    'interface': [_texto('placar', 'Moedas: {moedas}', 16, 14), _joystick(h)],
  }, [
    _obj(1, 'jogador', w / 2, h / 2, 24, 24, [255, 255, 255],
        {..._imagem('jogador'), 'Etiquetas': ['jogador'], 'Body': {'w': 14, 'h': 8, 'massa': 1}, ..._andar, ..._script('jogador')}),
    _obj(2, 'muro', w / 2, 8, w, 16, muro, _fixo(w, 16)),
    _obj(3, 'muro', w / 2, h - 8, w, 16, muro, _fixo(w, 16)),
    _obj(4, 'muro', 8, h / 2, 16, h, muro, _fixo(16, h)),
    _obj(5, 'muro', w - 8, h / 2, 16, h, muro, _fixo(16, h)),
    for (final (i, p) in const [(0.25, 0.3), (0.75, 0.3), (0.25, 0.7), (0.75, 0.7), (0.5, 0.25)].indexed)
      _obj(10 + i, 'moeda', (w * p.$1).round(), (h * p.$2).round(), 24, 24, [255, 255, 255],
          {..._imagem('moeda', pe: 0.5), 'Body': {'w': 18, 'h': 18, 'massa': 0, 'sensor': true}, ..._script('moeda')}),
    for (final (i, p) in const [(0.15, 0.5), (0.85, 0.5), (0.4, 0.75), (0.62, 0.42)].indexed)
      _obj(20 + i, 'pinheiro', (w * p.$1).round(), (h * p.$2).round(), 24, 42, [255, 255, 255], {..._imagem('pinheiro'), ..._fixo(10, 6)}),
  ], v, {
    'jogador': prontos['andar']!.$2(),
    'moeda': prontos['moeda']!.$2(),
  });
}

Map<String, String> _plataforma(bool v) {
  final (w, h) = v ? (450.0, 800.0) : (800.0, 450.0);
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
    'camadas': [
      {'id': 'ceu', 'fator': 0, 'itens': [{'x': 0, 'y': 0, 'w': w, 'h': h, 'cor': [112, 172, 214]}]},
      {'id': 'montes', 'fator': 0.3, 'itens': [
        for (final (x, r) in [(0.2, 150), (0.55, 190), (0.95, 160)]) {'forma': 'circulo', 'x': w * x, 'y': h + 20, 'raio': r, 'cor': [88, 140, 150]},
      ]},
    ],
    'interface': [_texto('placar', 'Moedas: {moedas}', 16, 14), _joystick(h), _toque('pular', 'Pular', w - 114, h - 90)],
  }, [
    _obj(1, 'jogador', 90, h - 70, 24, 24, [255, 255, 255],
        {..._imagem('jogador', pe: 0.5), 'Etiquetas': ['jogador'], 'Body': {'w': 14, 'h': 22, 'massa': 1, 'elasticidade': 0}, ..._andar, ..._script('jogador')}),
    _obj(2, 'chao', w / 2, h - 16, w, 32, chao, _fixo(w, 32)),
    _obj(3, 'parede', -8, h / 2, 16, h, chao, _fixo(16, h)),
    _obj(4, 'parede', w + 8, h / 2, 16, h, chao, _fixo(16, h)),
    for (final (i, p) in const [(0.35, 100), (0.62, 165), (0.88, 230)].indexed) ...[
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

final modelosDeProjeto = <ModeloProjeto>[
  ModeloProjeto('vazio', 'Vazio', 'Uma cena em branco. Você põe tudo.', (v) => v ? _projeto({}, [], true) : const {}),
  ModeloProjeto('cima', 'Visão de cima', 'Andar para todos os lados, juntar moedas, árvores que tapam.', _deCima,
      arquivos: const {'jogador.png': 'sprites', 'moeda.png': 'sprites', 'pinheiro.png': 'sprites'}),
  ModeloProjeto('plataforma', 'Plataforma', 'Correr e pular, com gravidade e fundo que anda.', _plataforma,
      arquivos: const {'jogador.png': 'sprites', 'moeda.png': 'sprites'}),
  ModeloProjeto('mundo', 'Mundo gerado', 'Água, areia, grama e pedra feitos por uma semente.', _mundo),
  ModeloProjeto('exemplo', nomeDoExemplo, 'Jogo completo só com blocos: lobos, conversa e uma caverna.', (_) => textosDoExemplo(),
      arquivos: arquivosDoExemplo, emPe: false),
];

