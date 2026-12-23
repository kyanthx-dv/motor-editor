// Tela inicial: três botões e a lista de projetos recentes. Só apresentação: criar/abrir/recentes são do Rust.
import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';

import 'ffi.dart';
import 'tema.dart';

class TelaInicial extends StatefulWidget {
  const TelaInicial({super.key, required this.editor, required this.aoAbrir, required this.aoSair});

  /// O editor Rust que vai receber o projeto (com a lista de recentes já configurada).
  final EditorNativo editor;

  /// Chamado depois que um projeto foi criado/aberto no [editor].
  final VoidCallback aoAbrir;
  final VoidCallback aoSair;
  @override
  State<TelaInicial> createState() => _TelaInicialState();
}

class _TelaInicialState extends State<TelaInicial> {
  List<Recente> recentes = [];
  String? erro;

  @override
  void initState() {
    super.initState();
    _recarregar();
  }

  void _recarregar() {
    try {
      recentes = widget.editor.recentes();
    } on ErroEditor catch (e) {
      erro = e.mensagem;
    }
    if (mounted) setState(() {});
  }

  void _abrirPasta(String pasta) {
    try {
      widget.editor.projetoAbrir(pasta);
      widget.aoAbrir();
    } on ErroEditor catch (e) {
      setState(() => erro = e.mensagem);
      _recarregar();
    }
  }

  Future<void> _abrir() async {
    final pasta = await getDirectoryPath(confirmButtonText: 'Abrir projeto');
    if (pasta != null) _abrirPasta(pasta);
  }

  Future<void> _criar() async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogoCriar(
        criar: (pai, nome) {
          try {
            widget.editor.projetoCriar(pai, nome);
            return null;
          } on ErroEditor catch (e) {
            return e.mensagem;
          }
        },
      ),
    );
    if (ok == true) widget.aoAbrir();
  }

  void _removerRecente(Recente r) {
    try {
      widget.editor.recentesRemover(r.caminho);
    } on ErroEditor catch (e) {
      erro = e.mensagem;
    }
    _recarregar();
  }

  Widget _linha(Recente r) => InkWell(
        onTap: r.existe ? () => _abrirPasta(r.caminho) : null,
        borderRadius: BorderRadius.circular(6),
        child: Padding(
          padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 7),
          child: Row(children: [
            Text(r.nome, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w600, color: r.existe ? Cores.texto : Cores.fraco)),
            const SizedBox(width: 12),
            Expanded(
              child: Text(r.existe ? r.caminho : '(não encontrado) ${r.caminho}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  textAlign: TextAlign.right,
                  style: mono(10, r.existe ? Cores.fraco : Cores.erro)),
            ),
            const SizedBox(width: 8),
            Botao('×', dica: 'Tirar da lista', onPressed: () => _removerRecente(r)),
          ]),
        ),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: SizedBox(
            width: 620,
            child: Padding(
              padding: const EdgeInsets.symmetric(vertical: 48),
              child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Row(children: [
                  const Expanded(child: Text('Motor Editor', style: TextStyle(fontSize: 18, fontWeight: FontWeight.w700))),
                  Botao('Novo projeto', destaque: true, onPressed: _criar),
                  const SizedBox(width: 6),
                  Botao('Abrir pasta…', onPressed: _abrir),
                  const SizedBox(width: 6),
                  Botao('Sair', onPressed: widget.aoSair),
                ]),
                const SizedBox(height: 14),
                Divider(height: 1, color: Cores.linha),
                const SizedBox(height: 8),
                if (erro != null)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 8),
                    child: Text(erro!, maxLines: 4, overflow: TextOverflow.ellipsis, style: mono(11, Cores.erro)),
                  ),
                Expanded(
                  child: recentes.isEmpty
                      ? Padding(padding: const EdgeInsets.all(8), child: Text('Nenhum projeto recente.', style: TextStyle(color: Cores.fraco)))
                      : Material(
                          type: MaterialType.transparency,
                          child: ListView(children: [for (final r in recentes) _linha(r)]),
                        ),
                ),
              ]),
            ),
          ),
        ),
      );
}

/// Pede nome e pasta; `criar` devolve a mensagem de erro (o diálogo continua aberto) ou `null` (fecha com sucesso).
class _DialogoCriar extends StatefulWidget {
  const _DialogoCriar({required this.criar});
  final String? Function(String pai, String nome) criar;
  @override
  State<_DialogoCriar> createState() => _DialogoCriarState();
}

class _DialogoCriarState extends State<_DialogoCriar> {
  final nome = TextEditingController();
  String? pai;
  String? erro;

  @override
  void dispose() {
    nome.dispose();
    super.dispose();
  }

  Future<void> _escolherPasta() async {
    final p = await getDirectoryPath(confirmButtonText: 'Usar esta pasta');
    if (p != null) setState(() => pai = p);
  }

  void _confirmar() {
    final e = widget.criar(pai!, nome.text);
    if (e == null) {
      Navigator.of(context).pop(true);
    } else {
      setState(() => erro = e);
    }
  }

  @override
  Widget build(BuildContext context) {
    final pronto = pai != null && nome.text.isNotEmpty;
    final sep = (pai ?? '').contains('\\') ? '\\' : '/';
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
      child: Container(
        width: 460,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text('CRIAR PROJETO', style: rotulo(Cores.acento)),
          const SizedBox(height: 12),
          Text('Nome', style: mono(11, Cores.fraco)),
          const SizedBox(height: 4),
          TextField(
            controller: nome,
            autofocus: true,
            style: mono(12),
            decoration: decoracaoCampo(),
            onChanged: (_) => setState(() => erro = null),
            onSubmitted: (_) {
              if (pronto) _confirmar();
            },
          ),
          const SizedBox(height: 10),
          Row(children: [
            Botao('Escolher pasta…', onPressed: _escolherPasta),
            const SizedBox(width: 8),
            Expanded(
              child: Text(
                pai ?? 'nenhuma pasta escolhida',
                overflow: TextOverflow.ellipsis,
                style: mono(10.5, pai == null ? Cores.fraco : Cores.texto),
              ),
            ),
          ]),
          const SizedBox(height: 10),
          if (pronto) Text('Será criado em: $pai$sep${nome.text}', style: mono(10.5, Cores.fraco)),
          SizedBox(
            height: 36,
            child: Align(
              alignment: Alignment.centerLeft,
              child: Text(erro ?? '', maxLines: 2, overflow: TextOverflow.ellipsis, style: mono(10.5, Cores.erro)),
            ),
          ),
          Row(mainAxisAlignment: MainAxisAlignment.end, children: [
            Botao('Cancelar', onPressed: () => Navigator.of(context).pop(false)),
            const SizedBox(width: 6),
            Botao('Criar', destaque: true, onPressed: pronto ? _confirmar : null),
          ]),
        ]),
      ),
    );
  }
}
