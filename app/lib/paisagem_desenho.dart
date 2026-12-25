// A paisagem da Veyra (noite, montanhas, pinheiros) e o pássaro, em curvas. Dart puro: o mesmo desenho vira SVG no teste
// e é pintado pelo Flutter em `paisagem.dart`.
import 'dart:math';

/// Um caminho: `M x y`, `L x y`, `C x1 y1 x2 y2 x y`, `Z`, guardado como números.
class Forma {
  Forma(String d, this.cor, {this.ate, this.opaco = 1}) : passos = _ler(d);
  final List<(String, List<double>)> passos;

  /// Cor de cima (0xAARRGGBB) e, se houver, a de baixo.
  final int cor;
  final int? ate;
  final double opaco;

  static List<(String, List<double>)> _ler(String d) => [
        for (final m in RegExp(r'([MLCZ])([^MLCZ]*)').allMatches(d))
          (m[1]!, [for (final n in m[2]!.trim().split(RegExp(r'[\s,]+'))) if (n.isNotEmpty) double.parse(n)]),
      ];

  String get svg => [for (final p in passos) '${p.$1}${p.$2.map((n) => n.toStringAsFixed(1)).join(' ')}'].join();
}

String _circulo(double x, double y, double r) {
  final k = r * 0.5523;
  return 'M${x - r} $y C${x - r} ${y - k} ${x - k} ${y - r} $x ${y - r} C${x + k} ${y - r} ${x + r} ${y - k} ${x + r} $y '
      'C${x + r} ${y + k} ${x + k} ${y + r} $x ${y + r} C${x - k} ${y + r} ${x - r} ${y + k} ${x - r} $y Z';
}

/// Uma faixa que se repete a cada [largura] e anda [passo] por segundo. O y 0 é o chão; negativo é para cima.
class Faixa {
  const Faixa(this.largura, this.passo, this.formas);
  final double largura, passo;
  final List<Forma> formas;
}

const ceuDeCima = 0xFF0B1220, ceuDoMeio = 0xFF1A2550, ceuDeBaixo = 0xFF7A5580;

/// Estrelas em frações da tela: x, y, raio e o ritmo do brilho.
final List<(double, double, double, double)> estrelas = () {
  final r = Random(5);
  return [for (var i = 0; i < 70; i++) (r.nextDouble(), pow(r.nextDouble(), 1.4) * 0.62, 0.6 + r.nextDouble() * 1.1, 0.5 + r.nextDouble() * 1.5)];
}();

final luaFormas = [
  Forma(_circulo(0, 0, 58), 0x14DDE4FF),
  Forma(_circulo(0, 0, 44), 0x1EDDE4FF),
  Forma(_circulo(0, 0, 32), 0xFFE9EDFF, ate: 0xFFC3CCEF),
  Forma(_circulo(-10, -7, 6.5), 0xFFC9D1F2),
  Forma(_circulo(9, 5, 4.5), 0xFFC4CCEE),
  Forma(_circulo(-3, 14, 3.4), 0xFFBFC8EC),
];

/// Montanha com o cume em (x, -h): a face da luz à direita e, nas altas, neve.
List<Forma> _montanha(double x, double h, double l, int cor, int luz, bool neve) => [
      Forma('M${x - l} 0 C${x - l * 0.6} ${-h * 0.36} ${x - l * 0.32} ${-h * 0.72} $x ${-h} C${x + l * 0.3} ${-h * 0.68} ${x + l * 0.62} ${-h * 0.4} ${x + l} 0 Z', cor),
      Forma('M$x ${-h} C${x + l * 0.3} ${-h * 0.68} ${x + l * 0.62} ${-h * 0.4} ${x + l} 0 L${x + l * 0.16} 0 C${x + l * 0.02} ${-h * 0.3} ${x + l * 0.2} ${-h * 0.55} $x ${-h} Z', luz),
      if (neve)
        Forma(
            'M$x ${-h} C${x - l * 0.08} ${-h * 0.92} ${x - l * 0.16} ${-h * 0.83} ${x - l * 0.23} ${-h * 0.75} '
            'C${x - l * 0.15} ${-h * 0.79} ${x - l * 0.12} ${-h * 0.7} ${x - l * 0.05} ${-h * 0.72} C$x ${-h * 0.75} ${x + l * 0.04} ${-h * 0.63} ${x + l * 0.1} ${-h * 0.68} '
            'C${x + l * 0.15} ${-h * 0.76} ${x + l * 0.19} ${-h * 0.72} ${x + l * 0.24} ${-h * 0.74} C${x + l * 0.17} ${-h * 0.81} ${x + l * 0.08} ${-h * 0.91} $x ${-h} Z',
            0xFFDCE4FB),
    ];

/// Três saias, do mais largo ao topo.
Forma _pinheiro(double x, double h, int cor, {double pe = 0}) {
  final l = h * 0.27, d = StringBuffer();
  for (final (b, t, k) in const [(0.1, 0.56, 1.0), (0.36, 0.8, 0.78), (0.6, 1.0, 0.54)]) {
    final w = l * k, yb = pe - h * b, yt = pe - h * t;
    d.write('M${x - w} $yb C${x - w * 0.45} ${yb - (yb - yt) * 0.3} ${x - w * 0.14} ${yb - (yb - yt) * 0.7} $x $yt '
        'C${x + w * 0.14} ${yb - (yb - yt) * 0.7} ${x + w * 0.45} ${yb - (yb - yt) * 0.3} ${x + w} $yb C${x + w * 0.4} ${yb + h * 0.035} ${x - w * 0.4} ${yb + h * 0.035} ${x - w} $yb Z ');
  }
  final t = h * 0.03;
  d.write('M${x - t} ${pe - h * 0.12} L${x + t} ${pe - h * 0.12} L${x + t} $pe L${x - t} $pe Z');
  return Forma('$d', cor);
}

String _nuvem(double x, double y, double k) =>
    'M${x - 60 * k} $y C${x - 76 * k} $y ${x - 74 * k} ${y - 20 * k} ${x - 52 * k} ${y - 18 * k} C${x - 48 * k} ${y - 40 * k} ${x - 14 * k} ${y - 44 * k} ${x - 4 * k} ${y - 27 * k} '
    'C${x + 8 * k} ${y - 38 * k} ${x + 34 * k} ${y - 32 * k} ${x + 36 * k} ${y - 16 * k} C${x + 60 * k} ${y - 20 * k} ${x + 66 * k} $y ${x + 50 * k} $y Z';

final List<Faixa> nuvens = [
  Faixa(1500, 7, [for (final (x, y, k) in const [(180.0, -455.0, 1.0), (640.0, -400.0, 0.7), (1130.0, -480.0, 1.2)]) Forma(_nuvem(x, y, k), 0xFF55629A, ate: 0xFF36426E, opaco: 0.55)]),
];

/// De trás para a frente. Um metro do chão até o topo do mundo são 500 unidades.
final List<Faixa> faixas = () {
  final r = Random(11);
  return [
    Faixa(1600, 5, [
      for (final (x, h, l) in const [(210.0, 235.0, 250.0), (560.0, 165.0, 220.0), (900.0, 270.0, 290.0), (1290.0, 200.0, 260.0)]) ..._montanha(x, h, l, 0xFF2A3768, 0xFF394882, true),
    ]),
    Faixa(1300, 10, [
      for (final (x, h, l) in const [(120.0, 120.0, 220.0), (430.0, 150.0, 240.0), (760.0, 105.0, 220.0), (1080.0, 140.0, 240.0)]) ..._montanha(x, h, l, 0xFF1C3550, 0xFF234260, false),
    ]),
    Faixa(1200, 18, [
      for (var x = 0.0; x < 1200; x += 30) _pinheiro(x + r.nextDouble() * 12, 70 + r.nextDouble() * 52, 0xFF11333A),
      Forma('M0 -14 L1200 -14 L1200 0 L0 0 Z', 0xFF11333A),
    ]),
    Faixa(1400, 34, [
      for (var x = 30.0; x < 1380; x += 95 + r.nextDouble() * 70) _pinheiro(x, 78 + r.nextDouble() * 62, x.toInt().isEven ? 0xFF1A5746 : 0xFF174B3F),
      for (var x = 60.0; x < 1380; x += 130 + r.nextDouble() * 80)
        Forma('M${x - 20} 0 C${x - 22} -16 ${x - 8} -20 ${x - 4} -14 C${x + 2} -24 ${x + 18} -18 ${x + 16} -8 C${x + 24} -8 ${x + 24} 0 ${x + 22} 0 Z', 0xFF2A7C5B),
    ]),
  ];
}();

// ---------- o pássaro ----------

/// Parte do pássaro; `asa` diz com que ombro ela bate (0 = corpo parado).
class Parte {
  Parte(String d, int cor, [this.asa = 0]) : forma = Forma(d, cor);
  final Forma forma;
  final int asa;
}

const passaroLargura = 700.0, passaroAltura = 400.0;
const ombros = [(0.0, 0.0), (330.0, 258.0), (440.0, 232.0)];
const _azul = 0xFF26468A, _azulClaro = 0xFF33589F, _escuro = 0xFF1B3568, _menta = 0xFF6BE8BB, _mentaEscura = 0xFF45C9A0;

final List<Parte> passaro = [
  // asa de trás
  Parte('M645 108 C606 122 570 138 540 156 C500 205 462 262 440 300 C468 300 492 294 512 286 C530 272 545 254 556 236 C540 236 524 238 510 241 C545 232 574 218 598 200 C616 172 632 140 645 108 Z', _escuro, 2),
  Parte('M700 0 C650 24 600 42 552 62 C538 68 530 76 522 86 L456 184 C440 250 412 306 372 342 C424 326 470 262 500 200 C518 164 534 144 558 131 L658 80 C674 54 688 28 700 0 Z', _menta, 2),
  // pés
  Parte('M292 330 C302 340 312 348 322 352 C312 368 298 380 284 386 C266 388 248 390 230 392 C250 370 270 350 292 330 Z', _mentaEscura),
  Parte('M396 330 C410 340 424 350 436 360 C448 370 460 380 470 392 C452 390 434 388 416 384 C402 374 390 360 380 346 Z', _mentaEscura),
  // corpo, crista e rosto
  Parte('M283 168 C284 112 312 74 348 56 C396 24 474 50 477 128 C478 206 442 306 384 340 C348 354 312 344 300 318 C284 274 280 214 283 168 Z', _azul),
  Parte('M288 22 C330 14 396 18 432 46 C410 50 372 56 346 64 C326 60 306 64 290 70 C298 62 306 56 316 52 C302 46 292 36 288 22 Z', _azulClaro),
  Parte('M396 94 C424 96 446 128 470 158 C468 232 434 312 384 340 C348 354 312 344 300 318 C326 292 344 262 350 232 C340 216 334 206 336 194 C360 186 360 142 372 114 C378 101 386 94 396 94 Z', _escuro),
  Parte('M438 148 C444 122 470 112 490 124 C486 142 478 158 466 170 C456 164 446 156 438 148 Z', _menta),
  // asa da frente
  Parte('M57 106 C100 124 146 140 190 158 L300 296 L302 320 C268 312 236 300 206 288 C184 274 166 256 152 237 C170 238 190 240 208 241 C172 232 140 218 112 200 C90 172 72 140 57 106 Z', _azulClaro, 1),
  Parte('M0 0 C60 22 120 42 178 64 C194 70 206 78 216 90 L354 236 C344 260 332 282 318 302 L184 155 C176 146 168 139 158 134 L42 80 C26 54 12 28 0 0 Z', _menta, 1),
];

/// Olho: centro, meia largura e meia altura.
const olho = (394.0, 131.0, 12.5, 20.0);

/// Quanto a asa está aberta para cima no instante [t]: 1 = no alto, negativo = embaixo.
double batida(double t) {
  final f = (t * 1.7) % 1;
  // Sobe devagar e desce depressa.
  final k = f < 0.58 ? 0.5 - 0.5 * cos(pi * f / 0.58) : 0.5 + 0.5 * cos(pi * (f - 0.58) / 0.42);
  return -0.28 + 1.28 * k;
}

/// O olho fecha por um instante de vez em quando.
double piscada(double t) => (t + 1.2) % 4.1 < 0.13 ? 0.12 : 1;
