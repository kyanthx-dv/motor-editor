// Painel das camadas: a ordem de desenho da cena, com os objetos dentro, e embaixo as opções da escolhida.
import 'dart:async';

import 'package:flutter/gestures.dart' show kPrimaryButton;
import 'package:flutter/material.dart';

import 'camadas.dart';
import 'cor.dart';
import 'interface.dart';
import 'paineis.dart';
import 'tema.dart';

class PainelCamadas extends StatefulWidget {
  const PainelCamadas({
    super.key,
    required this.camadas,
    required this.objetos,
    required this.selecionados,
    required this.travadas,
    required this.raiz,
    required this.nomeDe,
    required this.figuraDe,
    required this.aoMudar,
    required this.aoMover,
    required this.aoEscolherObjeto,
    required this.aoTravar,
    required this.aoRenomear,
    required this.aoApagar,
    required this.aoEscolherImagem,
    this.habilitado = true,
  });

  final List<Camada> camadas;

  /// Objetos (só os de cima, sem os filhos) de cada camada, na ordem do jogo.
  final Map<String, List<int>> objetos;
  final Set<int> selecionados;
  final Set<String> travadas;

  /// Pasta do projeto (as imagens ficam em `assets/`).
  final String raiz;
  final String Function(int id) nomeDe;
  final Widget Function(int id) figuraDe;
  final void Function(List<Camada>) aoMudar;
  final void Function(int objeto, String camada) aoMover;
  final void Function(int id) aoEscolherObjeto;
  final void Function(String camada) aoTravar;
  final void Function(String de, String para) aoRenomear;
  final void Function(String camada) aoApagar;

  /// Pede uma imagem e a põe na camada.
  final void Function(String camada) aoEscolherImagem;
  final bool habilitado;
  @override
  State<PainelCamadas> createState() => _PainelCamadasState();
}

class _PainelCamadasState extends State<PainelCamadas> {
  // Continuam ao trocar de painel.
  static final Set<String> _abertas = {};
  static String? _sel;
  final ScrollController _rolagem = ScrollController();
  final GlobalKey _lista = GlobalKey();
  Timer? _rola;
  double _passo = 0;

  @override
  void dispose() {
    _rola?.cancel();
    _rolagem.dispose();
    super.dispose();
  }

  /// Arrastando perto da borda, a lista rola sozinha enquanto o mouse ficar ali.
  void _aoArrastar(DragUpdateDetails d) {
    final r = _lista.currentContext?.findRenderObject();
    if (r is! RenderBox) return;
    final y = r.globalToLocal(d.globalPosition).dy;
    _passo = y < 36 ? -9 : (y > r.size.height - 36 ? 9 : 0);
    if (_passo == 0) return _parar();
    _rola ??= Timer.periodic(const Duration(milliseconds: 16), (_) {
      if (_rolagem.hasClients) _rolagem.jumpTo((_rolagem.offset + _passo).clamp(0.0, _rolagem.position.maxScrollExtent));
    });
  }

  void _parar() {
    _rola?.cancel();
    _rola = null;
  }

  static const _distancias = [
    ('Parado', 0.0, 'Não sai do lugar: céu, lua'),
    ('Longe', 0.3, 'Montanhas, cidade ao fundo'),
    ('Médio', 0.6, 'Árvores de trás'),
    ('Mundo', 1.0, 'Anda junto com o mundo'),
    ('Perto', 1.4, 'Passa mais depressa: folhas, grades na frente'),
  ];

  void _mudar(String id, void Function(Camada c) f) {
    final l = lerCamadas(widget.camadas);
    f(l.firstWhere((c) => c['id'] == id));
    widget.aoMudar(l);
  }

  void _nova() {
    final l = lerCamadas(widget.camadas);
    final id = nomeLivre('camada', [for (final c in l) c['id'] as String]);
    // Nasce logo acima da escolhida, ou logo atrás do mundo.
    final alvo = _sel;
    l.add({'id': id});
    setState(() => _sel = id);
    widget.aoMudar(alvo != null && ordemVisual(l).contains(alvo) ? reordenar(l, id, alvo) : l);
  }

  Widget _mini(String id, Camada? c) {
    final img = c == null ? null : imagemDaCamada(c), cor = c == null ? null : corDaCamada(c);
    if (img != null) return Miniatura('${widget.raiz}/assets/$img', lado: 22);
    return Container(
      width: 22,
      height: 22,
      decoration: BoxDecoration(
        color: cor == null ? Cores.campo : Color.fromARGB(255, cor[0], cor[1], cor[2]),
        borderRadius: BorderRadius.circular(5),
        border: Border.all(color: Cores.linha),
      ),
      child: cor != null ? null : Icon(id == mundo ? Icons.public : Icons.layers_outlined, size: 13, color: Cores.fraco),
    );
  }

  Widget _icone(String chave, IconData i, String dica, Color cor, VoidCallback f) => Tooltip(
        message: dica,
        waitDuration: const Duration(milliseconds: 400),
        child: GestureDetector(
          key: ValueKey(chave),
          behavior: HitTestBehavior.opaque,
          onTap: widget.habilitado ? f : null,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 8), child: Icon(i, size: 15, color: cor)),
        ),
      );

  /// Recebe uma camada (entra acima desta) ou um objeto (entra nesta).
  Widget _alvo(String id, Widget filho) => DragTarget<Object>(
        onWillAcceptWithDetails: (d) => widget.habilitado && d.data != id && (d.data is int || d.data is String),
        onAcceptWithDetails: (d) => switch (d.data) {
          final int o => widget.aoMover(o, id),
          final String c => widget.aoMudar(reordenar(lerCamadas(widget.camadas), c, id)),
          _ => null,
        },
        builder: (_, cand, __) => Container(
          foregroundDecoration: cand.isEmpty
              ? null
              : BoxDecoration(
                  color: cand.first is int ? Cores.acento.withValues(alpha: 0.14) : null,
                  border: cand.first is int ? Border.all(color: Cores.acento) : Border(top: BorderSide(color: Cores.acento, width: 2)),
                ),
          child: filho,
        ),
      );

  Widget _solta(Widget f) => Material(
        color: Colors.transparent,
        child: Container(
          padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
          decoration: BoxDecoration(color: Cores.painel, borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.acento)),
          child: f,
        ),
      );

  Widget _linhaCamada(String id) {
    final c = widget.camadas.where((c) => c['id'] == id).firstOrNull;
    final dentro = widget.objetos[id] ?? const <int>[];
    final aberta = _abertas.contains(id), on = _sel == id, some = c?['ativa'] == false, travada = widget.travadas.contains(id);
    final nome = id == mundo ? 'Mundo' : id;
    final linha = GestureDetector(
      key: ValueKey('camada-$id'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() => _sel = on ? null : id),
      child: Container(
        height: 34,
        color: on ? Cores.selecao : Colors.transparent,
        padding: const EdgeInsets.only(left: 2, right: 6),
        child: Row(children: [
          GestureDetector(
            key: ValueKey('camada-abrir-$id'),
            behavior: HitTestBehavior.opaque,
            onTap: dentro.isEmpty ? null : () => setState(() => aberta ? _abertas.remove(id) : _abertas.add(id)),
            child: SizedBox(
              width: 20,
              height: 34,
              child: dentro.isEmpty ? null : Icon(aberta ? Icons.expand_more : Icons.chevron_right, size: 17, color: Cores.fraco),
            ),
          ),
          Opacity(opacity: some ? 0.4 : 1, child: _mini(id, c)),
          const SizedBox(width: 8),
          Expanded(
            child: Text(nome,
                overflow: TextOverflow.ellipsis,
                style: TextStyle(
                    fontSize: 12.5,
                    fontWeight: id == mundo ? FontWeight.w700 : FontWeight.w500,
                    color: on ? Cores.acento : (some ? Cores.fraco : Cores.texto))),
          ),
          if (dentro.isNotEmpty) Text('${dentro.length}', style: mono(10, Cores.fraco)),
          const SizedBox(width: 2),
          _icone('camada-cadeado-$id', travada ? Icons.lock : Icons.lock_open, travada ? 'Trancada: o clique no mapa passa por ela' : 'Trancar os objetos dela',
              travada ? Cores.acento : Cores.fraco.withValues(alpha: 0.6), () => widget.aoTravar(id)),
          if (c != null)
            _icone('camada-olho-$id', some ? Icons.visibility_off_outlined : Icons.visibility_outlined, some ? 'Escondida aqui e no jogo' : 'Esconder aqui e no jogo',
                some ? Cores.acento : Cores.fraco, () => _mudar(id, (c) => some ? c.remove('ativa') : c['ativa'] = false))
          else
            const SizedBox(width: 23),
        ]),
      ),
    );
    if (!widget.habilitado) return linha;
    return _alvo(
      id,
      Draggable<Object>(
        data: id,
        maxSimultaneousDrags: 1,
        onDragUpdate: _aoArrastar,
        onDragEnd: (_) => _parar(),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        feedback: _solta(Text(nome, style: const TextStyle(fontSize: 12.5))),
        childWhenDragging: Opacity(opacity: 0.35, child: linha),
        child: linha,
      ),
    );
  }

  Widget _linhaObjeto(int o, String camada) {
    final on = widget.selecionados.contains(o);
    final linha = Container(
      key: ValueKey('camada-objeto-$o'),
      height: 27,
      color: on ? Cores.selecao : Colors.transparent,
      padding: const EdgeInsets.only(left: 32, right: 8),
      child: Row(children: [
        SizedBox(width: 18, height: 18, child: Center(child: widget.figuraDe(o))),
        const SizedBox(width: 7),
        Expanded(child: Text(widget.nomeDe(o), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: on ? Cores.acento : Cores.texto))),
      ]),
    );
    return Listener(
      onPointerDown: (e) {
        if (e.buttons & kPrimaryButton != 0) widget.aoEscolherObjeto(o);
      },
      child: !widget.habilitado
          ? linha
          : _alvo(
              camada,
              Draggable<Object>(
                data: o,
                maxSimultaneousDrags: 1,
                onDragUpdate: _aoArrastar,
                onDragEnd: (_) => _parar(),
                dragAnchorStrategy: pointerDragAnchorStrategy,
                feedback: _solta(Text(widget.nomeDe(o), style: const TextStyle(fontSize: 12.5))),
                child: linha,
              ),
            ),
    );
  }

  Widget _rotulado(String t, Widget f) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [SizedBox(width: 62, child: Text(t, style: TextStyle(fontSize: 11.5, color: Cores.fraco))), Expanded(child: f)]),
      );

  Widget _nota(String t) => Padding(padding: const EdgeInsets.only(bottom: 6), child: Text(t, style: TextStyle(fontSize: 11, color: Cores.fraco, height: 1.35)));

  List<Widget> _opcoes(Camada c) {
    final id = c['id'] as String, anda = paralaxeDa(c), img = imagemDaCamada(c), cor = corDaCamada(c), formas = formasDaCamada(c);
    final on = widget.habilitado;
    CampoNum num_(String k, String rotulo, double v, double min, double max, void Function(double) f) => CampoNum(
        key: ValueKey('camada-$k-$id'), rotulo: rotulo, valor: v, inteiro: true, min: min, max: max, habilitado: on, largura: 62, onValor: f);
    return [
      CampoTexto(key: ValueKey('camada-nome-$id'), rotulo: 'Nome', largura: 62, valor: id, habilitado: on, onValor: (t) {
        final n = t.trim();
        if (n.isEmpty || n == id) return;
        if (n == mundo || n == 'Mundo' || widget.camadas.any((x) => x['id'] == n)) return setState(() {});
        setState(() => _sel = n);
        if (_abertas.remove(id)) _abertas.add(n);
        widget.aoRenomear(id, n);
      }),
      const SizedBox(height: 4),
      Text('Distância', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      const SizedBox(height: 5),
      if (anda == null)
        _nota('A paralaxe vem de uma variável (${c['fator']}): muda pelo código.')
      else ...[
        Wrap(spacing: 5, runSpacing: 5, children: [
          for (final d in _distancias)
            Botao(d.$1,
                key: ValueKey('camada-distancia-${d.$2}'),
                dica: d.$3,
                ativo: anda.$1 == d.$2 && anda.$2 == d.$2,
                onPressed: on ? () => _mudar(id, (c) => porParalaxe(c, d.$2, d.$2)) : null),
        ]),
        const SizedBox(height: 7),
        num_('px', 'De lado %', anda.$1 * 100, -1000, 1000, (v) => _mudar(id, (c) => porParalaxe(c, v / 100, anda.$2))),
        num_('py', 'Altura %', anda.$2 * 100, -1000, 1000, (v) => _mudar(id, (c) => porParalaxe(c, anda.$1, v / 100))),
        if (anda != (1.0, 1.0) && (widget.objetos[id]?.isNotEmpty ?? false))
          _nota('A paralaxe só muda o desenho. A colisão dos objetos fica no lugar verdadeiro: use-a em enfeites.'),
      ],
      num_('opaco', 'Opaco %', (c['opacidade'] is num ? (c['opacidade'] as num).toDouble() : 1) * 100, 0, 100,
          (v) => _mudar(id, (c) => v >= 100 ? c.remove('opacidade') : c['opacidade'] = v / 100)),
      Tooltip(
        message: 'Anda sozinha, em pixels por segundo. Bom para nuvens',
        child: num_('vento', 'Vento', c['vento'] is num ? (c['vento'] as num).toDouble() : 0, -2000, 2000, (v) => _mudar(id, (c) => v == 0 ? c.remove('vento') : c['vento'] = v)),
      ),
      const SizedBox(height: 4),
      _rotulado(
        'Imagem',
        Row(children: [
          if (img != null) ...[Miniatura('${widget.raiz}/assets/$img', lado: 26), const SizedBox(width: 6)],
          Flexible(child: Botao(img == null ? 'Escolher…' : 'Trocar…', key: const ValueKey('camada-imagem'), onPressed: on ? () => widget.aoEscolherImagem(id) : null)),
          if (img != null) BotaoIcone(Icons.close, key: const ValueKey('camada-sem-imagem'), dica: 'Tirar a imagem', onPressed: on ? () => _mudar(id, (c) => porImagemNaCamada(c, null)) : null),
        ]),
      ),
      if (img != null)
        _rotulado(
          'Repetir',
          Align(
            alignment: Alignment.centerLeft,
            child: Botao(c['repetir'] == null ? 'Não' : 'Para os lados', key: const ValueKey('camada-repetir'), ativo: c['repetir'] != null, onPressed: on
                ? () => _mudar(id, (c) {
                      final i = (c['itens'] as List).firstWhere((i) => i is Map && i['forma'] == 'imagem') as Map;
                      c['repetir'] == null ? c['repetir'] = i['w'] : c.remove('repetir');
                    })
                : null),
          ),
        ),
      CampoCor(
          key: ValueKey('camada-cor-$id'),
          rotulo: 'Cor de fundo',
          valor: cor,
          vazio: 'nenhuma',
          onValor: (v) => on ? _mudar(id, (c) => porCorNaCamada(c, v)) : null,
          aoTirar: cor == null || !on ? null : () => _mudar(id, (c) => porCorNaCamada(c, null))),
      if (formas > 0) _nota(formas == 1 ? 'Tem 1 forma desenhada pelo código.' : 'Tem $formas formas desenhadas pelo código.'),
      const SizedBox(height: 4),
      Align(
        alignment: Alignment.centerLeft,
        child: Botao('Apagar camada', key: const ValueKey('camada-apagar'), dica: 'Os objetos dela voltam para o Mundo', onPressed: on
            ? () {
                setState(() => _sel = null);
                widget.aoApagar(id);
              }
            : null),
      ),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final ordem = ordemVisual(widget.camadas);
    final escolhida = widget.camadas.where((c) => c['id'] == _sel).firstOrNull;
    // Plano: com centenas de objetos só as linhas à vista são montadas.
    final linhas = <Widget Function()>[
      for (final id in ordem) ...[
        () => _linhaCamada(id),
        if (_abertas.contains(id))
          for (final o in widget.objetos[id] ?? const <int>[]) () => _linhaObjeto(o, id),
      ],
    ];
    return Material(
      color: Cores.painel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TituloPainel('Camadas',
            direita: BotaoIcone(Icons.add, key: const ValueKey('camada-nova'), dica: 'Nova camada', onPressed: widget.habilitado && widget.camadas.length < 32 ? _nova : null)),
        Padding(
          padding: const EdgeInsets.fromLTRB(10, 7, 10, 5),
          child: Text('Em cima fica na frente. Arraste para mudar a ordem ou para pôr um objeto noutra camada.',
              style: TextStyle(fontSize: 11, color: Cores.fraco, height: 1.35)),
        ),
        Expanded(
          flex: 5,
          child: DragTarget<Object>(
            // Largar no espaço vazio leva a camada para o fundo de tudo.
            onWillAcceptWithDetails: (d) => widget.habilitado && d.data is String,
            onAcceptWithDetails: (d) => widget.aoMudar(reordenar(lerCamadas(widget.camadas), d.data as String, null)),
            builder: (_, __, ___) => ListView.builder(key: _lista, controller: _rolagem, itemCount: linhas.length, itemBuilder: (_, k) => linhas[k]()),
          ),
        ),
        if (escolhida != null)
          Expanded(
            flex: 6,
            child: Container(
              decoration: BoxDecoration(border: Border(top: BorderSide(color: Cores.linha))),
              child: SingleChildScrollView(
                key: ValueKey('camada-opcoes-${escolhida['id']}'),
                padding: const EdgeInsets.fromLTRB(10, 10, 10, 14),
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _opcoes(escolhida)),
              ),
            ),
          ),
      ]),
    );
  }
}
