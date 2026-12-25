// A hitbox (`Body`) no editor: desenho por cima do objeto e a que serve para o desenho dele.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'ui_modelo.dart';

const _corParado = Color(0xFF5CE08A), _corMovel = Color(0xFFFF6EC7), _corSensor = Color(0xFFFFC840);

/// As mesmas cores do F3 no jogo: verde parado, rosa que se move, amarelo só avisa.
void desenharHitbox(Canvas canvas, Json corpo, Offset centro, double zoom) {
  final p = Paint()
    ..style = PaintingStyle.stroke
    ..strokeWidth = 1.5
    ..color = corpo['sensor'] == true ? _corSensor : (numero(corpo['massa']) > 0 ? _corMovel : _corParado);
  final pontos = _pontos(corpo['pontos']);
  if (corpo['raio'] is num) {
    canvas.drawCircle(centro, numero(corpo['raio']) * zoom, p);
  } else if (pontos != null) {
    canvas.drawPath(Path()..addPolygon([for (final q in pontos) centro + q * zoom], true), p);
  } else {
    canvas.drawRect(Rect.fromCenter(center: centro, width: numero(corpo['w']) * zoom, height: numero(corpo['h']) * zoom), p);
  }
  canvas
    ..drawLine(centro - const Offset(3, 0), centro + const Offset(3, 0), p)
    ..drawLine(centro - const Offset(0, 3), centro + const Offset(0, 3), p);
}

List<Offset>? _pontos(Object? v) {
  if (v is! List || v.length < 3) return null;
  final r = <Offset>[];
  for (final p in v) {
    if (p is List && p.length == 2) {
      r.add(Offset(numero(p[0]), numero(p[1])));
    } else if (p is Map) {
      r.add(Offset(numero(p['x']), numero(p['y'])));
    } else {
      return null;
    }
  }
  return r;
}

bool _redondo(Json? aparencia, bool temSprite) =>
    !temSprite && aparencia != null && aparencia['ligado'] != false && const {'motor/circulo.png', 'motor/bola.png', 'motor/aro.png'}.contains(aparencia['imagem']);

/// O corpo com a forma e o tamanho do desenho ([w] x [h]); o resto (massa, sensor…) fica como está.
Json corpoDoDesenho(Json corpo, double w, double h, {Json? aparencia, bool temSprite = false}) {
  final n = Json.of(corpo)
    ..remove('raio')
    ..remove('w')
    ..remove('h')
    ..remove('pontos')
    ..remove('forma');
  if (_redondo(aparencia, temSprite)) return {'raio': redondo(math.min(w, h) / 2), ...n};
  return {'w': redondo(w), 'h': redondo(h), ...n};
}

/// A hitbox já é a do desenho?
bool corpoIgualAoDesenho(Json corpo, double w, double h, {Json? aparencia, bool temSprite = false}) {
  final c = corpoDoDesenho(corpo, w, h, aparencia: aparencia, temSprite: temSprite);
  bool perto(String k) => (numero(c[k], -1) - numero(corpo[k], -1)).abs() < 0.6;
  return !corpo.containsKey('pontos') && !corpo.containsKey('forma') && perto('raio') && perto('w') && perto('h');
}
