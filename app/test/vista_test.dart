import 'dart:ui';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/vista.dart';

void main() {
  test('conversão de ida e volta', () {
    final v = VistaViewport(zoom: 2.5, pan: const Offset(30, -12));
    const p = Offset(123.4, 56.7);
    final volta = v.mundo(v.tela(p));
    expect((volta - p).distance, lessThan(1e-9));
  });

  test('zoom preserva o ponto do mundo sob o cursor, em qualquer sequência', () {
    final v = VistaViewport(zoom: 1, pan: const Offset(100, 50));
    const cursor = Offset(321, 222);
    final alvo = v.mundo(cursor);
    for (final dy in [100.0, 100.0, -300.0, 40.0, -100.0, 250.0, -20.0, 100.0, 100.0, 100.0]) {
      v.zoomEm(cursor, VistaViewport.fatorDaRoda(dy));
      expect((v.mundo(cursor) - alvo).distance, lessThan(1e-9), reason: 'dy=$dy zoom=${v.zoom}');
    }
  });

  test('zoom respeita os limites e, no limite, o ponto sob o cursor continua parado', () {
    final v = VistaViewport();
    const cursor = Offset(200, 100);
    final alvo = v.mundo(cursor);
    for (var i = 0; i < 100; i++) {
      v.zoomEm(cursor, 1.5);
    }
    expect(v.zoom, zoomMax);
    expect((v.mundo(cursor) - alvo).distance, lessThan(1e-9));
    for (var i = 0; i < 200; i++) {
      v.zoomEm(cursor, 0.5);
    }
    expect(v.zoom, zoomMin);
    expect((v.mundo(cursor) - alvo).distance, lessThan(1e-9));
  });

  test('fator da roda: simétrico, 10% por clique e limitado', () {
    expect(VistaViewport.fatorDaRoda(0), 1.0);
    expect(VistaViewport.fatorDaRoda(100), closeTo(1 / 1.1, 1e-12));
    expect(VistaViewport.fatorDaRoda(-100), closeTo(1.1, 1e-12));
    expect(VistaViewport.fatorDaRoda(100) * VistaViewport.fatorDaRoda(-100), closeTo(1, 1e-12));
    expect(VistaViewport.fatorDaRoda(-10000), closeTo(1.1 * 1.1 * 1.1, 1e-12));
  });

  test('pan não muda a escala e move o mundo junto', () {
    final v = VistaViewport(zoom: 2);
    final antes = v.tela(const Offset(10, 10));
    v.deslocar(const Offset(5, -3));
    expect(v.zoom, 2);
    expect(v.tela(const Offset(10, 10)) - antes, const Offset(5, -3));
  });

  test('enquadrar centraliza a área e respeita a margem', () {
    final v = VistaViewport();
    v.enquadrar(const Size(1000, 600), 800, 450);
    expect(v.zoom, closeTo(952 / 800, 1e-9)); // limitado pela largura: (1000 - 48) / 800
    expect(v.tela(const Offset(0, 0)).dx, greaterThanOrEqualTo(0));
    final c = v.tela(const Offset(400, 225));
    expect((c - const Offset(500, 300)).distance, lessThan(1e-9));
  });
}
