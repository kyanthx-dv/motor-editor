// Painel "Arquivos" (cenas, scripts, imagens, importações) e o editor de script em aba.
// Só desenham: quem lê, grava e decide é a tela do editor.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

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
    required this.aoUsarImagem,
    required this.aoImportar,
  });

  /// Bloco das cenas, pronto (com título e ações).
  final Widget cenas;
  final List<String> scripts, imagens;
  final String? scriptAberto;
  final VoidCallback aoNovoScript;
  final void Function(String) aoAbrirScript;

  /// Nulo quando não há objeto selecionado.
  final void Function(String)? aoUsarImagem;
  final void Function(String categoria, List<String> extensoes) aoImportar;

  Widget _linha(String chave, IconData icone, String texto, {bool marcado = false, VoidCallback? aoTocar, String? dica}) {
    final w = InkWell(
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
        ]),
      ),
    );
    return dica == null ? w : Tooltip(message: dica, waitDuration: const Duration(milliseconds: 500), child: w);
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
              BotaoIcone(Icons.upload_file, dica: 'Importar script (.rhai)', onPressed: () => aoImportar('scripts', ['rhai'])),
              BotaoIcone(Icons.add, key: const ValueKey('script-novo'), dica: 'Novo script', onPressed: aoNovoScript),
            ]),
          ),
          if (scripts.isEmpty) _vazio('Nenhum script. Use +.'),
          for (final s in scripts)
            _linha('script-$s', Icons.code, s, marcado: s == scriptAberto, aoTocar: () => aoAbrirScript(s)),
          const TituloPainel('Imagens'),
          if (imagens.isEmpty) _vazio('Importe PNGs ao definir o sprite de um objeto.'),
          for (final i in imagens)
            _linha('imagem-$i', Icons.image_outlined, i,
                aoTocar: aoUsarImagem == null ? null : () => aoUsarImagem!(i),
                dica: aoUsarImagem == null ? 'Selecione um objeto para usar esta imagem' : 'Usar no objeto selecionado'),
          const TituloPainel('Sons e fontes'),
          _linha('importar-som', Icons.music_note_outlined, 'Importar som (.wav)…', aoTocar: () => aoImportar('sons', ['wav'])),
          _linha('importar-fonte', Icons.text_fields, 'Importar fonte (.ttf)…',
              aoTocar: () => aoImportar('fontes', ['ttf', 'otf'])),
        ]),
      );
}

/// Um script aberto numa aba: o texto em edição e o que está gravado no disco.
class ScriptAberto {
  ScriptAberto(this.nome, String texto)
      : controle = TextEditingController(text: texto),
        gravado = texto;
  final String nome;
  final TextEditingController controle;
  String gravado;
  bool get alterado => controle.text != gravado;
}

class EditorScript extends StatelessWidget {
  const EditorScript({super.key, required this.script, required this.aoSalvar, required this.aoMudar});
  final ScriptAberto script;
  final VoidCallback aoSalvar;
  final VoidCallback aoMudar;

  @override
  Widget build(BuildContext context) => Material(
        color: Cores.campo,
        child: Column(children: [
          Container(
            height: 34,
            padding: const EdgeInsets.symmetric(horizontal: 10),
            decoration: BoxDecoration(color: Cores.painel, border: Border(bottom: BorderSide(color: Cores.linha))),
            child: Row(children: [
              Expanded(
                child: Text('scripts/${script.nome}  ·  Rhai', overflow: TextOverflow.ellipsis, style: mono(11.5, Cores.fraco)),
              ),
              BotaoIcone(Icons.save_outlined,
                  key: const ValueKey('salvar-script'),
                  dica: 'Salvar script (Ctrl+S)',
                  nome: 'Salvar script',
                  onPressed: script.alterado ? aoSalvar : null),
            ]),
          ),
          Expanded(
            child: CallbackShortcuts(
              bindings: {const SingleActivator(LogicalKeyboardKey.keyS, control: true): aoSalvar},
              child: TextField(
                key: const ValueKey('texto-script'),
                controller: script.controle,
                autofocus: true,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: mono(13, Cores.texto),
                decoration: const InputDecoration(border: InputBorder.none, contentPadding: EdgeInsets.all(12)),
                onChanged: (_) => aoMudar(),
              ),
            ),
          ),
        ]),
      );
}
