// Contorno (stroke) como o player o mostra: segue a forma do desenho, por fora, ao centro ou por dentro. O player faz uma
// máscara pela distância à borda; aqui a forma é desenhada várias vezes à volta, que dá o mesmo à vista.
import 'dart:math' as math;

import 'package:flutter/material.dart';

import 'cor.dart';
import 'nivel.dart';
import 'tema.dart';
import 'ui_modelo.dart';

const ladosDoContorno = <(String, String)>[('externo', 'Por fora'), ('centro', 'No meio'), ('interno', 'Por dentro')];

/// Contorno ligado e com grossura; `null` se não há o que desenhar.
Json? contornoLigado(Object? c) => ligada(c) && numero((c as Json)['grossura'], 2) >= 0.25 ? c : null;

bool contornoAtras(Json c) => c['lado'] != 'centro' && c['lado'] != 'interno';

Color corDoContorno(Json c, [double alfa = 1]) {
  final l = c['cor'];
  final v = l is List && l.length == 3 ? [for (final x in l) numero(x).round().clamp(0, 255)] : const [0, 0, 0];
  return Color.fromARGB((alfa.clamp(0, 1) * 255).round(), v[0], v[1], v[2]);
}

/// Desenha o contorno de uma forma. [forma] pinta a silhueta cheia com o `Paint` recebido, deslocada por quem chama.
/// [area] é a caixa da forma. O externo vai atrás do desenho e os outros por cima: chame na ordem certa.
void desenharContorno(Canvas canvas, Rect area, Json c, double alfa, void Function(Canvas, ColorFilter) forma) {
  final g = numero(c['grossura'], 2);
  final lado = c['lado'];
  final fora = lado == 'interno' ? 0.0 : (lado == 'centro' ? g / 2 : g);
  final dentro = g - fora;
  final cor = ColorFilter.mode(corDoContorno(c), BlendMode.srcIn);
  final n = (12 + g * 2).round().clamp(12, 32);
  void aVolta(double r, void Function(Offset) f) {
    for (var i = 0; i < n; i++) {
      final a = 2 * math.pi * i / n;
      f(Offset(math.cos(a) * r, math.sin(a) * r));
    }
  }

  void em(Offset o) {
    canvas.save();
    canvas.translate(o.dx, o.dy);
    forma(canvas, cor);
    canvas.restore();
  }

  final tudo = area.inflate(fora + 2);
  canvas.saveLayer(tudo, Paint()..color = Colors.white.withValues(alpha: alfa.clamp(0, 1).toDouble()));
  if (fora > 0) aVolta(fora, em);
  em(Offset.zero);
  if (dentro > 0) {
    // O miolo é onde todas as cópias encolhidas se encontram: sai do contorno.
    canvas.saveLayer(tudo, Paint()..blendMode = BlendMode.dstOut);
    em(Offset.zero);
    aVolta(dentro, (o) {
      canvas.saveLayer(tudo, Paint()..blendMode = BlendMode.dstIn);
      em(o);
      canvas.restore();
    });
    canvas.restore();
  }
  canvas.restore();
}

/// Campos do contorno, iguais para um objeto do mapa e para um elemento da interface.
class FormContorno extends StatelessWidget {
  const FormContorno({super.key, required this.valor, required this.chave, required this.onMudar, this.habilitado = true});
  final Json? valor;
  final String chave;
  final bool habilitado;

  /// Recebe o contorno novo inteiro.
  final void Function(Json) onMudar;

  void _por(String campo, Object? v) {
    final n = Json.of(valor ?? const {});
    v == null ? n.remove(campo) : n[campo] = v;
    onMudar(n);
  }

  @override
  Widget build(BuildContext context) {
    final v = valor;
    final sim = ligada(v);
    final cor = v?['cor'];
    final lado = '${v?['lado'] ?? 'externo'}';
    return IgnorePointer(
      ignoring: !habilitado,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        GestureDetector(
          key: ValueKey('contorno-$chave'),
          behavior: HitTestBehavior.opaque,
          // Desligar guarda a cor e a grossura.
          onTap: () => v == null
              ? onMudar({
                  'grossura': 3,
                  'cor': <Object?>[0, 0, 0]
                })
              : _por('ligado', sim ? false : null),
          child: Padding(
            padding: const EdgeInsets.only(bottom: 4),
            child: Row(children: [
              Icon(sim ? Icons.check_box : Icons.check_box_outline_blank, size: 17, color: sim ? Cores.acento : Cores.fraco),
              const SizedBox(width: 8),
              const Expanded(child: Text('Contorno', style: TextStyle(fontSize: 12))),
            ]),
          ),
        ),
        if (sim) ...[
          CampoNum(
            key: ValueKey('contorno-g-$chave'),
            rotulo: 'Grossura',
            largura: 88,
            valor: numero(v!['grossura'], 2),
            min: 0,
            max: 16,
            habilitado: habilitado,
            onValor: (n) => _por('grossura', redondo(n)),
          ),
          CampoCor(
            key: ValueKey('contorno-cor-$chave'),
            rotulo: 'Cor',
            valor: cor is List && cor.length == 3 ? [for (final x in cor) numero(x).round()] : const [0, 0, 0],
            onValor: (c) => _por('cor', c),
          ),
          Campos('contorno', [Avancado(mudado: lado != 'externo', Padding(
            padding: const EdgeInsets.only(bottom: 6),
            child: Wrap(spacing: 4, runSpacing: 4, children: [
              for (final (id, nome) in ladosDoContorno)
                Botao(nome, key: ValueKey('contorno-$id-$chave'), ativo: lado == id, onPressed: () => _por('lado', id == 'externo' ? null : id)),
            ]),
          ))]),
        ],
      ]),
    );
  }
}
