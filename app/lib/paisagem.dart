// A paisagem e o pássaro da Veyra na tela: fundo que anda, abertura do editor. O desenho está em `paisagem_desenho.dart`.
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';

import 'interface.dart';
import 'paisagem_desenho.dart';

/// Nos testes o tempo fica parado: uma animação sem fim prenderia o `pumpAndSettle`.
final bool _emTeste = Platform.environment.containsKey('FLUTTER_TEST');

bool _anima(BuildContext c) => animacoes.value && !_emTeste && !(MediaQuery.maybeOf(c)?.disableAnimations ?? false);

Path _caminho(Forma f) {
  final p = Path();
  for (final (t, n) in f.passos) {
    switch (t) {
      case 'M':
        p.moveTo(n[0], n[1]);
      case 'L':
        p.lineTo(n[0], n[1]);
      case 'C':
        p.cubicTo(n[0], n[1], n[2], n[3], n[4], n[5]);
      default:
        p.close();
    }
  }
  return p;
}

void _pintar(Canvas c, Forma f, Path p) {
  final cor = Color(f.cor);
  final tinta = Paint()..color = cor.withValues(alpha: cor.a * f.opaco);
  if (f.ate != null) {
    final r = p.getBounds();
    tinta.shader = ui.Gradient.linear(r.topCenter, r.bottomCenter,
        [cor.withValues(alpha: f.opaco), Color(f.ate!).withValues(alpha: f.opaco)]);
  }
  c.drawPath(p, tinta);
}

ui.Picture _gravar(List<Forma> l) {
  final g = ui.PictureRecorder(), c = Canvas(g);
  for (final f in l) {
    _pintar(c, f, _caminho(f));
  }
  return g.endRecording();
}

// Cada faixa é desenhada uma vez e depois só anda.
final _fotos = <Faixa, ui.Picture>{};
final _lua = _gravar(luaFormas);
final _partes = [for (final p in passaro) (p, _caminho(p.forma))];

/// Desenha o pássaro com o centro do corpo em [centro] e [largura] de ponta a ponta das asas.
void pintarPassaro(Canvas c, Offset centro, double largura, double t) {
  final k = largura / passaroLargura, asa = batida(t);
  c.save();
  // O corpo desce quando a asa sobe.
  c.translate(centro.dx, centro.dy + asa * 16 * k);
  c.scale(k);
  c.translate(-378, -200);
  for (final (p, caminho) in _partes) {
    if (p.asa == 0) {
      _pintar(c, p.forma, caminho);
      continue;
    }
    final (ox, oy) = ombros[p.asa];
    c.save();
    c.translate(ox, oy);
    c.scale(1, asa);
    c.translate(-ox, -oy);
    _pintar(c, p.forma, caminho);
    c.restore();
  }
  c.drawOval(Rect.fromCenter(center: Offset(olho.$1, olho.$2), width: olho.$3 * 2, height: olho.$4 * 2 * piscada(t)), Paint()..color = Colors.white);
  c.restore();
}

class _Pintor extends CustomPainter {
  _Pintor(this.t, this.passaro) : super(repaint: t);
  final ValueNotifier<double> t;

  /// Onde o pássaro voa: centro em fração da tela e largura; nulo = sem pássaro.
  final (double, double, double)? Function(double t, Size s)? passaro;

  @override
  void paint(Canvas canvas, Size s) {
    final t = this.t.value;
    canvas.save();
    canvas.clipRect(Offset.zero & s);
    canvas.drawRect(
        Offset.zero & s,
        Paint()
          ..shader = ui.Gradient.linear(Offset.zero, Offset(0, s.height), const [Color(ceuDeCima), Color(ceuDoMeio), Color(ceuDeBaixo)], const [0.1, 0.55, 1]));
    for (final (x, y, r, ritmo) in estrelas) {
      final brilho = 0.55 + 0.45 * math.sin(t * ritmo + x * 40);
      canvas.drawCircle(Offset(x * s.width, y * s.height), r, Paint()..color = const Color(0xFFE8ECFF).withValues(alpha: brilho));
    }
    // Uma faixa baixa e larga mostra o chão e os cumes, não só o céu.
    final k = math.max(s.height / 620, s.width / 2600), chao = s.height - 40 * k;
    canvas.save();
    canvas.translate(s.width * 0.84, s.height * 0.24);
    canvas.scale(k);
    canvas.drawPicture(_lua);
    canvas.restore();
    for (final f in [...nuvens, ...faixas]) {
      final foto = _fotos[f] ??= _gravar(f.formas);
      final passo = f.largura * k;
      // Uma volta a mais à esquerda: o que passa da borda de uma continua na outra.
      for (var x = -((t * f.passo * k) % passo) - passo; x < s.width + passo * 0.2; x += passo) {
        canvas.save();
        canvas.translate(x, chao);
        canvas.scale(k);
        canvas.drawPicture(foto);
        canvas.restore();
      }
    }
    canvas.drawRect(Rect.fromLTRB(0, chao - 1, s.width, s.height), Paint()..color = const Color(0xFF2E8A64));
    canvas.drawRect(Rect.fromLTRB(0, chao + 6 * k, s.width, s.height), Paint()..color = const Color(0xFF143F38));
    final p = passaro?.call(t, s);
    if (p != null) pintarPassaro(canvas, Offset(p.$1 * s.width, p.$2 * s.height), p.$3, t);
    canvas.restore();
  }

  @override
  bool shouldRepaint(_Pintor o) => false;
}

/// O fundo animado. Parado se a pessoa desligou as animações.
class Paisagem extends StatefulWidget {
  const Paisagem({super.key, this.passaro, this.inicio = 0});
  final (double, double, double)? Function(double t, Size s)? passaro;
  final double inicio;
  @override
  State<Paisagem> createState() => _PaisagemState();
}

class _PaisagemState extends State<Paisagem> with SingleTickerProviderStateMixin {
  late final ValueNotifier<double> _t = ValueNotifier(widget.inicio);
  late final Ticker _ticker = createTicker((d) => _t.value = widget.inicio + d.inMicroseconds / 1e6);

  @override
  void initState() {
    super.initState();
    animacoes.addListener(_ligar);
  }

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    _ligar();
  }

  void _ligar() {
    final sim = _anima(context);
    if (sim == _ticker.isActive) return;
    sim ? _ticker.start() : _ticker.stop();
  }

  @override
  void dispose() {
    animacoes.removeListener(_ligar);
    _ticker.dispose();
    _t.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => RepaintBoundary(child: CustomPaint(painter: _Pintor(_t, widget.passaro), size: Size.infinite));
}

/// O pássaro sozinho, parado (logo ao lado do nome).
class Passaro extends StatelessWidget {
  const Passaro({super.key, this.largura = 40});
  final double largura;
  @override
  Widget build(BuildContext context) => CustomPaint(size: Size(largura, largura * 0.58), painter: _SoPassaro());
}

class _SoPassaro extends CustomPainter {
  @override
  // No instante 0,59 / 1,7 a asa está no alto, como na logo.
  void paint(Canvas canvas, Size s) => pintarPassaro(canvas, Offset(s.width * 0.54, s.height * 0.43), s.width, 0.34);
  @override
  bool shouldRepaint(_SoPassaro o) => false;
}

double _curva(double t, double de, double ate, [Curve c = Curves.easeOutCubic]) => c.transform(((t - de) / (ate - de)).clamp(0.0, 1.0));

/// Abertura do editor por cima de [child]: o pássaro chega voando, o nome aparece e tudo some. Um clique ou tecla pula.
class Abertura extends StatefulWidget {
  const Abertura({super.key, required this.child});
  final Widget child;
  static const segundos = 2.7;
  @override
  State<Abertura> createState() => _AberturaState();
}

class _AberturaState extends State<Abertura> with SingleTickerProviderStateMixin {
  late final AnimationController _c = AnimationController(vsync: this, duration: const Duration(milliseconds: 2700));
  bool _acabou = _emTeste;
  bool _comecou = false;

  @override
  void didChangeDependencies() {
    super.didChangeDependencies();
    if (_comecou || _acabou) return;
    _comecou = true;
    if (!_anima(context)) {
      _acabou = true;
      return;
    }
    _c.forward().whenComplete(() {
      if (mounted) setState(() => _acabou = true);
    });
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _pular() {
    // Não some de repente: vai direto para o fim da animação.
    const fim = 2.3 / Abertura.segundos;
    if (_c.value < fim) _c.forward(from: fim);
  }

  @override
  Widget build(BuildContext context) => Stack(fit: StackFit.expand, children: [
        widget.child,
        if (!_acabou)
          AnimatedBuilder(
            animation: _c,
            builder: (_, filho) => Opacity(opacity: 1 - _curva(_c.value * Abertura.segundos, 2.3, Abertura.segundos, Curves.easeIn), child: filho),
            child: Focus(
              autofocus: true,
              onKeyEvent: (_, __) {
                _pular();
                return KeyEventResult.handled;
              },
              child: GestureDetector(
                key: const ValueKey('abertura'),
                behavior: HitTestBehavior.opaque,
                onTap: _pular,
                child: Stack(fit: StackFit.expand, children: [
                  Paisagem(
                    passaro: (t, s) {
                      final k = _curva(t, 0.05, 1.25);
                      final sai = _curva(t, 2.25, Abertura.segundos, Curves.easeInCubic);
                      return (-0.15 + 0.65 * k + 0.12 * sai, 0.5 - 0.16 * k - 0.12 * sai, math.min(s.width, s.height) * 0.42);
                    },
                  ),
                  AnimatedBuilder(
                    animation: _c,
                    builder: (_, filho) {
                      final k = _curva(_c.value * Abertura.segundos, 0.75, 1.45);
                      return Align(
                        alignment: const Alignment(0, 0.22),
                        child: Opacity(opacity: k, child: Transform.translate(offset: Offset(0, 24 * (1 - k)), child: filho)),
                      );
                    },
                    child: const Column(mainAxisSize: MainAxisSize.min, children: [
                      Text('Veyra',
                          style: TextStyle(fontSize: 76, height: 1.1, fontWeight: FontWeight.w800, letterSpacing: -2, color: Colors.white, decoration: TextDecoration.none)),
                      Text('crie · jogue · compartilhe',
                          style: TextStyle(fontSize: 16, fontWeight: FontWeight.w500, color: Color(0xCCE8ECFF), decoration: TextDecoration.none)),
                    ]),
                  ),
                ]),
              ),
            ),
          ),
      ]);
}
