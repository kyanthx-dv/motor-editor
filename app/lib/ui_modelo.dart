// Modelo do modo UI: as interfaces da cena (`estado.interface` e `estado.interfaces`), a conta de posição igual à do
// player (`ui.rs`) e as edições. Dart puro, sem Flutter: testável sozinho. Quem confere o contrato é o player.
import 'dart:convert';
import 'dart:math' as math;

typedef Json = Map<String, dynamic>;

/// Fonte lisa que vem dentro do player (tem acentos e não precisa estar em `assets/`).
const fontePadrao = 'motor/padrao.ttf';

/// As quatro letras lisas do player: (negrito, itálico) -> arquivo.
const letrasPadrao = <(bool, bool), String>{
  (true, false): fontePadrao,
  (false, false): 'motor/padrao-normal.ttf',
  (false, true): 'motor/padrao-italico.ttf',
  (true, true): 'motor/padrao-negrito-italico.ttf',
};

/// (negrito, itálico) de uma letra lisa do player; `null` se é outra fonte.
(bool, bool)? estiloDaLetra(Object? fonte) => letrasPadrao.entries.where((l) => l.value == fonte).firstOrNull?.key;

/// Imagens brancas que vêm dentro do player (não precisam estar em `assets/`): tomam a cor que o dev escolher.
const imagensProntas = <(String, String)>[
  ('motor/quadrado.png', 'Quadrado'),
  ('motor/arredondado.png', 'Cantos redondos'),
  ('motor/circulo.png', 'Círculo'),
  ('motor/bola.png', 'Bola'),
  ('motor/aro.png', 'Aro'),
];
bool imagemPronta(Object? arquivo) => imagensProntas.any((i) => i.$1 == arquivo);
const _arredondado = 'motor/arredondado.png';

/// Pedaço (em pixels da imagem) que não estica nos cantos de `motor/arredondado.png`.
const _fatiasDoArredondado = 24;

/// Níveis de filhos que o player aceita.
const maxNiveis = 6;

const ancoras = <String, (double, double)>{
  'topo_esq': (0, 0),
  'topo': (0.5, 0),
  'topo_dir': (1, 0),
  'esq': (0, 0.5),
  'centro': (0.5, 0.5),
  'dir': (1, 0.5),
  'base_esq': (0, 1),
  'base': (0.5, 1),
  'base_dir': (1, 1),
};

const efeitos = <(String, String)>[
  ('seco', 'Seco (na hora)'),
  ('fade', 'Aparecer aos poucos'),
  ('deslizar_cima', 'Deslizar para cima'),
  ('deslizar_baixo', 'Deslizar para baixo'),
  ('deslizar_esq', 'Deslizar para a esquerda'),
  ('deslizar_dir', 'Deslizar para a direita'),
  ('zoom', 'Zoom'),
];

class Caixa {
  const Caixa(this.x, this.y, this.w, this.h);
  final double x, y, w, h;
  double get dir => x + w;
  double get base => y + h;
  double get cx => x + w / 2;
  double get cy => y + h / 2;
  bool contem(double px, double py) => px >= x && px <= dir && py >= y && py <= base;
  Caixa mover(double dx, double dy) => Caixa(x + dx, y + dy, w, h);

  Caixa? corte(Caixa o) {
    final l = math.max(x, o.x), t = math.max(y, o.y), r = math.min(dir, o.dir), b = math.min(base, o.base);
    return r > l && b > t ? Caixa(l, t, r - l, b - t) : null;
  }

  @override
  String toString() => 'Caixa($x, $y, $w, $h)';
}

double numero(Object? v, [double padrao = 0]) => v is num && v.isFinite ? v.toDouble() : padrao;

/// Inteiro quando dá: o JSON fica `12`, não `12.0`.
num redondo(double v) {
  final r = double.parse(v.toStringAsFixed(2));
  return r == r.roundToDouble() ? r.toInt() : r;
}

Object? copiar(Object? v) => v == null ? null : jsonDecode(jsonEncode(v));

/// Um elemento já posicionado na tela.
class Disposto {
  const Disposto(this.caminho, this.el, this.caixa, this.pai, this.opacidade, this.recorte, this.fila);

  /// Índices desde a raiz da interface; `[2, 0]` é o primeiro filho do terceiro elemento.
  final List<int> caminho;
  final Json el;
  final Caixa caixa, pai;
  final double opacidade;
  final Caixa? recorte;

  /// `coluna` ou `linha` se o pai arruma os filhos (nesse eixo não dá para arrastar).
  final String? fila;
}

typedef Medir = (double, double) Function(Json el);

List<Object?> _lista(Object? v) => v is List ? v : const [];

bool aparece(Json el) => el['visivel'] != false;

/// Aparece neste aparelho? ([celular] `null` = sem aparelho escolhido, mostra tudo.)
bool noAparelho(Json el, bool? celular) => celular == null || el['so_em'] == null || el['so_em'] == (celular ? 'celular' : 'pc');

(double, double) _tamanho(Json e, Caixa pai, Medir medir) {
  if (e['tipo'] == 'texto') {
    final m = medir(e);
    return (numero(e['w'], m.$1), numero(e['h'], m.$2));
  }
  return (numero(e['w'], pai.w), numero(e['h'], pai.h));
}

/// Mesma conta de `ui::percorrer` do player. Elementos com `visivel: false` só entram se [comOcultos].
List<Disposto> dispor(List<Object?> raiz, double largura, double altura, Medir medir, {bool comOcultos = false, bool? celular}) {
  final saida = <Disposto>[];
  void percorrer(List<Object?> els, Caixa pai, double opac, Caixa? recorte, Json? layout, List<int> base) {
    final fila = layout?['layout'] as String?;
    var cursor = fila == null ? 0.0 : numero(layout!['margem']);
    final espaco = fila == null ? 0.0 : numero(layout!['espaco'], 8);
    for (var i = 0; i < els.length; i++) {
      final e = els[i];
      if (e is! Json) continue;
      final some = !aparece(e) || !noAparelho(e, celular);
      if (some && !comOcultos) continue;
      final (w, h) = _tamanho(e, pai, medir);
      final (ax, ay) = ancoras[e['ancora']] ?? (0.0, 0.0);
      var x = pai.x + ax * (pai.w - w) + numero(e['x']);
      var y = pai.y + ay * (pai.h - h) + numero(e['y']);
      if (fila == 'coluna') {
        y = pai.y + cursor;
        cursor += h + espaco;
      } else if (fila == 'linha') {
        x = pai.x + cursor;
        cursor += w + espaco;
      }
      final caixa = Caixa(x, y, w, h);
      final caminho = [...base, i];
      final o = opac * numero(e['opacidade'], 1) * (some ? 0.35 : 1);
      saida.add(Disposto(caminho, e, caixa, pai, o, recorte, fila));
      final filhos = _lista(e['filhos']);
      if (filhos.isEmpty) continue;
      if (e['recorta'] == true) {
        final novo = recorte == null ? caixa : recorte.corte(caixa);
        if (novo != null) percorrer(filhos, caixa, o, novo, e, caminho);
      } else {
        percorrer(filhos, caixa, o, recorte, e, caminho);
      }
    }
  }

  percorrer(raiz, Caixa(0, 0, largura, altura), 1, null, null, const []);
  return saida;
}

/// `x`/`y` para o elemento ficar em [c] dentro de [pai] com a âncora [ancora].
(double, double) deslocamento(Caixa c, Caixa pai, String ancora) {
  final (ax, ay) = ancoras[ancora] ?? (0.0, 0.0);
  return (c.x - pai.x - ax * (pai.w - c.w), c.y - pai.y - ay * (pai.h - c.h));
}

/// Âncora do terço da tela em que o centro do elemento está: colado na direita, fica na direita em qualquer celular.
String ancoraPerto(Caixa c, Caixa pai) {
  int terco(double v, double ini, double tam) => tam <= 0 ? 0 : ((v - ini) / tam * 3).floor().clamp(0, 2);
  const nomes = [
    ['topo_esq', 'topo', 'topo_dir'],
    ['esq', 'centro', 'dir'],
    ['base_esq', 'base', 'base_dir'],
  ];
  return nomes[terco(c.cy, pai.y, pai.h)][terco(c.cx, pai.x, pai.w)];
}

/// Põe o elemento em [c] (posição e, se [tamanho], largura e altura), trocando a âncora se pedido.
void posicionar(Json el, Caixa c, Caixa pai, {String? ancora, bool tamanho = false}) {
  if (tamanho) {
    el['w'] = redondo(math.max(1, c.w.roundToDouble()));
    el['h'] = redondo(math.max(1, c.h.roundToDouble()));
  }
  final a = ancora ?? (el['ancora'] as String? ?? 'topo_esq');
  final (x, y) = deslocamento(c, pai, a);
  if (a == 'topo_esq') {
    el.remove('ancora');
  } else {
    el['ancora'] = a;
  }
  el['x'] = redondo(x.roundToDouble());
  el['y'] = redondo(y.roundToDouble());
}

/// A menor caixa que contém todas.
Caixa molduraDe(List<Caixa> l) {
  var x = l.first.x, y = l.first.y, d = l.first.dir, b = l.first.base;
  for (final c in l.skip(1)) {
    x = math.min(x, c.x);
    y = math.min(y, c.y);
    d = math.max(d, c.dir);
    b = math.max(b, c.base);
  }
  return Caixa(x, y, d - x, b - y);
}

/// Mesmo espaço entre as caixas, de lado ou de cima a baixo; as das pontas ficam. A ordem devolvida é a recebida.
List<Caixa> distribuir(List<Caixa> l, bool lado) {
  if (l.length < 3) return l;
  double ini(Caixa c) => lado ? c.x : c.y;
  double tam(Caixa c) => lado ? c.w : c.h;
  final ordem = [for (var i = 0; i < l.length; i++) i]..sort((a, b) => ini(l[a]).compareTo(ini(l[b])));
  final f = molduraDe(l);
  final vao = (tam(f) - l.fold(0.0, (s, c) => s + tam(c))) / (l.length - 1);
  final r = [...l];
  var p = ini(f);
  for (final i in ordem) {
    r[i] = lado ? Caixa(p, l[i].y, l[i].w, l[i].h) : Caixa(l[i].x, p, l[i].w, l[i].h);
    p += tam(l[i]) + vao;
  }
  return r;
}

/// Puxa a caixa para as bordas e o centro das [guias] quando ela passa perto. Devolve a caixa e as linhas acertadas
/// (`true` = vertical).
(Caixa, List<(bool, double)>) encaixar(Caixa c, List<Caixa> guias, double perto) {
  double? melhorX, melhorY, linhaX, linhaY;
  for (final g in guias) {
    for (final alvo in [g.x, g.cx, g.dir]) {
      for (final p in [c.x, c.cx, c.dir]) {
        final d = alvo - p;
        if (d.abs() <= perto && (melhorX == null || d.abs() < melhorX.abs())) {
          melhorX = d;
          linhaX = alvo;
        }
      }
    }
    for (final alvo in [g.y, g.cy, g.base]) {
      for (final p in [c.y, c.cy, c.base]) {
        final d = alvo - p;
        if (d.abs() <= perto && (melhorY == null || d.abs() < melhorY.abs())) {
          melhorY = d;
          linhaY = alvo;
        }
      }
    }
  }
  return (
    c.mover(melhorX ?? 0, melhorY ?? 0),
    [if (linhaX != null) (true, linhaX), if (linhaY != null) (false, linhaY)],
  );
}

final _nome = RegExp(r'^[a-z0-9_]{1,24}$');
bool nomeDeInterfaceValido(String n) => _nome.hasMatch(n);

/// "Loja do Zé" -> "loja_do_ze".
String arrumarNome(String t) {
  const de = 'áàâãäéèêëíìîïóòôõöúùûüçñ', para = 'aaaaaeeeeiiiiooooouuuucn';
  final b = StringBuffer();
  for (final c in t.trim().toLowerCase().split('')) {
    final i = de.indexOf(c);
    b.write(i >= 0 ? para[i] : (RegExp('[a-z0-9_]').hasMatch(c) ? c : (c == ' ' || c == '-' ? '_' : '')));
  }
  final r = b.toString();
  return r.length > 24 ? r.substring(0, 24) : r;
}

final _varNoTexto = RegExp(r'\{([A-Za-z_][A-Za-z0-9_]*)\}');

/// Texto com `{variavel}` trocada pelo valor inicial dela.
String expandirTexto(String t, Map<String, dynamic> vars) => t.replaceAllMapped(_varNoTexto, (m) {
      final v = vars[m[1]];
      if (v == null) return m[0]!;
      return v is double && v == v.roundToDouble() ? '${v.toInt()}' : '$v';
    });

final _numeroNoTexto = RegExp(r'\d+(?:\.\d+)?');

/// O texto como aparece no jogo: variáveis trocadas e, com `abreviar`, 1540 como 1.5K.
String textoPronto(Map<dynamic, dynamic> e, Map<String, dynamic> vars) {
  final t = expandirTexto('${e['texto'] ?? ''}', vars);
  if (e['abreviar'] != true) return t;
  return t.replaceAllMapped(_numeroNoTexto, (m) {
    var n = double.parse(m[0]!);
    if (n < 1000) return m[0]!;
    var letra = '';
    for (final l in const ['K', 'M', 'B', 'T']) {
      if (n < 1000) break;
      n /= 1000;
      letra = l;
    }
    final v = (n * 10 + 1e-9).floor() / 10;
    return '${v == v.roundToDouble() ? v.toInt() : v}$letra';
  });
}

/// Camadas da sombra, como `ui::camadas_da_sombra` do player: quanto cada uma cresce e a opacidade dela.
List<(double, double)> camadasDaSombra(double suave, double alfa) {
  final s = suave.round();
  if (s < 1) return [(0, alfa)];
  final n = (2 * s).clamp(2, 20);
  var feito = 0.0;
  final r = <(double, double)>[];
  for (var i = 0; i <= n; i++) {
    final u = (i + 1) / (n + 1);
    final alvo = alfa.clamp(0.0, 0.995) * u * u * (3 - 2 * u);
    final a = ((1 - (1 - alvo) / (1 - feito)).clamp(0.0, 1.0) * 255).round() / 255;
    if (a <= 0) continue;
    feito = 1 - (1 - feito) * (1 - a);
    r.add(((s * (1 - 2 * i / n)).roundToDouble(), a));
  }
  return r;
}

/// Uma parte do estilo (sombra, borda, imagem) está ligada? `ligado: false` guarda os valores sem desenhar.
bool ligada(Object? parte) => parte is Json && parte['ligado'] != false;

/// `ui::encurtar` do player: tira letras do fim até caber em [max] com reticências.
String encurtarTexto(String t, double max, double Function(String) medir, {bool sempre = false}) {
  if (!sempre && medir(t) <= max) return t;
  var livre = max - medir('…');
  final b = StringBuffer();
  for (final r in t.runes) {
    final c = String.fromCharCode(r);
    livre -= medir(c);
    if (livre < 0) break;
    b.write(c);
  }
  return '${b.toString().trimRight()}…';
}

/// `ui::quebrar_linhas` do player: linhas de até [max], só entre palavras (palavra maior do que a linha é cortada).
List<String> quebrarTexto(String t, double max, double Function(String) medir) {
  final espaco = medir(' ');
  final linhas = <String>[];
  for (final paragrafo in t.split('\n')) {
    var linha = '', usado = 0.0;
    for (final palavra in paragrafo.split(RegExp(r'\s+')).where((p) => p.isNotEmpty)) {
      final w = medir(palavra);
      if (linha.isNotEmpty && usado + espaco + w > max) {
        linhas.add(linha);
        linha = '';
        usado = 0;
      }
      if (linha.isNotEmpty) {
        linha += ' ';
        usado += espaco;
      }
      if (w <= max) {
        linha += palavra;
        usado += w;
        continue;
      }
      for (final r in palavra.runes) {
        final c = String.fromCharCode(r);
        final l = medir(c);
        if (linha.isNotEmpty && usado + l > max) {
          linhas.add(linha);
          linha = '';
          usado = 0;
        }
        linha += c;
        usado += l;
      }
    }
    linhas.add(linha);
  }
  return linhas;
}

/// O que um elemento faz ao ser tocado.
class AcaoToque {
  const AcaoToque(this.tipo, [this.valor = '']);

  /// `nada`, `entrada`, `abrir_interface`, `fechar_interface`, `trocar_interface`, `pausar` ou `propria` (regras do dev).
  final String tipo;
  final String valor;
  bool get deInterface => const {'abrir_interface', 'fechar_interface', 'trocar_interface'}.contains(tipo);

  @override
  bool operator ==(Object o) => o is AcaoToque && o.tipo == tipo && o.valor == valor;
  @override
  int get hashCode => Object.hash(tipo, valor);
  @override
  String toString() => 'AcaoToque($tipo, $valor)';
}

const _acoesDeInterface = ['abrir_interface', 'fechar_interface', 'trocar_interface'];

/// Partes que a engine desenha dentro de um controle: (id, nome). Aparecem como filhos, mas são do dono: só a
/// aparência muda.
const partesDoControle = <String, List<(String, String)>>{
  'joystick': [('bola', 'Bola')],
  'slider': [('preenchimento', 'Parte cheia'), ('bola', 'Botão que desliza')],
  'barra': [('preenchimento', 'Parte cheia')],
  'alternar': [('ligado', 'Fundo ligado'), ('bola', 'Botão que desliza')],
};

/// Tira da parte tudo o que o dev mudou.
void parteAoPadrao(Json e, String parte) {
  if (parte == 'bola') {
    e
      ..remove('bola')
      ..remove('bola_tamanho')
      ..remove('cor_botao');
  } else {
    e.remove(parte);
  }
}

/// Tipos que o botão + cria: (id, nome, explicação, categoria).
const tiposUi = <(String, String, String, String)>[
  ('botao', 'Botão', 'Toca e faz algo: jogar, abrir outra tela, pular', 'Controles'),
  ('joystick', 'Joystick', 'Move o jogador e diz o ângulo', 'Controles'),
  ('analogico', 'Analógico', 'Para qualquer coisa: dá x, y, ângulo, força e se está tocado', 'Controles'),
  ('alternar', 'Interruptor', 'Liga e desliga uma variável', 'Controles'),
  ('slider', 'Deslizante', 'Arrasta para mudar um número (volume, por exemplo)', 'Controles'),
  ('texto', 'Texto', 'Frase fixa ou com variáveis, como "Pontos: {pontos}"', 'Mostrar'),
  ('barra', 'Barra', 'Vida, energia, progresso', 'Mostrar'),
  ('imagem', 'Imagem', 'PNG do projeto', 'Mostrar'),
  ('painel', 'Painel', 'Caixa que guarda outros elementos', 'Organizar'),
  ('coluna', 'Coluna', 'Arruma os filhos de cima para baixo', 'Organizar'),
  ('linha', 'Linha', 'Arruma os filhos lado a lado', 'Organizar'),
];

class ModeloUi {
  ModeloUi(Map<String, dynamic> estadoOriginal, {this.atual}) : estado = Json.from(copiar(estadoOriginal)! as Map) {
    if (atual != null && !interfaces.containsKey(atual)) atual = null;
  }

  static const _chaves = ['interface', 'interfaces', 'vars', 'regras', 'controles', 'editor'];

  final Json estado;

  /// Interface aberta no editor; `null` = a que fica sempre na tela (`estado.interface`).
  String? atual;

  Json get interfaces => estado['interfaces'] is Json ? estado['interfaces'] as Json : const {};
  Json get vars => estado['vars'] is Json ? estado['vars'] as Json : const {};
  List<Object?> get regras => _lista(estado['regras']);

  Json _varsParaMudar() => (estado['vars'] is Json ? estado['vars'] : estado['vars'] = <String, dynamic>{}) as Json;
  List<Object?> _regrasParaMudar() =>
      (estado['regras'] is List ? estado['regras'] : estado['regras'] = <Object?>[]) as List<Object?>;

  /// Configuração da interface nomeada aberta (ou `null` na que fica sempre na tela).
  Json? get config => atual == null ? null : interfaces[atual] as Json?;

  List<Object?> elementosDe(String? nome) =>
      nome == null ? _lista(estado['interface']) : _lista((interfaces[nome] as Json?)?['elementos']);

  List<Object?> get raiz => elementosDe(atual);

  List<Object?> _raizParaMudar() {
    final c = config;
    if (c != null) return (c['elementos'] is List ? c['elementos'] : c['elementos'] = <Object?>[]) as List<Object?>;
    return (estado['interface'] is List ? estado['interface'] : estado['interface'] = <Object?>[]) as List<Object?>;
  }

  Json? em(List<int> caminho) {
    List<Object?> l = raiz;
    Json? e;
    for (final i in caminho) {
      if (i < 0 || i >= l.length || l[i] is! Json) return null;
      e = l[i]! as Json;
      l = _lista(e['filhos']);
    }
    return e;
  }

  /// A lista onde o elemento de [caminho] está.
  List<Object?>? _irmaos(List<int> caminho) {
    if (caminho.isEmpty) return null;
    if (caminho.length == 1) return _raizParaMudar();
    final p = em(caminho.sublist(0, caminho.length - 1));
    return p == null ? null : p['filhos'] as List<Object?>?;
  }

  /// Chaves de `estado` que mudaram em relação a [original] (`null` = a chave sai).
  Map<String, Object?> mudancas(Map<String, dynamic> original) {
    final r = <String, Object?>{};
    for (final k in _chaves) {
      var v = estado[k];
      if (k == 'interfaces' && v is Map && v.isEmpty) v = null;
      if (jsonEncode(v) != jsonEncode(original[k])) r[k] = v;
    }
    return r;
  }

  // ---------- ids ----------

  Set<String> get ids {
    final r = <String>{};
    void ver(List<Object?> l) {
      for (final e in l) {
        if (e is! Json) continue;
        if (e['id'] is String) r.add(e['id'] as String);
        ver(_lista(e['filhos']));
      }
    }

    ver(elementosDe(null));
    for (final n in interfaces.keys) {
      ver(elementosDe(n));
    }
    return r;
  }

  String idLivre(String base, [Set<String>? usados]) {
    final u = usados ?? ids;
    if (!u.contains(base)) return base;
    final raizNome = base.replaceFirst(RegExp(r'_\d+$'), '');
    for (var n = 2;; n++) {
      if (!u.contains('${raizNome}_$n')) return '${raizNome}_$n';
    }
  }

  /// Troca o id e corrige as regras que falam dele. `false` se já existe ou é vazio.
  bool renomear(Json el, String novo) {
    final n = novo.trim();
    final velho = el['id'];
    if (n == velho) return true;
    if (n.isEmpty || ids.contains(n)) return false;
    if (travado(el)) {
      _travados().remove(velho);
      _travados().add(n);
    }
    el['id'] = n;
    for (final r in regras) {
      final q = r is Json ? r['quando'] : null;
      if (q is Json && q['evento'] == 'ui' && q['nome'] == velho) q['nome'] = n;
    }
    return true;
  }

  // ---------- cadeado ----------

  /// Ids trancados: o clique na tela passa por eles e pelos filhos. Fica em `estado.editor`, que o player ignora.
  List<Object?> _travados() {
    final e = (estado['editor'] is Json ? estado['editor'] : estado['editor'] = <String, dynamic>{}) as Json;
    return (e['travados_ui'] is List ? e['travados_ui'] : e['travados_ui'] = <Object?>[]) as List<Object?>;
  }

  bool travado(Json el) {
    final e = estado['editor'];
    final l = e is Json ? e['travados_ui'] : null;
    return el['id'] != null && l is List && l.contains(el['id']);
  }

  void alternarCadeado(Json el) {
    if (el['id'] is! String) el['id'] = idLivre('${el['tipo']}');
    final l = _travados();
    if (!l.remove(el['id'])) l.add(el['id']);
    // Ids que já não existem saem; vazio, a chave some da cena.
    final vivos = ids;
    l.removeWhere((x) => !vivos.contains(x));
    if (l.isEmpty) (estado['editor'] as Json).remove('travados_ui');
    if ((estado['editor'] as Json).isEmpty) estado.remove('editor');
  }

  /// O elemento de [caminho] ou algum pai dele está trancado?
  bool trancado(List<int> caminho) {
    for (var n = 1; n <= caminho.length; n++) {
      final e = em(caminho.sublist(0, n));
      if (e != null && travado(e)) return true;
    }
    return false;
  }

  // ---------- texto de um botão ----------

  /// Onde estão as letras de um elemento: ele mesmo (texto, ou botão do jeito antigo) ou o primeiro filho de texto.
  static Json? textoDe(Json e) {
    if (e['tipo'] == 'texto' || (e['tipo'] == 'botao' && e['texto'] is String)) return e;
    for (final f in _lista(e['filhos'])) {
      if (f is Json && f['tipo'] == 'texto') return f;
    }
    return null;
  }

  /// Botão do jeito antigo: o texto (e as letras dele) vira um filho, no mesmo lugar.
  void separarTexto(Json e) {
    if (e['tipo'] != 'botao' || e['texto'] is! String) return;
    final t = <String, dynamic>{'id': idLivre('${e['id'] ?? 'botao'}_texto'), 'tipo': 'texto', 'texto': e.remove('texto'), 'ancora': 'centro'};
    for (final (de, para) in const [('fonte', 'fonte'), ('tamanho', 'tamanho'), ('cor_texto', 'cor')]) {
      final v = e.remove(de);
      if (v != null) t[para] = v;
    }
    ((e['filhos'] is List ? e['filhos'] : e['filhos'] = <Object?>[]) as List<Object?>).insert(0, t);
  }

  // ---------- variáveis ----------

  /// Declara as variáveis que faltam (o player recusa interface com variável inexistente).
  void garantirVars(Map<String, Object> quais) {
    final faltam = {
      for (final e in quais.entries)
        if (e.key.isNotEmpty && !vars.containsKey(e.key)) e.key: e.value
    };
    if (faltam.isNotEmpty) _varsParaMudar().addAll(faltam);
  }

  void definirTexto(Json el, String texto) {
    el['texto'] = texto;
    garantirVars({for (final m in _varNoTexto.allMatches(texto)) m[1]!: 0});
  }

  String _varLivre(String base) {
    var n = base;
    for (var i = 2; vars.containsKey(n); i++) {
      n = '${base}_$i';
    }
    return n;
  }

  // ---------- criar, apagar, mover ----------

  /// Elemento novo pronto para usar (já com id livre e as variáveis declaradas). [arquivo] só para imagem.
  Json novo(String tipo, {String? arquivo, (int, int)? tamanho}) =>
      // pelo JSON: os mapas de dentro ficam livres para receber qualquer chave depois
      copiar(_novo(tipo, arquivo, tamanho))! as Json;

  Json _novo(String tipo, String? arquivo, (int, int)? tamanho) {
    final id = idLivre(tipo);
    Map<String, dynamic> fundo(List<int> cor, int canto, [double? alfa]) => {
          'imagem': {'arquivo': _arredondado, 'fatias': _fatiasDoArredondado, 'canto': canto, 'cor': cor, if (alfa != null) 'alfa': alfa},
        };
    Map<String, dynamic> vidro() => fundo([40, 46, 66], 14, 0.8);
    Map<String, dynamic> so(List<int> cor) => {
          'imagem': {'cor': cor}
        };
    final alavanca = {
      'estilo': {
        'imagem': {
          'arquivo': 'motor/circulo.png',
          'cor': [150, 150, 160],
          'alfa': 0.35
        }
      },
      'bola': {'arquivo': 'motor/bola.png', 'alfa': 0.85},
    };
    switch (tipo) {
      case 'botao':
        return {
          'id': id,
          'tipo': 'botao',
          'w': 150,
          'h': 50,
          'filhos': [
            {'id': idLivre('${id}_texto'), 'tipo': 'texto', 'texto': 'Botão', 'ancora': 'centro', 'fonte': fontePadrao, 'tamanho': 20}
          ],
          'estilo': fundo([58, 96, 190], 12),
          'hover': so([76, 116, 214]),
          'pressionado': so([40, 70, 146]),
        };
      case 'joystick':
        garantirVars({'${id}_angulo': 0, '${id}_ativo': false});
        return {
          'id': id,
          'tipo': 'joystick',
          'w': 150,
          'h': 150,
          'so_em': 'celular',
          'mover': true,
          ...alavanca,
          'vars': {'angulo': '${id}_angulo', 'ativo': '${id}_ativo'},
        };
      case 'analogico':
        garantirVars({'${id}_x': 0, '${id}_y': 0, '${id}_angulo': 0, '${id}_forca': 0, '${id}_ativo': false});
        return {
          'id': id,
          'tipo': 'joystick',
          'w': 150,
          'h': 150,
          'so_em': 'celular',
          'mover': false,
          ...alavanca,
          'vars': {
            for (final k in ['x', 'y', 'angulo', 'forca', 'ativo']) k: '${id}_$k'
          },
        };
      case 'alternar':
        final v = _varLivre('${id}_ligado');
        garantirVars({v: true});
        return {
          'id': id,
          'tipo': 'alternar',
          'variavel': v,
          'w': 64,
          'h': 32,
          'duracao': 0.15,
          'estilo': {
            'cor': [70, 74, 92],
            'raio': 16
          },
          'ligado': {
            'cor': [80, 200, 120]
          },
        };
      case 'slider':
        final v = _varLivre('${id}_valor');
        garantirVars({v: 50});
        return {
          'id': id,
          'tipo': 'slider',
          'variavel': v,
          'min': 0,
          'max': 100,
          'passo': 1,
          'w': 220,
          'h': 12,
          'estilo': {
            'cor': [40, 44, 60],
            'raio': 6
          },
          'preenchimento': {
            'cor': [255, 200, 64],
            'raio': 6
          },
        };
      case 'texto':
        return {'id': id, 'tipo': 'texto', 'texto': 'Texto', 'fonte': fontePadrao, 'tamanho': 24};
      case 'barra':
        final v = _varLivre('${id}_valor');
        garantirVars({v: 70});
        return {
          'id': id,
          'tipo': 'barra',
          'valor': v,
          'max': 100,
          'w': 200,
          'h': 18,
          'estilo': {
            'cor': [24, 28, 40],
            'raio': 9
          },
          'preenchimento': {
            'cor': [235, 90, 90],
            'raio': 9
          },
        };
      case 'imagem':
        final (iw, ih) = tamanho ?? (64, 64);
        // Imagem grande entra já cabendo na tela.
        final k = math.min(1.0, math.min(300 / iw, 300 / ih));
        return {
          'id': id,
          'tipo': 'imagem',
          'arquivo': arquivo ?? '',
          'w': math.max(1, (iw * k).round()),
          'h': math.max(1, (ih * k).round()),
        };
      case 'coluna':
        return {'id': id, 'tipo': 'painel', 'w': 200, 'h': 220, 'layout': 'coluna', 'margem': 10, 'espaco': 8, 'estilo': vidro(), 'filhos': <Object?>[]};
      case 'linha':
        return {'id': id, 'tipo': 'painel', 'w': 320, 'h': 70, 'layout': 'linha', 'margem': 10, 'espaco': 8, 'estilo': vidro(), 'filhos': <Object?>[]};
      default:
        return {'id': id, 'tipo': 'painel', 'w': 240, 'h': 160, 'estilo': vidro(), 'filhos': <Object?>[]};
    }
  }

  /// Arquivo da imagem do fundo do elemento, se ele tem uma.
  static String? imagemDe(Json e) {
    final est = e['estilo'];
    final im = est is Json ? est['imagem'] : null;
    return im is Json ? im['arquivo'] as String? : null;
  }

  /// Troca a imagem do fundo do elemento sem perder a cor nem os cantos. `null` = só cor, sem imagem.
  static void porImagem(Json e, String? arquivo) {
    final est = (e['estilo'] is Json ? e['estilo'] : e['estilo'] = <String, dynamic>{}) as Json;
    final velha = est['imagem'] is Json ? est['imagem'] as Json : null;
    if (arquivo == null) {
      if (velha == null) return;
      est.remove('imagem');
      final eraPronta = imagemPronta(velha['arquivo']);
      if (eraPronta) {
        est['cor'] = velha['cor'] ?? [255, 255, 255];
        velha['alfa'] == null ? est.remove('alfa') : est['alfa'] = velha['alfa'];
        if (e['forma'] != 'circulo') velha['canto'] == null ? est.remove('raio') : est['raio'] = velha['canto'];
      }
      for (final k in const ['hover', 'pressionado']) {
        final v = e[k];
        if (v is! Json || v['imagem'] is! Json) continue;
        final cor = (v.remove('imagem') as Json)['cor'];
        if (cor != null && eraPronta) v['cor'] = cor;
        if (v.isEmpty) e.remove(k);
      }
      return;
    }
    final pronta = imagemPronta(arquivo);
    final nova = <String, dynamic>{'arquivo': arquivo};
    if (arquivo == _arredondado) {
      nova['fatias'] = _fatiasDoArredondado;
      nova['canto'] = velha?['canto'] ?? math.min(256, math.max(1, numero(est['raio'], 12))).round();
    }
    if (velha != null) {
      // Uma cor posta numa imagem do motor não serve para um PNG colorido, e o contrário também não.
      if (pronta == imagemPronta(velha['arquivo'])) {
        if (velha['cor'] != null) nova['cor'] = velha['cor'];
      }
      if (velha['alfa'] != null) nova['alfa'] = velha['alfa'];
    } else {
      if (pronta && est['cor'] != null) nova['cor'] = est['cor'];
      if (est['alfa'] != null) nova['alfa'] = est['alfa'];
      // O que passou para a imagem sai do fundo (num PNG do projeto fica guardado para quando ele sair).
      if (pronta) {
        est
          ..remove('cor')
          ..remove('alfa')
          ..remove('raio');
      }
    }
    est['imagem'] = nova;
    for (final k in const ['hover', 'pressionado']) {
      final v = e[k];
      if (v is! Json) continue;
      if (v['imagem'] is Json) {
        // A cor de cada estado era da imagem antiga.
        if (!nova.containsKey('cor') && !(v['imagem'] as Json).containsKey('arquivo')) v.remove('imagem');
      } else if (pronta && v['cor'] != null) {
        v['imagem'] = <String, dynamic>{'cor': v.remove('cor')};
      }
      if (v.isEmpty) e.remove(k);
    }
  }

  static bool aceitaFilhos(Json? e) => e != null && e['tipo'] != 'lista';

  int _fundura(Json e) {
    var m = 0;
    for (final f in _lista(e['filhos'])) {
      if (f is Json) m = math.max(m, 1 + _fundura(f));
    }
    return m;
  }

  /// Põe [el] dentro de [pai] (vazio = raiz), no fim (desenha por cima). Devolve o caminho, ou `null` se não cabe.
  List<int>? inserir(Json el, List<int> pai) {
    if (pai.isEmpty) {
      final l = _raizParaMudar()..add(el);
      return [l.length - 1];
    }
    final p = em(pai);
    if (!aceitaFilhos(p) || pai.length + 1 + _fundura(el) > maxNiveis) return null;
    final l = (p!['filhos'] is List ? p['filhos'] : p['filhos'] = <Object?>[]) as List<Object?>..add(el);
    return [...pai, l.length - 1];
  }

  Json? remover(List<int> caminho, {bool comRegras = true}) {
    final l = _irmaos(caminho);
    final e = em(caminho);
    if (l == null || e == null) return null;
    l.removeAt(caminho.last);
    if (comRegras) {
      final fora = <String>{};
      void ver(Json x) {
        if (x['id'] is String) fora.add(x['id'] as String);
        for (final f in _lista(x['filhos'])) {
          if (f is Json) ver(f);
        }
      }

      ver(e);
      if (regras.isNotEmpty) {
        _regrasParaMudar().removeWhere((r) {
          final q = r is Json ? r['quando'] : null;
          return q is Json && q['evento'] == 'ui' && fora.contains(q['nome']);
        });
      }
    }
    return e;
  }

  /// Cópia do elemento com ids novos (e as regras de toque dele copiadas).
  Json clonar(Json el) {
    final c = Json.from(copiar(el)! as Map);
    final usados = ids;
    final novas = <Object?>[];
    void ver(Json x) {
      final velho = x['id'];
      if (velho is String) {
        final n = idLivre(velho, usados);
        usados.add(n);
        x['id'] = n;
        for (final r in regras) {
          final q = r is Json ? r['quando'] : null;
          if (q is Json && q['evento'] == 'ui' && q['nome'] == velho) {
            final copia = copiar(r)! as Json;
            (copia['quando'] as Json)['nome'] = n;
            novas.add(copia);
          }
        }
      }
      for (final f in _lista(x['filhos'])) {
        if (f is Json) ver(f);
      }
    }

    ver(c);
    if (novas.isNotEmpty) _regrasParaMudar().addAll(novas);
    return c;
  }

  List<int>? duplicar(List<int> caminho) {
    final e = em(caminho);
    final l = _irmaos(caminho);
    if (e == null || l == null) return null;
    final c = clonar(e);
    c['x'] = redondo(numero(c['x']) + 16);
    c['y'] = redondo(numero(c['y']) + 16);
    l.insert(caminho.last + 1, c);
    return [...caminho.sublist(0, caminho.length - 1), caminho.last + 1];
  }

  /// Põe o elemento dentro de um painel novo, no lugar dele. [caixa] e [pai] são as posições de agora na tela.
  List<int>? agrupar(List<int> caminho, Caixa caixa, Caixa pai, {double folga = 12}) {
    final e = em(caminho);
    final l = _irmaos(caminho);
    if (e == null || l == null || caminho.length + 1 + _fundura(e) > maxNiveis) return null;
    final p = novo('painel');
    final fora = Caixa(caixa.x - folga, caixa.y - folga, caixa.w + 2 * folga, caixa.h + 2 * folga);
    posicionar(p, fora, pai, ancora: e['ancora'] as String?, tamanho: true);
    l[caminho.last] = p;
    posicionar(e, caixa, fora, ancora: 'topo_esq');
    (p['filhos'] as List).add(e);
    return caminho;
  }

  /// Põe vários irmãos num painel novo, no lugar do primeiro. Devolve o caminho do painel.
  List<int>? agruparVarios(List<List<int>> caminhos, List<Caixa> caixas, Caixa pai, {double folga = 12}) {
    final l = _irmaos(caminhos.first);
    final els = [for (final c in caminhos) em(c)];
    if (l == null || els.contains(null) || els.any((e) => caminhos.first.length + 1 + _fundura(e!) > maxNiveis)) return null;
    final p = novo('painel');
    final m = molduraDe(caixas);
    final fora = Caixa(m.x - folga, m.y - folga, m.w + 2 * folga, m.h + 2 * folga);
    posicionar(p, fora, pai, ancora: els.first!['ancora'] as String?, tamanho: true);
    for (final c in caminhos.reversed) {
      l.removeAt(c.last);
    }
    for (final (i, e) in els.indexed) {
      posicionar(e!, caixas[i], fora, ancora: 'topo_esq');
      (p['filhos'] as List).add(e);
    }
    l.insert(caminhos.first.last, p);
    return caminhos.first;
  }

  /// Muda a ordem entre irmãos (+1 = para a frente). Devolve o caminho novo.
  List<int> reordenar(List<int> caminho, int delta) {
    final l = _irmaos(caminho);
    if (l == null) return caminho;
    final para = (caminho.last + delta).clamp(0, l.length - 1);
    final e = l.removeAt(caminho.last);
    l.insert(para, e);
    return [...caminho.sublist(0, caminho.length - 1), para];
  }

  static bool _dentro(List<int> filho, List<int> pai) {
    if (filho.length < pai.length) return false;
    for (var i = 0; i < pai.length; i++) {
      if (filho[i] != pai[i]) return false;
    }
    return true;
  }

  /// Leva o elemento para dentro de [pai] (vazio = solto na tela). `null` se não pode (ele mesmo, fundo demais).
  List<int>? levarPara(List<int> caminho, List<int> pai) {
    final e = em(caminho);
    if (e == null || _dentro(pai, caminho)) return null;
    if (pai.isNotEmpty && (!aceitaFilhos(em(pai)) || pai.length + 1 + _fundura(e) > maxNiveis)) return null;
    if (pai.length == caminho.length - 1 && _dentro(caminho, pai)) return null;
    final alvo = pai.isEmpty ? null : em(pai);
    remover(caminho, comRegras: false);
    if (alvo == null) {
      final l = _raizParaMudar()..add(e);
      return [l.length - 1];
    }
    ((alvo['filhos'] is List ? alvo['filhos'] : alvo['filhos'] = <Object?>[]) as List<Object?>).add(e);
    return caminhoDe(alvo)! + [(alvo['filhos'] as List).length - 1];
  }

  List<int>? caminhoDe(Json alvo) {
    List<int>? achar(List<Object?> l, List<int> base) {
      for (var i = 0; i < l.length; i++) {
        final e = l[i];
        if (identical(e, alvo)) return [...base, i];
        if (e is Json) {
          final r = achar(_lista(e['filhos']), [...base, i]);
          if (r != null) return r;
        }
      }
      return null;
    }

    return achar(raiz, const []);
  }

  // ---------- o que o toque faz ----------

  List<int> _regrasDe(Json el) => [
        for (var i = 0; i < regras.length; i++)
          if (regras[i] case {'quando': {'evento': 'ui', 'nome': final String n}} when n == el['id']) i
      ];

  AcaoToque acaoDe(Json el) {
    final quais = _regrasDe(el);
    if (quais.isEmpty) return el['entrada'] is String ? AcaoToque('entrada', el['entrada'] as String) : const AcaoToque('nada');
    if (quais.length > 1 || el['entrada'] is String) return const AcaoToque('propria');
    final r = regras[quais.first]! as Json;
    final q = r['quando'] as Json;
    final faz = _lista(r['fazer']);
    final simples = !r.containsKey('se') && (q['tipo'] ?? 'clicou') == _tipoDoToque(el) && faz.length == 1;
    if (!simples || faz.first is! Json) return const AcaoToque('propria');
    final f = faz.first! as Json;
    if (f.length != 1) return const AcaoToque('propria');
    final k = f.keys.first, v = f[k];
    if (k == 'pausar') return const AcaoToque('pausar');
    if (_acoesDeInterface.contains(k) && v is Json && v.length == 1 && v['nome'] is String) return AcaoToque(k, v['nome'] as String);
    return const AcaoToque('propria');
  }

  static const temposDoToque = ['segurar', 'repetir', 'espera', 'atraso', 'progresso'];

  static String _tipoDoToque(Json el) => numero(el['segurar']) > 0 ? 'segurou' : 'clicou';

  /// Muda quando o toque vale: `toque`, `segurar` ou `repetir`. As regras dele passam para o evento certo.
  void definirQuando(Json el, String quando) {
    final antes = _tipoDoToque(el);
    el
      ..remove('segurar')
      ..remove('repetir');
    if (quando == 'segurar') el['segurar'] = 1;
    if (quando == 'repetir') el['repetir'] = 0.3;
    final agora = _tipoDoToque(el);
    if (antes == agora) return;
    for (final i in _regrasDe(el)) {
      final q = (regras[i]! as Json)['quando'] as Json;
      if ((q['tipo'] ?? 'clicou') != antes) continue;
      agora == 'clicou' ? q.remove('tipo') : q['tipo'] = agora;
    }
  }

  /// Troca o que o toque faz. As regras próprias do dev só saem se ele escolher outra ação.
  void definirAcao(Json el, AcaoToque a) {
    if (a.tipo == 'propria') return;
    final quais = _regrasDe(el).reversed.toList();
    if (quais.isNotEmpty) {
      final l = _regrasParaMudar();
      for (final i in quais) {
        l.removeAt(i);
      }
    }
    el.remove('entrada');
    if (a.tipo == 'entrada') {
      // Um controle do jogo vale enquanto o dedo está em cima: os tempos são dos botões que fazem algo uma vez.
      temposDoToque.forEach(el.remove);
      el['entrada'] = a.valor;
      if (!const {'esquerda', 'direita', 'cima', 'baixo', 'acao'}.contains(a.valor)) garantirVars({'botao_${a.valor}': false});
    } else if (a.tipo != 'nada') {
      _regrasParaMudar().add(<String, dynamic>{
        'quando': <String, dynamic>{'evento': 'ui', 'nome': el['id'], if (_tipoDoToque(el) != 'clicou') 'tipo': _tipoDoToque(el)},
        'fazer': <Object?>[
          <String, dynamic>{a.tipo: a.tipo == 'pausar' ? <String, dynamic>{} : <String, dynamic>{'nome': a.valor}}
        ],
      });
    }
  }

  /// Interruptor só muda a variável por regra: cria a que falta.
  void ligarInterruptor(Json el) {
    if (_regrasDe(el).isNotEmpty) return;
    _regrasParaMudar().add(<String, dynamic>{
      'quando': <String, dynamic>{'evento': 'ui', 'nome': el['id']},
      'fazer': <Object?>[
        <String, dynamic>{
          'alternar': <String, dynamic>{'variavel': el['variavel']}
        }
      ],
    });
  }

  // ---------- interfaces ----------

  /// Cria uma interface vazia e a abre. `false` se o nome não vale ou já existe.
  bool criarInterface(String nome) {
    if (!nomeDeInterfaceValido(nome) || interfaces.containsKey(nome)) return false;
    if (estado['interfaces'] is! Json) estado['interfaces'] = <String, dynamic>{};
    interfaces[nome] = <String, dynamic>{
      'elementos': <Object?>[],
      'entrada': <String, dynamic>{'efeito': 'fade', 'duracao': 0.25},
      'saida': <String, dynamic>{'efeito': 'fade', 'duracao': 0.25},
    };
    atual = nome;
    return true;
  }

  void _emCadaAcao(bool Function(Json acao, Json alvo) f) {
    for (final r in regras) {
      if (r is! Json || r['fazer'] is! List) continue;
      (r['fazer'] as List).removeWhere((a) {
        if (a is! Json) return false;
        for (final k in _acoesDeInterface) {
          final v = a[k];
          if (v is Json) return f(a, v);
        }
        return false;
      });
    }
  }

  bool renomearInterface(String de, String para) {
    if (de == para) return true;
    if (!nomeDeInterfaceValido(para) || interfaces.containsKey(para) || !interfaces.containsKey(de)) return false;
    // refaz o mapa para a interface continuar no mesmo lugar da lista
    estado['interfaces'] = <String, dynamic>{for (final e in interfaces.entries) e.key == de ? para : e.key: e.value};
    _emCadaAcao((_, v) {
      if (v['nome'] == de) v['nome'] = para;
      return false;
    });
    if (atual == de) atual = para;
    return true;
  }

  /// Apaga a interface, as regras dos elementos dela e as ações que a abriam (o jogo não abriria com elas).
  void excluirInterface(String nome) {
    if (!interfaces.containsKey(nome)) return;
    final antes = atual;
    atual = nome;
    while (raiz.isNotEmpty) {
      remover([raiz.length - 1]);
    }
    interfaces.remove(nome);
    _emCadaAcao((_, v) => v['nome'] == nome);
    if (regras.isNotEmpty) {
      _regrasParaMudar().removeWhere((r) => r is Json && r['fazer'] is List && (r['fazer'] as List).isEmpty);
    }
    atual = antes == nome ? null : antes;
  }

  // ---------- controles antigos ----------

  /// A cena ainda usa `estado.controles` (ou o joystick automático, quando a chave não existe).
  bool get controlesAntigos => estado['controles'] is! List || (estado['controles'] as List).isNotEmpty;
  bool get joystickAutomatico => estado['controles'] is! List;

  /// Passa os controles de toque antigos para elementos da interface aberta, no mesmo lugar da tela.
  void converterControles(double largura, double altura) {
    final velhos = _lista(estado['controles']);
    final tela = Caixa(0, 0, largura, altura);
    for (final c in velhos) {
      if (c is! Json) continue;
      final direcional = c['tipo'] == 'direcional';
      final r = numero(c['raio'], 0.12) * math.min(largura, altura);
      final caixa = Caixa(numero(c['x'], 0.5) * largura - r, numero(c['y'], 0.5) * altura - r, 2 * r, 2 * r);
      final e = novo(direcional ? 'joystick' : 'botao');
      if (!direcional) {
        final nome = c['nome'] is String ? c['nome'] as String : 'acao';
        e
          ..['forma'] = 'circulo'
          ..['so_em'] = 'celular';
        textoDe(e)!['texto'] = nome == 'acao' ? 'A' : nome;
        porImagem(e, 'motor/circulo.png');
        ((e['estilo'] as Json)['imagem'] as Json)['alfa'] = 0.7;
        definirAcao(e, AcaoToque('entrada', arrumarNome(nome)));
      }
      posicionar(e, caixa, tela, ancora: ancoraPerto(caixa, tela), tamanho: true);
      _raizParaMudar().add(e);
    }
    estado['controles'] = <Object?>[];
  }
}
