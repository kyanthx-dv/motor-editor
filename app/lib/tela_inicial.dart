// Tela inicial no formato de gerenciador de projetos: barra, lista filtrável e ações do projeto escolhido. Só apresentação: criar/abrir/recentes são do Rust.
import 'dart:io';

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'exemplo.dart';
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
  String? escolhido;
  String filtro = '';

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

  Future<void> _criar({bool exemplo = false}) async {
    final ok = await showDialog<bool>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogoCriar(
        exemplo: exemplo,
        criar: (pai, nome) async {
          try {
            exemplo ? await criarExemplo(widget.editor, pai, nome) : widget.editor.projetoCriar(pai, nome);
            return null;
          } on ErroEditor catch (e) {
            return e.mensagem;
          } on FileSystemException catch (e) {
            return 'Não foi possível gravar: ${e.message}';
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

  /// Ícone do jogo (`icone.png` na pasta do projeto), como no gerenciador do Godot.
  Widget _icone(Recente r) {
    final arquivo = File('${r.caminho}${Platform.pathSeparator}icone.png');
    final padrao = Icon(r.existe ? Icons.videogame_asset_outlined : Icons.error_outline,
        size: 30, color: r.existe ? Cores.fraco : Cores.erro);
    return SizedBox(
      width: 40,
      height: 40,
      child: r.existe && arquivo.existsSync()
          ? Image.file(arquivo, filterQuality: FilterQuality.none, errorBuilder: (_, __, ___) => padrao)
          : padrao,
    );
  }

  Widget _linha(Recente r) {
    final marcado = r.caminho == escolhido;
    return InkWell(
      // Um clique escolhe; clicar de novo no escolhido abre.
      onTap: () => marcado && r.existe ? _abrirPasta(r.caminho) : setState(() => escolhido = r.caminho),
      child: Container(
        color: marcado ? Cores.selecao : null,
        padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 8),
        child: Row(children: [
          _icone(r),
          const SizedBox(width: 12),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(r.nome, style: TextStyle(fontSize: 13, fontWeight: FontWeight.w700, color: r.existe ? Cores.texto : Cores.fraco)),
              const SizedBox(height: 2),
              Text(r.existe ? r.caminho : '(não encontrado) ${r.caminho}',
                  maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(10, r.existe ? Cores.fraco : Cores.erro)),
            ]),
          ),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) {
    final marcado = recentes.where((r) => r.caminho == escolhido).firstOrNull;
    final termo = filtro.toLowerCase();
    final lista = [for (final r in recentes) if (r.nome.toLowerCase().contains(termo)) r];
    return Scaffold(
      body: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          color: Cores.painel,
          padding: const EdgeInsets.all(10),
          child: Row(children: [
            const Text('Motor Editor', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(width: 20),
            Botao('+ Novo projeto', onPressed: _criar),
            const SizedBox(width: 6),
            Botao('Jogo de exemplo', key: const ValueKey('criar-exemplo'), onPressed: () => _criar(exemplo: true)),
            const SizedBox(width: 6),
            Botao('Abrir pasta…', onPressed: _abrir),
            const Spacer(),
            SizedBox(
              width: 260,
              child: TextField(
                key: const ValueKey('filtro-projetos'),
                style: mono(12),
                decoration: decoracaoCampo().copyWith(hintText: 'Filtrar projetos'),
                onChanged: (t) => setState(() => filtro = t),
              ),
            ),
          ]),
        ),
        if (erro != null)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 8, 12, 0),
            child: Text(erro!, maxLines: 4, overflow: TextOverflow.ellipsis, style: mono(11, Cores.erro)),
          ),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(
              child: Container(
                margin: const EdgeInsets.all(10),
                decoration: BoxDecoration(border: Border.all(color: Cores.linha), borderRadius: BorderRadius.circular(8)),
                clipBehavior: Clip.antiAlias,
                child: recentes.isEmpty
                    ? Padding(padding: const EdgeInsets.all(12), child: Text('Nenhum projeto recente.', style: TextStyle(color: Cores.fraco)))
                    : Material(type: MaterialType.transparency, child: ListView(children: [for (final r in lista) _linha(r)])),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(0, 10, 10, 10),
              child: SizedBox(
                width: 150,
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Botao('Editar', destaque: true, onPressed: marcado != null && marcado.existe ? () => _abrirPasta(marcado.caminho) : null),
                  const SizedBox(height: 6),
                  Botao('Tirar da lista', onPressed: marcado != null ? () => _removerRecente(marcado) : null),
                  const Spacer(),
                  Botao('Sair', onPressed: widget.aoSair),
                ]),
              ),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Cria o projeto e põe nele o jogo de exemplo (imagens e sons vêm de dentro do editor).
Future<void> criarExemplo(EditorNativo ed, String pai, String nome) async {
  final dados = {for (final a in arquivosDoExemplo.keys) a: await rootBundle.load('exemplo/$a')};
  ed.projetoCriar(pai, nome);
  final raiz = ed.projetoTexto(1);
  ed.projetoFechar();
  for (final t in textosDoExemplo().entries) {
    File('$raiz/${t.key}')
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(t.value);
  }
  for (final a in arquivosDoExemplo.entries) {
    final d = dados[a.key]!;
    File('$raiz/assets/${a.value}/${a.key}')
      ..parent.createSync(recursive: true)
      ..writeAsBytesSync(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
  }
  ed.projetoAbrir(raiz);
}

/// Pede nome e pasta; `criar` devolve a mensagem de erro (o diálogo continua aberto) ou `null` (fecha com sucesso).
class _DialogoCriar extends StatefulWidget {
  const _DialogoCriar({required this.criar, this.exemplo = false});
  final Future<String?> Function(String pai, String nome) criar;
  final bool exemplo;
  @override
  State<_DialogoCriar> createState() => _DialogoCriarState();
}

class _DialogoCriarState extends State<_DialogoCriar> {
  late final nome = TextEditingController(text: widget.exemplo ? nomeDoExemplo : '');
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

  Future<void> _confirmar() async {
    final e = await widget.criar(pai!, nome.text);
    if (!mounted) return;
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
          Text(widget.exemplo ? 'JOGO DE EXEMPLO' : 'CRIAR PROJETO', style: rotulo(Cores.acento)),
          const SizedBox(height: 12),
          if (widget.exemplo)
            const Padding(
              padding: EdgeInsets.only(bottom: 12),
              child: Text('Um jogo completo feito só com blocos: moedas, lobos, conversa e uma caverna. É seu, mude o que quiser.', style: TextStyle(fontSize: 12.5)),
            ),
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
