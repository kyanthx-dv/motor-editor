// Tela inicial: criar projeto, abrir projeto, projetos recentes e sair. Só apresentação: criar/abrir/recentes são do Rust.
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

  Widget _acao(String texto, String dica, VoidCallback f, {bool destaque = false}) => Padding(
        padding: const EdgeInsets.only(bottom: 8),
        child: SizedBox(
          width: double.infinity,
          child: GestureDetector(
            onTap: f,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 10),
                decoration: BoxDecoration(
                  color: destaque ? Cores.acento : Colors.transparent,
                  border: Border.all(color: destaque ? Cores.acento : Cores.linha),
                ),
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(
                    texto,
                    style: TextStyle(
                      fontSize: 13,
                      fontWeight: FontWeight.w700,
                      color: destaque ? const Color(0xFF14110B) : Cores.texto,
                    ),
                  ),
                  Text(dica, style: mono(10, destaque ? const Color(0xFF3A2D10) : Cores.fraco)),
                ]),
              ),
            ),
          ),
        ),
      );

  Widget _recentes() => Container(
        decoration: BoxDecoration(color: Cores.painel, border: Border.all(color: Cores.linha)),
        child: Column(children: [
          const TituloPainel('Projetos recentes'),
          Expanded(
            child: recentes.isEmpty
                ? Padding(
                    padding: const EdgeInsets.all(12),
                    child: Align(
                      alignment: Alignment.topLeft,
                      child: Text('Nenhum projeto ainda.', style: mono(11, Cores.fraco)),
                    ),
                  )
                : ListView.builder(
                    itemCount: recentes.length,
                    itemExtent: 46,
                    itemBuilder: (_, i) {
                      final r = recentes[i];
                      return GestureDetector(
                        onTap: r.existe ? () => _abrirPasta(r.caminho) : null,
                        child: MouseRegion(
                          cursor: r.existe ? SystemMouseCursors.click : SystemMouseCursors.basic,
                          child: Container(
                            padding: const EdgeInsets.only(left: 12, right: 4),
                            decoration: const BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
                            child: Row(children: [
                              Expanded(
                                child: Column(
                                  mainAxisAlignment: MainAxisAlignment.center,
                                  crossAxisAlignment: CrossAxisAlignment.start,
                                  children: [
                                    Text(
                                      r.nome,
                                      overflow: TextOverflow.ellipsis,
                                      style: TextStyle(
                                        fontSize: 13,
                                        fontWeight: FontWeight.w600,
                                        color: r.existe ? Cores.texto : Cores.fraco,
                                      ),
                                    ),
                                    Text(
                                      r.existe ? r.caminho : '${r.caminho}  (não encontrado)',
                                      overflow: TextOverflow.ellipsis,
                                      style: mono(10, r.existe ? Cores.fraco : Cores.erro),
                                    ),
                                  ],
                                ),
                              ),
                              Botao('×', dica: 'Tirar da lista', onPressed: () => _removerRecente(r)),
                            ]),
                          ),
                        ),
                      );
                    },
                  ),
          ),
        ]),
      );

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Center(
          child: ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 820, maxHeight: 520),
            child: Padding(
              padding: const EdgeInsets.all(24),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Row(crossAxisAlignment: CrossAxisAlignment.baseline, textBaseline: TextBaseline.alphabetic, children: [
                  Text('MOTOR', style: mono(22, Cores.acento, FontWeight.w700)),
                  const SizedBox(width: 10),
                  Text('EDITOR', style: rotulo()),
                ]),
                const SizedBox(height: 20),
                Expanded(
                  child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    SizedBox(
                      width: 270,
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _acao('Criar projeto', 'pasta nova com projeto.json, cenas/ e assets/', _criar, destaque: true),
                        _acao('Abrir projeto', 'escolher a pasta de um projeto', _abrir),
                        const Spacer(),
                        _acao('Sair', 'fechar o editor', widget.aoSair),
                      ]),
                    ),
                    const SizedBox(width: 16),
                    Expanded(child: _recentes()),
                  ]),
                ),
                const SizedBox(height: 10),
                SizedBox(
                  height: 34,
                  child: Text(
                    erro ?? '',
                    maxLines: 2,
                    overflow: TextOverflow.ellipsis,
                    style: mono(11, Cores.erro),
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
      shape: const RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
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
