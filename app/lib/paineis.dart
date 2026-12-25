// Painel "Arquivos" (cenas, scripts, imagens, importações) e o visualizador de imagens.
// Só desenham: quem lê, grava e decide é a tela do editor.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show LogicalKeyboardKey;

import 'interface.dart';
import 'tema.dart';

/// Um tipo de arquivo do projeto: `assets/<pasta>/`.
enum TipoArquivo {
  imagem('Imagens', '', Icons.image_outlined, 'Botão + para importar um PNG.'),
  som('Sons', 'sons/', Icons.music_note_outlined, 'Botão + para importar .wav ou .ogg.'),
  fonte('Fontes', 'fontes/', Icons.text_fields, 'Botão + para importar .ttf ou .otf.');

  const TipoArquivo(this.titulo, this.pasta, this.icone, this.vazio);
  final String titulo, pasta, vazio;
  final IconData icone;
}

/// Os arquivos do projeto: procurar em tudo, seções que abrem e fecham, um + e um menu ⋯ iguais em todas.
class PainelArquivos extends StatefulWidget {
  const PainelArquivos({
    super.key,
    required this.cenas,
    required this.quantasCenas,
    required this.aoNovaCena,
    required this.scripts,
    required this.imagens,
    required this.outros,
    required this.modelos,
    required this.scriptAberto,
    required this.deBlocos,
    required this.daCena,
    required this.raiz,
    required this.aoAbrirScript,
    required this.aoVerImagem,
    required this.aoPorModelo,
    required this.aoNovoScript,
    required this.aoNovoArquivo,
    required this.aoNovoModelo,
    required this.aoMenu,
    required this.aoMenuModelo,
  });

  /// Linhas das cenas cujo nome tem o texto.
  final List<Widget> Function(String busca) cenas;
  final int quantasCenas;
  final VoidCallback? aoNovaCena;

  /// `imagens` e `outros` são caminhos de `assets/` (`sprites/a.png`, `sons/b.ogg`).
  final List<String> scripts, imagens, outros, modelos;
  final String? scriptAberto;
  final bool Function(String script) deBlocos;

  /// Scripts que rodam na própria cena, sem objeto.
  final Set<String> daCena;

  /// Pasta do projeto (as imagens ficam em `assets/`).
  final String raiz;
  final void Function(String) aoAbrirScript, aoVerImagem, aoPorModelo;

  /// Recebem onde o menu abre.
  final void Function(Offset global) aoNovoScript;
  final void Function(TipoArquivo) aoNovoArquivo;
  final VoidCallback aoNovoModelo;
  final void Function(String caminho, Offset global) aoMenu;
  final void Function(String nome, Offset global) aoMenuModelo;
  @override
  State<PainelArquivos> createState() => _PainelArquivosState();
}

class _PainelArquivosState extends State<PainelArquivos> {
  // Continua igual ao ir para os objetos e voltar.
  static final Set<String> _fechadas = {};
  String _busca = '';

  bool _serve(String nome) => nome.toLowerCase().contains(_busca.trim().toLowerCase());

  static Offset _embaixo(BuildContext c) {
    final r = c.findRenderObject()! as RenderBox;
    return r.localToGlobal(Offset(0, r.size.height));
  }

  Widget _mais(String chave, String dica, void Function(Offset)? acao) => Builder(
        builder: (c) => BotaoIcone(Icons.add, key: ValueKey(chave), dica: dica, onPressed: acao == null ? null : () => acao(_embaixo(c))),
      );

  Widget _linha(String chave, IconData icone, String texto,
          {required VoidCallback aoTocar, required void Function(Offset) menu, required String chaveMenu, bool marcado = false, String? selo}) =>
      GestureDetector(
        onSecondaryTapDown: (d) => menu(d.globalPosition),
        child: InkWell(
          key: ValueKey(chave),
          hoverColor: Cores.sobre,
          onTap: aoTocar,
          child: Container(
            height: 28,
            color: marcado ? Cores.selecao : null,
            padding: const EdgeInsets.only(left: 26, right: 4),
            child: Row(children: [
              Icon(icone, size: 15, color: marcado ? Cores.acento : Cores.fraco),
              const SizedBox(width: 8),
              Expanded(child: Text(texto, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
              if (selo != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 6, vertical: 1),
                  decoration: BoxDecoration(color: Cores.selecao, borderRadius: BorderRadius.circular(8)),
                  child: Text(selo, style: TextStyle(fontSize: 10.5, color: Cores.acento)),
                ),
              Builder(
                builder: (c) => BotaoIcone(Icons.more_horiz, key: ValueKey(chaveMenu), dica: 'Mais', cor: Cores.fraco, onPressed: () => menu(_embaixo(c))),
              ),
            ]),
          ),
        ),
      );

  /// Procurando, tudo o que serve aparece aberto e as seções sem nada somem.
  List<Widget> _secao(String id, String nome, int quantos, Widget mais, List<Widget> dentro, String vazio) {
    final procurando = _busca.trim().isNotEmpty;
    if (procurando && dentro.isEmpty) return const [];
    final aberta = procurando || !_fechadas.contains(id);
    return [
      InkWell(
        key: ValueKey('secao-$id'),
        hoverColor: Cores.sobre,
        onTap: procurando ? null : () => setState(() => aberta ? _fechadas.add(id) : _fechadas.remove(id)),
        child: Container(
          height: 32,
          padding: const EdgeInsets.only(left: 4, right: 4),
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Cores.linha))),
          child: Row(children: [
            Icon(aberta ? Icons.expand_more : Icons.chevron_right, size: 17, color: Cores.fraco),
            const SizedBox(width: 3),
            Text(nome, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700)),
            const SizedBox(width: 7),
            Expanded(child: Text('$quantos', style: mono(10.5, Cores.fraco))),
            mais,
          ]),
        ),
      ),
      if (aberta && dentro.isEmpty)
        Padding(padding: const EdgeInsets.fromLTRB(26, 2, 10, 8), child: Text(vazio, style: TextStyle(fontSize: 11.5, color: Cores.fraco)))
      else if (aberta)
        Padding(padding: const EdgeInsets.only(bottom: 6), child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: dentro)),
    ];
  }

  Widget _imagem(String i) => SizedBox(
        width: 66,
        child: GestureDetector(
          onSecondaryTapDown: (d) => widget.aoMenu(i, d.globalPosition),
          child: Tooltip(
            message: i,
            waitDuration: const Duration(milliseconds: 500),
            child: InkWell(
              key: ValueKey('imagem-$i'),
              hoverColor: Cores.sobre,
              borderRadius: BorderRadius.circular(6),
              onTap: () => widget.aoVerImagem(i),
              child: Padding(
                padding: const EdgeInsets.all(3),
                child: Column(children: [
                  Miniatura('${widget.raiz}/assets/$i', lado: 56),
                  const SizedBox(height: 2),
                  Text(i.split('/').last.replaceFirst(RegExp(r'\.\w+$'), ''),
                      maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 10.5, color: Cores.fraco)),
                ]),
              ),
            ),
          ),
        ),
      );

  @override
  Widget build(BuildContext context) {
    final w = widget;
    final imagens = w.imagens.where(_serve).toList();
    List<String> de(TipoArquivo t) => [for (final o in w.outros) if (o.startsWith(t.pasta)) o];
    final partes = [
      ..._secao('cenas', 'Cenas', w.quantasCenas, _mais('cena-nova', 'Nova cena', w.aoNovaCena == null ? null : (_) => w.aoNovaCena!()),
          w.cenas(_busca.trim().toLowerCase()), ''),
      ..._secao('scripts', 'Scripts', w.scripts.length, _mais('script-novo', 'Novo script', w.aoNovoScript), [
        for (final s in w.scripts.where(_serve))
          _linha('script-$s', w.deBlocos(s) ? Icons.extension_outlined : Icons.code, s,
              marcado: s == w.scriptAberto,
              selo: w.daCena.contains(s) ? 'cena' : null,
              aoTocar: () => w.aoAbrirScript(s),
              chaveMenu: 'menu-script-$s',
              menu: (p) => w.aoMenu('scripts/$s', p)),
      ], 'Botão + para criar em blocos ou em Lua.'),
      ..._secao('modelos', 'Modelos', w.modelos.length, _mais('importar-modelo', 'Importar um modelo (.veyra)', (_) => w.aoNovoModelo()), [
        for (final m in w.modelos.where(_serve))
          _linha('modelo-$m', Icons.widgets_outlined, m,
              aoTocar: () => w.aoPorModelo(m), chaveMenu: 'menu-modelo-$m', menu: (p) => w.aoMenuModelo(m, p)),
      ], 'Botão direito num objeto, depois Guardar como modelo.'),
      ..._secao(
          'imagens',
          TipoArquivo.imagem.titulo,
          w.imagens.length,
          _mais('importar-imagem', 'Importar imagem (.png)', (_) => w.aoNovoArquivo(TipoArquivo.imagem)),
          [
            if (imagens.isNotEmpty) Padding(padding: const EdgeInsets.symmetric(horizontal: 8), child: Wrap(children: [for (final i in imagens) _imagem(i)])),
          ],
          TipoArquivo.imagem.vazio),
      for (final t in const [TipoArquivo.som, TipoArquivo.fonte])
        ..._secao(t.name, t.titulo, de(t).length, _mais('importar-${t.name}', 'Importar', (_) => w.aoNovoArquivo(t)), [
          for (final a in de(t).where(_serve))
            Builder(
              builder: (c) => _linha('arquivo-$a', t.icone, a.substring(t.pasta.length),
                  aoTocar: () => w.aoMenu(a, _embaixo(c)), chaveMenu: 'menu-arquivo-$a', menu: (p) => w.aoMenu(a, p)),
            ),
        ], t.vazio),
    ];
    return Material(
      color: Cores.painel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        const TituloPainel('Arquivos'),
        CampoProcurar(chave: 'busca-arquivo', dica: 'Procurar no projeto', aoMudar: (t) => setState(() => _busca = t)),
        Expanded(
          child: ListView(children: [
            ...partes,
            if (partes.isEmpty)
              Padding(padding: const EdgeInsets.all(12), child: Text('Nada com esse nome.', style: TextStyle(fontSize: 12, color: Cores.fraco))),
          ]),
        ),
      ]),
    );
  }
}

/// O campo de procurar do alto dos painéis, com × para limpar.
class CampoProcurar extends StatefulWidget {
  const CampoProcurar({super.key, required this.chave, required this.dica, required this.aoMudar, this.foco});
  final String chave, dica;
  final void Function(String) aoMudar;
  final FocusNode? foco;
  @override
  State<CampoProcurar> createState() => _CampoProcurarState();
}

class _CampoProcurarState extends State<CampoProcurar> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _limpar() {
    _c.clear();
    widget.aoMudar('');
    setState(() {});
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.fromLTRB(8, 7, 8, 7),
        child: CallbackShortcuts(
          bindings: {const SingleActivator(LogicalKeyboardKey.escape): _limpar},
          child: SizedBox(
            height: 30,
            child: TextField(
              key: ValueKey(widget.chave),
              controller: _c,
              focusNode: widget.foco,
              style: const TextStyle(fontSize: 12.5),
              decoration: decoracaoCampo().copyWith(
                hintText: widget.dica,
                prefixIcon: Icon(Icons.search, size: 16, color: Cores.fraco),
                prefixIconConstraints: const BoxConstraints(minWidth: 30),
                suffixIcon: _c.text.isEmpty
                    ? null
                    : GestureDetector(key: ValueKey('${widget.chave}-limpar'), onTap: _limpar, child: Icon(Icons.close, size: 15, color: Cores.fraco)),
                suffixIconConstraints: const BoxConstraints(minWidth: 28),
              ),
              onChanged: (t) {
                widget.aoMudar(t);
                setState(() {});
              },
            ),
          ),
        ),
      );
}

/// Quadrado com a imagem inteira (sem borrar pixel art).
class Miniatura extends StatelessWidget {
  const Miniatura(this.caminho, {super.key, required this.lado});
  final String caminho;
  final double lado;
  @override
  Widget build(BuildContext context) => Container(
        width: lado,
        height: lado,
        padding: const EdgeInsets.all(2),
        decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(6)),
        child: Image.file(
          File(caminho),
          fit: BoxFit.contain,
          filterQuality: FilterQuality.none,
          errorBuilder: (_, __, ___) => Icon(Icons.broken_image_outlined, size: lado * 0.6, color: Cores.fraco),
        ),
      );
}

/// Largura x altura lidas do cabeçalho do PNG (nulo se não der para ler).
(int, int)? tamanhoPng(String caminho) {
  try {
    final f = File(caminho).openSync();
    try {
      final b = f.readSync(24);
      if (b.length < 24) return null;
      int n(int i) => (b[i] << 24) | (b[i + 1] << 16) | (b[i + 2] << 8) | b[i + 3];
      return (n(16), n(20));
    } finally {
      f.closeSync();
    }
  } on FileSystemException {
    return null;
  }
}

/// Ver uma imagem grande, com zoom; devolve `true` se o dev quiser usá-la no objeto selecionado.
class DialogoImagem extends StatelessWidget {
  const DialogoImagem({super.key, required this.caminho, required this.nome, required this.podeUsar});
  final String caminho, nome;
  final bool podeUsar;
  @override
  Widget build(BuildContext context) {
    final t = tamanhoPng(caminho);
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
      child: Container(
        width: 560,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Row(children: [
            Expanded(
              child: Text(t == null ? nome : '$nome  ·  ${t.$1} × ${t.$2}',
                  overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            ),
            BotaoIcone(Icons.close, dica: 'Fechar', onPressed: () => Navigator.of(context).pop(false)),
          ]),
          const SizedBox(height: 10),
          Container(
            height: 360,
            clipBehavior: Clip.antiAlias,
            decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(8)),
            child: InteractiveViewer(
              maxScale: 16,
              child: Image.file(
                File(caminho),
                fit: BoxFit.contain,
                filterQuality: FilterQuality.none,
                errorBuilder: (_, __, ___) => Center(child: Icon(Icons.broken_image_outlined, color: Cores.fraco)),
              ),
            ),
          ),
          const SizedBox(height: 8),
          Row(children: [
            Expanded(child: Text('Roda do mouse: zoom', style: TextStyle(fontSize: 11, color: Cores.fraco))),
            Botao('Usar no objeto selecionado', destaque: true, onPressed: podeUsar ? () => Navigator.of(context).pop(true) : null),
          ]),
        ]),
      ),
    );
  }
}
