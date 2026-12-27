// Pintura do viewport: grade, moldura da tela lógica, retângulos e seleção. Só apresentação; as posições vêm do Rust.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'aparencia.dart';
import 'contorno.dart';
import 'hitbox.dart';
import 'ffi.dart';
import 'fundo.dart';
import 'luz.dart';
import 'mapa.dart';
import 'tema.dart';
import 'ui_modelo.dart';
import 'ui_pintor.dart' show familiaPadrao;
import 'vista.dart';

class PintorViewport extends CustomPainter {
  PintorViewport({
    required this.quadro,
    required this.sel,
    required this.vp,
    required this.telaW,
    required this.telaH,
    required this.previa,
    this.extras = const {},
    this.familia = const {},
    this.caixa,
    this.sprites = const {},
    this.imagens = const {},
    this.mapas = const {},
    this.decor = const {},
    this.aparencias = const {},
    this.contornos = const {},
    this.neons = const {},
    this.luzes = const {},
    this.luzDaCena,
    this.verEscuro = true,
    this.corpos = const {},
    this.verCorpos = false,
    this.porY = false,
    this.camadas,
    this.camadaDe = const {},
    this.textos = const {},
    this.vars = const {},
    this.guia,
    this.rotulo = true,
  });
  final Quadro? quadro;
  final int? sel;
  final VistaViewport vp;
  final double telaW, telaH;
  final bool previa;
  /// Outros ids selecionados (além de `sel`) e a caixa de seleção em curso (coordenadas de mundo).
  final Set<int> extras;

  /// O pai e os filhos diretos do escolhido: ganham um contorno discreto.
  final Set<int> familia;
  final Rect? caixa;
  /// Sprites por id de entidade e as imagens já decodificadas (por caminho em `assets/`). Sem imagem, vale o retângulo.
  final Map<int, InfoSprite> sprites;
  final Map<String, ui.Image> imagens;
  /// Mapas de tiles e decorações (`Prop`) por id de entidade; `porY` desenha quem está mais embaixo por cima (RPG).
  final Map<int, MapaTiles> mapas;
  final Map<int, InfoSprite> decor;
  final bool porY;

  /// Fundo (`estado.camadas`), textos do mapa (`Texto`) por id e as variáveis que aparecem neles.
  final Object? camadas;

  /// Camada de cada objeto que não está no mundo.
  final Map<int, String> camadaDe;
  final Map<int, Json> textos;
  final Json vars;

  /// Escreve o nome e o tamanho por cima da tela (no modo UI quem escreve é ele).
  final bool rotulo;

  /// Componente `Aparencia` por id de entidade: imagem, cor, giro e opacidade.
  final Map<int, Json> aparencias;
  final Map<int, Json> contornos;

  /// `Brilho` e `Luz` por id, o escuro da cena (`estado.luz`) e se ele aparece aqui.
  final Map<int, Json> neons, luzes;
  final Json? luzDaCena;
  final bool verEscuro;

  /// Física (`Body`) por id: a hitbox aparece em quem está selecionado ou, com [verCorpos], em todos.
  final Map<int, Json> corpos;
  final bool verCorpos;

  /// Pintura do mapa: área do mapa e célula sob o mouse.
  final (Rect, Rect?)? guia;

  /// Desenha os mapas da camada pedida. O canto do mapa é a posição da entidade (o centro da caixinha dela).
  void _mapas(Canvas canvas, Size size, Quadro q, bool frente) {
    if (mapas.isEmpty) return;
    for (var i = 0; i < q.n; i++) {
      final m = mapas[q.id(i)];
      if (m == null || m.frente != frente) continue;
      m.pintar(canvas, size, vp, Offset(q.x(i) + q.w(i) / 2, q.y(i) + q.h(i) / 2), imagens[m.arquivo]);
    }
  }

  /// Ordem de desenho dos objetos: a da cena ou, em RPG, pela posição do pé.
  List<int> _ordem(Quadro q) {
    final ordem = [for (var i = 0; i < q.n; i++) i];
    if (!porY) return ordem;
    double pe(int i) => q.y(i) + q.h(i) * ((sprites[q.id(i)] ?? decor[q.id(i)])?.origemY ?? 0.5);
    final pes = [for (var i = 0; i < q.n; i++) pe(i)];
    ordem.sort((a, b) {
      final c = pes[a].compareTo(pes[b]);
      return c != 0 ? c : a.compareTo(b);
    });
    return ordem;
  }

  // Tudo é desenhado direto em pixels de tela, com as bordas arredondadas para pixels inteiros: linhas e retângulos
  // ficam nítidos e não "tremem" quando o zoom ou o pan mudam.
  double _sx(double x) => (vp.pan.dx + x * vp.zoom).roundToDouble();
  double _sy(double y) => (vp.pan.dy + y * vp.zoom).roundToDouble();

  Rect _r(double x, double y, double w, double h) {
    final l = _sx(x), t = _sy(y);
    final r = _sx(x + w), b = _sy(y + h);
    return Rect.fromLTRB(l, t, math.max(r, l + 1), math.max(b, t + 1));
  }

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Cores.viewport);
    canvas.save();
    canvas.clipRect(Offset.zero & size);

    final m0 = vp.mundo(Offset.zero), m1 = vp.mundo(Offset(size.width, size.height));
    _grade(canvas, m0, m1, 50, Cores.grade);
    _grade(canvas, m0, m1, 250, Cores.gradeForte);
    final eixo = Paint()
      ..isAntiAlias = false
      ..color = const Color(0xFF3A3F44);
    canvas.drawRect(Rect.fromLTWH(0, _sy(0), size.width, 1), eixo);
    canvas.drawRect(Rect.fromLTWH(_sx(0), 0, 1, size.height), eixo);

    // Tela lógica do jogo (a que o runtime simula).
    final tela = _r(0, 0, telaW, telaH);
    canvas.drawRect(
      tela,
      Paint()
        ..isAntiAlias = false
        ..color = previa ? const Color(0xFF14181C) : const Color(0xFF131518),
    );
    final area = Rect.fromLTWH(0, 0, telaW, telaH);
    final q = quadro;
    final p = Paint()..isAntiAlias = false;
    final ordem = q == null ? const <int>[] : _ordem(q);
    // O buffer já traz o canto superior esquerdo (a posição do runtime é o centro; a conversão é do Rust).
    // Os halos entram depois do escuro: o neon brilha na noite.
    final halos = <VoidCallback>[];
    final focos = <Foco>[];
    void objetos(String? camada) {
      if (q == null) return;
      for (final i in ordem) {
        final id = q.id(i);
        if (camadaDe[id] != camada) continue;
        // A caixinha do mapa não é um objeto do jogo: só aparece quando selecionada (contorno abaixo).
        if (mapas.containsKey(id)) continue;
        final r = _r(q.x(i), q.y(i), q.w(i), q.h(i));
        final sp = sprites[id] ?? decor[id];
        final img = sp == null ? null : imagens[sp.arquivo];
        final apagado = aparencias[id]?['ligado'] == false ? null : aparencias[id];
        final foco = focoDe(luzes[id], vp.tela, Offset(q.x(i) + q.w(i) * (sp?.origemX ?? 0.5), q.y(i) + q.h(i) * (sp?.origemY ?? 0.5)), vp.zoom, numero(apagado?['rot']));
        if (foco != null) focos.add(foco);
        // Só o texto: a caixa não existe no jogo.
        if (textos[id] case final t? when t['so'] == true || aparencias[id]?['opacidade'] == 0) continue;
        final c = contornoLigado(contornos[id]);
        final neon = neonLigado(neons[id]);
        final ligadaAp = aparencias[id]?['ligado'] == false ? null : aparencias[id];
        final ap = ligadaAp ?? (c == null && neon == null ? null : const <String, dynamic>{});
        if (ap != null) {
          final arquivo = sp?.arquivo ?? (ap['imagem'] as String?);
          final fonte = arquivo == null ? null : imagens[arquivo];
          void desenhar([Json? halo]) => desenharAparencia(canvas, r, ap,
              img: fonte,
              recorte: sp == null || fonte == null ? null : _quadroDe(fonte, sp),
              base: sp != null && fonte != null ? null : [q.r(i), q.g(i), q.b(i)],
              flipX: sp?.flipX ?? false,
              flipY: sp?.flipY ?? false,
              suave: imagemPronta(arquivo),
              neon: halo,
              zoom: vp.zoom,
              contorno: c == null ? null : {...c, 'grossura': numero(c['grossura'], 2) * vp.zoom});
          desenhar();
          if (neon != null) {
            halos.add(() => desenhar(neon));
            final cor = neon['cor'] is List ? neon['cor'] as List : corDoNeon;
            focos.add((
              centro: r.center,
              raio: (math.max(r.width, r.height) + numero(neon['tamanho'], 16) * 2 * vp.zoom) * 0.8,
              cor: [for (final x in cor) ((numero(x) + 255) / 2).round()],
              forca: numero(ap['alfa'], 1) * numero(neon['forca'], 1) * 1.2,
              abertura: null,
              angulo: 0,
            ));
          }
          continue;
        }
        if (sp != null && img != null) {
          _imagem(canvas, img, r, sp);
          continue;
        }
        p.color = Color.fromARGB(255, q.r(i), q.g(i), q.b(i));
        canvas.drawRect(r, p);
      }
    }

    desenharCamadas(canvas, camadas, vp, area, frente: false, imagens: imagens, dentro: objetos);
    if (q != null) {
      _mapas(canvas, size, q, false);
      objetos(null);
      _mapas(canvas, size, q, true);
    }
    desenharCamadas(canvas, camadas, vp, area, frente: true, imagens: imagens, dentro: objetos);
    final escuro = verEscuro ? escuroDaCena(luzDaCena, vars) : 0.0;
    if (escuro > 0) desenharEscuro(canvas, Offset.zero & size, luzDaCena!, escuro, focos);
    for (final h in halos) {
      h();
    }
    if (q != null) _marcasDeLuz(canvas, q);
    if (q != null) {
      // O texto fica por cima de tudo, como no jogo; numa camada escondida, some com ela.
      final somem = {
        if (camadas case final List l)
          for (final c in l)
            if (c is Map && c['ativa'] == false) c['id'],
      };
      for (var i = 0; i < q.n; i++) {
        final t = somem.contains(camadaDe[q.id(i)]) ? null : textos[q.id(i)];
        if (t != null) _texto(canvas, t, Offset(q.x(i) + q.w(i) * (sprites[q.id(i)]?.origemX ?? 0.5), q.y(i) + q.h(i) * (sprites[q.id(i)]?.origemY ?? 0.5)));
      }
    }
    canvas.drawRect(
      tela.deflate(0.5),
      Paint()
        ..isAntiAlias = false
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = previa ? Cores.ok : const Color(0xFF5A5F65),
    );

    final g = guia;
    if (g != null) {
      final linha = Paint()
        ..isAntiAlias = false
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Cores.acento;
      canvas.drawRect(_r(g.$1.left, g.$1.top, g.$1.width, g.$1.height), linha);
      final c = g.$2;
      if (c != null) {
        final r = _r(c.left, c.top, c.width, c.height);
        canvas.drawRect(r, Paint()..color = const Color(0x55FFFFFF));
        canvas.drawRect(r, linha);
      }
    }

    if (q != null && !previa && familia.isNotEmpty && guia == null) {
      final traco = Paint()
        ..isAntiAlias = false
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Cores.fraco.withValues(alpha: 0.7);
      for (var i = 0; i < q.n; i++) {
        if (familia.contains(q.id(i))) canvas.drawRect(_r(q.x(i), q.y(i), q.w(i), q.h(i)).inflate(1).deflate(0.5), traco);
      }
    }

    if (q != null && !previa && extras.isNotEmpty) {
      final contorno = Paint()
        ..isAntiAlias = false
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1
        ..color = Cores.acento.withValues(alpha: 0.65);
      for (var i = 0; i < q.n; i++) {
        if (!extras.contains(q.id(i))) continue;
        canvas.drawRect(_r(q.x(i), q.y(i), q.w(i), q.h(i)).inflate(1).deflate(0.5), contorno);
      }
    }
    if (caixa != null && !previa) {
      final c = _r(caixa!.left, caixa!.top, caixa!.width, caixa!.height);
      canvas.drawRect(c, Paint()..color = Cores.acento.withValues(alpha: 0.12));
      canvas.drawRect(
        c,
        Paint()
          ..isAntiAlias = false
          ..style = PaintingStyle.stroke
          ..strokeWidth = 1
          ..color = Cores.acento,
      );
    }

    if (q != null && !previa && guia == null) {
      for (var i = 0; i < q.n; i++) {
        final id = q.id(i);
        final corpo = corpos[id];
        if (corpo == null || !(verCorpos || id == sel || extras.contains(id))) continue;
        final sp = sprites[id];
        final centro = Offset(q.x(i) + q.w(i) * (sp?.origemX ?? 0.5), q.y(i) + q.h(i) * (sp?.origemY ?? 0.5));
        desenharHitbox(canvas, corpo, vp.tela(centro), vp.zoom);
      }
    }

    if (q != null && !previa && sel != null && guia == null) {
      for (var i = 0; i < q.n; i++) {
        if (q.id(i) != sel) continue;
        final r = _r(q.x(i), q.y(i), q.w(i), q.h(i));
        canvas.drawRect(
          r.inflate(1).deflate(0.5),
          Paint()
            ..isAntiAlias = false
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1
            ..color = Cores.acento,
        );
        final alca = Paint()
          ..isAntiAlias = false
          ..color = Cores.acento;
        for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
          canvas.drawRect(Rect.fromCenter(center: c, width: 5, height: 5), alca);
        }
      }
    }
    canvas.restore();
    if (!rotulo) return;

    final t = TextPainter(
      text: TextSpan(
        text: previa ? 'PRÉVIA  ${telaW.round()}×${telaH.round()}' : 'CENA  ${telaW.round()}×${telaH.round()}',
        style: letra(11.5, previa ? Cores.ok : Cores.fraco, FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, Offset(_sx(0), _sy(0) - 14));
  }

  /// Uma luz sem desenho não se vê no jogo: aqui ganha uma marca, e o alcance quando está escolhida.
  void _marcasDeLuz(Canvas canvas, Quadro q) {
    if (previa || !rotulo) return;
    for (var i = 0; i < q.n; i++) {
      final id = q.id(i), l = luzes[id];
      if (l == null) continue;
      final f = focoDe({...l, 'ligada': true}, vp.tela, Offset(q.x(i) + q.w(i) * (sprites[id]?.origemX ?? 0.5), q.y(i) + q.h(i) * (sprites[id]?.origemY ?? 0.5)), vp.zoom, 0);
      if (f == null) continue;
      final cor = Color.fromARGB(255, f.cor[0], f.cor[1], f.cor[2]);
      final traco = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1.5
        ..color = cor;
      if (numero(aparencias[id]?['alfa'], 1) == 0) {
        canvas.drawCircle(f.centro, 4, Paint()..color = cor);
        for (var k = 0; k < 8; k++) {
          final a = Offset.fromDirection(k * math.pi / 4);
          canvas.drawLine(f.centro + a * 7, f.centro + a * 11, traco);
        }
      }
      if (id == sel) canvas.drawCircle(f.centro, f.raio, traco..color = cor.withValues(alpha: 0.55));
    }
  }

  /// Componente `Texto`: centrado no objeto e do tamanho que terá no jogo.
  void _texto(Canvas canvas, Json t, Offset centro) {
    final cor = t['cor'], borda = t['contorno'];
    Color rgb(Object? c, Color padrao) =>
        c is List && c.length == 3 ? Color.fromARGB(255, numero(c[0]).round(), numero(c[1]).round(), numero(c[2]).round()) : padrao;
    void escrever(Paint tinta) {
      final p = TextPainter(
        text: TextSpan(
          text: textoPronto(t, vars),
          style: TextStyle(fontFamily: familiaPadrao, fontWeight: FontWeight.w700, fontSize: numero(t['tamanho'], 16) * vp.zoom, foreground: tinta),
        ),
        textAlign: TextAlign.center,
        textDirection: TextDirection.ltr,
      )..layout();
      p.paint(canvas, vp.tela(centro + Offset(numero(t['dx']), numero(t['dy']))) - Offset(p.width / 2, p.height / 2));
      p.dispose();
    }

    final neon = neonLigado(t['brilho']);
    if (neon != null) {
      final meio = vp.tela(centro + Offset(numero(t['dx']), numero(t['dy'])));
      final lado = Size(textoPronto(t, vars).length * numero(t['tamanho'], 16) * vp.zoom, numero(t['tamanho'], 16) * 1.6 * vp.zoom);
      desenharHalo(canvas, Rect.fromCenter(center: meio, width: lado.width, height: lado.height), neon, 1, vp.zoom, (_, cor) => escrever(Paint()..colorFilter = cor));
    }
    if (borda is Map && borda['ligado'] != false && numero(borda['grossura'], 2) > 0) {
      escrever(Paint()
        ..style = PaintingStyle.stroke
        ..strokeJoin = StrokeJoin.round
        ..strokeWidth = numero(borda['grossura'], 2) * 2 * vp.zoom
        ..color = rgb(borda['cor'], const Color(0xFF000000)));
    }
    escrever(Paint()..color = rgb(cor, const Color(0xFFFFFFFF)));
  }

  void _grade(Canvas c, Offset m0, Offset m1, double passo, Color cor) {
    if (passo * vp.zoom < 8) return;
    final p = Paint()
      ..isAntiAlias = false
      ..color = cor;
    final altura = (m1.dy - m0.dy) * vp.zoom, largura = (m1.dx - m0.dx) * vp.zoom;
    for (var x = (m0.dx / passo).floorToDouble() * passo; x <= m1.dx; x += passo) {
      c.drawRect(Rect.fromLTWH(_sx(x), 0, 1, altura), p);
    }
    for (var y = (m0.dy / passo).floorToDouble() * passo; y <= m1.dy; y += passo) {
      c.drawRect(Rect.fromLTWH(0, _sy(y), largura, 1), p);
    }
  }

  /// Folha de sprites: mostra o primeiro quadro (o player anima pelos componentes Animacao).
  static Rect _quadroDe(ui.Image img, InfoSprite sp) => Rect.fromLTWH(
        0,
        0,
        sp.quadro == null ? img.width.toDouble() : sp.quadro!.$1.clamp(1, img.width).toDouble(),
        sp.quadro == null ? img.height.toDouble() : sp.quadro!.$2.clamp(1, img.height).toDouble(),
      );

  /// Imagem esticada na caixa (já com tamanho x escala), com os espelhamentos do `Sprite`. Sem suavização: pixel art.
  void _imagem(Canvas canvas, ui.Image img, Rect r, InfoSprite sp) {
    canvas.save();
    canvas.translate(r.center.dx, r.center.dy);
    canvas.scale(sp.flipX ? -1 : 1, sp.flipY ? -1 : 1);
    canvas.drawImageRect(
      img,
      _quadroDe(img, sp),
      Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height),
      Paint()
        ..filterQuality = FilterQuality.none
        ..isAntiAlias = false,
    );
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant PintorViewport o) => true;
}
