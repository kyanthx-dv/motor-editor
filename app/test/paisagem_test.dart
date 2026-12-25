import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/paisagem_desenho.dart';

String _cor(int c) => '#${(c & 0xFFFFFF).toRadixString(16).padLeft(6, '0')}';

void main() {
  test('o desenho é todo de números válidos e a asa bate entre cima e baixo', () {
    for (final f in [...luaFormas, for (final x in [...nuvens, ...faixas]) ...x.formas, for (final p in passaro) p.forma]) {
      expect(f.passos.first.$1, 'M');
      for (final p in f.passos) {
        expect(p.$2.length, const {'M': 2, 'L': 2, 'C': 6, 'Z': 0}[p.$1]);
        expect(p.$2.every((n) => n.isFinite), isTrue);
      }
    }
    final b = [for (var t = 0.0; t < 2; t += 0.01) batida(t)];
    expect(b.every((x) => x >= -0.3 && x <= 1.01), isTrue);
    // Para ver: PAISAGEM_SAIDA=arquivo.svg
    final saida = Platform.environment['PAISAGEM_SAIDA'];
    if (saida == null) return;
    const w = 1366.0, h = 768.0, k = h / 620;
    var id = 0;
    final defs = StringBuffer(), corpo = StringBuffer();
    void forma(Forma f, [String t = '']) {
      var cor = _cor(f.cor);
      final a = (f.cor >> 24 & 255) / 255 * f.opaco;
      if (f.ate != null) {
        defs.write('<linearGradient id="g${++id}" x1="0" y1="0" x2="0" y2="1"><stop stop-color="$cor"/><stop offset="1" stop-color="${_cor(f.ate!)}"/></linearGradient>');
        cor = 'url(#g$id)';
      }
      corpo.write('<path d="${f.svg}" fill="$cor" fill-opacity="$a" $t/>');
    }

    for (final e in estrelas) {
      corpo.write('<circle cx="${e.$1 * w}" cy="${e.$2 * h}" r="${e.$3}" fill="#E8ECFF"/>');
    }
    corpo.write('<g transform="translate(${w * 0.82} ${h * 0.2}) scale($k)">');
    luaFormas.forEach(forma);
    corpo.write('</g>');
    for (final f in [...nuvens, ...faixas]) {
      for (var x = 0.0; x < w / k; x += f.largura) {
        corpo.write('<g transform="translate(${x * k} ${h - 46}) scale($k)">');
        f.formas.forEach(forma);
        corpo.write('</g>');
      }
    }
    corpo.write('<rect y="${h - 47}" width="$w" height="47" fill="#2E8A64"/><rect y="${h - 40}" width="$w" height="40" fill="#143F38"/>');
    for (final (i, asa) in const [1.0, 0.45, -0.28].indexed) {
      corpo.write('<g transform="translate(${160 + i * 340} 150) scale(0.42)">');
      for (final p in passaro) {
        final (ox, oy) = ombros[p.asa];
        forma(p.forma, p.asa == 0 ? '' : 'transform="translate($ox $oy) scale(1 $asa) translate(${-ox} ${-oy})"');
      }
      corpo.write('<ellipse cx="${olho.$1}" cy="${olho.$2}" rx="${olho.$3}" ry="${olho.$4}" fill="#fff"/></g>');
    }
    File(saida).writeAsStringSync('<svg xmlns="http://www.w3.org/2000/svg" width="$w" height="$h"><defs><linearGradient id="c" x1="0" y1="0" x2="0" y2="1">'
        '<stop offset="0.12" stop-color="${_cor(ceuDeCima)}"/><stop offset="0.55" stop-color="${_cor(ceuDoMeio)}"/><stop offset="1" stop-color="${_cor(ceuDeBaixo)}"/></linearGradient>$defs</defs>'
        '<rect width="$w" height="$h" fill="url(#c)"/>$corpo</svg>');
  });
}
