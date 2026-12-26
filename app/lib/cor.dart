// Escolher uma cor: campo com amostra e janela com quadro de saturação e brilho, matiz e código #RRGGBB.
import 'package:flutter/material.dart';

import 'interface.dart';
import 'tema.dart';

String hexDaCor(List<int> c) => '#${[for (final v in c) v.clamp(0, 255).toRadixString(16).padLeft(2, '0')].join().toUpperCase()}';

/// `#FF8800`, `ff8800` ou `f80`; `null` se não é cor.
List<int>? corDoHex(String t) {
  var h = t.trim().replaceFirst('#', '');
  if (h.length == 3) h = [for (final c in h.split('')) '$c$c'].join();
  final v = h.length == 6 ? int.tryParse(h, radix: 16) : null;
  return v == null ? null : [(v >> 16) & 255, (v >> 8) & 255, v & 255];
}

List<int> _daCor(Color c) => [(c.r * 255).round(), (c.g * 255).round(), (c.b * 255).round()];

const _prontas = <List<int>>[
  [255, 255, 255], [180, 186, 200], [90, 96, 116], [40, 44, 60], [24, 28, 40], [0, 0, 0],
  [235, 90, 90], [255, 140, 66], [255, 200, 64], [110, 200, 110], [60, 170, 160], [80, 170, 245],
  [58, 96, 190], [130, 100, 230], [210, 100, 200], [150, 105, 70],
];

/// Amostra que abre a janela de cor. Com [podeTirar], um × volta ao padrão.
class CampoCor extends StatelessWidget {
  const CampoCor({super.key, required this.rotulo, required this.valor, required this.onValor, this.aoTirar, this.vazio = 'padrão'});
  final String rotulo, vazio;
  final List<int>? valor;
  final void Function(List<int>) onValor;
  final VoidCallback? aoTirar;

  @override
  Widget build(BuildContext context) {
    final v = valor;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        SizedBox(width: 88, child: Text(rotulo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
        Expanded(
          child: GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () async {
              final c = await showDialog<List<int>>(context: context, builder: (_) => DialogoCor(inicial: v ?? const [255, 255, 255]));
              if (c != null) onValor(c);
            },
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 6),
                decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.bordaCampo)),
                child: Row(children: [
                  Container(
                    width: 26,
                    height: 14,
                    decoration: BoxDecoration(
                      color: v == null ? null : Color.fromARGB(255, v[0], v[1], v[2]),
                      borderRadius: BorderRadius.circular(3),
                      border: Border.all(color: Cores.linha),
                    ),
                  ),
                  const SizedBox(width: 8),
                  Expanded(child: Text(v == null ? vazio : hexDaCor(v), style: letra(11.5, v == null ? Cores.fraco : Cores.texto))),
                ]),
              ),
            ),
          ),
        ),
        if (v != null && aoTirar != null) BotaoIcone(Icons.close, dica: 'Tirar', cor: Cores.fraco, onPressed: aoTirar),
      ]),
    );
  }
}

class DialogoCor extends StatefulWidget {
  const DialogoCor({super.key, required this.inicial});
  final List<int> inicial;
  @override
  State<DialogoCor> createState() => _DialogoCorState();
}

class _DialogoCorState extends State<DialogoCor> {
  late HSVColor _c = HSVColor.fromColor(Color.fromARGB(255, widget.inicial[0], widget.inicial[1], widget.inicial[2]));
  late final TextEditingController _hex = TextEditingController(text: hexDaCor(widget.inicial));

  @override
  void dispose() {
    _hex.dispose();
    super.dispose();
  }

  List<int> get _rgb => _daCor(_c.toColor());

  void _por(HSVColor c) => setState(() {
        _c = c;
        _hex.text = hexDaCor(_rgb);
      });

  Widget _arrastar(double w, double h, void Function(double x, double y) f, Widget filho) => GestureDetector(
        onPanDown: (d) => f((d.localPosition.dx / w).clamp(0.0, 1.0), (d.localPosition.dy / h).clamp(0.0, 1.0)),
        onPanUpdate: (d) => f((d.localPosition.dx / w).clamp(0.0, 1.0), (d.localPosition.dy / h).clamp(0.0, 1.0)),
        child: SizedBox(width: w, height: h, child: filho),
      );

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 292,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            _arrastar(
              260,
              150,
              (x, y) => _por(_c.withSaturation(x).withValue(1 - y)),
              CustomPaint(painter: _Quadro(_c)),
            ),
            const SizedBox(height: 10),
            _arrastar(260, 16, (x, _) => _por(_c.withHue((x * 360).clamp(0.0, 359.9))), CustomPaint(painter: _Matiz(_c.hue))),
            const SizedBox(height: 12),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final p in _prontas)
                GestureDetector(
                  onTap: () => _por(HSVColor.fromColor(Color.fromARGB(255, p[0], p[1], p[2]))),
                  child: Container(
                    width: 24,
                    height: 24,
                    decoration: BoxDecoration(
                      color: Color.fromARGB(255, p[0], p[1], p[2]),
                      borderRadius: BorderRadius.circular(5),
                      border: Border.all(color: Cores.linha),
                    ),
                  ),
                ),
            ]),
            const SizedBox(height: 12),
            Row(children: [
              Container(
                width: 44,
                height: 28,
                decoration: BoxDecoration(color: _c.toColor(), borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.linha)),
              ),
              const SizedBox(width: 8),
              Expanded(
                child: TextField(
                  key: const ValueKey('cor-hex'),
                  controller: _hex,
                  style: letra(12.5),
                  decoration: decoracaoCampo(),
                  onChanged: (t) {
                    final c = corDoHex(t);
                    if (c != null) setState(() => _c = HSVColor.fromColor(Color.fromARGB(255, c[0], c[1], c[2])));
                  },
                ),
              ),
            ]),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 6),
              Botao('Usar', destaque: true, onPressed: () => Navigator.of(context).pop(_rgb)),
            ]),
          ]),
        ),
      );
}

class _Quadro extends CustomPainter {
  _Quadro(this.c);
  final HSVColor c;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    final puro = HSVColor.fromAHSV(1, c.hue, 1, 1).toColor();
    canvas.drawRect(r, Paint()..shader = LinearGradient(colors: [Colors.white, puro]).createShader(r));
    canvas.drawRect(
        r,
        Paint()
          ..shader = const LinearGradient(begin: Alignment.topCenter, end: Alignment.bottomCenter, colors: [Colors.transparent, Colors.black])
              .createShader(r));
    canvas.drawCircle(
        Offset(c.saturation * s.width, (1 - c.value) * s.height),
        6,
        Paint()
          ..style = PaintingStyle.stroke
          ..strokeWidth = 2
          ..color = c.value > 0.6 ? Colors.black : Colors.white);
  }

  @override
  bool shouldRepaint(covariant _Quadro o) => o.c != c;
}

class _Matiz extends CustomPainter {
  _Matiz(this.h);
  final double h;
  @override
  void paint(Canvas canvas, Size s) {
    final r = Offset.zero & s;
    canvas.drawRect(
        r, Paint()..shader = LinearGradient(colors: [for (var i = 0; i <= 6; i++) HSVColor.fromAHSV(1, i * 60.0 % 360, 1, 1).toColor()]).createShader(r));
    canvas.drawRect(Rect.fromCenter(center: Offset(h / 360 * s.width, s.height / 2), width: 5, height: s.height), Paint()..color = Colors.white);
  }

  @override
  bool shouldRepaint(covariant _Matiz o) => o.h != h;
}
