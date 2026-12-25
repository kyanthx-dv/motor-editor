// Luz e neon como o player os mostra (`luz.rs` e `brilho.rs`): a cena escura (`estado.luz`), quem ilumina (`Luz`) e o
// halo colorido à volta de uma forma (`Brilho`, `Texto.brilho` e `estilo.brilho`).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'cor.dart';
import 'nivel.dart';
import 'tema.dart';
import 'ui_modelo.dart';

List<int> _tres(Object? c, List<int> padrao) =>
    c is List && c.length == 3 ? [for (final x in c) numero(x).round().clamp(0, 255)] : padrao;
Color _rgb(List<int> c, [double alfa = 1]) => Color.fromARGB((alfa.clamp(0, 1) * 255).round(), c[0], c[1], c[2]);

const corDoNeon = [80, 220, 255];
const corDaLuz = [255, 220, 160];
const corDoEscuro = [18, 24, 60];

/// Neon ligado e com tamanho; `null` se não há o que desenhar.
Json? neonLigado(Object? b) => ligada(b) && numero((b as Json)['tamanho'], 16) >= 1 && numero(b['forca'], 1) > 0 ? b : null;

/// O halo de uma forma. [forma] pinta a silhueta com o filtro recebido; [escala] = pixels da tela por pixel do jogo.
void desenharHalo(Canvas canvas, Rect area, Json b, double alfa, double escala, void Function(Canvas, ColorFilter) forma, {bool somar = false}) {
  final g = numero(b['tamanho'], 16) * escala;
  final cor = ColorFilter.mode(_rgb(_tres(b['cor'], corDoNeon)), BlendMode.srcIn);
  final s = math.max(0.5, g / 2.9);
  canvas.saveLayer(
      area.inflate(g * 1.6 + 4),
      Paint()
        ..blendMode = somar ? BlendMode.plus : BlendMode.srcOver
        ..color = Colors.white.withValues(alpha: (alfa * numero(b['forca'], 1)).clamp(0, 1).toDouble()));
  for (var i = 0; i < 3; i++) {
    canvas.saveLayer(null, Paint()..imageFilter = ui.ImageFilter.blur(sigmaX: s, sigmaY: s, tileMode: TileMode.decal));
    forma(canvas, cor);
    canvas.restore();
  }
  // Por dentro fica só um banho de cor, para o desenho continuar a ler-se.
  canvas.saveLayer(null, Paint()..blendMode = BlendMode.dstOut..color = const Color(0x99FFFFFF));
  forma(canvas, cor);
  canvas.restore();
  canvas.restore();
}

/// Uma luz já em pixels da tela.
typedef Foco = ({Offset centro, double raio, List<int> cor, double forca, double? abertura, double angulo});

/// A luz de um objeto; `null` se está apagada. [giro] em radianos.
Foco? focoDe(Object? l, Offset Function(Offset) tela, Offset centro, double zoom, double giro) {
  if (l is! Json || l['ligada'] == false) return null;
  final raio = numero(l['raio'], 150), forca = numero(l['forca'], 1);
  if (raio < 1 || forca <= 0) return null;
  return (
    centro: tela(centro + Offset(numero(l['dx']), numero(l['dy']))),
    raio: raio * zoom,
    cor: _tres(l['cor'], corDaLuz),
    forca: forca,
    abertura: l['abertura'] is num ? numero(l['abertura']) * math.pi / 180 : null,
    // Sem jogo a correr não há rato nem movimento: aponta para o ângulo inicial.
    angulo: numero(l['angulo']) * math.pi / 180 + (l['aponta'] == null || l['aponta'] == 'fixa' ? giro : 0),
  );
}

/// Quanto a cena está escura, de 0 a 1.
double escuroDaCena(Object? luz, Json vars) {
  if (luz is! Json || luz['ligada'] == false) return 0;
  final e = luz['escuro'];
  return (e is String ? numero(vars[e]) : numero(e, 0.7)).clamp(0, 1).toDouble();
}

/// Escurece o que já está desenhado em [area] e acende as luzes.
void desenharEscuro(Canvas canvas, Rect area, Json luz, double escuro, List<Foco> focos) {
  final cor = _tres(luz['cor'], corDoEscuro);
  int base(int c) => ((1 - escuro) * 255 + escuro * c * (1 - escuro * 0.75)).round().clamp(0, 255);
  canvas.saveLayer(area, Paint()..blendMode = BlendMode.multiply);
  canvas.drawRect(area, Paint()..color = Color.fromARGB(255, base(cor[0]), base(cor[1]), base(cor[2])));
  for (final f in focos) {
    if (!area.overlaps(Rect.fromCircle(center: f.centro, radius: f.raio))) continue;
    final circulo = Rect.fromCircle(center: f.centro, radius: f.raio);
    // A mesma queda do player: (1 - d²)².
    const n = 8;
    Paint tinta(double forca) => Paint()
      ..blendMode = BlendMode.plus
      ..shader = ui.Gradient.radial(f.centro, f.raio, [
        for (var i = 0; i <= n; i++) _rgb(f.cor, math.pow(1 - math.pow(i / n, 2), 2).toDouble() * forca),
      ], [for (var i = 0; i <= n; i++) i / n]);
    for (var resta = f.forca; resta > 0.01; resta -= 1) {
      final t = tinta(math.min(1, resta));
      final a = f.abertura;
      if (a == null) {
        canvas.drawCircle(f.centro, f.raio, t);
      } else {
        final cone = Path()
          ..moveTo(f.centro.dx, f.centro.dy)
          ..arcTo(circulo, f.angulo - a / 2, a, false)
          ..close();
        canvas.drawPath(cone, t..maskFilter = MaskFilter.blur(BlurStyle.normal, math.max(1, f.raio * 0.04)));
        canvas.drawCircle(f.centro, math.min(40, f.raio), tinta(math.min(1, resta) * 0.6));
      }
    }
  }
  canvas.restore();
}

Widget _marca(String chave, String nome, bool sim, VoidCallback? aoTocar) => GestureDetector(
      key: ValueKey(chave),
      behavior: HitTestBehavior.opaque,
      onTap: aoTocar,
      child: Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          Icon(sim ? Icons.check_box : Icons.check_box_outline_blank, size: 17, color: sim ? Cores.acento : Cores.fraco),
          const SizedBox(width: 8),
          Expanded(child: Text(nome, style: const TextStyle(fontSize: 12))),
        ]),
      ),
    );

/// Neon de um objeto, de um texto ou de um elemento da interface.
class FormNeon extends StatelessWidget {
  const FormNeon({super.key, required this.valor, required this.chave, required this.onMudar, this.pulsa = false, this.habilitado = true});
  final Json? valor;
  final String chave;
  final bool pulsa, habilitado;
  final void Function(Json) onMudar;

  void _por(String campo, Object? v) {
    final n = Json.of(valor ?? const {});
    v == null ? n.remove(campo) : n[campo] = v;
    onMudar(n);
  }

  @override
  Widget build(BuildContext context) {
    final v = valor, sim = ligada(valor);
    return IgnorePointer(
      ignoring: !habilitado,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        // Desligar guarda a cor e o tamanho.
        _marca('neon-$chave', 'Neon', sim,
            () => v == null ? onMudar({'cor': <Object?>[...corDoNeon], 'tamanho': 16}) : _por('ligado', sim ? false : null)),
        if (sim)
          Campos('neon', [
            CampoCor(key: ValueKey('neon-cor-$chave'), rotulo: 'Cor', valor: _tres(v!['cor'], corDoNeon), onValor: (c) => _por('cor', c)),
            CampoNum(
                key: ValueKey('neon-tamanho-$chave'),
                rotulo: 'Tamanho',
                largura: 88,
                valor: numero(v['tamanho'], 16),
                min: 1,
                max: 64,
                onValor: (n) => _por('tamanho', redondo(n))),
            Avancado(
                CampoNum(
                    key: ValueKey('neon-forca-$chave'),
                    rotulo: 'Força %',
                    largura: 88,
                    valor: numero(v['forca'], 1) * 100,
                    inteiro: true,
                    min: 0,
                    max: 100,
                    onValor: (n) => _por('forca', n >= 100 ? null : redondo(n / 100))),
                mudado: v['forca'] != null),
            if (pulsa)
              Avancado(
                  CampoNum(
                      key: ValueKey('neon-pulsar-$chave'),
                      rotulo: 'Pulsa (s)',
                      largura: 88,
                      valor: numero(v['pulsar']),
                      min: 0,
                      max: 60,
                      onValor: (n) => _por('pulsar', n <= 0 ? null : redondo(n))),
                  mudado: v['pulsar'] != null),
          ]),
      ]),
    );
  }
}

/// `estado.luz`: a noite da cena. [ver]/[aoVer] ligam o escuro só aqui no editor.
class FormEscuro extends StatelessWidget {
  const FormEscuro({super.key, required this.valor, required this.onMudar, required this.ver, required this.aoVer, this.habilitado = true});
  final Json? valor;
  final void Function(Json) onMudar;
  final bool ver, habilitado;
  final void Function(bool) aoVer;

  @override
  Widget build(BuildContext context) {
    final v = valor ?? const <String, dynamic>{};
    final sim = valor != null && v['ligada'] != false;
    void por(String k, Object? x) => onMudar({...v, k: x});
    return IgnorePointer(
      ignoring: !habilitado,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        _marca('cena-escura', 'Cena escura', sim, () {
          if (sim) return por('ligada', false);
          onMudar({'escuro': 0.85, 'cor': <Object?>[...corDoEscuro], ...v}..remove('ligada'));
        }),
        if (sim) ...[
          if (v['escuro'] is String)
            Padding(padding: const EdgeInsets.only(bottom: 6), child: Text('Segue a variável "${v['escuro']}" (0 = dia, 1 = noite).', style: TextStyle(fontSize: 11.5, color: Cores.fraco)))
          else
            CampoNum(
                key: const ValueKey('cena-escuro'),
                rotulo: 'Escuro %',
                largura: 88,
                valor: numero(v['escuro'], 0.7) * 100,
                inteiro: true,
                min: 0,
                max: 100,
                onValor: (n) => por('escuro', redondo(n / 100))),
          CampoCor(key: const ValueKey('cena-escuro-cor'), rotulo: 'Cor da noite', valor: _tres(v['cor'], corDoEscuro), onValor: (c) => por('cor', c)),
          const SizedBox(height: 4),
          _marca('ver-escuro', 'Ver o escuro enquanto edito', ver, () => aoVer(!ver)),
          Padding(
            padding: const EdgeInsets.only(top: 4),
            child: Text('Para iluminar: crie um objeto "Luz" ou adicione o componente Luz a quem quiser. Textos e interface não escurecem.',
                style: TextStyle(fontSize: 11, color: Cores.fraco, height: 1.35)),
          ),
        ],
      ]),
    );
  }
}
