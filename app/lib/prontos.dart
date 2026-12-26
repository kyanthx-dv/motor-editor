// O que o editor põe pronto na cena: componentes e objetos. `test/prontos_test.dart` junta tudo em `test/cena-prontos.json`
// e o CI abre essa cena no player: um campo que o jogo não conhece aparece ali, e não no computador de quem o criou.

/// Modelo inicial de cada componente que o runtime reconhece e que o painel da entidade não edita campo a campo.
const modelosComponente = <(String, String, String)>[
  ('Body', 'corpo físico (colisão, gravidade)', '{"raio": 10, "massa": 1, "amortecimento": 0}'),
  ('Controller', 'andar com setas, WASD ou toque', '{"aceleracao": 1700, "velMax": 270}'),
  ('Etiquetas', 'nomes para regras e scripts', '["jogador"]'),
  (
    'Animacao',
    'animação da folha de sprites',
    '{"atual": "andar", "animacoes": {"andar": {"linha": 0, "quadros": 4, "fps": 8}}}'
  ),
  ('vida', 'pontos de vida, dano e cura', '{"atual": 100, "max": 100}'),
  ('Script', 'comportamento em Luau', '{"arquivo": "scripts/meu_script.luau"}'),
  ('IA', 'inimigo que persegue, foge ou patrulha', '{"modo": "perseguir", "alvo": "jogador", "velocidade": 60}'),
  ('Texto', 'escrito no mapa, em cima do objeto', '{"texto": "Olá!", "tamanho": 16, "dy": -30, "contorno": {"grossura": 2, "cor": [0, 0, 0]}}'),
  ('Luz', 'ilumina a cena escura: tocha, poste ou lanterna', '{"raio": 150, "cor": [255, 220, 160]}'),
  ('Armas', 'usa as armas do jogo (menu → Armas…)', '{"tem": []}'),
  ('Falar', 'conversa com o jogador (menu → Diálogos…)', '{"dialogo": "", "chamar": ["tecla", "toque"], "distancia": 70, "texto": "Falar"}'),
  ('Ritmo', 'câmera lenta ou acelerado, só neste objeto', '{"valor": 0.5}'),
  ('Coletavel', 'some ao ser pego pelo jogador', '{"modo": ["tocar"]}'),
];

/// Objetos prontos da janela "Criar objeto": nome, tamanho, cor e componentes (todos conferidos pelo runtime).
const objetosProntos = <String, ({String nome, int w, int h, List<int> cor, Map<String, String> comps})>{
  'jogador': (
    nome: 'jogador',
    w: 32,
    h: 48,
    cor: [87, 179, 245],
    comps: {
      'Body': '{"w": 32, "h": 48, "massa": 1, "amortecimento": 12}',
      'Controller': '{"aceleracao": 3600, "velMax": 280}',
      'Etiquetas': '["jogador"]',
    }
  ),
  'circulo': (nome: 'circulo', w: 40, h: 40, cor: [255, 255, 255], comps: {'Aparencia': '{"imagem": "motor/circulo.png"}'}),
  'texto': (
    nome: 'texto',
    w: 120,
    h: 28,
    cor: [255, 255, 255],
    comps: {
      'Texto': '{"texto": "Olá!", "so": true, "tamanho": 20, "contorno": {"grossura": 2, "cor": [0, 0, 0]}}',
    }
  ),
  'luz': (
    nome: 'luz',
    w: 24,
    h: 24,
    cor: [255, 220, 160],
    comps: {'Aparencia': '{"alfa": 0}', 'Luz': '{"raio": 150, "cor": [255, 220, 160]}'}
  ),
  'chao': (nome: 'chao', w: 400, h: 32, cor: [169, 129, 90], comps: {'Body': '{"w": 400, "h": 32, "massa": 0}'}),
  'inimigo': (
    nome: 'inimigo',
    w: 32,
    h: 32,
    cor: [224, 92, 80],
    comps: {
      'Body': '{"w": 32, "h": 32, "massa": 1}',
      'IA': '{"modo": "perseguir", "alvo": "jogador", "velocidade": 60}',
      'Etiquetas': '["inimigo"]',
    }
  ),
  'coletavel': (
    nome: 'coletavel',
    w: 16,
    h: 16,
    cor: [255, 214, 64],
    comps: {'Coletavel': '{"modo": ["tocar"]}', 'Etiquetas': '["coletavel"]'}
  ),
  'sensor': (
    nome: 'sensor',
    w: 64,
    h: 64,
    cor: [150, 120, 220],
    comps: {'Body': '{"w": 64, "h": 64, "massa": 0, "sensor": true}', 'Etiquetas': '["sensor"]'}
  ),
};
