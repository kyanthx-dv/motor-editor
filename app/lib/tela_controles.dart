// "Tela" e "UI": modo de tela, resoluções, tela cheia e controles de toque do jogo, com prévia num aparelho.
// O modelo é Dart puro (testável sem janela); quem guarda e confere o contrato é o player (`estado.tela` e
// `estado.controles`), o editor só escreve o JSON certo e mostra como fica.
import 'dart:math' as math;

import 'package:flutter/gestures.dart' show DragStartBehavior;
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'tema.dart';

/// Tela lógica base do jogo (a mesma do player).
const double larguraBase = 800;
const double alturaBase = 450;
const double _aspectoBase = larguraBase / alturaBase;
const double _aspectoMaximo = 21 / 9;

const modosTela = <(String, String, String)>[
  ('caber', 'Caber', 'No computador mostra o jogo inteiro, com faixas pretas se a janela tiver outra proporção. No celular a tela enche e mostra mais mundo.'),
  ('inteiro', 'Inteiro', 'Como "caber", mas no computador a escala é sempre inteira (pixel nítido).'),
  ('esticar', 'Esticar', 'Enche a tela e deforma a imagem.'),
  ('preencher', 'Preencher', 'Enche a tela sem deformar e corta as bordas.'),
  ('expandir', 'Expandir', 'Enche a tela mostrando mais mundo, também no computador (até 21:9). Bom com câmera.'),
];

/// Tamanho da tela lógica do jogo (o mesmo do player) para um valor de `estado.tela`.
Size tamanhoDaTela(Object? tela) => tela is Map && tela['orientacao'] == 'vertical'
    ? const Size(alturaBase, larguraBase)
    : const Size(larguraBase, alturaBase);

const resolucoesComuns = <(int, int)>[(800, 450), (1280, 720), (1600, 900), (1920, 1080)];
const resolucoesEmPe = <(int, int)>[(450, 800), (540, 960), (720, 1280)];

const coresControle = <(String, List<int>)>[
  ('âmbar', [255, 200, 64]),
  ('branco', [255, 255, 255]),
  ('azul', [90, 190, 255]),
  ('verde', [120, 220, 130]),
  ('vermelho', [240, 100, 90]),
  ('roxo', [190, 140, 255]),
];

/// Um controle de toque de `estado.controles`.
class ControleToque {
  ControleToque({
    required this.tipo,
    this.nome = 'acao',
    this.x = 0.5,
    this.y = 0.5,
    this.raio = 0.12,
    this.opacidade = 0.55,
    this.cor,
    this.flutuante = false,
    Map<String, dynamic>? resto,
  }) : resto = resto ?? <String, dynamic>{};

  /// `direcional` ou `botao`.
  String tipo;
  String nome;
  double x, y, raio, opacidade;
  List<int>? cor;
  bool flutuante;

  /// Campos que o diálogo não edita (por exemplo `zona`): voltam como estavam.
  final Map<String, dynamic> resto;

  bool get direcional => tipo == 'direcional';

  factory ControleToque.novo(String tipo) => tipo == 'direcional'
      ? ControleToque(tipo: tipo, x: 0.14, y: 0.74, raio: 0.13)
      : ControleToque(tipo: tipo, nome: 'acao', x: 0.88, y: 0.76, raio: 0.11);

  static const _conhecidos = {'tipo', 'nome', 'x', 'y', 'raio', 'opacidade', 'cor', 'flutuante'};

  factory ControleToque.deJson(Map<String, dynamic> j) {
    final tipo = j['tipo'] == 'direcional' ? 'direcional' : 'botao';
    final base = ControleToque.novo(tipo);
    double num_(String k, double padrao) => j[k] is num ? (j[k] as num).toDouble() : padrao;
    List<int>? cor;
    final c = j['cor'];
    if (c is List && c.length == 3 && c.every((e) => e is num)) {
      cor = [for (final e in c) (e as num).round().clamp(0, 255).toInt()];
    }
    return ControleToque(
      tipo: tipo,
      nome: j['nome'] is String ? j['nome'] as String : base.nome,
      x: num_('x', base.x),
      y: num_('y', base.y),
      raio: num_('raio', base.raio),
      opacidade: num_('opacidade', 0.55),
      cor: cor,
      flutuante: j['flutuante'] == true,
      resto: {
        for (final e in j.entries)
          if (!_conhecidos.contains(e.key)) e.key: e.value,
      },
    );
  }

  static double _r(double v) => double.parse(v.toStringAsFixed(3));

  Map<String, dynamic> toJson() => {
        'tipo': tipo,
        if (!direcional) 'nome': nome,
        'x': _r(x),
        'y': _r(y),
        'raio': _r(raio),
        'opacidade': _r(opacidade),
        if (cor != null) 'cor': cor,
        if (direcional && flutuante) 'flutuante': true,
        ...resto,
      };

  ControleToque copia() => ControleToque(
        tipo: tipo,
        nome: nome,
        x: x,
        y: y,
        raio: raio,
        opacidade: opacidade,
        cor: cor == null ? null : [...cor!],
        flutuante: flutuante,
        resto: {...resto},
      );
}

final _nomeBotao = RegExp(r'^[A-Za-z0-9_]{1,24}$');

/// `estado.tela` + `estado.controles` de uma cena.
class TelaControles {
  TelaControles({
    this.modo = 'caber',
    this.vertical = false,
    List<(int, int)>? resolucoes,
    this.telaCheia = false,
    this.controles,
  }) : resolucoes = resolucoes ?? <(int, int)>[];

  String modo;

  /// Jogo em pé (450x800). O celular fica travado nesta orientação.
  bool vertical;
  List<(int, int)> resolucoes;
  bool telaCheia;

  /// `null` = o player usa os controles antigos (direcional flutuante na metade esquerda e, com `botao_acao`, ação na direita).
  List<ControleToque>? controles;

  factory TelaControles.deEstado(Map<String, dynamic> estado) {
    var modo = 'caber';
    final res = <(int, int)>[];
    var cheia = false;
    var vertical = false;
    final t = estado['tela'];
    if (t is Map) {
      final m = t['modo'];
      if (m is String && modosTela.any((e) => e.$1 == m)) modo = m;
      final r = t['resolucoes'];
      if (r is List) {
        for (final p in r) {
          if (p is List && p.length == 2 && p[0] is num && p[1] is num) {
            res.add(((p[0] as num).round(), (p[1] as num).round()));
          }
        }
      }
      cheia = t['tela_cheia'] == true;
      vertical = t['orientacao'] == 'vertical';
    }
    List<ControleToque>? ctl;
    final c = estado['controles'];
    if (c is List) {
      ctl = [
        for (final e in c)
          if (e is Map) ControleToque.deJson(Map<String, dynamic>.from(e)),
      ];
    }
    return TelaControles(modo: modo, vertical: vertical, resolucoes: res, telaCheia: cheia, controles: ctl);
  }

  TelaControles copia() => TelaControles(
        modo: modo,
        vertical: vertical,
        resolucoes: [...resolucoes],
        telaCheia: telaCheia,
        controles: controles?.map((c) => c.copia()).toList(),
      );

  /// Troca a orientação e vira as resoluções junto.
  void virar(bool emPe) {
    if (vertical == emPe) return;
    vertical = emPe;
    resolucoes = [for (final r in resolucoes) if ((r.$1 < r.$2) == emPe) r else (r.$2, r.$1)];
  }

  /// Valor de `estado.tela`, ou `null` se tudo está no padrão (a chave some do jogo).
  Map<String, dynamic>? telaJson() {
    if (modo == 'caber' && !vertical && resolucoes.isEmpty && !telaCheia) return null;
    return {
      'modo': modo,
      if (vertical) 'orientacao': 'vertical',
      if (resolucoes.isNotEmpty) 'resolucoes': [for (final r in resolucoes) [r.$1, r.$2]],
      if (telaCheia) 'tela_cheia': true,
    };
  }

  /// Valor de `estado.controles`, ou `null` para usar os controles antigos do player.
  List<Map<String, dynamic>>? controlesJson() => controles?.map((c) => c.toJson()).toList();

  /// Mesmas regras que o player confere ao abrir o jogo.
  List<String> problemas() {
    final p = <String>[];
    if (resolucoes.length > 16) p.add('No máximo 16 resoluções.');
    for (final r in resolucoes) {
      if (r.$1 < 160 || r.$1 > 7680 || r.$2 < 160 || r.$2 > 7680) {
        p.add('Resolução ${r.$1}x${r.$2}: cada lado precisa ficar entre 160 e 7680.');
      }
    }
    final c = controles;
    if (c != null) {
      if (c.length > 8) p.add('No máximo 8 controles.');
      if (c.where((e) => e.direcional).length > 1) p.add('Só pode haver um direcional.');
      for (var i = 0; i < c.length; i++) {
        final e = c[i];
        final q = 'Controle ${i + 1}';
        if (e.x < 0 || e.x > 1 || e.y < 0 || e.y > 1) p.add('$q: x e y vão de 0 a 1.');
        if (e.raio < 0.02 || e.raio > 0.5) p.add('$q: o raio vai de 0,02 a 0,5.');
        if (e.opacidade < 0 || e.opacidade > 1) p.add('$q: a opacidade vai de 0 a 1.');
        if (!e.direcional && !_nomeBotao.hasMatch(e.nome)) {
          p.add('$q: o nome usa letras, números e _ (1 a 24 caracteres).');
        }
      }
    }
    return p;
  }
}

/// Onde a tela do jogo aparece dentro do aparelho, para a prévia.
class GeometriaPrevia {
  GeometriaPrevia({required this.aparelho, required this.area, required this.largura, required this.altura});

  /// O aparelho (ou janela), em pixels da prévia.
  final Rect aparelho;

  /// A tela lógica do jogo, em pixels da prévia (pode passar do aparelho em `preencher`).
  final Rect area;

  /// Tamanho da tela lógica: 800x450 (ou 450x800) na base; quando a tela cresce, acompanha o aparelho.
  final double largura, altura;

  double get escalaX => area.width / largura;
  double get escalaY => area.height / altura;

  Offset centro(ControleToque c) => Offset(area.left + c.x * area.width, area.top + c.y * area.height);

  /// O raio é fração do lado MENOR da tela lógica; em `esticar` vira elipse.
  Offset raios(ControleToque c) {
    final r = c.raio * math.min(largura, altura);
    return Offset(r * escalaX, r * escalaY);
  }

  /// Posição em frações (x, y) da tela lógica para um ponto da prévia.
  Offset fracao(Offset p) => Offset((p.dx - area.left) / area.width, (p.dy - area.top) / area.height);

  /// O controle sob o ponto (o mais próximo, dentro de 1,3 do raio), ou `null`.
  int? acertar(List<ControleToque> cs, Offset p) {
    int? melhor;
    var menor = double.infinity;
    for (var i = 0; i < cs.length; i++) {
      final c = centro(cs[i]);
      final r = raios(cs[i]);
      final dx = (p.dx - c.dx) / (r.dx * 1.3);
      final dy = (p.dy - c.dy) / (r.dy * 1.3);
      final d = math.sqrt(dx * dx + dy * dy);
      if (d <= 1 && d < menor) {
        menor = d;
        melhor = i;
      }
    }
    return melhor;
  }
}

/// Mesma conta do player (`tela::ajuste`, `tela::logica_expandida` e, com [celular], `tela::logica_sem_faixas`).
/// [aspectoAparelho] é o do aparelho deitado; num jogo [vertical] ele aparece em pé.
GeometriaPrevia geometria(String modoPedido, double aspectoAparelho, Size caixa, {bool vertical = false, bool celular = false}) {
  final a = vertical ? 1 / aspectoAparelho : aspectoAparelho;
  final modo = celular && (modoPedido == 'caber' || modoPedido == 'inteiro') ? 'expandir' : modoPedido;
  final double aw, ah;
  if (caixa.width / caixa.height > a) {
    ah = caixa.height;
    aw = ah * a;
  } else {
    aw = caixa.width;
    ah = aw / a;
  }
  final aparelho = Rect.fromLTWH((caixa.width - aw) / 2, (caixa.height - ah) / 2, aw, ah);
  var lw = vertical ? alturaBase : larguraBase;
  var lh = vertical ? larguraBase : alturaBase;
  if (modo == 'expandir') {
    if (celular) {
      // no celular nunca há faixas: cresce o lado que sobrar
      if (a >= lw / lh) {
        lw = lh * a;
      } else {
        lh = lw / a;
      }
    } else if (vertical) {
      lh = lw * (1 / a).clamp(_aspectoBase, _aspectoMaximo);
    } else {
      lw = lh * a.clamp(_aspectoBase, _aspectoMaximo);
    }
  }
  final sx0 = aw / lw;
  final sy0 = ah / lh;
  final double sx, sy;
  switch (modo) {
    case 'esticar':
      sx = sx0;
      sy = sy0;
    case 'preencher':
      sx = sy = math.max(sx0, sy0);
    default:
      sx = sy = math.min(sx0, sy0);
  }
  return GeometriaPrevia(
    aparelho: aparelho,
    area: Rect.fromCenter(center: aparelho.center, width: lw * sx, height: lh * sy),
    largura: lw,
    altura: lh,
  );
}

/// Rótulo, proporção (deitado) e se é celular/tablet (tela sempre cheia).
const _aparelhos = <(String, double, bool)>[
  ('Celular 20:9', 20 / 9, true),
  ('Celular 16:9', 16 / 9, true),
  ('Tablet 4:3', 4 / 3, true),
  ('Monitor 16:9', 16 / 9, false),
  ('Monitor 21:9', 21 / 9, false),
];

Color _corDe(List<int>? c, Color padrao) => c == null ? padrao : Color.fromARGB(255, c[0], c[1], c[2]);

GeometriaPrevia _geometriaDe(TelaControles m, (String, double, bool) aparelho, Size caixa) =>
    // o monitor continua deitado: num jogo em pé o que muda é a janela
    geometria(m.modo, aparelho.$2, caixa, vertical: m.vertical, celular: aparelho.$3);

class _PreviaPainter extends CustomPainter {
  _PreviaPainter(this.modelo, this.aparelho, this.selecionado);
  final TelaControles modelo;
  final (String, double, bool) aparelho;
  final int? selecionado;

  @override
  void paint(Canvas canvas, Size size) {
    final g = _geometriaDe(modelo, aparelho, size);
    canvas.drawRect(g.aparelho, Paint()..color = const Color(0xFF050505));
    canvas.save();
    canvas.clipRect(g.aparelho);
    // Cena de exemplo: céu, chão e uma plataforma, só para dar escala.
    canvas.drawRect(g.area, Paint()..color = const Color(0xFF1A2342));
    final chao = Rect.fromLTWH(g.area.left, g.area.top + g.area.height * 0.84, g.area.width, g.area.height * 0.16);
    canvas.drawRect(chao, Paint()..color = const Color(0xFF365E3C));
    final plataforma = Rect.fromLTWH(
        g.area.left + g.area.width * 0.4, g.area.top + g.area.height * 0.6, g.area.width * 0.15, g.area.height * 0.035);
    canvas.drawRect(plataforma, Paint()..color = const Color(0xFF7A6446));
    final heroi = Rect.fromLTWH(
        g.area.left + g.area.width * 0.3, g.area.top + g.area.height * 0.84 - g.area.height * 0.1, g.area.width * 0.025, g.area.height * 0.1);
    canvas.drawRect(heroi, Paint()..color = const Color(0xFF3CC3FF));
    final lista = modelo.controles;
    if (lista != null) {
      for (var i = 0; i < lista.length; i++) {
        _controle(canvas, g, lista[i], i == selecionado);
      }
    }
    canvas.restore();
    canvas.drawRect(
        g.aparelho.deflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..color = Cores.linha);
  }

  void _controle(Canvas canvas, GeometriaPrevia g, ControleToque c, bool sel) {
    final centro = g.centro(c);
    final r = g.raios(c);
    final cor = _corDe(c.cor, const Color(0xFFFFC840));
    final caixa = Rect.fromCenter(center: centro, width: r.dx * 2, height: r.dy * 2);
    canvas.drawOval(caixa, Paint()..color = const Color(0xFF1E243C).withValues(alpha: c.opacidade * 0.7));
    canvas.drawOval(
        caixa,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = cor.withValues(alpha: math.min(1.0, c.opacidade * 1.4)));
    if (c.direcional) {
      canvas.drawOval(Rect.fromCenter(center: centro, width: r.dx * 0.84, height: r.dy * 0.84),
          Paint()..color = cor.withValues(alpha: c.opacidade));
    } else {
      canvas.drawOval(Rect.fromCenter(center: centro, width: r.dx, height: r.dy), Paint()..color = cor.withValues(alpha: c.opacidade));
      final tp = TextPainter(
        text: TextSpan(text: c.nome, style: const TextStyle(fontSize: 9, color: Colors.white)),
        textDirection: TextDirection.ltr,
        maxLines: 1,
      )..layout(maxWidth: math.max(10.0, r.dx * 2));
      tp.paint(canvas, centro - Offset(tp.width / 2, tp.height / 2));
    }
    if (sel) {
      canvas.drawOval(
          caixa.inflate(4),
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Cores.acento);
    }
  }

  @override
  bool shouldRepaint(covariant _PreviaPainter old) => true;
}

/// Diálogo "Tela". Devolve o modelo novo ou `null` se cancelou.
class DialogoTelaControles extends StatefulWidget {
  const DialogoTelaControles({super.key, required this.inicial});
  final TelaControles inicial;
  @override
  State<DialogoTelaControles> createState() => _DialogoTelaControlesState();
}

class _DialogoTelaControlesState extends State<DialogoTelaControles> {
  late final TelaControles _m = widget.inicial.copia();
  (String, double, bool) _aparelho = _aparelhos.first;
  double _novaL = 1024, _novaA = 576;

  void _mudar(void Function() f) => setState(f);

  void _virar(bool emPe) => _mudar(() {
        _m.virar(emPe);
        if (emPe && !_aparelho.$3) _aparelho = _aparelhos.first;
        if ((_novaL < _novaA) != emPe) {
          final l = _novaL;
          _novaL = _novaA;
          _novaA = l;
        }
      });

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(t.toUpperCase(), style: rotulo(Cores.acento)),
      );

  Widget _secaoTela() {
    final descricao = modosTela.firstWhere((m) => m.$1 == _m.modo).$3;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titulo('Orientação'),
      Wrap(spacing: 4, runSpacing: 4, children: [
        Botao('Horizontal', ativo: !_m.vertical, onPressed: () => _virar(false)),
        Botao('Vertical', ativo: _m.vertical, onPressed: () => _virar(true)),
      ]),
      const SizedBox(height: 6),
      Text(
        _m.vertical
            ? 'Jogo em pé (450x800). O celular fica travado em pé.'
            : 'Jogo deitado (800x450). O celular fica travado deitado.',
        style: mono(10.5, Cores.fraco),
      ),
      _titulo('Ajuste'),
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (final m in modosTela)
          Botao(m.$2, ativo: _m.modo == m.$1, onPressed: () => _mudar(() => _m.modo = m.$1)),
      ]),
      const SizedBox(height: 6),
      Text(descricao, style: mono(10.5, Cores.fraco)),
      const SizedBox(height: 8),
      Row(children: [
        Botao('Abrir em tela cheia: ${_m.telaCheia ? 'sim' : 'não'}',
            ativo: _m.telaCheia, onPressed: () => _mudar(() => _m.telaCheia = !_m.telaCheia), dica: 'Só no computador (F11 alterna no jogo)'),
      ]),
      const SizedBox(height: 8),
      Text('Resoluções da janela (PC). A primeira é a inicial; F10 passa para a próxima.', style: mono(10.5, Cores.fraco)),
      const SizedBox(height: 4),
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (var i = 0; i < _m.resolucoes.length; i++)
          Botao('${_m.resolucoes[i].$1}x${_m.resolucoes[i].$2}  ×',
              dica: 'Remover', onPressed: () => _mudar(() => _m.resolucoes.removeAt(i))),
      ]),
      const SizedBox(height: 4),
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (final r in _m.vertical ? resolucoesEmPe : resolucoesComuns)
          if (!_m.resolucoes.contains(r))
            Botao('+ ${r.$1}x${r.$2}', onPressed: () => _mudar(() => _m.resolucoes.add(r))),
      ]),
      const SizedBox(height: 6),
      Row(children: [
        SizedBox(width: 90, child: CampoNum(rotulo: 'L', valor: _novaL, inteiro: true, min: 160, max: 7680, onValor: (v) => _novaL = v)),
        const SizedBox(width: 6),
        SizedBox(width: 90, child: CampoNum(rotulo: 'A', valor: _novaA, inteiro: true, min: 160, max: 7680, onValor: (v) => _novaA = v)),
        const SizedBox(width: 6),
        Botao('+ Personalizada', onPressed: () => _mudar(() => _m.resolucoes.add((_novaL.round(), _novaA.round())))),
      ]),
    ]);
  }

  Widget _previa() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _titulo('Prévia'),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final a in _aparelhos)
            if (a.$3 || !_m.vertical) Botao(a.$1, ativo: _aparelho == a, onPressed: () => _mudar(() => _aparelho = a)),
        ]),
        const SizedBox(height: 8),
        SizedBox(
          height: 300,
          child: LayoutBuilder(
            builder: (context, caixa) {
              final tam = Size(caixa.maxWidth, caixa.maxHeight);
              return CustomPaint(key: const ValueKey('previa'), size: tam, painter: _PreviaPainter(_m, _aparelho, null));
            },
          ),
        ),
        const SizedBox(height: 6),
        Text(
          _aparelho.$3
              ? (_m.modo == 'preencher'
                  ? 'No modo preencher as bordas do jogo ficam fora do aparelho.'
                  : 'No celular o jogo enche sempre a tela, sem faixas pretas.')
              : 'A área mais clara é a tela do jogo; se sobrar espaço no monitor, ficam faixas pretas.',
          style: mono(10.5, Cores.fraco),
        ),
      ]);

  @override
  Widget build(BuildContext context) {
    final problemas = _m.problemas();
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
      child: Container(
        width: 900,
        constraints: const BoxConstraints(maxHeight: 640),
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('TELA', style: rotulo(Cores.acento)),
          const SizedBox(height: 6),
          Flexible(
            child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                flex: 5,
                child: SingleChildScrollView(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [_secaoTela()]),
                ),
              ),
              const SizedBox(width: 16),
              Expanded(flex: 4, child: _previa()),
            ]),
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 28,
            child: Text(problemas.isEmpty ? '' : problemas.first, style: mono(10.5, Cores.erro), maxLines: 2, overflow: TextOverflow.ellipsis),
          ),
          const SizedBox(height: 6),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
            const SizedBox(width: 6),
            Botao('Aplicar', destaque: true, onPressed: problemas.isEmpty ? () => Navigator.of(context).pop(_m) : null),
          ]),
        ]),
      ),
    );
  }
}

/// Edição de UI no centro do editor: os controles de toque da cena, arrastados direto sobre a tela.
class EdicaoUI extends StatefulWidget {
  const EdicaoUI({super.key, required this.modelo, required this.aoAplicar});
  final TelaControles modelo;
  final void Function(TelaControles) aoAplicar;
  @override
  State<EdicaoUI> createState() => _EdicaoUIState();
}

class _EdicaoUIState extends State<EdicaoUI> {
  late TelaControles _m = widget.modelo.copia();
  int? _sel;
  (String, double, bool) _aparelho = _aparelhos.first;
  bool _arrastando = false;

  @override
  void didUpdateWidget(EdicaoUI velho) {
    super.didUpdateWidget(velho);
    if (_arrastando) return; // o arrasto só vai para a cena quando solta
    _m = widget.modelo.copia();
    if (_sel != null && _sel! >= _lista.length) _sel = null;
  }

  /// Muda e grava na cena (se o player aceitar).
  void _mudar(void Function() f) {
    setState(f);
    if (_m.problemas().isEmpty) widget.aoAplicar(_m);
  }

  void _soltar() {
    if (!_arrastando) return;
    _arrastando = false;
    _mudar(() {});
  }

  List<ControleToque> get _lista => _m.controles ?? const [];

  ControleToque? get _atual {
    final s = _sel;
    final l = _m.controles;
    return (s != null && l != null && s >= 0 && s < l.length) ? l[s] : null;
  }

  void _adicionar(String tipo) => _mudar(() {
        final l = _m.controles ??= [];
        final c = ControleToque.novo(tipo);
        if (_m.vertical) {
          // em pé há menos largura: mais para dentro e mais embaixo
          c.x = c.direcional ? 0.24 : 0.8;
          c.y = 0.86;
          c.raio = c.direcional ? 0.15 : 0.12;
        }
        l.add(c);
        _sel = l.length - 1;
      });

  void _remover() => _mudar(() {
        final s = _sel;
        if (s == null || _m.controles == null) return;
        _m.controles!.removeAt(s);
        _sel = _m.controles!.isEmpty ? null : math.min(s, _m.controles!.length - 1);
      });

  Widget _titulo(String t) => Padding(
        padding: const EdgeInsets.only(top: 12, bottom: 6),
        child: Text(t.toUpperCase(), style: rotulo(Cores.acento)),
      );

  Widget _secaoControles() {
    if (_m.controles == null) {
      // projetos antigos: o player põe um joystick sozinho
      return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        _titulo('Controles'),
        Text('Esta cena usa o joystick automático (projetos antigos).', style: mono(11, Cores.fraco)),
        const SizedBox(height: 8),
        Botao('Tirar o joystick automático', onPressed: () => _mudar(() => _m.controles = [])),
      ]);
    }
    final atual = _atual;
    final jaTemDirecional = _lista.any((c) => c.direcional);
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      _titulo('Controles'),
      Text(_lista.isEmpty ? 'Nenhum controle nesta cena.' : 'Arraste na tela para posicionar. Delete remove o escolhido.',
          style: mono(10.5, Cores.fraco)),
      const SizedBox(height: 8),
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (var i = 0; i < _lista.length; i++)
            Botao(_lista[i].direcional ? 'joystick' : 'botão ${_lista[i].nome}',
                ativo: _sel == i, onPressed: () => setState(() => _sel = i)),
          Botao('+ Joystick', onPressed: (jaTemDirecional || _lista.length >= 8) ? null : () => _adicionar('direcional')),
          Botao('+ Botão', onPressed: _lista.length >= 8 ? null : () => _adicionar('botao')),
        ]),
        if (atual != null) ..._formulario(atual),
    ]);
  }

  List<Widget> _formulario(ControleToque c) => [
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: CampoNum(rotulo: 'x', valor: c.x, min: 0, max: 1, onValor: (v) => _mudar(() => c.x = v))),
          const SizedBox(width: 8),
          Expanded(child: CampoNum(rotulo: 'y', valor: c.y, min: 0, max: 1, onValor: (v) => _mudar(() => c.y = v))),
        ]),
        Row(children: [
          Expanded(child: CampoNum(rotulo: 'raio', valor: c.raio, min: 0.02, max: 0.5, onValor: (v) => _mudar(() => c.raio = v))),
          const SizedBox(width: 8),
          Expanded(child: CampoNum(rotulo: 'opac', valor: c.opacidade, min: 0, max: 1, onValor: (v) => _mudar(() => c.opacidade = v))),
        ]),
        if (!c.direcional)
          CampoTexto(key: ValueKey('nome-$_sel'), rotulo: 'nome', valor: c.nome, onValor: (v) => _mudar(() => c.nome = v)),
        if (c.direcional)
          Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Botao('Flutuante: ${c.flutuante ? 'sim' : 'não'}',
                  ativo: c.flutuante,
                  onPressed: () => _mudar(() => c.flutuante = !c.flutuante),
                  dica: 'A base nasce onde o dedo toca, dentro da zona'),
            ]),
          ),
        Wrap(spacing: 4, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Text('cor', style: mono(11, Cores.fraco)),
          for (final k in coresControle)
            GestureDetector(
              onTap: () => _mudar(() => c.cor = [...k.$2]),
              child: Tooltip(
                message: k.$1,
                child: Container(
                  width: 18,
                  height: 18,
                  decoration: BoxDecoration(
                    color: Color.fromARGB(255, k.$2[0], k.$2[1], k.$2[2]),
                    border: Border.all(color: c.cor != null && c.cor![0] == k.$2[0] && c.cor![1] == k.$2[1] && c.cor![2] == k.$2[2] ? Cores.acento : Cores.linha, width: 2),
                  ),
                ),
              ),
            ),
          const SizedBox(width: 6),
          Botao('Remover controle', onPressed: _remover),
        ]),
      ];

  Widget _previa() => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final a in _aparelhos)
            if (a.$3) Botao(a.$1, ativo: _aparelho == a, onPressed: () => setState(() => _aparelho = a)),
        ]),
        const SizedBox(height: 8),
        Expanded(
          child: LayoutBuilder(
            builder: (context, caixa) {
              final tam = Size(caixa.maxWidth, caixa.maxHeight);
              return Listener(
                onPointerDown: (_) => _foco.requestFocus(),
                child: GestureDetector(
                  key: const ValueKey('previa-ui'),
                  behavior: HitTestBehavior.opaque,
                  dragStartBehavior: DragStartBehavior.down,
                  onPanStart: (d) => setState(() {
                    final i = _geometriaDe(_m, _aparelho, tam).acertar(_lista, d.localPosition);
                    _arrastando = i != null;
                    if (i != null) _sel = i;
                  }),
                  onPanEnd: (_) => _soltar(),
                  onPanCancel: _soltar,
                  onPanUpdate: (d) => setState(() {
                    final c = _atual;
                    if (c == null || !_arrastando) return;
                    final f = _geometriaDe(_m, _aparelho, tam).fracao(d.localPosition);
                    c.x = f.dx.clamp(0.0, 1.0);
                    c.y = f.dy.clamp(0.0, 1.0);
                  }),
                  onTapDown: (d) => setState(() => _sel = _geometriaDe(_m, _aparelho, tam).acertar(_lista, d.localPosition)),
                  child: CustomPaint(size: tam, painter: _PreviaPainter(_m, _aparelho, _sel)),
                ),
              );
            },
          ),
        ),
      ]);

  final FocusNode _foco = FocusNode();

  @override
  void dispose() {
    _foco.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => CallbackShortcuts(
        bindings: {const SingleActivator(LogicalKeyboardKey.delete): _remover},
        child: Focus(
          focusNode: _foco,
          child: Material(
            color: Cores.viewport,
            child: Padding(
              padding: const EdgeInsets.all(10),
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Expanded(child: _previa()),
                const SizedBox(width: 10),
                SizedBox(width: 230, child: SingleChildScrollView(child: _secaoControles())),
              ]),
            ),
          ),
        ),
      );
}
