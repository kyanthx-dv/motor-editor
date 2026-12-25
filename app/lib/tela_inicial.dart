// Tela inicial: projetos em cartões com a imagem do jogo, começos prontos e as configurações do editor. Só apresentação:
// criar, abrir e a lista de recentes são do Rust.
import 'dart:io';
import 'dart:math' show sin;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart' show rootBundle;

import 'configuracoes.dart';
import 'ffi.dart';
import 'interface.dart';
import 'modelos_projeto.dart';
import 'paisagem.dart';
import 'tela_controles.dart';
import 'tema.dart';

/// Escolha de pasta (trocável nos testes).
Future<String?> Function(String botao) escolherPasta = (botao) => getDirectoryPath(confirmButtonText: botao);

/// "há 2 horas", "ontem", "há 3 dias" ou a data.
String quandoFoi(DateTime d, DateTime agora) {
  final m = agora.difference(d).inMinutes;
  if (m < 2) return 'agora mesmo';
  if (m < 60) return 'há $m minutos';
  if (m < 120) return 'há 1 hora';
  if (m < 60 * 24) return 'há ${m ~/ 60} horas';
  final dias = m ~/ (60 * 24);
  if (dias == 1) return 'ontem';
  if (dias < 30) return 'há $dias dias';
  String dois(int n) => '$n'.padLeft(2, '0');
  return '${dois(d.day)}/${dois(d.month)}/${d.year}';
}

class TelaInicial extends StatefulWidget {
  const TelaInicial({super.key, required this.editor, required this.aoAbrir, required this.aoSair, this.config = const []});

  /// O editor Rust que vai receber o projeto (com a lista de recentes já configurada).
  final EditorNativo editor;

  /// Chamado depois que um projeto foi criado/aberto no [editor].
  final VoidCallback aoAbrir;
  final VoidCallback aoSair;

  /// Páginas de configuração do editor.
  final List<PaginaConfig> config;
  @override
  State<TelaInicial> createState() => _TelaInicialState();
}

class _TelaInicialState extends State<TelaInicial> {
  List<Recente> recentes = [];
  Map<String, DateTime?> mudou = {};
  String? erro, escolhido;
  String filtro = '', pagina = 'projetos';
  bool porNome = false;

  @override
  void initState() {
    super.initState();
    _recarregar();
    if (recentes.isEmpty) pagina = 'novo';
  }

  void _recarregar() {
    try {
      recentes = widget.editor.recentes();
      mudou = {for (final r in recentes) r.caminho: _mudanca(r)};
    } on ErroEditor catch (e) {
      erro = e.mensagem;
    }
    if (mounted) setState(() {});
  }

  /// A última vez que uma cena foi gravada.
  static DateTime? _mudanca(Recente r) {
    if (!r.existe) return null;
    try {
      final l = [
        for (final f in Directory('${r.caminho}/cenas').listSync().whereType<File>()) f.lastModifiedSync(),
      ]..sort();
      return l.lastOrNull;
    } on FileSystemException {
      return null;
    }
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
    final pasta = await escolherPasta('Abrir projeto');
    if (pasta != null) _abrirPasta(pasta);
  }

  void _removerRecente(Recente r) {
    try {
      widget.editor.recentesRemover(r.caminho);
    } on ErroEditor catch (e) {
      erro = e.mensagem;
    }
    _recarregar();
  }

  Widget _item(String id, IconData icone, String nome, {VoidCallback? acao}) {
    final ativo = pagina == id;
    return Padding(
      padding: const EdgeInsets.only(bottom: 2),
      child: InkWell(
        key: ValueKey('inicio-$id'),
        borderRadius: BorderRadius.circular(8),
        onTap: acao ?? () => setState(() => pagina = id),
        child: Container(
          height: 38,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          decoration: BoxDecoration(color: ativo ? Cores.selecao : null, borderRadius: BorderRadius.circular(8)),
          child: Row(children: [
            Icon(icone, size: 18, color: ativo ? Cores.acento : Cores.fraco),
            const SizedBox(width: 12),
            Expanded(
              child: Text(nome,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 13, fontWeight: ativo ? FontWeight.w700 : FontWeight.w500, color: ativo ? Cores.texto : Cores.fraco)),
            ),
          ]),
        ),
      ),
    );
  }

  /// A imagem do jogo (feita ao salvar), o ícone dele ou a primeira letra.
  Widget _capa(Recente r) {
    final letra = Center(
      child: r.existe
          ? Text(r.nome.isEmpty ? '?' : r.nome.characters.first.toUpperCase(),
              style: TextStyle(fontSize: 44, fontWeight: FontWeight.w800, color: Cores.acento.withValues(alpha: 0.75)))
          : Icon(Icons.link_off, size: 34, color: Cores.erro),
    );
    for (final (n, ajuste) in [('capa.png', BoxFit.cover), ('icone.png', BoxFit.contain)]) {
      final f = File('${r.caminho}${Platform.pathSeparator}$n');
      if (r.existe && f.existsSync()) {
        return Image.file(f,
            key: ValueKey('${f.path}-${mudou[r.caminho]}'), fit: ajuste, filterQuality: FilterQuality.medium, errorBuilder: (_, __, ___) => letra);
      }
    }
    return letra;
  }

  Widget _cartao(Recente r) {
    final marcado = r.caminho == escolhido, d = mudou[r.caminho];
    return Container(
      decoration: BoxDecoration(
        color: Cores.painel,
        borderRadius: BorderRadius.circular(10),
        border: Border.all(color: marcado ? Cores.acento : Cores.linha, width: marcado ? 2 : 1),
      ),
      clipBehavior: Clip.antiAlias,
      child: Material(
        type: MaterialType.transparency,
        child: InkWell(
          key: ValueKey('projeto-${r.nome}'),
          hoverColor: Cores.sobre.withValues(alpha: 0.5),
          // Um clique escolhe; clicar de novo abre.
          onTap: () => marcado && r.existe ? _abrirPasta(r.caminho) : setState(() => escolhido = r.caminho),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Expanded(child: ColoredBox(color: Cores.viewport, child: _capa(r))),
            Padding(
              padding: const EdgeInsets.fromLTRB(12, 9, 6, 9),
              child: Row(children: [
                Expanded(
                  child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(r.nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
                    const SizedBox(height: 2),
                    Tooltip(
                      message: r.caminho,
                      child: Text(r.existe ? (d == null ? r.caminho : quandoFoi(d, DateTime.now())) : 'Pasta não encontrada',
                          overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: r.existe ? Cores.fraco : Cores.erro)),
                    ),
                  ]),
                ),
                if (marcado) ...[
                  BotaoIcone(Icons.playlist_remove, dica: 'Tirar da lista (a pasta continua no computador)', onPressed: () => _removerRecente(r)),
                  if (r.existe) Botao('Abrir', destaque: true, onPressed: () => _abrirPasta(r.caminho)),
                ],
              ]),
            ),
          ]),
        ),
      ),
    );
  }

  Widget _titulo(String t, [List<Widget> direita = const []]) => Padding(
        padding: const EdgeInsets.fromLTRB(28, 22, 28, 14),
        child: Wrap(
          alignment: WrapAlignment.spaceBetween,
          crossAxisAlignment: WrapCrossAlignment.center,
          spacing: 16,
          runSpacing: 10,
          children: [
            Text(t, style: const TextStyle(fontSize: 22, fontWeight: FontWeight.w800)),
            Wrap(spacing: 8, runSpacing: 8, crossAxisAlignment: WrapCrossAlignment.center, children: direita),
          ],
        ),
      );

  Widget _projetos() {
    final termo = filtro.trim().toLowerCase();
    final lista = [for (final r in recentes) if (r.nome.toLowerCase().contains(termo)) r];
    if (porNome) lista.sort((a, b) => a.nome.toLowerCase().compareTo(b.nome.toLowerCase()));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (MediaQuery.sizeOf(context).height > 620)
        SizedBox(
          height: 196,
          child: Stack(fit: StackFit.expand, children: [
            // O pássaro passeia devagar pelo céu.
            Paisagem(inicio: 3, passaro: (t, s) => (0.66 + 0.07 * sin(t * 0.31), 0.32 + 0.06 * sin(t * 0.83), 128)),
            // O texto precisa ler bem mesmo com uma montanha passando atrás.
            const DecoratedBox(
              decoration: BoxDecoration(gradient: LinearGradient(colors: [Color(0xD90B1220), Color(0x990B1220), Color(0x000B1220)], stops: [0, 0.28, 0.5])),
            ),
            const Positioned(
              left: 28,
              top: 30,
              child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                Text('O que vamos criar hoje?', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, color: Colors.white)),
                SizedBox(height: 4),
                Text('Seus jogos ficam aqui embaixo.', style: TextStyle(fontSize: 13, color: Color(0xCCE8ECFF))),
              ]),
            ),
          ]),
        ),
      _titulo('Projetos', [
        SizedBox(
          width: 220,
          child: TextField(
            key: const ValueKey('filtro-projetos'),
            style: const TextStyle(fontSize: 13),
            decoration: decoracaoCampo().copyWith(
              hintText: 'Procurar',
              prefixIcon: Icon(Icons.search, size: 17, color: Cores.fraco),
              prefixIconConstraints: const BoxConstraints(minWidth: 32),
            ),
            onChanged: (t) => setState(() => filtro = t),
          ),
        ),
        Botao(porNome ? 'Por nome' : 'Mais recentes', key: const ValueKey('ordem-projetos'), onPressed: () => setState(() => porNome = !porNome)),
        Botao('Abrir pasta…', onPressed: _abrir),
        Botao('Novo projeto', key: const ValueKey('novo-projeto'), destaque: true, onPressed: () => setState(() => pagina = 'novo')),
      ]),
      Expanded(
        child: lista.isEmpty
            ? Center(
                child: Text(recentes.isEmpty ? 'Seus projetos aparecem aqui.' : 'Nenhum projeto com esse nome.',
                    style: TextStyle(fontSize: 13, color: Cores.fraco)))
            : GridView.extent(
                padding: const EdgeInsets.fromLTRB(28, 4, 28, 28),
                maxCrossAxisExtent: 290,
                mainAxisSpacing: 16,
                crossAxisSpacing: 16,
                childAspectRatio: 1.28,
                children: [for (final r in lista) _cartao(r)],
              ),
      ),
    ]);
  }

  @override
  Widget build(BuildContext context) {
    final config = widget.config.where((p) => p.id == pagina).firstOrNull;
    return Scaffold(
      body: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          width: 208,
          color: Cores.painel,
          padding: const EdgeInsets.fromLTRB(12, 20, 12, 12),
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 0, 20),
              child: Row(children: [
                const Passaro(largura: 46),
                const SizedBox(width: 10),
                Text('Veyra', style: TextStyle(fontSize: 24, fontWeight: FontWeight.w800, letterSpacing: -0.5, color: Cores.texto)),
              ]),
            ),
            _item('projetos', Icons.grid_view_rounded, 'Projetos'),
            _item('novo', Icons.add_box_outlined, 'Criar novo'),
            const SizedBox(height: 14),
            for (final p in widget.config) _item(p.id, p.icone, p.nome),
            const Spacer(),
            _item('sair', Icons.logout, 'Sair', acao: widget.aoSair),
          ]),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (erro != null)
              Container(
                color: Cores.erro.withValues(alpha: 0.16),
                padding: const EdgeInsets.fromLTRB(28, 8, 12, 8),
                child: Row(children: [
                  Expanded(child: Text(erro!, maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                  BotaoIcone(Icons.close, dica: 'Fechar', onPressed: () => setState(() => erro = null)),
                ]),
              ),
            Expanded(
              child: config != null
                  ? SingleChildScrollView(
                      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                        _titulo(config.nome),
                        Padding(
                          padding: const EdgeInsets.fromLTRB(28, 0, 28, 28),
                          child: ConstrainedBox(constraints: const BoxConstraints(maxWidth: 600), child: config.conteudo(context)),
                        ),
                      ]),
                    )
                  : pagina == 'novo'
                      ? PaginaNovo(titulo: _titulo('Criar novo'), editor: widget.editor, aoCriar: widget.aoAbrir)
                      : _projetos(),
            ),
          ]),
        ),
      ]),
    );
  }
}

/// Escolher o começo, o nome, a pasta e como o jogo desenha.
class PaginaNovo extends StatefulWidget {
  const PaginaNovo({super.key, required this.titulo, required this.editor, required this.aoCriar});
  final Widget titulo;
  final EditorNativo editor;
  final VoidCallback aoCriar;
  @override
  State<PaginaNovo> createState() => _PaginaNovoState();
}

class _PaginaNovoState extends State<PaginaNovo> {
  final _nome = TextEditingController(text: 'Meu jogo');
  ModeloProjeto _m = modelosDeProjeto.first;
  String _renderer = 'auto';
  bool _emPe = false, _criando = false;
  String? _pai, _erro;

  @override
  void initState() {
    super.initState();
    try {
      // A pasta onde ficou o último projeto é o melhor palpite para o próximo.
      final r = widget.editor.recentes().where((r) => r.existe).firstOrNull;
      if (r != null) _pai = Directory(r.caminho).parent.path;
    } on ErroEditor {
      // sem lista: a pessoa escolhe a pasta
    }
  }

  @override
  void dispose() {
    _nome.dispose();
    super.dispose();
  }

  void _escolherModelo(ModeloProjeto m) => setState(() {
        final padrao = {'Meu jogo', for (final x in modelosDeProjeto) x.nome};
        if (padrao.contains(_nome.text)) _nome.text = m.id == 'exemplo' ? m.nome : 'Meu jogo';
        _m = m;
        _erro = null;
      });

  Future<void> _criar() async {
    if (_criando || _pai == null || _nome.text.trim().isEmpty) return;
    setState(() => _criando = true);
    String? e;
    try {
      await criarDeModelo(widget.editor, _pai!, _nome.text.trim(), _m, vertical: _emPe && _m.emPe, renderer: _renderer);
    } on ErroEditor catch (x) {
      e = x.mensagem;
    } on FileSystemException catch (x) {
      e = 'Não foi possível gravar: ${x.message}';
    }
    if (!mounted) return;
    setState(() {
      _criando = false;
      _erro = e;
    });
    if (e == null) widget.aoCriar();
  }

  static const _icones = {
    'vazio': Icons.crop_square,
    'cima': Icons.explore_outlined,
    'plataforma': Icons.stairs_outlined,
    'mundo': Icons.public,
    'exemplo': Icons.forest_outlined,
  };

  Widget _modelo(ModeloProjeto m) {
    final ativo = m == _m;
    return InkWell(
      key: ValueKey('modelo-${m.id}'),
      borderRadius: BorderRadius.circular(10),
      onTap: () => _escolherModelo(m),
      child: Container(
        padding: const EdgeInsets.all(14),
        decoration: BoxDecoration(
          color: ativo ? Cores.selecao : Cores.painel,
          borderRadius: BorderRadius.circular(10),
          border: Border.all(color: ativo ? Cores.acento : Cores.linha, width: ativo ? 2 : 1),
        ),
        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          Icon(_icones[m.id], size: 26, color: ativo ? Cores.acento : Cores.fraco),
          const Spacer(),
          Text(m.nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w700)),
          const SizedBox(height: 3),
          Text(m.detalhe, maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, height: 1.3, color: Cores.fraco)),
        ]),
      ),
    );
  }

  Widget _campo(String nome, Widget filho) => Padding(
        padding: const EdgeInsets.only(bottom: 14),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(nome, style: TextStyle(fontSize: 12, color: Cores.fraco)),
          const SizedBox(height: 5),
          filho,
        ]),
      );

  Widget _ficha() {
    final sep = (_pai ?? '').contains('\\') ? '\\' : '/';
    final pronto = _pai != null && _nome.text.trim().isNotEmpty && !_criando;
    return Container(
      width: 320,
      color: Cores.painel,
      child: SingleChildScrollView(
        padding: const EdgeInsets.all(22),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Text(_m.nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w800)),
          const SizedBox(height: 16),
          _campo(
            'Nome',
            TextField(
              key: const ValueKey('nome-projeto'),
              controller: _nome,
              style: const TextStyle(fontSize: 13),
              decoration: decoracaoCampo(),
              onChanged: (_) => setState(() => _erro = null),
              onSubmitted: (_) => _criar(),
            ),
          ),
          _campo(
            'Pasta',
            Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Text(_pai == null ? 'Escolha onde guardar.' : '$_pai$sep${_nome.text.trim()}',
                  maxLines: 3, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: _pai == null ? Cores.fraco : Cores.texto)),
              const SizedBox(height: 6),
              Botao(_pai == null ? 'Escolher pasta…' : 'Trocar pasta…', onPressed: () async {
                final p = await escolherPasta('Usar esta pasta');
                if (p != null && mounted) setState(() => _pai = p);
              }),
            ]),
          ),
          if (_m.emPe)
            _campo(
              'Tela',
              Wrap(spacing: 4, runSpacing: 4, children: [
                Botao('Deitada', key: const ValueKey('tela-deitada'), ativo: !_emPe, onPressed: () => setState(() => _emPe = false)),
                Botao('Em pé', key: const ValueKey('tela-em-pe'), ativo: _emPe, onPressed: () => setState(() => _emPe = true)),
              ]),
            ),
          _campo('Renderer', EscolhaRenderer(valor: _renderer, aoEscolher: (r) => setState(() => _renderer = r))),
          if (_erro != null)
            Padding(padding: const EdgeInsets.only(bottom: 10), child: Text(_erro!, style: TextStyle(fontSize: 12, color: Cores.erro))),
          Botao(_criando ? 'Criando…' : 'Criar projeto', key: const ValueKey('criar-projeto'), destaque: true, onPressed: pronto ? _criar : null),
        ]),
      ),
    );
  }

  @override
  Widget build(BuildContext context) => Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            widget.titulo,
            Expanded(
              child: GridView.extent(
                padding: const EdgeInsets.fromLTRB(28, 4, 28, 28),
                maxCrossAxisExtent: 240,
                mainAxisSpacing: 14,
                crossAxisSpacing: 14,
                childAspectRatio: 1.35,
                children: [for (final m in modelosDeProjeto) _modelo(m)],
              ),
            ),
          ]),
        ),
        _ficha(),
      ]);
}

/// Cria o projeto e põe nele o começo escolhido (imagens e sons vêm de dentro do editor).
Future<void> criarDeModelo(EditorNativo ed, String pai, String nome, ModeloProjeto m, {bool vertical = false, String renderer = 'auto'}) async {
  final dados = {for (final a in m.arquivos.keys) a: await rootBundle.load('exemplo/$a')};
  final textos = m.textos(vertical);
  ed.projetoCriar(pai, nome);
  if (textos.isNotEmpty) {
    final raiz = ed.projetoTexto(1);
    ed.projetoFechar();
    for (final t in textos.entries) {
      File('$raiz/${t.key}')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(t.value);
    }
    for (final a in m.arquivos.entries) {
      final d = dados[a.key]!;
      File('$raiz/assets/${a.value}/${a.key}')
        ..parent.createSync(recursive: true)
        ..writeAsBytesSync(d.buffer.asUint8List(d.offsetInBytes, d.lengthInBytes));
    }
    ed.projetoAbrir(raiz);
  }
  if (renderer != 'auto') {
    definirRenderer(ed, renderer);
    ed.salvar();
  }
}

Future<void> criarExemplo(EditorNativo ed, String pai, String nome) =>
    criarDeModelo(ed, pai, nome, modelosDeProjeto.firstWhere((m) => m.id == 'exemplo'));
