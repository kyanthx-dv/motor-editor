// Painel "Arquivos" (cenas, scripts, imagens, importações) e o visualizador de imagens.
// Só desenham: quem lê, grava e decide é a tela do editor.
import 'dart:io';

import 'package:flutter/material.dart';

import 'interface.dart';
import 'tema.dart';

class PainelArquivos extends StatelessWidget {
  const PainelArquivos({
    super.key,
    required this.cenas,
    required this.scripts,
    required this.imagens,
    required this.scriptAberto,
    required this.aoNovoScript,
    required this.aoAbrirScript,
    required this.aoVerImagem,
    required this.raiz,
    required this.aoImportar,
    this.aoNovosBlocos,
    this.daCena = const {},
    this.aoLigarNaCena,
    this.modelos = const [],
    this.aoPorModelo,
    this.aoMenuModelo,
    this.aoImportarModelo,
  });

  /// Objetos guardados para usar de novo (`modelos/`).
  final List<String> modelos;
  final void Function(String)? aoPorModelo;
  final void Function(String nome, Offset global)? aoMenuModelo;
  final VoidCallback? aoImportarModelo;

  final VoidCallback? aoNovosBlocos;

  /// Scripts que rodam na própria cena, sem objeto.
  final Set<String> daCena;
  final void Function(String)? aoLigarNaCena;

  /// Bloco das cenas, pronto (com título e ações).
  final Widget cenas;
  final List<String> scripts, imagens;
  final String? scriptAberto;
  final VoidCallback aoNovoScript;
  final void Function(String) aoAbrirScript;

  final void Function(String) aoVerImagem;

  /// Pasta do projeto (as imagens ficam em `assets/`).
  final String raiz;
  final void Function(String categoria, List<String> extensoes) aoImportar;

  Widget _linha(String chave, IconData icone, String texto, {bool marcado = false, VoidCallback? aoTocar, Widget? direita}) {
    return InkWell(
      key: ValueKey(chave),
      hoverColor: Cores.sobre,
      onTap: aoTocar,
      child: Container(
        height: 28,
        color: marcado ? Cores.selecao : null,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          Icon(icone, size: 15, color: marcado ? Cores.acento : Cores.fraco),
          const SizedBox(width: 8),
          Expanded(child: Text(texto, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
          if (direita != null) direita,
        ]),
      ),
    );
  }

  Widget _vazio(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(10, 6, 10, 6),
        child: Text(t, style: TextStyle(fontSize: 11, color: Cores.fraco)),
      );

  @override
  Widget build(BuildContext context) => Material(
        color: Cores.painel,
        child: ListView(children: [
          cenas,
          TituloPainel(
            'Scripts',
            direita: Row(mainAxisSize: MainAxisSize.min, children: [
              BotaoIcone(Icons.upload_file, dica: 'Importar script (.luau ou .rhai)', onPressed: () => aoImportar('scripts', ['luau', 'rhai'])),
              BotaoIcone(Icons.extension_outlined, key: const ValueKey('script-novo-blocos'), dica: 'Novo script em blocos', onPressed: aoNovosBlocos),
              BotaoIcone(Icons.add, key: const ValueKey('script-novo'), dica: 'Novo script em Lua', onPressed: aoNovoScript),
            ]),
          ),
          if (scripts.isEmpty) _vazio('Nenhum script. Use +.'),
          for (final s in scripts)
            _linha(
              'script-$s',
              Icons.code,
              s,
              marcado: s == scriptAberto,
              aoTocar: () => aoAbrirScript(s),
              direita: aoLigarNaCena == null
                  ? null
                  : BotaoIcone(
                      daCena.contains(s) ? Icons.map : Icons.map_outlined,
                      key: ValueKey('script-na-cena-$s'),
                      dica: daCena.contains(s) ? 'Roda nesta cena, sem objeto. Clique para tirar' : 'Rodar nesta cena, sem precisar de objeto',
                      ativo: daCena.contains(s),
                      cor: daCena.contains(s) ? null : Cores.fraco,
                      onPressed: () => aoLigarNaCena!(s),
                    ),
            ),
          TituloPainel(
            'Modelos',
            direita: BotaoIcone(Icons.upload_file, key: const ValueKey('importar-modelo'), dica: 'Importar um modelo (.veyra)', onPressed: aoImportarModelo),
          ),
          if (modelos.isEmpty) _vazio('Botão direito num objeto → Guardar como modelo.'),
          for (final m in modelos)
            Builder(
              builder: (c) => GestureDetector(
                onSecondaryTapDown: (d) => aoMenuModelo?.call(m, d.globalPosition),
                child: _linha('modelo-$m', Icons.widgets_outlined, m,
                    aoTocar: () => aoPorModelo?.call(m),
                    direita: BotaoIcone(Icons.more_horiz, key: ValueKey('menu-modelo-$m'), dica: 'Atualizar cópias, exportar…', onPressed: () {
                      final r = c.findRenderObject()! as RenderBox;
                      aoMenuModelo?.call(m, r.localToGlobal(Offset(r.size.width - 30, r.size.height)));
                    })),
              ),
            ),
          const TituloPainel('Imagens'),
          if (imagens.isEmpty) _vazio('Importe PNGs ao definir o sprite de um objeto.'),
          for (final i in imagens)
            InkWell(
              key: ValueKey('imagem-$i'),
              hoverColor: Cores.sobre,
              onTap: () => aoVerImagem(i),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
                child: Row(children: [
                  Miniatura('$raiz/assets/$i', lado: 34),
                  const SizedBox(width: 8),
                  Expanded(child: Text(i, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                ]),
              ),
            ),
          const TituloPainel('Sons e fontes'),
          _linha('importar-som', Icons.music_note_outlined, 'Importar som (.wav, .ogg)…', aoTocar: () => aoImportar('sons', ['wav', 'ogg'])),
          _linha('importar-fonte', Icons.text_fields, 'Importar fonte (.ttf)…',
              aoTocar: () => aoImportar('fontes', ['ttf', 'otf'])),
        ]),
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
