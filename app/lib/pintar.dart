// Pintar o mapa de tiles com o mouse: as contas (pincel, balde, linha) e a barra com a paleta.
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/material.dart';

import 'interface.dart';
import 'mapa.dart';
import 'tema.dart';

/// Mapa novo: 50x30 tiles de 32 (1600x960), vazio, com cinco tiles lisos para começar sem imagem nenhuma.
Map<String, dynamic> mapaNovo({int colunas = 50, int linhas = 30}) => {
      'tamanho': 32,
      'colunas': colunas,
      'linhas': linhas,
      'dados': List<int>.filled(colunas * linhas, 0),
      'paleta': [
        {'cor': [86, 150, 72]},
        {'cor': [150, 111, 74]},
        {'cor': [222, 201, 137]},
        {'solido': true, 'cor': [61, 120, 196]},
        {'solido': true, 'cor': [112, 116, 128]},
      ],
    };

/// Células da linha reta entre duas (arrastar rápido não deixa buracos).
List<(int, int)> linhaDeCelulas((int, int) a, (int, int) b) {
  final n = math.max((b.$1 - a.$1).abs(), (b.$2 - a.$2).abs());
  return [
    for (var i = 0; i <= n; i++)
      n == 0 ? a : ((a.$1 + (b.$1 - a.$1) * i / n).round(), (a.$2 + (b.$2 - a.$2) * i / n).round())
  ];
}

/// Pinta [valor] na célula (fora do mapa não faz nada). Devolve se mudou.
bool pintarCelula(Map<String, dynamic> tiles, (int, int) c, int valor) {
  final colunas = (tiles['colunas'] as num).toInt(), linhas = (tiles['linhas'] as num).toInt();
  final dados = tiles['dados'] as List;
  if (c.$1 < 0 || c.$2 < 0 || c.$1 >= colunas || c.$2 >= linhas) return false;
  final i = c.$2 * colunas + c.$1;
  if (i >= dados.length || dados[i] == valor) return false;
  dados[i] = valor;
  return true;
}

/// Balde: troca a mancha ligada (cima, baixo, lados) de mesmo valor.
bool balde(Map<String, dynamic> tiles, (int, int) c, int valor) {
  final colunas = (tiles['colunas'] as num).toInt(), linhas = (tiles['linhas'] as num).toInt();
  final dados = tiles['dados'] as List;
  if (c.$1 < 0 || c.$2 < 0 || c.$1 >= colunas || c.$2 >= linhas) return false;
  final inicio = c.$2 * colunas + c.$1;
  if (inicio >= dados.length) return false;
  final antigo = dados[inicio];
  if (antigo == valor) return false;
  final fila = <int>[inicio];
  dados[inicio] = valor;
  void ver(int i) {
    if (i >= 0 && i < dados.length && dados[i] == antigo) {
      dados[i] = valor;
      fila.add(i);
    }
  }

  while (fila.isNotEmpty) {
    final i = fila.removeLast();
    final x = i % colunas, y = i ~/ colunas;
    if (x > 0) ver(i - 1);
    if (x < colunas - 1) ver(i + 1);
    if (y > 0) ver(i - colunas);
    if (y < linhas - 1) ver(i + colunas);
  }
  return true;
}

/// Desenho de um tile da paleta (amostra na barra).
class _Amostra extends CustomPainter {
  _Amostra(this.mapa, this.indice, this.imagem);
  final MapaTiles mapa;
  final int indice;
  final ui.Image? imagem;
  @override
  void paint(Canvas canvas, Size size) {
    final a = mapa.paleta[indice];
    final r = Offset.zero & size;
    final q = a.quadros == null ? null : (a.auto ? a.quadros![15] : a.quadros!.first);
    if (q != null && imagem != null) {
      canvas.drawImageRect(
          imagem!,
          Rect.fromLTWH(q.$1 * mapa.tileW.toDouble(), q.$2 * mapa.tileH.toDouble(), mapa.tileW.toDouble(), mapa.tileH.toDouble()),
          r,
          Paint()..filterQuality = FilterQuality.none);
    } else {
      canvas.drawRect(r, Paint()..color = a.cor ?? const Color(0x33FFFFFF));
    }
  }

  @override
  bool shouldRepaint(covariant _Amostra o) => true;
}

/// Barra de pintura: borracha, balde, os tiles da paleta, sólido, novo tile e concluir.
class BarraPintura extends StatelessWidget {
  const BarraPintura({
    super.key,
    required this.mapa,
    required this.imagem,
    required this.pincel,
    required this.comBalde,
    required this.solidos,
    required this.aoEscolher,
    required this.aoBalde,
    required this.aoSolido,
    required this.aoNovoTile,
    required this.aoConcluir,
  });
  final MapaTiles mapa;
  final ui.Image? imagem;

  /// 0 = borracha; k = item k da paleta.
  final int pincel;
  final bool comBalde;
  final List<bool> solidos;
  final void Function(int) aoEscolher;
  final VoidCallback aoBalde, aoSolido, aoNovoTile, aoConcluir;

  Widget _quadrado(Widget filho, {required Key key, required bool ativo, required String dica, required VoidCallback aoTocar}) =>
      Tooltip(
        message: dica,
        child: GestureDetector(
          key: key,
          onTap: aoTocar,
          child: Container(
            width: 38,
            height: 38,
            margin: const EdgeInsets.only(right: 6),
            padding: const EdgeInsets.all(3),
            decoration: BoxDecoration(
              color: Cores.campo,
              borderRadius: BorderRadius.circular(8),
              border: Border.all(color: ativo ? Cores.acento : Cores.linha, width: ativo ? 2 : 1),
            ),
            child: filho,
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final solido = pincel > 0 && pincel <= solidos.length && solidos[pincel - 1];
    return Container(
      color: Cores.painel,
      padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
      child: Row(children: [
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              _quadrado(Icon(Icons.cleaning_services_outlined, size: 19, color: Cores.texto),
                  key: const ValueKey('borracha'), ativo: pincel == 0, dica: 'Borracha', aoTocar: () => aoEscolher(0)),
              _quadrado(Icon(Icons.format_color_fill, size: 19, color: Cores.texto),
                  key: const ValueKey('balde'), ativo: comBalde, dica: 'Balde: preenche a área', aoTocar: aoBalde),
              const SizedBox(width: 6),
              for (var i = 0; i < mapa.paleta.length; i++)
                _quadrado(
                  Stack(fit: StackFit.expand, children: [
                    CustomPaint(painter: _Amostra(mapa, i, imagem)),
                    if (i < solidos.length && solidos[i])
                      const Align(alignment: Alignment.bottomRight, child: Icon(Icons.block, size: 12, color: Colors.white)),
                  ]),
                  key: ValueKey('tile-${i + 1}'),
                  ativo: pincel == i + 1,
                  dica: 'Tile ${i + 1}${i < solidos.length && solidos[i] ? ' (sólido)' : ''}',
                  aoTocar: () => aoEscolher(i + 1),
                ),
              _quadrado(Icon(Icons.add, size: 19, color: Cores.acento),
                  key: const ValueKey('novo-tile'), ativo: false, dica: 'Novo tile (cor ou imagem)', aoTocar: aoNovoTile),
            ]),
          ),
        ),
        if (pincel > 0) Botao('Sólido: ${solido ? 'sim' : 'não'}', ativo: solido, onPressed: aoSolido),
        const SizedBox(width: 6),
        BotaoIcone(Icons.check, key: const ValueKey('concluir-pintura'), dica: 'Concluir (Esc)', nome: 'Concluir', onPressed: aoConcluir),
      ]),
    );
  }
}

/// Escolha de um quadro dentro da imagem de tiles. Devolve `((coluna, linha), lado)`.
class DialogoQuadro extends StatefulWidget {
  const DialogoQuadro({super.key, required this.imagem, required this.lado, required this.ladoFixo});
  final ui.Image imagem;
  final int lado;

  /// O mapa já tem tileset: o tamanho do tile na imagem não muda.
  final bool ladoFixo;
  @override
  State<DialogoQuadro> createState() => _DialogoQuadroState();
}

class _DialogoQuadroState extends State<DialogoQuadro> {
  late int lado = widget.lado;

  @override
  Widget build(BuildContext context) {
    final img = widget.imagem;
    final z = math.max(1.0, math.min(520 / img.width, 360 / img.height));
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
      child: Padding(
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, children: [
          const Text('Clique no tile que quer usar', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
          const SizedBox(height: 10),
          if (!widget.ladoFixo)
            SizedBox(
              width: 200,
              child: CampoNum(rotulo: 'lado', valor: lado.toDouble(), inteiro: true, min: 4, max: 256, onValor: (v) => setState(() => lado = v.round())),
            ),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 540, maxHeight: 380),
            child: SingleChildScrollView(
              child: SingleChildScrollView(
                scrollDirection: Axis.horizontal,
                child: GestureDetector(
                  key: const ValueKey('grade-tiles'),
                  onTapUp: (d) {
                    final c = (d.localPosition.dx / z) ~/ lado, l = (d.localPosition.dy / z) ~/ lado;
                    Navigator.of(context).pop(((c, l), lado));
                  },
                  child: CustomPaint(size: Size(img.width * z, img.height * z), painter: _Grade(img, lado * z, z)),
                ),
              ),
            ),
          ),
        ]),
      ),
    );
  }
}

class _Grade extends CustomPainter {
  _Grade(this.img, this.passo, this.z);
  final ui.Image img;
  final double passo, z;
  @override
  void paint(Canvas canvas, Size size) {
    canvas.drawImageRect(img, Rect.fromLTWH(0, 0, img.width.toDouble(), img.height.toDouble()), Offset.zero & size,
        Paint()..filterQuality = FilterQuality.none);
    final p = Paint()..color = const Color(0x88FFFFFF);
    for (var x = 0.0; x <= size.width; x += passo) {
      canvas.drawRect(Rect.fromLTWH(x, 0, 1, size.height), p);
    }
    for (var y = 0.0; y <= size.height; y += passo) {
      canvas.drawRect(Rect.fromLTWH(0, y, size.width, 1), p);
    }
  }

  @override
  bool shouldRepaint(covariant _Grade o) => o.passo != passo;
}
