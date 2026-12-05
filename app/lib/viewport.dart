// Pintura do viewport: grade, moldura da tela lógica, retângulos e seleção. Só apresentação; as posições vêm do Rust.
import 'package:flutter/material.dart';

import 'ffi.dart';
import 'tema.dart';

class PintorViewport extends CustomPainter {
  PintorViewport({
    required this.quadro,
    required this.sel,
    required this.zoom,
    required this.pan,
    required this.telaW,
    required this.telaH,
    required this.previa,
  });
  final Quadro? quadro;
  final int? sel;
  final double zoom;
  final Offset pan;
  final double telaW, telaH;
  final bool previa;

  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawRect(Offset.zero & size, Paint()..color = Cores.viewport);
    canvas.save();
    canvas.clipRect(Offset.zero & size);
    canvas.translate(pan.dx, pan.dy);
    canvas.scale(zoom);

    final x0 = -pan.dx / zoom, y0 = -pan.dy / zoom;
    final x1 = x0 + size.width / zoom, y1 = y0 + size.height / zoom;
    _grade(canvas, x0, y0, x1, y1, 50, const Color(0xFF191B1D));
    _grade(canvas, x0, y0, x1, y1, 250, const Color(0xFF24272A));
    final eixo = Paint()
      ..color = const Color(0xFF3A3F44)
      ..strokeWidth = 1 / zoom;
    canvas.drawLine(Offset(x0, 0), Offset(x1, 0), eixo);
    canvas.drawLine(Offset(0, y0), Offset(0, y1), eixo);

    // Tela lógica do jogo (a que o runtime simula).
    final tela = Rect.fromLTWH(0, 0, telaW, telaH);
    canvas.drawRect(tela, Paint()..color = previa ? const Color(0xFF14181C) : const Color(0xFF131518));
    final q = quadro;
    if (q != null) {
      final p = Paint();
      for (var i = 0; i < q.n; i++) {
        p.color = Color.fromARGB(255, q.r(i), q.g(i), q.b(i));
        canvas.drawRect(Rect.fromLTWH(q.x(i), q.y(i), q.w(i), q.h(i)), p);
      }
    }
    canvas.drawRect(
      tela,
      Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 1 / zoom
        ..color = previa ? Cores.ok : const Color(0xFF5A5F65),
    );

    if (q != null && !previa && sel != null) {
      for (var i = 0; i < q.n; i++) {
        if (q.id(i) != sel) continue;
        final r = Rect.fromLTWH(q.x(i), q.y(i), q.w(i), q.h(i));
        canvas.drawRect(
          r,
          Paint()
            ..style = PaintingStyle.stroke
            ..strokeWidth = 1.5 / zoom
            ..color = Cores.acento,
        );
        final h = 3 / zoom;
        final alca = Paint()..color = Cores.acento;
        for (final c in [r.topLeft, r.topRight, r.bottomLeft, r.bottomRight]) {
          canvas.drawRect(Rect.fromCenter(center: c, width: h * 2, height: h * 2), alca);
        }
      }
    }
    canvas.restore();

    final t = TextPainter(
      text: TextSpan(
        text: previa ? 'PRÉVIA  ${telaW.round()}×${telaH.round()}' : 'CENA  ${telaW.round()}×${telaH.round()}',
        style: mono(10, previa ? Cores.ok : Cores.fraco, FontWeight.w700),
      ),
      textDirection: TextDirection.ltr,
    )..layout();
    t.paint(canvas, Offset(pan.dx, pan.dy - 14));
  }

  void _grade(Canvas c, double x0, double y0, double x1, double y1, double passo, Color cor) {
    if (passo * zoom < 6) return;
    final p = Paint()
      ..color = cor
      ..strokeWidth = 1 / zoom;
    for (var x = (x0 / passo).floorToDouble() * passo; x <= x1; x += passo) {
      c.drawLine(Offset(x, y0), Offset(x, y1), p);
    }
    for (var y = (y0 / passo).floorToDouble() * passo; y <= y1; y += passo) {
      c.drawLine(Offset(x0, y), Offset(x1, y), p);
    }
  }

  @override
  bool shouldRepaint(covariant PintorViewport o) => true;
}
