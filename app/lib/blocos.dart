// Programação visual: o que cada bloco é, como vira Lua e como fica guardado no arquivo. Dart puro (sem tela).
//
// Um script de blocos é um `.luau` comum: o Lua gerado e, no fim, um comentário com os blocos. O player só lê o Lua; o
// editor só lê os blocos. Tirar o comentário transforma o arquivo em Lua normal.
import 'dart:convert';

typedef Bloco = Map<String, dynamic>;

/// O que cabe num campo do bloco.
enum Tipo {
  /// Conta, variável, número, texto ou verdadeiro/falso.
  valor,

  /// Só verdadeiro/falso.
  cond,

  /// Uma opção de uma lista fixa.
  opcao,

  /// Nome escolhido entre os que existem no jogo (ou escrito).
  nome,

  /// Objeto: este, o do evento, um filho ou outro pelo nome.
  objeto,
  variavel,
  cor,
  texto,

  /// Caixa de marcar.
  marca,

  /// Variável que guarda um objeto.
  guarda,
}

/// O que cabe num encaixe de valor. Cada pílula tem um destes tipos (menos `tudo`).
enum Cabe { numero, texto, logico, objeto, lista, variavel, tudo }

class Campo {
  const Campo(this.tipo, {this.padrao, this.opcoes = const {}, this.fonte = '', this.rotulo = '', this.cabe});
  final Tipo tipo;

  /// Só para `valor`; sem isto, vale o tipo do padrão.
  final Cabe? cabe;
  final Object? padrao;

  /// Valor guardado → como aparece.
  final Map<String, String> opcoes;

  /// De onde vêm os nomes: `botao`, `objeto`, `interface`, `som`, `aviso`, `bloco`, `cena`, `dialogo`, `recado`, `missao`, `lista`,
  /// `particulas`, `animacao`.
  final String fonte;
  final String rotulo;
}

class Definicao {
  const Definicao(this.categoria, this.frase, this.campos, {this.corpo = false, this.senao = false, this.evento = false, this.extras = const {}});
  final String categoria;

  /// `{campo}` marca onde cada campo entra.
  final String frase;
  final Map<String, Campo> campos;
  final bool corpo, senao, evento;

  /// Parâmetros que só entram pelo "+": campo → (como aparece, com `{}` no lugar do campo, o campo).
  final Map<String, (String, Campo)> extras;

  Campo? campo(String k) => campos[k] ?? extras[k]?.$2;
}

const categorias = <String, (String, int)>{
  'quando': ('Quando', 0xFF2F7A4A),
  'objeto': ('Objeto', 0xFF6E4FC0),
  'mover': ('Mover', 0xFF2F6DB3),
  'controle': ('Controle', 0xFFA85A1C),
  'tempo': ('Tempo', 0xFF846510),
  'variaveis': ('Variáveis', 0xFFB04343),
  'listas': ('Listas', 0xFF8C4A2F),
  'conversa': ('Conversa', 0xFF3E7D5E),
  'mapa': ('Mapa de tiles', 0xFF5E7A1F),
  'camera': ('Câmera e efeitos', 0xFF4B57B8),
  'interface': ('Interface', 0xFF2B7486),
  'jogo': ('Jogo', 0xFFA8447A),
  'app': ('App', 0xFF2E8A66),
  'meus': ('Meus blocos', 0xFF237A7A),
  'ajuda': ('Ajuda', 0xFF59606E),
};

/// Pouco usados por quem começa: no modo simples ficam atrás de "Mais". A busca acha todos.
const categoriasRaras = {'listas', 'mapa', 'meus', 'ajuda'};
const blocosRaros = {
  'criado', 'sumiu', 'cena_fim', 'aviso', 'quadro', 'aos_poucos', 'camada', 'copia_de', 'criar', 'guardar', 'para_objeto', 'angulo',
  'repetir_ate', 'sempre', 'sair', 'parar', 'esperar_ate', 'dialogo', 'recado', 'missao', 'missao_fim', 'cam_parar', 'clarao', 'particulas_em', 'avisar', 'sem_musica',
};

/// Atributos de objeto: nome → (como aparece, propriedade do motor, dá para ler?).
const atributos = <String, (String, String, bool)>{
  'x': ('posição x', 'Transform.x', true),
  'y': ('posição y', 'Transform.y', true),
  'vx': ('velocidade x', 'Velocity.vx', true),
  'vy': ('velocidade y', 'Velocity.vy', true),
  'vida': ('vida', 'vida.atual', true),
  'tamanho': ('tamanho', 'Sprite.escala', true),
  'largura': ('largura', 'Sprite.largura', true),
  'altura': ('altura', 'Sprite.altura', true),
  'opaco': ('opacidade %', 'Sprite.alfa', true),
  'angulo': ('ângulo', 'Sprite.rot', true),
};
Map<String, String> _nomes(bool Function(String k) serve) =>
    {for (final e in atributos.entries) if (serve(e.key)) e.key: e.value.$1};
final _atrMudar = _nomes((_) => true);
final _atrLer = _nomes((k) => atributos[k]!.$3);
final _atrAos = _nomes((_) => true);
const _quem = Campo(Tipo.nome, fonte: 'quem', padrao: '', rotulo: 'nome ou etiqueta');
const _guarda = Campo(Tipo.guarda, padrao: {'onde': 'local', 'n': 'alvo'});

/// O que se muda num elemento da interface: nome → (como aparece, campo do motor).
const atributosUi = <String, (String, String)>{
  'opaco': ('opacidade %', 'opacidade'),
  'x': ('posição x', 'x'),
  'y': ('posição y', 'y'),
  'w': ('largura', 'w'),
  'h': ('altura', 'h'),
};
final _atrUi = {for (final e in atributosUi.entries) e.key: e.value.$1};
const _elemento = Campo(Tipo.nome, fonte: 'botao', padrao: '', rotulo: 'elemento');

const curvas = {'suave': 'suave', 'linear': 'constante', 'entra': 'acelerando', 'sai': 'freando', 'quica': 'quicando', 'elastico': 'elástico'};
const _maisSuave = {
  'r': ('repetindo {} vezes', Campo(Tipo.valor, padrao: 3)),
  'vv': ('{}', Campo(Tipo.marca, padrao: true, rotulo: 'ir e voltar')),
};
const _partes = {'aparencia': 'cor e imagem', 'contorno': 'contorno', 'luz': 'luz', 'brilho': 'neon'};
/// Para onde se vira ou atira. A mira é o mouse no PC e o joystick no celular.
const _paraOnde = {'mira': 'o mouse (ou joystick)', 'anda': 'onde ele anda', 'frente': 'a frente dele'};
/// O que dá para perguntar se está ligado.
const partesLigadas = {'luz': 'a luz', 'brilho': 'o neon'};
const _apertou = {'apertou': 'apertada', 'soltou': 'solta'};
const _ranking = Campo(Tipo.nome, fonte: 'ranking', padrao: '', rotulo: 'ranking');
const _nuvem = Campo(Tipo.nome, fonte: 'nuvem', padrao: '', rotulo: 'nome');
const _lista = Campo(Tipo.nome, fonte: 'lista', padrao: '', rotulo: 'lista');
const _particulas = Campo(Tipo.nome, fonte: 'particulas', padrao: 'faisca', rotulo: 'partículas');

/// Partículas que já vêm no motor.
const particulasProntas = ['faisca', 'explosao', 'fumaca', 'poeira', 'brilho', 'folhas', 'confete'];
const _maisParticulas = {
  'q': ('quantidade {}', Campo(Tipo.valor, padrao: 30)),
  'c': ('cor {}', Campo(Tipo.cor, padrao: '#FFD640')),
  'tam': ('tamanho {}', Campo(Tipo.valor, padrao: 8)),
};
const _volume = {'v': ('com volume {}%', Campo(Tipo.valor, padrao: 50))};
/// Como o editor mostra os nomes que o motor escreve sem acento.
const nomesBonitos = {'faisca': 'faísca', 'explosao': 'explosão', 'fumaca': 'fumaça', 'espaco': 'espaço'};
const _trocas = {'fade': 'escurecendo', 'circulo': 'círculo', 'cortina_esq': 'cortina ←', 'cortina_dir': 'cortina →', 'seco': 'sem efeito'};
const _eu = Campo(Tipo.objeto, padrao: {'o': 'eu'});
const _mapa = Campo(Tipo.nome, fonte: 'mapa', padrao: '', rotulo: 'mapa');
const _formas = {'retangulo': 'quadrado', 'circulo': 'círculo', 'arredondado': 'quadrado redondo', 'texto': 'texto'};
const _corpos = {'solido': 'sólido', 'parado': 'sólido que não se mexe', 'sensor': 'que só sente'};
/// O que a pílula "tile da vez" mostra.
const doTile = {'coluna': 'coluna do tile', 'linha': 'linha do tile', 'x': 'x do tile', 'y': 'y do tile'};
Bloco _var(String onde, String nome) => {'v': 'var', 'onde': onde, 'n': nome};
Bloco _comparar(Object a, String op, Object b) => {'v': 'cmp', 'op': op, 'a': a, 'b': b};

final Map<String, Definicao> definicoes = {
  // --- Quando
  'comecar': const Definicao('quando', 'Quando começar', {}, evento: true),
  'botao': const Definicao('quando', 'Quando o botão {id} for {como}', {
    'id': Campo(Tipo.nome, fonte: 'botao', padrao: '', rotulo: 'botão'),
    'como': Campo(Tipo.opcao, padrao: 'tocado', opcoes: {'tocado': 'tocado', 'segurou': 'segurado', 'apertou': 'apertado', 'soltou': 'solto'}),
  }, evento: true),
  'clicado': const Definicao('quando', 'Quando clicar em {quem}', {
    'quem': Campo(Tipo.nome, fonte: 'quem', padrao: '', rotulo: 'este objeto'),
  }, evento: true),
  'criado': const Definicao('quando', 'Quando {quem} for criado', {'quem': _quem}, evento: true),
  'sumiu': const Definicao('quando', 'Quando {quem} for destruído', {'quem': _quem}, evento: true),
  'destruido': const Definicao('quando', 'Quando este objeto for destruído', {}, evento: true),
  'cena_fim': const Definicao('quando', 'Quando a cena acabar', {}, evento: true),
  'tocar': const Definicao('quando', 'Quando encostar em {quem}', {
    'quem': Campo(Tipo.nome, fonte: 'objeto', padrao: '', rotulo: 'qualquer um'),
  }, evento: true),
  'cada': const Definicao('quando', 'A cada {s} segundos', {'s': Campo(Tipo.valor, padrao: 1)}, evento: true),
  'tecla': const Definicao('quando', 'Quando a tecla {k} for {como}', {
    'k': Campo(Tipo.nome, fonte: 'tecla', padrao: 'espaco', rotulo: 'tecla'),
    'como': Campo(Tipo.opcao, padrao: 'apertou', opcoes: _apertou),
  }, evento: true),
  'tela': const Definicao('quando', 'Quando a tela for {como}', {
    'como': Campo(Tipo.opcao, padrao: 'apertou', opcoes: {'apertou': 'tocada', 'soltou': 'solta'}),
  }, evento: true),
  'aviso': const Definicao('quando', 'Quando receber o aviso {n}', {
    'n': Campo(Tipo.nome, fonte: 'aviso', padrao: 'aviso1', rotulo: 'aviso'),
  }, evento: true),
  'recado': const Definicao('quando', 'Quando o diálogo mandar o recado {n}', {
    'n': Campo(Tipo.nome, fonte: 'recado', padrao: '', rotulo: 'recado'),
  }, evento: true),
  'missao_fim': const Definicao('quando', 'Quando a missão {n} terminar', {
    'n': Campo(Tipo.nome, fonte: 'missao', padrao: '', rotulo: 'missão'),
  }, evento: true),
  'quadro': const Definicao('quando', 'O tempo todo', {}, evento: true),
  // --- Objeto
  'mudar': Definicao('objeto', 'mudar {a} de {o} para {v}', {
    'a': Campo(Tipo.opcao, padrao: 'x', opcoes: _atrMudar),
    'o': _eu,
    'v': const Campo(Tipo.valor, padrao: 100),
  }),
  'somar': Definicao('objeto', 'somar {v} em {a} de {o}', {
    'v': const Campo(Tipo.valor, padrao: 10),
    'a': Campo(Tipo.opcao, padrao: 'x', opcoes: _atrLer),
    'o': _eu,
  }),
  'aos_poucos': Definicao('objeto', 'mudar {a} de {o} para {v} em {s} s, {c} {e}', {
    'a': Campo(Tipo.opcao, padrao: 'tamanho', opcoes: _atrAos),
    'o': _eu,
    'v': const Campo(Tipo.valor, padrao: 1.5),
    's': const Campo(Tipo.valor, padrao: 0.4),
    'c': const Campo(Tipo.opcao, padrao: 'suave', opcoes: curvas),
    'e': const Campo(Tipo.marca, padrao: true, rotulo: 'esperar acabar'),
  }, extras: _maisSuave),
  'cor': const Definicao('objeto', 'pintar {o} de {c} em {s} s', {
    'o': _eu,
    'c': Campo(Tipo.cor, padrao: '#EB5A5A'),
    's': Campo(Tipo.valor, padrao: 0),
  }),
  'copia': const Definicao('objeto', 'criar cópia de {n} em x {x} y {y}', {
    'n': Campo(Tipo.nome, fonte: 'copiavel', padrao: '', rotulo: 'objeto ou modelo'),
    'x': Campo(Tipo.valor, padrao: 100),
    'y': Campo(Tipo.valor, padrao: 100),
  }, extras: {
    'vx': ('com velocidade x {}', Campo(Tipo.valor, padrao: 100)),
    'vy': ('com velocidade y {}', Campo(Tipo.valor, padrao: 0)),
    'g': ('e guardar em {}', _guarda),
  }),
  'escrever': const Definicao('objeto', 'escrever {v} em {o}', {
    'v': Campo(Tipo.valor, padrao: 'Olá!'),
    'o': Campo(Tipo.objeto, padrao: {'o': 'eu'}),
  }),
  'camada': const Definicao('objeto', 'passar {o} para a camada {n}', {
    'o': _eu,
    'n': Campo(Tipo.nome, fonte: 'camada', padrao: '', rotulo: 'Mundo'),
  }),
  'copia_de': const Definicao('objeto', 'criar outro igual a {o} em x {x} y {y}', {
    'o': Campo(Tipo.objeto, padrao: {'o': 'var', 'onde': 'local', 'n': 'alvo'}),
    'x': Campo(Tipo.valor, padrao: 100),
    'y': Campo(Tipo.valor, padrao: 100),
  }, extras: {
    'vx': ('com velocidade x {}', Campo(Tipo.valor, padrao: 100)),
    'vy': ('com velocidade y {}', Campo(Tipo.valor, padrao: 0)),
    'g': ('e guardar em {}', _guarda),
  }),
  'criar': const Definicao('objeto', 'criar um {f} novo em x {x} y {y}', {
    'f': Campo(Tipo.opcao, padrao: 'circulo', opcoes: _formas),
    'x': Campo(Tipo.valor, padrao: 100),
    'y': Campo(Tipo.valor, padrao: 100),
  }, extras: {
    'img': ('com a imagem {}', Campo(Tipo.nome, fonte: 'imagem', padrao: '', rotulo: 'imagem')),
    'c': ('cor {}', Campo(Tipo.cor, padrao: '#FFB84D')),
    'w': ('largura {}', Campo(Tipo.valor, padrao: 32)),
    'h': ('altura {}', Campo(Tipo.valor, padrao: 32)),
    'nome': ('chamado {}', Campo(Tipo.texto, padrao: 'novo', rotulo: 'nome')),
    'et': ('com a etiqueta {}', Campo(Tipo.texto, padrao: 'inimigo', rotulo: 'etiqueta')),
    'co': ('corpo {}', Campo(Tipo.opcao, padrao: 'solido', opcoes: _corpos)),
    'vx': ('com velocidade x {}', Campo(Tipo.valor, padrao: 100)),
    'vy': ('com velocidade y {}', Campo(Tipo.valor, padrao: 0)),
    'vida': ('com vida {}', Campo(Tipo.valor, padrao: 100)),
    'txt': ('escrito {}', Campo(Tipo.valor, padrao: 'Oi!')),
    'sc': ('com o script {}', Campo(Tipo.nome, fonte: 'script', padrao: '', rotulo: 'script')),
    'g': ('e guardar em {}', _guarda),
  }),
  'destruir': const Definicao('objeto', 'destruir {o}', {'o': _eu}),
  'piscar': const Definicao('objeto', 'fazer {o} piscar por {s} s', {'o': _eu, 's': Campo(Tipo.valor, padrao: 0.5)}),
  'guardar': const Definicao('objeto', 'guardar {o} em {g}', {
    'o': Campo(Tipo.objeto, padrao: {'o': 'perto', 'f': '', 'd': null}),
    'g': _guarda,
  }),
  'para_objeto': const Definicao('objeto', 'para cada objeto {f}', {'f': _quem}, corpo: true),
  'ligar': const Definicao('objeto', '{l} {p} de {o}', {
    'l': Campo(Tipo.opcao, padrao: 'desligar', opcoes: {'ligar': 'ligar', 'desligar': 'desligar', 'trocar': 'ligar ou desligar'}),
    'p': Campo(Tipo.opcao, padrao: 'contorno', opcoes: _partes),
    'o': _eu,
  }),
  'luz': const Definicao('objeto', 'acender uma luz em {o}', {'o': _eu}, extras: {
    'r': ('alcance {}', Campo(Tipo.valor, padrao: 150)),
    'c': ('cor {}', Campo(Tipo.cor, padrao: '#FFC878')),
    'f': ('força {}%', Campo(Tipo.valor, padrao: 100)),
    'tr': ('tremendo {}%', Campo(Tipo.valor, padrao: 20)),
  }),
  'neon': const Definicao('objeto', 'pôr neon em {o}, cor {c}', {'o': _eu, 'c': Campo(Tipo.cor, padrao: '#50D2FF')}, extras: {
    'w': ('tamanho {}', Campo(Tipo.valor, padrao: 14)),
    'f': ('força {}%', Campo(Tipo.valor, padrao: 100)),
    'p': ('pulsando a cada {} s', Campo(Tipo.valor, padrao: 1)),
  }),
  'ritmo': const Definicao('objeto', 'pôr {o} a {p}% da velocidade', {'o': _eu, 'p': Campo(Tipo.valor, padrao: 50)}, extras: {
    's': ('por {} s', Campo(Tipo.valor, padrao: 2)),
  }),
  'animar': const Definicao('objeto', 'tocar a animação {n} em {o}', {
    'n': Campo(Tipo.nome, fonte: 'animacao', padrao: '', rotulo: 'animação'),
    'o': _eu,
  }),
  'virar': const Definicao('objeto', 'virar {o} para {p}', {
    'o': _eu,
    'p': Campo(Tipo.opcao, padrao: 'mira', opcoes: _paraOnde),
  }, extras: {
    'j': ('usando o joystick {}', _elemento),
    'g': ('mais {}°', Campo(Tipo.valor, padrao: 90)),
  }),
  'virar_para': const Definicao('objeto', 'virar {o} para o objeto {d}', {
    'o': _eu,
    'd': Campo(Tipo.objeto, padrao: {'o': 'nome', 'n': ''}),
  }, extras: {
    'g': ('mais {}°', Campo(Tipo.valor, padrao: 90)),
  }),
  'atirar': const Definicao('objeto', 'atirar {n} de {o} para {p} a {v} de velocidade', {
    'n': Campo(Tipo.nome, fonte: 'copiavel', padrao: '', rotulo: 'objeto ou modelo'),
    'o': _eu,
    'p': Campo(Tipo.opcao, padrao: 'mira', opcoes: _paraOnde),
    'v': Campo(Tipo.valor, padrao: 300),
  }, extras: {
    'j': ('usando o joystick {}', _elemento),
    'd': ('a {} de distância', Campo(Tipo.valor, padrao: 24)),
    'g': ('e guardar em {}', _guarda),
  }),
  // --- Mover
  'ir': const Definicao('mover', 'levar {o} até x {x} y {y} em {s} s {e}', {
    'o': _eu,
    'x': Campo(Tipo.valor, padrao: 200),
    'y': Campo(Tipo.valor, padrao: 200),
    's': Campo(Tipo.valor, padrao: 1),
    'e': Campo(Tipo.marca, padrao: true, rotulo: 'esperar acabar'),
  }),
  'seguir': const Definicao('mover', 'andar na direção de {o} a {v} de velocidade', {
    'o': Campo(Tipo.objeto, padrao: {'o': 'nome', 'n': ''}),
    'v': Campo(Tipo.valor, padrao: 80),
  }, extras: {
    'd': ('parando a {} de distância', Campo(Tipo.valor, padrao: 40)),
  }),
  'angulo': const Definicao('mover', 'andar no ângulo {g}° a {v} de velocidade', {
    'g': Campo(Tipo.valor, padrao: 0),
    'v': Campo(Tipo.valor, padrao: 100),
  }),
  'controle': const Definicao('mover', 'andar com o controle a {v} de velocidade', {'v': Campo(Tipo.valor, padrao: 150)}),
  'parado': const Definicao('mover', 'parar de andar', {}),
  // --- Controle
  'se': Definicao('controle', 'se {c}', {'c': Campo(Tipo.cond, padrao: _comparar(_var('jogo', ''), '>', 0))}, corpo: true, senao: true),
  'chance': const Definicao('controle', '{p}% de chance de', {'p': Campo(Tipo.valor, padrao: 50)}, corpo: true, senao: true),
  'repetir': const Definicao('controle', 'repetir {n} vezes', {'n': Campo(Tipo.valor, padrao: 3)}, corpo: true),
  'repetir_ate': Definicao('controle', 'repetir até {c}', {'c': Campo(Tipo.cond, padrao: _comparar(_var('jogo', ''), '>', 10))}, corpo: true),
  'sempre': const Definicao('controle', 'repetir sempre', {}, corpo: true),
  'sair': const Definicao('controle', 'sair da repetição', {}),
  'parar': const Definicao('controle', 'parar por aqui', {}),
  // --- Tempo
  'esperar': const Definicao('tempo', 'esperar {s} segundos', {'s': Campo(Tipo.valor, padrao: 1)}),
  'esperar_ate': Definicao('tempo', 'esperar até {c}', {'c': Campo(Tipo.cond, padrao: _comparar(_var('jogo', ''), '>', 0))}),
  'lenta': const Definicao('tempo', 'câmera lenta a {p}% por {s} s', {
    'p': Campo(Tipo.valor, padrao: 30),
    's': Campo(Tipo.valor, padrao: 0.5),
  }),
  // --- Variáveis
  'var_mudar': Definicao('variaveis', 'mudar {n} para {v}', {
    'n': Campo(Tipo.variavel, padrao: _var('jogo', '')),
    'v': const Campo(Tipo.valor, padrao: 0, cabe: Cabe.tudo),
  }),
  'var_somar': Definicao('variaveis', 'somar {v} em {n}', {
    'v': const Campo(Tipo.valor, padrao: 1),
    'n': Campo(Tipo.variavel, padrao: _var('jogo', '')),
  }),
  // --- Listas
  'lista_por': const Definicao('listas', 'pôr {v} na lista {n}', {'v': Campo(Tipo.valor, padrao: 'chave', cabe: Cabe.tudo), 'n': _lista}),
  'lista_tirar': const Definicao('listas', 'tirar o item {i} da lista {n}', {'i': Campo(Tipo.valor, padrao: 1), 'n': _lista}),
  'lista_mudar': const Definicao('listas', 'mudar o item {i} da lista {n} para {v}', {
    'i': Campo(Tipo.valor, padrao: 1),
    'n': _lista,
    'v': Campo(Tipo.valor, padrao: 0, cabe: Cabe.tudo),
  }),
  'lista_limpar': const Definicao('listas', 'esvaziar a lista {n}', {'n': _lista}),
  'para_cada': const Definicao('listas', 'para cada item da lista {n}', {'n': _lista}, corpo: true),
  // --- Mapa de tiles
  'tile_por': const Definicao('mapa', 'pôr o tile {k} no mapa {m} em x {x} y {y}', {
    'k': Campo(Tipo.valor, padrao: 1),
    'm': _mapa,
    'x': Campo(Tipo.valor, padrao: {'v': 'toque', 'q': 'x'}, cabe: Cabe.numero),
    'y': Campo(Tipo.valor, padrao: {'v': 'toque', 'q': 'y'}, cabe: Cabe.numero),
  }),
  'tile_celula': const Definicao('mapa', 'pôr o tile {k} no mapa {m} na coluna {c} linha {l}', {
    'k': Campo(Tipo.valor, padrao: 1),
    'm': _mapa,
    'c': Campo(Tipo.valor, padrao: {'v': 'do_tile', 'q': 'coluna'}, cabe: Cabe.numero),
    'l': Campo(Tipo.valor, padrao: {'v': 'do_tile', 'q': 'linha'}, cabe: Cabe.numero),
  }),
  'para_tile': const Definicao('mapa', 'para cada tile do mapa {m}', {'m': _mapa}, corpo: true),
  'semente': const Definicao('mapa', 'usar a semente {n} no ruído', {'n': Campo(Tipo.valor, padrao: 42)}),
  // --- Conversa
  'falar': const Definicao('conversa', '{q} diz {v}', {'q': Campo(Tipo.valor, padrao: 'Ana'), 'v': Campo(Tipo.valor, padrao: 'Olá!')}),
  'perguntar': const Definicao('conversa', '{q} pergunta {v}, respostas {a} ou {b}; se for a primeira', {
    'q': Campo(Tipo.valor, padrao: 'Ana'),
    'v': Campo(Tipo.valor, padrao: 'Vamos?'),
    'a': Campo(Tipo.valor, padrao: 'Sim'),
    'b': Campo(Tipo.valor, padrao: 'Não'),
  }, corpo: true, senao: true, extras: {
    'c': ('3ª resposta {}', Campo(Tipo.valor, padrao: 'Talvez')),
    'd': ('4ª resposta {}', Campo(Tipo.valor, padrao: 'Depois')),
    'e': ('5ª resposta {}', Campo(Tipo.valor, padrao: 'Nunca')),
    'f': ('6ª resposta {}', Campo(Tipo.valor, padrao: 'Sair')),
    'r': ('guardar o número da resposta em {}', Campo(Tipo.variavel, padrao: {'v': 'var', 'onde': 'local', 'n': 'resposta'})),
  }),
  'dialogo': const Definicao('conversa', 'abrir o diálogo pronto {n}', {'n': Campo(Tipo.nome, fonte: 'dialogo', padrao: '', rotulo: 'diálogo')}),
  'missao': const Definicao('conversa', '{f} a missão {n}', {
    'f': Campo(Tipo.opcao, padrao: 'comecar', opcoes: {'comecar': 'começar', 'terminar': 'terminar', 'recomecar': 'recomeçar'}),
    'n': Campo(Tipo.nome, fonte: 'missao', padrao: '', rotulo: 'missão'),
  }),
  // --- Câmera e efeitos
  'cam_seguir': const Definicao('camera', 'a câmera segue {o}', {'o': _eu}),
  'cam_parar': const Definicao('camera', 'parar a câmera onde está', {}),
  'cam_zoom': const Definicao('camera', 'zoom da câmera em {z}% em {s} s {e}', {
    'z': Campo(Tipo.valor, padrao: 150),
    's': Campo(Tipo.valor, padrao: 0.5),
    'e': Campo(Tipo.marca, padrao: true, rotulo: 'esperar acabar'),
  }),
  'escurecer': const Definicao('camera', 'escurecer a cena até {v}% em {s} s', {
    'v': Campo(Tipo.valor, padrao: 85),
    's': Campo(Tipo.valor, padrao: 1),
  }),
  'tremer': const Definicao('camera', 'tremer a câmera com força {f} por {s} s', {
    'f': Campo(Tipo.valor, padrao: 8),
    's': Campo(Tipo.valor, padrao: 0.4),
  }),
  'clarao': const Definicao('camera', 'piscar a tela de {c} por {s} s', {
    'c': Campo(Tipo.cor, padrao: '#FFFFFF'),
    's': Campo(Tipo.valor, padrao: 0.25),
  }),
  'particulas': const Definicao('camera', 'soltar {n} em {o}', {'n': _particulas, 'o': _eu}, extras: _maisParticulas),
  'particulas_em': const Definicao('camera', 'soltar {n} em x {x} y {y}', {
    'n': _particulas,
    'x': Campo(Tipo.valor, padrao: 100),
    'y': Campo(Tipo.valor, padrao: 100),
  }, extras: _maisParticulas),
  // --- Jogo
  'cena': const Definicao('jogo', 'ir para a cena {n}, {f}', {
    'n': Campo(Tipo.nome, fonte: 'cena', padrao: '', rotulo: 'cena'),
    'f': Campo(Tipo.opcao, padrao: 'fade', opcoes: _trocas),
  }, extras: {
    's': ('em {} s', Campo(Tipo.valor, padrao: 0.5)),
  }),
  'recomecar': const Definicao('jogo', 'recomeçar esta cena', {}),
  'pausar': const Definicao('jogo', 'abrir o menu de pausa', {}),
  'jogo_salvar': const Definicao('jogo', 'salvar o jogo', {}),
  'jogo_carregar': const Definicao('jogo', 'continuar do jogo salvo', {}),
  'jogo_novo': const Definicao('jogo', 'começar do zero e apagar o jogo salvo', {}),
  'interface': const Definicao('interface', '{f} a interface {n}', {
    'f': Campo(Tipo.opcao, padrao: 'abrir', opcoes: {'abrir': 'abrir', 'fechar': 'fechar', 'trocar': 'trocar para'}),
    'n': Campo(Tipo.nome, fonte: 'interface', padrao: '', rotulo: 'interface'),
  }),
  'musica': const Definicao('jogo', 'tocar a música {n}', {'n': Campo(Tipo.nome, fonte: 'som', padrao: '', rotulo: 'som')}, extras: _volume),
  'sem_musica': const Definicao('jogo', 'parar a música', {}),
  'texto_ui': const Definicao('interface', 'mudar o texto de {id} para {v}', {
    'id': Campo(Tipo.nome, fonte: 'botao', padrao: '', rotulo: 'elemento'),
    'v': Campo(Tipo.valor, padrao: 'Olá!'),
  }),
  'ui_mudar': Definicao('interface', 'mudar {a} do elemento {id} para {v} em {s} s, {c} {e}', {
    'a': Campo(Tipo.opcao, padrao: 'w', opcoes: _atrUi),
    'id': _elemento,
    'v': const Campo(Tipo.valor, padrao: 200),
    's': const Campo(Tipo.valor, padrao: 0.3),
    'c': const Campo(Tipo.opcao, padrao: 'suave', opcoes: curvas),
    'e': const Campo(Tipo.marca, padrao: false, rotulo: 'esperar acabar'),
  }, extras: _maisSuave),
  'ui_ver': const Definicao('interface', '{f} o elemento {id}', {
    'f': Campo(Tipo.opcao, padrao: 'esconder', opcoes: {'mostrar': 'mostrar', 'esconder': 'esconder'}),
    'id': _elemento,
  }),
  'som': const Definicao('jogo', 'tocar o som {n}', {'n': Campo(Tipo.nome, fonte: 'som', padrao: '', rotulo: 'som')}, extras: _volume),
  'avisar': const Definicao('jogo', 'enviar o aviso {n}', {'n': Campo(Tipo.nome, fonte: 'aviso', padrao: 'aviso1', rotulo: 'aviso')}),
  'fim': const Definicao('jogo', 'terminar a partida', {}),
  // --- App da Veyra
  'ranking_enviar': const Definicao('app', 'enviar {v} para o ranking {n}', {'v': Campo(Tipo.valor, padrao: 0), 'n': _ranking}),
  'ranking_mostrar': const Definicao('app', 'mostrar o ranking {n}', {'n': _ranking}),
  'nuvem_guardar': const Definicao('app', 'guardar {v} na nuvem como {k}', {'v': Campo(Tipo.valor, padrao: 0, cabe: Cabe.tudo), 'k': _nuvem}),
  'nuvem_ler': const Definicao('app', 'ler da nuvem {k} para {n}', {'k': _nuvem, 'n': Campo(Tipo.variavel, padrao: {'v': 'var', 'onde': 'jogo', 'n': ''})}),
  // --- Meus blocos
  'definir': const Definicao('meus', 'Meu bloco: {n}', {'n': Campo(Tipo.nome, fonte: 'bloco', padrao: 'meu bloco', rotulo: 'nome')}, evento: true),
  'usar': const Definicao('meus', 'fazer {n} com {v}', {
    'n': Campo(Tipo.nome, fonte: 'bloco', padrao: 'meu bloco', rotulo: 'bloco'),
    'v': Campo(Tipo.valor, padrao: 0, cabe: Cabe.tudo),
  }),
  // --- Ajuda
  'nota': const Definicao('ajuda', 'nota: {texto}', {'texto': Campo(Tipo.texto, padrao: 'escreva aqui')}),
};

/// Menor e maior valor que uma conta simples pode dar; `null` = depende do jogo.
(double, double)? _faixa(Object? v) {
  if (v is num) return (v.toDouble(), v.toDouble());
  if (v is Map && v['v'] == 'sorteio' && v['a'] is num && v['b'] is num) {
    final a = (v['a'] as num).toDouble(), b = (v['b'] as num).toDouble();
    return a <= b ? (a, b) : (b, a);
  }
  return null;
}

/// Por que um bloco certo pode não fazer nada nesta cena: falta Física para encostar, ou a cópia nasce fora da tela.
/// [tela] = `null` quando a câmera anda (aí o mapa pode ser maior).
String? avisoDaCena(Bloco b, {required List<String> donosSemFisica, required Set<String> semFisica, (double, double)? tela}) {
  switch (b['t']) {
    case 'tocar':
      if (donosSemFisica.isNotEmpty) return '${donosSemFisica.first} não tem Física, por isso nada encosta nele. Adicione-a no inspetor';
      final quem = '${b['quem'] ?? ''}'.trim();
      return semFisica.contains(quem) ? '$quem não tem Física, por isso não dá para encostar nele. Adicione-a no inspetor' : null;
    case 'copia' || 'copia_de' || 'criar' when tela != null:
      final x = _faixa(b['x']), y = _faixa(b['y']);
      // Nascer um pouco fora e entrar a andar é de propósito.
      if (b.containsKey('vx') || b.containsKey('vy')) return null;
      if (x != null && (x.$2 < 0 || x.$1 > tela.$1)) return 'nasce fora da tela: x vai de 0 a ${tela.$1.round()}';
      if (y != null && (y.$2 <= 0 && y.$1 < 0 || y.$1 > tela.$2)) return 'nasce fora da tela: y vai de 0 (em cima) a ${tela.$2.round()} (embaixo)';
  }
  return null;
}

/// Tipo do que está num encaixe (ou da pílula que se arrasta).
Cabe tipoDe(Object? v) {
  if (v is num) return Cabe.numero;
  if (v is bool) return Cabe.logico;
  if (v is! Map) return Cabe.texto;
  if (v.containsKey('o') && v['v'] == null) return Cabe.objeto;
  return switch (v['v']) {
    'lista' => Cabe.lista,
    'juntar' || 'abreviar' || 'traduzir' || 'lingua' || 'nome_jogador' => Cabe.texto,
    'cmp' || 'e_ou' || 'nao' || 'lista_tem' || 'existe' || 'tecla' || 'tela' || 'tem_save' || 'celular' || 'na_app' || 'internet' || 'ligado' => Cabe.logico,
    'controle' => v['q'] == 'acao' ? Cabe.logico : Cabe.numero,
    'var' || 'param' || 'item' || 'lista_item' => Cabe.variavel,
    _ => Cabe.numero,
  };
}

/// Uma comparação com verdadeiro/falso de um dos lados.
bool comparaLogico(Map<dynamic, dynamic> v) => tipoDe(v['a']) == Cabe.logico || tipoDe(v['b']) == Cabe.logico;

/// O que um campo do bloco aceita; `null` = não recebe pílula.
Cabe? cabeEm(Campo c) => switch (c.tipo) {
      Tipo.valor => c.cabe ?? tipoDe(c.padrao),
      Tipo.cond => Cabe.logico,
      Tipo.objeto => Cabe.objeto,
      Tipo.nome when c.fonte == 'lista' => Cabe.lista,
      _ => null,
    };

/// Uma variável pode ter qualquer valor, e o jogo transforma número em texto sozinho.
bool encaixa(Cabe pilula, Cabe encaixe) {
  if (pilula == encaixe) return true;
  if (pilula == Cabe.objeto || pilula == Cabe.lista || encaixe == Cabe.objeto || encaixe == Cabe.lista) return false;
  return encaixe == Cabe.tudo || pilula == Cabe.variavel || encaixe == Cabe.texto && pilula == Cabe.numero;
}

/// O valor `fora` é ou contém `dentro` (o mesmo objeto, não um igual)?
bool contemValor(Object? fora, Object? dentro) =>
    identical(fora, dentro) || fora is Map && fora.values.any((x) => x is Map && contemValor(x, dentro));

dynamic copiarJson(Object? v) => jsonDecode(jsonEncode(v));

Bloco novoBloco(String tipo) {
  final d = definicoes[tipo]!;
  return {
    't': tipo,
    for (final c in d.campos.entries) c.key: copiarJson(c.value.padrao),
    if (d.corpo || d.evento) 'corpo': <dynamic>[],
  };
}

// ---------- arquivo ----------

const _abre = '--[==[VEYRA_BLOCOS ';
const _fecha = ']==]';

bool ehDeBlocos(String texto) => texto.contains('\n$_abre') || texto.startsWith(_abre);

/// Os blocos guardados no arquivo. `null` = não é de blocos ou o comentário foi estragado.
List<Bloco>? lerBlocos(String texto) {
  final i = texto.lastIndexOf(_abre);
  if (i < 0) return null;
  final f = texto.indexOf(_fecha, i);
  if (f < 0) return null;
  try {
    final j = jsonDecode(texto.substring(i + _abre.length, f));
    if (j is! Map || j['versao'] != 1 || j['blocos'] is! List) return null;
    final l = [for (final b in j['blocos'] as List) b as Bloco];
    l.forEach(_completar);
    return l.every((b) => _valido(b, true)) ? l : null;
  } on FormatException {
    return null;
  } on TypeError {
    return null;
  }
}

/// Blocos ganham campos novos com o tempo: os scripts antigos recebem o valor padrão.
void _completar(Object? b) {
  if (b is! Map) return;
  for (final c in (definicoes[b['t']]?.campos ?? const <String, Campo>{}).entries) {
    if (!b.containsKey(c.key)) b[c.key] = copiarJson(c.value.padrao);
  }
  // A opacidade ia de 0 a 1; agora é em %, como no inspetor. Quem já escrevia 50 queria 50%.
  if (b['a'] == 'opacidade') {
    final v = b['v'];
    b['a'] = 'opaco';
    b['v'] = v is num ? (v <= 1 && v >= -1 ? v * 100 : v) : {'v': 'conta', 'op': '*', 'a': v, 'b': 100};
  }
  for (final k in const ['corpo', 'senao']) {
    if (b[k] is List) (b[k] as List).forEach(_completar);
  }
}

bool _valido(Object? b, bool raiz) {
  if (b is! Map) return false;
  final d = definicoes[b['t']];
  if (d == null || d.evento != raiz) return false;
  if (d.campos.keys.any((k) => !b.containsKey(k))) return false;
  if ((d.corpo || d.evento) && b['corpo'] is! List) return false;
  return [...(b['corpo'] as List? ?? const []), ...(b['senao'] as List? ?? const [])].every((x) => _valido(x, false));
}

/// Um "Quando" adormecido fica guardado com os blocos dele, mas não entra no jogo.
bool dorme(Bloco b) => b['dorme'] == true;

String gravarBlocos(List<Bloco> blocos) {
  // Um "]" dentro de texto poderia fechar o comentário antes da hora.
  final j = jsonEncode({'versao': 1, 'blocos': blocos}).replaceAll(_fecha, r'\u005d==]');
  return '${gerarLua(blocos).texto}\n$_abre$j$_fecha\n';
}

/// Só o Lua, sem os blocos (Exportar para Lua).
String soLua(List<Bloco> blocos) => gerarLua(blocos, cabecalho: false).texto;

// ---------- Lua ----------

class Gerado {
  Gerado(this.texto, this.problemas);
  final String texto;

  /// Bloco (o próprio objeto) → o que falta ou não funciona ali.
  final Map<Bloco, String> problemas;
}

const _reservadas = {
  'and', 'break', 'do', 'else', 'elseif', 'end', 'false', 'for', 'function', 'if', 'in', 'local', 'nil', 'not', 'or',
  'repeat', 'return', 'then', 'true', 'until', 'while', 'continue',
  // nomes que o Lua gerado usa
  'e', 'outro', 'valor', 'jogo', 'math', 'quando', 'a_cada', 'esperar', 'esperar_ate', 'esperar_quadro', 'meus', 'alvo', 'i', 'tostring', 'dist',
  'falar', 'perguntar', 'dados', 'item', 'lista', 'tem_na_lista', 'ler_x', 'ler_y', 'ler_vida', 'distancia', 'andar_ate', 'ler_vel', 'ler_desenho', 'ler_ui', 'cada',
  'sim', 'acesa', 'andando', 'rumo', 'angulo_ate', 'virar', 'atirar',
  'coluna', 'linha', 'colunas', 'linhas', 'lado', 'mapa_x', 'mapa_y', 'traduzir', 'lingua',
  'enviar_pontos', 'mostrar_ranking', 'guardar_na_nuvem', 'ler_da_nuvem', 'na_app', 'tem_internet', 'nome_do_jogador',
};
final _identificador = RegExp(r'^[A-Za-z_][A-Za-z0-9_]*$');

/// Há o que traduzir? Números, sinais e `{variáveis}` não contam.
bool temLetras(String t) => RegExp(r'\p{L}', unicode: true).hasMatch(t.replaceAll(RegExp(r'\{[^{}]*\}'), ''));

String textoLua(String s) {
  final b = StringBuffer('"');
  for (final r in s.runes) {
    switch (r) {
      case 0x22:
        b.write(r'\"');
      case 0x5C:
        b.write(r'\\');
      case 0x0A:
        b.write(r'\n');
      default:
        if (r >= 0x20) b.writeCharCode(r);
    }
  }
  return '$b"';
}

String numeroLua(num n) {
  if (!n.isFinite) return '0';
  if (n == n.roundToDouble() && n.abs() < 1e15) return n.round().toString();
  return n.toString();
}

/// Nome de variável local a partir do que a pessoa escreveu.
String localLua(String nome) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñÁÀÂÃÄÉÈÊËÍÌÎÏÓÒÔÕÖÚÙÛÜÇÑ', para = 'aaaaaeeeeiiiiooooouuuucnAAAAAEEEEIIIIOOOOOUUUUCN';
  var s = nome.split('').map((c) => de.contains(c) ? para[de.indexOf(c)] : c).join().replaceAll(RegExp(r'[^A-Za-z0-9_]'), '_');
  if (s.isEmpty || RegExp(r'^[0-9]').hasMatch(s) || _reservadas.contains(s)) s = 'v_$s';
  return s;
}

const operacoes = {'+': '+', '-': '−', '*': '×', '/': '÷', '%': 'resto de ÷'};
const comparacoes = {'>': 'maior que', '<': 'menor que', '==': 'igual a', '~=': 'diferente de', '>=': 'maior ou igual a', '<=': 'menor ou igual a'};
/// Como as comparações aparecem com os símbolos ligados.
const simbolos = {'>': '>', '<': '<', '==': '=', '~=': '≠', '>=': '≥', '<=': '≤'};
const funcoes = {'round': 'arredondar', 'floor': 'arredondar p/ baixo', 'abs': 'sem sinal', 'sqrt': 'raiz de'};

class _Gerador {
  _Gerador(this.blocos);
  final List<Bloco> blocos;
  final linhas = <String>[];
  final problemas = <Bloco, String>{};
  final locais = <String>{};

  /// Por que o evento atual não espera.
  String _quemNaoEspera() => switch (_evento['t']) {
        'destruido' => 'um objeto destruído não pode esperar; faça a espera noutro objeto ou na cena',
        'cena_fim' => 'a cena já está acabando: aqui não dá para esperar',
        _ => '',
      };
  Bloco _evento = const {};

  /// O evento atual: tem `outro`? pode esperar? é um "meu bloco" (tem `valor`)?
  bool temOutro = false, podeEsperar = true, temValor = false;
  int lacos = 0, listas = 0, objetos = 0, tiles = 0;
  Bloco atual = const {};

  static const _lembrar = 'if alvo then e:lembrar(alvo) end';

  void p(int r, String s) => linhas.add('${'    ' * r}$s');
  void problema(String m) => problemas.putIfAbsent(atual, () => m);

  /// Objeto como expressão Lua; `null` = este objeto (`e`).
  String? objeto(Object? o) {
    final m = o is Map ? o : const {'o': 'eu'};
    final n = '${m['n'] ?? ''}';
    switch (m['o']) {
      case 'outro':
        if (!temOutro) problema('"objeto do evento" só existe em encostar, clicar em alguém, criado e destruído');
        return temOutro ? 'e:objeto(outro.id)' : 'e:objeto("")';
      case 'filho':
        if (n.isEmpty) problema('escolha o filho');
        return 'e:filho(${textoLua(n)})';
      case 'nome':
        if (n.isEmpty) problema('escolha o objeto');
        return 'e:objeto(${textoLua(n)})';
      case 'var':
        if (n.isEmpty) problema('escolha a variável do objeto');
        return guardado(m);
      case 'perto':
        final d = m['d'];
        return 'e:perto(${textoLua('${m['f'] ?? ''}')}${d == null ? '' : ', ${valor(d)}'})';
      case 'sorteado':
        return 'e:sorteado(${textoLua('${m['f'] ?? ''}')})';
      case 'cada':
        if (objetos == 0) problema('"objeto da vez" só existe dentro de "para cada objeto"');
        return objetos == 0 ? 'e:objeto("")' : 'e:objeto(cada.id)';
      default:
        return null;
    }
  }

  /// Onde fica a variável de objeto: o número dele (local e do objeto) ou a gaveta do jogo.
  String _gaveta(Map<dynamic, dynamic> m) {
    final n = 'obj_${localLua('${m['n']}')}';
    if (m['onde'] == 'objeto') return 'e.vars.$n';
    locais.add(n);
    return n;
  }

  String guardado(Map<dynamic, dynamic> m) =>
      m['onde'] == 'jogo' ? 'e:guardado(${textoLua('${m['n']}')})' : 'e:objeto(${_gaveta(m)})';

  /// Guarda o objeto da expressão `x` na variável `g`.
  void guardar(int r, Object? g, String x) {
    final m = g is Map ? g : const {};
    if ('${m['n'] ?? ''}'.trim().isEmpty) return problema('escolha a variável do objeto');
    if (m['onde'] == 'jogo') return p(r, 'e:guardar(${textoLua('${m['n']}')}, $x)');
    final onde = _gaveta(m);
    p(r, 'do');
    p(r + 1, 'local alvo = $x');
    p(r + 1, '$onde = alvo and alvo.id');
    p(r + 1, _lembrar);
    p(r, 'end');
  }

  /// Como `objeto`, mas uma variável cujo objeto já sumiu dá os últimos dados dele.
  String? lembrado(Object? o) {
    final m = o is Map ? o : const {};
    if (m['o'] != 'var' || '${m['n'] ?? ''}'.isEmpty) return objeto(o);
    return m['onde'] == 'jogo' ? 'e:lembrado(${textoLua('${m['n']}')})' : 'e:lembrado(${_gaveta(m)})';
  }

  String variavel(Object? v, {bool ler = false}) {
    final m = v is Map ? v : const {};
    final n = '${m['n'] ?? ''}'.trim();
    if (n.isEmpty) {
      problema('escolha a variável');
      return ler ? '0' : 'local _';
    }
    if (m['onde'] == 'local') {
      final l = localLua(n);
      locais.add(l);
      return l;
    }
    final dono = m['onde'] == 'objeto' ? 'e.vars' : 'jogo';
    final x = _identificador.hasMatch(n) && !const {'and', 'end', 'not', 'or', 'do', 'if', 'in', 'for'}.contains(n) && !_reservadas.contains(n)
        ? '$dono.$n'
        : '$dono[${textoLua(n)}]';
    return ler && dono == 'e.vars' ? '($x or 0)' : x;
  }

  /// `dentro`: está dentro de outra conta (leva parênteses).
  String valor(Object? v, {bool dentro = false}) {
    if (v is num) return v < 0 && dentro ? '(${numeroLua(v)})' : numeroLua(v);
    if (v is bool) return '$v';
    if (v is String) return textoLua(v);
    if (v is! Map) return '0';
    String par(String s) => dentro ? '($s)' : s;
    switch (v['v']) {
      case 'var':
        return variavel(v, ler: true);
      case 'attr':
        final a = '${v['a']}';
        final o = lembrado(v['o']);
        final desenho = _desenho[a];
        if (desenho != null) {
          final (campo, normal) = desenho;
          final x = o == null ? 'e.$campo' : 'ler_desenho($o, "$campo", $normal)';
          return a == 'opaco' ? par('$x * 100') : (a == 'angulo' ? 'math.deg($x)' : x);
        }
        if (o == null) return a == 'vida' ? '(e:atributo("vida", "atual") or 0)' : 'e.$a';
        if (a == 'vx' || a == 'vy') return 'ler_vel($o, "$a")';
        return 'ler_${a == 'vida' ? 'vida' : (a == 'y' ? 'y' : 'x')}($o)';
      case 'ui':
        final a = '${v['a']}', x = 'ler_ui(e, ${nome(v.cast(), 'n', 'o elemento')}, "${atributosUi[a]!.$2}")';
        return a == 'opaco' ? par('$x * 100') : x;
      case 'abreviar':
        return 'e:abreviar(${valor(v['a'])})';
      case 'param':
        if (!temValor) problema('"valor recebido" só existe dentro de "Meu bloco"');
        return temValor ? 'valor' : '0';
      case 'conta':
        return par('${valor(v['a'], dentro: true)} ${v['op']} ${valor(v['b'], dentro: true)}');
      case 'fun':
        return 'math.${v['f']}(${valor(v['a'])})';
      case 'sorteio':
        return 'math.random(${valor(v['a'])}, ${valor(v['b'])})';
      case 'juntar':
        return par('tostring(${valor(v['a'])}) .. tostring(${valor(v['b'])})');
      case 'cmp' when comparaLogico(v):
        // "Maior que verdadeiro" não existe: vale como "igual a", e uma variável vazia conta como falso.
        if (!const {'==', '~='}.contains(v['op'])) problema('verdadeiro e falso não têm maior nem menor: use "igual a"');
        return par('${condicao(v['a'], dentro: true)} ${v['op'] == '~=' ? '~=' : '=='} ${condicao(v['b'], dentro: true)}');
      case 'cmp':
        return par('${valor(v['a'], dentro: true)} ${v['op']} ${valor(v['b'], dentro: true)}');
      case 'e_ou':
        return par('${condicao(v['a'], dentro: true)} ${v['op']} ${condicao(v['b'], dentro: true)}');
      case 'nao':
        return par('not ${condicao(v['a'], dentro: true)}');
      case 'celular':
        return 'e:no_celular()';
      case 'traduzir':
        return 'traduzir(${mostrado(v['a'])})';
      case 'lingua':
        return 'lingua()';
      case 'na_app':
        return 'na_app()';
      case 'internet':
        return 'tem_internet()';
      case 'nome_jogador':
        return 'nome_do_jogador()';
      case 'ligado':
        final o = objeto(v['o']) ?? 'e:objeto(e.id)';
        return v['p'] == 'brilho' ? 'acesa($o, "Brilho", "ligado")' : 'acesa($o, "Luz", "ligada")';
      case 'mira':
        return 'math.deg(e:mira() or 0)';
      case 'angulo_ate':
        final o = objeto(v['o']);
        return o == null ? '0' : 'angulo_ate(e, $o)';
      case 'distancia':
        final o = objeto(v['o']);
        return o == null ? '0' : 'distancia(e, $o)';
      case 'item':
        if (listas == 0) problema('"item atual" só existe dentro de "para cada item"');
        return listas == 0 ? '0' : 'item';
      case 'tecla':
        return 'e:tecla(${nome(v.cast(), 'k', 'a tecla')})';
      case 'tela':
        return 'e:tela_apertada()';
      case 'tem_save':
        return 'e:tem_jogo_salvo()';
      case 'toque':
        return v['q'] == 'y' ? 'e.toque_y' : 'e.toque_x';
      case 'ruido':
        final s = valor(v['s'], dentro: true);
        return 'math.noise(${valor(v['x'], dentro: true)} / $s, ${valor(v['y'], dentro: true)} / $s) * 100';
      case 'do_tile':
        if (tiles == 0) problema('"${doTile[v['q']]}" só existe dentro de "para cada tile"');
        return tiles == 0 ? '1' : const {'x': '(mapa_x + (coluna - 0.5) * lado)', 'y': '(mapa_y + (linha - 0.5) * lado)'}[v['q']] ?? '${v['q']}';
      case 'tile_em':
        return 'e:tile_em(${mapa(v.cast())}, ${valor(v['x'])}, ${valor(v['y'])})';
      case 'existe':
        final o = objeto(v['o']);
        return o == null ? 'true' : par('$o ~= nil');
      case 'contar':
        return 'e:contar(${textoLua('${v['f'] ?? ''}')})';
      case 'lista_item':
        return '(lista(${nome(v.cast(), 'n', 'a lista')})[${valor(v['i'])}] or 0)';
      case 'lista_tam':
        return '#lista(${nome(v.cast(), 'n', 'a lista')})';
      case 'lista_tem':
        return 'tem_na_lista(${nome(v.cast(), 'n', 'a lista')}, ${valor(v['a'])})';
      case 'controle':
        return const {'x': 'e.entrada_x', 'y': 'e.entrada_y', 'acao': 'e.acao'}[v['q']] ?? '0';
    }
    return '0';
  }

  /// Um valor como verdadeiro ou falso: para o Lua 0 é verdadeiro, mas quem deixou a variável em 0 quer dizer falso.
  String condicao(Object? v, {bool dentro = false}) => tipoDe(v) == Cabe.logico ? valor(v, dentro: dentro) : 'sim(${valor(v)})';

  /// Direção em radianos, dentro de um bloco que já tem `alvo`; `nil` se ainda não há.
  String direcao(Bloco b, String o) => switch (b['p']) {
        'anda' => 'andando($o)',
        'frente' => '$o.giro',
        _ => 'e:mira(${b.containsKey('j') ? nome(b, 'j', 'o joystick') : 'nil'}, $o.x, $o.y)',
      };

  /// Escreve algo que usa um objeto; os que podem não existir ganham a conferência.
  void comObjeto(int r, Object? o, void Function(int r, String alvo) f) {
    final x = objeto(o);
    if (x == null) return f(r, 'e');
    p(r, 'do');
    p(r + 1, 'local alvo = $x');
    p(r + 1, 'if alvo then');
    f(r + 2, 'alvo');
    p(r + 1, 'end');
    p(r, 'end');
  }

  void espera(int r, String s) {
    if (podeEsperar) {
      p(r, 'esperar($s)');
    } else {
      problema(_quemNaoEspera().isNotEmpty ? _quemNaoEspera() : '"O tempo todo" não pode esperar; use "A cada" ou "Quando começar" com "repetir sempre"');
    }
  }

  void quadro(int r) {
    if (podeEsperar) {
      p(r, 'esperar_quadro()');
    } else {
      problema(_quemNaoEspera().isNotEmpty ? _quemNaoEspera() : 'esta repetição não cabe em "O tempo todo", que já repete sozinho');
    }
  }

  /// Dentro de "para cada tile", um mapa por escolher é o da repetição.
  String mapa(Bloco b) => tiles > 0 && '${b['m'] ?? ''}'.isEmpty ? _mapaDaVez : nome(b, 'm', 'o mapa');
  String _mapaDaVez = '""';

  String nome(Bloco b, String campo, String falta) {
    final n = '${b[campo] ?? ''}'.trim();
    if (n.isEmpty) problema('escolha $falta');
    return textoLua(n);
  }

  /// Valor que o jogo mostra como texto.
  String texto(Object? v) => v is String || v is Map && const {'juntar', 'abreviar', 'traduzir', 'lingua', 'nome_jogador'}.contains(v['v']) ? mostrado(v) : 'tostring(${valor(v)})';

  /// Num texto feito de pedaços ("Moedas: " e a variável), cada pedaço escrito traduz-se sozinho: o motor só conhece o
  /// texto inteiro.
  String mostrado(Object? v, {bool pedaco = false}) {
    if (v is Map && v['v'] == 'juntar') {
      String parte(Object? x) => x is String || x is Map && x['v'] == 'juntar' ? mostrado(x, pedaco: true) : 'tostring(${valor(x)})';
      return '${parte(v['a'])} .. ${parte(v['b'])}';
    }
    return pedaco && v is String && temLetras(v) ? 'traduzir(${textoLua(v)})' : valor(v);
  }

  String corLua(Object? c) {
    final h = int.tryParse('$c'.replaceFirst('#', ''), radix: 16) ?? 0xFFFFFF;
    return '{${h >> 16 & 255}, ${h >> 8 & 255}, ${h & 255}}';
  }

  /// As mudanças do "+" das partículas.
  String ajuste(Bloco b) {
    final l = [
      if (b.containsKey('q')) 'quantidade = ${valor(b['q'])}',
      if (b.containsKey('c')) 'cor = ${corLua(b['c'])}',
      if (b.containsKey('tam')) 'tamanho = ${valor(b['tam'])}',
    ];
    return l.isEmpty ? '' : ', {${l.join(', ')}}';
  }

  bool fala() {
    if (!podeEsperar) problema(_quemNaoEspera().isNotEmpty ? _quemNaoEspera() : '"O tempo todo" não pode parar para conversar; use outro evento');
    return podeEsperar;
  }

  void corpo(Object? l, int r) {
    for (final b in l as List? ?? const []) {
      bloco(b as Bloco, r);
    }
  }

  void repetido(Bloco b, int r) {
    lacos++;
    corpo(b['corpo'], r);
    lacos--;
  }

  void guardarNovo(Bloco b, int r) {
    if (!b.containsKey('g')) return;
    quadro(r);
    guardar(r, b['g'], 'e:ultima_copia()');
  }

  static bool _cria(Object? l) => (l as List? ?? const []).any(
      (b) => b is Map && (const {'copia', 'copia_de', 'criar', 'usar'}.contains(b['t']) || _cria(b['corpo']) || _cria(b['senao'])));

  /// Atributos lidos do desenho: (campo no Lua, valor normal).
  static const _desenho = {'tamanho': ('tamanho', 1), 'opaco': ('opacidade', 1), 'angulo': ('giro', 0), 'largura': ('largura', 0), 'altura': ('altura', 0)};

  /// Ângulos aparecem em graus e opacidade em %; o motor usa radianos e 0 a 1.
  String destino(Bloco b, {bool dentro = false}) => switch (b['a']) {
        'angulo' => 'math.rad(${valor(b['v'])})',
        'opaco' => b['v'] is num ? numeroLua((b['v'] as num) / 100) : '${valor(b['v'], dentro: true)} / 100',
        _ => valor(b['v'], dentro: dentro),
      };

  /// Curva, repetição e volta de um "mudar aos poucos"; vazio = o normal.
  String comoMuda(Bloco b) {
    final op = [
      if (b['c'] != 'suave') 'curva = ${textoLua('${b['c']}')}',
      if (b.containsKey('r')) 'repetir = ${valor(b['r'])}',
      if (b['vv'] == true) 'vai_e_volta = true',
    ];
    return op.isEmpty ? '' : ', {${op.join(', ')}}';
  }

  String quantoDura(Bloco b) {
    final vezes = [if (b.containsKey('r')) valor(b['r'], dentro: true), if (b['vv'] == true) '2'];
    return vezes.isEmpty ? valor(b['s']) : [valor(b['s'], dentro: true), ...vezes].join(' * ');
  }

  void bloco(Bloco b, int r) {
    atual = b;
    String v(String c) => valor(b[c]);
    switch (b['t']) {
      case 'camada':
        final n = '${b['n'] ?? ''}'.trim();
        comObjeto(r, b['o'], (r, o) => p(r, '$o:mudar_camada(${n.isEmpty ? '' : textoLua(n)})'));
      case 'escrever':
        comObjeto(r, b['o'], (r, o) => p(r, '$o:escrever(${texto(b['v'])})'));
      case 'mudar' || 'somar':
        final a = '${b['a']}', soma = b['t'] == 'somar';
        if (b['o'] is! Map || b['o']['o'] == 'eu') {
          if (const {'x', 'y', 'vx', 'vy'}.contains(a)) {
            p(r, 'e.$a ${soma ? '+=' : '='} ${v('v')}');
            return;
          }
        }
        final prop = textoLua(atributos[a]!.$2);
        comObjeto(r, b['o'], (r, o) {
          final antes = switch (a) {
            'vida' => '($o:atributo("vida", "atual") or 0)',
            'vx' || 'vy' => 'ler_vel($o, "$a")',
            _ => '$o.${_desenho[a]?.$1 ?? a}',
          };
          p(r, '$o:interpolar($prop, ${soma ? '$antes + ${destino(b, dentro: true)}' : destino(b)}, 0)');
        });
      case 'aos_poucos':
        final c = comoMuda(b);
        comObjeto(r, b['o'], (r, o) => p(r, '$o:interpolar(${textoLua(atributos[b['a']]!.$2)}, ${destino(b)}, ${v('s')}$c)'));
        if (b['e'] == true) espera(r, quantoDura(b));
      case 'cor':
        comObjeto(r, b['o'], (r, o) => p(r, '$o:interpolar("Sprite.cor", ${corLua(b['c'])}, ${v('s')})'));
      case 'copia' || 'copia_de':
        final vel = b.containsKey('vx') || b.containsKey('vy') ? ', ${valor(b['vx'] ?? 0)}, ${valor(b['vy'] ?? 0)}' : '';
        if (b['t'] == 'copia') {
          p(r, 'e:clonar(${nome(b, 'n', 'o objeto')}, ${v('x')}, ${v('y')}$vel)');
        } else {
          p(r, 'do');
          p(r + 1, 'local alvo = ${lembrado(b['o']) ?? 'e'}');
          p(r + 1, 'if alvo then e:clonar(alvo, ${v('x')}, ${v('y')}$vel) end');
          p(r, 'end');
        }
        guardarNovo(b, r);
      case 'criar':
        p(r, 'e:criar{${[
          if (b.containsKey('nome')) 'nome = ${textoLua('${b['nome']}')}',
          if (b.containsKey('img')) 'imagem = ${nome(b, 'img', 'a imagem')}' else if (b['f'] != 'texto') 'forma = "${b['f']}"',
          'x = ${v('x')}, y = ${v('y')}',
          if (b['f'] != 'texto' || b.containsKey('img')) 'w = ${valor(b['w'] ?? 32)}, h = ${valor(b['h'] ?? 32)}',
          if (b.containsKey('c')) 'cor = ${corLua(b['c'])}',
          for (final k in const ['vx', 'vy', 'vida']) if (b.containsKey(k)) '$k = ${v(k)}',
          if (b.containsKey('et')) 'etiqueta = ${textoLua('${b['et']}')}',
          if (b.containsKey('co')) 'corpo = "${b['co']}"',
          if (b.containsKey('sc')) 'script = ${nome(b, 'sc', 'o script')}',
          if (b.containsKey('txt')) 'texto = ${texto(b['txt'])}' else if (b['f'] == 'texto' && !b.containsKey('img')) 'texto = "Texto"',
        ].join(', ')}}');
        guardarNovo(b, r);
      case 'tile_por':
        p(r, 'e:pintar(${mapa(b)}, ${v('x')}, ${v('y')}, ${v('k')})');
      case 'tile_celula':
        p(r, 'e:pintar_celula(${mapa(b)}, ${v('c')}, ${v('l')}, ${v('k')})');
      case 'para_tile':
        // De tantos em tantos tiles o jogo respira: mapa grande não trava nem passa do limite do passo.
        final qual = mapa(b);
        final respiro = _cria(b['corpo']) ? 60 : 200;
        p(r, 'do');
        p(r + 1, 'local colunas, linhas, lado, mapa_x, mapa_y = e:tamanho_do_mapa($qual)');
        p(r + 1, 'for coluna = 1, colunas do');
        p(r + 2, 'for linha = 1, linhas do');
        final antes = lacos, antesMapa = _mapaDaVez;
        _mapaDaVez = qual;
        lacos = 0;
        tiles++;
        corpo(b['corpo'], r + 3);
        tiles--;
        lacos = antes;
        _mapaDaVez = antesMapa;
        if (podeEsperar) p(r + 3, 'if (coluna * linhas + linha) % $respiro == 0 then esperar_quadro() end');
        p(r + 2, 'end');
        p(r + 1, 'end');
        p(r, 'end');
      case 'semente':
        p(r, 'math.noiseSeed(${v('n')})');
      case 'piscar':
        comObjeto(r, b['o'], (r, o) => p(r, '$o:piscar(${v('s')})'));
      case 'guardar':
        guardar(r, b['g'], objeto(b['o']) ?? 'e');
      case 'para_objeto':
        p(r, 'for _, cada in e:todos(${textoLua('${b['f']}')}) do');
        objetos++;
        repetido(b, r + 1);
        objetos--;
        p(r, 'end');
      case 'destruir':
        comObjeto(r, b['o'], (r, o) => p(r, '$o:destruir()'));
      case 'virar':
        comObjeto(r, b['o'], (r, o) => p(r, 'virar($o, ${direcao(b, o)}${b.containsKey('g') ? ', math.rad(${valor(b['g'])})' : ''})'));
      case 'virar_para':
        final d = objeto(b['d']);
        if (d == null) return problema('escolha outro objeto');
        comObjeto(r, b['o'], (r, o) => p(r, 'virar($o, rumo($o, $d)${b.containsKey('g') ? ', math.rad(${valor(b['g'])})' : ''})'));
      case 'atirar':
        final n = nome(b, 'n', 'o que atirar');
        comObjeto(r, b['o'], (r, o) => p(r, 'atirar(e, $n, $o, ${direcao(b, o)}, ${v('v')}, ${b.containsKey('d') ? v('d') : '0'})'));
        guardarNovo(b, r);
      case 'ligar' when b['l'] == 'trocar':
        final c = const {'luz': ('mudar_luz', 'Luz', 'ligada'), 'brilho': ('mudar_brilho', 'Brilho', 'ligado')}[b['p']];
        if (c == null) return problema('"ligar ou desligar" serve para a luz e o neon; aqui escolha ligar ou desligar');
        comObjeto(r, b['o'], (r, o) => p(r, '$o:${c.$1}{${c.$3} = not acesa(${o == 'e' ? 'e:objeto(e.id)' : o}, "${c.$2}", "${c.$3}")}'));
      case 'ligar':
        final sim = b['l'] == 'ligar';
        comObjeto(
            r,
            b['o'],
            (r, o) => p(
                r,
                switch (b['p']) {
                  'luz' => '$o:mudar_luz{ligada = $sim}',
                  'brilho' => '$o:mudar_brilho{ligado = $sim}',
                  _ => '$o:${sim ? 'ligar' : 'desligar'}(${textoLua('${b['p']}')})',
                }));
      case 'luz':
        final l = [
          'ligada = true',
          if (b.containsKey('r')) 'raio = ${v('r')}',
          if (b.containsKey('c')) 'cor = ${corLua(b['c'])}',
          if (b.containsKey('f')) 'forca = ${valor(b['f'], dentro: true)} / 100',
          if (b.containsKey('tr')) 'tremor = ${valor(b['tr'], dentro: true)} / 100',
        ];
        comObjeto(r, b['o'], (r, o) => p(r, '$o:mudar_luz{${l.join(', ')}}'));
      case 'neon':
        final l = [
          'ligado = true',
          'cor = ${corLua(b['c'])}',
          if (b.containsKey('w')) 'tamanho = ${v('w')}',
          if (b.containsKey('f')) 'forca = ${valor(b['f'], dentro: true)} / 100',
          if (b.containsKey('p')) 'pulsar = ${v('p')}',
        ];
        comObjeto(r, b['o'], (r, o) => p(r, '$o:mudar_brilho{${l.join(', ')}}'));
      case 'escurecer':
        p(r, 'e:escurecer(${valor(b['v'], dentro: true)} / 100, ${v('s')})');
      case 'ir':
        comObjeto(r, b['o'], (r, o) {
          p(r, '$o:interpolar("Transform.x", ${v('x')}, ${v('s')})');
          p(r, '$o:interpolar("Transform.y", ${v('y')}, ${v('s')})');
        });
        if (b['e'] == true) espera(r, v('s'));
      case 'seguir':
        final o = objeto(b['o']);
        if (o == null) return problema('escolha outro objeto');
        p(r, 'andar_ate(e, $o, ${v('v')}, ${b.containsKey('d') ? v('d') : '2'})');
      case 'angulo':
        p(r, 'e.vx = math.cos(math.rad(${v('g')})) * ${valor(b['v'], dentro: true)}');
        p(r, 'e.vy = math.sin(math.rad(${v('g')})) * ${valor(b['v'], dentro: true)}');
      case 'controle':
        p(r, 'e.vx = e.entrada_x * ${valor(b['v'], dentro: true)}');
        p(r, 'e.vy = e.entrada_y * ${valor(b['v'], dentro: true)}');
      case 'parado':
        p(r, 'e.vx = 0');
        p(r, 'e.vy = 0');
      case 'se' || 'chance':
        p(r, b['t'] == 'se' ? 'if ${condicao(b['c'])} then' : 'if math.random() * 100 < ${valor(b['p'], dentro: true)} then');
        corpo(b['corpo'], r + 1);
        if (b['senao'] is List) {
          p(r, 'else');
          corpo(b['senao'], r + 1);
        }
        p(r, 'end');
      case 'repetir':
        p(r, 'for i = 1, ${v('n')} do');
        repetido(b, r + 1);
        p(r, 'end');
      case 'repetir_ate':
        p(r, 'while not (${condicao(b['c'])}) do');
        repetido(b, r + 1);
        atual = b;
        quadro(r + 1);
        p(r, 'end');
      case 'sempre':
        p(r, 'while ${podeEsperar ? 'true' : 'false'} do');
        repetido(b, r + 1);
        atual = b;
        quadro(r + 1);
        p(r, 'end');
      case 'sair':
        lacos > 0 ? p(r, 'do break end') : problema('só funciona dentro de uma repetição');
      case 'parar':
        p(r, 'do return end');
      case 'esperar':
        espera(r, v('s'));
      case 'esperar_ate':
        podeEsperar ? p(r, 'esperar_ate(function() return ${condicao(b['c'])} end)') : espera(r, '0');
      case 'lenta':
        p(r, 'e:velocidade(${valor(b['p'], dentro: true)} / 100, ${v('s')})');
      case 'var_mudar':
        p(r, '${variavel(b['n'])} = ${v('v')}');
      case 'var_somar':
        p(r, '${variavel(b['n'])} = ${variavel(b['n'], ler: true)} + ${valor(b['v'], dentro: true)}');
      case 'ritmo':
        final dur = b.containsKey('s') ? ', math.max(0.01, ${v('s')})' : '';
        comObjeto(r, b['o'], (r, o) => p(r, '$o:ritmo(math.clamp(${valor(b['p'], dentro: true)} / 100, 0, 4)$dur)'));
      case 'animar':
        final n = nome(b, 'n', 'a animação');
        comObjeto(r, b['o'], (r, o) => p(r, '$o:animar($n)'));
      case 'lista_por':
        p(r, 'e:dados_empurrar(${nome(b, 'n', 'a lista')}, ${v('v')})');
      case 'lista_tirar':
        p(r, 'e:dados_remover(${nome(b, 'n', 'a lista')}, ${v('i')})');
      case 'lista_mudar':
        p(r, 'e:dados_definir(${nome(b, 'n', 'a lista')}, ${v('i')}, ${v('v')})');
      case 'lista_limpar':
        p(r, 'e:dados_limpar(${nome(b, 'n', 'a lista')})');
      case 'para_cada':
        p(r, 'for _, item in lista(${nome(b, 'n', 'a lista')}) do');
        listas++;
        repetido(b, r + 1);
        listas--;
        p(r, 'end');
      case 'falar':
        if (fala()) p(r, 'falar(${texto(b['q'])}, ${texto(b['v'])})');
      case 'perguntar':
        final pode = fala();
        final resp = [for (final k in const ['a', 'b', 'c', 'd', 'e', 'f']) if (b.containsKey(k)) texto(b[k])].join(', ');
        var qual = 'perguntar(${texto(b['q'])}, ${texto(b['v'])}, $resp)';
        if (pode && b.containsKey('r')) {
          final onde = variavel(b['r']);
          p(r, '$onde = $qual');
          qual = variavel(b['r'], ler: true);
        }
        p(r, 'if ${pode ? '$qual == 1' : 'false'} then');
        corpo(b['corpo'], r + 1);
        if (b['senao'] is List) {
          p(r, 'else');
          corpo(b['senao'], r + 1);
        }
        p(r, 'end');
      case 'dialogo':
        p(r, 'e:dialogo(${nome(b, 'n', 'o diálogo')})');
      case 'missao':
        final id = '${b['n'] ?? ''}'.trim();
        if (!RegExp(r'^[a-z0-9_]{1,24}$').hasMatch(id)) return problema('escolha a missão');
        final q = 'jogo.quest_$id';
        p(r, b['f'] == 'comecar' ? 'if $q == 0 then $q = 1 end' : '$q = ${b['f'] == 'terminar' ? 2 : 1}');
      case 'cam_seguir':
        comObjeto(r, b['o'], (r, o) => p(r, 'e:camera_seguir($o.nome)'));
      case 'cam_parar':
        p(r, 'e:camera_seguir()');
      case 'cam_zoom':
        p(r, 'e:camera_zoom(${valor(b['z'], dentro: true)} / 100, ${v('s')})');
        if (b['e'] == true) espera(r, v('s'));
      case 'tremer':
        p(r, 'e:tremer(${v('f')}, ${v('s')})');
      case 'clarao':
        p(r, 'e:efeito("flash", {cor = ${corLua(b['c'])}, duracao = ${v('s')}})');
      case 'particulas':
        final n = nome(b, 'n', 'as partículas');
        comObjeto(r, b['o'], (r, o) => p(r, 'e:particulas($n, $o.x, $o.y${ajuste(b)})'));
      case 'particulas_em':
        p(r, 'e:particulas(${nome(b, 'n', 'as partículas')}, ${v('x')}, ${v('y')}${ajuste(b)})');
      case 'cena':
        final n = nome(b, 'n', 'a cena');
        if (!RegExp(r'^"[a-z0-9_-]{1,40}"$').hasMatch(n)) {
          return problema('para ir a esta cena, o nome dela só pode ter letras minúsculas, números, _ e -');
        }
        p(r, 'e:ir_para($n, "${b['f']}"${b.containsKey('s') ? ', ${v('s')}' : ''})');
      case 'recomecar':
        p(r, 'e:reiniciar_cena()');
      case 'pausar':
        p(r, 'e:pausar()');
      case 'ranking_enviar':
        p(r, 'enviar_pontos(${nome(b, 'n', 'o ranking')}, ${v('v')})');
      case 'ranking_mostrar':
        p(r, 'mostrar_ranking(${nome(b, 'n', 'o ranking')})');
      case 'nuvem_guardar':
        p(r, 'guardar_na_nuvem(${nome(b, 'k', 'um nome para guardar na nuvem')}, ${v('v')})');
      case 'nuvem_ler':
        // Quem joga pela primeira vez não tem nada guardado: a variável fica como está.
        final x = 'ler_da_nuvem(${nome(b, 'k', 'o nome guardado na nuvem')})';
        p(r, 'if $x ~= nil then ${variavel(b['n'])} = $x end');
      case 'jogo_salvar':
        p(r, 'e:salvar_jogo()');
      case 'jogo_carregar':
        p(r, 'e:carregar_jogo()');
      case 'jogo_novo':
        p(r, 'e:novo_jogo()');
      case 'interface':
        p(r, 'e:${b['f']}_interface(${nome(b, 'n', 'a interface')})');
      case 'texto_ui':
        p(r, 'e:mudar_ui(${nome(b, 'id', 'o elemento')}, "texto", ${texto(b['v'])})');
      case 'ui_mudar':
        final id = nome(b, 'id', 'o elemento'), campo = atributosUi[b['a']]!.$2, c = comoMuda(b);
        p(r, c.isEmpty ? 'e:mudar_ui($id, "$campo", ${destino(b)}, ${v('s')})' : 'e:interpolar("ui." .. $id .. ".$campo", ${destino(b)}, ${v('s')}$c)');
        if (b['e'] == true) espera(r, quantoDura(b));
      case 'ui_ver':
        p(r, 'e:mudar_ui(${nome(b, 'id', 'o elemento')}, "visivel", ${b['f'] == 'mostrar'})');
      case 'som':
        final n = nome(b, 'n', 'o som');
        p(r, b.containsKey('v') ? 'e:tocar($n, ${valor(b['v'], dentro: true)} / 100)' : 'e:emitir($n)');
      case 'musica':
        p(r, 'e:musica(${nome(b, 'n', 'a música')}${b.containsKey('v') ? ', ${valor(b['v'], dentro: true)} / 100' : ''})');
      case 'sem_musica':
        p(r, 'e:parar_musica()');
      case 'avisar':
        p(r, 'e:avisar(${nome(b, 'n', 'o aviso')})');
      case 'fim':
        p(r, 'e:parar()');
      case 'usar':
        final n = '${b['n']}';
        if (!blocos.any((x) => x['t'] == 'definir' && x['n'] == n)) return problema('não existe "Meu bloco: $n" neste script');
        p(r, 'meus[${textoLua(n)}](e, ${v('v')})');
      case 'nota':
        for (final l in '${b['texto']}'.split('\n')) {
          p(r, '-- $l');
        }
    }
  }

  void evento(Bloco b) {
    atual = b;
    locais.clear();
    lacos = listas = objetos = tiles = 0;
    temOutro = const {'tocar', 'criado', 'sumiu'}.contains(b['t']) || b['t'] == 'clicado' && '${b['quem']}'.trim().isNotEmpty;
    temValor = b['t'] == 'definir';
    _evento = b;
    podeEsperar = !const {'quadro', 'destruido', 'cena_fim'}.contains(b['t']) && !(temValor && _usadoNoTempoTodo('${b['n']}', {}));
    String q(String s) => 'quando($s, function(e)';
    final n = '${b['n'] ?? b['id'] ?? b['quem'] ?? b['k'] ?? ''}'.trim();
    String abre;
    switch (b['t']) {
      case 'comecar':
        abre = q('"comecar"');
      case 'quadro':
        abre = q('"passo"');
      case 'destruido':
        abre = q('"destruido"');
      case 'cena_fim':
        abre = q('"fim_da_cena"');
      case 'botao':
        abre = q('"botao", ${nome(b, 'id', 'o botão')}, "${b['como']}"');
      case 'clicado' when n.isEmpty:
        abre = q('"clicado"');
      case 'tocar' || 'clicado' || 'criado' || 'sumiu':
        abre = 'quando("${b['t']}", ${n.isEmpty ? '' : '${textoLua(n)}, '}function(e, outro)';
      case 'cada':
        var s = b['s'];
        if (s is! num || s <= 0) {
          problema('use um número maior que 0');
          s = 1;
        }
        abre = 'a_cada(${numeroLua(s)}, function(e)';
      case 'tecla':
        abre = q('"tecla", ${nome(b, 'k', 'a tecla')}, "${b['como']}"');
      case 'tela':
        abre = q('"tela", "${b['como']}"');
      case 'aviso':
        abre = q('"aviso", ${nome(b, 'n', 'o aviso')}');
      case 'recado':
        nome(b, 'n', 'o recado');
        abre = q('"evento", ${textoLua('dialogo.$n')}');
      case 'missao_fim':
        nome(b, 'n', 'a missão');
        abre = q('"evento", ${textoLua('quest.$n.completa')}');
      default:
        if (n.isEmpty) problema('dê um nome ao bloco');
        if (blocos.any((x) => !identical(x, b) && x['t'] == 'definir' && x['n'] == b['n'])) problema('já existe um bloco com esse nome');
        abre = 'meus[${textoLua('${b['n']}')}] = function(e, valor)';
    }
    // Botão ou aviso sem nome impediria o jogo de abrir: o evento fica de fora até ser completado.
    final fora = problemas.containsKey(b) && const {'botao', 'tecla', 'aviso', 'recado', 'missao_fim'}.contains(b['t']);
    final inicio = linhas.length;
    p(0, abre);
    final aqui = linhas.length;
    corpo(b['corpo'], 1);
    if (locais.isNotEmpty) {
      linhas.insertAll(aqui, [for (final l in locais.toList()..sort()) '    local $l = 0']);
    }
    p(0, temValor ? 'end' : 'end)');
    p(0, '');
    if (fora) linhas.removeRange(inicio, linhas.length);
  }

  /// "O tempo todo" chama este bloco (direto ou por outro)?
  bool _usadoNoTempoTodo(String nome, Set<String> vistos) {
    if (!vistos.add(nome)) return false;
    bool usa(Object? l) => (l as List? ?? const [])
        .any((b) => b is Map && (b['t'] == 'usar' && b['n'] == nome || usa(b['corpo']) || usa(b['senao'])));
    return blocos.any((b) => usa(b['corpo']) && (b['t'] == 'quadro' || b['t'] == 'definir' && _usadoNoTempoTodo('${b['n']}', vistos)));
  }

  static const _apoio = {
    'ler_x(': 'local function ler_x(o) return o and o.x or 0 end',
    'ler_y(': 'local function ler_y(o) return o and o.y or 0 end',
    'ler_vida(': 'local function ler_vida(o) return o and o:atributo("vida", "atual") or 0 end',
    'lista(': 'local function lista(n) return dados[n] or {} end',
    'tem_na_lista(': 'local function tem_na_lista(n, v)\n'
        '    for _, x in dados[n] or {} do\n'
        '        if x == v then return true end\n'
        '    end\n'
        '    return false\n'
        'end',
    'distancia(e': 'local function distancia(e, o) return o and math.dist(e.x, e.y, o.x, o.y) or 0 end',
    'ler_vel(': 'local function ler_vel(o, k) return o and o:atributo("Velocity", k) or 0 end',
    'ler_desenho(': 'local function ler_desenho(o, k, n) return o and o[k] or n end',
    'sim(': 'local function sim(v) return v ~= nil and v ~= false and v ~= 0 and v ~= "" end',
    'acesa(': 'local function acesa(o, c, k)\n'
        '    if not o then return false end\n'
        '    local v = o:atributo(c, k)\n'
        '    if v == nil then return o:atributo(c, "raio") ~= nil or o:atributo(c, "cor") ~= nil end\n'
        '    return v == true\n'
        'end',
    'andando(': 'local function andando(o)\n'
        '    local x, y = o.vx or o:atributo("Velocity", "vx") or 0, o.vy or o:atributo("Velocity", "vy") or 0\n'
        '    if math.abs(x) + math.abs(y) > 5 then return math.atan2(y, x) end\n'
        '    return nil\n'
        'end',
    'rumo(': 'local function rumo(a, b) return b and math.atan2(b.y - a.y, b.x - a.x) end',
    'angulo_ate(': 'local function angulo_ate(e, o) return o and math.deg(math.atan2(o.y - e.y, o.x - e.x)) or 0 end',
    'virar(': 'local function virar(o, a, mais) if a then o:interpolar("Sprite.rot", a + (mais or 0), 0) end end',
    'atirar(': 'local function atirar(e, n, o, a, v, d)\n'
        '    a = a or o.giro\n'
        '    local x, y = math.cos(a), math.sin(a)\n'
        '    e:clonar(n, o.x + x * d, o.y + y * d, x * v, y * v)\n'
        'end',
    'ler_ui(e': 'local function ler_ui(e, id, k) return e:ler_ui(id, k) or 0 end',
    'andar_ate(e': 'local function andar_ate(e, o, v, perto)\n'
        '    local d = o and math.dist(e.x, e.y, o.x, o.y) or 0\n'
        '    e.vx = d > perto and (o.x - e.x) / d * v or 0\n'
        '    e.vy = d > perto and (o.y - e.y) / d * v or 0\n'
        'end',
  };

  Gerado tudo(bool cabecalho) {
    // Os blocos próprios vêm antes de quem os usa.
    for (final b in [...blocos.where((b) => b['t'] == 'definir'), ...blocos.where((b) => b['t'] != 'definir')]) {
      if (dorme(b)) continue;
      evento(b);
    }
    // Guardar os últimos dados tem um custo: só para quem os lê depois.
    final gavetas = RegExp(r'e:lembrado\((?:e\.vars\.)?obj_');
    if (!linhas.any(gavetas.hasMatch)) linhas.removeWhere((l) => l.trim() == _lembrar);
    final codigo = linhas.join('\n');
    final topo = [
      if (cabecalho) '-- Feito com blocos no editor da Veyra. Mude pelos blocos: o que for escrito aqui se perde.',
      for (final a in _apoio.entries) if (codigo.contains(a.key)) a.value,
      if (codigo.contains('meus[')) 'local meus = {}',
    ];
    return Gerado('${[...topo, if (topo.isNotEmpty) '', codigo].join('\n').trimRight()}\n', problemas);
  }
}

Gerado gerarLua(List<Bloco> blocos, {bool cabecalho = true}) => _Gerador(blocos).tudo(cabecalho);

// ---------- mexer nos blocos ----------

/// A lista (e a posição) onde o bloco está.
(List<dynamic>, int)? achar(List<dynamic> l, Bloco b) {
  for (var i = 0; i < l.length; i++) {
    final x = l[i] as Map;
    if (identical(x, b)) return (l, i);
    for (final k in const ['corpo', 'senao']) {
      if (x[k] is List) {
        final r = achar(x[k] as List, b);
        if (r != null) return r;
      }
    }
  }
  return null;
}

/// O bloco `b` contém a lista `l` (em qualquer nível)?
bool contem(Bloco b, List<dynamic> l) => const ['corpo', 'senao'].any((k) {
      final f = b[k];
      return f is List && (identical(f, l) || f.any((x) => contem(x as Bloco, l)));
    });

/// Põe `b` em `destino[pos]`, tirando de onde estava. `false` se não cabe (dentro dele mesmo).
bool mover(List<dynamic> raiz, Bloco b, List<dynamic> destino, int pos) {
  if (contem(b, destino)) return false;
  final de = achar(raiz, b);
  if (de != null) {
    if (identical(de.$1, destino) && de.$2 < pos) pos--;
    de.$1.removeAt(de.$2);
  }
  destino.insert(pos.clamp(0, destino.length), b);
  return true;
}

/// Nome de lista que o motor aceita: letras minúsculas sem acento, números e _.
String nomeDeLista(String s) {
  final l = localLua(s.trim().toLowerCase()).toLowerCase();
  return l.length > 30 ? l.substring(0, 30) : l;
}

/// Todos os nomes de um tipo já usados nos blocos (avisos, variáveis locais e do objeto).
Set<String> usados(List<Bloco> blocos, String tipo) {
  final r = <String>{};
  void ver(Object? x) {
    if (x is List) {
      x.forEach(ver);
    } else if (x is Map) {
      if (tipo == 'aviso' && (x['t'] == 'aviso' || x['t'] == 'avisar')) r.add('${x['n']}');
      if (tipo == 'bloco' && x['t'] == 'definir') r.add('${x['n']}');
      if (tipo == 'nuvem' && '${x['t']}'.startsWith('nuvem_')) r.add('${x['k']}');
      if (tipo == 'lista' && ('${x['t']}'.startsWith('lista_') || x['t'] == 'para_cada' || '${x['v']}'.startsWith('lista_'))) r.add('${x['n']}');
      if (x['v'] == 'var' && x['onde'] == tipo) r.add('${x['n']}');
      // variáveis de objeto: "guarda:jogo", "guarda:local"…
      if (tipo == 'guarda:${x['onde']}' && x['v'] == null) r.add('${x['n']}');
      x.values.forEach(ver);
    }
  }

  ver(blocos);
  return r..remove('');
}

// ---------- scripts prontos ----------

Bloco _b(String t, [Map<String, dynamic> campos = const {}, List<Bloco>? corpo, List<Bloco>? senao]) =>
    {...novoBloco(t), ...campos, if (corpo != null) 'corpo': <dynamic>[...corpo], if (senao != null) 'senao': <dynamic>[...senao]};

/// Comportamentos prontos: entram no script como blocos comuns, para mexer à vontade.
final Map<String, (String, List<Bloco> Function())> prontos = {
  'andar': ('Andar com o controle', () => [
        _b('quadro', {}, [_b('controle', {'v': 140})]),
      ]),
  'seguir': ('Inimigo que persegue de perto', () => [
        _b('quadro', {}, [
          _b('guardar', {'o': {'o': 'perto', 'f': 'jogador', 'd': 180}, 'g': {'onde': 'local', 'n': 'alvo'}}),
          _b('se', {'c': {'v': 'existe', 'o': {'o': 'var', 'onde': 'local', 'n': 'alvo'}}},
              [_b('seguir', {'o': {'o': 'var', 'onde': 'local', 'n': 'alvo'}, 'v': 70, 'd': 14})], [_b('parado')]),
        ]),
      ]),
  'moeda': ('Moeda que se pega', () => [
        _b('tocar', {'quem': 'jogador'}, [
          _b('var_somar', {'v': 1, 'n': _var('jogo', 'moedas')}),
          _b('particulas', {'n': 'brilho', 'q': 14}),
          _b('destruir'),
        ]),
      ]),
  'flutuar': ('Flutuar para cima e para baixo', () => [
        _b('comecar', {}, [
          _b('sempre', {}, [
            _b('aos_poucos', {'a': 'y', 'v': {'v': 'conta', 'op': '-', 'a': {'v': 'attr', 'a': 'y', 'o': {'o': 'eu'}}, 'b': 6}, 's': 0.7}),
            _b('aos_poucos', {'a': 'y', 'v': {'v': 'conta', 'op': '+', 'a': {'v': 'attr', 'a': 'y', 'o': {'o': 'eu'}}, 'b': 6}, 's': 0.7}),
          ]),
        ]),
      ]),
  'conversa': ('Personagem que conversa', () => [
        _b('tocar', {'quem': 'jogador'}, [
          _b('falar', {'q': 'Ana', 'v': 'Oi! Que bom te ver.'}),
          _b('perguntar', {'q': 'Ana', 'v': 'Quer uma moeda?', 'a': 'Quero', 'b': 'Não, obrigado'}, [
            _b('var_somar', {'v': 1, 'n': _var('jogo', 'moedas')}),
            _b('particulas', {'n': 'confete'}),
          ], [_b('falar', {'q': 'Ana', 'v': 'Tudo bem!'})]),
        ]),
      ]),
  'ir_ao_toque': ('Andar até onde tocar', () => [
        _b('tela', {}, [
          _b('particulas_em', {'n': 'brilho', 'x': {'v': 'toque', 'q': 'x'}, 'y': {'v': 'toque', 'q': 'y'}, 'q': 6}),
          _b('ir', {'x': {'v': 'toque', 'q': 'x'}, 'y': {'v': 'toque', 'q': 'y'}, 's': 0.5}),
        ]),
      ]),
  'mundo': ('Gerar um mundo por semente', () => [
        _b('comecar', {}, [
          _b('nota', {'texto': '1 água, 2 areia, 3 grama, 4 pedra: a ordem dos tiles na paleta do mapa'}),
          _b('semente', {'n': 42}),
          _b('para_tile', {}, [
            _b('var_mudar', {
              'n': _var('local', 'altura'),
              'v': {'v': 'ruido', 'x': {'v': 'do_tile', 'q': 'coluna'}, 'y': {'v': 'do_tile', 'q': 'linha'}, 's': 14},
            }),
            _b('se', {'c': _comparar(_var('local', 'altura'), '<', 42)}, [_b('tile_celula', {'k': 1})], [
              _b('se', {'c': _comparar(_var('local', 'altura'), '<', 47)}, [_b('tile_celula', {'k': 2})], [
                _b('se', {'c': _comparar(_var('local', 'altura'), '<', 64)}, [_b('tile_celula', {'k': 3})], [_b('tile_celula', {'k': 4})]),
              ]),
            ]),
          ]),
        ]),
      ]),
  'contador': ('Contador de cliques', () => [
        _b('comecar', {}, [
          _b('criar', {'f': 'texto', 'x': 400, 'y': 120, 'txt': 'Cliques: 0', 'g': {'onde': 'objeto', 'n': 'placar'}}),
        ]),
        _b('tela', {}, [
          _b('var_somar', {'n': _var('objeto', 'cliques'), 'v': 1}),
          _b('escrever', {
            'v': {'v': 'juntar', 'a': 'Cliques: ', 'b': _var('objeto', 'cliques')},
            'o': {'o': 'var', 'onde': 'objeto', 'n': 'placar'},
          }),
        ]),
      ]),
  'construir': ('Pôr tiles onde tocar', () => [
        _b('tela', {}, [_b('tile_por')]),
      ]),
  'volta': ('Voltar no lugar depois de sumir', () => [
        _b('comecar', {}, [
          _b('sempre', {}, [
            _b('guardar', {'o': {'o': 'perto', 'f': 'inimigo', 'd': null}, 'g': {'onde': 'local', 'n': 'alvo'}}),
            _b('esperar_ate', {'c': {'v': 'nao', 'a': {'v': 'existe', 'o': {'o': 'var', 'onde': 'local', 'n': 'alvo'}}}}),
            _b('esperar', {'s': 3}),
            _b('copia_de', {
              'x': {'v': 'attr', 'a': 'x', 'o': {'o': 'var', 'onde': 'local', 'n': 'alvo'}},
              'y': {'v': 'attr', 'a': 'y', 'o': {'o': 'var', 'onde': 'local', 'n': 'alvo'}},
            }),
          ]),
        ]),
      ]),
  'gerador': ('Criar cópias de tempos em tempos', () => [
        _b('cada', {'s': 3}, [
          _b('se', {'c': {'v': 'cmp', 'op': '<', 'a': {'v': 'contar', 'f': 'inimigo'}, 'b': 5}}, [
            _b('copia', {'n': '', 'x': {'v': 'sorteio', 'a': 100, 'b': 700}, 'y': {'v': 'sorteio', 'a': 60, 'b': 380}, 'g': {'onde': 'local', 'n': 'novo'}}),
            _b('particulas', {'n': 'fumaca', 'o': {'o': 'var', 'onde': 'local', 'n': 'novo'}}),
          ]),
        ]),
      ]),
};

/// Troca o nome de uma variável em todos os blocos do script.
void renomearVariavel(Object? x, String onde, String de, String para) {
  if (x is List) {
    for (final y in x) {
      renomearVariavel(y, onde, de, para);
    }
  } else if (x is Map) {
    if (x['v'] == 'var' && x['onde'] == onde && x['n'] == de) x['n'] = para;
    for (final y in x.values) {
      renomearVariavel(y, onde, de, para);
    }
  }
}

const _tiposDeUi = {'texto_ui', 'ui_mudar', 'ui_ver'};

/// Blocos que falam do elemento [id] da interface: o que sai com "Remover deste elemento".
List<Bloco> doElemento(List<dynamic> l, String id) => [
      for (final b in l)
        if (b['id'] == id && (b['t'] == 'botao' || _tiposDeUi.contains(b['t'])))
          b as Bloco
        else
          for (final k in const ['corpo', 'senao'])
            if (b[k] is List) ...doElemento(b[k] as List, id),
    ];

/// Tira do script tudo o que fala do elemento; onde ele era lido fica 0.
void soltarElemento(List<dynamic> l, String id) {
  final fora = doElemento(l, id);
  void valores(Map<dynamic, dynamic> m) {
    for (final e in m.entries.toList()) {
      final v = e.value;
      if (v is! Map) continue;
      v['v'] == 'ui' && v['n'] == id ? m[e.key] = 0 : valores(v);
    }
  }

  void ver(List<dynamic> l) {
    l.removeWhere((b) => fora.any((f) => identical(f, b)));
    for (final b in l) {
      valores(b as Map);
      for (final k in const ['corpo', 'senao']) {
        if (b[k] is List) ver(b[k] as List);
      }
    }
  }

  ver(l);
}

/// O bloco numa linha de texto, para avisos.
String fraseCurta(Bloco b) => definicoes[b['t']]!.frase.replaceAllMapped(RegExp(r'\{(\w+)\}'), (m) {
      final v = b[m[1]], o = definicoes[b['t']]!.campos[m[1]]?.opcoes[v];
      return o ?? (v is Map ? '…' : '$v');
    });

/// Este bloco precisa de "este objeto", que um script que só roda na cena não tem.
bool precisaDeObjeto(Bloco b) {
  bool eu(Object? v) => v is Map && (v['o'] == 'eu' || v['v'] == 'distancia' || v.values.any(eu));
  if (const {'seguir', 'angulo', 'controle', 'parado', 'destruido'}.contains(b['t'])) return true;
  return b.entries.any((e) => eu(e.value));
}

// ---------- valores prontos ----------

typedef Pronta = (String id, String nome, Object valor);

const pilulaRuido = {'v': 'ruido', 'x': {'v': 'do_tile', 'q': 'coluna'}, 'y': {'v': 'do_tile', 'q': 'linha'}, 's': 14};
const pilulaTileEm = {'v': 'tile_em', 'm': '', 'x': {'v': 'attr', 'a': 'x', 'o': {'o': 'eu'}}, 'y': {'v': 'attr', 'a': 'y', 'o': {'o': 'eu'}}};
const pilulasDoItem = <Pronta>[
  ('item', 'item atual', {'v': 'item'}),
  ('item-n', 'item … da lista', {'v': 'lista_item', 'n': '', 'i': 1}),
];
const pilulaRecebida = ('param', 'valor recebido', {'v': 'param'});

/// O que fica no encaixe quando se tira a pílula.
const vazioDe = {Cabe.numero: 0, Cabe.texto: '', Cabe.logico: true, Cabe.tudo: 0, Cabe.objeto: {'o': 'eu'}, Cabe.lista: ''};

/// As pílulas de um tipo que existem em qualquer jogo; os nomes do jogo (variáveis, listas, objetos) quem mostra é que põe.
List<Pronta> pilulasFixas(Cabe t, {bool simbolos = true}) => switch (t) {
  Cabe.numero => [
            ('numero', '10', 10),
            for (final o in operacoes.entries.take(4)) ('conta${o.key}', '… ${o.value} …', {'v': 'conta', 'op': o.key, 'a': 1, 'b': 1}),
            ('sorteio', 'sorteio', {'v': 'sorteio', 'a': 1, 'b': 10}),
            for (final a in atributos.entries)
              if (a.value.$3) ('attr-${a.key}', a.value.$1, {'v': 'attr', 'a': a.key, 'o': {'o': 'eu'}}),
            ('ui', 'opacidade do elemento', {'v': 'ui', 'a': 'opaco', 'n': ''}),
            ('distancia', 'distância até', {'v': 'distancia', 'o': {'o': 'perto', 'f': '', 'd': null}}),
            ('mira', 'ângulo da mira', {'v': 'mira'}),
            ('angulo-ate', 'ângulo até', {'v': 'angulo_ate', 'o': {'o': 'perto', 'f': '', 'd': null}}),
            ('contar', 'quantos existem', {'v': 'contar', 'f': ''}),
            ('ruido', 'ruído', pilulaRuido),
            for (final q in doTile.entries) ('do-tile-${q.key}', q.value, {'v': 'do_tile', 'q': q.key}),
            ('tile-em', 'tile em x y', pilulaTileEm),
            ('tamanho', 'itens na lista', {'v': 'lista_tam', 'n': ''}),
            ('arredondar', 'arredondar', {'v': 'fun', 'f': 'round', 'a': 0}),
            ('toque-x', 'x do toque', {'v': 'toque', 'q': 'x'}),
            ('toque-y', 'y do toque', {'v': 'toque', 'q': 'y'}),
            ('controle-x', 'controle ↔', {'v': 'controle', 'q': 'x'}),
            ('controle-y', 'controle ↕', {'v': 'controle', 'q': 'y'}),
          ],
  Cabe.texto => [('texto', '“texto”', 'texto'), ('juntar', 'juntar … e …', {'v': 'juntar', 'a': 'Pontos: ', 'b': 0}), ('abreviar', 'abreviar … (1K)', {'v': 'abreviar', 'a': 1000}), ('traduzir', 'traduzir …', {'v': 'traduzir', 'a': 'texto'}), ('lingua', 'língua do jogo', {'v': 'lingua'}), ('nome-jogador', 'nome do jogador', {'v': 'nome_jogador'})],
  Cabe.logico => [
            ('verdadeiro', 'verdadeiro', true),
            ('falso', 'falso', false),
            ('comparar', simbolos ? '… > …' : '… maior que …', {'v': 'cmp', 'op': '>', 'a': 0, 'b': 0}),
            ('igual', simbolos ? '… = …' : '… igual a …', {'v': 'cmp', 'op': '==', 'a': 0, 'b': 0}),
            ('e', '… e …', {'v': 'e_ou', 'op': 'and', 'a': true, 'b': true}),
            ('ou', '… ou …', {'v': 'e_ou', 'op': 'or', 'a': true, 'b': true}),
            ('nao', 'não …', {'v': 'nao', 'a': true}),
            ('existe', '… existe', {'v': 'existe', 'o': {'o': 'perto', 'f': '', 'd': null}}),
            ('tem', 'a lista tem …', {'v': 'lista_tem', 'n': '', 'a': 'chave'}),
            ('tecla', 'tecla … apertada', {'v': 'tecla', 'k': 'espaco'}),
            ('tela', 'tela apertada', {'v': 'tela'}),
            ('ligado', 'luz ligada', {'v': 'ligado', 'p': 'luz', 'o': {'o': 'eu'}}),
            ('celular', 'está no celular', {'v': 'celular'}),
            ('na-app', 'está na app da Veyra', {'v': 'na_app'}),
            ('internet', 'tem internet', {'v': 'internet'}),
            ('tem-save', 'tem jogo salvo', {'v': 'tem_save'}),
            ('acao', 'botão de ação', {'v': 'controle', 'q': 'acao'}),
          ],
  Cabe.objeto => [
            ('eu', 'este objeto', {'o': 'eu'}),
            ('outro', 'objeto do evento', {'o': 'outro'}),
            ('perto', 'o mais perto', {'o': 'perto', 'f': '', 'd': null}),
            ('sorteado', 'um qualquer', {'o': 'sorteado', 'f': ''}),
            ('cada', 'objeto da vez', {'o': 'cada'}),
          ],
  _ => const [],
      };

/// Número (aceita vírgula) ou o próprio texto.
Object lerDigitado(String t) => num.tryParse(t.trim().replaceFirst(',', '.')) ?? t;

String numeroCurto(num n) => numeroLua(n).replaceFirst('.', ',');

/// As teclas que se oferecem; qualquer outra pode ser escrita.
final teclasDoJogo = [
  'espaco', 'enter', 'esquerda', 'direita', 'cima', 'baixo', 'W', 'A', 'S', 'D', //
  for (final l in 'BCEFGHIJKLMNOPQRTUVXYZ'.split('')) l,
  for (var n = 0; n <= 9; n++) '$n',
  'shift', 'ctrl', 'tab',
];
