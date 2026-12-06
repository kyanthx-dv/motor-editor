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

  test('zoom suave: chega ao alvo sem pular e mantém o ponto sob o cursor em todos os quadros', () {
    final v = VistaViewport(zoom: 1, pan: const Offset(80, 40));
    const cursor = Offset(400, 250);
    final alvoMundo = v.mundo(cursor);
    v.zoomSuave(cursor, 2);
    expect(v.animando, isTrue);
    var anterior = v.zoom;
    var quadros = 0;
    while (v.passo(1 / 60)) {
      quadros++;
      expect(v.zoom, greaterThan(anterior), reason: 'cresce monotonicamente');
      expect(v.zoom, lessThanOrEqualTo(2));
      expect((v.mundo(cursor) - alvoMundo).distance, lessThan(1e-9), reason: 'quadro $quadros');
      anterior = v.zoom;
    }
    expect(v.zoom, 2);
    expect(v.animando, isFalse);
    expect((v.mundo(cursor) - alvoMundo).distance, lessThan(1e-9));
    expect(quadros, inInclusiveRange(10, 90)); // dura uma fração de segundo, não é salto
  });

  test('zoom suave acumula cliques seguidos e troca de âncora quando o cursor se move', () {
    final v = VistaViewport();
    v.zoomSuave(const Offset(100, 100), 1.1);
    v.zoomSuave(const Offset(100, 100), 1.1);
    while (v.passo(1 / 60)) {}
    expect(v.zoom, closeTo(1.21, 1e-9));
    final p = v.mundo(const Offset(300, 200));
    v.zoomSuave(const Offset(300, 200), 0.5);
    while (v.passo(1 / 60)) {}
    expect(v.zoom, closeTo(0.605, 1e-9));
    expect((v.mundo(const Offset(300, 200)) - p).distance, lessThan(1e-9));
  });

  test('zoom suave respeita os limites e enquadrar cancela a animação', () {
    final v = VistaViewport();
    for (var i = 0; i < 100; i++) {
      v.zoomSuave(const Offset(10, 10), 1.5);
    }
    while (v.passo(1 / 30)) {}
    expect(v.zoom, zoomMax);
    v.zoomSuave(const Offset(10, 10), 0.5);
    v.enquadrar(const Size(1000, 600), 800, 450);
    expect(v.animando, isFalse);
  });
}
