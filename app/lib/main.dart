// Editor desktop. Aqui só há apresentação, gestos e campos. Estado, validação, prévia e exportação são do Rust
// (editor-ffi); o Play exporta o pacote e abre o player nativo numa janela separada.
import 'dart:async';
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;
import 'dart:ui' show AppExitResponse;

import 'package:file_selector/file_selector.dart';
import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/scheduler.dart';
import 'package:flutter/services.dart';

import 'aparencia.dart';
import 'avancado.dart';
import 'camadas.dart';
import 'painel_camadas.dart';
import 'para_veyra.dart';
import 'blocos.dart' show Bloco, avisoDaCena, doElemento, fraseCurta, soltarElemento, particulasProntas, ehDeBlocos, gravarBlocos, novoBloco, lerBlocos;
import 'campos.dart';
import 'codigo.dart';
import 'configuracoes.dart';
import 'conversas.dart';
import 'contorno.dart';
import 'dados_do_app.dart';
import 'editor_blocos.dart';
import 'editor_ui.dart';
import 'erros_jogo.dart';
import 'exportar.dart';
import 'ffi.dart';
import 'forms_jogo.dart';
import 'painel_linguas.dart';
import 'painel_rankings.dart';
import 'rankings.dart';
import 'inspetor.dart';
import 'interface.dart';
import 'hitbox.dart';
import 'json_curto.dart';
import 'luz.dart';
import 'mapa.dart';
import 'pintar.dart';
import 'prontos.dart';
import 'paineis.dart';
import 'paisagem.dart';
import 'tela_controles.dart';
import 'tela_inicial.dart';
import 'nivel.dart';
import 'tema.dart';
import 'tema_blocos.dart';
import 'ui_modelo.dart' show Json, ModeloUi, arrumarNome, imagemPronta, numero;
import 'vista.dart';
import 'viewport.dart';

void main() => runApp(const EditorApp());

/// Arquivo da lista de projetos recentes (por usuário).
String arquivoRecentesPadrao() {
  final sep = Platform.pathSeparator;
  final base = Platform.isWindows
      ? (Platform.environment['APPDATA'] ?? '.')
      : (Platform.environment['XDG_CONFIG_HOME'] ?? '${Platform.environment['HOME'] ?? '.'}/.config');
  return '$base${sep}MotorEditor${sep}recentes.json';
}

class EditorApp extends StatelessWidget {
  const EditorApp({super.key, this.arquivoRecentes, this.caminhoBiblioteca});

  /// Só para testes.
  final String? arquivoRecentes;
  final String? caminhoBiblioteca;
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<Paleta>(
        valueListenable: temaAtual,
        builder: (_, __, ___) => MaterialApp(
          title: 'Veyra',
          debugShowCheckedModeBanner: false,
          theme: temaEditor(),
          builder: (_, child) => Escala(child: child!),
          home: AppRaiz(arquivoRecentes: arquivoRecentes, caminhoBiblioteca: caminhoBiblioteca),
        ),
      );
}

/// O tema escolhido fica ao lado da lista de recentes.
String arquivoTema(String recentes) => '${File(recentes).parent.path}${Platform.pathSeparator}tema.txt';

/// Alterna entre a tela inicial e o editor de um projeto. Um handle Rust por sessão: o da tela inicial recebe o
/// projeto e passa para o editor, que o libera ao fechar.
class AppRaiz extends StatefulWidget {
  const AppRaiz({super.key, this.arquivoRecentes, this.caminhoBiblioteca});
  final String? arquivoRecentes;
  final String? caminhoBiblioteca;
  @override
  State<AppRaiz> createState() => _AppRaizState();
}

class _AppRaizState extends State<AppRaiz> {
  late EditorNativo ed;
  bool emEdicao = false;

  String get _recentes => widget.arquivoRecentes ?? arquivoRecentesPadrao();

  @override
  void initState() {
    super.initState();
    ed = EditorNativo.abrirBiblioteca(caminho: widget.caminhoBiblioteca);
    ed.recentesConfig(_recentes);
    carregarTema(arquivoTema(_recentes));
    carregarTemaBlocos('${File(_recentes).parent.path}${Platform.pathSeparator}blocos.json');
    final a = Arrumacao.ler('${File(_recentes).parent.path}${Platform.pathSeparator}layout.json');
    escalaEscolhida.value = a.escala;
    animacoes.value = a.animar;
    if (a.completo != null) modoCompleto.value = a.completo!;
    guardarNivel = () => _lembrar((_) {});
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted) trocarTema(temaAtual.value);
    });
  }

  /// O tamanho da interface mora na arrumação, junto do resto que o editor lembra.
  void _lembrar(void Function(Arrumacao) f) {
    final arq = '${File(_recentes).parent.path}${Platform.pathSeparator}layout.json';
    final a = Arrumacao.ler(arq);
    f(a);
    a.gravar(arq);
    escalaEscolhida.value = a.escala;
    animacoes.value = a.animar;
  }

  void _voltar() {
    final novo = ed.novoEditor();
    novo.recentesConfig(_recentes);
    setState(() {
      ed = novo;
      emEdicao = false;
    });
  }

  @override
  Widget build(BuildContext context) => Abertura(child: _tela());

  Widget _tela() => emEdicao
      ? TelaEditor(key: ObjectKey(ed), editor: ed, aoFechar: _voltar, arquivoTema: arquivoTema(_recentes))
      : TelaInicial(
          key: ObjectKey(ed),
          editor: ed,
          aoAbrir: () => setState(() => emEdicao = true),
          aoSair: () => exit(0),
          config: [
            paginaAparencia(aoTema: (p) => trocarTema(p, arquivo: arquivoTema(_recentes)), aoEscala: (v) => _lembrar((a) => a.escala = v), aoAnimar: (v) => _lembrar((a) => a.animar = v)),
            paginaBlocos,
          ],
        );
}

class _ItemMenu<T> {
  const _ItemMenu(T this.valor, this.rotulo, {this.ativo = true, this.icone, this.atalho});

  /// Título de um grupo de itens (não clica).
  const _ItemMenu.secao(this.rotulo)
      : valor = null,
        ativo = false,
        icone = null,
        atalho = null;
  final T? valor;
  final String rotulo;
  final bool ativo;
  final IconData? icone;
  final String? atalho;
  double get altura => valor == null ? 26 : 34;
}

/// Ícone de cada componente (inspetor, hierarquia e janela "Adicionar recurso").
const _iconesComponente = <String, IconData>{
  'Body': Icons.sports_soccer,
  'Controller': Icons.gamepad_outlined,
  'Etiquetas': Icons.label_outline,
  'Animacao': Icons.movie_outlined,
  'Script': Icons.code,
  'IA': Icons.psychology_outlined,
  'Coletavel': Icons.paid_outlined,
  'vida': Icons.favorite_outline,
  'Tiles': Icons.grid_on,
  'Prop': Icons.park_outlined,
  'Texto': Icons.title,
  'Luz': Icons.lightbulb_outline,
  'Armas': Icons.gavel,
  'Falar': Icons.forum_outlined,
  'Ritmo': Icons.slow_motion_video,
};

enum _Escolha { salvar, descartar, cancelar }

enum _EscolhaPlay { salvar, semSalvar, cancelar }

/// Play com alterações pendentes: o jogo roda a cena como está no editor; salvar antes é opcional.
class _DialogoPlay extends StatelessWidget {
  const _DialogoPlay({required this.cena});
  final String cena;
  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Alterações não salvas', style: tituloDialogo()),
            const SizedBox(height: 10),
            Text(
              'A cena “$cena” tem alterações que ainda não foram gravadas.\n'
              'O Play roda a cena como está agora no editor. Salvar antes?',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop(_EscolhaPlay.cancelar)),
              const SizedBox(width: 6),
              Botao('Executar sem salvar', onPressed: () => Navigator.of(context).pop(_EscolhaPlay.semSalvar)),
              const SizedBox(width: 6),
              Botao('Salvar e executar', destaque: true, onPressed: () => Navigator.of(context).pop(_EscolhaPlay.salvar)),
            ]),
          ]),
        ),
      );
}

/// Pede um nome (nova cena, renomear).
/// Escolha de arquivo PNG do computador (trocável nos testes).
Future<String?> Function() escolherPng = () async {
  final f = await openFile(
    acceptedTypeGroups: const [XTypeGroup(label: 'PNG', extensions: ['png'])],
    confirmButtonText: 'Importar',
  );
  return f?.path;
};

/// Lista os PNGs de `assets/` do projeto. Devolve o caminho escolhido, '' para "importar um PNG novo" ou null (cancelou).
class _DialogoSprite extends StatelessWidget {
  const _DialogoSprite({required this.assets});
  final List<String> assets;
  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 420,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Escolher sprite', style: tituloDialogo()),
            const SizedBox(height: 10),
            if (assets.isEmpty)
              Text('Nenhum PNG em assets/ ainda. Importe um.', style: letra(11.5, Cores.fraco))
            else
              ConstrainedBox(
                constraints: const BoxConstraints(maxHeight: 260),
                child: ListView(shrinkWrap: true, children: [
                  for (final a in assets)
                    GestureDetector(
                      key: ValueKey('asset-$a'),
                      behavior: HitTestBehavior.opaque,
                      onTap: () => Navigator.of(context).pop(a),
                      child: MouseRegion(
                        cursor: SystemMouseCursors.click,
                        child: Container(
                          height: 28,
                          alignment: Alignment.centerLeft,
                          padding: const EdgeInsets.symmetric(horizontal: 8),
                          decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
                          child: Text(a, style: letra(12, Cores.texto)),
                        ),
                      ),
                    ),
                ]),
              ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 6),
              Botao('Importar PNG…', destaque: true, onPressed: () => Navigator.of(context).pop('')),
            ]),
          ]),
        ),
      );
}

class _DialogoNome extends StatefulWidget {
  const _DialogoNome({required this.titulo, required this.inicial, this.dica, this.nota});
  final String? dica, nota;
  final String titulo;
  final String inicial;
  @override
  State<_DialogoNome> createState() => _DialogoNomeState();
}

class _DialogoNomeState extends State<_DialogoNome> {
  late final TextEditingController _c = TextEditingController(text: widget.inicial);
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() => Navigator.of(context).pop(_c.text.trim());

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 380,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.titulo, style: tituloDialogo()),
            const SizedBox(height: 10),
            TextField(
              controller: _c,
              autofocus: true,
              style: letra(12.5, Cores.texto),
              decoration: decoracaoCampo().copyWith(hintText: widget.dica ?? 'nome-da-cena'),
              onSubmitted: (_) => _ok(),
            ),
            const SizedBox(height: 6),
            Text(widget.nota ?? 'Vira o arquivo cenas/<nome>.json', style: letra(11.5, Cores.fraco)),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 6),
              Botao('OK', destaque: true, onPressed: _ok),
            ]),
          ]),
        ),
      );
}

class _DialogoConfirmar extends StatelessWidget {
  const _DialogoConfirmar({required this.titulo, required this.texto, required this.rotuloOk});
  final String titulo, texto, rotuloOk;
  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(titulo, style: tituloDialogo()),
            const SizedBox(height: 10),
            Text(texto, style: const TextStyle(fontSize: 13)),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop(false)),
              const SizedBox(width: 6),
              Botao(rotuloOk, destaque: true, onPressed: () => Navigator.of(context).pop(true)),
            ]),
          ]),
        ),
      );
}

/// Aviso de alterações pendentes: salvar, descartar ou cancelar a ação.
class _DialogoNaoSalvo extends StatelessWidget {
  const _DialogoNaoSalvo({required this.acao, required this.arquivo, this.texto});
  final String? texto;
  final String acao;
  final String? arquivo;
  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 400,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('Alterações não salvas', style: tituloDialogo()),
            const SizedBox(height: 10),
            Text(
              texto ??
                  'A cena${arquivo == null ? '' : ' “$arquivo”'} tem alterações que ainda não foram gravadas.\n'
                      'O que fazer antes de $acao?',
              style: const TextStyle(fontSize: 13),
            ),
            const SizedBox(height: 16),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop(_Escolha.cancelar)),
              const SizedBox(width: 6),
              Botao('Descartar', onPressed: () => Navigator.of(context).pop(_Escolha.descartar)),
              const SizedBox(width: 6),
              Botao('Salvar', destaque: true, onPressed: () => Navigator.of(context).pop(_Escolha.salvar)),
            ]),
          ]),
        ),
      );
}

class TelaEditor extends StatefulWidget {
  const TelaEditor({super.key, this.editor, this.aoFechar, this.arquivoTema});

  /// Onde guardar o tema escolhido (nulo: não guarda).
  final String? arquivoTema;

  /// Chamado quando o usuário fecha o projeto (já confirmadas as alterações pendentes).
  final VoidCallback? aoFechar;

  /// Para testes de widget; no app fica nulo e a biblioteca nativa é aberta.
  final EditorNativo? editor;
  @override
  State<TelaEditor> createState() => _TelaEditorState();
}

class _TelaEditorState extends State<TelaEditor> with TickerProviderStateMixin {
  late EditorNativo ed;
  double telaW = larguraBase, telaH = alturaBase;

  /// Cena da última leitura de [_lerTela]; `null` = ler de novo.
  String? _telaDaCena;
  Quadro? quadro;
  List<String> nomes = [];

  /// Linhas da árvore (índice no quadro + profundidade), na ordem de exibição. Só apresentação: quem decide o
  /// Pai, os ciclos e a posição é o `editor-core`.
  List<({int i, int nivel, String? pasta})> linhas = [];
  /// Busca da hierarquia (`null` = fechada) e seções recolhidas do inspetor.
  String busca = '';
  List<int> pais = [];
  /// Fundo da cena, textos do mapa por objeto e as variáveis que aparecem neles.
  Object? camadas;

  /// O que cada objeto tem em `Camada`, a camada em que ele está de fato (os filhos seguem o pai) e as trancadas.
  final Map<int, String> _camadaPropria = {};
  Map<int, String> camadaDe = {};
  final Set<String> camadasTravadas = {};
  final Map<int, Json> textos = {};
  Json varsDoJogo = const {};

  /// Pastas da lista de objetos (`estado.editor.pastas`): nome → objetos raiz.
  final Map<String, Set<int>> pastas = {};
  final Set<String> pastasAbertas = {};

  /// Ids recolhidos na árvore (só apresentação) e ids que têm filhos.
  final Set<int> recolhidos = {};
  final Set<int> comFilhos = {};
  /// Sprites das entidades (lidos do Rust a cada atualização estrutural) e as imagens já decodificadas.
  final Map<int, InfoSprite> sprites = {};
  final Map<int, MapaTiles> mapas = {};
  final Map<int, InfoSprite> decor = {};
  final Map<int, Json> aparencias = {}, contornos = {}, corpos = {}, neons = {}, luzes = {};
  Json? luzDaCena;

  /// O escuro da cena aparece no editor (só apresentação).
  bool verEscuro = true;
  bool verCorpos = false;
  bool porY = false, verDecoracao = false;

  /// Pintura do mapa: id do mapa, `Tiles` em edição, item da paleta (0 = borracha), balde e a última célula do traço.
  int? pintando;
  Map<String, dynamic>? _tiles;
  int pincel = 1;
  bool comBalde = false;
  (int, int)? _traco;
  bool get _pintura => pintando != null && sel == pintando && !previa && mapas.containsKey(pintando) && _tiles != null;
  final Map<String, ui.Image> imagens = {};
  final Set<String> _lendo = {};
  String _raizImagens = '';
  int? sel;
  Offset? _direito; // onde o botão direito desceu (para saber se foi clique ou arrasto)
  /// Outros objetos selecionados além de `sel` (seleção múltipla). Só apresentação: as operações em grupo passam
  /// pelo mesmo `editor-core`, agrupadas numa única entrada de histórico.
  final Set<int> extras = {};
  bool _marquee = false;

  /// Objetos com cadeado: o clique no mapa passa por eles e pelos filhos (fica em `estado.editor`, que o player ignora).
  final Set<int> travados = {};
  Offset _caixaIni = Offset.zero;
  Rect? caixaSel;
  Offset _ancora = Offset.zero;
  final Map<int, Offset> _inicio = {};
  Propriedades? prop;
  bool previa = false;
  bool tocando = false;
  String status = 'Pronto.';
  bool statusErro = false;
  String? arquivo;
  List<Cena> cenas = [];
  String? cenaSel;

  final VistaViewport vp = VistaViewport();
  Size _caixa = Size.zero;
  bool _enquadrado = false;
  Offset? cursor;
  bool _panning = false;

  /// Onde o botão desceu, enquanto ainda pode ser só um clique; e onde foi o último clique.
  Offset? _cliqueEm, _ultimoClique;
  bool _arrastando = false;

  late final Ticker _ticker;
  late final Ticker _tickZoom;
  Duration _ultimoZoom = Duration.zero;
  Duration _ultimo = Duration.zero;
  Process? _jogo;
  ErrosJogo errosJogo = ErrosJogo.vazio;
  bool _playJaRodou = false;
  Timer? _lerErros;
  final FocusNode _focoVp = FocusNode();
  late final AppLifecycleListener _ciclo;
  bool hudPlay = false;
  late final Arrumacao arr;
  bool _arrastandoBarra = false;

  /// Cenas abertas em abas (só apresentação; o documento em edição é sempre a cena atual).
  final List<String> cenasAbertas = [];

  /// Painel da esquerda: objetos (false) ou arquivos (true).
  bool abaArquivos = false;

  /// No lugar dos objetos, as camadas (só no mapa).
  bool abaCamadas = false;

  /// Modo UI ligado: a janela inteira vira o editor de interface.
  bool modoUI = false;
  final VistaViewport vpUi = VistaViewport();

  /// Scripts abertos em abas; `aba` nulo = a cena.
  final List<ScriptAberto> abertos = [];
  String? aba;

  /// Ícone de cada objeto na hierarquia, pelo que ele tem.
  final Map<int, IconData> icones = {};

  /// Script de cada objeto (nome do arquivo, sem a pasta).
  final Map<int, String> scriptsDe = {};

  String? get _arquivoArrumacao => widget.arquivoTema == null
      ? null
      : '${File(widget.arquivoTema!).parent.path}${Platform.pathSeparator}layout.json';

  @override
  void initState() {
    super.initState();
    ed = widget.editor ?? EditorNativo.abrirBiblioteca();
    arr = Arrumacao.ler(_arquivoArrumacao);
    _ticker = createTicker(_tick);
    _tickZoom = createTicker(_tickDoZoom);
    _ciclo = AppLifecycleListener(onExitRequested: _aoSair);
    if (ed.projetoAtivo) {
      arquivo = ed.projetoTexto(3);
      _recarregarCenas();
    }
    _atualizar(nomesTambem: true);
  }

  @override
  void dispose() {
    _lerErros?.cancel();
    _mandar?.cancel();
    _jogo?.kill();
    for (final a in abertos) {
      a.controle.dispose();
    }
    for (final i in imagens.values) {
      i.dispose();
    }
    _ticker.dispose();
    _tickZoom.dispose();
    _ciclo.dispose();
    _focoVp.dispose();
    ed.liberar();
    super.dispose();
  }

  // ---------- estado ----------

  void _msg(String t, {bool erro = false}) {
    status = t;
    statusErro = erro;
    if (mounted) setState(() {});
  }

  /// Tamanho da tela do jogo (deitada ou em pé): vale o da cena inicial, seja qual for a cena aberta.
  void _lerTela() {
    final cena = ed.projetoAtivo ? '${ed.projetoTexto(1)}/${ed.cenaAtual}' : '';
    // Fora da cena inicial a tela vem do disco e não muda enquanto a cena é a mesma.
    if (ed.projetoAtivo && ed.cenaAtual != ed.projetoTexto(2) && cena == _telaDaCena) return;
    _telaDaCena = cena;
    Object? tela;
    try {
      tela = jsonDecode(ed.telaDoJogoJson());
    } on ErroEditor {
      tela = null;
    }
    final t = tamanhoDaTela(tela);
    if (t.width == telaW && t.height == telaH) return;
    telaW = t.width;
    telaH = t.height;
    _enquadrado = false;
  }

  void _atualizar({bool nomesTambem = false}) {
    if (pintando != null && sel != pintando) {
      pintando = null;
      _tiles = null;
    }
    try {
      quadro = previa ? ed.itensPrevia() : ed.itensDocumento();
      if (nomesTambem && !previa) {
        nomes = ed.nomesDocumento();
        _lerTela();
        if (!_arrastando) _lerCadeados(); // as pastas mudam a lista
        _montarArvore();
        _lerSprites();
        _lerIcones();
      }
      if (!previa && quadro != null) {
        final q = quadro!;
        final vivos = {for (var i = 0; i < q.n; i++) q.id(i)};
        extras.removeWhere((x) => !vivos.contains(x));
      }
      // Desfazer/refazer também mudam o mapa em pintura.
      if (nomesTambem && pintando != null && !previa && _traco == null) {
        _tiles = mapas.containsKey(pintando) ? _lerTiles(pintando!) : null;
        final n = (_tiles?['paleta'] as List?)?.length ?? 0;
        if (pincel > n) pincel = n;
      }
      final s = sel;
      prop = (s != null && !previa) ? ed.propriedades(s) : null;
    } on ErroEditor catch (e) {
      sel = null;
      prop = null;
      _msg(e.mensagem, erro: true);
    }
    _agendarAoVivo();
    if (mounted) setState(() {});
  }

  void _montarArvore() {
    final q = quadro;
    final n = q == null ? 0 : q.n.clamp(0, nomes.length);
    final indice = <int, int>{for (var i = 0; i < n; i++) q!.id(i): i};
    pais = [for (var i = 0; i < n; i++) ed.pai(q!.id(i))];
    final filhos = <int, List<int>>{};
    final raizes = <int>[];
    for (var i = 0; i < n; i++) {
      final p = pais[i];
      if (p != 0 && indice.containsKey(p)) {
        (filhos[p] ??= []).add(i);
      } else {
        raizes.add(i);
      }
    }
    final r = <({int i, int nivel, String? pasta})>[];
    comFilhos
      ..clear()
      ..addAll(filhos.keys);
    recolhidos.retainAll(comFilhos);
    void visita(int i, int nivel, String? pasta) {
      r.add((i: i, nivel: nivel, pasta: pasta));
      if (recolhidos.contains(q!.id(i))) return;
      for (final f in filhos[q.id(i)] ?? const <int>[]) {
        if (nivel < 64) visita(f, nivel + 1, pasta);
      }
    }

    for (final p in pastas.entries) {
      if (!pastasAbertas.contains(p.key)) continue;
      for (final i in raizes) {
        if (p.value.contains(q!.id(i))) visita(i, 1, p.key);
      }
    }
    for (final i in raizes) {
      if (_pastaDe(q!.id(i)) == null) visita(i, 0, null);
    }
    linhas = r;
  }

  void _lerIcones() {
    icones.clear();
    scriptsDe.clear();
    final q = quadro;
    if (q == null) return;
    for (var i = 0; i < q.n; i++) {
      final id = q.id(i);
      Map<String, dynamic> c;
      try {
        c = _objetoJson(ed.componentesJson(id));
      } on ErroEditor {
        c = <String, dynamic>{};
      }
      final script = _arquivoDoScript(c['Script']);
      if (script != null) scriptsDe[id] = script;
      final etiquetas = c['Etiquetas'];
      final body = c['Body'];
      icones[id] = (etiquetas is List && etiquetas.contains('jogador'))
          ? Icons.person
          : c.containsKey('IA')
              ? Icons.pest_control
              : c.containsKey('Coletavel')
                  ? Icons.paid_outlined
                  : (body is Map && body['sensor'] == true)
                      ? Icons.sensors
                      : sprites.containsKey(id)
                          ? Icons.image_outlined
                          : Icons.crop_square;
    }
  }

  Set<int> get _todos => {if (sel != null) sel!, ...extras};

  bool get _mod => HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isShiftPressed;

  /// Ctrl/Shift+clique: entra ou sai da seleção. O último adicionado vira o principal (o do inspetor).
  void _alternarSel(int id) {
    if (id == sel) {
      sel = extras.isEmpty ? null : extras.last;
      if (sel != null) extras.remove(sel);
    } else if (!extras.remove(id)) {
      if (sel != null) extras.add(sel!);
      sel = id;
    }
  }

  /// Objetos que o grupo realmente opera: os selecionados sem nenhum ancestral também selecionado
  /// (um pai já leva os descendentes).
  List<int> _raizesSel() {
    // Os conjuntos são montados uma vez só: com centenas de selecionados, remontar por par travava o editor.
    final marca = _todos;
    final pai = _mapaPais();
    return [
      for (final id in marca)
        if (!_temAncestral(id, pai, marca.contains)) id
    ];
  }

  Map<int, int> _mapaPais() {
    final q = quadro;
    return {if (q != null) for (var i = 0; i < pais.length && i < q.n; i++) q.id(i): pais[i]};
  }

  bool _temAncestral(int id, Map<int, int> pai, bool Function(int) serve) {
    var x = pai[id] ?? 0;
    for (var k = 0; x != 0 && k < 64; k++) {
      if (serve(x)) return true;
      x = pai[x] ?? 0;
    }
    return false;
  }

  void _grupo(void Function() f, {bool nomesTambem = false}) {
    _tentar(() {
      ed.iniciarHistorico();
      try {
        f();
      } finally {
        ed.concluirHistorico();
      }
    }, nomesTambem: nomesTambem);
  }

  bool _camadaEscondida(String? c) => c != null && camadas is List && (camadas as List).any((x) => x is Map && x['id'] == c && x['ativa'] == false);

  bool _trancado(int id) {
    if (camadasTravadas.contains(camadaDe[id] ?? mundo) || _camadaEscondida(camadaDe[id])) return true;
    if (travados.isEmpty) return false;
    for (var x = id; x != 0; x = ed.pai(x)) {
      if (travados.contains(x)) return true;
    }
    return false;
  }

  /// Tudo o que está sob o ponto e se pode escolher, a começar pelo que o clique escolhe: o que está à frente, mas um filho
  /// ganha do pai que o tapa.
  List<int> _sob(Offset p) {
    final q = quadro;
    if (q == null) return const [];
    final achados = <int>[];
    final ordem = camadaDe.isEmpty ? const <String?>[null] : [for (final c in ordemVisual(lerCamadas(camadas))) c == mundo ? null : c];
    for (final c in ordem) {
      for (var i = q.n - 1; i >= 0; i--) {
        final id = q.id(i);
        if (camadaDe[id] == c && Rect.fromLTWH(q.x(i), q.y(i), q.w(i), q.h(i)).contains(p) && !_trancado(id)) achados.add(id);
      }
    }
    final pai = {for (var i = 0; i < pais.length && i < q.n; i++) q.id(i): pais[i]};
    bool dentroDe(int id, int de) {
      var x = pai[id] ?? 0;
      for (var k = 0; x != 0 && k < 64; k++) {
        if (x == de) return true;
        x = pai[x] ?? 0;
      }
      return false;
    }

    final saida = <int>[];
    for (final id in achados) {
      // Entra antes do primeiro antepassado que já lá está.
      final onde = saida.indexWhere((s) => dentroDe(id, s));
      saida.insert(onde < 0 ? saida.length : onde, id);
    }
    return saida;
  }

  /// Só há objetos trancados sob o ponto? Diz qual, para o clique não parecer avariado.
  void _avisarTrancado(Offset p) {
    final q = quadro;
    if (q == null) return;
    for (var i = q.n - 1; i >= 0; i--) {
      if (Rect.fromLTWH(q.x(i), q.y(i), q.w(i), q.h(i)).contains(p) && _trancado(q.id(i)) && !decor.containsKey(q.id(i)) && !mapas.containsKey(q.id(i))) {
        return _msg('${_nomeDe(q.id(i))} está trancado: o clique no mapa passa por ele. Destranque no cadeado da lista.');
      }
    }
  }

  /// O objeto do mapa sob o ponto, sem os que têm cadeado.
  int? _escolher(Offset p) => _sob(p).firstOrNull;

  void _lerCadeados() {
    travados.clear();
    pastas.clear();
    camadasTravadas.clear();
    if (previa) return;
    final e = _objetoJson(ed.estadoJson())['editor'];
    final p = e is Map ? e['pastas'] : null;
    if (p is Map) {
      for (final x in p.entries) {
        if (x.value is List) pastas['${x.key}'] = {...(x.value as List).whereType<int>()};
      }
    }
    final l = e is Map ? e['travados'] : null;
    if (l is List) travados.addAll(l.whereType<int>());
    final c = e is Map ? e['camadas_travadas'] : null;
    if (c is List) camadasTravadas.addAll(c.whereType<String>());
  }

  /// Guarda uma chave de `estado.editor` (o player ignora tudo o que está ali).
  void _porNoEditor(String chave, Object? v) {
    final e = _objetoJson(ed.estadoJson())['editor'];
    final m = e is Map ? Json.from(e) : <String, dynamic>{};
    v == null ? m.remove(chave) : m[chave] = v;
    _tentar(() => ed.definirEstado('editor', m.isEmpty ? '' : jsonEncode(m)), nomesTambem: true);
  }

  // ---------- camadas ----------

  void _gravarCamadas(List<Camada> l) => ed.definirEstado('camadas', l.isEmpty ? '' : jsonEncode(l));

  /// Põe o objeto (e os outros escolhidos, se ele é um deles) na camada; [mundo] tira de todas.
  void _porNaCamada(int id, String camada) {
    if (previa) return;
    final quais = _todos.contains(id) ? _todos : {id};
    if (quais.any(mapas.containsKey)) {
      _msg('Mapas de tiles ficam sempre no Mundo.', erro: true);
      return;
    }
    _grupo(() {
      for (final x in quais) {
        final cima = ed.pai(x);
        // Um filho que vai para onde o pai já está não precisa de camada própria.
        final herda = (cima == 0 ? mundo : camadaDe[cima] ?? mundo) == camada;
        if (!herda) {
          ed.definirComponente(x, 'Camada', jsonEncode({'nome': camada == mundo ? '' : camada}));
        } else if (_camadaPropria.containsKey(x)) {
          ed.removerComponente(x, 'Camada');
        }
      }
    }, nomesTambem: true);
  }

  void _travarCamada(String c) {
    final n = {...camadasTravadas}..retainAll({mundo, for (final x in lerCamadas(camadas)) x['id'] as String});
    if (!n.remove(c)) n.add(c);
    _porNoEditor('camadas_travadas', n.isEmpty ? null : n.toList());
  }

  void _renomearCamada(String de, String para) => _grupo(() {
        _gravarCamadas([for (final c in lerCamadas(_camadasDaCena())) c['id'] == de ? {...c, 'id': para} : c]);
        for (final e in _camadaPropria.entries.toList()) {
          if (e.value == de) ed.definirComponente(e.key, 'Camada', jsonEncode({'nome': para}));
        }
        if (camadasTravadas.remove(de)) _porNoEditor('camadas_travadas', [...camadasTravadas, para]);
      }, nomesTambem: true);

  void _apagarCamada(String id) => _grupo(() {
        _gravarCamadas([for (final c in lerCamadas(_camadasDaCena())) if (c['id'] != id) c]);
        for (final e in _camadaPropria.entries.toList()) {
          if (e.value == id) ed.removerComponente(e.key, 'Camada');
        }
      }, nomesTambem: true);

  Object? _camadasDaCena() => _objetoJson(ed.estadoJson())['camadas'];

  Future<void> _imagemNaCamada(String id) async {
    final rel = await _pedirAsset();
    if (rel == null || !mounted || previa) return;
    final t = tamanhoPng('${ed.projetoTexto(1)}/assets/$rel');
    if (t == null) {
      _msg('Não deu para ler o tamanho de $rel.', erro: true);
      return;
    }
    final l = lerCamadas(_camadasDaCena());
    porImagemNaCamada(l.firstWhere((c) => c['id'] == id), rel, largura: t.$1.toDouble(), altura: t.$2.toDouble(), telaW: telaW, telaH: telaH);
    _tentar(() => _gravarCamadas(l), nomesTambem: true);
  }

  Widget _painelCamadas() {
    final q = quadro;
    final objetos = <String, List<int>>{};
    if (q != null && !previa) {
      for (var i = 0; i < q.n && i < nomes.length; i++) {
        final id = q.id(i);
        if (ed.pai(id) == 0 || _camadaPropria.containsKey(id)) (objetos[camadaDe[id] ?? mundo] ??= []).add(id);
      }
    }
    final indice = {if (q != null) for (var i = 0; i < q.n; i++) q.id(i): i};
    return PainelCamadas(
      camadas: lerCamadas(_camadasDaCena()),
      objetos: objetos,
      selecionados: _todos.toSet(),
      travadas: camadasTravadas,
      raiz: ed.projetoAtivo ? ed.projetoTexto(1) : '',
      nomeDe: _nomeDe,
      figuraDe: (id) => indice[id] == null ? const SizedBox() : _figura(q!, indice[id]!),
      aoMudar: (l) => _tentar(() => _gravarCamadas(l), nomesTambem: true),
      aoMover: _porNaCamada,
      aoEscolherObjeto: _selecionarId,
      aoTravar: _travarCamada,
      aoRenomear: _renomearCamada,
      aoApagar: _apagarCamada,
      aoEscolherImagem: _imagemNaCamada,
      habilitado: !previa,
    );
  }

  /// No inspetor e no menu do objeto: em que camada ele está.
  Widget _campoCamada(int s, bool habil) {
    final l = lerCamadas(_camadasDaCena());
    if (l.isEmpty || mapas.containsKey(s)) return const SizedBox();
    final agora = camadaDe[s] ?? mundo;
    return Padding(
      padding: const EdgeInsets.only(bottom: 4),
      child: Row(children: [
        SizedBox(width: DuplaCampos.larguraRotulo, child: Text('Camada', overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
        Expanded(
          child: Builder(
            builder: (c) => GestureDetector(
              key: const ValueKey('objeto-camada'),
              behavior: HitTestBehavior.opaque,
              onTap: habil ? () => _menuCamada(s, _embaixoDe(c)) : null,
              child: Container(
                height: 26,
                padding: const EdgeInsets.only(left: 8, right: 4),
                decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.bordaCampo)),
                child: Row(children: [
                  Icon(agora == mundo ? Icons.public : Icons.layers_outlined, size: 14, color: Cores.fraco),
                  const SizedBox(width: 6),
                  Expanded(child: Text(agora == mundo ? 'Mundo' : agora, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                  Icon(Icons.expand_more, size: 16, color: Cores.fraco),
                ]),
              ),
            ),
          ),
        ),
      ]),
    );
  }

  Future<void> _menuCamada(int id, Offset pos) async {
    final agora = camadaDe[id] ?? mundo;
    final r = await _menuContexto<String>(pos, [
      const _ItemMenu.secao('Mudar de camada'),
      for (final c in ordemVisual(lerCamadas(_camadasDaCena())))
        _ItemMenu(c, c == mundo ? 'Mundo' : c, ativo: c != agora, icone: c == mundo ? Icons.public : Icons.layers_outlined),
      const _ItemMenu('+', 'Nova camada…', icone: Icons.add),
    ]);
    if (r == null || !mounted) return;
    if (r != '+') return _porNaCamada(id, r);
    final n = (await _pedirNome('Nova camada', '', dica: 'frente', nota: 'Nasce logo atrás do Mundo. A ordem muda no painel Camadas.'))?.trim();
    if (n == null || n.isEmpty || !mounted) return;
    final l = lerCamadas(_camadasDaCena());
    if (n == 'Mundo' || n == mundo || l.any((c) => c['id'] == n)) return _msg('Já existe a camada “$n”.', erro: true);
    _tentar(() => _gravarCamadas([...l, {'id': n}]), nomesTambem: true);
    _porNaCamada(id, n);
  }

  // ---------- pastas da lista de objetos ----------

  /// O objeto de cima de tudo (a pasta guarda só ele; os filhos vão junto).
  int _raizDe(int id) {
    var x = id;
    for (var k = 0; k < 64; k++) {
      final p = ed.pai(x);
      if (p == 0) break;
      x = p;
    }
    return x;
  }

  String? _pastaDe(int raiz) {
    for (final p in pastas.entries) {
      if (p.value.contains(raiz)) return p.key;
    }
    return null;
  }

  /// Põe os objetos na pasta ([pasta] nulo tira de onde estão). Pasta sem ninguém some.
  void _porNaPasta(Iterable<int> ids, String? pasta) {
    final vivos = {for (var i = 0; i < (quadro?.n ?? 0); i++) quadro!.id(i)};
    final raizes = {for (final id in ids) _raizDe(id)};
    final n = {for (final p in pastas.entries) p.key: (p.value.toSet()..removeAll(raizes)..retainAll(vivos))};
    if (pasta != null) (n[pasta] ??= {}).addAll(raizes);
    n.removeWhere((_, v) => v.isEmpty);
    _porNoEditor('pastas', n.isEmpty ? null : {for (final p in n.entries) p.key: p.value.toList()});
  }

  Future<void> _menuPasta(int id, Offset pos) async {
    final agora = _pastaDe(_raizDe(id));
    final r = await _menuContexto<String>(pos, [
      _ItemMenu.secao('Pôr na pasta'),
      for (final p in pastas.keys) _ItemMenu('p:$p', p, ativo: p != agora, icone: Icons.folder_outlined),
      const _ItemMenu('nova', 'Nova pasta…', icone: Icons.create_new_folder_outlined),
      if (agora != null) const _ItemMenu('tirar', 'Tirar da pasta', icone: Icons.folder_off_outlined),
    ]);
    if (r == null || !mounted) return;
    var nome = r.startsWith('p:') ? r.substring(2) : null;
    if (r == 'nova') {
      nome = (await _pedirNome('Nova pasta', '', dica: 'inimigos', nota: 'Só organiza a lista; o jogo não muda.'))?.trim();
      if (nome == null || nome.isEmpty || !mounted) return;
    }
    _porNaPasta(_todos, nome);
  }

  Widget _linhaPasta(String nome, int quantos) {
    final aberta = pastasAbertas.contains(nome);
    return GestureDetector(
      key: ValueKey('pasta-$nome'),
      behavior: HitTestBehavior.opaque,
      onTap: () => setState(() {
        aberta ? pastasAbertas.remove(nome) : pastasAbertas.add(nome);
        _montarArvore();
      }),
      onSecondaryTapDown: (d) async {
        final r = await _menuContexto<String>(_local(d.globalPosition), [
          _ItemMenu.secao(nome),
          const _ItemMenu('tudo', 'Selecionar o que está dentro', icone: Icons.select_all),
          const _ItemMenu('desfazer', 'Desfazer a pasta', icone: Icons.folder_off_outlined),
        ]);
        if (r == null || !mounted) return;
        final ids = [...pastas[nome] ?? const <int>{}];
        if (r == 'desfazer') return _porNaPasta(ids, null);
        if (ids.isEmpty) return;
        sel = ids.last;
        extras
          ..clear()
          ..addAll(ids.take(ids.length - 1));
        _atualizar();
      },
      child: DragTarget<int>(
        onWillAcceptWithDetails: (_) => !previa,
        onAcceptWithDetails: (d) => _porNaPasta([d.data], nome),
        builder: (_, cand, __) => Container(
          color: cand.isNotEmpty ? Cores.selecao : null,
          padding: const EdgeInsets.only(left: 4, right: 10),
          child: Row(children: [
            SizedBox(width: 18, child: Icon(aberta ? Icons.expand_more : Icons.chevron_right, size: 16, color: Cores.texto)),
            Icon(aberta ? Icons.folder_open : Icons.folder, size: 15, color: Cores.acento),
            const SizedBox(width: 8),
            Expanded(child: Text(nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
            Text('$quantos', style: letra(11.5, Cores.fraco)),
          ]),
        ),
      ),
    );
  }

  void _alternarCadeado(int id) {
    final vivos = {for (var i = 0; i < (quadro?.n ?? 0); i++) quadro!.id(i)};
    final novos = {...travados}..retainAll(vivos);
    if (!novos.remove(id)) novos.add(id);
    _porNoEditor('travados', novos.isEmpty ? null : novos.toList());
  }

  void _selecionarTudo() {
    final q = quadro;
    if (previa || q == null || q.n == 0) return;
    final ids = [for (var i = 0; i < q.n; i++) if (!_trancado(q.id(i))) q.id(i)];
    if (ids.isEmpty) return;
    sel = ids.last;
    extras
      ..clear()
      ..addAll(ids.take(ids.length - 1));
    _atualizar();
  }

  void _lerSprites() {
    // Arrastando, só as posições mudam: não vale reler o desenho de centenas de objetos a cada movimento.
    if (_arrastando) return;
    sprites.clear();
    mapas.clear();
    decor.clear();
    aparencias.clear();
    contornos.clear();
    neons.clear();
    luzes.clear();
    luzDaCena = null;
    corpos.clear();
    textos.clear();
    camadas = null;
    _camadaPropria.clear();
    camadaDe = {};
    porY = false;
    final q = quadro;
    if (q == null || previa || !ed.projetoAtivo) return;
    final raiz = ed.projetoTexto(1);
    if (raiz != _raizImagens) {
      for (final i in imagens.values) {
        i.dispose();
      }
      imagens.clear();
      _raizImagens = raiz;
    }
    for (var i = 0; i < q.n; i++) {
      final id = q.id(i);
      final sp = ed.sprite(id);
      if (sp != null) {
        sprites[id] = sp;
        _carregarImagem(raiz, sp.arquivo);
      }
      _lerDesenho(raiz, id, temSprite: sp != null);
    }
    try {
      final estado = jsonDecode(ed.estadoJson());
      porY = estado is Map && (estado['ordenar_por_y'] ?? estado['tipo'] == 'rpg') == true;
      camadas = estado is Map && estado['camadas_ativas'] != false ? estado['camadas'] : null;
      luzDaCena = estado is Map && estado['luz'] is Json ? estado['luz'] as Json : null;
      varsDoJogo = estado is Map && estado['vars'] is Map ? Json.from(estado['vars'] as Map) : const {};
      if (camadas case final List l) {
        camadaDe = camadasDosObjetos([for (var i = 0; i < q.n; i++) q.id(i)], _camadaPropria, ed.pai, lerCamadas(l));
        for (final c in l) {
          final a = c is Map ? imagemDaCamada(c.cast<String, dynamic>()) : null;
          if (a != null) _carregarImagem(raiz, a);
        }
      }
    } on FormatException {
      porY = false;
    }
  }

  /// `Tiles` e `Prop` não são campos do inspetor: vêm do JSON dos componentes.
  void _lerDesenho(String raiz, int id, {required bool temSprite}) {
    final Object? comps;
    try {
      comps = jsonDecode(ed.componentesJson(id));
    } on FormatException {
      return;
    }
    if (comps is! Map) return;
    final mapa = MapaTiles.de(comps['Tiles']);
    if (mapa != null) {
      mapas[id] = mapa;
      if (mapa.arquivo != null) _carregarImagem(raiz, mapa.arquivo!);
    }
    if (comps['Camada'] case {'nome': final String n}) _camadaPropria[id] = n;
    if (comps['Contorno'] is Json) contornos[id] = comps['Contorno'] as Json;
    if (comps['Brilho'] is Json) neons[id] = comps['Brilho'] as Json;
    if (comps['Luz'] is Json) luzes[id] = comps['Luz'] as Json;
    if (comps['Body'] is Json) corpos[id] = comps['Body'] as Json;
    if (comps['Texto'] is Json) textos[id] = comps['Texto'] as Json;
    final ap = comps['Aparencia'];
    if (ap is Json) {
      aparencias[id] = ap;
      if (ap['imagem'] is String) _carregarImagem(raiz, ap['imagem'] as String);
    }
    final p = comps['Prop'];
    if (!temSprite && p is Map && p['arquivo'] is String) {
      final q = p['quadro'];
      final base = p['base'] is num ? (p['base'] as num).toDouble() : 0.92;
      final d = InfoSprite(
        p['arquivo'] as String,
        0.5,
        base,
        false,
        false,
        p['escala'] is num ? (p['escala'] as num).toDouble() : 1,
        q is Map && q['w'] is num && q['h'] is num ? ((q['w'] as num).toInt(), (q['h'] as num).toInt()) : null,
      );
      decor[id] = d;
      _carregarImagem(raiz, d.arquivo);
    }
  }

  /// Lê e decodifica o PNG uma vez; até lá (ou se falhar) a caixa continua desenhada como retângulo.
  Future<void> _carregarImagem(String raiz, String rel) async {
    if (imagens.containsKey(rel) || !_lendo.add(rel)) return;
    try {
      final arq = File('$raiz/assets/$rel');
      // As imagens do motor (`motor/...`) vêm dentro do editor, como no player; um arquivo do jogo com esse nome vence.
      final bytes = imagemPronta(rel) && !arq.existsSync() ? Uint8List.sublistView(await rootBundle.load(rel)) : await arq.readAsBytes();
      final codec = await ui.instantiateImageCodec(bytes);
      final quadroImg = await codec.getNextFrame();
      if (!mounted || raiz != _raizImagens) {
        quadroImg.image.dispose();
        return;
      }
      setState(() => imagens[rel] = quadroImg.image);
    } catch (_) {
      // sem imagem: fica o retângulo
    } finally {
      _lendo.remove(rel);
    }
  }

  /// Pergunta qual PNG usar (lista de `assets/` ou importar um novo). Devolve o caminho relativo.
  Future<String?> _pedirAsset() async {
    final List<String> lista;
    try {
      lista = ed.assets();
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return null;
    }
    if (!mounted) return null;
    final r = await showDialog<String>(context: context, builder: (_) => _DialogoSprite(assets: lista));
    if (r == null || !mounted) return null;
    if (r.isNotEmpty) return r;
    final arq = await escolherPng();
    if (arq == null || !mounted) return null;
    try {
      return ed.importarAsset(arq);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return null;
    }
  }

  Future<void> _definirSprite(int id) async {
    if (previa) return;
    final rel = await _pedirAsset();
    if (rel == null || !mounted || previa) return;
    _tentar(() => ed.spriteDefinir(id, rel), nomesTambem: true);
  }

  Future<void> _adicionarSprite({Offset? em}) async {
    if (previa) return;
    final rel = await _pedirAsset();
    if (rel == null || !mounted || previa) return;
    final c = em ?? _mundo(Offset(_caixa.width / 2, _caixa.height / 2));
    _grupo(() {
      sel = ed.criar(c.dx.roundToDouble(), c.dy.roundToDouble());
      ed.spriteDefinir(sel!, rel);
    }, nomesTambem: true);
    extras.clear();
  }

  static bool _apoioMudado(InfoSprite sp) => (sp.origemX - 0.5).abs() > 1e-9 || (sp.origemY - 0.5).abs() > 1e-9;

  List<Widget> _blocoSprite(int s, bool habil) {
    if (!ed.projetoAtivo) return const [];
    final sp = sprites[s];
    if (sp == null) {
      return [
        _secao('Sprite'),
        Align(
          alignment: Alignment.centerLeft,
          child: Botao('Definir sprite…', onPressed: habil ? () => _definirSprite(s) : null),
        ),
      ];
    }
    bool perto(double a, double b) => (a - b).abs() < 1e-9;
    Widget origem(String t, double x, double y) => Botao(
          t,
          ativo: perto(sp.origemX, x) && perto(sp.origemY, y),
          onPressed: habil ? () => _tentar(() => ed.spriteOrigem(s, x, y), nomesTambem: true) : null,
        );
    return [
      _secao('Sprite'),
      Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: GestureDetector(
          key: const ValueKey('ver-sprite'),
          onTap: () => _verImagem(sp.arquivo),
          child: Row(children: [
            Miniatura('${ed.projetoTexto(1)}/assets/${sp.arquivo}', lado: 56),
            const SizedBox(width: 8),
            Expanded(child: Text(sp.arquivo, style: letra(11.5, Cores.texto))),
          ]),
        ),
      ),
      Row(children: [
        Botao('Trocar…', onPressed: habil ? () => _definirSprite(s) : null),
        const SizedBox(width: 6),
        Botao('Remover', onPressed: habil ? () => _tentar(() => ed.spriteRemover(s), nomesTambem: true) : null),
      ]),
      const SizedBox(height: 8),
      CampoNum(
        key: ValueKey('escala$s'),
        rotulo: 'Escala',
        largura: 88,
        valor: sp.escala,
        min: 0.01,
        max: 100,
        habilitado: habil,
        onValor: (v) => _comOCorpo(s, () => ed.spriteEscala(s, v)),
      ),
      Avancado(mudado: sp.quadro != null, Row(children: [
        Expanded(
          child: CampoNum(
            key: ValueKey('qw$s${sp.quadro?.$1}'),
            rotulo: 'quadro l.',
            largura: 54,
            valor: (sp.quadro?.$1 ?? 0).toDouble(),
            inteiro: true,
            min: 0,
            max: 4096,
            habilitado: habil,
            onValor: (v) => _definirQuadro(s, v.round(), sp.quadro?.$2 ?? v.round()),
          ),
        ),
        const SizedBox(width: 6),
        Expanded(
          child: CampoNum(
            key: ValueKey('qh$s${sp.quadro?.$2}'),
            rotulo: 'quadro a.',
            largura: 54,
            valor: (sp.quadro?.$2 ?? 0).toDouble(),
            inteiro: true,
            min: 0,
            max: 4096,
            habilitado: habil,
            onValor: (v) => _definirQuadro(s, sp.quadro?.$1 ?? v.round(), v.round()),
          ),
        ),
      ])),
      Avancado(mudado: _apoioMudado(sp), Padding(padding: const EdgeInsets.only(top: 4, bottom: 2), child: Text('Ponto de apoio', style: TextStyle(fontSize: 11.5, color: Cores.fraco)))),
      Avancado(mudado: _apoioMudado(sp), Wrap(spacing: 4, runSpacing: 4, children: [
        origem('Centro', 0.5, 0.5),
        origem('Canto', 0, 0),
        origem('Pé', 0.5, 1),
      ])),
      const SizedBox(height: 6),
      Wrap(spacing: 4, runSpacing: 4, children: [
        Botao('Espelhar ↔',
            ativo: sp.flipX,
            onPressed: habil ? () => _tentar(() => ed.spriteFlip(s, !sp.flipX, sp.flipY), nomesTambem: true) : null),
        Botao('Espelhar ↕',
            ativo: sp.flipY,
            onPressed: habil ? () => _tentar(() => ed.spriteFlip(s, sp.flipX, !sp.flipY), nomesTambem: true) : null),
      ]),
    ];
  }

  /// Tamanho de um quadro da folha de sprites; 0 em qualquer lado tira o campo.
  void _definirQuadro(int s, int w, int h) =>
      _tentar(() => ed.spriteQuadro(s, (w > 0 && h > 0) ? w : null, (w > 0 && h > 0) ? h : null), nomesTambem: true);

  // ---------- pintar o mapa ----------

  Map<String, dynamic>? _lerTiles(int id) {
    final t = _objetoJson(ed.componentesJson(id))['Tiles'];
    return MapaTiles.de(t) == null ? null : t as Map<String, dynamic>;
  }

  /// Liga a pintura no mapa selecionado, no primeiro da cena ou num mapa novo.
  void _pintarMapa() {
    if (previa || !ed.projetoAtivo) return;
    if (_pintura) return _concluirPintura();
    try {
      var id = (sel != null && mapas.containsKey(sel)) ? sel : (mapas.isEmpty ? null : mapas.keys.first);
      if (id == null) {
        id = ed.criarMapa(jsonEncode(mapaNovo()));
        extras.clear();
        sel = id;
        _atualizar(nomesTambem: true);
      }
      _tiles = _lerTiles(id);
      if (_tiles == null) return _msg('Este mapa está incompleto: confira o componente Tiles.', erro: true);
      extras.clear();
      sel = id;
      pintando = id;
      pincel = 1;
      _atualizar();
      _focoVp.requestFocus();
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
  }

  void _concluirPintura() => setState(() {
        pintando = null;
        _tiles = null;
        _traco = null;
      });

  (int, int) _celula(Offset mundo) {
    final m = mapas[pintando]!;
    final p = ed.propriedades(pintando!);
    return (((mundo.dx - p.x) / m.tamanho).floor(), ((mundo.dy - p.y) / m.tamanho).floor());
  }

  /// Grava o `Tiles` em edição no documento e no desenho.
  void _gravarTiles() {
    ed.definirComponente(pintando!, 'Tiles', jsonEncode(_tiles));
    mapas[pintando!] = MapaTiles.de(_tiles)!;
  }

  void _pintarAte(Offset mundo) {
    final atual = _celula(mundo);
    var mudou = false;
    if (comBalde) {
      mudou = balde(_tiles!, atual, pincel);
    } else {
      for (final c in linhaDeCelulas(_traco ?? atual, atual)) {
        mudou = pintarCelula(_tiles!, c, pincel) || mudou;
      }
    }
    _traco = atual;
    if (mudou) _gravarTiles();
    _atualizar();
  }

  void _alternarSolido() => _tentar(() {
        final item = (_tiles!['paleta'] as List)[pincel - 1] as Map;
        item['solido'] = item['solido'] != true;
        _gravarTiles();
      });

  Future<void> _novoTile() async {
    final opcao = await showDialog<String>(
      context: context,
      builder: (_) => DialogoEscolha(titulo: 'Novo tile', opcoes: [
        Opcao('imagem', 'Da imagem…', 'um quadro de uma imagem de tiles (PNG)', 'Imagem', Icons.image_outlined),
        for (final c in const [
          ('Verde', [86, 150, 72]),
          ('Marrom', [150, 111, 74]),
          ('Areia', [222, 201, 137]),
          ('Azul', [61, 120, 196]),
          ('Cinza', [112, 116, 128]),
          ('Vermelho', [190, 70, 60]),
          ('Preto', [30, 32, 40]),
          ('Branco', [230, 232, 238]),
        ])
          Opcao(c.$2.join(','), c.$1, 'cor lisa', 'Cores', Icons.square, cor: Color.fromARGB(255, c.$2[0], c.$2[1], c.$2[2])),
      ]),
    );
    if (opcao == null || !mounted || !_pintura) return;
    final Map<String, dynamic> item;
    Map<String, dynamic>? tileset = _tiles!['tileset'] as Map<String, dynamic>?;
    if (opcao != 'imagem') {
      item = {'cor': [for (final n in opcao.split(',')) int.parse(n)]};
    } else {
      final rel = tileset?['arquivo'] as String? ?? await _pedirAsset();
      if (rel == null || !mounted || !_pintura) return;
      final raiz = ed.projetoTexto(1);
      await _carregarImagem(raiz, rel);
      final img = imagens[rel];
      if (!mounted || !_pintura) return;
      if (img == null) return _msg('Não foi possível ler a imagem $rel.', erro: true);
      final r = await showDialog<((int, int), int)>(
        context: context,
        builder: (_) => DialogoQuadro(imagem: img, lado: (tileset?['w'] as num?)?.toInt() ?? 16, ladoFixo: tileset != null),
      );
      if (r == null || !mounted || !_pintura) return;
      tileset ??= {'arquivo': rel, 'w': r.$2, 'h': r.$2};
      item = {'quadro': [r.$1.$1, r.$1.$2]};
    }
    _tentar(() {
      if (tileset != null) _tiles!['tileset'] = tileset;
      (_tiles!['paleta'] as List).add(item);
      _gravarTiles();
      pincel = (_tiles!['paleta'] as List).length;
    });
  }

  /// Contorno do mapa e da célula sob o mouse, em coordenadas do mundo.
  (Rect, Rect?) _guiaPintura() {
    final m = mapas[pintando]!;
    final p = ed.propriedades(pintando!);
    final area = Rect.fromLTWH(p.x, p.y, m.colunas * m.tamanho, m.linhas * m.tamanho);
    final onde = cursor;
    if (onde == null) return (area, null);
    final c = _celula(onde);
    final dentro = c.$1 >= 0 && c.$2 >= 0 && c.$1 < m.colunas && c.$2 < m.linhas;
    return (area, dentro ? Rect.fromLTWH(p.x + c.$1 * m.tamanho, p.y + c.$2 * m.tamanho, m.tamanho, m.tamanho) : null);
  }

  Widget _barraPintura() => BarraPintura(
        mapa: mapas[pintando]!,
        imagem: imagens[mapas[pintando]!.arquivo],
        pincel: pincel,
        comBalde: comBalde,
        solidos: [for (final p in _tiles!['paleta'] as List) p is Map && p['solido'] == true],
        aoEscolher: (v) => setState(() => pincel = v),
        aoBalde: () => setState(() => comBalde = !comBalde),
        aoSolido: _alternarSolido,
        aoNovoTile: _novoTile,
        aoConcluir: _concluirPintura,
      );

  // ---------- modo avançado ----------

  Map<String, dynamic> _objetoJson(String t) {
    final v = t.isEmpty ? null : jsonDecode(t);
    return v is Map<String, dynamic> ? v : <String, dynamic>{};
  }

  /// Seção "Recursos" do inspetor: corpo físico, IA, script e outros componentes do objeto.
  /// Muda o tamanho do desenho; a hitbox vai junto se era a do desenho.
  void _mudarTamanho(int s, int w, int h) => _comOCorpo(s, () => ed.tamanho(s, w, h));

  /// O tamanho com que o objeto se vê no mapa.
  Size? _medidaDe(int s) {
    final q = ed.itensDocumento();
    for (var i = 0; i < q.n; i++) {
      if (q.id(i) == s) return Size(q.w(i), q.h(i));
    }
    return null;
  }

  /// Faz [f], que muda o tamanho do desenho, e leva a hitbox atrás. O que se move fica com a base no mesmo sítio.
  void _comOCorpo(int s, void Function() f) {
    final p = ed.propriedades(s), antes = _medidaDe(s), corpo = corpos[s];
    _grupo(() {
      f();
      final depois = _medidaDe(s);
      if (corpo == null || antes == null || depois == null || antes == depois) return;
      final novo = corpoAcompanha(corpo, antes, depois, aparencia: aparencias[s], temSprite: sprites.containsKey(s));
      ed.definirComponente(s, 'Body', jsonEncode(novo));
      if (numero(corpo['massa']) > 0) ed.mover(s, p.x, p.y + baseDoCorpo(corpo) - baseDoCorpo(novo));
    }, nomesTambem: true);
    _atualizar(nomesTambem: true);
  }

  /// Por baixo do formulário de Física: ver as hitboxes e copiar a forma do desenho.
  Widget _acoesDaHitbox(int s, Json corpo, bool habil) {
    final p = prop;
    final igual = p == null || corpoIgualAoDesenho(corpo, p.w, p.h, aparencia: aparencias[s], temSprite: sprites.containsKey(s));
    final girado = numero(aparencias[s]?['rot']) != 0;
    return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      Wrap(spacing: 6, runSpacing: 4, children: [
        Botao('Ajustar ao desenho',
            key: const ValueKey('hitbox-ajustar'),
            onPressed: habil && !igual
                ? () => _tentar(
                    () => ed.definirComponente(
                        s, 'Body', jsonEncode(corpoDoDesenho(corpo, p.w, p.h, aparencia: aparencias[s], temSprite: sprites.containsKey(s)))),
                    nomesTambem: true)
                : null),
        Botao('Ver todas', key: const ValueKey('hitbox-todas'), ativo: verCorpos, onPressed: () => setState(() => verCorpos = !verCorpos)),
      ]),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Text(
          girado ? 'O giro é só do desenho: a hitbox continua reta.' : (igual ? 'A hitbox é a do desenho e muda de tamanho com ele.' : 'A hitbox é a linha colorida por cima do objeto.'),
          style: TextStyle(fontSize: 11, color: Cores.fraco),
        ),
      ),
    ]);
  }

  List<Widget> _blocoAparencia(int s, Propriedades p, bool habil) {
    if (mapas.containsKey(s)) return const [];
    final Object? atual, traco, neon;
    try {
      final comps = _objetoJson(ed.componentesJson(s));
      atual = comps['Aparencia'];
      traco = comps['Contorno'];
      neon = comps['Brilho'];
    } on ErroEditor {
      return const [];
    }
    // Só o texto: cor, contorno e neon são os das letras, na seção Texto.
    if (textos[s]?['so'] == true || atual is Json && atual['opacidade'] == 0) return const [];
    return [
      _secao('Aparência', 'cor forma opaco giro contorno grossura modo neon brilho'),
      FormAparencia(
        key: ValueKey('aparencia-$s'),
        valor: atual is Json ? atual : const {},
        chave: '$s',
        temSprite: ed.projetoAtivo && sprites.containsKey(s),
        corDoObjeto: [p.r, p.g, p.b],
        habilitado: habil,
        onMudar: (a) => _tentar(() {
          if (a.isNotEmpty) {
            ed.definirComponente(s, 'Aparencia', jsonEncode(a));
          } else if (atual != null) {
            ed.removerComponente(s, 'Aparencia');
          }
        }, nomesTambem: true),
        onCor: (c) => _tentar(() => ed.cor(s, c[0], c[1], c[2]), nomesTambem: true),
        pedirImagem: ed.projetoAtivo ? _pedirAsset : null,
        verCodigo: () => _editarComponente(s, 'Aparencia', atual ?? const <String, dynamic>{}),
      ),
      const SizedBox(height: 4),
      FormContorno(
        key: ValueKey('form-contorno-$s'),
        valor: traco is Json ? traco : null,
        chave: 'mapa',
        habilitado: habil,
        onMudar: (c) => _tentar(() => ed.definirComponente(s, 'Contorno', jsonEncode(c)), nomesTambem: true),
      ),
      FormNeon(
        key: ValueKey('form-neon-$s'),
        valor: neon is Json ? neon : null,
        chave: 'mapa',
        pulsa: true,
        habilitado: habil,
        onMudar: (b) => _tentar(() => ed.definirComponente(s, 'Brilho', jsonEncode(b)), nomesTambem: true),
      ),
    ];
  }

  Map<String, dynamic> _componentesDe(int s) {
    try {
      return _objetoJson(ed.componentesJson(s));
    } on ErroEditor {
      return const {};
    }
  }

  /// Cada componente é uma seção, como as do próprio editor.
  /// O essencial de um componente, para se ver com a seção fechada.
  static String _resumoFechado(String nome, Object? v) {
    if (v is! Map) return '';
    return switch (nome) {
      'Body' => [
          if (v['raio'] is num) 'Círculo' else if (v.containsKey('pontos') || v.containsKey('forma')) 'Polígono' else 'Retângulo',
          if (v['sensor'] == true) 'só avisa',
        ].join(', '),
      'Luz' => v['raio'] is num ? 'Alcance ${v['raio']}' : '',
      'vida' => v['atual'] is num ? '${v['atual']}' : '',
      'Ritmo' => v['valor'] is num ? '${((v['valor'] as num) * 100).round()}%' : '',
      _ => '',
    };
  }

  List<Widget> _blocoComponentes(int s, bool habil) => [
        for (final e in _componentesDe(s).entries)
          // `Aparencia`, `Contorno`, `Brilho` e `Script` têm a própria seção.
          if (e.key == 'CopiaDe' && e.value is Map)
            Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Text('Cópia do modelo “${(e.value as Map)['nome']}”', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
            )
          else if (!const {'Aparencia', 'Contorno', 'Brilho', 'Script', 'Camada'}.contains(e.key)) ...[
            TituloSecao('rec:${e.key}', _nomesDosRecursos[e.key] ?? e.key, _iconesComponente[e.key] ?? Icons.extension_outlined, palavras: e.key, resumo: _resumoFechado(e.key, e.value), acoes: [
              if (modoCompleto.value || !temFormulario(e.key))
                BotaoIcone(Icons.code, key: ValueKey('editar-${e.key}'), dica: 'Ver código', onPressed: habil ? () => _editarComponente(s, e.key, e.value) : null),
              BotaoIcone(Icons.close,
                  key: ValueKey('remover-${e.key}'),
                  dica: 'Tirar este componente',
                  onPressed: habil ? () => _tentar(() => ed.removerComponente(s, e.key), nomesTambem: true) : null),
            ]),
            if (temFormulario(e.key) && (e.value is Map || e.value is List))
              FormComponente(
                key: ValueKey('form-$s-${e.key}'),
                chave: '$s-${e.key}',
                nome: e.key,
                valor: e.value as Object,
                habilitado: habil,
                posicao: prop == null ? (0, 0) : (prop!.x, prop!.y),
                nomes: _nomesParaBlocos,
                aoPrecisar: _garantirVariavel,
                onMudar: (v) => _tentar(() => ed.definirComponente(s, e.key, jsonEncode(v)), nomesTambem: true),
              )
            else
              Text(resumo(e.value), maxLines: 2, overflow: TextOverflow.ellipsis, style: letra(11.5, Cores.fraco)),
            if (e.key == 'Body' && e.value is Json) _acoesDaHitbox(s, e.value as Json, habil),
          ],
      ];

  /// O script do objeto: abrir, trocar, tirar, ou criar em blocos ou em Lua.
  List<Widget> _blocoScript(int s, String nome, bool habil) {
    if (!ed.projetoAtivo) return const [];
    final arq = _arquivoDoScript(_componentesDe(s)['Script']);
    final outros = [for (final n in _scriptsDoProjeto()) if (n != arq) n];
    return [
      _secao('Script', 'blocos lua código'),
      if (arq != null)
        ...[
          LinhaScript(nome: arq, aoAbrir: () => _abrirScript(arq)),
          if (_outrosComScript(s, arq) case final l when l.isNotEmpty)
            Padding(
              padding: const EdgeInsets.only(bottom: 6),
              child: Text('Partilhado com: ${l.take(4).join(', ')}${l.length > 4 ? ' e mais ${l.length - 4}' : ''}. Mudar o script muda todos.',
                  style: TextStyle(fontSize: 11, color: Cores.fraco)),
            ),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Botao('Trocar…', key: const ValueKey('trocar-script'), dica: 'Usar outro script do projeto', onPressed: habil && outros.isNotEmpty ? () => _usarScript(s, outros) : null),
            Botao('Remover do objeto', key: const ValueKey('tirar-script'), dica: 'O arquivo continua no projeto', onPressed: habil ? () => _tirarScript(s) : null),
          ]),
        ]
      else ...[
        BotoesProgramar(aoEscolher: habil ? (blocos) => _programarObjeto(s, nome, blocos) : null),
        if (outros.isNotEmpty)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(top: 6),
              child: Botao('Usar um que já existe…', key: const ValueKey('usar-script'), onPressed: habil ? () => _usarScript(s, outros) : null),
            ),
          ),
      ],
    ];
  }

  /// Os outros objetos da cena com o mesmo script.
  List<String> _outrosComScript(int s, String arq) => [
        for (var i = 0; i < nomes.length && i < (quadro?.n ?? 0); i++)
          if (quadro!.id(i) != s && scriptsDe[quadro!.id(i)] == arq) nomes[i]
      ];

  void _tirarScript(int s) => _tentar(() => ed.removerComponente(s, 'Script'),
      ok: 'Script removido do objeto. O arquivo continua no projeto.', nomesTambem: true);

  /// Liga o arquivo ao objeto (que precisa ter velocidade para o script poder movê-lo).
  void _porScript(int s, String arquivo) => _grupo(() {
        ed.definirComponente(s, 'Script', jsonEncode({'arquivo': 'scripts/$arquivo'}));
        final v = ed.propriedades(s);
        ed.velocidade(s, v.vx, v.vy);
      }, nomesTambem: true);

  Future<void> _usarScript(int s, List<String> quais) async {
    final n = await showDialog<String>(
      context: context,
      builder: (_) => DialogoEscolha(titulo: 'Usar um script', opcoes: [
        for (final q in quais) Opcao(q, q, 'O mesmo script pode servir vários objetos', 'Do projeto', Icons.description_outlined),
      ]),
    );
    if (n != null && mounted && !previa) _porScript(s, n);
  }

  /// `nome.luau`, ou `nome_2.luau` se já existe.
  String _scriptLivre(String nome) {
    final usados = {for (final n in _scriptsDoProjeto()) n.toLowerCase()};
    for (var i = 1;; i++) {
      final n = i == 1 ? '$nome.luau' : '${nome}_$i.luau';
      if (!usados.contains(n)) return n;
    }
  }

  void _programarObjeto(int s, String nome, bool blocos) {
    final base = arrumarNome(nome);
    final arquivo = _scriptLivre(base.isEmpty ? 'script' : base);
    try {
      ed.criarScript(arquivo, blocos ? gravarBlocos([novoBloco('comecar')]) : modeloScript);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return;
    }
    _porScript(s, arquivo);
    _abrirScript(arquivo);
  }

  // ---------- scripts da interface ----------

  final Map<String, String> _textosLidos = {};

  String _textoDoScript(String n) => _textosLidos.putIfAbsent('${ed.projetoTexto(1)}/$n', () {
        try {
          return ed.lerScript(n);
        } on ErroEditor {
          return '';
        }
      });

  static final _elementoNoScript =
      RegExp('(?:quando\\(\\s*["\']botao["\']\\s*,|mudar_ui\\(|ler_ui\\((?:\\s*e\\s*,)?)\\s*["\']([^"\']+)["\']');

  /// Elementos da interface que o script ouve, muda ou lê.
  Set<String> _elementosDoScript(String n) => {
        for (final m in _elementoNoScript.allMatches(abertos.where((a) => a.nome == n).firstOrNull?.controle.text ?? _textoDoScript(n))) m[1]!,
      };

  /// Scripts desta cena que mexem no elemento [id].
  List<String> _scriptsDoElemento(String id) => [
        for (final n in _scriptsDaCena())
          if (_elementosDoScript(n).contains(id)) n
      ];

  /// Apaga do script só os blocos do elemento, depois de mostrar quais.
  Future<void> _tirarDoElemento(String script, String id) async {
    if (previa) return;
    final aberto = abertos.where((a) => a.nome == script).firstOrNull;
    final l = aberto != null ? aberto.blocos : lerBlocos(_textoDoScript(script));
    if (l == null) {
      _msg('$script é em Lua: abra e apague as linhas com "$id".', erro: true);
      return;
    }
    final fora = [for (final b in doElemento(l, id)) '• ${fraseCurta(b)}'];
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoConfirmar(
        titulo: 'Remover do elemento?',
        texto: fora.isEmpty
            ? '$script só lê “$id”. Onde ele é lido, fica 0.'
            : 'Saem de $script:\n${fora.take(8).join('\n')}${fora.length > 8 ? '\n… e mais ${fora.length - 8}' : ''}\n'
                'Um evento leva os blocos que estão dentro dele. O resto do script fica igual.',
        rotuloOk: 'Remover',
      ),
    );
    if (ok != true || !mounted) return;
    if (aberto != null) {
      setState(() {
        aberto.desfazer.add(aberto.controle.text);
        soltarElemento(l, id);
        aberto.controle.text = gravarBlocos(l);
      });
    } else {
      soltarElemento(l, id);
      _tentar(() => ed.gravarScript(script, gravarBlocos(l)));
      setState(_textosLidos.clear);
    }
    _msg('“$id” saiu de $script.');
  }

  /// Abre (ou cria, já ligado na cena) o script da interface e põe nele o evento do elemento.
  void _programarUi(PedidoScript p) {
    if (!ed.projetoAtivo) {
      _msg('Abra ou crie um projeto para ter scripts.', erro: true);
      return;
    }
    final base = 'ui_${arrumarNome(ed.cenaAtual)}${p.interface == null ? '' : '_${p.interface}'}${p.blocos ? '' : '_lua'}';
    final todos = _scriptsDoProjeto();
    var nome = '$base.luau';
    try {
      for (var i = 2; todos.contains(nome) && ehDeBlocos(ed.lerScript(nome)) != p.blocos; i++) {
        nome = '${base}_$i.luau';
      }
      final daCena = _scriptsDaCena();
      if (!daCena.contains(nome) && daCena.length >= 16) {
        _msg('No máximo 16 scripts por cena.', erro: true);
        return;
      }
      if (!todos.contains(nome)) ed.criarScript(nome, p.blocos ? gravarBlocos(const []) : '-- Script da interface.\n');
      if (!daCena.contains(nome)) _ligarNaCena(nome);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return;
    }
    _abrirScript(nome);
    final a = _scriptAtual;
    if (a == null) return;
    setState(() {
      final l = a.blocos;
      if (l == null) {
        final (t, c) = inserirTrecho(a.controle.text, a.controle.text.length, p.lua, true);
        a.controle.value = TextEditingValue(text: t, selection: TextSelection.collapsed(offset: c));
        return;
      }
      // Já programado: só mostra. Num texto, vale o evento que já muda este texto.
      final novos = p.evento['corpo'] as List;
      final botao = p.evento['t'] == 'botao';
      var ev = l
          .where((b) => botao
              ? b['t'] == 'botao' && b['id'] == p.evento['id'] && b['como'] == p.evento['como']
              : (b['corpo'] as List).any((x) => x['t'] == 'texto_ui' && x['id'] == novos.first['id']))
          .firstOrNull;
      if (ev == null || botao && novos.isNotEmpty) {
        a.desfazer.add(a.controle.text);
        if (ev == null) {
          l.add(ev = p.evento);
        } else {
          (ev['corpo'] as List).addAll(novos);
        }
        a.controle.text = gravarBlocos(l);
      }
      a.selecionar = ev;
    });
  }

  List<String> _scriptsDoProjeto() {
    if (!ed.projetoAtivo) return const [];
    try {
      return ed.scripts();
    } on ErroEditor {
      return const [];
    }
  }

  String? _arquivoDoScript(Object? v) {
    final a = v is Map ? v['arquivo'] : null;
    if (a is! String || !a.startsWith('scripts/')) return null;
    return a.substring('scripts/'.length);
  }

  Future<void> _editarComponente(int s, String nome, Object? valor) async {
    final t = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DialogoCodigo(
        titulo: 'Componente $nome',
        dica: 'JSON do componente. O runtime confere o contrato ao validar, executar ou exportar.',
        inicial: compacto(curtoCores(valor)),
        validar: erroDeJson,
      ),
    );
    if (t == null || !mounted || previa) return;
    _tentar(() => ed.definirComponente(s, nome, jsonEncode(abrirCores(jsonDecode(t)))), nomesTambem: true);
  }

  Future<void> _novoComponente(int s, Set<String> existentes) async {
    final nome = await showDialog<String>(
      context: context,
      builder: (_) => DialogoEscolha(
        titulo: 'Adicionar componente',
        vazio: 'Nada encontrado.',
        opcoes: [
          for (final m in modelosComponente)
            if (!existentes.contains(m.$1) && m.$1 != 'Script')
              Opcao(
                  m.$1,
                  _nomesDosRecursos[m.$1] ?? m.$1,
                  m.$2,
                  const {'Body': 'Física', 'Controller': 'Comportamento', 'IA': 'Comportamento',
                        'Coletavel': 'Comportamento', 'vida': 'Comportamento'}[m.$1] ??
                      'Aparência e nomes',
                  _iconesComponente[m.$1] ?? Icons.extension_outlined),
        ],
      ),
    );
    if (nome == null || !mounted || previa) return;
    final m = modelosComponente.firstWhere((x) => x.$1 == nome);
    _grupo(() {
          var json = m.$3;
          if (nome == 'Body') {
            // Nasce com a forma do desenho: um círculo tem hitbox redonda.
            final d = ed.propriedades(s);
            json = jsonEncode(corpoDoDesenho({'massa': 1, 'amortecimento': 0}, d.w, d.h, aparencia: aparencias[s], temSprite: sprites.containsKey(s)));
          }
          ed.definirComponente(s, nome, json);
          if (nome == 'Controller') {
            final v = ed.propriedades(s);
            ed.velocidade(s, v.vx, v.vy);
          }
        }, nomesTambem: true);
    if (!temFormulario(nome)) await _editarComponente(s, nome, jsonDecode(m.$3));
  }

  /// Diálogo "Jogo": variáveis, regras, HUD, sons, música e outras chaves de `estado` da cena.
  Future<void> _abrirEstado() async {
    if (previa) return;
    Map<String, dynamic> estado() {
      try {
        return _objetoJson(ed.estadoJson());
      } on ErroEditor {
        return <String, dynamic>{};
      }
    }

    Future<void> editar(String chave, [String? modelo]) async {
      final doDev = chave == 'vars' || chave == 'dados';
      final t = await showDialog<String>(
        context: context,
      barrierDismissible: false,
        builder: (_) => DialogoCodigo(
          titulo: 'Jogo · $chave',
          dica: 'Parte de "estado" da cena (cena.json).',
          // o que o dev guarda em variáveis e tabelas fica como ele escreveu
          inicial: compacto(modelo != null ? jsonDecode(modelo) : (doDev ? estado()[chave] : curtoCores(estado()[chave]))),
          validar: erroDeJson,
        ),
      );
      if (t == null || !mounted) return;
      _tentar(() => ed.definirEstado(chave, doDev ? t : jsonEncode(abrirCores(jsonDecode(t)))));
      // A regra de exemplo soma em "pontos": a variável precisa existir.
      if (chave == 'regras' && t.contains('"pontos"')) _garantirVariavel('pontos');
    }

    await showDialog<void>(
      context: context,
      builder: (_) => DialogoGerenciar(
        titulo: 'Jogo (estado da cena)',
        vazio: 'Sem variáveis, regras nem HUD. Use "+ Adicionar".',
        rotuloNovo: '+ Adicionar',
        carregar: () => [for (final e in estado().entries) (e.key, resumo(e.value))],
        aoEditar: editar,
        aoRemover: (c) async => _tentar(() => ed.definirEstado(c, '')),
        aoNovo: () async {
          final nome = await showDialog<String>(
            context: context,
            builder: (_) => DialogoModelos(titulo: 'Adicionar ao jogo', modelos: modelosEstado, ocultos: estado().keys.toSet()),
          );
          if (nome == null || !mounted) return;
          final m = modelosEstado.firstWhere((x) => x.$1 == nome);
          await editar(nome, m.$3);
        },
      ),
    );
  }

  /// Diálogo "Tela": modo, resoluções e tela cheia. Os controles ficam na aba UI.
  Future<void> _abrirTelaControles() async {
    if (previa) return;
    if (ed.projetoAtivo && ed.cenaAtual != ed.projetoTexto(2)) {
      _msg('A Tela vale para o jogo todo: abra a cena "${ed.projetoTexto(2)}" para mudar.', erro: true);
      return;
    }
    Map<String, dynamic> estado;
    try {
      estado = _objetoJson(ed.estadoJson());
    } on ErroEditor {
      estado = <String, dynamic>{};
    }
    final r = await showDialog<TelaControles>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DialogoTelaControles(inicial: TelaControles.deEstado(estado)),
    );
    if (r == null || !mounted) return;
    _tentar(() {
      final t = r.telaJson();
      ed.definirEstado('tela', t == null ? '' : jsonEncode(t));
    }, ok: 'Tela aplicada.');
  }

  /// Modo UI: as interfaces da cena por cima do mapa em cinza (ver `editor_ui.dart`).
  Widget _modoUI() {
    Map<String, dynamic> estado;
    try {
      estado = _objetoJson(ed.estadoJson());
    } on ErroEditor {
      estado = <String, dynamic>{};
    }
    final raiz = ed.projetoAtivo ? ed.projetoTexto(1) : null;
    return EditorUi(
      key: ValueKey('ui-${ed.projetoAtivo ? ed.cenaAtual : ''}-$telaW'),
      estado: estado,
      tela: Size(telaW, telaH),
      vp: vpUi,
      mapa: _pintorDoMapa(vpUi, soMapa: true),
      imagens: imagens,
      raiz: raiz,
      aplicar: (mudou) => _grupo(() {
        for (final e in mudou.entries) {
          ed.definirEstado(e.key, e.value == null ? '' : jsonEncode(e.value));
        }
      }),
      avisar: (t, {bool erro = false}) => _msg(t, erro: erro),
      carregarImagem: (rel) {
        _carregarImagem(raiz ?? _raizImagens, rel);
      },
      pedirImagem: _pedirAsset,
      desfazer: ed.podeDesfazer ? _desfazer : null,
      refazer: ed.podeRefazer ? _refazer : null,
      salvar: _salvar,
      abas: _abasEsquerda(),
      arquivos: abaArquivos ? _painelEsquerdo() : null,
      abasDosScripts: _abasDosScripts(),
      centro: _scriptAtual == null ? null : _editorDoScript(_scriptAtual!),
      aoMostrarUi: () => setState(() => aba = null),
      scriptsDe: _scriptsDoElemento,
      abrirScript: _abrirScript,
      programar: _programarUi,
      elementosDe: _elementosDoScript,
      tirarDoElemento: _tirarDoElemento,
      aoMudarVista: () {
        if (mounted) setState(() {});
      },
      larguraEsquerda: arr.esquerda,
      larguraDireita: arr.direita,
    );
  }

  /// Escolhe um arquivo do computador (som, fonte ou script) e o copia para `assets/<categoria>/`.
  Future<void> _importarArquivo(String categoria, List<String> extensoes) async {
    final f = await openFile(
      acceptedTypeGroups: [XTypeGroup(label: categoria, extensions: extensoes)],
      confirmButtonText: 'Importar',
    );
    if (f == null || !mounted) return;
    try {
      final rel = ed.importarArquivo(categoria, f.path);
      if (categoria == 'sons') {
        // Já entra na lista de sons do jogo, pronto para os blocos e o `emitir`.
        final nome = rel.split('/').last.replaceFirst(RegExp(r'\.\w+$'), '');
        _garantirNoEstado('sons', nome, rel);
        _msg('Som importado: "$nome"');
      } else {
        _msg('Importado: $rel (use esse nome no jogo)');
      }
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
  }

  // ---------- scripts em abas ----------

  List<String> _listaScripts() {
    try {
      return ed.projetoAtivo ? ed.scripts() : const [];
    } on ErroEditor {
      return const [];
    }
  }

  List<String> _listaImagens() {
    try {
      return ed.projetoAtivo ? ed.assets() : const [];
    } on ErroEditor {
      return const [];
    }
  }

  List<String> _listaArquivos() {
    try {
      return ed.projetoAtivo ? ed.arquivos() : const [];
    } on ErroEditor {
      return const [];
    }
  }

  /// Se o script foi feito em blocos (o painel é redesenhado o tempo todo: o texto fica guardado).
  bool _deBlocos(String nome) {
    if (!ehLua(nome)) return false;
    final aberto = abertos.where((a) => a.nome == nome).firstOrNull;
    return aberto != null ? aberto.blocos != null : ehDeBlocos(_textoDoScript(nome));
  }

  Future<void> _menuNovoScript(Offset pos) async {
    final r = await _menuContexto<String>(pos, [
      _ItemMenu('blocos', 'Em blocos', ativo: !previa, icone: Icons.extension_outlined),
      _ItemMenu('lua', 'Em Lua', ativo: !previa, icone: Icons.code),
      _ItemMenu('importar', 'Importar um arquivo…', ativo: !previa, icone: Icons.upload_file),
    ]);
    if (r == null || !mounted) return;
    r == 'importar' ? await _importarArquivo('scripts', const ['luau', 'rhai']) : await _novoScript(blocos: r == 'blocos');
  }

  Future<void> _importarImagem() async {
    final arq = await escolherPng();
    if (arq != null && mounted) _tentar(() => ed.importarAsset(arq), ok: 'Imagem importada.');
  }

  /// O que dá para fazer com um arquivo de `assets/` ([a] = `sprites/nave.png`).
  Future<void> _menuArquivo(String a, Offset pos) async {
    final nome = a.split('/').last, script = a.startsWith('scripts/'), imagem = a.endsWith('.png');
    final noObjeto = sel != null && !modoUI && !previa;
    final naCena = script && _scriptsDaCena().contains(nome);
    final r = await _menuContexto<String>(pos, [
      _ItemMenu.secao(nome),
      if (script) ...[
        const _ItemMenu('abrir', 'Abrir', icone: Icons.open_in_new),
        _ItemMenu('cena', naCena ? 'Parar de rodar nesta cena' : 'Rodar nesta cena, sem objeto', ativo: !previa, icone: Icons.movie_filter_outlined),
        _ItemMenu('por', 'Pôr no objeto escolhido', ativo: noObjeto, icone: Icons.add_link),
      ],
      if (imagem) ...[
        const _ItemMenu('ver', 'Ver', icone: Icons.zoom_in),
        _ItemMenu('por', 'Pôr no objeto escolhido', ativo: noObjeto, icone: Icons.add_link),
      ],
      const _ItemMenu('uso', 'Onde é usado', icone: Icons.travel_explore),
      _ItemMenu('nome', 'Renomear…', ativo: !previa, icone: Icons.edit_outlined),
      _ItemMenu('apagar', 'Apagar…', ativo: !previa, icone: Icons.delete_outline),
    ]);
    if (r == null || !mounted) return;
    switch (r) {
      case 'abrir':
        _abrirScript(nome);
      case 'cena':
        _ligarNaCena(nome);
      case 'ver':
        await _verImagem(a);
      case 'por':
        final s = sel;
        if (s != null) script ? _porScript(s, nome) : _tentar(() => ed.spriteDefinir(s, a), nomesTambem: true);
      case 'uso':
        final l = _quemUsa(a);
        if (l != null) _msg(l.isEmpty ? '$nome não é usado em lugar nenhum.' : '$nome é usado em: ${l.join(', ')}');
      case 'nome':
        await _renomearArquivo(a);
      case 'apagar':
        await _apagarArquivo(a);
    }
  }

  List<String>? _quemUsa(String a) {
    try {
      return ed.quemUsa(a);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return null;
    }
  }

  /// Renomear e apagar mexem em outras cenas e scripts no disco. Antes, grava o que está aberto; depois, relê os scripts e
  /// grava a cena, para nada no disco apontar para um arquivo que sumiu.
  Future<bool> _mexerEmArquivo(String a, String acao, String Function() f) async {
    if (ed.alterado || abertos.any((x) => x.alterado)) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => _DialogoConfirmar(titulo: 'Salvar antes?', texto: 'Para $acao, a cena e os scripts abertos precisam ser salvos.', rotuloOk: 'Salvar e continuar'),
      );
      if (ok != true || !mounted) return false;
      if (!_gravarScripts()) return false;
      await _salvarCena();
      if (!mounted || ed.alterado) return false;
    }
    final String fim;
    try {
      fim = f();
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return false;
    }
    if (ed.alterado) await _salvarCena();
    if (!mounted) return false;
    final velhos = <ScriptAberto>[];
    setState(() {
      _textosLidos.clear();
      for (var i = abertos.length - 1; i >= 0; i--) {
        final x = abertos[i];
        final era = 'scripts/${x.nome}' == a;
        final nome = era ? fim.split('/').last : x.nome;
        if (!era) {
          // Só relê os que o núcleo mudou: os outros ficam com o desfazer deles.
          try {
            if (ed.lerScript(x.nome) == x.controle.text) continue;
          } on ErroEditor {
            continue;
          }
        }
        velhos.add(x);
        abertos.removeAt(i);
        if (era && fim.isEmpty) {
          if (aba == x.nome) aba = null;
          continue;
        }
        if (aba == x.nome) aba = nome;
        try {
          abertos.insert(i, ScriptAberto(nome, ed.lerScript(nome)));
        } on ErroEditor {
          if (aba == nome) aba = null;
        }
      }
    });
    // os campos somem neste quadro; só depois os controladores podem ser liberados
    WidgetsBinding.instance.addPostFrameCallback((_) {
      for (final x in velhos) {
        x.controle.dispose();
      }
    });
    _atualizar(nomesTambem: true);
    return true;
  }

  Future<void> _renomearArquivo(String a) async {
    final arquivo = a.split('/').last, ponto = arquivo.lastIndexOf('.');
    final atual = arquivo.substring(0, ponto);
    final novo = await _pedirNome('Renomear $arquivo', atual, dica: 'nome', nota: 'Quem usa este arquivo passa a usar o nome novo.');
    if (novo == null || novo == atual || !mounted) return;
    if (await _mexerEmArquivo(a, 'renomear $arquivo', () => ed.arquivoRenomear(a, novo))) _msg('Renomeado: $novo${arquivo.substring(ponto)}');
  }

  Future<void> _apagarArquivo(String a) async {
    final l = _quemUsa(a);
    if (l == null) return;
    final nome = a.split('/').last;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoConfirmar(
        titulo: 'Apagar arquivo?',
        texto: '${l.isEmpty ? 'Nada usa “$nome”.' : '“$nome” é usado em: ${l.join(', ')}. Vai deixar de ser.'}\n'
            'O arquivo vai para a pasta .lixeira do projeto.',
        rotuloOk: 'Apagar',
      ),
    );
    if (ok != true || !mounted) return;
    final feito = await _mexerEmArquivo(a, 'apagar $nome', () {
      ed.arquivoExcluir(a);
      return '';
    });
    if (feito) _msg('Apagado: $nome');
  }

  void _abrirScript(String nome) {
    if (!abertos.any((a) => a.nome == nome)) {
      try {
        abertos.add(ScriptAberto(nome, ed.lerScript(nome)));
      } on ErroEditor catch (e) {
        _msg(e.mensagem, erro: true);
        return;
      }
    }
    setState(() => aba = nome);
  }

  ScriptAberto? get _scriptAtual {
    for (final a in abertos) {
      if (a.nome == aba) return a;
    }
    return null;
  }

  bool _gravarScript(ScriptAberto a) {
    try {
      ed.gravarScript(a.nome, a.controle.text);
      a.gravado = a.controle.text;
      _textosLidos.clear();
      _msg('Script salvo: scripts/${a.nome}');
      return true;
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return false;
    }
  }

  /// Grava todos os scripts com alterações; `false` se algum falhou.
  bool _gravarScripts() {
    var ok = true;
    for (final a in abertos) {
      if (a.alterado) ok = _gravarScript(a) && ok;
    }
    return ok;
  }

  Future<void> _fecharAba(ScriptAberto a) async {
    if (a.alterado) {
      final r = await showDialog<_Escolha>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _DialogoNaoSalvo(
            acao: 'fechar', arquivo: a.nome, texto: 'O script “${a.nome}” tem alterações que ainda não foram gravadas.'),
      );
      if (!mounted || r == null || r == _Escolha.cancelar) return;
      if (r == _Escolha.salvar && !_gravarScript(a)) return;
    }
    setState(() {
      abertos.remove(a);
      if (aba == a.nome) aba = null;
    });
    // o campo some neste quadro; só depois o controlador pode ser liberado
    WidgetsBinding.instance.addPostFrameCallback((_) => a.controle.dispose());
  }

  /// Antes de fechar o projeto ou sair: scripts abertos com alterações.
  Future<bool> _resolverScripts(String acao) async {
    if (!abertos.any((a) => a.alterado)) return true;
    final r = await showDialog<_Escolha>(
      context: context,
      barrierDismissible: false,
      builder: (_) =>
          _DialogoNaoSalvo(acao: acao, arquivo: null, texto: 'Há scripts com alterações não gravadas. Salvar antes de $acao?'),
    );
    if (!mounted || r == null || r == _Escolha.cancelar) return false;
    return r == _Escolha.descartar || _gravarScripts();
  }

  /// Cria a variável do jogo se ela ainda não existe (senão o script dá erro a cada passo).
  String? _garantirRanking(String nome) {
    if (!ed.projetoAtivo) {
      _msg('Os rankings precisam de um projeto: crie um ou abra o seu.', erro: true);
      return null;
    }
    final n = nomeDeRanking(nome);
    try {
      if (garantirRanking(ed.projetoTexto(1), n)) return n;
      _msg('No máximo $maxRankings rankings por jogo.', erro: true);
    } on FileSystemException catch (e) {
      _msg(e.message, erro: true);
    }
    return null;
  }

  void _garantirVariavel(String nome) => _garantirNoEstado('vars', nome, 0);

  void _garantirNoEstado(String chave, String nome, Object valor) {
    _tentar(() {
      final v = _objetoJson(ed.estadoJson())[chave];
      final mapa = v is Map ? Map<String, dynamic>.from(v) : <String, dynamic>{};
      if (mapa.containsKey(nome)) return;
      mapa[nome] = valor;
      ed.definirEstado(chave, jsonEncode(mapa));
    });
  }

  /// Nomes (sem a pasta) dos scripts de `estado.scripts`.
  List<String> _scriptsDaCena() {
    try {
      final l = _objetoJson(ed.estadoJson())['scripts'];
      return l is List ? [for (final s in l) if (s is String && s.startsWith('scripts/')) s.substring(8)] : const [];
    } on ErroEditor {
      return const [];
    }
  }

  void _ligarNaCena(String nome) {
    final l = _scriptsDaCena();
    final novo = l.contains(nome) ? [for (final s in l) if (s != nome) s] : [...l, nome];
    if (novo.length > 16) {
      _msg('No máximo 16 scripts por cena.', erro: true);
      return;
    }
    _tentar(() => ed.definirEstado('scripts', novo.isEmpty ? '' : jsonEncode([for (final s in novo) 'scripts/$s'])));
  }

  /// O que os blocos oferecem em cada campo, tirado da cena aberta.
  /// O que os blocos não têm como saber sozinhos: a cena. É o que mais faz um jogo "não fazer nada" sem dar erro.
  String? Function(Bloco) _avisoDoBloco(String script) {
    final q = quadro;
    final semFisica = <String>{}, comFisica = <String>{}, donos = <String>[];
    Json estado = const {};
    try {
      estado = _objetoJson(ed.estadoJson());
      // Uma cena enorme não pode deixar os blocos lentos.
      for (var i = 0; q != null && i < q.n && i < nomes.length && i < 1500; i++) {
        final c = _objetoJson(ed.componentesJson(q.id(i)));
        final dele = [nomes[i], if (c['Etiquetas'] case final List l) ...[for (final x in l) '$x']];
        (c.containsKey('Body') ? comFisica : semFisica).addAll(dele);
        if (scriptsDe[q.id(i)] == script && !c.containsKey('Body')) donos.add(nomes[i]);
      }
    } on ErroEditor {
      return (_) => null;
    }
    return (b) => avisoDaCena(b,
        donosSemFisica: donos, semFisica: semFisica.difference(comFisica), tela: estado['camera'] == null ? (telaW, telaH) : null);
  }

  List<String> _nomesParaBlocos(String fonte) {
    if (fonte == 'objeto') return [...nomes];
    try {
      if (fonte == 'copiavel') return {if (ed.projetoAtivo) ...ed.modelos(), ...nomes}.toList();
      if (fonte == 'mapa') return [for (var i = 0; i < (quadro?.n ?? 0) && i < nomes.length; i++) if (mapas.containsKey(quadro!.id(i))) nomes[i]];
      if (fonte == 'arma') {
        final a = _objetoJson(ed.estadoJson())['armas'];
        return a is Map ? [for (final k in a.keys) '$k'] : const [];
      }
      if (fonte == 'imagem') return ed.assets();
      if (fonte == 'ranking') return ed.projetoAtivo ? lerRankings(ed.projetoTexto(1)).keys.toList() : const [];
      if (fonte == 'nuvem') return nomesDaNuvem([for (final n in _scriptsDoProjeto()) ed.lerScript(n)]).toList();
      if (fonte == 'camada') return [for (final c in lerCamadas(_camadasDaCena())) c['id'] as String];
      if (fonte == 'script') return [for (final n in ed.scripts()) 'scripts/$n'];
      final estado = _objetoJson(ed.estadoJson());
      if (fonte == 'botao') return [...ModeloUi(estado).ids];
      List<String> chaves(Object? m) => m is Map ? [for (final k in m.keys) '$k'] : const [];
      switch (fonte) {
        case 'etiqueta':
          return {
            for (var i = 0; i < (quadro?.n ?? 0); i++)
              if (_objetoJson(ed.componentesJson(quadro!.id(i)))['Etiquetas'] case final List l) ...[for (final x in l) '$x'],
          }.toList();
        case 'cena':
          return [for (final c in cenas) c.nome];
        case 'dialogo':
          final d = estado['dialogos'];
          return chaves(d is Map ? d['falas'] : null);
        case 'missao':
          return [for (final k in chaves(estado['quests'])) if (!k.startsWith('_')) k];
        case 'recado':
          final d = estado['dialogos'], achados = <String>{'fim'};
          for (final falas in d is Map && d['falas'] is Map ? (d['falas'] as Map).values : const []) {
            for (final f in falas is List ? falas : const []) {
              if (f is! Map) continue;
              for (final x in [f, ...(f['escolhas'] as List? ?? const [])]) {
                if (x is Map && x['emitir'] is String) achados.add(x['emitir'] as String);
              }
            }
          }
          return achados.toList();
        case 'lista':
          final d = estado['dados'];
          return d is Map ? [for (final e in d.entries) if (e.value is List) '${e.key}'] : const [];
        case 'particulas':
          return {...particulasProntas, ...chaves(estado['particulas'])}.toList();
        case 'animacao':
          final s = sel;
          final a = s == null ? null : _objetoJson(ed.componentesJson(s))['Animacao'];
          return ['auto', ...chaves(a is Map ? a['animacoes'] : null)];
      }
      final m = estado[const {'variavel': 'vars', 'interface': 'interfaces', 'som': 'sons'}[fonte]];
      return m is Map ? [for (final k in m.keys) '$k'] : const [];
    } on ErroEditor {
      return const [];
    }
  }

  Future<void> _novoScript({bool blocos = false}) async {
    if (previa) return;
    var nome = await showDialog<String>(
      context: context,
      builder: (_) => DialogoNomeArquivo(
          titulo: blocos ? 'Novo script em blocos' : 'Novo script', dica: 'nave', sufixo: '.luau', aceitos: blocos ? const [] : const ['.rhai']),
    );
    if (nome == null || !mounted) return;
    // O player diferencia maiúsculas na extensão.
    final ponto = nome.lastIndexOf('.');
    nome = nome.substring(0, ponto) + nome.substring(ponto).toLowerCase();
    try {
      ed.criarScript(nome, blocos ? gravarBlocos([novoBloco('comecar')]) : (ehLua(nome) ? modeloScript : modeloScriptRhai));
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return;
    }
    _abrirScript(nome);
  }

  /// Recolhe/expande um nó. Recolher um nó que esconde a seleção passa a seleção para ele.
  void _alternarNo(int id, {bool? recolher}) {
    if (previa || !comFilhos.contains(id)) return;
    final r = recolher ?? !recolhidos.contains(id);
    if (r) {
      recolhidos.add(id);
      final s = sel;
      if (s != null && s != id && _descendeDe(s, id)) sel = id;
    } else {
      recolhidos.remove(id);
    }
    _atualizar(nomesTambem: true);
  }

  bool _descendeDe(int id, int ancestral) => _temAncestral(id, _mapaPais(), (x) => x == ancestral);

  /// Expande os ancestrais de `id` para que a linha fique visível.
  void _revelar(int id) {
    final q = quadro;
    if (q == null || recolhidos.isEmpty && pastas.isEmpty) return;
    final pai = {for (var i = 0; i < pais.length && i < q.n; i++) q.id(i): pais[i]};
    var x = pai[id] ?? 0;
    var mudou = false;
    for (var k = 0; x != 0 && k < 64; k++) {
      mudou = recolhidos.remove(x) || mudou;
      x = pai[x] ?? 0;
    }
    final pasta = _pastaDe(_raizDe(id));
    if (pasta != null) mudou = pastasAbertas.add(pasta) || mudou;
    if (mudou) _montarArvore();
  }

  /// Seta cima/baixo: seleciona a linha anterior/seguinte da árvore.
  void _moverSel(int d) {
    if (previa || linhas.isEmpty) return;
    final q = quadro;
    if (q == null) return;
    final ids = [for (final l in linhas) q.id(l.i)];
    final k = sel == null ? -1 : ids.indexOf(sel!);
    final alvo = k < 0 ? (d > 0 ? 0 : ids.length - 1) : (k + d).clamp(0, ids.length - 1);
    _selecionarId(ids[alvo]);
  }

  void _setaLado(bool direita) {
    final s = sel;
    if (previa || s == null) return;
    if (direita) {
      if (recolhidos.contains(s)) {
        _alternarNo(s, recolher: false);
      } else if (comFilhos.contains(s)) {
        _moverSel(1);
      }
    } else if (comFilhos.contains(s) && !recolhidos.contains(s)) {
      _alternarNo(s, recolher: true);
    } else {
      final i = _indiceDe(s);
      final p = i < 0 ? 0 : pais[i];
      if (p != 0) _selecionarId(p);
    }
  }

  int _indiceDe(int id) {
    final q = quadro;
    if (q == null) return -1;
    for (var i = 0; i < q.n && i < pais.length; i++) {
      if (q.id(i) == id) return i;
    }
    return -1;
  }

  Future<void> _renomear(int id) async {
    if (previa) return;
    final i = _indiceDe(id);
    final atual = i >= 0 && i < nomes.length ? nomes[i] : '';
    final novo = await _pedirNome('Renomear objeto', atual, dica: 'nome', nota: 'É por ele que os scripts acham o objeto.');
    if (novo == null || novo == atual || !mounted) return;
    _tentar(() => ed.nome(id, novo), nomesTambem: true);
  }

  void _renomearSel() {
    final s = sel;
    if (s != null) _renomear(s);
  }

  /// Torna `id` filho de `pai` (0 = raiz). A posição visual é preservada pelo Rust.
  void _reparentar(int id, int pai) {
    if (previa || id == pai) return;
    _tentar(() {
      ed.definirPai(id, pai);
      sel = id;
    }, ok: pai == 0 ? 'Removido do pai' : 'Agora é filho de ${_nomeDe(pai)}', nomesTambem: true);
  }

  String _nomeDe(int id) {
    final q = quadro;
    if (q == null) return '$id';
    for (var i = 0; i < nomes.length && i < q.n; i++) {
      if (q.id(i) == id) return nomes[i];
    }
    return '$id';
  }

  /// Menu de contexto no estilo do editor: posição fixa no ponto do clique, dentro da janela. O `Material` dá o
  /// estilo de texto certo (sem ele o Flutter sublinha tudo de amarelo).
  Future<T?> _menuContexto<T>(Offset pos, List<_ItemMenu<T>> itens, {double largura = 250}) {
    final tela = MediaQuery.of(context).size;
    final alt = (itens.fold<double>(10, (s, i) => s + i.altura)).clamp(0.0, tela.height).toDouble();
    final x = pos.dx.clamp(0.0, (tela.width - largura).clamp(0.0, tela.width)).toDouble();
    final y = pos.dy.clamp(0.0, (tela.height - alt).clamp(0.0, tela.height)).toDouble();
    return showGeneralDialog<T>(
      context: context,
      barrierDismissible: true,
      barrierLabel: 'fechar',
      barrierColor: Colors.transparent,
      transitionDuration: Duration.zero,
      pageBuilder: (ctx, _, __) => Stack(children: [
        Positioned(
          left: x,
          top: y,
          width: largura,
          height: alt,
          child: Material(
            color: Cores.painel,
            elevation: 8,
            clipBehavior: Clip.antiAlias,
            shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(8), side: BorderSide(color: Cores.linha)),
            child: ListView(
              padding: const EdgeInsets.symmetric(vertical: 4),
              children: [
                for (final it in itens)
                  if (it.valor == null)
                    Container(
                      height: it.altura,
                      alignment: Alignment.bottomLeft,
                      padding: const EdgeInsets.fromLTRB(12, 0, 12, 4),
                      decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
                      child: Text(it.rotulo, overflow: TextOverflow.ellipsis, style: rotulo()),
                    )
                  else
                    InkWell(
                      hoverColor: Cores.sobre,
                      onTap: it.ativo ? () => Navigator.of(ctx).pop(it.valor) : null,
                      child: Container(
                        height: it.altura,
                        padding: const EdgeInsets.symmetric(horizontal: 10),
                        child: Row(children: [
                          SizedBox(
                            width: 28,
                            child: it.icone == null
                                ? null
                                : Align(
                                    alignment: Alignment.centerLeft,
                                    child: Icon(it.icone, size: 17, color: it.ativo ? Cores.fraco : Cores.fraco.withValues(alpha: 0.5)),
                                  ),
                          ),
                          Expanded(
                            child: Text(
                              it.rotulo,
                              overflow: TextOverflow.ellipsis,
                              style: TextStyle(fontSize: 13, color: it.ativo ? Cores.texto : Cores.fraco),
                            ),
                          ),
                          if (it.atalho != null) Text(it.atalho!, style: letra(11.5, Cores.fraco)),
                        ]),
                      ),
                    ),
              ],
            ),
          ),
        ),
      ]),
    );
  }

  /// Converte uma posição da janela para a do editor (que pode estar ampliado).
  Offset _local(Offset global) => (Navigator.of(context).context.findRenderObject()! as RenderBox).globalToLocal(global);

  Future<void> _menuDe(int id, Offset pos, {List<int> sob = const []}) async {
    if (previa) return;
    // No mapa, o menu é o de quem já está escolhido, se estiver debaixo do ponteiro.
    if (sel != null && sob.contains(sel)) id = sel!;
    if (!_todos.contains(id)) _selecionarId(id); // mantém a seleção de vários
    final tem = ed.pai(id) != 0;
    final script = _arquivoDoScript(_objetoJson(ed.componentesJson(id))['Script']);
    final raros = [
      if (ed.projetoAtivo) const _ItemMenu('modelo', 'Guardar como modelo…', icone: Icons.widgets_outlined),
      const _ItemMenu('pasta', 'Pôr numa pasta…', icone: Icons.folder_outlined),
      const _ItemMenu('camada', 'Mudar de camada…', icone: Icons.layers_outlined),
      const _ItemMenu('filho', 'Tornar filho de…', icone: Icons.subdirectory_arrow_right),
      _ItemMenu('raiz', 'Remover do pai', ativo: tem, icone: Icons.north_west),
    ];
    var r = await _menuContexto<String>(pos, [
      if (sob.length > 1) ...[
        const _ItemMenu.secao('Escolher aqui'),
        for (final s in sob.take(8)) _ItemMenu('sob-$s', _nomeDe(s), icone: s == id ? Icons.check : icones[s]),
      ],
      _ItemMenu.secao(_nomeDe(id)),
      if (script != null) ...[
        _ItemMenu('script', 'Abrir o script', icone: Icons.code),
        const _ItemMenu('sem-script', 'Remover o script', icone: Icons.code_off),
      ],
      _ItemMenu('novo', 'Adicionar filho…', icone: Icons.add),
      _ItemMenu('nome', 'Renomear', icone: Icons.edit_outlined, atalho: 'F2'),
      _ItemMenu('dup', 'Duplicar', icone: Icons.copy, atalho: 'Ctrl+D'),
      _ItemMenu('copiar', 'Copiar', icone: Icons.content_copy, atalho: 'Ctrl+C'),
      if (modoCompleto.value) ...raros else const _ItemMenu('mais', 'Mais…', icone: Icons.more_horiz),
      _ItemMenu('del', 'Apagar…', icone: Icons.delete_outline, atalho: 'Del'),
    ]);
    if (r == 'mais' && mounted) r = await _menuContexto<String>(pos, [_ItemMenu.secao(_nomeDe(id)), ...raros]);
    if (!mounted || r == null) return;
    if (r.startsWith('sob-')) {
      final s = int.parse(r.substring(4));
      _revelar(s);
      return _selecionarId(s);
    }
    switch (r) {
      case 'script':
        _abrirScript(script!);
      case 'sem-script':
        _tirarScript(id);
      case 'novo':
        await _criarObjeto(pai: id);
      case 'nome':
        await _renomear(id);
      case 'dup':
        _duplicarSel();
      case 'copiar':
        _copiar();
      case 'modelo':
        await _guardarModelo(id);
      case 'pasta':
        await _menuPasta(id, pos + const Offset(12, 12));
      case 'camada':
        await _menuCamada(id, pos + const Offset(12, 12));
      case 'del':
        _apagarSel();
      case 'raiz':
        _reparentar(id, 0);
      case 'filho':
        final q = quadro!;
        final cand = <(int, String)>[
          for (var i = 0; i < nomes.length && i < q.n; i++)
            if (q.id(i) != id && q.id(i) != ed.pai(id)) (q.id(i), nomes[i]),
        ];
        if (cand.isEmpty) {
          _msg('Não há outro objeto para ser pai', erro: true);
          return;
        }
        final esc = await _menuContexto<int>(
          pos + const Offset(12, 12),
          [for (final (cid, nome) in cand) _ItemMenu(cid, '$nome  #$cid')],
          largura: 230,
        );
        if (esc != null && mounted) _reparentar(id, esc);
    }
  }

  void _tentar(void Function() f, {String? ok, bool nomesTambem = false}) {
    try {
      f();
      if (ok != null) _msg(ok);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    _atualizar(nomesTambem: nomesTambem);
  }

  // ---------- arquivo ----------

  static const _tipos = [XTypeGroup(label: 'cena.json', extensions: ['json'])];

  /// `true` se pode seguir: sem alterações pendentes, ou depois de salvar/descartar a pedido do usuário.
  Future<bool> _podeDescartar(String acao) async {
    if (!ed.alterado) return true;
    final r = await showDialog<_Escolha>(
      context: context,
      barrierDismissible: false,
      builder: (_) => _DialogoNaoSalvo(acao: acao, arquivo: arquivo?.split(RegExp(r'[\\/]')).last),
    );
    if (!mounted || r == null || r == _Escolha.cancelar) return false;
    if (r == _Escolha.descartar) return true;
    if (previa) _parar();
    await _salvarCena();
    return !ed.alterado;
  }

  Future<AppExitResponse> _aoSair() async => await _resolverScripts('sair') && mounted && await _podeDescartar('sair')
      ? AppExitResponse.exit
      : AppExitResponse.cancel;

  Future<void> _novo() async {
    if (previa || ed.projetoAtivo) return;
    if (!await _podeDescartar('criar uma cena nova')) return;
    final velho = ed;
    ed = velho.novoEditor();
    velho.liberar();
    sel = null;
    arquivo = null;
    _atualizar(nomesTambem: true);
    _msg('Cena nova (vazia).');
  }

  Future<void> _fecharProjeto() async {
    if (previa) return;
    if (!await _resolverScripts('fechar o projeto') || !mounted) return;
    if (!await _podeDescartar('fechar o projeto')) return;
    widget.aoFechar?.call();
  }

  Future<void> _abrir() async {
    if (previa || ed.projetoAtivo) return;
    if (!await _podeDescartar('abrir outra cena')) return;
    final f = await openFile(acceptedTypeGroups: _tipos);
    if (f == null) return;
    sel = null;
    _tentar(() {
      ed.abrir(f.path);
      arquivo = f.path;
    }, ok: 'Aberto: ${f.path}', nomesTambem: true);
    _enquadrar();
  }

  Future<void> _salvar() async {
    final script = _scriptAtual;
    if (script != null) return _salvarComScript(script);
    await _salvarCena();
  }

  /// Salvar com um script aberto grava também a cena: senão o Jogar perguntaria logo a seguir.
  Future<void> _salvarComScript(ScriptAberto a) async {
    if (!_gravarScript(a) || !ed.alterado || !ed.projetoAtivo) return;
    await _salvarCena();
    if (!ed.alterado) _msg('Script e cena salvos: scripts/${a.nome}');
  }

  Future<void> _salvarCena() async {
    if (previa) return;
    // com projeto aberto o núcleo recusa caminho: a cena salva onde ela já está
    final projeto = ed.projetoAtivo;
    if (!projeto && arquivo == null) return _salvarComo();
    _tentar(() => ed.salvar(projeto ? null : arquivo), ok: 'Salvo (contrato válido).');
    if (projeto && ed.cenaAtual == ed.projetoTexto(2)) await _gravarCapa('${ed.projetoTexto(1)}${Platform.pathSeparator}capa.png');
  }

  /// A imagem do jogo na tela inicial: a cena como está no editor, sem linhas nem seleção.
  Future<void> _gravarCapa(String caminho) async {
    if (quadro == null || quadro!.n == 0) return;
    try {
      const w = 480.0, h = 270.0;
      final vista = VistaViewport()..enquadrar(const Size(w, h), telaW, telaH);
      // A tela do jogo enche a capa, sem margem.
      final k = math.max(w / telaW, h / telaH);
      vista
        ..zoom = k
        ..pan = Offset((w - telaW * k) / 2, (h - telaH * k) / 2);
      final gravador = ui.PictureRecorder();
      _pintorDoMapa(vista, soMapa: true).paint(Canvas(gravador), const Size(w, h));
      final img = await gravador.endRecording().toImage(w.round(), h.round());
      final png = await img.toByteData(format: ui.ImageByteFormat.png);
      img.dispose();
      if (png != null) await File(caminho).writeAsBytes(png.buffer.asUint8List());
    } on FileSystemException {
      // sem capa, a tela inicial mostra a letra do projeto
    }
  }

  Future<void> _salvarComo() async {
    if (previa) return;
    final l = await getSaveLocation(suggestedName: 'cena.json', acceptedTypeGroups: _tipos);
    if (l == null) return;
    _tentar(() {
      ed.salvar(l.path);
      arquivo = l.path;
    }, ok: 'Salvo (contrato válido).');
  }

  // ---------- cenas ----------

  void _recarregarCenas() {
    try {
      cenas = ed.cenas();
      final atual = ed.cenaAtual;
      if (cenaSel == null || !cenas.any((c) => c.nome == cenaSel)) cenaSel = atual;
      cenasAbertas.removeWhere((n) => !cenas.any((c) => c.nome == n));
      if (atual.isNotEmpty && !cenasAbertas.contains(atual)) cenasAbertas.add(atual);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
  }

  void _depoisDeTrocar() {
    sel = null;
    arquivo = ed.projetoTexto(3);
    cenaSel = ed.cenaAtual;
    _recarregarCenas();
    _atualizar(nomesTambem: true);
    _enquadrar();
  }

  Future<String?> _pedirNome(String titulo, String inicial, {String? dica, String? nota}) => showDialog<String>(
        context: context,
        builder: (_) => _DialogoNome(titulo: titulo, inicial: inicial, dica: dica, nota: nota),
      );

  Future<void> _cenaAbrir(String nome) async {
    if (previa || nome == ed.cenaAtual) return;
    if (!await _podeDescartar('abrir a cena “$nome”')) return;
    try {
      ed.cenaAbrir(nome, forcar: ed.alterado);
      _depoisDeTrocar();
      _msg('Cena aberta: $nome');
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
  }

  Future<void> _cenaNova() async {
    if (previa) return;
    final nome = await _pedirNome('Nova cena', '');
    if (nome == null || !mounted) return;
    if (!await _podeDescartar('criar a cena “$nome”')) return;
    try {
      ed.cenaCriar(nome, forcar: ed.alterado);
      _depoisDeTrocar();
      _msg('Cena criada: $nome');
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
  }

  Future<void> _cenaRenomear(String de) async {
    if (previa) return;
    final para = await _pedirNome('Renomear cena “$de”', de);
    if (para == null || para == de || !mounted) return;
    final aberta = de == ed.cenaAtual;
    if (aberta && !await _podeDescartar('renomear a cena “$de”')) return;
    try {
      ed.cenaRenomear(de, para, forcar: aberta && ed.alterado);
      // Os scripts no disco já foram acertados; os que estão abertos também mudam aqui.
      for (final a in abertos) {
        final salvo = !a.alterado;
        var t = a.controle.text;
        for (final (antes, fim) in const [('ir_para("', '"'), ("ir_para('", "'"), ('"t":"cena","n":"', '"')]) {
          t = t.replaceAll('$antes$de$fim', '$antes$para$fim');
        }
        if (t == a.controle.text) continue;
        a.controle.text = t;
        if (a.blocos != null) a.blocos = lerBlocos(t);
        if (salvo) a.gravado = t;
      }
      final k = cenasAbertas.indexOf(de);
      if (k >= 0) cenasAbertas[k] = para;
      if (aberta) {
        _depoisDeTrocar();
      } else {
        cenaSel = para;
        _recarregarCenas();
        if (mounted) setState(() {});
      }
      _msg('Cena renomeada: $de → $para');
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
  }

  Future<void> _cenaExcluir(String nome) async {
    if (previa) return;
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoConfirmar(
        titulo: 'Excluir cena?',
        texto: 'Excluir a cena “$nome”?\nO arquivo cenas/$nome.json será apagado e não há como desfazer.',
        rotuloOk: 'Excluir',
      ),
    );
    if (ok != true || !mounted) return;
    try {
      ed.cenaExcluir(nome);
      cenaSel = ed.cenaAtual;
      _recarregarCenas();
      _msg('Cena excluída: $nome');
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    if (mounted) setState(() {});
  }

  void _cenaInicial(String nome) {
    _telaDaCena = null;
    try {
      ed.cenaDefinirInicial(nome);
      _recarregarCenas();
      _msg('Cena inicial: $nome');
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    if (mounted) setState(() {});
  }

  // ---------- play (outra janela) ----------

  String? _caminhoPlayer() {
    final env = Platform.environment['MOTOR_PLAYER'];
    if (env != null && File(env).existsSync()) return env;
    final dir = File(Platform.resolvedExecutable).parent.path;
    final nome = Platform.isWindows ? 'player.exe' : 'player';
    final f = File('$dir${Platform.pathSeparator}$nome');
    return f.existsSync() ? f.path : null;
  }

  /// Formatos do "Jogar no celular": rótulo e tamanho da janela do player.
  static const _aparelhos = [
    // O player vira a janela sozinho quando o jogo é em pé.
    ('900x405', 'Celular (20:9)', Icons.smartphone),
    ('800x450', 'Celular (16:9)', Icons.smartphone),
    ('960x720', 'Tablet (4:3)', Icons.tablet_android),
  ];

  void _mostrarErroDoPlayer(String texto) {
    showDialog<void>(
      context: context,
      builder: (ctx) => AlertDialog(
        backgroundColor: Cores.painel,
        title: Text(tituloDoErro(texto)),
        content: SizedBox(width: 560, child: SingleChildScrollView(child: SelectableText(texto, style: mono(12, Cores.texto)))),
        actions: [Botao('Fechar', onPressed: () => Navigator.of(ctx).pop())],
      ),
    );
  }

  Future<void> _playCelular(Offset pos) async {
    final tamanho = await _menuContexto<String>(pos, [
      _ItemMenu.secao(telaH > telaW ? 'Jogar no celular em pé (simulado)' : 'Jogar no celular deitado (simulado)'),
      for (final a in _aparelhos) _ItemMenu(a.$1, a.$2, icone: a.$3),
    ]);
    if (tamanho != null && mounted) await _play(celular: tamanho);
  }

  Future<void> _play({String? celular, String? lingua}) async {
    if (previa) _parar();
    if (!_gravarScripts()) return;
    if (ed.alterado) {
      final r = await showDialog<_EscolhaPlay>(
        context: context,
        barrierDismissible: false,
        builder: (_) => _DialogoPlay(cena: ed.projetoAtivo ? ed.cenaAtual : _nomeDaCena()),
      );
      if (!mounted || r == null || r == _EscolhaPlay.cancelar) return;
      if (r == _EscolhaPlay.salvar) {
        aba = null;
        await _salvar();
        if (ed.alterado) return;
      }
    }
    final exe = _caminhoPlayer();
    if (exe == null) {
      _msg('Player não encontrado: ponha player.exe ao lado do editor (ou defina MOTOR_PLAYER).', erro: true);
      return;
    }
    if (!_identificarProjeto()) return;
    Directory? base;
    try {
      _jogo?.kill();
      base = await Directory.systemTemp.createTemp('motor_play_');
      final pasta = '${base.path}${Platform.pathSeparator}jogo';
      ed.exportar(pasta);
      final arqErros = '${base.path}${Platform.pathSeparator}erros.json';
      final vivo = '${base.path}${Platform.pathSeparator}ao_vivo.json';
      final agora = ed.cenaJson();
      File(vivo).writeAsStringSync(agora);
      final p = await Process.start(exe, ['--jogo', pasta, hudPlay ? '--hud' : '--sem-hud', '--erros', arqErros, '--ao-vivo', vivo, '--pasta-save', '$_pastaDoUsuario${Platform.pathSeparator}testes', if (celular != null) ...['--celular', celular], if (lingua != null) ...['--lingua', lingua]]);
      _jogo = p;
      _vivo = (arquivo: vivo, cena: ed.projetoAtivo ? ed.cenaAtual : '', texto: agora);
      _iniciarLeituraErros(arqErros);
      final erro = StringBuffer();
      p.stderr.transform(utf8.decoder).listen(erro.write);
      p.stdout.drain<void>();
      _msg('Jogo aberto. O que você mudar aqui aparece nele na hora.');
      final b = base;
      p.exitCode.then((c) async {
        final atual = identical(_jogo, p);
        if (atual) {
          _jogo = null;
          _vivo = null;
          _lerErros?.cancel();
          await _lerArquivoErros(arqErros);
        }
        if (mounted) {
          _msg(c == 0 ? 'Player fechado.' : 'Player saiu com erro $c: ${erro.toString().trim()}', erro: c != 0);
          if (c != 0 && atual) {
            _mostrarErroDoPlayer(erro.toString().trim());
          } else if (atual && errosJogo.temErros) {
            unawaited(_mostrarErros());
          }
        }
        try {
          await b.delete(recursive: true);
        } catch (_) {}
      });
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      _limpar(base);
    } on IOException catch (e) {
      _msg('Não foi possível abrir o player: $e', erro: true);
      _limpar(base);
    }
  }

  /// O jogo aberto pelo Play: para onde mandar as mudanças, de que cena ele é e a última versão mandada.
  ({String arquivo, String cena, String texto})? _vivo;
  Timer? _mandar;

  /// Junta as mudanças de um instante (arrastar muda dezenas de vezes por segundo) e manda a cena para o jogo.
  void _agendarAoVivo() {
    if (_vivo == null || previa || (_mandar?.isActive ?? false)) return;
    _mandar = Timer(const Duration(milliseconds: 150), () {
      final v = _vivo;
      if (!mounted || v == null || previa || (ed.projetoAtivo ? ed.cenaAtual : '') != v.cena) return;
      try {
        final t = ed.cenaJson();
        if (t == v.texto) return;
        // Troca de uma vez: o player nunca lê um arquivo pela metade.
        File('${v.arquivo}.novo')
          ..writeAsStringSync(t)
          ..renameSync(v.arquivo);
        _vivo = (arquivo: v.arquivo, cena: v.cena, texto: t);
      } on ErroEditor {
        // a próxima mudança manda de novo
      } on FileSystemException {
        // o player estava lendo: tenta de novo logo
        _mandar = null;
        _agendarAoVivo();
      }
    });
  }

  /// Zera o contador e passa a ler o arquivo de erros do player uma vez por segundo enquanto o jogo roda.
  void _iniciarLeituraErros(String arquivo) {
    _lerErros?.cancel();
    errosJogo = ErrosJogo.vazio;
    _playJaRodou = true;
    _lerErros = Timer.periodic(const Duration(seconds: 1), (_) => _lerArquivoErros(arquivo));
    if (mounted) setState(() {});
  }

  Future<void> _lerArquivoErros(String arquivo) async {
    try {
      final f = File(arquivo);
      if (!f.existsSync()) return;
      final novo = ErrosJogo.ler(await f.readAsString());
      if (novo == null || !mounted) return;
      if (novo.total != errosJogo.total || novo.itens.length != errosJogo.itens.length) {
        final primeiro = !errosJogo.temErros && novo.itens.isNotEmpty;
        setState(() => errosJogo = novo);
        if (primeiro) _msg('O jogo tem um erro: ${novo.itens.first.mensagem}', erro: true);
      }
    } on IOException {
      // o player pode estar gravando agora: tenta de novo no próximo segundo
    }
  }

  Future<void> _mostrarErros() => showDialog<void>(
        context: context,
        builder: (_) => DialogoErros(erros: errosJogo, jogoAberto: _jogo != null),
      );

  void _limpar(Directory? d) {
    try {
      d?.deleteSync(recursive: true);
    } catch (_) {}
  }

  // ---------- prévia embutida ----------

  void _tick(Duration t) {
    final dt = (t - _ultimo).inMicroseconds / 1e6;
    _ultimo = t;
    if (!tocando || !previa) return;
    try {
      ed.previaAvancar(dt);
      quadro = ed.itensPrevia();
      if (mounted) setState(() {});
    } on ErroEditor catch (e) {
      _parar();
      _msg(e.mensagem, erro: true);
    }
  }

  void _iniciarPrevia() {
    if (!_gravarScripts()) return;
    aba = null;
    try {
      ed.previaIniciar();
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
      return;
    }
    previa = true;
    tocando = true;
    sel = null;
    _ultimo = Duration.zero;
    if (_ticker.isActive) _ticker.stop();
    _ticker.start();
    _atualizar();
    _msg('Prévia rodando (runtime real).');
  }

  void _parar() {
    if (_ticker.isActive) _ticker.stop();
    try {
      ed.previaParar();
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    previa = false;
    tocando = false;
    _atualizar(nomesTambem: true);
  }

  // ---------- edição ----------

  void _selecionarId(int id) {
    if (previa) return;
    sel = id;
    extras.clear();
    _atualizar();
    _focoVp.requestFocus();
  }

  /// Janela "Criar objeto". Com [pai], o novo objeto nasce perto dele e vira filho.
  /// Botão direito na cena (sem arrastar): menu do objeto ou do lugar clicado.
  Future<void> _menuDaCena(Offset local, Offset global) async {
    if (previa || _pintura) return;
    final mundo = _mundo(local);
    int? id;
    try {
      id = _escolher(mundo);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    }
    if (id != null) return _menuDe(id, _local(global), sob: _sob(mundo));
    final r = await _menuContexto<String>(_local(global), [
      const _ItemMenu('criar', 'Criar objeto aqui…', icone: Icons.add),
      _ItemMenu('colar', 'Colar aqui', ativo: _copiados.isNotEmpty, icone: Icons.content_paste, atalho: 'Ctrl+V'),
      _ItemMenu('tudo', 'Selecionar tudo', icone: Icons.select_all, atalho: 'Ctrl+A'),
      _ItemMenu('ver', 'Ver a tela toda', icone: Icons.center_focus_strong_outlined, atalho: 'Home'),
      _ItemMenu('desfazer', 'Desfazer', ativo: ed.podeDesfazer, icone: Icons.undo, atalho: 'Ctrl+Z'),
      _ItemMenu('refazer', 'Refazer', ativo: ed.podeRefazer, icone: Icons.redo, atalho: 'Ctrl+Y'),
      _ItemMenu('jogar', 'Jogar', icone: Icons.play_arrow, atalho: 'F5'),
    ]);
    if (!mounted || r == null) return;
    switch (r) {
      case 'criar':
        await _criarObjeto(em: mundo);
      case 'colar':
        _colar(em: mundo);
      case 'tudo':
        _selecionarTudo();
      case 'ver':
        _enquadrar();
      case 'desfazer':
        _desfazer();
      case 'refazer':
        _refazer();
      case 'jogar':
        await _play();
    }
  }

  Future<void> _criarObjeto({int? pai, Offset? em}) async {
    if (previa) return;
    final semProjeto = ed.projetoAtivo ? null : 'Precisa de um projeto aberto';
    final tipo = await showDialog<String>(
      context: context,
      builder: (_) => DialogoEscolha(
        titulo: pai == null ? 'Criar objeto' : 'Criar filho de ${_nomeDe(pai)}',
        opcoes: [
          const Opcao('retangulo', 'Retângulo', 'Só a forma e a cor', 'Básico', Icons.crop_square),
          const Opcao('circulo', 'Círculo', 'Bola de qualquer cor e tamanho', 'Básico', Icons.circle_outlined),
          Opcao('sprite', 'Sprite', 'Imagem PNG do projeto', 'Básico', Icons.image_outlined, motivo: semProjeto),
          const Opcao('texto', 'Texto', 'Placa, nome ou aviso escrito no mapa', 'Básico', Icons.title),
          const Opcao('jogador', 'Jogador', 'Anda pelas setas, WASD ou toque', 'Personagens', Icons.person,
              cor: Color(0xFF57B3F5)),
          const Opcao('inimigo', 'Inimigo', 'Persegue o jogador', 'Personagens', Icons.pest_control,
              cor: Color(0xFFE05C50)),
          const Opcao('chao', 'Chão ou parede', 'Sólido e parado', 'Mundo', Icons.view_agenda_outlined,
              cor: Color(0xFFA9815A)),
          const Opcao('coletavel', 'Coletável', 'Some quando o jogador encosta', 'Mundo', Icons.paid_outlined,
              cor: Color(0xFFFFD640)),
          const Opcao('luz', 'Luz', 'Ilumina a cena escura. Não se vê, só acende', 'Mundo', Icons.lightbulb_outline,
              cor: Color(0xFFFFDCA0)),
          const Opcao('sensor', 'Área sensora', 'Avisa quando algo entra, sem bloquear', 'Mundo', Icons.sensors,
              cor: Color(0xFF9678DC)),
          for (final m in _modelos()) Opcao('modelo:$m', m, 'Modelo deste projeto', 'Meus modelos', Icons.widgets_outlined),
        ],
      ),
    );
    if (tipo == null || !mounted || previa) return;
    aba = null;
    if (tipo.startsWith('modelo:')) {
      _porModelo(tipo.substring(7), em: em);
      final novo = sel;
      if (pai != null && novo != null && novo != pai) _reparentar(novo, pai);
    } else if (tipo == 'sprite') {
      await _adicionarSprite(em: em);
      final novo = sel;
      if (pai != null && novo != null && novo != pai) _reparentar(novo, pai);
    } else {
      var c = em ?? _mundo(Offset(_caixa.width / 2, _caixa.height / 2));
      if (pai != null) {
        final p = ed.propriedades(pai);
        c = Offset(p.x + p.w / 2 + 24, p.y);
      }
      final pronto = objetosProntos[tipo];
      _grupo(() {
        sel = ed.criar(c.dx.roundToDouble(), c.dy.roundToDouble());
        if (pronto != null) {
          final id = sel!;
          ed.nome(id, pronto.nome);
          ed.tamanho(id, pronto.w, pronto.h);
          ed.cor(id, pronto.cor[0], pronto.cor[1], pronto.cor[2]);
          for (final e in pronto.comps.entries) {
            ed.definirComponente(id, e.key, e.value);
          }
          if (pronto.comps.containsKey('Controller') || pronto.comps.containsKey('Script')) ed.velocidade(id, 0, 0);
        }
        if (pai != null) ed.definirPai(sel!, pai);
      }, nomesTambem: true);
      extras.clear();
      if (sel != null) _revelar(sel!);
      _atualizar(nomesTambem: true);
    }
    _focoVp.requestFocus();
  }

  void _expandirTudo(bool expandir) {
    if (expandir) {
      recolhidos.clear();
    } else {
      recolhidos.addAll(comFilhos);
      sel = null;
      extras.clear();
    }
    _atualizar(nomesTambem: true);
  }

  void _apagarSel() {
    _confirmarApagar();
  }

  Future<void> _confirmarApagar() async {
    final s = sel;
    if (previa || s == null) return;
    final alvo = _raizesSel();
    final marca = _todos;
    final varios = marca.length > 1;
    final confirmar = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoConfirmar(
        titulo: varios ? 'Apagar objetos?' : 'Apagar objeto?',
        texto: varios
            ? 'Apagar os ${marca.length} objetos selecionados e seus dependentes? Essa ação poderá ser desfeita de uma vez.'
            : 'Apagar o objeto selecionado e seus dependentes? Essa ação poderá ser desfeita.',
        rotuloOk: 'Apagar',
      ),
    );
    if (!mounted || confirmar != true || previa || sel != s || _todos.length != marca.length || !_todos.containsAll(marca)) return;
    sel = null;
    extras.clear();
    if (alvo.length == 1) {
      _tentar(() => ed.apagar(alvo.first), nomesTambem: true);
    } else {
      _grupo(() {
        for (final id in alvo) {
          ed.apagar(id);
        }
      }, nomesTambem: true);
    }
  }

  void _desfazer() {
    if (previa || !ed.podeDesfazer) return;
    _tentar(ed.desfazer, nomesTambem: true);
  }

  void _refazer() {
    if (previa || !ed.podeRefazer) return;
    _tentar(ed.refazer, nomesTambem: true);
  }

  // ---------- copiar, colar e modelos ----------

  /// Objetos copiados, com os filhos. Continuam aqui ao trocar de cena.
  final List<String> _copiados = [];

  void _copiar() {
    final alvo = _raizesSel();
    if (previa || alvo.isEmpty) return;
    _tentar(() {
      final l = [for (final id in alvo) ed.arvore(id)];
      _copiados
        ..clear()
        ..addAll(l);
    }, ok: alvo.length == 1 ? 'Copiado. Ctrl+V cola, até em outra cena.' : '${alvo.length} objetos copiados.');
  }

  /// Cola com o primeiro objeto em [em]; os outros guardam a distância dele.
  void _colar({Offset? em}) {
    if (previa || _copiados.isEmpty) return;
    (double, double) lugar(String a) {
      final t = ((jsonDecode(a) as List).first as Map)['Transform'] as Map;
      return ((t['x'] as num).toDouble(), (t['y'] as num).toDouble());
    }

    final (bx, by) = lugar(_copiados.first);
    final c = em ?? Offset(bx + 16, by + 16);
    final novos = <int>[];
    _grupo(() {
      for (final a in _copiados) {
        final (x, y) = lugar(a);
        novos.add(ed.inserir(a, (c.dx + x - bx).roundToDouble(), (c.dy + y - by).roundToDouble()));
      }
    }, nomesTambem: true);
    if (novos.isEmpty) return;
    sel = novos.last;
    extras
      ..clear()
      ..addAll(novos.take(novos.length - 1));
    _atualizar();
  }

  Future<void> _guardarModelo(int id) async {
    final marca = _componentesDe(id)['CopiaDe'];
    final antes = marca is Map ? '${marca['nome']}' : _nomeDe(id);
    final nome = (await _pedirNome('Guardar como modelo', antes,
            dica: 'arvore', nota: 'Põe no mapa quantas vezes quiser, ou cria nos blocos e no Lua por este nome.'))
        ?.trim();
    if (nome == null || nome.isEmpty || !mounted) return;
    var trocar = false;
    if (_modelos().contains(nome)) {
      trocar = await showDialog<bool>(
            context: context,
            builder: (_) => _DialogoConfirmar(titulo: 'Trocar o modelo?', texto: 'Já existe o modelo “$nome”. Trocar por este objeto?', rotuloOk: 'Trocar'),
          ) ??
          false;
      if (!trocar || !mounted) return;
    }
    _tentar(() => ed.modeloGravar(id, nome, trocar: trocar), ok: 'Modelo guardado: $nome');
    if (trocar && ed.modeloCopias(nome) > 0) await _atualizarCopias(nome);
  }

  List<String> _modelos() {
    try {
      return ed.projetoAtivo ? ed.modelos() : const [];
    } on ErroEditor {
      return const [];
    }
  }

  Future<void> _atualizarCopias(String nome) async {
    final n = ed.modeloCopias(nome);
    if (n == 0) return _msg('Nenhuma cópia de “$nome” nesta cena.');
    final ok = await showDialog<bool>(
      context: context,
      builder: (_) => _DialogoConfirmar(
        titulo: 'Atualizar as cópias?',
        texto: 'Refazer ${n == 1 ? 'a cópia' : 'as $n cópias'} de “$nome” desta cena como o modelo é agora?\n'
            'Cada uma fica com o nome e o lugar dela. O que você mudou só nelas volta a ser como o modelo.',
        rotuloOk: 'Atualizar',
      ),
    );
    if (ok != true || !mounted) return;
    _tentar(() => ed.modeloAtualizar(nome), ok: 'Cópias atualizadas: $n (Ctrl+Z desfaz).', nomesTambem: true);
  }

  void _porModelo(String nome, {Offset? em}) {
    if (previa) return;
    final c = em ?? _mundo(Offset(_caixa.width / 2, _caixa.height / 2));
    aba = null;
    extras.clear();
    _tentar(() => sel = ed.modeloPor(nome, c.dx.roundToDouble(), c.dy.roundToDouble()), nomesTambem: true);
  }

  Future<void> _menuModelo(String nome, Offset pos) async {
    final r = await _menuContexto<String>(pos, [
      _ItemMenu.secao(nome),
      _ItemMenu('por', 'Pôr no mapa', ativo: !previa, icone: Icons.add),
      _ItemMenu('atualizar', 'Atualizar as cópias desta cena…', ativo: !previa, icone: Icons.sync),
      const _ItemMenu('exportar', 'Exportar para outro projeto…', icone: Icons.ios_share),
      const _ItemMenu('excluir', 'Excluir…', icone: Icons.delete_outline),
    ]);
    if (r == null || !mounted) return;
    switch (r) {
      case 'por':
        _porModelo(nome);
      case 'atualizar':
        await _atualizarCopias(nome);
      case 'exportar':
        final l = await getSaveLocation(suggestedName: '$nome.veyra', acceptedTypeGroups: _tiposModelo);
        if (l != null) _tentar(() => ed.modeloExportar(nome, l.path), ok: 'Modelo exportado com as imagens, sons e scripts dele: ${l.path}');
      case 'excluir':
        final ok = await showDialog<bool>(
          context: context,
          builder: (_) => _DialogoConfirmar(
            titulo: 'Excluir modelo?',
            texto: 'Excluir o modelo “$nome”?\nAs cópias que estão no mapa ficam. Blocos e scripts que criam “$nome” deixam de funcionar.',
            rotuloOk: 'Excluir',
          ),
        );
        if (ok == true && mounted) _tentar(() => ed.modeloExcluir(nome), ok: 'Modelo excluído: $nome');
    }
  }

  static const _tiposModelo = [XTypeGroup(label: 'Modelo da Veyra', extensions: ['veyra'])];

  Future<void> _importarModelo() async {
    final f = await openFile(acceptedTypeGroups: _tiposModelo, confirmButtonText: 'Importar');
    if (f == null || !mounted) return;
    _tentar(() {
      final nome = ed.modeloImportar(f.path);
      _msg('Modelo importado: $nome');
    }, nomesTambem: true);
  }

  void _duplicarSel() {
    final s = sel;
    if (previa || s == null) return;
    // Raiz: duplica a hierarquia inteira. Com Pai: duplica como irmã (mesmo Pai). A regra é do Rust; aqui só se escolhe a operação.
    int copiar(int id) => ed.pai(id) == 0 ? ed.duplicar(id) : ed.duplicarComoIrmao(id);
    final alvo = _raizesSel();
    if (alvo.length <= 1 && extras.isEmpty) {
      _tentar(() => sel = copiar(s), nomesTambem: true);
    } else {
      final novos = <int>[];
      _grupo(() {
        for (final id in alvo) {
          novos.add(copiar(id));
        }
      }, nomesTambem: true);
      if (novos.isNotEmpty) {
        sel = novos.last;
        extras
          ..clear()
          ..addAll(novos.take(novos.length - 1));
        _atualizar();
      }
    }
    _focoVp.requestFocus();
  }

  void _esc() {
    if (_pintura) return _concluirPintura();
    if (previa) return;
    sel = null;
    extras.clear();
    _atualizar();
  }

  // ---------- viewport ----------

  Offset _mundo(Offset tela) => vp.mundo(tela);

  void _enquadrar() {
    if (_caixa.isEmpty) return;
    vp.enquadrar(_caixa, telaW, telaH);
    if (_tickZoom.isActive) _tickZoom.stop();
    if (mounted) setState(() {});
  }

  void _down(PointerDownEvent e) {
    _focoVp.requestFocus();
    if ((e.buttons & kSecondaryMouseButton) != 0) _direito = e.position;
    if ((e.buttons & (kMiddleMouseButton | kSecondaryMouseButton)) != 0) {
      _panning = true;
      return;
    }
    if ((e.buttons & kPrimaryButton) != 0 && _pintura) {
      _tentar(() {
        ed.iniciarHistorico();
        _traco = null;
        _pintarAte(_mundo(e.localPosition));
      });
      return;
    }
    if ((e.buttons & kPrimaryButton) != 0 && !previa) {
      final p = _mundo(e.localPosition);
      try {
        final sob = _sob(p);
        // Quem já está escolhido continua a ser o que se arrasta; o clique (sem arrastar) é que passa ao seguinte.
        final id = !_mod && sel != null && extras.isEmpty && sob.contains(sel) ? sel : sob.firstOrNull;
        _cliqueEm = _mod ? null : e.localPosition;
        if (sob.isEmpty) _avisarTrancado(p);
        if (_mod) {
          // Ctrl/Shift+clique alterna a seleção; no vazio, não perde a seleção atual
          if (id != null) {
            _alternarSel(id);
            _revelar(id);
          }
        } else if (id == null) {
          sel = null;
          extras.clear();
          _marquee = true;
          _caixaIni = p;
        } else {
          if (!(extras.isNotEmpty && _todos.contains(id))) extras.clear();
          if (extras.remove(id) && sel != null) extras.add(sel!);
          sel = id;
          _revelar(id);
          // arrastar leva o grupo; quem tem o pai também selecionado vai com ele
          _inicio.clear();
          for (final m in _raizesSel()) {
            final pr = ed.propriedades(m);
            _inicio[m] = Offset(pr.x, pr.y);
          }
          _ancora = p;
          _arrastando = _inicio.isNotEmpty;
          if (_arrastando) ed.iniciarHistorico();
        }
        final s = sel;
        prop = s == null ? null : ed.propriedades(s);
      } on ErroEditor catch (er) {
        _msg(er.mensagem, erro: true);
      }
      _atualizar();
    }
  }

  void _move(PointerMoveEvent e) {
    cursor = _mundo(e.localPosition);
    if (_panning) {
      setState(() => vp.deslocar(e.delta));
      return;
    }
    if (_traco != null && _pintura) {
      _tentar(() => _pintarAte(_mundo(e.localPosition)));
    } else if (_marquee && !previa) {
      setState(() => caixaSel = Rect.fromPoints(_caixaIni, _mundo(e.localPosition)));
    } else if (_arrastando && !previa) {
      // Um clique treme um pouco: só arrasta depois de sair do lugar.
      if (_cliqueEm case final c? when (e.localPosition - c).distance < 3) return;
      _cliqueEm = null;
      final w = _mundo(e.localPosition);
      final d = w - _ancora;
      _tentar(() {
        _inicio.forEach((id, o) => ed.mover(id, (o.dx + d.dx).roundToDouble(), (o.dy + d.dy).roundToDouble()));
      });
    } else {
      setState(() {});
    }
  }

  void _soltar() {
    if (_traco != null) {
      _traco = null;
      _tentar(() => ed.concluirHistorico());
    }
    if (_arrastando) {
      try {
        ed.concluirHistorico();
      } on ErroEditor catch (er) {
        _msg(er.mensagem, erro: true);
      }
    }
    if (_marquee) {
      final c = caixaSel;
      final q = quadro;
      if (c != null && q != null && (c.width > 2 || c.height > 2)) {
        final ids = <int>[
          for (var i = 0; i < q.n; i++)
            if (c.overlaps(Rect.fromLTWH(q.x(i), q.y(i), q.w(i), q.h(i))) && !_trancado(q.id(i))) q.id(i)
        ];
        extras.clear();
        sel = ids.isEmpty ? null : ids.last;
        extras.addAll(ids.take(ids.isEmpty ? 0 : ids.length - 1));
      }
      _marquee = false;
      caixaSel = null;
      _atualizar();
    }
    _panning = false;
    if (_arrastando && _cliqueEm != null) _cliqueNoMapa(_cliqueEm!);
    _cliqueEm = null;
    _arrastando = false;
  }

  /// Um clique sem arrastar: o de cima; outro no mesmo lugar passa ao que está por baixo, e assim por diante.
  void _cliqueNoMapa(Offset tela) {
    if (extras.isNotEmpty) return;
    final sob = _sob(_mundo(tela));
    if (sob.isEmpty) return;
    final mesmo = _ultimoClique != null && (_ultimoClique! - tela).distance < 5;
    _ultimoClique = tela;
    final novo = mesmo ? sob[(sob.indexOf(sel ?? 0) + 1) % sob.length] : sob.first;
    if (novo == sel) return;
    sel = novo;
    _revelar(novo);
    _atualizar();
  }

  void _roda(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    _zoomSuave(e.localPosition, VistaViewport.fatorDaRoda(e.scrollDelta.dy));
  }

  void _zoomSuave(Offset ancora, double fator) {
    vp.zoomSuave(ancora, fator);
    if (vp.animando && !_tickZoom.isActive) {
      _ultimoZoom = Duration.zero;
      _tickZoom.start();
    }
    setState(() {});
  }

  void _tickDoZoom(Duration t) {
    final dt = _ultimoZoom == Duration.zero ? 1 / 60 : (t - _ultimoZoom).inMicroseconds / 1e6;
    _ultimoZoom = t;
    final ainda = vp.passo(dt.clamp(0.0, 0.1).toDouble());
    if (!ainda) _tickZoom.stop();
    if (mounted) setState(() {});
  }

  /// Os botões + e − mexem na tela que está aberta: o mapa ou o modo UI.
  void _zoomBotao(double fator) {
    if (_naUi) {
      setState(() => vpUi.zoomEm(vpUi.caixa.center(Offset.zero), fator));
    } else {
      _zoomSuave(Offset(_caixa.width / 2, _caixa.height / 2), fator);
    }
  }

  bool get _naUi => modoUI && !previa;

  // ---------- interface ----------

  String _nomeDaCena() {
    final c = arquivo ?? '';
    final base = c.split(RegExp(r'[\\/]')).last;
    return base.endsWith('.json') ? base.substring(0, base.length - 5) : base;
  }

  /// A barra de ferramentas, deitada ou em pé. O pontinhado arrasta para outro lugar; um clique nele abre as opções.
  Widget _ferramentas({bool vertical = false}) {
    final nomes = arr.nomes && !vertical;
    final livre = !previa;
    Widget pega(BuildContext c) => Draggable<String>(
          data: 'barra',
          onDragStarted: () => setState(() => _arrastandoBarra = true),
          onDragEnd: (_) {
            if (mounted) setState(() => _arrastandoBarra = false);
          },
          feedback: Material(color: Colors.transparent, child: Icon(Icons.drag_indicator, size: 22, color: Cores.acento)),
          child: BotaoIcone(
            Icons.drag_indicator,
            key: const ValueKey('pega-barra'),
            dica: 'Arraste para mover a barra (clique para opções)',
            cor: Cores.fraco,
            onPressed: () {
              final caixa = c.findRenderObject()! as RenderBox;
              _menuBarra(_local(caixa.localToGlobal(Offset(0, caixa.size.height))));
            },
          ),
        );
    final itens = <Widget>[
      Builder(builder: pega),
      BotaoIcone(Icons.add_box_outlined,
          key: const ValueKey('criar'),
          dica: 'Criar objeto',
          nome: nomes ? 'Objeto' : null,
          onPressed: livre ? _criarObjeto : null),
      // Raro e parecido com Jogar: no modo simples fica no menu ☰ → Mais.
      if (!previa && modoCompleto.value)
        BotaoIcone(Icons.visibility_outlined,
            dica: 'Prévia: roda aqui, dentro do editor', nome: nomes ? 'Prévia' : null, onPressed: _iniciarPrevia),
      if (previa) ...[
        BotaoIcone(tocando ? Icons.pause : Icons.play_circle_outline,
            dica: tocando ? 'Pausar a prévia' : 'Retomar a prévia',
            nome: nomes ? (tocando ? 'Pausar' : 'Retomar') : null,
            ativo: tocando,
            onPressed: () => setState(() => tocando = !tocando)),
        BotaoIcone(Icons.stop, dica: 'Parar a prévia', nome: nomes ? 'Parar' : null, onPressed: _parar),
      ],
      BotaoIcone(Icons.brush_outlined,
          key: const ValueKey('pintar'),
          dica: 'Pintar o mapa (tiles)',
          nome: nomes ? 'Pintar' : null,
          ativo: _pintura,
          onPressed: livre && ed.projetoAtivo ? _pintarMapa : null),
      BotaoIcone(Icons.undo, key: const ValueKey('desfazer'), dica: 'Desfazer (Ctrl+Z)', onPressed: livre && ed.podeDesfazer ? _desfazer : null),
      BotaoIcone(Icons.redo, key: const ValueKey('refazer'), dica: 'Refazer (Ctrl+Y)', onPressed: livre && ed.podeRefazer ? _refazer : null),
      BotaoIcone(Icons.center_focus_strong, key: const ValueKey('centralizar'), dica: 'Centralizar a cena (Home)', onPressed: _enquadrar),
      if (luzDaCena != null && luzDaCena!['ligada'] != false)
        BotaoIcone(verEscuro ? Icons.dark_mode_outlined : Icons.light_mode_outlined,
            key: const ValueKey('ver-noite'),
            dica: verEscuro ? 'Clarear a cena para editar (o jogo não muda)' : 'Ver a cena escura, como no jogo',
            ativo: verEscuro,
            onPressed: () => setState(() => verEscuro = !verEscuro)),
      BotaoIcone(Icons.save_outlined, key: const ValueKey('salvar'), dica: 'Salvar (Ctrl+S)', onPressed: livre ? _salvar : null),
    ];
    return vertical
        ? Column(mainAxisSize: MainAxisSize.min, children: itens)
        : Row(mainAxisSize: MainAxisSize.min, children: itens);
  }

  Widget _faixaDaBarra({bool vertical = false}) => Container(
        width: vertical ? 40 : double.infinity,
        height: vertical ? double.infinity : 36,
        alignment: vertical ? Alignment.topCenter : Alignment.centerLeft,
        padding: const EdgeInsets.all(4),
        color: Cores.painel,
        child: SingleChildScrollView(
          scrollDirection: vertical ? Axis.vertical : Axis.horizontal,
          child: _ferramentas(vertical: vertical),
        ),
      );

  void _moverBarra(String lugar) {
    setState(() {
      arr.barra = lugar;
      _arrastandoBarra = false;
    });
    arr.gravar(_arquivoArrumacao);
  }

  Future<void> _menuBarra(Offset pos) async {
    final r = await _menuContexto<String>(pos, [
      for (final l in lugaresDaBarra) _ItemMenu(l.$1, l.$2, icone: arr.barra == l.$1 ? Icons.check : null),
      _ItemMenu('nomes', arr.nomes ? 'Esconder nomes dos botões' : 'Mostrar nomes dos botões', icone: Icons.text_fields),
    ]);
    if (r == null || !mounted) return;
    if (r == 'nomes') {
      setState(() => arr.nomes = !arr.nomes);
      arr.gravar(_arquivoArrumacao);
    } else {
      _moverBarra(r);
    }
  }

  /// Onde soltar a barra enquanto ela é arrastada.
  Widget _destinos() {
    Widget alvo(String lugar, String texto, {double? left, double? right, double? top, double? bottom, double? w, double? h}) =>
        Positioned(
          left: left,
          right: right,
          top: top,
          bottom: bottom,
          width: w,
          height: h,
          child: DragTarget<String>(
            onAcceptWithDetails: (_) => _moverBarra(lugar),
            builder: (_, cand, __) => Container(
              alignment: Alignment.center,
              decoration: BoxDecoration(
                color: Cores.acento.withValues(alpha: cand.isEmpty ? 0.12 : 0.35),
                border: Border.all(color: Cores.acento),
                borderRadius: BorderRadius.circular(8),
              ),
              child: Text(texto, textAlign: TextAlign.center, style: const TextStyle(fontSize: 11)),
            ),
          ),
        );
    return Stack(children: [
      alvo('cabecalho', 'Cabeçalho', left: 220, right: 220, top: 4, h: 40),
      alvo('cena', 'Acima da cena', left: arr.esquerda + 60, right: arr.direita + 20, top: 92, h: 48),
      alvo('esquerda', 'Lateral', left: arr.esquerda + 60, top: 160, bottom: 100, w: 60),
      alvo('baixo', 'Embaixo', left: arr.esquerda + 60, right: arr.direita + 20, bottom: 34, h: 48),
    ]);
  }

  void _trocarModo(bool ui) {
    if (ui == modoUI) return;
    if (ui && previa) _parar();
    FocusManager.instance.primaryFocus?.unfocus(); // um campo em edição grava antes de sair
    setState(() {
      modoUI = ui;
      if (ui) aba = null;
    });
    if (!ui) _focoVp.requestFocus();
  }

  /// Mapa | UI: troca o editor inteiro.
  Widget _chaveDeModo() {
    Widget lado(String chave, IconData i, String nome, String dica, bool ativo, VoidCallback f) => Tooltip(
          message: dica,
          waitDuration: const Duration(milliseconds: 500),
          child: GestureDetector(
            key: ValueKey(chave),
            behavior: HitTestBehavior.opaque,
            onTap: f,
            child: MouseRegion(
              cursor: SystemMouseCursors.click,
              child: Container(
                height: 26,
                padding: const EdgeInsets.symmetric(horizontal: 10),
                decoration: BoxDecoration(color: ativo ? Cores.ligado : null, borderRadius: BorderRadius.circular(5)),
                child: Row(mainAxisSize: MainAxisSize.min, children: [
                  Icon(i, size: 15, color: ativo ? Cores.texto : Cores.fraco),
                  const SizedBox(width: 6),
                  Text(nome, style: TextStyle(fontSize: 12, fontWeight: FontWeight.w600, color: ativo ? Cores.texto : Cores.fraco)),
                ]),
              ),
            ),
          ),
        );
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(7), border: Border.all(color: Cores.bordaCampo)),
      child: Row(mainAxisSize: MainAxisSize.min, children: [
        lado('modo-mapa', Icons.map_outlined, 'Mapa', 'Editar o mapa e os objetos', !modoUI, () => _trocarModo(false)),
        lado('modo-ui', Icons.gamepad_outlined, 'Interface', 'Editar botões, joystick, textos e telas do jogo', modoUI, () => _trocarModo(true)),
      ]),
    );
  }

  /// Cabeçalho: menu, projeto, ferramentas (se estiverem aqui) e o Play.
  Widget _barra() => Container(
        height: 44,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: BoxDecoration(color: Cores.painel, border: Border(bottom: BorderSide(color: Cores.linha))),
        child: Row(children: [
          BotaoIcone(Icons.menu, key: const ValueKey('menu'), dica: 'Menu', onPressed: _abrirMenu),
          const SizedBox(width: 8),
          ConstrainedBox(
            constraints: const BoxConstraints(maxWidth: 240),
            child: Text(
              ed.projetoAtivo ? ed.projetoTexto(0) : 'Motor',
              overflow: TextOverflow.ellipsis,
              style: const TextStyle(fontSize: 13, fontWeight: FontWeight.w700),
            ),
          ),
          if (ed.alterado) Text(' ●', style: letra(11.5, Cores.acento)),
          const SizedBox(width: 16),
          _chaveDeModo(),
          const SizedBox(width: 12),
          Expanded(
            child: arr.barra == 'cabecalho' && !modoUI
                ? Center(child: SingleChildScrollView(scrollDirection: Axis.horizontal, child: _ferramentas()))
                : const SizedBox(),
          ),
          const SizedBox(width: 8),
          Builder(
            builder: (c) => BotaoIcone(Icons.smartphone,
                key: const ValueKey('play-celular'),
                dica: 'Jogar como no celular: tela do aparelho e controles de toque',
                onPressed: () {
                  final caixa = c.findRenderObject()! as RenderBox;
                  _playCelular(_local(caixa.localToGlobal(Offset(0, caixa.size.height))));
                }),
          ),
          const SizedBox(width: 6),
          BotaoJogar(key: const ValueKey('play'), onPressed: () => _play()),
        ]),
      );

  Future<void> _abrirMenu() async {
    final livre = !previa;
    final projeto = ed.projetoAtivo;
    final raros = [
      _ItemMenu('jogo', 'Variáveis, regras e mais…', ativo: livre, icone: Icons.tune),
      _ItemMenu('validar', 'Validar', ativo: livre, icone: Icons.check_circle_outline),
    ];
    var acao = await _menuContexto<String>(const Offset(6, 44), [
      _ItemMenu.secao('Arquivo'),
      if (!projeto) ...[
        _ItemMenu('novo', 'Novo', ativo: livre, icone: Icons.note_add_outlined, atalho: 'Ctrl+N'),
        _ItemMenu('abrir', 'Abrir…', ativo: livre, icone: Icons.folder_open, atalho: 'Ctrl+O'),
      ],
      _ItemMenu('salvar', 'Salvar', ativo: livre, icone: Icons.save_outlined, atalho: 'Ctrl+S'),
      if (!projeto) _ItemMenu('salvarComo', 'Salvar como…', ativo: livre, icone: Icons.save_as_outlined),
      _ItemMenu.secao('Jogo'),
      _ItemMenu('menus', 'Menus…', ativo: livre, icone: Icons.menu_open),
      _ItemMenu('armas', 'Armas…', ativo: livre, icone: Icons.gavel),
      _ItemMenu('dialogos', 'Diálogos…', ativo: livre, icone: Icons.forum_outlined),
      _ItemMenu('missoes', 'Missões…', ativo: livre, icone: Icons.assignment_outlined),
      _ItemMenu('rankings', 'Rankings…', ativo: livre && projeto, icone: Icons.leaderboard_outlined),
      _ItemMenu('linguas', 'Línguas…', ativo: livre && projeto, icone: Icons.translate),
      _ItemMenu('tela', 'Tela e renderer…', ativo: livre, icone: Icons.smartphone),
      if (modoCompleto.value) ...raros,
      _ItemMenu('exportar', 'Exportar jogo…', ativo: livre && projeto, icone: Icons.ios_share),
      if (!modoCompleto.value) const _ItemMenu('mais', 'Mais…', icone: Icons.more_horiz),
      _ItemMenu.secao('Editor'),
      const _ItemMenu('config', 'Configurações…', icone: Icons.settings_outlined),
      if (projeto) _ItemMenu('fechar', 'Fechar projeto', ativo: livre, icone: Icons.logout),
    ]);
    if (acao == 'mais' && mounted) {
      acao = await _menuContexto<String>(const Offset(6, 44), [
        _ItemMenu.secao('Mais'),
        ...raros,
        _ItemMenu('previa', 'Prévia aqui dentro do editor', ativo: livre, icone: Icons.visibility_outlined),
        const _ItemMenu('completo', 'Mostrar tudo no editor', icone: Icons.tune),
      ]);
    }
    if (acao == null || !mounted) return;
    switch (acao) {
      case 'previa':
        _iniciarPrevia();
      case 'completo':
        mudarNivel(true);
      case 'novo':
        _novo();
      case 'abrir':
        _abrir();
      case 'salvar':
        _salvar();
      case 'salvarComo':
        _salvarComo();
      case 'jogo':
        _abrirEstado();
      case 'tela':
        _abrirTelaControles();
      case 'menus' || 'armas' || 'dialogos' || 'missoes' || 'rankings' || 'linguas':
        await _configurarJogo(acao);
      case 'exportar':
        await _exportarJogo();
      case 'validar':
        _tentar(ed.validar, ok: 'Contrato válido.');
      case 'config':
        await _configurar();
      case 'fechar':
        _fecharProjeto();
    }
  }

  /// Tudo o que é do editor (não do jogo) num lugar só.
  Future<void> _configurar() => showDialog<void>(
        context: context,
        builder: (_) => DialogoConfiguracoes(paginas: [
          paginaAparencia(
            aoTema: (p) => trocarTema(p, arquivo: widget.arquivoTema),
            aoEscala: (v) {
              arr.escala = v;
              escalaEscolhida.value = v;
              arr.gravar(_arquivoArrumacao);
            },
            aoAnimar: (v) {
              arr.animar = v;
              animacoes.value = v;
              arr.gravar(_arquivoArrumacao);
            },
          ),
          paginaBlocos,
          PaginaConfig('barra', 'Barra e Play', Icons.view_sidebar_outlined, (_) => StatefulBuilder(builder: (_, muda) {
                Widget titulo(String t) =>
                    Padding(padding: const EdgeInsets.only(bottom: 8), child: Text(t, style: TextStyle(fontSize: 12.5, color: Cores.fraco)));
                return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                  titulo('Onde fica a barra de ferramentas'),
                  Wrap(spacing: 4, runSpacing: 4, children: [
                    for (final l in lugaresDaBarra)
                      Botao(l.$2, key: ValueKey('barra-${l.$1}'), ativo: arr.barra == l.$1, onPressed: () => muda(() => _moverBarra(l.$1))),
                  ]),
                  const SizedBox(height: 14),
                  Botao(arr.nomes ? 'Nomes nos botões: sim' : 'Nomes nos botões: não',
                      ativo: arr.nomes,
                      onPressed: () => muda(() {
                            setState(() => arr.nomes = !arr.nomes);
                            arr.gravar(_arquivoArrumacao);
                          })),
                  const SizedBox(height: 22),
                  titulo('Ao jogar'),
                  Botao(hudPlay ? 'Mostrar os quadros por segundo: sim' : 'Mostrar os quadros por segundo: não',
                      key: const ValueKey('hud-play'), ativo: hudPlay, onPressed: () => muda(() => setState(() => hudPlay = !hudPlay))),
                ]);
              })),
        ]),
      );

  /// Menus e armas da cena aberta, em campos.
  Future<void> _configurarJogo(String inicial) async {
    // A página das línguas lê os scripts gravados: sem isto faltava o que se acabou de escrever.
    if (inicial == 'linguas' && !_gravarScripts()) return;
    final jogarEm = await showDialog<String>(
        context: context,
        builder: (janela) {
          Json ler(String chave) {
            try {
              final v = _objetoJson(ed.estadoJson())[chave];
              return v is Map ? Json.from(v) : {};
            } on ErroEditor {
              return {};
            }
          }

          return DialogoConfiguracoes(titulo: 'Jogo', inicial: inicial, paginas: [
            PaginaConfig('menus', 'Menus', Icons.menu_open, (_) {
              final dono = ed.projetoAtivo ? ed.projetoTexto(2) : ed.cenaAtual;
              if (ed.projetoAtivo && ed.cenaAtual != dono) {
                return Text('Os menus valem para o jogo todo: abra a cena “$dono” para mudar.', style: const TextStyle(fontSize: 13));
              }
              return PainelMenus(ler: () => ler('menus'), aoMudar: (m) => _tentar(() => ed.definirEstado('menus', m.isEmpty ? '' : jsonEncode(m))));
            }),
            PaginaConfig('armas', 'Armas', Icons.gavel, (_) => PainelArmas(
                  ler: () => ler('armas'),
                  sons: _nomesParaBlocos('som'),
                  pedirImagem: ed.projetoAtivo ? _pedirAsset : null,
                  aoMudar: (m) => _tentar(() {
                    ed.definirEstado('armas', m.isEmpty ? '' : jsonEncode(armasParaOJogo(m)));
                    // Sem isto a arma existe mas nenhuma tecla ataca.
                    final a = ler('acoes');
                    if (m.isNotEmpty && !a.containsKey('atacar')) {
                      ed.definirEstado('acoes', jsonEncode({
                        ...a,
                        'atacar': {'teclas': ['J'], 'gamepad': ['x']},
                        if (!a.containsKey('trocar_arma')) 'trocar_arma': {'teclas': ['Tab'], 'gamepad': ['b']},
                      }));
                    }
                  }),
                )),
            PaginaConfig('dialogos', 'Diálogos', Icons.forum_outlined, (_) => PainelDialogos(
                  ler: () => ler('dialogos'),
                  aoMudar: (m) => _tentar(() => ed.definirEstado('dialogos', m.isEmpty ? '' : jsonEncode(m))),
                )),
            PaginaConfig('missoes', 'Missões', Icons.assignment_outlined, (_) => PainelMissoes(
                  ler: () => ler('quests'),
                  variaveis: () => _nomesParaBlocos('variavel'),
                  aoPrecisar: _garantirVariavel,
                  aoMudar: (m) => _tentar(() => ed.definirEstado('quests', m.isEmpty ? '' : jsonEncode(m))),
                )),
            if (ed.projetoAtivo) PaginaConfig('rankings', 'Rankings', Icons.leaderboard_outlined, (_) => PainelRankings(raiz: ed.projetoTexto(1), aviso: _msg)),
            if (ed.projetoAtivo)
              PaginaConfig('linguas', 'Línguas', Icons.translate,
                  (_) => PainelLinguas(raiz: ed.projetoTexto(1), cena: ed.cenaJson, aviso: _msg, aoJogar: (l) => Navigator.of(janela).pop(l))),
          ]);
        });
    if (jogarEm != null && mounted) await _play(lingua: jogarEm);
  }

  /// `assets/icone.png` do projeto: o `.exe` exportado sai com ele.
  Future<void> _escolherIcone() async {
    if (!ed.projetoAtivo) return _msg('O ícone fica guardado no projeto: crie ou abra um.', erro: true);
    final arq = await escolherPng();
    if (arq == null || !mounted) return;
    try {
      final img = await decodeImageFromList(await File(arq).readAsBytes());
      final (w, h) = (img.width, img.height);
      img.dispose();
      if (!mounted) return;
      if (w > 4096 || h > 4096) return _msg('Imagem grande demais para ícone ($w×$h): o máximo é 4096.', erro: true);
      final destino = File([ed.projetoTexto(1), 'assets', 'icone.png'].join(Platform.pathSeparator));
      destino.parent.createSync(recursive: true);
      File(arq).copySync(destino.path);
      _msg(w == h ? 'Ícone guardado. Exporte o jogo para o ver.' : 'Ícone guardado. Não é quadrada ($w×$h): sobra espaço vazio dos lados.');
    } catch (e) {
      _msg('Não deu para usar essa imagem: $e', erro: true);
    }
  }

  /// O jogo pronto para mandar a alguém: um `.exe` só, ou a pasta.
  Future<void> _exportarJogo() async {
    if (previa || !_gravarScripts()) return;
    final baseApk = _caminhoBaseApk();
    final motivoApk = !ed.projetoAtivo ? 'Abra um projeto primeiro' : (baseApk == null ? 'Falta o base.apk ao lado do editor' : null);
    // Um jogo feito a partir de um modelo da Veyra só sai para a Veyra, onde o crédito aparece.
    final credito = ed.projetoAtivo ? creditoDoModelo(ed.projetoTexto(1)) : null;
    final soNaVeyra = credito == null ? null : 'Feito a partir de $credito: publica-se só na Veyra';
    final como = await showDialog<String>(
      context: context,
      builder: (_) => DialogoEscolha(titulo: 'Exportar jogo', opcoes: [
        const Opcao('veyra', 'Para a Veyra', 'O jogo aparece na app da Veyra deste PC, em Criar, Jogos. Até 20 MB', 'Veyra', Icons.cloud_upload_outlined),
        Opcao('exe', 'Windows', 'Um arquivo .exe só. Abre em qualquer PC com Windows 10 ou 11', 'Computador', Icons.desktop_windows_outlined, motivo: soNaVeyra),
        Opcao('apk', 'Android (APK)', 'Instala em celulares com Android 7 ou mais novo. As atualizações mantêm o progresso', 'Celular', Icons.android, motivo: soNaVeyra ?? motivoApk),
        const Opcao('icone', 'Ícone do jogo', 'Escolha um PNG quadrado, de 256 ou mais. Sem ele, o jogo sai com o da Veyra', 'Outros', Icons.image_outlined),
        const Opcao('pasta', 'Pasta do jogo', 'cena.json e assets, para abrir no player', 'Outros', Icons.folder_outlined),
      ]),
    );
    if (como == null || !mounted) return;
    if (como == 'icone') return _escolherIcone();
    if (!await _prepararEntrega()) return;
    if (como == 'apk') return _exportarApk(baseApk!);
    if (como == 'veyra') return _exportarParaVeyra();
    if (como == 'pasta') {
      final p = await escolherPasta('Exportar aqui');
      if (p == null || !mounted) return;
      final destino = '$p${Platform.pathSeparator}${ed.projetoTexto(0)}-jogo';
      if (Directory(destino).existsSync()) return _msg('Já existe $destino: apague ou escolha outra pasta.', erro: true);
      return _tentar(() => ed.exportarJogo(destino), ok: 'Exportado em $destino');
    }
    final exe = _caminhoPlayer();
    if (exe == null) return _msg('Player não encontrado: ponha player.exe ao lado do editor.', erro: true);
    final fim = Platform.isWindows ? '.exe' : '';
    final l = await getSaveLocation(suggestedName: '${ed.projetoTexto(0)}$fim', confirmButtonText: 'Exportar');
    if (l == null || !mounted) return;
    final saida = l.path.endsWith(fim) ? l.path : '${l.path}$fim';
    Directory? base;
    try {
      base = await Directory.systemTemp.createTemp('veyra_exporta_');
      final pasta = '${base.path}${Platform.pathSeparator}jogo';
      ed.exportarJogo(pasta);
      final r = await Process.run(exe, ['--empacotar-exe', pasta, saida], stdoutEncoding: utf8, stderrEncoding: utf8);
      if (!mounted) return;
      r.exitCode == 0
          ? _msg('Jogo exportado: $saida (${(File(saida).lengthSync() / 1048576).toStringAsFixed(1)} MB)')
          : _msg('Não deu para exportar: ${'${r.stderr}'.trim()}', erro: true);
      if (r.exitCode == 0 && '${r.stderr}'.contains('ícone')) _msg('Jogo exportado, mas sem o ícone: ${'${r.stderr}'.trim()}', erro: true);
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    } on IOException catch (e) {
      _msg('Não deu para exportar: $e', erro: true);
    } finally {
      _limpar(base);
    }
  }

  /// Um arquivo `.motor` na pasta que a app da Veyra lê. Fora do Windows escolhe-se onde fica.
  Future<void> _exportarParaVeyra() async {
    final exe = _caminhoPlayer();
    if (exe == null) return _msg('Player não encontrado: ponha player.exe ao lado do editor.', erro: true);
    final nome = '${ed.projetoTexto(0)}.motor';
    final prontos = pastaProntos();
    final saida = prontos != null
        ? '${prontos.path}${Platform.pathSeparator}$nome'
        : (await getSaveLocation(suggestedName: nome, confirmButtonText: 'Exportar'))?.path;
    if (saida == null || !mounted) return;
    Directory? base;
    try {
      prontos?.createSync(recursive: true);
      base = await Directory.systemTemp.createTemp('veyra_exporta_');
      final pasta = '${base.path}${Platform.pathSeparator}jogo';
      ed.exportarJogo(pasta);
      final r = await Process.run(exe, ['--empacotar', pasta, saida], stdoutEncoding: utf8, stderrEncoding: utf8);
      if (!mounted) return;
      if (r.exitCode != 0) return _msg('Não deu para exportar: ${'${r.stderr}'.trim()}', erro: true);
      final mb = File(saida).lengthSync() / 1048576;
      if (mb > 20 && prontos != null) File(saida).deleteSync();
      if (mb > 20) return _msg('O jogo tem ${mb.toStringAsFixed(1)} MB e a Veyra aceita até 20 MB. Diminua as imagens ou os sons.', erro: true);
      _msg(prontos == null ? 'Exportado em $saida' : 'Pronto (${mb.toStringAsFixed(1)} MB). Na app da Veyra: Criar, Jogos, Publicar um jogo');
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    } on IOException catch (e) {
      _msg('Não deu para exportar: $e', erro: true);
    } finally {
      _limpar(base);
    }
  }

  /// O que se entrega sai dos arquivos: a cena aberta tem de estar salva e o projeto, com a sua identificação.
  Future<bool> _prepararEntrega() async {
    if (!ed.projetoAtivo) return true;
    if (ed.alterado) {
      final ok = await showDialog<bool>(
        context: context,
        builder: (_) => const _DialogoConfirmar(titulo: 'Salvar antes?', texto: 'O jogo exportado leva o que está salvo.', rotuloOk: 'Salvar e continuar'),
      );
      if (ok != true || !mounted) return false;
      await _salvarCena();
      if (!mounted || ed.alterado) return false;
    }
    return _identificarProjeto();
  }

  bool _identificarProjeto() {
    if (!ed.projetoAtivo) return true;
    try {
      DadosDoApp.garantir(ed.projetoTexto(1), ed.projetoTexto(0));
      return true;
    } on FileSystemException catch (e) {
      _msg(e.message, erro: true);
      return false;
    }
  }

  /// Pasta do usuário onde o editor guarda o que não é do projeto.
  String get _pastaDoUsuario => File(arquivoRecentesPadrao()).parent.path;

  /// O player para Android, sem jogo: vem com o editor.
  String? _caminhoBaseApk() {
    final f = File(Platform.environment['MOTOR_BASE_APK'] ?? '${File(Platform.resolvedExecutable).parent.path}${Platform.pathSeparator}base.apk');
    return f.existsSync() ? f.path : null;
  }

  Future<void> _exportarApk(String baseApk) async {
    final raiz = ed.projetoTexto(1);
    final exe = _caminhoPlayer();
    if (exe == null) return _msg('Player não encontrado: ponha player.exe ao lado do editor.', erro: true);
    final assinaturas = Assinaturas(_pastaDoUsuario);
    Directory? base;
    try {
      final d = await showDialog<DadosDoApp>(
        context: context,
        builder: (_) => DialogoApk(dados: DadosDoApp.ler(raiz, ed.projetoTexto(0)), assinaturas: assinaturas),
      );
      if (d == null || !mounted) return;
      final l = await getSaveLocation(suggestedName: '${ed.projetoTexto(0)}-${d.versao}.apk', confirmButtonText: 'Exportar');
      if (l == null || !mounted) return;
      final saida = l.path.endsWith('.apk') ? l.path : '${l.path}.apk';
      _msg('Fazendo o APK…');
      final chave = assinaturas.para(d)!, primeira = !File(chave).existsSync();
      base = await Directory.systemTemp.createTemp('veyra_exporta_');
      final pasta = '${base.path}${Platform.pathSeparator}jogo';
      ed.exportarJogo(pasta);
      final codigo = d.codigo + 1;
      final r = await Process.run(exe, [
        '--empacotar-apk', pasta, saida, '--base', baseApk, '--chave', chave, '--pacote', d.pacote,
        '--nome', d.nome, '--versao', d.versao, '--codigo', '$codigo', //
      ], stdoutEncoding: utf8, stderrEncoding: utf8);
      if (r.exitCode != 0) return _msg('Não deu para exportar: ${'${r.stderr}'.trim()}', erro: true);
      d
        ..codigo = codigo
        ..assinatura = marcaDaAssinatura(File(chave).readAsStringSync()) ?? ''
        ..gravar(raiz);
      if ('${r.stderr}'.contains('ícone')) return _msg('APK exportado, mas sem o ícone: ${'${r.stderr}'.trim()}', erro: true);
      _msg('APK exportado: $saida (${(File(saida).lengthSync() / 1048576).toStringAsFixed(1)} MB)'
          '${primeira ? '. Guarde uma cópia da assinatura: Exportar jogo, Android' : ''}');
    } on ErroEditor catch (e) {
      _msg(e.mensagem, erro: true);
    } on IOException catch (e) {
      _msg('Não deu para exportar: $e', erro: true);
    } finally {
      _limpar(base);
    }
  }

  /// Cenas do projeto: um arquivo por cena em `cenas/`. Clique escolhe, duplo clique abre; ações em ⋯ ou no botão direito.
  Future<void> _irParaCena(String nome) async {
    if (aba != null) setState(() => aba = null);
    await _cenaAbrir(nome);
  }

  /// Fecha a aba de uma cena; se for a atual, abre a vizinha antes (com o aviso de não salvo).
  Future<void> _fecharCena(String nome) async {
    if (cenasAbertas.length < 2) return;
    if (nome == ed.cenaAtual) {
      final k = cenasAbertas.indexOf(nome);
      await _cenaAbrir(cenasAbertas[k == 0 ? 1 : k - 1]);
      if (!mounted || ed.cenaAtual == nome) return;
    }
    setState(() => cenasAbertas.remove(nome));
  }

  Widget _linhaCena(Cena x) {
    final s = x.nome == cenaSel;
    return Listener(
      onPointerDown: (_) => setState(() => cenaSel = x.nome),
      child: GestureDetector(
        behavior: HitTestBehavior.opaque,
        onTap: () => _irParaCena(x.nome),
        onSecondaryTapDown: (d) => _menuCena(_local(d.globalPosition)),
        child: Container(
          height: 28,
          color: s ? Cores.selecao : Colors.transparent,
          padding: const EdgeInsets.only(left: 26, right: 4),
          child: Row(children: [
            Icon(Icons.movie_filter_outlined, size: 15, color: x.aberta ? Cores.acento : Cores.fraco),
            const SizedBox(width: 8),
            Expanded(
              child: Text(x.nome,
                  overflow: TextOverflow.ellipsis,
                  style: TextStyle(fontSize: 12.5, color: x.aberta ? Cores.acento : Cores.texto)),
            ),
            if (x.inicial) Text('Inicial', style: letra(10.5, Cores.fraco)),
            Builder(
              builder: (c) => BotaoIcone(Icons.more_horiz,
                  key: ValueKey('menu-cena-${x.nome}'), dica: 'Mais', cor: Cores.fraco, onPressed: () => _menuCena(_embaixoDe(c))),
            ),
          ]),
        ),
      ),
    );
  }

  Offset _embaixoDe(BuildContext c) {
    final caixa = c.findRenderObject()! as RenderBox;
    return _local(caixa.localToGlobal(Offset(0, caixa.size.height)));
  }

  Future<void> _menuCena(Offset pos) async {
    final c = cenas.where((x) => x.nome == cenaSel).firstOrNull;
    final livre = !previa && c != null;
    final acao = await _menuContexto<String>(pos, [
      _ItemMenu('abrir', 'Abrir', ativo: livre && !c.aberta),
      _ItemMenu('renomear', 'Renomear', ativo: livre),
      _ItemMenu('inicial', 'Tornar inicial', ativo: livre && !c.inicial),
      _ItemMenu('excluir', 'Excluir', ativo: livre && !c.aberta && !c.inicial),
    ]);
    if (acao == null || c == null || !mounted) return;
    switch (acao) {
      case 'abrir':
        _cenaAbrir(c.nome);
      case 'renomear':
        _cenaRenomear(c.nome);
      case 'inicial':
        _cenaInicial(c.nome);
      case 'excluir':
        _cenaExcluir(c.nome);
    }
  }

  Widget _linha(Quadro q, int i, int nivel) {
    final id = q.id(i);
    final nome = i < nomes.length ? nomes[i] : '';
    final s = id == sel;
    final m = extras.contains(id);
    final filhosDiretos = [for (final p in pais) if (p == id) p].length;
    final conteudo = Container(
      color: s ? Cores.selecao : (m ? Cores.marcado : Colors.transparent),
      padding: const EdgeInsets.only(left: 4, right: 8),
      child: Row(children: [
        // uma linha guia por nível, para enxergar quem é filho de quem
        for (var k = 0; k < nivel; k++)
          SizedBox(width: 16, height: 28, child: Center(child: Container(width: 1, color: Cores.linha))),
        if (!previa && comFilhos.contains(id))
          GestureDetector(
            behavior: HitTestBehavior.opaque,
            onTap: () => _alternarNo(id),
            child: SizedBox(
              key: ValueKey('no-$id'),
              width: 18,
              height: 28,
              child: Icon(recolhidos.contains(id) ? Icons.chevron_right : Icons.expand_more, size: 16, color: Cores.texto),
            ),
          )
        else
          const SizedBox(width: 18),
        SizedBox(width: 18, height: 18, child: Center(child: _figura(q, i))),
        const SizedBox(width: 7),
        Expanded(
          child: Text(nome,
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: s || m ? Cores.acento : Cores.texto)),
        ),
        if (filhosDiretos > 0 && recolhidos.contains(id))
          Text('+$filhosDiretos', style: letra(11.5, Cores.fraco)),
        if (!previa && s)
          Tooltip(
            message: 'Criar um filho de $nome',
            waitDuration: const Duration(milliseconds: 400),
            child: Listener(
              key: ValueKey('mais-filho-$id'),
              behavior: HitTestBehavior.opaque,
              onPointerUp: (_) => _criarObjeto(pai: id),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Icon(Icons.add, size: 15, color: Cores.acento),
              ),
            ),
          ),
        if (!previa && scriptsDe[id] != null)
          Tooltip(
            message: 'Abrir ${scriptsDe[id]}',
            waitDuration: const Duration(milliseconds: 400),
            // no toque, pelo mesmo motivo do cadeado
            child: Listener(
              key: ValueKey('script-de-$id'),
              behavior: HitTestBehavior.opaque,
              onPointerUp: (_) => _abrirScript(scriptsDe[id]!),
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Icon(Icons.code, size: 15, color: s ? Cores.acento : Cores.fraco),
              ),
            ),
          ),
        if (!previa && (filhosDiretos > 0 && s || travados.contains(id)))
          Tooltip(
            message: travados.contains(id)
                ? 'Trancado: só se escolhe por esta lista'
                : 'Trancar: o clique no mapa passa por ele e pelos filhos',
            // já no toque: a linha espera pelo duplo clique e um toque normal chegaria atrasado
            child: Listener(
              key: ValueKey('cadeado-$id'),
              behavior: HitTestBehavior.opaque,
              onPointerDown: (e) {
                if (e.buttons & kPrimaryButton != 0) _alternarCadeado(id);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 6),
                child: Icon(travados.contains(id) ? Icons.lock : Icons.lock_open,
                    size: 14, color: travados.contains(id) ? Cores.acento : Cores.fraco),
              ),
            ),
          ),
      ]),
    );
    final alvo = DragTarget<int>(
      onWillAcceptWithDetails: (d) => !previa && d.data != id,
      onAcceptWithDetails: (d) => _reparentar(d.data, id),
      builder: (_, cand, __) => Container(
        color: cand.isNotEmpty ? Cores.selecao : null,
        child: conteudo,
      ),
    );
    final arrastavel = previa
        ? alvo
        : Draggable<int>(
            data: id,
            maxSimultaneousDrags: 1,
            feedback: Material(
              color: Colors.transparent,
              child: Container(
                padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
                decoration: BoxDecoration(color: Cores.painel, border: Border.all(color: Cores.acento)),
                child: Text(nome, style: letra(12, Cores.acento)),
              ),
            ),
            childWhenDragging: Opacity(opacity: 0.4, child: alvo),
            child: alvo,
          );
    // seleciona já no toque (sem esperar o fim do duplo clique)
    return Listener(
      onPointerDown: (e) {
        if ((e.buttons & kPrimaryButton) == 0 || previa) return;
        if (_mod) {
          _alternarSel(id);
          _atualizar();
          _focoVp.requestFocus();
        } else {
          _selecionarId(id);
        }
      },
      child: GestureDetector(
        onDoubleTap: () => _renomear(id),
        onSecondaryTapDown: (d) => _menuDe(id, _local(d.globalPosition)),
        child: arrastavel,
      ),
    );
  }

  /// A imagem do objeto em pequeno; sem imagem, o ícone do que ele é, na cor dele.
  Widget _figura(Quadro q, int i) {
    final id = q.id(i), sp = sprites[id], img = sp == null ? null : imagens[sp.arquivo];
    if (img == null) return Icon(icones[id] ?? Icons.crop_square, size: 15, color: Color.fromARGB(255, q.r(i), q.g(i), q.b(i)));
    return CustomPaint(size: const Size(18, 18), painter: _PintorFigura(img, sp!.quadro));
  }

  Future<void> _menuObjetos(Offset pos) async {
    final muitos = decor.length > 20;
    final r = await _menuContexto<String>(pos, [
      _ItemMenu('abrir', 'Abrir todos os grupos', ativo: comFilhos.isNotEmpty, icone: Icons.unfold_more),
      _ItemMenu('fechar', 'Fechar todos os grupos', ativo: comFilhos.isNotEmpty, icone: Icons.unfold_less),
      if (muitos) _ItemMenu('decoracao', verDecoracao ? 'Esconder a decoração' : 'Mostrar a decoração', icone: Icons.park_outlined),
    ]);
    if (r == null || !mounted) return;
    r == 'decoracao' ? setState(() => verDecoracao = !verDecoracao) : _expandirTudo(r == 'abrir');
  }

  Widget _hierarquia() {
    final q = quadro;
    final n = (previa ? nomes.length : q?.n ?? 0).clamp(0, q?.n ?? 0);
    // na prévia a lista é plana (cópia congelada); no documento é a árvore
    var lista = previa ? [for (var i = 0; i < n; i++) (i: i, nivel: 0, pasta: null)] : linhas;
    final termo = busca.trim().toLowerCase();
    if (termo.isNotEmpty && q != null) {
      // procurando: lista plana com quem tem o termo no nome, no id ou no script (inclusive os de ramos recolhidos)
      lista = [
        for (var i = 0; i < n; i++)
          if ((i < nomes.length && nomes[i].toLowerCase().contains(termo)) ||
              '${q.id(i)}' == termo ||
              (scriptsDe[q.id(i)]?.toLowerCase().contains(termo) ?? false)) (i: i, nivel: 0, pasta: null)
      ];
    }
    // Muitas árvores e pedras afogam a lista: ficam escondidas até pedir (a busca e a seleção sempre mostram).
    var escondidos = 0;
    if (termo.isEmpty && q != null && decor.length > 20) {
      final marca = _todos;
      bool enfeite(int i) => decor.containsKey(q.id(i)) && !comFilhos.contains(q.id(i)) && !marca.contains(q.id(i));
      escondidos = lista.where((l) => enfeite(l.i)).length;
      if (!verDecoracao) lista = [for (final l in lista) if (!enfeite(l.i)) l];
    }
    // A pasta aparece uma vez, com o que ela tem logo abaixo se estiver aberta.
    final itens = <Widget Function()>[];
    if (termo.isEmpty && !previa && q != null) {
      final vivos = {for (var i = 0; i < n; i++) q.id(i)};
      for (final p in pastas.entries) {
        itens.add(() => _linhaPasta(p.key, p.value.where(vivos.contains).length));
        for (final l in lista) {
          if (l.pasta == p.key) itens.add(() => _linha(q, l.i, l.nivel));
        }
      }
    }
    for (final l in lista) {
      if (l.pasta == null) itens.add(() => _linha(q!, l.i, l.nivel));
    }
    return Container(
      color: Cores.painel,
      child: Column(children: [
        Padding(
          key: const ValueKey('painel-objetos'),
          padding: const EdgeInsets.only(right: 6),
          child: Row(children: [
            Expanded(child: CampoProcurar(chave: 'campo-busca', dica: 'Procurar', aoMudar: (t) => setState(() => busca = t))),
            Text(_todos.length > 1 ? '${_todos.length}/$n' : '$n', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
            const SizedBox(width: 4),
            BotaoIcone(Icons.add, key: const ValueKey('objeto-novo'), dica: 'Criar objeto', onPressed: previa ? null : () => _criarObjeto()),
            Builder(
              builder: (c) => BotaoIcone(Icons.more_horiz,
                  key: const ValueKey('objetos-mais'), dica: 'Mais', onPressed: previa ? null : () => _menuObjetos(_embaixoDe(c))),
            ),
          ]),
        ),
        if (escondidos > 0)
          GestureDetector(
            key: const ValueKey('ver-decoracao'),
            behavior: HitTestBehavior.opaque,
            onTap: () => setState(() => verDecoracao = !verDecoracao),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 5),
              child: Row(children: [
                Icon(Icons.park_outlined, size: 14, color: Cores.fraco),
                const SizedBox(width: 6),
                Expanded(child: Text('Decoração ($escondidos)', style: TextStyle(fontSize: 12, color: Cores.fraco))),
                Text(verDecoracao ? 'esconder' : 'mostrar', style: TextStyle(fontSize: 11.5, color: Cores.acento)),
              ]),
            ),
          ),
        Expanded(
          child: n == 0
              ? Padding(
                  padding: const EdgeInsets.all(10),
                  child: Text('Cena vazia. Crie o primeiro objeto no + aqui em cima.', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
                )
              : DragTarget<int>(
                  // soltar numa área livre da lista tira do pai
                  onWillAcceptWithDetails: (d) => !previa && ed.pai(d.data) != 0,
                  onAcceptWithDetails: (d) => _reparentar(d.data, 0),
                  builder: (_, cand, __) => Container(
                    decoration: BoxDecoration(
                      border: Border.all(color: cand.isNotEmpty ? Cores.acento : Colors.transparent),
                    ),
                    child: ListView.builder(
                      itemCount: itens.length,
                      itemExtent: 28,
                      itemBuilder: (_, k) => itens[k](),
                    ),
                  ),
                ),
        ),
      ]),
    );
  }

  /// O mapa como está; com [soMapa], sem seleção nem marcas (fundo do modo UI).
  PintorViewport _pintorDoMapa(VistaViewport vista, {bool soMapa = false}) => PintorViewport(
        quadro: quadro,
        sel: soMapa ? null : sel,
        extras: soMapa ? const {} : extras,
        familia: soMapa ? const {} : _familiaDe(sel),
        caixa: soMapa ? null : caixaSel,
        vp: vista,
        telaW: telaW,
        telaH: telaH,
        previa: previa,
        sprites: sprites,
        imagens: imagens,
        mapas: mapas,
        decor: decor,
        aparencias: aparencias,
        contornos: contornos,
        neons: neons,
        luzes: luzes,
        luzDaCena: luzDaCena,
        verEscuro: verEscuro,
        corpos: soMapa ? const {} : corpos,
        verCorpos: verCorpos,
        porY: porY,
        camadas: camadas,
        camadaDe: camadaDe,
        textos: textos,
        vars: varsDoJogo,
        rotulo: !soMapa,
        guia: _pintura && !soMapa ? _guiaPintura() : null,
      );

  Widget _viewport() => LayoutBuilder(builder: (context, c) {
        _caixa = Size(c.maxWidth, c.maxHeight);
        if (!_enquadrado && !_caixa.isEmpty) {
          _enquadrado = true;
          vp.enquadrar(_caixa, telaW, telaH);
        }
        return CallbackShortcuts(
          bindings: {
            const SingleActivator(LogicalKeyboardKey.delete): _apagarSel,
            const SingleActivator(LogicalKeyboardKey.keyD, control: true): _duplicarSel,
            const SingleActivator(LogicalKeyboardKey.keyC, control: true): _copiar,
            const SingleActivator(LogicalKeyboardKey.keyV, control: true): () => _colar(em: cursor),
            const SingleActivator(LogicalKeyboardKey.keyZ, control: true): _desfazer,
            const SingleActivator(LogicalKeyboardKey.keyY, control: true): _refazer,
            const SingleActivator(LogicalKeyboardKey.escape): _esc,
            const SingleActivator(LogicalKeyboardKey.home): _enquadrar,
            const SingleActivator(LogicalKeyboardKey.f2): _renomearSel,
            const SingleActivator(LogicalKeyboardKey.keyA, control: true): _selecionarTudo,
            const SingleActivator(LogicalKeyboardKey.arrowUp): () => _moverSel(-1),
            const SingleActivator(LogicalKeyboardKey.arrowDown): () => _moverSel(1),
            const SingleActivator(LogicalKeyboardKey.arrowLeft): () => _setaLado(false),
            const SingleActivator(LogicalKeyboardKey.arrowRight): () => _setaLado(true),
          },
          child: Focus(
            focusNode: _focoVp,
            autofocus: true,
            child: MouseRegion(
              cursor: SystemMouseCursors.precise,
              child: Listener(
                behavior: HitTestBehavior.opaque,
                onPointerDown: _down,
                onPointerMove: _move,
                onPointerHover: (e) => setState(() => cursor = _mundo(e.localPosition)),
                onPointerUp: (e) {
                  final inicio = _direito;
                  _direito = null;
                  _soltar();
                  if (inicio != null && (e.position - inicio).distance < 6) _menuDaCena(e.localPosition, e.position);
                },
                onPointerCancel: (_) => _soltar(),
                onPointerSignal: _roda,
                child: ClipRect(
                  child: CustomPaint(
                    size: _caixa,
                    painter: _pintorDoMapa(vp),
                  ),
                ),
              ),
            ),
          ),
        );
      });

  static const _nomesDosRecursos = {
    'Body': 'Física',
    'Controller': 'Controle do jogador',
    'Etiquetas': 'Etiquetas',
    'Animacao': 'Animação',
    'Script': 'Script',
    'IA': 'Inteligência (IA)',
    'Coletavel': 'Coletável',
    'vida': 'Vida',
    'Tiles': 'Mapa de tiles',
    'Prop': 'Decoração',
    'Luz': 'Luz',
    'Falar': 'Falar',
    'Ritmo': 'Velocidade do tempo',
  };

  static const _nomesDasSecoes = {
    'Transform': ('Posição e tamanho', Icons.control_camera),
    'Sprite': ('Imagem', Icons.image_outlined),
    'Aparência': ('Aparência', Icons.palette_outlined),
    'Velocidade': ('Velocidade', Icons.speed),
    'Script': ('Script', Icons.extension_outlined),
    'Família': ('Pai e filhos', Icons.account_tree_outlined),
    'Cena': ('Luz da cena', Icons.dark_mode_outlined),
  };

  TituloSecao _secao(String t, [String palavras = '', bool avancada = false]) =>
      TituloSecao(t, _nomesDasSecoes[t]!.$1, _nomesDasSecoes[t]!.$2, palavras: palavras, avancada: avancada);

  Set<int> _familiaDe(int? s) {
    final q = quadro;
    if (s == null || q == null || previa) return const {};
    final f = <int>{};
    for (var i = 0; i < pais.length && i < q.n; i++) {
      if (pais[i] == s) f.add(q.id(i));
      if (q.id(i) == s && pais[i] != 0) f.add(pais[i]);
    }
    return f;
  }

  /// Pai e filhos do objeto, cada um a um clique.
  List<Widget> _familia(int s, int pai, bool habil) {
    final q = quadro;
    final filhos = [for (var i = 0; i < pais.length && i < (q?.n ?? 0); i++) if (pais[i] == s) q!.id(i)];
    Widget linha(int id, String chave, IconData icone, {bool soltar = false}) => Row(children: [
          Expanded(
            child: InkWell(
              key: ValueKey(chave),
              onTap: () {
                _revelar(id);
                _selecionarId(id);
              },
              child: Padding(
                padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5),
                child: Row(children: [
                  Icon(icone, size: 14, color: Cores.fraco),
                  const SizedBox(width: 6),
                  Expanded(child: Text(_nomeDe(id), overflow: TextOverflow.ellipsis, style: letra(12.5, Cores.acento))),
                ]),
              ),
            ),
          ),
          if (soltar && habil)
            BotaoIcone(Icons.link_off, key: ValueKey('soltar-$chave'), dica: 'Soltar: deixa de ser filho', onPressed: () => _reparentar(chave == 'pai' ? s : id, 0)),
        ]);
    return [
      _secao('Família', 'pai filhos filho', pai == 0 && filhos.isEmpty),
      if (pai != 0) ...[
        Text('Está dentro de', style: letra(11.5, Cores.fraco)),
        linha(pai, 'pai', Icons.north_west, soltar: true),
      ],
      if (filhos.isNotEmpty) Text(filhos.length == 1 ? 'Filho' : 'Filhos', style: letra(11.5, Cores.fraco)),
      for (final f in filhos.take(20)) linha(f, 'filho-$f', icones[f] ?? Icons.subdirectory_arrow_right, soltar: true),
      if (filhos.length > 20) Text('e mais ${filhos.length - 20} na lista', style: letra(11.5, Cores.fraco)),
      Padding(
        padding: const EdgeInsets.only(top: 4),
        child: Botao('Criar filho', key: const ValueKey('criar-filho'), onPressed: habil ? () => _criarObjeto(pai: s) : null),
      ),
    ];
  }

  Offset _posicaoDe(int id) {
    try {
      final p = ed.propriedades(id);
      return Offset(p.x, p.y);
    } on ErroEditor {
      return Offset.zero;
    }
  }

  Widget _inspetor() {
    final p = prop, s = sel;
    final habil = !previa;
    Widget corpo;
    if (p == null || s == null) {
      corpo = Inspetor(alvo: 'cena', itens: [
        Text(
          previa ? 'Prévia em execução.\nPare para editar.' : 'Nada selecionado.\nClique num objeto na cena ou na lista.',
          style: TextStyle(fontSize: 12, color: Cores.fraco),
        ),
        // Sem objeto escolhido, o inspetor é o da cena.
        if (!previa && ed.projetoAtivo) ...[
          _secao('Cena', 'escuro noite iluminação'),
          FormEscuro(
            valor: luzDaCena,
            onMudar: (l) => _tentar(() => ed.definirEstado('luz', jsonEncode(l)), nomesTambem: true),
            ver: verEscuro,
            aoVer: (v) => setState(() => verEscuro = v),
          ),
        ],
      ]);
    } else {
      final i = [for (var k = 0; k < (quadro?.n ?? 0); k++) k].firstWhere((k) => quadro!.id(k) == s, orElse: () => -1);
      final nome = (i >= 0 && i < nomes.length) ? nomes[i] : '';
      // Num filho, x e y contam a partir do pai.
      final pai = ed.pai(s), base = pai == 0 ? Offset.zero : _posicaoDe(pai);
      final doPai = pai == 0 ? null : _nomeDe(pai);
      Widget num(String k, String rotulo, double v, void Function(double) f, {bool lado = false}) => CampoNum(
            key: ValueKey('$k$s'),
            rotulo: rotulo,
            largura: 14,
            valor: v,
            inteiro: lado,
            min: lado ? 1 : null,
            max: lado ? 10000 : null,
            habilitado: habil,
            onValor: f,
          );
      corpo = Inspetor(
        alvo: s,
        rodape: SizedBox(
          width: double.infinity,
          child: Botao('Adicionar componente',
              key: const ValueKey('adicionar-recurso'),
              dica: 'Física, vida, IA, coletável, animação…',
              onPressed: habil ? () => _novoComponente(s, _componentesDe(s).keys.toSet()) : null),
        ),
        itens: [
          CampoTexto(
            key: ValueKey('nome$s'),
            rotulo: 'Nome',
            largura: DuplaCampos.larguraRotulo,
            valor: nome,
            habilitado: habil,
            onValor: (t) => _tentar(() => ed.nome(s, t), nomesTambem: true),
          ),
          _campoCamada(s, habil),
          _secao('Transform', 'x y largura altura pai'),
          DuplaCampos('Posição', num('x', 'x', p.x - base.dx, (v) => _tentar(() => ed.mover(s, base.dx + v, p.y))),
              num('y', 'y', p.y - base.dy, (v) => _tentar(() => ed.mover(s, p.x, base.dy + v)))),
          if (doPai != null)
            Padding(
              key: const ValueKey('posicao-no-pai'),
              padding: const EdgeInsets.only(left: DuplaCampos.larguraRotulo, bottom: 6),
              child: Text('A partir de $doPai: 0, 0 é o meio dele.', style: TextStyle(fontSize: 11, color: Cores.fraco)),
            ),
          DuplaCampos(
            'Tamanho',
            num('w', 'L', p.w, (v) => _mudarTamanho(s, v.round(), p.h.round()), lado: true),
            num('h', 'A', p.h, (v) => _mudarTamanho(s, p.w.round(), v.round()), lado: true),
          ),
          ..._familia(s, pai, habil),
          ..._blocoSprite(s, habil),
          ..._blocoAparencia(s, p, habil),
          ..._blocoScript(s, nome, habil),
          ..._blocoComponentes(s, habil),
          _secao('Velocidade', 'vx vy', p.vx == 0 && p.vy == 0),
          DuplaCampos('Velocidade', num('vx', 'x', p.vx, (v) => _tentar(() => ed.velocidade(s, v, p.vy))), num('vy', 'y', p.vy, (v) => _tentar(() => ed.velocidade(s, p.vx, v)))),
        ],
      );
    }
    return Container(
      color: Cores.painel,
      child: Column(children: [
        const TituloPainel('Inspetor', direita: BotaoNivel()),
        Expanded(child: corpo),
      ]),
    );
  }

  /// Abas dos scripts abertos: as mesmas no mapa e na UI.
  List<Widget> _abasDosScripts() => [
        for (final a in abertos)
          Aba('aba-${a.nome}', a.blocos == null ? Icons.code : Icons.extension_outlined, a.alterado ? '${a.nome} ●' : a.nome,
              ativa: aba == a.nome, aoTocar: () => setState(() => aba = a.nome), aoFechar: () => _fecharAba(a)),
      ];

  /// Faixa de abas: a cena e os scripts abertos.
  Widget _abas() => FaixaAbas([
        if (!ed.projetoAtivo)
          Aba('aba-cena', Icons.movie_filter_outlined, 'cena', ativa: aba == null, aoTocar: () => setState(() => aba = null)),
        for (final n in cenasAbertas)
          Aba('cena-aba-$n', Icons.movie_filter_outlined, n,
              ativa: aba == null && n == ed.cenaAtual,
              aoTocar: () => _irParaCena(n),
              aoFechar: cenasAbertas.length > 1 ? () => _fecharCena(n) : null),
        ..._abasDosScripts(),
      ]);

  /// O script da aba atual, em blocos ou em código.
  /// Faixa em cima do script: quem o usa nesta cena e em que elementos da interface ele mexe.
  Widget _usoDoScript(ScriptAberto script) {
    final objetos = <String, int>{};
    for (var i = 0; i < nomes.length && i < (quadro?.n ?? 0); i++) {
      if (scriptsDe[quadro!.id(i)] == script.nome) objetos[nomes[i]] = (objetos[nomes[i]] ?? 0) + 1;
    }
    final ui = _elementosDoScript(script.nome);
    final partes = [
      if (_scriptsDaCena().contains(script.nome)) 'roda na cena',
      if (objetos.isNotEmpty) 'objetos: ${[for (final o in objetos.entries) o.value > 1 ? '${o.key} (${o.value})' : o.key].join(', ')}',
    ];
    // Mexer na interface não faz o script rodar: sem objeto nem cena, ele está parado.
    final parado = partes.isEmpty;
    final texto = [
      parado ? 'Não roda nesta cena: ponha num objeto, ou em Arquivos, ⋯, "Rodar nesta cena"' : 'Usado por  ${partes.join('   ·   ')}',
      if (ui.isNotEmpty) 'mexe na interface: ${ui.join(', ')}',
    ].join('   ·   ');
    return Tooltip(
      message: '$texto\nClique para ver no projeto todo',
      waitDuration: const Duration(milliseconds: 500),
      child: InkWell(
        key: const ValueKey('uso-do-script'),
        onTap: () {
          final l = _quemUsa('scripts/${script.nome}');
          if (l != null) _msg(l.isEmpty ? '${script.nome} não é usado em lugar nenhum.' : '${script.nome} é usado em: ${l.join(', ')}');
        },
        child: Container(
          height: 26,
          color: Cores.campo,
          padding: const EdgeInsets.symmetric(horizontal: 12),
          child: Row(children: [
            Icon(parado ? Icons.link_off : Icons.link, size: 14, color: parado ? Cores.fraco : Cores.acento),
            const SizedBox(width: 7),
            Expanded(child: Text(texto, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          ]),
        ),
      ),
    );
  }

  Widget _editorDoScript(ScriptAberto script) =>
      Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [_usoDoScript(script), Expanded(child: _textoOuBlocos(script))]);

  Widget _textoOuBlocos(ScriptAberto script) => script.blocos != null
      ? EditorBlocos(
          key: ValueKey('blocos-abertos-${script.nome}'),
          script: script,
          aoSalvar: () => _salvarComScript(script),
          aoMudar: () => setState(() {}),
          aoVirarLua: () => setState(() {}),
          nomes: _nomesParaBlocos,
          aoCriarVariavel: _garantirVariavel,
          aoCriarLista: (n) => _garantirNoEstado('dados', n, const []),
          aoCriarRanking: _garantirRanking,
          avisoDe: _avisoDoBloco(script.nome),
          semObjeto: !scriptsDe.containsValue(script.nome) && _scriptsDaCena().contains(script.nome),
        )
      : EditorScript(
          key: ValueKey('script-aberto-${script.nome}'),
          script: script,
          aoSalvar: () => _salvarComScript(script),
          aoMudar: () => setState(() {}),
          aoUsarVariavel: _garantirVariavel,
          variaveis: () {
            final v = _objetoJson(ed.estadoJson())['vars'];
            return v is Map ? [for (final k in v.keys) '$k'] : const <String>[];
          },
          objetos: () => _nomesParaBlocos('copiavel'),
          botoes: () => [...ModeloUi(_objetoJson(ed.estadoJson())).ids],
        );

  /// Centro: abas e, embaixo, a cena (com a barra onde o dev escolheu) ou o script.
  Widget _centro() {
    final script = _scriptAtual;
    return Column(children: [
      _abas(),
      if (arr.barra == 'cena') _faixaDaBarra(),
      Expanded(
        child: Row(children: [
          if (arr.barra == 'esquerda') _faixaDaBarra(vertical: true),
          Expanded(
            child: script == null ? _viewport() : _editorDoScript(script),
          ),
        ]),
      ),
      if (aba == null && _pintura) _barraPintura(),
      if (arr.barra == 'baixo') _faixaDaBarra(),
    ]);
  }

  /// Abas da esquerda: os objetos da cena, as camadas e os arquivos do projeto.
  Widget _abasEsquerda() => AbasPainel([
        ('aba-objetos', modoUI ? 'Elementos' : 'Objetos', modoUI ? 'Interfaces e elementos' : 'Objetos da cena', !abaArquivos && (modoUI || !abaCamadas),
            () => setState(() => abaArquivos = abaCamadas = false)),
        if (!modoUI)
          ('aba-camadas', 'Camadas', 'Ordem, paralaxe e fundo', !abaArquivos && abaCamadas, () => setState(() {
                abaArquivos = false;
                abaCamadas = true;
              })),
        ('aba-arquivos', 'Arquivos', 'Cenas, scripts, imagens e sons', abaArquivos, () => setState(() => abaArquivos = true)),
      ]);

  Future<void> _verImagem(String rel) async {
    final usar = await showDialog<bool>(
      context: context,
      builder: (_) =>
          DialogoImagem(caminho: '${ed.projetoTexto(1)}/assets/$rel', nome: rel, podeUsar: sel != null && !previa && !modoUI),
    );
    final s = sel;
    if (usar != true || !mounted || s == null || previa) return;
    _tentar(() => ed.spriteDefinir(s, rel), nomesTambem: true);
  }

  Widget _painelEsquerdo() {
    if (!abaArquivos) return abaCamadas ? _painelCamadas() : _hierarquia();
    if (!ed.projetoAtivo) {
      return Container(
        color: Cores.painel,
        alignment: Alignment.topLeft,
        padding: const EdgeInsets.all(12),
        child: Text('Abra ou crie um projeto para ter cenas, scripts e arquivos.',
            style: TextStyle(fontSize: 12, color: Cores.fraco)),
      );
    }
    return PainelArquivos(
      cenas: (t) => [for (final x in cenas) if (x.nome.toLowerCase().contains(t)) _linhaCena(x)],
      quantasCenas: cenas.length,
      aoNovaCena: previa ? null : _cenaNova,
      scripts: _listaScripts(),
      imagens: _listaImagens(),
      outros: _listaArquivos(),
      modelos: _modelos(),
      aoPorModelo: _porModelo,
      aoMenuModelo: (n, p) => _menuModelo(n, _local(p)),
      aoNovoModelo: _importarModelo,
      scriptAberto: aba,
      deBlocos: _deBlocos,
      daCena: _scriptsDaCena().toSet(),
      aoNovoScript: (p) => _menuNovoScript(_local(p)),
      aoAbrirScript: _abrirScript,
      raiz: ed.projetoTexto(1),
      aoVerImagem: _verImagem,
      aoNovoArquivo: (t) => switch (t) {
        TipoArquivo.imagem => _importarImagem(),
        TipoArquivo.som => _importarArquivo('sons', const ['wav', 'ogg']),
        TipoArquivo.fonte => _importarArquivo('fontes', const ['ttf', 'otf']),
      },
      aoMenu: (a, p) => _menuArquivo(a, _local(p)),
    );
  }

  Widget _barraStatus() => Container(
        height: 28,
        padding: const EdgeInsets.symmetric(horizontal: 12),
        decoration: BoxDecoration(color: Cores.painel, border: Border(top: BorderSide(color: Cores.linha))),
        child: Row(children: [
          Tooltip(message: arquivo ?? '', child: Text(arquivo?.split(RegExp(r'[\\/]')).last ?? 'sem arquivo', style: letraCampo(Cores.fraco, 11.5))),
          if (ed.alterado) Text('   Não salvo', style: letraCampo(Cores.texto, 11.5)),
          const SizedBox(width: 16),
          Expanded(
            child: Text(
              status,
              overflow: TextOverflow.ellipsis,
              style: letraCampo(statusErro ? Cores.erro : Cores.fraco, 11.5),
            ),
          ),
          if (_playJaRodou) ...[
            Botao(errosJogo.rotuloBotao,
                ativo: errosJogo.temErros,
                dica: 'Erros do jogo no último Play (script, componente, regra). O jogo não cai por eles.',
                onPressed: _mostrarErros),
            const SizedBox(width: 8),
          ],
          Text(
            cursor == null ? '' : 'x ${cursor!.dx.round()}  y ${cursor!.dy.round()}   ',
            style: letraCampo(Cores.fraco, 11.5),
          ),
          Botao('−', onPressed: () => _zoomBotao(1 / 1.25), dica: 'Reduzir (roda do mouse)'),
          GestureDetector(
            key: const ValueKey('enquadrar'),
            behavior: HitTestBehavior.opaque,
            onTap: () => _naUi ? vpUi.aoEnquadrar?.call() : _enquadrar(),
            child: SizedBox(
              width: 46,
              child: Text('${((_naUi ? vpUi : vp).zoom * 100).round()}%', textAlign: TextAlign.center, style: letraCampo(Cores.fraco, 11.5)),
            ),
          ),
          Botao('+', onPressed: () => _zoomBotao(1.25), dica: 'Ampliar (roda do mouse)'),
        ]),
      );

  @override
  Widget build(BuildContext context) {
    return CallbackShortcuts(
      bindings: {
        const SingleActivator(LogicalKeyboardKey.keyS, control: true): _salvar,
        const SingleActivator(LogicalKeyboardKey.keyO, control: true): _abrir,
        const SingleActivator(LogicalKeyboardKey.keyN, control: true): _novo,
        const SingleActivator(LogicalKeyboardKey.f5): () => _play(),
      },
      child: Scaffold(
        body: Stack(children: [
          Column(children: [
            _barra(),
            if (modoUI && !previa) Expanded(child: _modoUI()) else Expanded(
              child: Row(children: [
                SizedBox(width: arr.esquerda, child: Column(children: [_abasEsquerda(), Expanded(child: _painelEsquerdo())])),
                Divisor(
                  key: const ValueKey('divisor-esquerdo'),
                  aoArrastar: (dx) => setState(() => arr.esquerda =
                      (arr.esquerda + dx).clamp(Arrumacao.esquerdaMin, Arrumacao.esquerdaMax).toDouble()),
                  aoSoltar: () => arr.gravar(_arquivoArrumacao),
                ),
                Expanded(child: _centro()),
                Divisor(
                  key: const ValueKey('divisor-direito'),
                  aoArrastar: (dx) => setState(() => arr.direita =
                      (arr.direita - dx).clamp(Arrumacao.direitaMin, Arrumacao.direitaMax).toDouble()),
                  aoSoltar: () => arr.gravar(_arquivoArrumacao),
                ),
                SizedBox(width: arr.direita, child: _inspetor()),
              ]),
            ),
            _barraStatus(),
          ]),
          if (_arrastandoBarra) Positioned.fill(child: _destinos()),
        ]),
      ),
    );
  }
}

/// Um quadro da imagem, inteiro e centrado, para as listas.
class _PintorFigura extends CustomPainter {
  const _PintorFigura(this.imagem, this.quadro);
  final ui.Image imagem;
  final (int, int)? quadro;
  @override
  void paint(Canvas c, Size s) {
    final w = (quadro?.$1 ?? imagem.width).toDouble(), h = (quadro?.$2 ?? imagem.height).toDouble();
    final k = math.min(s.width / w, s.height / h);
    c.drawImageRect(imagem, Rect.fromLTWH(0, 0, w, h), Rect.fromCenter(center: s.center(Offset.zero), width: w * k, height: h * k),
        Paint()..filterQuality = FilterQuality.low);
  }

  @override
  bool shouldRepaint(_PintorFigura a) => a.imagem != imagem || a.quadro != quadro;
}
