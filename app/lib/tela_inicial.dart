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

  Widget _acao(IconData icone, String texto, String dica, VoidCallback f, {bool destaque = false}) {
    final cor = destaque ? Cores.sobreAcento : Cores.texto;
    return Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Material(
        color: destaque ? Cores.acento : Cores.fundo,
        borderRadius: BorderRadius.circular(10),
        child: InkWell(
          borderRadius: BorderRadius.circular(10),
          onTap: f,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Row(children: [
              Icon(icone, size: 22, color: destaque ? Cores.sobreAcento : Cores.acento),
              const SizedBox(width: 12),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  Text(texto, style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: cor)),
                  Text(dica, style: TextStyle(fontSize: 11, color: destaque ? cor : Cores.fraco)),
                ]),
              ),
            ]),
          ),
        ),
      ),
    );
  }

  Widget _cartao(Recente r) {
    const tons = [0xFF57B3F5, 0xFF6FBF73, 0xFFE05C50, 0xFFF2A93B, 0xFF9678DC];
    final tom = Color(tons[r.nome.runes.fold<int>(0, (s, c) => s + c) % tons.length]);
    return SizedBox(
      width: 260,
      height: 132,
      child: Material(
        color: Cores.painel,
        borderRadius: BorderRadius.circular(12),
        clipBehavior: Clip.antiAlias,
        child: InkWell(
          onTap: r.existe ? () => _abrirPasta(r.caminho) : null,
          child: Padding(
            padding: const EdgeInsets.all(12),
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Container(
                  width: 42,
                  height: 42,
                  alignment: Alignment.center,
                  decoration: BoxDecoration(color: r.existe ? tom : Cores.linha, borderRadius: BorderRadius.circular(10)),
                  child: Text(r.nome.isEmpty ? '?' : String.fromCharCode(r.nome.runes.first).toUpperCase(),
                      style: const TextStyle(fontSize: 20, fontWeight: FontWeight.w700, color: Color(0xFF101114))),
                ),
                const Spacer(),
                Botao('×', dica: 'Tirar da lista', onPressed: () => _removerRecente(r)),
              ]),
              const Spacer(),
              Text(r.nome,
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700, color: r.existe ? Cores.texto : Cores.fraco)),
              Text(r.existe ? r.caminho : '(não encontrado) ${r.caminho}',
                  maxLines: 1,
                  overflow: TextOverflow.ellipsis,
                  style: mono(10, r.existe ? Cores.fraco : Cores.erro)),
            ]),
          ),
        ),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Scaffold(
        body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 300,
            color: Cores.painel,
            padding: const EdgeInsets.all(20),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                Icon(Icons.sports_esports, size: 30, color: Cores.acento),
                const SizedBox(width: 10),
                const Expanded(
                  child: Text('Motor Editor',
                      maxLines: 1,
                      overflow: TextOverflow.ellipsis,
                      style: TextStyle(fontSize: 20, fontWeight: FontWeight.w700)),
                ),
              ]),
              const SizedBox(height: 28),
              _acao(Icons.add_circle_outline, 'Criar projeto', 'um jogo novo numa pasta', _criar, destaque: true),
              _acao(Icons.folder_open, 'Abrir projeto', 'escolher a pasta de um projeto', _abrir),
              const Spacer(),
              if (erro != null)
                Padding(
                  padding: const EdgeInsets.only(bottom: 10),
                  child: Text(erro!, maxLines: 4, overflow: TextOverflow.ellipsis, style: mono(11, Cores.erro)),
                ),
              _acao(Icons.logout, 'Sair', 'fechar o editor', widget.aoSair),
            ]),
          ),
          Expanded(
            child: Padding(
              padding: const EdgeInsets.all(28),
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('PROJETOS RECENTES', style: rotulo(Cores.texto)),
                const SizedBox(height: 16),
                Expanded(
                  child: recentes.isEmpty
                      ? Text('Nenhum projeto ainda. Crie o primeiro.', style: TextStyle(color: Cores.fraco))
                      : SingleChildScrollView(
                          child: Wrap(spacing: 14, runSpacing: 14, children: [for (final r in recentes) _cartao(r)]),
                        ),
                ),
              ]),
            ),
          ),
        ]),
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
