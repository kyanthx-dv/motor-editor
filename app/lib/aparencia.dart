// Componente `Aparencia` de um objeto do mapa: que imagem o quadrado mostra e com que cor. Só apresentação e edição do
// JSON; quem confere o contrato é o player (`aparencia.rs`).
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'contorno.dart';
import 'cor.dart';
import 'interface.dart';
import 'luz.dart';
import 'nivel.dart';
import 'tema.dart';
import 'ui_modelo.dart';

/// Formas prontas para um objeto (os cantos redondos esticariam junto com ele).
final formasDoMapa = [
  for (final i in imagensProntas)
    if (i.$1 != 'motor/arredondado.png') i
];
const quadrado = 'motor/quadrado.png';

List<int>? corDaAparencia(Json? a) {
  final c = a?['cor'];
  return c is List && c.length == 3 && c.every((v) => v is num) ? [for (final v in c) (v as num).round().clamp(0, 255)] : null;
}

Color _cor(List<int> c, [double alfa = 1]) => Color.fromARGB((alfa.clamp(0, 1) * 255).round(), c[0], c[1], c[2]);

/// Desenha o objeto como o player: a imagem (ou o quadrado) pintada ou coberta, girada e com a opacidade dela.
/// [base] é a cor do `Retangulo`; `null` se o objeto tem `Sprite` (a cor então multiplica o desenho).
///
/// Com [neon], desenha só o halo dele (que o player soma por cima de tudo, para brilhar no escuro).
void desenharAparencia(Canvas canvas, Rect r, Json a,
    {ui.Image? img, Rect? recorte, List<int>? base, bool flipX = false, bool flipY = false, bool suave = false, Json? contorno, Json? neon, double zoom = 1}) {
  final cobre = a['modo'] == 'cobrir';
  final propria = numero(a['arco_iris']) > 0 ? const [255, 0, 0] : corDaAparencia(a);
  final alfa = numero(a['alfa'], 1).clamp(0.0, 1.0);
  final pinta = (cobre ? null : propria) ?? base ?? const [255, 255, 255];
  final escala = numero(a['escala'], 1);
  canvas.save();
  canvas.translate(r.center.dx, r.center.dy);
  canvas.rotate(numero(a['rot']));
  canvas.scale(escala * (flipX ? -1 : 1), escala * (flipY ? -1 : 1));
  final d = Rect.fromCenter(center: Offset.zero, width: r.width, height: r.height);
  // [contorno] já vem com a grossura em pixels da tela; a escala da aparência não o engrossa.
  void silhueta(Canvas cv, ColorFilter cor) {
    final q = Paint()..colorFilter = cor;
    img == null ? cv.drawRect(d, q) : cv.drawImageRect(img, recorte ?? Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), d, q);
  }

  if (neon != null) {
    desenharHalo(canvas, d, neon, alfa, zoom / (escala <= 0 ? 1 : escala), silhueta, somar: true);
    return canvas.restore();
  }

  final traco = contorno == null ? null : {...contorno, 'grossura': numero(contorno['grossura']) / (escala <= 0 ? 1 : escala)};
  if (traco != null && contornoAtras(traco)) desenharContorno(canvas, d, traco, alfa, silhueta);
  final p = Paint()
    ..isAntiAlias = numero(a['rot']) != 0
    ..filterQuality = suave ? FilterQuality.medium : FilterQuality.none;
  if (img == null) {
    canvas.drawRect(d, p..color = _cor(pinta, alfa));
    if (cobre && propria != null) canvas.drawRect(d, p..color = _cor(propria, alfa * numero(a['forca'], 1)));
  } else {
    final de = recorte ?? Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble());
    canvas.drawImageRect(
        img,
        de,
        d,
        p
          ..color = Colors.white.withValues(alpha: alfa)
          ..colorFilter = ColorFilter.mode(_cor(pinta), BlendMode.modulate));
    if (cobre && propria != null) {
      // Só a silhueta, toda da cor.
      canvas.drawImageRect(
          img,
          de,
          d,
          p
            ..color = Colors.white.withValues(alpha: alfa * numero(a['forca'], 1).clamp(0.0, 1.0))
            ..colorFilter = ColorFilter.mode(_cor(propria), BlendMode.srcIn));
    }
  }
  if (traco != null && !contornoAtras(traco)) desenharContorno(canvas, d, traco, alfa, silhueta);
  canvas.restore();
}

/// Tira o que é igual ao padrão do player: a cena fica curta e um objeto sem nada mudado perde o componente.
Json limparAparencia(Json a) {
  final r = Json.of(a);
  const padroes = {'alfa': 1, 'rot': 0, 'escala': 1, 'arco_iris': 0, 'modo': 'pintar', 'imagem': quadrado, 'ligado': true};
  for (final p in padroes.entries) {
    if (r[p.key] == p.value) r.remove(p.key);
  }
  if (r['modo'] != 'cobrir' || r['forca'] == 1) r.remove('forca');
  return r;
}

/// Os campos da seção Aparência do inspetor.
class FormAparencia extends StatelessWidget {
  const FormAparencia({
    super.key,
    required this.valor,
    required this.chave,
    required this.temSprite,
    required this.corDoObjeto,
    required this.habilitado,
    required this.onMudar,
    required this.onCor,
    required this.pedirImagem,
    required this.verCodigo,
  });
  final Json valor;
  final String chave;

  /// Com `Sprite`, a imagem é a dele: aqui só se muda a cor e o resto.
  final bool temSprite;
  final List<int> corDoObjeto;
  final bool habilitado;
  final void Function(Json) onMudar;

  /// A cor do `Retangulo` (o objeto sem `Sprite`).
  final void Function(List<int>) onCor;
  final Future<String?> Function()? pedirImagem;
  final VoidCallback verCodigo;

  void _por(String campo, Object? v) {
    final n = Json.of(valor);
    v == null ? n.remove(campo) : n[campo] = v;
    onMudar(limparAparencia(n));
  }

  Widget _escolha(String k, String rotulo, String atual, List<(String, String)> opcoes, void Function(String) f) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 88, child: Text(rotulo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          Expanded(
            child: PopupMenuButton<String>(
              key: ValueKey(k),
              tooltip: '',
              enabled: habilitado,
              color: Cores.painel,
              onSelected: f,
              itemBuilder: (_) => [
                for (final o in opcoes)
                  PopupMenuItem(
                    value: o.$1,
                    height: 32,
                    child: Text(o.$2, style: TextStyle(fontSize: 12.5, color: o.$1 == atual ? Cores.acento : Cores.texto)),
                  ),
              ],
              child: Container(
                height: 26,
                padding: const EdgeInsets.only(left: 8, right: 4),
                decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.bordaCampo)),
                child: Row(children: [
                  Expanded(
                    child: Text(opcoes.where((o) => o.$1 == atual).firstOrNull?.$2 ?? atual,
                        overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ),
                  Icon(Icons.expand_more, size: 16, color: Cores.fraco),
                ]),
              ),
            ),
          ),
        ]),
      );

  Widget _num(String campo, String rotulo, double v, double min, double max, Object Function(double) para, {bool inteiro = true, double largura = 88}) => CampoNum(
        key: ValueKey('ap-$campo-$chave'),
        rotulo: rotulo,
        largura: largura,
        valor: v,
        inteiro: inteiro,
        min: min,
        max: max,
        habilitado: habilitado,
        onValor: (n) => _por(campo, para(n)),
      );

  @override
  Widget build(BuildContext context) {
    final imagem = valor['imagem'] is String ? valor['imagem'] as String : quadrado;
    final pronta = !temSprite && imagemPronta(imagem);
    final cobre = valor['modo'] == 'cobrir';
    final arco = numero(valor['arco_iris']);
    final cor = corDaAparencia(valor);
    // Sem `Sprite`, a cor é a do próprio objeto, a não ser que o componente já diga outra.
    final doObjeto = !temSprite && !cobre && cor == null;
    return IgnorePointer(
      ignoring: !habilitado,
      child: Campos('aparencia', [
        if (valor.isNotEmpty)
          Avancado(mudado: valor['ligado'] == false, Tooltip(
            message: 'Desligar guarda tudo o que está aqui, sem mostrar. No script: e:desligar("aparencia")',
            child: GestureDetector(
              key: const ValueKey('ap-ligado'),
              behavior: HitTestBehavior.opaque,
              onTap: () => _por('ligado', valor['ligado'] == false),
              child: Padding(
                padding: const EdgeInsets.only(bottom: 6),
                child: Row(children: [
                  Icon(valor['ligado'] == false ? Icons.check_box_outline_blank : Icons.check_box,
                      size: 17, color: valor['ligado'] == false ? Cores.fraco : Cores.acento),
                  const SizedBox(width: 8),
                  const Text('Ligada', style: TextStyle(fontSize: 12)),
                ]),
              ),
            ),
          )),
        if (!temSprite)
          _escolha('ap-forma', 'Forma', imagem, [
            ...formasDoMapa,
            if (!formasDoMapa.any((f) => f.$1 == imagem)) (imagem, imagem.split('/').last),
            if (pedirImagem != null) ('+', 'PNG do projeto…'),
          ], (v) async {
            final a = v == '+' ? await pedirImagem!() : v;
            if (a != null) _por('imagem', a);
          }),
        if (arco <= 0)
          CampoCor(
            key: ValueKey('ap-cor-$chave'),
            rotulo: 'Cor',
            valor: doObjeto ? corDoObjeto : cor,
            vazio: 'a do desenho',
            onValor: (c) => doObjeto ? onCor(c) : _por('cor', c),
            aoTirar: doObjeto || cor == null ? null : () => _por('cor', null),
          ),
        if (!pronta) ...[
          Avancado(mudado: cobre, _escolha('ap-modo', 'A cor', cobre ? 'cobrir' : 'pintar',
              const [('pintar', 'Pinta o desenho'), ('cobrir', 'Cobre o desenho')], (v) => _por('modo', v))),
          if (cobre) _num('forca', 'Força %', numero(valor['forca'], 1) * 100, 0, 100, (v) => redondo(v / 100)),
          Avancado(mudado: cobre, Padding(
            padding: const EdgeInsets.only(bottom: 6, top: 2),
            child: Text(
              cobre ? 'Só a silhueta aparece, toda da cor. Serve para desenhos escuros.' : 'O branco do desenho fica da cor; o preto continua preto.',
              style: TextStyle(fontSize: 11, color: Cores.fraco, height: 1.35),
            ),
          )),
        ],
        Row(children: [
          Expanded(child: _num('alfa', 'Opaco %', numero(valor['alfa'], 1) * 100, 0, 100, (v) => redondo(v / 100), largura: 52)),
          const SizedBox(width: 6),
          Expanded(
              child: _num('rot', 'Giro °', numero(valor['rot']) * 180 / math.pi, -360, 360,
                  (v) => double.parse((v * math.pi / 180).toStringAsFixed(5)),
                  largura: 40)),
        ]),
        Avancado(mudado: arco > 0, Row(children: [
          // O arco-íris é coisa de script (e:arco_iris(3)); aqui só aparece se a cena já o traz, para dar para desligar.
          Expanded(child: arco > 0 ? _num('arco_iris', 'Arco-íris (s)', arco, 0, 600, (v) => redondo(v), inteiro: false) : const SizedBox()),
          BotaoIcone(Icons.code, key: const ValueKey('ap-codigo'), dica: 'Ver código', onPressed: habilitado ? verCodigo : null),
        ])),
      ]),
    );
  }
}
