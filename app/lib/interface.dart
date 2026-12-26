// Peças da interface do editor: botão com ícone, janela de escolha com busca, divisória arrastável e a arrumação
// dos painéis (larguras e lugar da barra de ferramentas), guardada por usuário.
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'nivel.dart';
import 'tema.dart';

/// Onde a barra de ferramentas pode ficar.
const lugaresDaBarra = <(String, String)>[
  ('cabecalho', 'No cabeçalho'),
  ('cena', 'Acima da cena'),
  ('esquerda', 'À esquerda da cena'),
  ('baixo', 'Embaixo da cena'),
];

/// Tamanho da interface escolhido pelo dev; 0 = automático (maior em telas largas).
final ValueNotifier<double> escalaEscolhida = ValueNotifier<double>(0);

const escalas = <(double, String)>[(0, 'Automático'), (1, '100%'), (1.25, '125%'), (1.5, '150%')];

/// Abertura e fundo animados.
final animacoes = ValueNotifier<bool>(true);

/// Amplia o editor inteiro, inclusive menus e janelas.
class Escala extends StatelessWidget {
  const Escala({super.key, required this.child});
  final Widget child;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<double>(
        valueListenable: escalaEscolhida,
        builder: (context, escolhida, _) => LayoutBuilder(builder: (context, c) {
          final e = escolhida > 0 ? escolhida : (c.maxWidth >= 1800 ? 1.25 : 1.0);
          final tamanho = Size(c.maxWidth / e, c.maxHeight / e);
          // a árvore tem a mesma forma em qualquer escala, para não perder o estado ao trocar
          return FittedBox(
            fit: BoxFit.fill,
            child: SizedBox.fromSize(
              size: tamanho,
              child: MediaQuery(data: MediaQuery.of(context).copyWith(size: tamanho), child: child),
            ),
          );
        }),
      );
}

/// Larguras dos painéis e lugar da barra. Só apresentação: nada disso vai para o projeto.
class Arrumacao {
  double esquerda = 230;
  double direita = 300;
  String barra = 'cabecalho';
  bool nomes = true;
  double escala = 0;
  bool animar = true;

  /// Modo completo; `null` = nunca escolheu.
  bool? completo;

  static const esquerdaMin = 180.0, esquerdaMax = 420.0, direitaMin = 240.0, direitaMax = 480.0;

  static Arrumacao ler(String? arquivo) {
    final a = Arrumacao();
    if (arquivo == null) return a;
    try {
      final v = jsonDecode(File(arquivo).readAsStringSync());
      if (v is! Map) return a;
      final e = v['esquerda'], d = v['direita'], b = v['barra'], n = v['nomes'];
      if (e is num) a.esquerda = e.toDouble().clamp(esquerdaMin, esquerdaMax).toDouble();
      if (d is num) a.direita = d.toDouble().clamp(direitaMin, direitaMax).toDouble();
      if (b is String && lugaresDaBarra.any((l) => l.$1 == b)) a.barra = b;
      if (n is bool) a.nomes = n;
      if (v['animar'] is bool) a.animar = v['animar'] as bool;
      if (v['completo'] is bool) a.completo = v['completo'] as bool;
      final s = v['escala'];
      if (s is num && escalas.any((x) => x.$1 == s)) a.escala = s.toDouble();
    } on FileSystemException {
      // ainda não há arrumação salva
    } on FormatException {
      // arquivo estragado: fica o padrão
    }
    return a;
  }

  void gravar(String? arquivo) {
    if (arquivo == null) return;
    try {
      File(arquivo)
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(jsonEncode({'esquerda': esquerda, 'direita': direita, 'barra': barra, 'nomes': nomes, 'escala': escala, 'animar': animar, 'completo': modoCompleto.value}));
    } on FileSystemException {
      // não conseguir guardar a arrumação não atrapalha o editor
    }
  }
}

/// Botão com ícone e, se houver, nome ao lado. A dica aparece ao parar o mouse.
class BotaoIcone extends StatefulWidget {
  const BotaoIcone(this.icone, {super.key, required this.dica, this.nome, this.onPressed, this.ativo = false, this.cor});
  final IconData icone;
  final String dica;
  final String? nome;
  final VoidCallback? onPressed;
  final bool ativo;
  final Color? cor;
  @override
  State<BotaoIcone> createState() => _BotaoIconeState();
}

class _BotaoIconeState extends State<BotaoIcone> {
  bool _sobre = false;
  @override
  Widget build(BuildContext context) {
    final on = widget.onPressed != null;
    final cor = !on
        ? Cores.fraco.withValues(alpha: 0.45)
        : (widget.cor ?? (widget.ativo ? Cores.acento : Cores.texto));
    return Tooltip(
      message: widget.dica,
      waitDuration: const Duration(milliseconds: 500),
      child: MouseRegion(
        onEnter: (_) => setState(() => _sobre = true),
        onExit: (_) => setState(() => _sobre = false),
        cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onTap: widget.onPressed,
          child: Container(
            height: 28,
            constraints: const BoxConstraints(minWidth: 28),
            padding: EdgeInsets.symmetric(horizontal: widget.nome == null ? 5 : 8),
            decoration: BoxDecoration(
              color: widget.ativo ? Cores.selecao : (_sobre && on ? Cores.sobre : Colors.transparent),
              borderRadius: BorderRadius.circular(6),
            ),
            child: Row(mainAxisSize: MainAxisSize.min, mainAxisAlignment: MainAxisAlignment.center, children: [
              Icon(widget.icone, size: 17, color: cor),
              if (widget.nome != null) ...[
                const SizedBox(width: 6),
                Flexible(child: Text(widget.nome!, overflow: TextOverflow.ellipsis, maxLines: 1, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: cor))),
              ],
            ]),
          ),
        ),
      ),
    );
  }
}

/// As abas do painel da esquerda.
class AbasPainel extends StatelessWidget {
  const AbasPainel(this.abas, {super.key});

  /// (chave, nome, dica, ativa, ao tocar)
  final List<(String, String, String, bool, VoidCallback)> abas;
  @override
  Widget build(BuildContext context) => Container(
        height: 36,
        color: Cores.painel,
        padding: const EdgeInsets.symmetric(horizontal: 6),
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          for (final (chave, nome, dica, ativa, aoTocar) in abas)
            Flexible(
              child: Tooltip(
                message: dica,
                waitDuration: const Duration(milliseconds: 600),
                child: GestureDetector(
                  key: ValueKey(chave),
                  behavior: HitTestBehavior.opaque,
                  onTap: aoTocar,
                  child: MouseRegion(
                    cursor: SystemMouseCursors.click,
                    child: Container(
                      margin: const EdgeInsets.symmetric(horizontal: 6),
                      alignment: Alignment.center,
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(width: 2, color: ativa ? Cores.texto : Colors.transparent))),
                      child: Text(nome,
                          maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ativa ? Cores.texto : Cores.fraco)),
                    ),
                  ),
                ),
              ),
            ),
        ]),
      );
}

/// A ação principal do editor.
class BotaoJogar extends StatelessWidget {
  const BotaoJogar({super.key, required this.onPressed});
  final VoidCallback onPressed;
  @override
  Widget build(BuildContext context) => Tooltip(
        message: 'Jogar (F5): abre o jogo em outra janela',
        waitDuration: const Duration(milliseconds: 500),
        child: GestureDetector(
          onTap: onPressed,
          child: MouseRegion(
            cursor: SystemMouseCursors.click,
            child: Container(
              height: 30,
              padding: const EdgeInsets.only(left: 8, right: 14),
              decoration: BoxDecoration(color: Cores.acento, borderRadius: BorderRadius.circular(6)),
              child: Row(mainAxisSize: MainAxisSize.min, children: [
                Icon(Icons.play_arrow, size: 18, color: Cores.sobreAcento),
                const SizedBox(width: 4),
                Text('Jogar', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Cores.sobreAcento)),
              ]),
            ),
          ),
        ),
      );
}

/// No título dos inspetores: troca entre o modo simples e o completo.
class BotaoNivel extends StatelessWidget {
  const BotaoNivel({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: modoCompleto,
        builder: (_, completo, __) => BotaoIcone(Icons.tune,
            key: const ValueKey('nivel'),
            dica: completo ? 'Modo completo: tudo à vista. Clique para o simples' : 'Modo simples: só o essencial. Clique para mostrar tudo',
            nome: completo ? 'Completo' : 'Simples',
            onPressed: () => mudarNivel(!completo)),
      );
}

/// Divisória entre painéis: arrastar muda a largura.
class Divisor extends StatelessWidget {
  const Divisor({super.key, required this.aoArrastar, required this.aoSoltar});
  final void Function(double dx) aoArrastar;
  final VoidCallback aoSoltar;
  @override
  Widget build(BuildContext context) => MouseRegion(
        cursor: SystemMouseCursors.resizeLeftRight,
        child: GestureDetector(
          behavior: HitTestBehavior.opaque,
          onHorizontalDragUpdate: (d) => aoArrastar(d.delta.dx),
          onHorizontalDragEnd: (_) => aoSoltar(),
          child: SizedBox(width: 6, child: Center(child: Container(width: 1, color: Cores.linha))),
        ),
      );
}

/// Uma opção da janela de escolha.
class Opcao {
  const Opcao(this.id, this.nome, this.detalhe, this.categoria, this.icone, {this.cor, this.motivo});
  final String id, nome, detalhe, categoria;
  final IconData icone;
  final Color? cor;

  /// Se preenchido, a opção aparece apagada com este motivo.
  final String? motivo;
}

/// Janela "Criar…": busca, categorias, ícone e explicação de cada opção. Enter escolhe a primeira disponível.
class DialogoEscolha extends StatefulWidget {
  const DialogoEscolha({super.key, required this.titulo, required this.opcoes, this.vazio = 'Nada encontrado.'});
  final String titulo, vazio;
  final List<Opcao> opcoes;
  @override
  State<DialogoEscolha> createState() => _DialogoEscolhaState();
}

class _DialogoEscolhaState extends State<DialogoEscolha> {
  String _busca = '';

  List<Opcao> get _visiveis {
    final t = _busca.trim().toLowerCase();
    if (t.isEmpty) return widget.opcoes;
    return [
      for (final o in widget.opcoes)
        if ('${o.nome} ${o.detalhe} ${o.categoria}'.toLowerCase().contains(t)) o
    ];
  }

  void _escolher(Opcao o) {
    if (o.motivo == null) Navigator.of(context).pop(o.id);
  }

  Widget _item(Opcao o) {
    final on = o.motivo == null;
    return InkWell(
      key: ValueKey('opcao-${o.id}'),
      borderRadius: BorderRadius.circular(6),
      hoverColor: Cores.sobre,
      onTap: on ? () => _escolher(o) : null,
      child: Padding(
        padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 6),
        child: Row(children: [
          Icon(o.icone, size: 22, color: on ? (o.cor ?? Cores.acento) : Cores.fraco),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(o.nome,
                  style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: on ? Cores.texto : Cores.fraco)),
              Text(o.motivo ?? o.detalhe,
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11, color: Cores.fraco)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final lista = _visiveis;
    final categorias = <String>[];
    for (final o in lista) {
      if (!categorias.contains(o.categoria)) categorias.add(o.categoria);
    }
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
      child: Container(
        width: 460,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(child: Text(widget.titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
            BotaoIcone(Icons.close, dica: 'Fechar', onPressed: () => Navigator.of(context).pop()),
          ]),
          const SizedBox(height: 10),
          TextField(
            key: const ValueKey('busca-escolha'),
            autofocus: true,
            style: const TextStyle(fontSize: 13),
            decoration: decoracaoCampo().copyWith(
              hintText: 'Buscar…',
              prefixIcon: Icon(Icons.search, size: 17, color: Cores.fraco),
              prefixIconConstraints: const BoxConstraints(minWidth: 32),
            ),
            onChanged: (t) => setState(() => _busca = t),
            onSubmitted: (_) {
              for (final o in _visiveis) {
                if (o.motivo == null) return _escolher(o);
              }
            },
          ),
          const SizedBox(height: 8),
          SizedBox(
            height: 340,
            child: lista.isEmpty
                ? Center(child: Text(widget.vazio, style: TextStyle(fontSize: 12, color: Cores.fraco)))
                : SingleChildScrollView(
                    child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                      for (final c in categorias) ...[
                        Padding(
                          padding: const EdgeInsets.fromLTRB(8, 8, 8, 2),
                          child: Text(c, style: rotulo()),
                        ),
                        for (final o in lista)
                          if (o.categoria == c) _item(o),
                      ],
                    ]),
                  ),
          ),
        ]),
      ),
    );
  }
}

/// Aba da faixa de cima (cena, interface ou script).
class Aba extends StatelessWidget {
  const Aba(this.chave, this.icone, this.texto, {super.key, required this.ativa, required this.aoTocar, this.aoFechar});
  final String chave, texto;
  final IconData icone;
  final bool ativa;
  final VoidCallback aoTocar;
  final VoidCallback? aoFechar;
  @override
  Widget build(BuildContext context) => GestureDetector(
        key: ValueKey(chave),
        behavior: HitTestBehavior.opaque,
        onTap: aoTocar,
        child: MouseRegion(
          cursor: SystemMouseCursors.click,
          child: Container(
            height: 34,
            alignment: Alignment.center,
            padding: EdgeInsets.only(left: 10, right: aoFechar == null ? 12 : 4),
            decoration: BoxDecoration(
              color: ativa ? Cores.viewport : Colors.transparent,
            ),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(icone, size: 14, color: ativa ? Cores.texto : Cores.fraco),
              const SizedBox(width: 6),
              Text(texto, style: TextStyle(fontSize: 12, color: ativa ? Cores.texto : Cores.fraco)),
              if (aoFechar != null) ...[
                const SizedBox(width: 4),
                GestureDetector(
                  key: ValueKey('fechar-$chave'),
                  behavior: HitTestBehavior.opaque,
                  onTap: aoFechar,
                  child: Padding(padding: const EdgeInsets.all(3), child: Icon(Icons.close, size: 13, color: Cores.fraco)),
                ),
              ],
            ]),
          ),
        ),
      );
}

/// A faixa das abas.
class FaixaAbas extends StatelessWidget {
  const FaixaAbas(this.abas, {super.key});
  final List<Widget> abas;
  @override
  Widget build(BuildContext context) => Container(
        height: 34,
        color: Cores.fundo,
        alignment: Alignment.centerLeft,
        child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: Row(children: abas)),
      );
}
