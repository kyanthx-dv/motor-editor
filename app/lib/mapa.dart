// Mapas de tiles (componente `Tiles`) para o viewport: mesma leitura e mesmo auto-tile do player, só para desenhar.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'vista.dart';

/// Um item da paleta: cor lisa ou quadro(s) do tileset.
class AparenciaTile {
  AparenciaTile({this.cor, this.quadros, this.auto = false});
  final Color? cor;
  final List<(int, int)>? quadros;

  /// `quadros` são os 16 do auto-tile (cima=1, direita=2, baixo=4, esquerda=8).
  final bool auto;

  static (int, int)? _par(Object? v) =>
      (v is List && v.length == 2 && v[0] is num && v[1] is num) ? ((v[0] as num).toInt(), (v[1] as num).toInt()) : null;

  static AparenciaTile de(Object? p) {
    if (p is! Map) return AparenciaTile();
    List<(int, int)>? lista(Object? v) {
      if (v is! List) return null;
      final r = [for (final e in v) _par(e)];
      return r.contains(null) || r.isEmpty ? null : r.cast<(int, int)>();
    }

    final a = lista(p['auto']);
    if (a != null && a.length == 16) return AparenciaTile(quadros: a, auto: true);
    final q = lista(p['quadros']);
    if (q != null) return AparenciaTile(quadros: q);
    final um = _par(p['quadro']);
    if (um != null) return AparenciaTile(quadros: [um]);
    final c = p['cor'];
    if (c is List && c.length == 3 && c.every((e) => e is num)) {
      return AparenciaTile(cor: Color.fromARGB(255, (c[0] as num).toInt(), (c[1] as num).toInt(), (c[2] as num).toInt()));
    }
    return AparenciaTile();
  }
}

class MapaTiles {
  MapaTiles(this.tamanho, this.colunas, this.linhas, this.dados, this.paleta,
      {this.frente = false, this.arquivo, this.tileW = 16, this.tileH = 16});
  final double tamanho;
  final int colunas, linhas;
  final List<int> dados;
  final List<AparenciaTile> paleta;
  final bool frente;
  final String? arquivo;
  final int tileW, tileH;

  /// `null` se o componente está incompleto (o editor não desenha; quem explica o erro é o validador).
  static MapaTiles? de(Object? t) {
    if (t is! Map) return null;
    final tam = t['tamanho'], col = t['colunas'], lin = t['linhas'], dados = t['dados'], paleta = t['paleta'];
    if (tam is! num || col is! num || lin is! num || dados is! List || paleta is! List) return null;
    final c = col.toInt(), l = lin.toInt();
    if (tam <= 0 || c <= 0 || l <= 0 || c * l > 512 * 512 || dados.length < c * l) return null;
    final ts = t['tileset'];
    return MapaTiles(
      tam.toDouble(),
      c,
      l,
      [for (final d in dados) d is num ? d.toInt() : 0],
      [for (final p in paleta) AparenciaTile.de(p)],
      frente: t['frente'] == true,
      arquivo: ts is Map && ts['arquivo'] is String ? ts['arquivo'] as String : null,
      tileW: ts is Map && ts['w'] is num ? (ts['w'] as num).toInt() : 16,
      tileH: ts is Map && ts['h'] is num ? (ts['h'] as num).toInt() : 16,
    );
  }

  int valor(int c, int l) => (c < 0 || l < 0 || c >= colunas || l >= linhas) ? -1 : dados[l * colunas + c];

  /// Quadro do tileset na célula (o primeiro, se animado); `null` se é cor lisa ou não desenha.
  (int, int)? quadroEm(int c, int l) {
    final v = valor(c, l);
    if (v <= 0 || v > paleta.length) return null;
    final a = paleta[v - 1];
    final q = a.quadros;
    if (q == null) return null;
    if (!a.auto) return q.first;
    var i = 0;
    if (valor(c, l - 1) == v) i += 1;
    if (valor(c + 1, l) == v) i += 2;
    if (valor(c, l + 1) == v) i += 4;
    if (valor(c - 1, l) == v) i += 8;
    return q[i];
  }

  /// Desenha só as células visíveis. [origem] é o canto superior esquerdo do mapa no mundo.
  void pintar(Canvas canvas, Size size, VistaViewport vp, Offset origem, ui.Image? imagem) {
    final m0 = vp.mundo(Offset.zero) - origem, m1 = vp.mundo(Offset(size.width, size.height)) - origem;
    final c0 = math.max(0, (m0.dx / tamanho).floor()), c1 = math.min(colunas - 1, (m1.dx / tamanho).floor());
    final l0 = math.max(0, (m0.dy / tamanho).floor()), l1 = math.min(linhas - 1, (m1.dy / tamanho).floor());
    final p = Paint()
      ..isAntiAlias = false
      ..filterQuality = FilterQuality.none;
    double sx(int c) => (vp.pan.dx + (origem.dx + c * tamanho) * vp.zoom).roundToDouble();
    double sy(int l) => (vp.pan.dy + (origem.dy + l * tamanho) * vp.zoom).roundToDouble();
    for (var l = l0; l <= l1; l++) {
      for (var c = c0; c <= c1; c++) {
        final v = valor(c, l);
        if (v <= 0 || v > paleta.length) continue;
        final destino = Rect.fromLTRB(sx(c), sy(l), sx(c + 1), sy(l + 1));
        final q = quadroEm(c, l);
        if (q != null && imagem != null) {
          canvas.drawImageRect(imagem,
              Rect.fromLTWH(q.$1 * tileW.toDouble(), q.$2 * tileH.toDouble(), tileW.toDouble(), tileH.toDouble()), destino, p);
        } else if (paleta[v - 1].cor != null) {
          p.color = paleta[v - 1].cor!;
          canvas.drawRect(destino, p);
        }
      }
    }
  }
}
