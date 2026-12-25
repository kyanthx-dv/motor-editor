// As camadas de fundo (`estado.camadas`) no mapa do editor, como o jogo as mostra com a câmera no começo.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ui_modelo.dart';
import 'vista.dart';

/// Desenha as camadas de trás ou, com [frente], as que ficam por cima do mundo.
void desenharCamadas(Canvas canvas, Object? camadas, VistaViewport vp, Rect tela, {required bool frente}) {
  if (camadas is! List) return;
  for (final c in camadas) {
    if (c is! Map || c['ativa'] == false || (c['frente'] == true) != frente || c['itens'] is! List) continue;
    final fator = c['fator'], opac = numero(c['opacidade'], 1).clamp(0.0, 1.0);
    final anda = c['paralaxe'] == false || fator == null || fator == 1;
    canvas.save();
    // Uma camada que não anda com o mundo só existe dentro da tela do jogo.
    if (!anda) canvas.clipRect(Rect.fromPoints(vp.tela(tela.topLeft), vp.tela(tela.bottomRight)));
    canvas.translate(vp.pan.dx, vp.pan.dy);
    canvas.scale(vp.zoom);
    final passo = numero(c['repetir'], 0);
    final vezes = passo > 0 ? math.min((tela.width / passo).ceil() + 1, 40) : 0;
    for (var k = passo > 0 ? -1 : 0; k <= vezes; k++) {
      for (final i in (c['itens'] as List).take(64)) {
        if (i is Map) _item(canvas, i, k * passo, opac);
      }
    }
    canvas.restore();
  }
}

void _item(Canvas canvas, Map<dynamic, dynamic> i, double dx, double opac) {
  final cor = i['cor'];
  if (cor is! List || cor.length < 3) return;
  int c(int k) => numero(cor[k]).round().clamp(0, 255);
  final p = Paint()..color = Color.fromRGBO(c(0), c(1), c(2), (opac * numero(i['alfa'], 1)).clamp(0.0, 1.0));
  final x = numero(i['x']) + dx, y = numero(i['y']);
  if (i['forma'] == 'circulo') {
    canvas.drawCircle(Offset(x, y), numero(i['raio']), p);
    return;
  }
  final r = Rect.fromLTWH(x, y, numero(i['w']), numero(i['h']));
  i['forma'] == 'arredondado' ? canvas.drawRRect(RRect.fromRectAndRadius(r, Radius.circular(numero(i['raio']))), p) : canvas.drawRect(r, p);
}
