// Desenho do modo UI: os elementos da interface como o player os mostra (`ui.rs`), por cima do mapa em cinza, e as
// marcas de edição (seleção, alças, linhas de encaixe). Só apresentação: a posição vem de `ui_modelo.dart`.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'contorno.dart';
import 'luz.dart';
import 'tema.dart';
import 'ui_modelo.dart';
import 'vista.dart';

/// Família da fonte padrão do player dentro do editor.
const familiaPadrao = 'VeyraTexto';

/// Família com que uma fonte do projeto é registrada no editor.
String familiaDe(String arquivo) => switch (estiloDaLetra(arquivo)) {
      (true, false) => familiaPadrao,
      (false, false) => '${familiaPadrao}Normal',
      (false, true) => '${familiaPadrao}Italico',
      (true, true) => '${familiaPadrao}NegritoItalico',
      null => 'ui:$arquivo',
    };

Color corDe(Object? c, [Color padrao = Colors.white]) => c is List && c.length == 3 && c.every((v) => v is num)
    ? Color.fromARGB(255, (c[0] as num).round().clamp(0, 255), (c[1] as num).round().clamp(0, 255), (c[2] as num).round().clamp(0, 255))
    : padrao;

TextPainter _texto(Json e, String t, double opac) {
  final fonte = e['fonte'];
  final cor = corDe(e['cor']).withValues(alpha: opac.clamp(0, 1).toDouble());
  final estilo = fonte is String
      ? TextStyle(fontFamily: familiaDe(fonte), fontSize: numero(e['tamanho'], 20), color: cor)
      // a fonte de pixels tem célula fixa de 7x12
      : TextStyle(fontFamily: 'Consolas', fontFamilyFallback: const ['DejaVu Sans Mono', 'monospace'], fontSize: 12 * numero(e['escala'], 1), color: cor);
  return TextPainter(text: TextSpan(text: t, style: estilo), textDirection: TextDirection.ltr, maxLines: 1)..layout();
}

double _alturaDaLinha(Json e) => e['fonte'] is String ? numero(e['tamanho'], 20) * 1.3 : 14 * numero(e['escala'], 1);

/// O texto partido como o player o mostra (`modo`: auto, uma ou quebrar).
List<String> _linhas(Json e, String t, double largura, double? altura) {
  final modo = e['modo'];
  if (modo != 'uma' && modo != 'quebrar') return [t];
  final ja = <String, double>{};
  double medir(String s) => ja[s] ??= () {
        if (e['fonte'] is! String) return s.characters.length * 7 * numero(e['escala'], 1);
        final p = _texto(e, s, 1);
        final w = p.width;
        p.dispose();
        return w;
      }();
  final max = largura + 0.5;
  if (modo == 'uma') return [encurtarTexto(t.replaceAll('\n', ' '), max, medir)];
  final l = quebrarTexto(t, max, medir);
  if (altura == null) return l;
  final cabem = math.max(1, (altura / _alturaDaLinha(e) + 0.01).floor());
  return l.length <= cabem ? l : [...l.take(cabem - 1), encurtarTexto(l[cabem - 1], max, medir, sempre: true)];
}

/// Tamanho de um texto sem `w`/`h`, como `ui::dimensoes`.
(double, double) medirTexto(Json e, Map<String, dynamic> vars) {
  final t = textoPronto(e, vars);
  if (e['modo'] == 'quebrar' && e['w'] is num) {
    final w = numero(e['w']);
    return (w, _alturaDaLinha(e) * math.max(1, _linhas(e, t, w, null).length));
  }
  if (e['fonte'] is! String) {
    final k = numero(e['escala'], 1);
    return (math.max(1, t.characters.length * 7 * k), 14 * k);
  }
  final p = _texto(e, t, 1);
  final l = p.width;
  p.dispose();
  return (math.max(1, l), numero(e['tamanho'], 20) * 1.3);
}

/// Desenha os elementos em coordenadas da tela do jogo (o `canvas` já vem com o zoom aplicado).
class DesenhoUi {
  DesenhoUi(this.canvas, this.vars, this.imagens);
  final Canvas canvas;
  final Map<String, dynamic> vars;
  final Map<String, ui.Image> imagens;

  static Rect r(Caixa c) => Rect.fromLTWH(c.x, c.y, c.w, c.h);

  RRect _forma(Rect r, double raio) =>
      RRect.fromRectAndRadius(r, Radius.circular(raio.clamp(0, math.max(0, math.min(r.width, r.height) / 2)).toDouble()));

  /// Forma com a sombra e o contorno na ordem do player: sombra, contorno por fora, desenho, contorno por dentro.
  void _comContorno(Json est, Rect r, double opac, {double? raio}) {
    final c = contornoLigado(est['contorno']), neon = neonLigado(est['brilho']);
    if (c == null && neon == null) return forma(est, r, opac);
    void silhueta(Canvas cv, ColorFilter cor) {
      final im = ligada(est['imagem']) ? est['imagem'] : null;
      if (im is Json) {
        DesenhoUi(cv, vars, imagens)._imagem({...im, 'alfa': 1}, r, 1, filtro: cor);
      } else {
        cv.drawRRect(_forma(r, raio ?? numero(est['raio'])), Paint()..colorFilter = cor);
      }
    }

    if (neon != null) desenharHalo(canvas, r, neon, opac, 1, silhueta);
    if (c == null) return forma(est, r, opac);
    if (contornoAtras(c)) {
      forma({'sombra': est['sombra'], 'imagem': est['imagem'], 'raio': est['raio'], 'so_sombra': true}, r, opac);
      desenharContorno(canvas, r, c, opac, silhueta);
      forma({...est, 'sombra': null}, r, opac);
    } else {
      forma(est, r, opac);
      desenharContorno(canvas, r, c, opac, silhueta);
    }
  }

  void forma(Json est, Rect r, double opac) {
    if (r.width <= 0 || r.height <= 0) return;
    final raio = numero(est['raio']);
    final s = ligada(est['sombra']) ? est['sombra'] : null;
    final im = ligada(est['imagem']) ? est['imagem'] : null;
    if (s is Json) {
      final onde = r.shift(Offset(numero(s['x']), numero(s['y'], 4)));
      final cor = corDe(s['cor'], Colors.black);
      for (final (d, alfa) in camadasDaSombra(numero(s['suave']), opac * numero(s['alfa'], 0.5))) {
        final q = onde.inflate(d);
        if (q.width < 1 || q.height < 1) continue;
        if (im is Json) {
          // a sombra de uma imagem é a silhueta dela
          if (imagens[im['arquivo']] == null) continue;
          final f = im['fatias'];
          final maior = f is num ? f.toDouble() : (f is List ? f.fold<double>(0, (m, v) => math.max(m, numero(v))) : 0.0);
          _imagem({...im, 'alfa': 1, if (maior > 0) 'canto': math.max(1, numero(im['canto'], maior) + d).round()}, q, alfa, silhueta: cor);
        } else {
          canvas.drawRRect(_forma(q, math.max(0, raio + d)), Paint()..color = cor.withValues(alpha: alfa));
        }
      }
    }
    if (est['so_sombra'] == true) return;
    if (im is Json) {
      _imagem(im, r, opac);
      return;
    }
    final b = ligada(est['borda']) ? est['borda'] : null;
    final largura = b is Json ? math.max(1.0, numero(b['largura'], 1).roundToDouble()) : 0.0;
    if (est['cor'] != null) {
      final fundo = opac * numero(est['alfa'], 1);
      final miolo = r.deflate(largura);
      if (miolo.width > 0 && miolo.height > 0) {
        final p = Paint();
        final c = corDe(est['cor']);
        if (est['cor2'] != null) {
          final vertical = est['gradiente'] != 'horizontal';
          p.shader = LinearGradient(
            begin: vertical ? Alignment.topCenter : Alignment.centerLeft,
            end: vertical ? Alignment.bottomCenter : Alignment.centerRight,
            colors: [c.withValues(alpha: fundo), corDe(est['cor2']).withValues(alpha: fundo)],
          ).createShader(miolo);
        } else {
          p.color = c.withValues(alpha: fundo);
        }
        canvas.drawRRect(_forma(miolo, math.max(0, raio - largura)), p);
      }
    }
    if (b is Json) {
      canvas.drawRRect(
        _forma(r.deflate(largura / 2), math.max(0, raio - largura / 2)),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = largura
          ..color = corDe(b['cor']).withValues(alpha: opac),
      );
    }
  }

  void _imagem(Json im, Rect r, double opac, {Color? silhueta, ColorFilter? filtro}) {
    final img = imagens[im['arquivo']];
    if (img == null) {
      // ainda lendo ou não existe: um X no lugar
      final p = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Colors.white54;
      canvas
        ..drawRect(r, p)
        ..drawLine(r.topLeft, r.bottomRight, p)
        ..drawLine(r.topRight, r.bottomLeft, p);
      return;
    }
    final p = Paint()
      ..filterQuality = imagemPronta(im['arquivo']) ? FilterQuality.medium : FilterQuality.none
      ..isAntiAlias = false
      ..color = Colors.white.withValues(alpha: (opac * numero(im['alfa'], 1)).clamp(0, 1).toDouble());
    if (filtro != null) {
      p.colorFilter = filtro;
    } else if (silhueta != null) {
      p.colorFilter = ColorFilter.mode(silhueta, BlendMode.srcIn);
    } else if (im['cor'] != null) {
      p.colorFilter = ColorFilter.mode(corDe(im['cor']), BlendMode.modulate);
    }
    final iw = img.width.toDouble(), ih = img.height.toDouble();
    final f = im['fatias'];
    final l = f is num ? [f, f, f, f] : (f is List && f.length == 4 ? f : null);
    if (l == null) {
      canvas.drawImageRect(img, Rect.fromLTWH(0, 0, iw, ih), r, p);
      return;
    }
    // 9-slice: cantos inteiros, o resto estica.
    final e = numero(l[0]), t = numero(l[1]), d = numero(l[2]), b = numero(l[3]);
    final sx = [0.0, e, math.max(e, iw - d), iw], sy = [0.0, t, math.max(t, ih - b), ih];
    final maior = [e, t, d, b].reduce(math.max);
    final canto = im['canto'] is num && maior > 0 ? numero(im['canto']) / maior : 1.0;
    final k = math.min(canto, math.min(r.width / math.max(1, e + d), r.height / math.max(1, t + b)));
    final dx = [r.left, r.left + e * k, r.right - d * k, r.right], dy = [r.top, r.top + t * k, r.bottom - b * k, r.bottom];
    for (var i = 0; i < 3; i++) {
      for (var j = 0; j < 3; j++) {
        final de = Rect.fromLTRB(sx[i], sy[j], sx[i + 1], sy[j + 1]), para = Rect.fromLTRB(dx[i], dy[j], dx[i + 1], dy[j + 1]);
        if (de.width > 0 && de.height > 0 && para.width > 0 && para.height > 0) canvas.drawImageRect(img, de, para, p);
      }
    }
  }

  void texto(Json e, Rect r, double opac) {
    final t = textoPronto(e, vars);
    if (t.isEmpty || opac <= 0) return;
    final linhas = _linhas(e, t, r.width, e['h'] is num ? numero(e['h']) : null);
    if (e['modo'] != 'quebrar') return _linha(e, linhas.first, r, opac);
    final alt = _alturaDaLinha(e);
    for (var i = 0; i < linhas.length; i++) {
      _linha(e, linhas[i], Rect.fromLTWH(r.left, r.top + alt * i, r.width, alt), opac);
    }
  }

  void _linha(Json e, String t, Rect r, double opac) {
    if (t.isEmpty) return;
    final p = _texto(e, t, opac);
    final pixels = e['fonte'] is! String;
    final k = numero(e['escala'], 1);
    final largura = pixels ? t.characters.length * 7 * k : p.width;
    final x = switch (e['alinhar']) { 'centro' => r.center.dx - largura / 2, 'dir' => r.right - largura, _ => r.left };
    // o player centra a altura das maiúsculas
    final base = p.computeDistanceToActualBaseline(TextBaseline.alphabetic);
    final maiuscula = (pixels ? 12 * k : numero(e['tamanho'], 20)) * 0.72;
    canvas.save();
    canvas.translate(x, r.center.dy + maiuscula / 2 - base);
    if (pixels && p.width > 0) canvas.scale(largura / p.width, 1);
    p.paint(canvas, Offset.zero);
    canvas.restore();
    p.dispose();
  }

  double _valor(Object? v, [double padrao = 0]) => v is String ? numero(vars[v], padrao) : numero(v, padrao);

  void elemento(Disposto d, {double extra = 1}) {
    final e = d.el, c = d.caixa, opac = d.opacidade * extra;
    final caixa = r(c);
    final est = e['estilo'] is Json ? e['estilo'] as Json : const <String, dynamic>{};
    canvas.save();
    if (d.recorte != null) canvas.clipRect(r(d.recorte!));
    switch (e['tipo']) {
      case 'texto':
        forma(est, caixa, opac);
        final c = contornoLigado(est['contorno']);
        void letras(Canvas cv, ColorFilter cor) {
          cv.saveLayer(caixa.inflate(numero(c?['grossura']) + 40), Paint()..colorFilter = cor);
          DesenhoUi(cv, vars, imagens).texto(e, caixa, 1);
          cv.restore();
        }

        final neon = neonLigado(est['brilho']);
        if (neon != null) desenharHalo(canvas, caixa.inflate(40), neon, opac, 1, letras);
        // Só o externo existe na letra de pixels, como no player.
        final atras = c != null && (contornoAtras(c) || e['fonte'] is! String);
        if (c != null && atras) desenharContorno(canvas, caixa.inflate(40), {...c, 'lado': 'externo'}, opac, letras);
        texto(e, caixa, opac);
        if (c != null && !atras) desenharContorno(canvas, caixa.inflate(40), c, opac, letras);
      case 'botao':
        _botao(e, caixa, d.el['opacidade'] == null && e['estilo'] == null ? opac * 0.45 : opac);
      case 'imagem':
        _comContorno({
          ...est,
          'imagem': {
            'arquivo': e['arquivo'],
            for (final k in const ['fatias', 'canto', 'cor'])
              if (e[k] != null) k: e[k]
          }
        }, caixa, opac);
      case 'barra':
        _comContorno(est, caixa, opac);
        _barra(e, est, caixa, opac);
      case 'slider':
        _comContorno(est, caixa, opac);
        _slider(e, est, caixa, opac);
      case 'alternar':
        final ligado = vars[e['variavel']] == true;
        forma(ligado ? {...est, 'cor': [80, 200, 120], ...(e['ligado'] is Json ? e['ligado'] as Json : const {})} : est, caixa, opac);
        final lado = math.max(1.0, c.h - 4);
        _bola(e, Offset(ligado ? c.dir - lado / 2 - 2 : c.x + 2 + lado / 2, c.y + 2 + lado / 2), lado, opac);
      case 'joystick':
        _joystick(e, est, caixa, opac);
      case 'lista':
        forma(est, caixa, opac);
        _lista(e, d, extra);
      default:
        _comContorno(est, caixa, opac);
    }
    canvas.restore();
  }

  void _botao(Json e, Rect caixa, double opac) {
    final circulo = e['forma'] == 'circulo';
    final raio = circulo ? math.min(caixa.width, caixa.height) / 2 : 10.0;
    final est = e['estilo'] is Json
        ? {if (circulo) 'raio': raio, ...e['estilo'] as Json}
        : <String, dynamic>{
            'cor': [150, 150, 160],
            'raio': raio,
            'borda': {
              'largura': 2,
              'cor': [230, 230, 240]
            }
          };
    _comContorno(est, caixa, opac);
    final temTexto = '${e['texto'] ?? ''}'.isNotEmpty;
    if (e['icone'] is String) {
      final t = numero(e['icone_tamanho'], math.max(8, math.min(caixa.width, caixa.height) * 0.6));
      final o = temTexto ? Offset(caixa.left + 10, caixa.center.dy - t / 2) : caixa.center - Offset(t / 2, t / 2);
      _imagem({'arquivo': e['icone']}, o & Size(t, t), opac);
    }
    if (temTexto) {
      texto({...e, 'cor': e['cor_texto'], 'alinhar': 'centro'}, caixa, opac);
    }
  }

  void _barra(Json e, Json est, Rect c, double opac) {
    final max = _valor(e['max'], 1);
    final k = max > 0 ? (_valor(e['valor']) / max).clamp(0.0, 1.0) : 0.0;
    if (k <= 0) return;
    final pre = e['preenchimento'] is Json ? e['preenchimento'] as Json : const {'cor': [80, 200, 120]};
    final r = switch (e['direcao']) {
      'esquerda' => Rect.fromLTWH(c.left + c.width * (1 - k), c.top, c.width * k, c.height),
      'cima' => Rect.fromLTWH(c.left, c.top + c.height * (1 - k), c.width, c.height * k),
      'baixo' => Rect.fromLTWH(c.left, c.top, c.width, c.height * k),
      _ => Rect.fromLTWH(c.left, c.top, c.width * k, c.height),
    };
    forma({...pre, 'raio': pre['raio'] ?? est['raio']}, r, opac);
  }

  void _slider(Json e, Json est, Rect c, double opac) {
    final min = numero(e['min']), max = numero(e['max'], 1);
    final k = max > min ? ((_valor(e['variavel'], min) - min) / (max - min)).clamp(0.0, 1.0) : 0.0;
    final pre = e['preenchimento'] is Json ? e['preenchimento'] as Json : const {'cor': [80, 200, 120]};
    if (k > 0) forma({...pre, 'raio': pre['raio'] ?? est['raio']}, Rect.fromLTWH(c.left, c.top, math.max(1, c.width * k), c.height), opac);
    final d = c.height + 8;
    _bola(e, Offset(c.left + c.width * k, c.center.dy), d, opac, borda: const {
      'largura': 2,
      'cor': [40, 40, 60]
    });
  }

  /// A peça que se mexe: imagem ou círculo, no tamanho pedido.
  void _bola(Json e, Offset meio, double lado, double opac, {Json? borda, double doCirculo = 1}) {
    final k = lado * numero(e['bola_tamanho'], 1);
    final r = Rect.fromCenter(center: meio, width: k, height: k);
    if (e['bola'] is Json) return _imagem(e['bola'] as Json, r, opac);
    forma({'cor': e['cor_botao'] ?? const [255, 255, 255], 'raio': k / 2, if (borda != null) 'borda': borda}, r, opac * doCirculo);
  }

  void _joystick(Json e, Json est, Rect c, double opac) {
    final d = math.min(c.width, c.height);
    _comContorno(est, est['contorno'] == null ? c : Rect.fromCenter(center: c.center, width: d, height: d), opac, raio: d / 2);
    if (est['cor'] == null && est['borda'] == null && est['imagem'] == null) {
      forma({
        'cor': [150, 150, 160],
        'raio': d / 2,
        'borda': {
          'largura': 2,
          'cor': [230, 230, 240]
        }
      }, Rect.fromCenter(center: c.center, width: d, height: d), opac * 0.4);
    }
    _bola(e, c.center, d * 0.45, opac, doCirculo: 0.85);
  }

  /// A lista é um modelo repetido: mostra os itens como o player os montaria (não dá para escolher um por um).
  void _lista(Json e, Disposto d, double extra) {
    final itens = e['itens'], modelo = e['modelo'];
    if (itens is! List || modelo is! Json) return;
    final iw = numero(e['item_w'], d.caixa.w), ih = numero(e['item_h'], 40);
    final esp = numero(e['espaco'], 8), m = numero(e['margem'], 8);
    final col = math.max(1, numero(e['colunas'], 1).round());
    canvas.save();
    canvas.clipRect(r(d.caixa));
    for (var i = 0; i < itens.length && i < 64; i++) {
      final item = itens[i];
      if (item is! Json) continue;
      final y = m + (i ~/ col) * (ih + esp);
      if (y > d.caixa.h) break;
      Object? trocar(Object? v) => switch (v) {
            String s => item.entries.fold<String>(s, (t, k) => t.replaceAll('{${k.key}}', '${k.value}')),
            List l => [for (final x in l) trocar(x)],
            Map mm => <String, dynamic>{for (final k in mm.entries) '${k.key}': trocar(k.value)},
            _ => v,
          };
      final el = {...trocar(modelo)! as Json, 'x': m + (i % col) * (iw + esp), 'y': y, 'w': iw, 'h': ih};
      for (final f in dispor([el], d.caixa.w, d.caixa.h, (x) => medirTexto(x, vars))) {
        elemento(
            Disposto(f.caminho, f.el, f.caixa.mover(d.caixa.x, d.caixa.y), f.pai, f.opacidade, null, null), extra: d.opacidade * extra);
      }
    }
    canvas.restore();
  }
}

/// Alças da seleção: fração (x, y) da caixa.
const alcas = <(double, double)>[(0, 0), (0.5, 0), (1, 0), (0, 0.5), (1, 0.5), (0, 1), (0.5, 1), (1, 1)];

/// Deslocamento, zoom e opacidade de um efeito de entrada no instante [k] (0 = fora, 1 = no lugar).
(Offset, double, double) quadroDoEfeito(String efeito, double k, Size tela) {
  final s = k * k * (3 - 2 * k); // a mesma curva do player
  return switch (efeito) {
    'fade' => (Offset.zero, 1, s),
    'deslizar_cima' => (Offset(0, tela.height * (1 - s)), 1, 1),
    'deslizar_baixo' => (Offset(0, -tela.height * (1 - s)), 1, 1),
    'deslizar_esq' => (Offset(tela.width * (1 - s), 0), 1, 1),
    'deslizar_dir' => (Offset(-tela.width * (1 - s), 0), 1, 1),
    'zoom' => (Offset.zero, 0.6 + 0.4 * s, s),
    _ => (Offset.zero, 1, 1),
  };
}

class PintorUi extends CustomPainter {
  PintorUi({
    required this.vp,
    required this.origem,
    required this.tela,
    required this.itens,
    required this.fundo,
    required this.vars,
    required this.imagens,
    required this.nome,
    this.sel,
    this.outros = const [],
    this.sobre,
    this.linhas = const [],
    this.efeito,
  });
  final VistaViewport vp;

  /// Canto da tela do jogo no mundo e o tamanho dela no aparelho escolhido.
  final Offset origem;
  final Size tela;
  final List<Disposto> itens;

  /// Elementos da interface que fica sempre na tela, atrás da que está em edição.
  final List<Disposto> fundo;
  final Map<String, dynamic> vars;
  final Map<String, ui.Image> imagens;
  final String nome;
  final List<int>? sel, sobre;

  /// Escolhidos além do principal: com eles, ninguém mostra as alças de tamanho.
  final List<List<int>> outros;
  final List<(bool, double)> linhas;

  /// Prévia do efeito de entrada: nome e instante (0 a 1).
  final (String, double)? efeito;

  Rect _naTela(Caixa c) {
    final o = vp.tela(origem + Offset(c.x, c.y));
    return Rect.fromLTWH(o.dx, o.dy, c.w * vp.zoom, c.h * vp.zoom);
  }

  static bool mesmo(List<int>? a, List<int> b) {
    if (a == null || a.length != b.length) return false;
    for (var i = 0; i < a.length; i++) {
      if (a[i] != b[i]) return false;
    }
    return true;
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    final moldura = _naTela(Caixa(0, 0, tela.width, tela.height));

    canvas.save();
    final o = vp.tela(origem);
    canvas.translate(o.dx, o.dy);
    canvas.scale(vp.zoom);
    final d = DesenhoUi(canvas, vars, imagens);
    for (final i in fundo) {
      d.elemento(i, extra: 0.4);
    }
    var extra = 1.0;
    if (efeito != null) {
      canvas.clipRect(Offset.zero & tela);
      final (desl, zoom, op) = quadroDoEfeito(efeito!.$1, efeito!.$2, tela);
      extra = op;
      final c = tela.center(Offset.zero);
      canvas.translate(desl.dx + c.dx, desl.dy + c.dy);
      canvas.scale(zoom);
      canvas.translate(-c.dx, -c.dy);
    }
    for (final i in itens) {
      d.elemento(i, extra: extra);
    }
    canvas.restore();

    canvas.drawRect(
        moldura.inflate(0.5),
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Cores.acento.withValues(alpha: 0.7));
    final t = TextPainter(
      text: TextSpan(text: '$nome   ${tela.width.round()}×${tela.height.round()}', style: letra(11.5, Cores.acento, FontWeight.w700)),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, moldura.topLeft - const Offset(0, 16));

    if (efeito == null) _marcas(canvas, moldura);
    canvas.restore();
  }

  void _marcas(Canvas canvas, Rect moldura) {
    final p = Paint()
      ..style = PaintingStyle.stroke
      ..strokeWidth = 1;
    for (final i in itens) {
      final e = i.el;
      // Painel sem desenho, vazio ou oculto não se vê: um contorno fraco mostra onde está.
      final invisivel = !aparece(e) || (e['tipo'] == 'painel' && e['estilo'] == null);
      if (mesmo(sobre, i.caminho) || invisivel) {
        canvas.drawRect(_naTela(i.caixa), p..color = Cores.acento.withValues(alpha: mesmo(sobre, i.caminho) ? 0.6 : 0.3));
      }
    }
    for (final (vertical, v) in linhas) {
      final a = vp.tela(origem + Offset(vertical ? v : 0, vertical ? 0 : v));
      canvas.drawLine(vertical ? Offset(a.dx, moldura.top - 8) : Offset(moldura.left - 8, a.dy),
          vertical ? Offset(a.dx, moldura.bottom + 8) : Offset(moldura.right + 8, a.dy), p..color = const Color(0xFFFF5FA2));
    }
    final s = sel;
    if (s == null) return;
    if (outros.isNotEmpty) {
      for (final i in itens) {
        final principal = mesmo(s, i.caminho);
        if (!principal && !outros.any((o) => mesmo(o, i.caminho))) continue;
        canvas.drawRect(
            _naTela(i.caixa),
            Paint()
              ..style = PaintingStyle.stroke
              ..strokeWidth = principal ? 2 : 1.2
              ..color = Cores.acento);
      }
      return;
    }
    for (final i in itens) {
      if (!mesmo(s, i.caminho)) continue;
      final r = _naTela(i.caixa);
      if (i.caminho.length > 1) canvas.drawRect(_naTela(i.pai), p..color = Cores.acento.withValues(alpha: 0.35));
      canvas.drawRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5
            ..color = Cores.acento);
      for (final (fx, fy) in alcas) {
        final q = Rect.fromCenter(center: Offset(r.left + fx * r.width, r.top + fy * r.height), width: 8, height: 8);
        canvas
          ..drawRect(q, Paint()..color = Cores.acento)
          ..drawRect(q.deflate(1.5), Paint()..color = Cores.painel);
      }
      // A âncora: de onde o elemento está preso.
      final (ax, ay) = ancoras[i.el['ancora']] ?? (0.0, 0.0);
      if (i.fila == null) {
        final pai = _naTela(i.pai);
        final a = Offset(pai.left + ax * pai.width, pai.top + ay * pai.height), b = Offset(r.left + ax * r.width, r.top + ay * r.height);
        canvas.drawLine(a, b, p..color = Cores.acento.withValues(alpha: 0.5));
        canvas.drawCircle(a, 4, Paint()..color = Cores.acento);
      }
    }
  }

  @override
  bool shouldRepaint(covariant PintorUi o) => true;
}
