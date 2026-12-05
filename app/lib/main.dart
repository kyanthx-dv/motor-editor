// Interface mínima do editor. Aqui só há apresentação, gestos e campos: abrir, selecionar, arrastar, editar
// cor/tamanho/velocidade, prévia (iniciar/pausar/parar), validar e salvar. Estado, validação e simulação são do Rust.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart' show rootBundle;
import 'package:path_provider/path_provider.dart';

import 'ffi.dart';

void main() => runApp(const EditorApp());

class EditorApp extends StatelessWidget {
  const EditorApp({super.key});
  @override
  Widget build(BuildContext context) => MaterialApp(
        title: 'Motor Editor',
        theme: ThemeData(colorSchemeSeed: Colors.indigo, useMaterial3: true),
        home: const TelaEditor(),
      );
}

class TelaEditor extends StatefulWidget {
  const TelaEditor({super.key, this.editor});

  /// Para testes de widget; no app fica nulo e a biblioteca nativa é aberta.
  final EditorNativo? editor;
  @override
  State<TelaEditor> createState() => _TelaEditorState();
}

class _TelaEditorState extends State<TelaEditor> with SingleTickerProviderStateMixin {
  late EditorNativo ed;
  late final double telaW, telaH;
  Quadro? quadro;
  int? sel;
  Propriedades? prop;
  bool previa = false;
  bool tocando = false;
  String status = 'Pronto.';
  bool statusErro = false;
  final caminho = TextEditingController(text: 'cena.json');
  late final Ticker _ticker;
  Duration _ultimo = Duration.zero;
  Offset _agarre = Offset.zero;
  bool _arrastando = false;

  @override
  void initState() {
    super.initState();
    ed = widget.editor ?? EditorNativo.abrirBiblioteca();
    final t = ed.tela();
    telaW = t.$1;
    telaH = t.$2;
    _ticker = createTicker(_tick);
    _atualizar();
    _prepararCaminho();
  }

  @override
  void dispose() {
    _ticker.dispose();
    ed.liberar();
    caminho.dispose();
    super.dispose();
  }

  /// Android: a cena fica na pasta do app; na primeira vez recebe a cena de exemplo (cópia do arquivo, sem edição).
  Future<void> _prepararCaminho() async {
    if (!Platform.isAndroid) return;
    try {
      final dir = await getApplicationDocumentsDirectory();
      final f = File('${dir.path}/cena.json');
      if (!await f.exists()) {
        await f.writeAsString(await rootBundle.loadString('assets/cena.json'));
      }
      if (mounted) setState(() => caminho.text = f.path);
    } catch (e) {
      _msg('Pasta do app indisponível: $e', erro: true);
    }
  }

  void _msg(String t, {bool erro = false}) {
    status = t;
    statusErro = erro;
    if (mounted) setState(() {});
  }

  void _atualizar() {
    try {
      quadro = previa ? ed.itensPrevia() : ed.itensDocumento();
      final s = sel;
      prop = (s != null && !previa) ? ed.propriedades(s) : null;
      if (s != null && prop == null && !previa) sel = null;
    } on ErroEditor catch (e) {
      sel = null;
      prop = null;
      _msg(e.mensagem, erro: true);
    }
    if (mounted) setState(() {});
  }

  void _tentar(void Function() f, {String? ok}) {
    try {
      f();
      if (ok != null) _msg(ok);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    _atualizar();
  }

  void _tick(Duration t) {
    final dt = (t - _ultimo).inMicroseconds / 1e6;
    _ultimo = t;
    if (!tocando || !previa) return;
    try {
      ed.previaAvancar(dt);
      quadro = ed.itensPrevia();
      if (mounted) setState(() {});
    } on ErroEditor catch (e) {
      _parar();
      _msg(e.mensagem, erro: true);
    }
  }

  void _iniciarPrevia() {
    try {
      ed.previaIniciar();
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return;
    }
    previa = true;
    tocando = true;
    sel = null;
    _ultimo = Duration.zero;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
    _atualizar();
    _msg('Prévia rodando (o runtime real).');
  }

  void _parar() {
    if (_ticker.isActive) _ticker.stop();
    try {
      ed.previaParar();
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    previa = false;
    tocando = false;
    _atualizar();
  }

  Offset? _logico(Offset local, Size caixa) {
    final s = _escala(caixa);
    final ox = (caixa.width - telaW * s) / 2, oy = (caixa.height - telaH * s) / 2;
    return Offset((local.dx - ox) / s, (local.dy - oy) / s);
  }

  double _escala(Size c) => (c.width / telaW < c.height / telaH) ? c.width / telaW : c.height / telaH;

  void _selecionar(Offset p) {
    try {
      final id = ed.escolher(p.dx, p.dy);
      sel = id;
      prop = id == null ? null : ed.propriedades(id);
      _arrastando = id != null;
      if (prop != null) _agarre = Offset(p.dx - prop!.x, p.dy - prop!.y);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    _atualizar();
  }

  void _arrastar(Offset p) {
    final s = sel;
    if (s == null || !_arrastando) return;
    _tentar(() => ed.mover(s, p.dx - _agarre.dx, p.dy - _agarre.dy));
  }

  Widget _canvas() => LayoutBuilder(builder: (context, c) {
        final caixa = Size(c.maxWidth, c.maxHeight);
        return GestureDetector(
          behavior: HitTestBehavior.opaque,
          onPanStart: previa ? null : (d) => _selecionar(_logico(d.localPosition, caixa)!),
          onPanUpdate: previa ? null : (d) => _arrastar(_logico(d.localPosition, caixa)!),
          onPanEnd: (_) => _arrastando = false,
          onTapDown: previa ? null : (d) => _selecionar(_logico(d.localPosition, caixa)!),
          child: CustomPaint(
            size: caixa,
            painter: _Pintor(quadro, sel, telaW, telaH, previa),
          ),
        );
      });

  Widget _slider(String nome, double v, double min, double max, void Function(double) f) => Row(children: [
        SizedBox(width: 24, child: Text(nome)),
        Expanded(
          child: Slider(value: v.clamp(min, max).toDouble(), min: min, max: max, onChanged: previa ? null : f),
        ),
        SizedBox(width: 44, child: Text(v.round().toString(), textAlign: TextAlign.end)),
      ]);

  Widget _propriedades() {
    final p = prop, s = sel;
    if (p == null || s == null) {
      return const Padding(padding: EdgeInsets.all(8), child: Text('Toque num retângulo para selecionar.'));
    }
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Text('Retângulo $s  (${p.x.round()}, ${p.y.round()})', style: Theme.of(context).textTheme.titleSmall),
      _slider('R', p.r.toDouble(), 0, 255, (v) => _tentar(() => ed.cor(s, v.round(), p.g, p.b))),
      _slider('G', p.g.toDouble(), 0, 255, (v) => _tentar(() => ed.cor(s, p.r, v.round(), p.b))),
      _slider('B', p.b.toDouble(), 0, 255, (v) => _tentar(() => ed.cor(s, p.r, p.g, v.round()))),
      _slider('W', p.w, 1, 400, (v) => _tentar(() => ed.tamanho(s, v.round(), p.h.round()))),
      _slider('H', p.h, 1, 400, (v) => _tentar(() => ed.tamanho(s, p.w.round(), v.round()))),
      _slider('Vx', p.vx, -300, 300, (v) => _tentar(() => ed.velocidade(s, v.roundToDouble(), p.vy))),
      _slider('Vy', p.vy, -300, 300, (v) => _tentar(() => ed.velocidade(s, p.vx, v.roundToDouble()))),
    ]);
  }

  Widget _painel() => SingleChildScrollView(
        padding: const EdgeInsets.all(8),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          TextField(
            controller: caminho,
            decoration: const InputDecoration(labelText: 'Arquivo cena.json', isDense: true),
          ),
          const SizedBox(height: 8),
          Wrap(spacing: 8, runSpacing: 4, children: [
            FilledButton.tonal(
              onPressed: previa
                  ? null
                  : () {
                      ed.liberar();
                      ed = EditorNativo.abrirBiblioteca();
                      sel = null;
                      _atualizar();
                      _msg('Cena nova (vazia).');
                    },
              child: const Text('Novo'),
            ),
            FilledButton.tonal(
              onPressed: previa
                  ? null
                  : () {
                      sel = null;
                      _tentar(() => ed.abrir(caminho.text), ok: 'Aberto.');
                    },
              child: const Text('Abrir'),
            ),
            FilledButton.tonal(
              onPressed: previa ? null : () => _tentar(() => ed.salvar(caminho.text), ok: 'Salvo (contrato válido).'),
              child: const Text('Salvar'),
            ),
            FilledButton.tonal(
              onPressed: previa ? null : () => _tentar(ed.validar, ok: 'Contrato válido.'),
              child: const Text('Validar'),
            ),
            FilledButton(
              onPressed: previa ? null : () => _tentar(() => sel = ed.criar(telaW / 2 - 10, telaH / 2 - 10)),
              child: const Text('+ Retângulo'),
            ),
            FilledButton.tonal(
              onPressed: (previa || sel == null)
                  ? null
                  : () {
                      final s = sel!;
                      sel = null;
                      _tentar(() => ed.apagar(s));
                    },
              child: const Text('Apagar'),
            ),
          ]),
          const Divider(),
          Wrap(spacing: 8, runSpacing: 4, children: [
            if (!previa)
              FilledButton.icon(
                onPressed: _iniciarPrevia,
                icon: const Icon(Icons.play_arrow),
                label: const Text('Prévia'),
              )
            else ...[
              FilledButton.icon(
                onPressed: () => setState(() => tocando = !tocando),
                icon: Icon(tocando ? Icons.pause : Icons.play_arrow),
                label: Text(tocando ? 'Pausar' : 'Retomar'),
              ),
              FilledButton.tonalIcon(
                onPressed: _parar,
                icon: const Icon(Icons.stop),
                label: const Text('Parar'),
              ),
            ],
          ]),
          const Divider(),
          _propriedades(),
          const Divider(),
          Text(
            status,
            style: TextStyle(color: statusErro ? Theme.of(context).colorScheme.error : null),
          ),
          if (ed.alterado) const Text('● alterações não salvas'),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return Scaffold(
      body: SafeArea(
        child: LayoutBuilder(builder: (context, c) {
          if (c.maxWidth > c.maxHeight * 1.2) {
            return Row(children: [
              Expanded(child: _canvas()),
              SizedBox(width: 340, child: _painel()),
            ]);
          }
          return Column(children: [
            Expanded(flex: 3, child: _canvas()),
            Expanded(flex: 4, child: _painel()),
          ]);
        }),
      ),
    );
  }
}

class _Pintor extends CustomPainter {
  _Pintor(this.q, this.sel, this.tw, this.th, this.previa);
  final Quadro? q;
  final int? sel;
  final double tw, th;
  final bool previa;

  @override
  void paint(Canvas canvas, Size size) {
    final s = (size.width / tw < size.height / th) ? size.width / tw : size.height / th;
    final ox = (size.width - tw * s) / 2, oy = (size.height - th * s) / 2;
    canvas.drawRect(Offset.zero & size, Paint()..color = const Color(0xFF101418));
    canvas.save();
    canvas.translate(ox, oy);
    canvas.scale(s);
    canvas.drawRect(
      Rect.fromLTWH(0, 0, tw, th),
      Paint()..color = previa ? const Color(0xFF1B2733) : const Color(0xFF222B35),
    );
    final q = this.q;
    if (q != null) {
      final p = Paint();
      final borda = Paint()
        ..style = PaintingStyle.stroke
        ..strokeWidth = 2 / s
        ..color = Colors.white;
      for (var i = 0; i < q.n; i++) {
        final r = Rect.fromLTWH(q.x(i), q.y(i), q.w(i), q.h(i));
        p.color = Color.fromARGB(255, q.r(i), q.g(i), q.b(i));
        canvas.drawRect(r, p);
        if (!previa && q.id(i) == sel) canvas.drawRect(r.inflate(2 / s), borda);
      }
    }
    canvas.restore();
  }

  @override
  bool shouldRepaint(covariant _Pintor o) => true;
}
