// As camadas da cena (`estado.camadas`) sem nada de tela: ordem, fundo e nomes. O jogo desenha a lista do fundo para a
// frente; as de `frente: true` ficam por cima do mundo.
import 'dart:convert';

typedef Camada = Map<String, dynamic>;

/// Nome interno do mundo, onde está quem não foi posto em camada nenhuma.
const mundo = '@mundo';

/// Um retângulo deste tamanho cobre a tela com qualquer câmera: é a cor de fundo.
const _longe = -10000, _imenso = 40000;

double _n(Object? v, [double padrao = 0]) => v is num ? v.toDouble() : padrao;

/// Uma cópia para mexer à vontade; quem não tem nome (ou repete um) ganha o seu.
List<Camada> lerCamadas(Object? v) {
  if (v is! List) return [];
  final l = [for (final c in jsonDecode(jsonEncode(v)) as List) if (c is Map) c.cast<String, dynamic>()];
  final vistos = <String>{};
  for (final c in l) {
    final id = c['id'];
    if (id is! String || id.trim().isEmpty || vistos.contains(id)) c['id'] = nomeLivre('camada', vistos);
    vistos.add(c['id'] as String);
  }
  return l;
}

String nomeLivre(String base, Iterable<String> usados) {
  if (!usados.contains(base)) return base;
  for (var i = 2;; i++) {
    if (!usados.contains('$base $i')) return '$base $i';
  }
}

/// Como aparecem no painel: a da frente em cima, o fundo embaixo e o mundo no meio.
List<String> ordemVisual(List<Camada> l) => [
      for (final c in l.reversed) if (c['frente'] == true) c['id'] as String,
      mundo,
      for (final c in l.reversed) if (c['frente'] != true) c['id'] as String,
    ];

/// Põe [id] logo acima de [alvo] (nulo = no fundo de tudo). Passar para cima do mundo é ir para a frente dele.
List<Camada> reordenar(List<Camada> l, String id, String? alvo) {
  if (id == alvo) return l;
  final v = ordemVisual(l)..remove(id);
  final i = alvo == null ? v.length : v.indexOf(alvo);
  v.insert(i < 0 ? v.length : i, id);
  final porId = {for (final c in l) c['id'] as String: c};
  final m = v.indexOf(mundo);
  return [
    for (var k = v.length - 1; k >= 0; k--)
      if (k != m) {...porId[v[k]]!..remove('frente'), if (k < m) 'frente': true},
  ];
}

List<dynamic> _itens(Camada c) => c['itens'] is List ? c['itens'] as List : c['itens'] = <dynamic>[];
bool _ehCor(Object? i) => i is Map && i['x'] == _longe && i['w'] == _imenso;
bool _ehImagem(Object? i) => i is Map && i['forma'] == 'imagem';

/// Cor que cobre a camada toda.
List<int>? corDaCamada(Camada c) {
  final i = (c['itens'] as List?)?.where(_ehCor).firstOrNull;
  final cor = i is Map ? i['cor'] : null;
  return cor is List && cor.length == 3 ? [for (final x in cor) _n(x).round()] : null;
}

void porCorNaCamada(Camada c, List<int>? cor) {
  _itens(c).removeWhere(_ehCor);
  if (cor != null) _itens(c).insert(0, {'x': _longe, 'y': _longe, 'w': _imenso, 'h': _imenso, 'cor': cor});
  if (_itens(c).isEmpty) c.remove('itens');
}

String? imagemDaCamada(Camada c) => (c['itens'] as List?)?.where(_ehImagem).firstOrNull?['arquivo'] as String?;

/// Imagem com a altura da tela; se for estreita e não repetir, cresce até cobrir a largura.
void porImagemNaCamada(Camada c, String? arquivo, {double largura = 1, double altura = 1, double telaW = 800, double telaH = 450}) {
  final repetia = imagemDaCamada(c) == null || c['repetir'] != null;
  _itens(c).removeWhere(_ehImagem);
  c.remove('repetir');
  if (arquivo != null) {
    var k = telaH / altura;
    if (!repetia && largura * k < telaW) k = telaW / largura;
    num curto(double n) => n == n.roundToDouble() ? n.round() : double.parse(n.toStringAsFixed(2));
    final w = curto(largura * k);
    final i = _itens(c).indexWhere(_ehCor);
    _itens(c).insert(i + 1, {'forma': 'imagem', 'arquivo': arquivo, 'x': 0, 'y': 0, 'w': w, 'h': curto(altura * k)});
    if (repetia) c['repetir'] = w;
  }
  if (_itens(c).isEmpty) c.remove('itens');
}

/// Formas escritas à mão, que o painel mostra mas não edita.
int formasDaCamada(Camada c) => (c['itens'] as List?)?.where((i) => !_ehCor(i) && !_ehImagem(i)).length ?? 0;

/// Quanto a camada acompanha o mundo, de lado e de cima para baixo (1 = junto). Nulo se vem de uma variável.
(double, double)? paralaxeDa(Camada c) {
  if (c['paralaxe'] == false) return (1, 1);
  final f = c['fator'];
  if (f == null) return (1, 1);
  if (f is num) return (f.toDouble(), f.toDouble());
  if (f is List && f.length == 2 && f.every((x) => x is num)) return (_n(f[0]), _n(f[1]));
  return null;
}

void porParalaxe(Camada c, double x, double y) {
  c
    ..remove('paralaxe')
    ..remove('fator');
  if (x == y && x == 1) return;
  num curto(double n) => n == n.roundToDouble() ? n.round() : double.parse(n.toStringAsFixed(3));
  c['fator'] = x == y ? curto(x) : [curto(x), curto(y)];
}

/// A camada de cada objeto; os filhos seguem o pai. [propria] = o `Camada.nome` de quem tem.
Map<int, String> camadasDosObjetos(Iterable<int> ids, Map<int, String> propria, int Function(int) pai, List<Camada> l) {
  if (propria.isEmpty) return {};
  final nomes = {for (final c in l) c['id'] as String};
  final r = <int, String>{};
  for (final id in ids) {
    var x = id;
    for (var k = 0; x != 0 && k < 16; k++) {
      final n = propria[x];
      if (n != null) {
        if (nomes.contains(n)) r[id] = n;
        break;
      }
      x = pai(x);
    }
  }
  return r;
}
