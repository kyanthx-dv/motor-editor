// Modo UI do editor: as interfaces da cena por cima do mapa em cinza. À esquerda as interfaces e os elementos, no meio
// a tela do jogo, à direita o que dá para mudar. Cada gesto vira uma única mudança em `estado` (um Ctrl+Z).
import 'dart:convert';
import 'dart:io';
import 'dart:math' as math;
import 'dart:ui' as ui;

import 'package:flutter/gestures.dart';
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'avancado.dart';
import 'contorno.dart';
import 'blocos.dart' show Bloco, novoBloco;
import 'cor.dart';
import 'inspetor.dart';
import 'interface.dart';
import 'json_curto.dart';
import 'luz.dart';
import 'nivel.dart';
import 'paineis.dart';
import 'tema.dart';
import 'ui_modelo.dart';
import 'ui_pintor.dart';
import 'vista.dart';

const _iconesUi = <String, IconData>{
  'botao': Icons.smart_button_outlined,
  'joystick': Icons.gamepad_outlined,
  'analogico': Icons.control_camera,
  'alternar': Icons.toggle_on_outlined,
  'slider': Icons.linear_scale,
  'texto': Icons.title,
  'barra': Icons.battery_5_bar,
  'imagem': Icons.image_outlined,
  'painel': Icons.crop_din,
  'coluna': Icons.view_agenda_outlined,
  'linha': Icons.view_column_outlined,
  'lista': Icons.list_alt,
};

/// Aparelhos para conferir a interface: rótulo e proporção deitada (`null` = a tela base do jogo).
/// O último diz se é celular: some o que é só do outro aparelho.
const _aparelhos = <(String, double?, bool?)>[
  ('Tela base', null, null),
  ('PC 16:9', 16 / 9, false),
  ('Celular 20:9', 20 / 9, true),
  ('Celular 16:9', 16 / 9, true),
  ('Tablet 4:3', 4 / 3, true),
];

/// Atalhos do modo UI, como aparecem na ajuda.
const atalhosUi = <(String, String)>[
  ('Arrastar', 'Move; os cantos mudam o tamanho (Alt solta do encaixe, Shift mantém a proporção)'),
  ('Clique duplo', 'Escolhe o filho'),
  ('Ctrl ou Shift + clique', 'Junta ou tira da seleção'),
  ('Arrastar no vazio', 'Escolhe tudo o que o retângulo tocar'),
  ('Ctrl+A', 'Escolhe todos'),
  ('Setas', 'Move 1 pixel (Shift: 10)'),
  ('Tab', 'Próximo elemento (Shift: anterior)'),
  ('Enter', 'Entra no primeiro filho'),
  ('Esc', 'Volta para o pai; de novo, solta a seleção'),
  ('F2', 'Muda o nome'),
  ('Ctrl+D', 'Duplica'),
  ('Ctrl+C / X / V', 'Copia, recorta e cola'),
  ('Ctrl+G', 'Põe dentro de um painel novo'),
  ('Ctrl+B / Ctrl+I', 'Negrito e itálico'),
  ('[ e ]', 'Leva para trás e traz para a frente'),
  ('H', 'Esconde ou mostra'),
  ('L', 'Tranca ou destranca'),
  ('Delete', 'Apaga'),
  ('Ctrl+Z / Ctrl+Y', 'Desfaz e refaz'),
  ('Ctrl+S', 'Salva'),
  ('Home', 'Mostra a tela toda'),
  ('F5', 'Joga'),
];

/// A tela do jogo no aparelho: a base cresce no lado que sobrar (como o player faz no celular).
Size telaNoAparelho(Size base, double? aspecto) {
  if (aspecto == null) return base;
  final a = base.width >= base.height ? aspecto : 1 / aspecto;
  return a >= base.width / base.height
      ? Size((base.height * a).roundToDouble(), base.height)
      : Size(base.width, (base.width / a).roundToDouble());
}

String _tipoDe(Json e) => switch (e['tipo']) {
      'joystick' => e['mover'] == false || (e['mover'] == null && e['vars'] != null) ? 'analogico' : 'joystick',
      'painel' when e['layout'] is String => e['layout'] as String,
      final t => '$t',
    };

String _rotuloDe(Json e) {
  final t = e['texto'];
  final id = e['id'];
  if (id is String) return t is String && t.isNotEmpty ? '$id   "$t"' : id;
  return t is String && t.isNotEmpty ? '"$t"' : '${e['tipo']}';
}

/// Um evento a pôr no script da interface, nas duas línguas.
class PedidoScript {
  const PedidoScript({required this.interface, required this.blocos, required this.evento, required this.lua});

  /// Do elemento [id]: quando tocam nele ou, num texto, a mudança do que ele diz.
  factory PedidoScript.de({required String id, required bool texto, required bool segura, String? interface, required bool blocos, Bloco? dentro}) {
    final como = segura ? 'segurou' : 'tocado';
    return PedidoScript(
      interface: interface,
      blocos: blocos,
      evento: texto
          ? {...novoBloco('comecar'), 'corpo': <dynamic>[{...novoBloco('texto_ui'), 'id': id}]}
          : {...novoBloco('botao'), 'id': id, 'como': como, 'corpo': <dynamic>[if (dentro != null) dentro]},
      lua: texto
          ? 'quando("comecar", function(e)\n  e:mudar_ui("$id", "texto", "Olá!")\nend)\n'
          : 'quando("botao", "$id"${segura ? ', "segurou"' : ''}, function(e)\nend)\n',
    );
  }
  final String? interface;
  final bool blocos;
  final Bloco evento;
  final String lua;
}

class EditorUi extends StatefulWidget {
  const EditorUi({
    super.key,
    required this.estado,
    required this.tela,
    required this.vp,
    required this.mapa,
    required this.imagens,
    required this.raiz,
    required this.aplicar,
    required this.avisar,
    required this.carregarImagem,
    required this.pedirImagem,
    this.desfazer,
    this.refazer,
    this.salvar,
    this.aoMudarVista,
    this.abas,
    this.arquivos,
    this.abasDosScripts = const [],
    this.centro,
    this.aoMostrarUi,
    required this.scriptsDe,
    required this.abrirScript,
    required this.programar,
    this.elementosDe,
    this.tirarDoElemento,
    this.larguraEsquerda = 230,
    this.larguraDireita = 280,
  });

  final Map<String, dynamic> estado;

  /// Tela base do jogo (800x450 ou 450x800).
  final Size tela;

  /// Enquadramento do modo UI (o [mapa] desenha com o mesmo).
  final VistaViewport vp;
  final CustomPainter mapa;
  final Map<String, ui.Image> imagens;

  /// Pasta do projeto (`null` sem projeto).
  final String? raiz;

  /// Grava as chaves mudadas de `estado` (`null` = tirar a chave), tudo num passo só do desfazer.
  final void Function(Map<String, Object?>) aplicar;
  final void Function(String, {bool erro}) avisar;
  final void Function(String) carregarImagem;

  /// Escolhe (ou importa) um PNG do projeto; devolve o caminho em `assets/`.
  final Future<String?> Function() pedirImagem;
  final VoidCallback? desfazer, refazer, salvar;

  /// O zoom ou a posição mudou (a barra de baixo mostra o zoom).
  final VoidCallback? aoMudarVista;
  final double larguraEsquerda, larguraDireita;

  /// Trilho da esquerda (elementos ou arquivos) e, quando escolhido, o painel de arquivos.
  final Widget? abas, arquivos;
  final List<Widget> abasDosScripts;

  /// Um script aberto, no lugar da tela.
  final Widget? centro;

  /// Volta do script para a tela.
  final VoidCallback? aoMostrarUi;

  /// Scripts que usam o elemento.
  final List<String> Function(String id) scriptsDe;
  final void Function(String nome) abrirScript;
  final void Function(PedidoScript) programar;

  /// Elementos em que um script mexe.
  final Set<String> Function(String script)? elementosDe;
  final void Function(String script, String id)? tirarDoElemento;

  @override
  State<EditorUi> createState() => _EditorUiState();
}

class _EditorUiState extends State<EditorUi> with SingleTickerProviderStateMixin {
  late ModeloUi _m = ModeloUi(widget.estado);
  List<int>? _sel, _sobre;
  int _aparelho = 0;
  double? get _aspecto => _aparelhos[_aparelho].$2;
  bool? get _celular => _aparelhos[_aparelho].$3;
  /// Grupos fechados na lista de elementos (só a lista muda; o jogo e a tela não).
  static final Set<String> _fechados = {};
  bool _verBase = true, _encaixe = true, _ancoraAuto = true;
  List<Disposto> _itens = const [];
  List<(bool, double)> _linhas = const [];
  Size _caixa = Size.zero;
  bool _enquadrado = false;

  // gesto em curso
  (double, double)? _alca;
  Disposto? _alvo;
  Offset _ini = Offset.zero;
  bool _movendo = false, _panning = false;
  Offset? _direito;
  DateTime _ultimoToque = DateTime(0);
  Offset _ondeTocou = Offset.zero;

  final FocusNode _foco = FocusNode();
  final Set<String> _fontesLidas = {...letrasPadrao.values};
  static List<Json>? _copiado;

  late final AnimationController _anima = AnimationController(vsync: this)
    ..addListener(() => setState(() {}))
    ..addStatusListener((s) {
      if (s == AnimationStatus.completed) setState(() => _efeito = null);
    });
  String? _efeito;

  @override
  void didUpdateWidget(EditorUi velho) {
    super.didUpdateWidget(velho);
    if (_alvo != null) return; // o gesto só vai para a cena quando solta
    // Igual ao que já está aqui: fica o mesmo modelo (uma janela aberta pode estar mexendo num elemento dele).
    if (_m.mudancas(widget.estado).isEmpty) return;
    _m = ModeloUi(widget.estado, atual: _m.atual);
    if (_sel != null && _m.em(_sel!) == null) _sel = null;
  }

  @override
  void dispose() {
    _anima.dispose();
    _foco.dispose();
    super.dispose();
  }

  // ---------- estado ----------

  Size get _tela => telaNoAparelho(widget.tela, _aspecto);

  /// Canto da tela no mundo: a tela que cresceu fica centrada na base, como no player sem câmera.
  Offset get _origem => Offset((widget.tela.width - _tela.width) / 2, (widget.tela.height - _tela.height) / 2);

  Json? get _el => _sel == null ? null : _m.em(_sel!);

  void _gravar() {
    final d = _m.mudancas(widget.estado);
    if (d.isNotEmpty) widget.aplicar(d);
    if (mounted) setState(() {});
  }

  void _mudar(void Function() f) {
    f();
    _gravar();
  }

  void _escolher(List<int>? c) => setState(() {
        _sel = c;
        _daParte = null;
        _multi = null;
      });

  // ---------- vários de uma vez ----------

  /// Os outros escolhidos, sempre irmãos do principal: (principal, posições dos outros). Mudar o principal por outro
  /// caminho desfaz o grupo sozinho.
  (List<int>, Set<int>)? _multi;
  Set<int> get _outros => _multi != null && PintorUi.mesmo(_sel, _multi!.$1) ? _multi!.$2 : const {};
  bool get _varios => _outros.isNotEmpty;

  /// Tudo o que está escolhido, na ordem da pilha.
  List<List<int>> get _todos {
    final s = _sel;
    if (s == null) return const [];
    final pai = s.sublist(0, s.length - 1);
    return [for (final i in ({s.last, ..._outros}.toList()..sort())) [...pai, i]];
  }

  void _escolherVarios(List<List<int>> l) => setState(() {
        _daParte = null;
        _sel = l.isEmpty ? null : l.last;
        _multi = l.length < 2 ? null : (l.last, {for (final c in l.take(l.length - 1)) c.last});
      });

  static bool _irmao(List<int> a, List<int> b) => a.length == b.length && PintorUi.mesmo(a.sublist(0, a.length - 1), b.sublist(0, b.length - 1));

  /// Ctrl ou Shift + clique: entra ou sai do grupo.
  void _alternar(List<int> c) {
    final s = _sel;
    if (s == null) return _escolher(c);
    if (!_irmao(s, c)) return widget.avisar('Só dá para juntar elementos que estão no mesmo lugar da lista.');
    final l = _todos;
    final tem = l.any((x) => PintorUi.mesmo(x, c));
    _escolherVarios([for (final x in l) if (!PintorUi.mesmo(x, c)) x, if (!tem) c]);
  }

  static bool get _juntando =>
      HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed || HardwareKeyboard.instance.isShiftPressed;

  void _tudo() {
    final s = _sel, pai = s == null ? const <int>[] : s.sublist(0, s.length - 1);
    final n = pai.isEmpty ? _m.raiz.length : (_m.em(pai)?['filhos'] as List?)?.length ?? 0;
    _escolherVarios([for (var i = 0; i < n; i++) if (!_m.trancado([...pai, i])) [...pai, i]]);
  }

  /// Os escolhidos que dá para mover (num painel em coluna ou linha, quem manda é o painel).
  List<Disposto> get _soltos => [for (final c in _todos) if (_disposto(c) case final d? when d.fila == null) d];

  /// `esq`, `meio`, `dir`, `topo`, `centro`, `base`: pela moldura do grupo.
  void _alinhar(String como) {
    final l = _soltos;
    if (l.length < 2) return;
    final f = molduraDe([for (final d in l) d.caixa]);
    _mudar(() {
      for (final d in l) {
        final c = d.caixa;
        final (x, y) = switch (como) {
          'esq' => (f.x, c.y),
          'meio' => (f.cx - c.w / 2, c.y),
          'dir' => (f.dir - c.w, c.y),
          'topo' => (c.x, f.y),
          'centro' => (c.x, f.cy - c.h / 2),
          _ => (c.x, f.base - c.h),
        };
        posicionar(d.el, Caixa(x, y, c.w, c.h), d.pai);
      }
    });
  }

  void _distribuir(bool lado) {
    final l = _soltos;
    final novas = distribuir([for (final d in l) d.caixa], lado);
    _mudar(() {
      for (final (i, d) in l.indexed) {
        posicionar(d.el, novas[i], d.pai);
      }
    });
  }

  void _igualar(bool largura) {
    final p = _disposto(_sel);
    if (p == null) return;
    _mudar(() {
      for (final d in _soltos) {
        posicionar(d.el, Caixa(d.caixa.x, d.caixa.y, largura ? p.caixa.w : d.caixa.w, largura ? d.caixa.h : p.caixa.h), d.pai, tamanho: true);
      }
    });
  }

  /// A parte escolhida e de quem ela é (mudar o elemento escolhido por outro caminho a solta sozinha).
  (List<int>, String)? _daParte;
  String? get _parte {
    final p = _daParte, e = _el;
    if (p == null || e == null || !PintorUi.mesmo(_sel, p.$1)) return null;
    return partesDoControle[e['tipo']]?.any((x) => x.$1 == p.$2) ?? false ? p.$2 : null;
  }

  String _nomeDaParte(Json e, String p) => partesDoControle[e['tipo']]!.firstWhere((x) => x.$1 == p).$2;

  static bool _livreNaParte(ShortcutActivator a) =>
      a is SingleActivator &&
      const [LogicalKeyboardKey.keyZ, LogicalKeyboardKey.keyY, LogicalKeyboardKey.home, LogicalKeyboardKey.tab].contains(a.trigger);

  void _avisarParte() => widget.avisar('Esta parte é do controle: dá para mudar a aparência, mas não tirar, copiar nem mover.');

  void _abrirInterface(String? nome) {
    if (widget.centro != null) {
      widget.aoMostrarUi?.call();
      // voltar do script para a mesma tela mantém o elemento escolhido
      if (nome == _m.atual) return;
    }
    setState(() {
      _m.atual = nome;
      _sel = null;
    });
  }

  List<Disposto> _dispor(List<Object?> raiz, {bool ocultos = false}) =>
      dispor(raiz, _tela.width, _tela.height, (e) => medirTexto(e, _m.vars), comOcultos: ocultos, celular: _celular);

  /// Pede ao editor as imagens e registra as fontes que a interface usa.
  void _carregarUsados(List<Object?> l) {
    void imagem(Object? v) {
      if (v is String && v.isNotEmpty && !widget.imagens.containsKey(v)) widget.carregarImagem(v);
    }

    for (final e in l) {
      if (e is! Json) continue;
      imagem(e['icone']);
      if (e['tipo'] == 'imagem') imagem(e['arquivo']);
      if (e['bola'] is Json) imagem((e['bola'] as Json)['arquivo']);
      for (final k in ['estilo', 'hover', 'pressionado', 'preenchimento', 'ligado']) {
        final s = e[k];
        if (s is Json && s['imagem'] is Json) imagem((s['imagem'] as Json)['arquivo']);
      }
      if (e['fonte'] is String) _carregarFonte(e['fonte'] as String);
      if (e['filhos'] is List) _carregarUsados(e['filhos'] as List);
    }
  }

  Future<void> _carregarFonte(String rel) async {
    if (widget.raiz == null || !_fontesLidas.add(rel)) return;
    try {
      final bytes = await File('${widget.raiz}/assets/$rel').readAsBytes();
      await (FontLoader(familiaDe(rel))..addFont(Future.value(ByteData.sublistView(bytes)))).load();
      if (mounted) setState(() {});
    } on FileSystemException {
      // sem a fonte: o texto aparece com a do sistema
    }
  }

  List<String> _fontes() {
    final raiz = widget.raiz;
    if (raiz == null) return const [];
    final pasta = Directory('$raiz/assets/fontes');
    if (!pasta.existsSync()) return const [];
    return [
      for (final f in pasta.listSync().whereType<File>())
        if (RegExp(r'\.(ttf|otf)$', caseSensitive: false).hasMatch(f.path)) 'fontes/${f.path.split(RegExp(r'[\\/]')).last}'
    ]..sort();
  }

  // ---------- criar, apagar, copiar ----------

  Future<void> _criar({Offset? em, List<int>? dentro}) async {
    final semImagem = widget.raiz == null ? 'Precisa de um projeto aberto' : null;
    final tipo = await showDialog<String>(
      context: context,
      builder: (_) => DialogoEscolha(titulo: dentro == null ? 'Criar elemento' : 'Criar dentro de ${_m.em(dentro)?['id'] ?? 'painel'}', opcoes: [
        for (final t in tiposUi) Opcao(t.$1, t.$2, t.$3, t.$4, _iconesUi[t.$1]!, motivo: t.$1 == 'imagem' ? semImagem : null),
      ]),
    );
    if (tipo == null || !mounted) return;
    String? arquivo;
    (int, int)? tam;
    if (tipo == 'imagem') {
      arquivo = await widget.pedirImagem();
      if (arquivo == null || !mounted) return;
      tam = tamanhoPng('${widget.raiz}/assets/$arquivo');
    }
    _mudar(() {
      final e = _m.novo(tipo, arquivo: arquivo, tamanho: tam);
      if (tipo == 'alternar') _m.ligarInterruptor(e);
      final c = _m.inserir(e, dentro ?? const []);
      if (c == null) {
        widget.avisar('Não cabe: no máximo $maxNiveis painéis um dentro do outro.', erro: true);
        return;
      }
      if (dentro == null) {
        final (w, h) = e['w'] == null ? medirTexto(e, _m.vars) : (numero(e['w']), numero(e['h']));
        final tela = Caixa(0, 0, _tela.width, _tela.height);
        // Controles de jogo nascem onde o dedo alcança; o resto, no meio (ou onde o botão direito foi clicado).
        final centro = em ??
            switch (tipo) {
              'joystick' => Offset(w / 2 + 28, tela.h - h / 2 - 28),
              'analogico' => Offset(tela.w - w / 2 - 28, tela.h - h / 2 - 28),
              _ => Offset(tela.cx, tela.cy),
            };
        final caixa = Caixa(centro.dx - w / 2, centro.dy - h / 2, w, h);
        posicionar(e, caixa, tela, ancora: ancoraPerto(caixa, tela));
      }
      _sel = c;
    });
    _foco.requestFocus();
  }

  void _apagar() {
    if (_sel == null) return;
    final l = _todos;
    _mudar(() {
      for (final c in l.reversed) {
        _m.remover(c);
      }
      _sel = null;
    });
  }

  void _duplicar() {
    final l = _todos;
    if (l.isEmpty) return;
    _mudar(() {
      for (final c in l.reversed) {
        _m.duplicar(c);
      }
    });
    // cada cópia fica logo depois do original
    _escolherVarios([for (final (i, c) in l.indexed) [...c.sublist(0, c.length - 1), c.last + i + 1]]);
  }

  void _copiar() {
    final l = _todos;
    if (l.isEmpty) return;
    _copiado = [for (final c in l) copiar(_m.em(c))! as Json];
    widget.avisar('Copiado: ${l.length == 1 ? _rotuloDe(_el!) : '${l.length} elementos'}. Ctrl+V cola em qualquer interface.');
  }

  void _recortar() {
    if (_el == null) return;
    _copiar();
    _apagar();
  }

  void _agrupar() {
    final d = _disposto(_sel);
    if (d == null) return;
    if (_varios) {
      final l = _todos, caixas = [for (final c in l) _disposto(c)?.caixa];
      if (d.fila != null || caixas.contains(null)) return widget.avisar('Estes elementos são arrumados pelo painel: tire-os de lá antes de agrupar.', erro: true);
      List<int>? c;
      _mudar(() => c = _m.agruparVarios(l, [...caixas.nonNulls], d.pai));
      return c == null ? widget.avisar('Não cabe: no máximo $maxNiveis níveis.', erro: true) : _escolher(c);
    }
    if (d.fila != null) return widget.avisar('O painel arruma os filhos em ${d.fila}: tire-o de lá antes de agrupar.', erro: true);
    _mudar(() {
      final c = _m.agrupar(d.caminho, d.caixa, d.pai);
      c == null ? widget.avisar('Não cabe: no máximo $maxNiveis níveis.', erro: true) : _sel = c;
    });
  }

  void _cadeado(List<int> c) {
    final e = _m.em(c);
    if (e != null) _mudar(() => _m.alternarCadeado(e));
  }

  void _esconder() {
    final l = [for (final c in _todos) _m.em(c)!];
    final some = l.any(aparece);
    if (l.isNotEmpty) _mudar(() => l.forEach((e) => some ? e['visivel'] = false : e.remove('visivel')));
  }

  /// Anda entre os irmãos, na ordem da lista à esquerda.
  void _vizinho(int d) {
    final s = _sel;
    final n = s == null || s.length == 1 ? _m.raiz.length : ((_m.em(s.sublist(0, s.length - 1))?['filhos'] as List?)?.length ?? 0);
    if (n == 0) return;
    if (s == null) return _escolher([n - 1]);
    _escolher([...s.sublist(0, s.length - 1), (s.last - d) % n]);
  }

  void _entrar() {
    final f = _el?['filhos'];
    if (f is List && f.isNotEmpty && _el!['tipo'] != 'lista') _escolher([..._sel!, f.length - 1]);
  }

  Future<void> _renomearSel() async {
    final e = _el;
    if (e == null) return;
    final n = await _pedirNome('Nome do elemento', '', '${e['id'] ?? ''}');
    if (n == null || !mounted) return;
    _mudar(() {
      if (!_m.renomear(e, n)) widget.avisar('Já existe um elemento "${n.trim()}".', erro: true);
    });
  }

  /// Negrito ou itálico nas letras do elemento (ou do texto dentro dele).
  void _letra({bool negrito = false, bool italico = false}) {
    final e = _el;
    final t = e == null ? null : ModeloUi.textoDe(e);
    if (t == null) return;
    final agora = estiloDaLetra(t['fonte']);
    if (agora == null) {
      widget.avisar('Negrito e itálico valem na letra Padrão. Noutra fonte, importe o arquivo dela em negrito.');
      return;
    }
    _mudar(() => t['fonte'] = letrasPadrao[(agora.$1 != negrito, agora.$2 != italico)]!);
  }

  void _verAtalhos() => showDialog<void>(
        context: context,
        builder: (c) => Dialog(
          backgroundColor: Cores.painel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
          child: Container(
            width: 460,
            padding: const EdgeInsets.all(16),
            child: SingleChildScrollView(
              child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                const Text('Atalhos do modo UI', style: TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
                const SizedBox(height: 10),
                for (final a in atalhosUi)
                  Padding(
                    padding: const EdgeInsets.symmetric(vertical: 3),
                    child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
                      SizedBox(width: 124, child: Text(a.$1, style: letra(12, Cores.acento))),
                      Expanded(child: Text(a.$2, style: const TextStyle(fontSize: 12))),
                    ]),
                  ),
                const SizedBox(height: 12),
                Align(alignment: Alignment.centerRight, child: Botao('Fechar', onPressed: () => Navigator.of(c).pop())),
              ]),
            ),
          ),
        ),
      );

  void _colar() {
    final l = _copiado;
    if (l == null) return;
    final novos = <List<int>>[];
    _mudar(() {
      for (final c in l) {
        final e = _m.clonar(c);
        _m.garantirVars(_varsDe(e));
        if (_m.inserir(e, const []) case final onde?) novos.add(onde);
      }
    });
    _escolherVarios(novos);
  }

  /// Variáveis que um elemento colado (talvez de outra cena) precisa.
  Map<String, Object> _varsDe(Json e) {
    final r = <String, Object>{};
    void ver(Json x) {
      if (x['texto'] is String) _m.definirTexto(x, x['texto'] as String);
      if (x['vars'] is Json) {
        (x['vars'] as Json).forEach((k, v) => r['$v'] = k == 'ativo' ? false : 0);
      }
      if (x['variavel'] is String) r[x['variavel'] as String] = x['tipo'] == 'alternar' ? false : 0;
      for (final k in ['valor', 'max']) {
        if (x['tipo'] == 'barra' && x[k] is String) r[x[k] as String] = 0;
      }
      for (final f in (x['filhos'] as List? ?? const [])) {
        if (f is Json) ver(f);
      }
    }

    ver(e);
    return r;
  }

  void _empurrar(double dx, double dy) {
    final l = _soltos;
    if (l.isEmpty) return;
    _mudar(() {
      for (final d in l) {
        posicionar(d.el, d.caixa.mover(dx, dy), d.pai);
      }
    });
  }

  Disposto? _disposto(List<int>? c) => c == null ? null : _itens.where((i) => PintorUi.mesmo(c, i.caminho)).firstOrNull;

  // ---------- gestos ----------

  Offset _naInterface(Offset local) => widget.vp.mundo(local) - _origem;

  Disposto? _sob(Offset p) => _itens.reversed
      .where((i) => i.caixa.contem(p.dx, p.dy) && (i.recorte?.contem(p.dx, p.dy) ?? true) && !_m.trancado(i.caminho))
      .firstOrNull;

  /// O que um clique escolhe: o elemento de fora; com clique duplo, um nível mais para dentro.
  List<int>? _alvoDoClique(Offset p, bool duplo) {
    final d = _sob(p);
    if (d == null) return null;
    final s = _sel;
    if (s != null && s.first == d.caminho.first) {
      final contem = _disposto(s)?.caixa.contem(p.dx, p.dy) ?? false;
      if (duplo) {
        final n = math.min(d.caminho.length, contem ? s.length + 1 : 1);
        return d.caminho.sublist(0, n);
      }
      if (contem) return s;
    }
    return [d.caminho.first];
  }

  /// Quem se move junto com o elemento puxado.
  List<Disposto> _juntos = const [];

  /// Retângulo de seleção em curso (na tela do editor).
  Offset? _marcaIni, _marcaFim;

  void _fecharMarca() {
    final a = _marcaIni!, b = _marcaFim!;
    _marcaIni = _marcaFim = null;
    if ((a - b).distance < 4) return setState(() {});
    final p = _naInterface(a), q = _naInterface(b);
    final area = Caixa(math.min(p.dx, q.dx), math.min(p.dy, q.dy), (p.dx - q.dx).abs(), (p.dy - q.dy).abs());
    final antes = _juntando && _sel?.length == 1 ? {for (final c in _todos) c.last} : <int>{};
    final pegos = {
      ...antes,
      for (final i in _itens)
        if (i.caminho.length == 1 && !_m.trancado(i.caminho) && i.caixa.corte(area) != null) i.caminho.first,
    }.toList()
      ..sort();
    _escolherVarios([for (final i in pegos) [i]]);
  }

  void _down(PointerDownEvent e) {
    _foco.requestFocus();
    if (e.buttons & (kSecondaryMouseButton | kMiddleMouseButton) != 0) {
      _panning = true;
      _direito = e.buttons & kSecondaryMouseButton != 0 ? e.position : null;
      return;
    }
    final p = _naInterface(e.localPosition);
    _ini = p;
    final atual = _disposto(_sel);
    if (atual != null && !_varios && !_juntando && !_m.trancado(atual.caminho)) {
      final r = widget.vp.tela(_origem + Offset(atual.caixa.x, atual.caixa.y)) & Size(atual.caixa.w, atual.caixa.h) * widget.vp.zoom;
      for (final a in alcas) {
        if ((e.localPosition - Offset(r.left + a.$1 * r.width, r.top + a.$2 * r.height)).distance <= 9) {
          _alca = a;
          _alvo = atual;
          return;
        }
      }
    }
    final agora = DateTime.now();
    final duplo = agora.difference(_ultimoToque).inMilliseconds < 350 && (e.localPosition - _ondeTocou).distance < 6;
    _ultimoToque = agora;
    _ondeTocou = e.localPosition;
    if (_juntando) {
      final d = _sob(p), s = _sel;
      // no mesmo nível do que já está escolhido
      final c = d == null ? null : (s != null && s.length > 1 && d.caminho.length >= s.length ? d.caminho.sublist(0, s.length) : [d.caminho.first]);
      if (c == null) {
        _marcaIni = _marcaFim = e.localPosition;
      } else {
        _alternar(c);
      }
      return;
    }
    if (!duplo && _varios) {
      final t = _sob(p);
      final n = _sel!.length;
      final dentro = t == null || t.caminho.length < n ? null : _todos.where((x) => PintorUi.mesmo(x, t.caminho.sublist(0, n))).firstOrNull;
      if (dentro != null) {
        // já está no grupo: arrastar leva todos; só clicar escolhe este
        final resto = {for (final x in _todos) if (!PintorUi.mesmo(x, dentro)) x.last};
        setState(() {
          _daParte = null;
          _sel = dentro;
          _multi = (dentro, resto);
          _alvo = _disposto(dentro);
          _juntos = [for (final d in _soltos) if (!PintorUi.mesmo(d.caminho, dentro)) d];
        });
        return;
      }
    }
    final c = _alvoDoClique(p, duplo);
    if (c == null) _marcaIni = _marcaFim = e.localPosition;
    setState(() {
      _daParte = null;
      _multi = null;
      _juntos = const [];
      _sel = c;
      _alvo = _disposto(c);
    });
  }

  void _move(PointerMoveEvent e) {
    if (_panning) {
      setState(() => widget.vp.deslocar(e.delta));
      return;
    }
    if (_marcaIni != null) return setState(() => _marcaFim = e.localPosition);
    final a = _alvo;
    if (a == null) return;
    final d = _naInterface(e.localPosition) - _ini;
    if (!_movendo && (d * widget.vp.zoom).distance < 3) return;
    _movendo = true;
    final livre = HardwareKeyboard.instance.isAltPressed || !_encaixe;
    final perto = 6 / widget.vp.zoom;
    final irmaos = [
      a.pai,
      for (final i in _itens)
        if (i.caminho.length == a.caminho.length &&
            i.caminho.last != a.caminho.last &&
            !_juntos.any((j) => PintorUi.mesmo(j.caminho, i.caminho)) &&
            PintorUi.mesmo(i.caminho.sublist(0, i.caminho.length - 1), a.caminho.sublist(0, a.caminho.length - 1)))
          i.caixa
    ];
    setState(() {
      final al = _alca;
      if (al == null) {
        var c = a.caixa.mover(a.fila == 'linha' ? 0 : d.dx, a.fila == 'coluna' ? 0 : d.dy);
        _linhas = const [];
        if (!livre && a.fila == null) {
          final (preso, linhas) = encaixar(c, irmaos, perto);
          c = preso;
          _linhas = linhas;
        }
        posicionar(a.el, c, a.pai);
        for (final j in _juntos) {
          posicionar(j.el, j.caixa.mover(c.x - a.caixa.x, c.y - a.caixa.y), j.pai);
        }
        return;
      }
      var l = a.caixa.x, t = a.caixa.y, r = a.caixa.dir, b = a.caixa.base;
      if (al.$1 == 0) l = math.min(l + d.dx, r - 4);
      if (al.$1 == 1) r = math.max(r + d.dx, l + 4);
      if (al.$2 == 0) t = math.min(t + d.dy, b - 4);
      if (al.$2 == 1) b = math.max(b + d.dy, t + 4);
      _linhas = const [];
      if (!livre) {
        // só o lado que está sendo puxado encaixa
        final (px, lx) = encaixar(Caixa(al.$1 == 0 ? l : r, 0, 0, 0), [for (final g in irmaos) Caixa(g.x, -1e6, g.w, 0)], perto);
        final (py, ly) = encaixar(Caixa(0, al.$2 == 0 ? t : b, 0, 0), [for (final g in irmaos) Caixa(-1e6, g.y, 0, g.h)], perto);
        if (al.$1 == 0) l = px.x;
        if (al.$1 == 1) r = px.x;
        if (al.$2 == 0) t = py.y;
        if (al.$2 == 1) b = py.y;
        _linhas = [if (al.$1 != 0.5) ...lx.where((x) => x.$1), if (al.$2 != 0.5) ...ly.where((x) => !x.$1)];
      }
      // joystick e botão redondo continuam redondos nos cantos
      final redondo = a.el['tipo'] == 'joystick' || a.el['forma'] == 'circulo' || HardwareKeyboard.instance.isShiftPressed;
      if (redondo && al.$1 != 0.5 && al.$2 != 0.5 && a.caixa.h > 0) {
        final k = a.caixa.w / a.caixa.h;
        final w = math.max(r - l, (b - t) * k), h = w / k;
        if (al.$1 == 0) {
          l = r - w;
        } else {
          r = l + w;
        }
        if (al.$2 == 0) {
          t = b - h;
        } else {
          b = t + h;
        }
      }
      posicionar(a.el, Caixa(l, t, r - l, b - t), a.pai, tamanho: true);
    });
  }

  void _solta(Offset? local, Offset? global) {
    if (_panning) {
      _panning = false;
      final ini = _direito;
      _direito = null;
      if (ini != null && global != null && local != null && (global - ini).distance < 6) _menuDoElemento(local, global);
      return;
    }
    if (_marcaIni != null) return _fecharMarca();
    final a = _alvo;
    final juntos = _juntos;
    final moveu = _movendo;
    final puxou = _alca != null;
    setState(() {
      _alca = null;
      _alvo = null;
      _movendo = false;
      _linhas = const [];
      _juntos = const [];
    });
    if (a != null && !moveu && _varios) return _escolher(a.caminho);
    if (a == null || !moveu) return;
    // Puxar um texto pela lateral dá-lhe uma largura: passa a quebrar de linha, e a altura segue as linhas.
    if (puxou && a.el['tipo'] == 'texto') {
      a.el['modo'] ??= 'quebrar';
      if (a.el['modo'] == 'uma' || a.caixa.h == numero(a.el['h'])) a.el.remove('h');
    }
    if (!puxou && _ancoraAuto && a.caminho.length == 1) {
      final agora = _dispor(_m.raiz, ocultos: true);
      for (final x in [a, ...juntos]) {
        final d = agora.where((i) => PintorUi.mesmo(x.caminho, i.caminho)).firstOrNull;
        if (d != null) posicionar(d.el, d.caixa, d.pai, ancora: ancoraPerto(d.caixa, d.pai));
      }
    }
    _gravar();
  }

  void _roda(PointerSignalEvent e) {
    if (e is! PointerScrollEvent) return;
    setState(() => widget.vp.zoomEm(e.localPosition, VistaViewport.fatorDaRoda(e.scrollDelta.dy)));
    widget.aoMudarVista?.call();
  }

  void _enquadrar() {
    if (_caixa.isEmpty) return;
    final z = Size(_tela.width, _tela.height);
    setState(() {
      widget.vp.enquadrar(_caixa, z.width, z.height, margem: 36);
      widget.vp.deslocar(-_origem * widget.vp.zoom);
    });
    widget.aoMudarVista?.call();
  }

  Future<void> _menuDoElemento(Offset local, Offset global) async {
    final p = _naInterface(local);
    final c = _alvoDoClique(p, false);
    // botão direito em cima do grupo mantém o grupo
    final t = _sob(p);
    if (!_varios || t == null || !_todos.any((x) => x.length <= t.caminho.length && PintorUi.mesmo(x, t.caminho.sublist(0, x.length)))) _escolher(c);
    await _menu(global, em: p);
  }

  Future<void> _menu(Offset global, {Offset? em}) async {
    final e = _el;
    final painel = ModeloUi.aceitaFilhos(e);
    PopupMenuItem<String> item(String v, String t, IconData i, {bool ativo = true, String atalho = ''}) => PopupMenuItem(
          value: v,
          enabled: ativo,
          height: 32,
          child: Row(children: [
            Icon(i, size: 16, color: ativo ? Cores.texto : Cores.fraco),
            const SizedBox(width: 10),
            Expanded(child: Text(t, style: const TextStyle(fontSize: 12.5))),
            const SizedBox(width: 16),
            Text(atalho, style: letra(11.5, Cores.fraco)),
          ]),
        );
    final base = Overlay.of(context).context.findRenderObject()! as RenderBox;
    final p = base.globalToLocal(global);
    final r = await showMenu<String>(
      context: context,
      color: Cores.painel,
      position: RelativeRect.fromLTRB(p.dx, p.dy, base.size.width - p.dx, base.size.height - p.dy),
      items: [
        item('criar', 'Criar elemento aqui…', Icons.add),
        if (painel) item('dentro', 'Criar filho…', Icons.add_box_outlined),
        if (e != null) ...[
          item('duplicar', 'Duplicar', Icons.copy_all_outlined, atalho: 'Ctrl+D'),
          item('copiar', 'Copiar', Icons.copy, atalho: 'Ctrl+C'),
          item('recortar', 'Recortar', Icons.content_cut, atalho: 'Ctrl+X'),
        ],
        item('colar', 'Colar', Icons.paste, ativo: _copiado != null, atalho: 'Ctrl+V'),
        if (e != null) ...[
          item('frente', 'Trazer para a frente', Icons.flip_to_front, atalho: ']'),
          item('tras', 'Levar para trás', Icons.flip_to_back, atalho: '['),
          item('agrupar', 'Pôr num painel novo', Icons.select_all, atalho: 'Ctrl+G'),
          item('cadeado', _m.travado(e) ? 'Destrancar' : 'Trancar', _m.travado(e) ? Icons.lock_open : Icons.lock_outline, atalho: 'L'),
          if (_sel!.length > 1) item('soltar', 'Tirar do pai', Icons.logout),
          item('codigo', 'Ver código (JSON)…', Icons.data_object),
          item('apagar', 'Apagar', Icons.delete_outline, atalho: 'Delete'),
        ],
      ],
    );
    if (!mounted || r == null) return;
    final s = _sel;
    switch (r) {
      case 'criar':
        await _criar(em: em);
      case 'dentro':
        await _criar(dentro: s);
      case 'duplicar':
        _duplicar();
      case 'copiar':
        _copiar();
      case 'recortar':
        _recortar();
      case 'agrupar':
        _agrupar();
      case 'cadeado':
        _cadeado(s!);
      case 'colar':
        _colar();
      case 'frente':
        _mudar(() => _sel = _m.reordenar(s!, 1 << 20));
      case 'tras':
        _mudar(() => _sel = _m.reordenar(s!, -(1 << 20)));
      case 'soltar':
        _soltarDoPainel(s!);
      case 'codigo':
        await _verCodigo();
      case 'apagar':
        _apagar();
    }
  }

  /// Muda de pai sem sair do lugar na tela.
  void _levar(List<int> de, List<int> para) {
    final d = _disposto(de);
    if (d == null) return;
    final pai = para.isEmpty ? Caixa(0, 0, _tela.width, _tela.height) : _disposto(para)?.caixa;
    if (pai == null) return;
    _mudar(() {
      final c = _m.levarPara(de, para);
      if (c == null) return;
      posicionar(d.el, d.caixa, pai, ancora: para.isEmpty && _ancoraAuto ? ancoraPerto(d.caixa, pai) : null);
      _sel = c;
    });
  }

  void _soltarDoPainel(List<int> c) => _levar(c, c.sublist(0, math.max(0, c.length - 2)));

  Future<void> _verCodigo() async {
    final e = _el;
    if (e == null) return;
    final t = await showDialog<String>(
      context: context,
      barrierDismissible: false,
      builder: (_) => DialogoCodigo(
        titulo: 'Elemento ${e['id'] ?? e['tipo']}',
        dica: 'O mesmo elemento em JSON. O player confere tudo ao jogar.',
        inicial: compacto(curtoElemento(e)),
        validar: (t) => erroDeJson(t) ?? erroNoElemento(jsonDecode(t)),
      ),
    );
    if (t == null || !mounted || _el == null) return;
    _mudar(() {
      final novo = abrirElemento(jsonDecode(t) as Json);
      final alvo = _el!
        ..clear()
        ..addAll(novo);
      _m.garantirVars(_varsDe(alvo));
    });
  }

  // ---------- meio: a tela do jogo ----------

  Widget _barraDoModo() {
    Widget chave(IconData i, String dica, bool ligado, VoidCallback f, String k) =>
        BotaoIcone(i, key: ValueKey(k), dica: dica, ativo: ligado, onPressed: f);
    final corte = Container(width: 1, height: 18, margin: const EdgeInsets.symmetric(horizontal: 7), color: Cores.linha);
    final ap = _aparelhos[_aparelho];
    return Container(
      height: 38,
      width: double.infinity,
      padding: const EdgeInsets.symmetric(horizontal: 6),
      decoration: BoxDecoration(color: Cores.viewport, border: Border(bottom: BorderSide(color: Cores.linha))),
      child: Row(children: [
        // o que não couber rola; o aparelho fica sempre à vista
        Expanded(
          child: SingleChildScrollView(
            scrollDirection: Axis.horizontal,
            child: Row(children: [
              BotaoIcone(Icons.add, key: const ValueKey('ui-criar'), dica: 'Criar botão, joystick, texto…', nome: 'Elemento', cor: Cores.acento, onPressed: _criar),
              corte,
              BotaoIcone(Icons.undo, key: const ValueKey('ui-desfazer'), dica: 'Desfazer (Ctrl+Z)', onPressed: widget.desfazer),
              BotaoIcone(Icons.redo, key: const ValueKey('ui-refazer'), dica: 'Refazer (Ctrl+Y)', onPressed: widget.refazer),
              BotaoIcone(Icons.save_outlined, key: const ValueKey('ui-salvar'), dica: 'Salvar (Ctrl+S)', onPressed: widget.salvar),
              corte,
              chave(Icons.grid_goldenratio, 'Encaixar nas bordas e no centro (Alt solta)', _encaixe, () => setState(() => _encaixe = !_encaixe), 'ui-encaixe'),
              chave(Icons.push_pin_outlined, 'Prender sozinho no canto mais perto: fica no lugar em qualquer celular', _ancoraAuto,
                  () => setState(() => _ancoraAuto = !_ancoraAuto), 'ui-ancora'),
              if (_m.atual != null)
                chave(Icons.layers_outlined, 'Mostrar atrás a interface que fica sempre na tela', _verBase, () => setState(() => _verBase = !_verBase), 'ui-base'),
            ]),
          ),
        ),
        BotaoIcone(Icons.center_focus_strong, dica: 'Ver a tela toda (Home)', onPressed: _enquadrar),
        BotaoIcone(Icons.keyboard_outlined, key: const ValueKey('ui-atalhos'), dica: 'Atalhos do teclado', onPressed: _verAtalhos),
        const SizedBox(width: 6),
        PopupMenuButton<int>(
          key: const ValueKey('ui-aparelho'),
          tooltip: 'Ver como fica em cada tela',
          color: Cores.painel,
          onSelected: (n) {
            setState(() => _aparelho = n);
            _enquadrar();
          },
          itemBuilder: (_) => [
            for (final (n, a) in _aparelhos.indexed)
              PopupMenuItem(
                value: n,
                height: 32,
                child: Row(children: [
                  Icon(_iconeDaTela(a.$3, a.$2), size: 16, color: n == _aparelho ? Cores.acento : Cores.fraco),
                  const SizedBox(width: 9),
                  Text(a.$1, style: TextStyle(fontSize: 12.5, color: n == _aparelho ? Cores.acento : Cores.texto)),
                ]),
              ),
          ],
          child: Container(
            height: 26,
            padding: const EdgeInsets.only(left: 8, right: 4),
            decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.bordaCampo)),
            child: Row(mainAxisSize: MainAxisSize.min, children: [
              Icon(_iconeDaTela(ap.$3, ap.$2), size: 15, color: Cores.fraco),
              const SizedBox(width: 6),
              Text(ap.$1, style: const TextStyle(fontSize: 12)),
              Icon(Icons.expand_more, size: 16, color: Cores.fraco),
            ]),
          ),
        ),
      ]),
    );
  }

  static IconData _iconeDaTela(bool? celular, double? aspecto) => celular == null
      ? Icons.crop_landscape
      : (!celular ? Icons.desktop_windows_outlined : (aspecto! < 1.5 ? Icons.tablet_android : Icons.phone_android));

  static const _cinza = ColorFilter.matrix(<double>[
    0.12, 0.30, 0.05, 0, 10, //
    0.12, 0.30, 0.05, 0, 11,
    0.12, 0.30, 0.05, 0, 14,
    0, 0, 0, 1, 0,
  ]);

  Widget _quadro() => LayoutBuilder(builder: (context, c) {
        _caixa = Size(c.maxWidth, c.maxHeight);
        widget.vp
          ..caixa = _caixa
          ..aoEnquadrar = _enquadrar;
        if (!_enquadrado && !_caixa.isEmpty) {
          _enquadrado = true;
          widget.vp
            ..enquadrar(_caixa, _tela.width, _tela.height, margem: 36)
            ..deslocar(-_origem * widget.vp.zoom);
          WidgetsBinding.instance.addPostFrameCallback((_) => widget.aoMudarVista?.call());
        }
        _itens = _dispor(_m.raiz, ocultos: true);
        return Listener(
          behavior: HitTestBehavior.opaque,
          onPointerDown: _down,
          onPointerMove: _move,
          onPointerHover: (e) {
            final s = _sob(_naInterface(e.localPosition));
            final novo = s == null ? null : [s.caminho.first];
            if (novo?.first != _sobre?.first) setState(() => _sobre = novo);
          },
          onPointerUp: (e) => _solta(e.localPosition, e.position),
          onPointerCancel: (_) => _solta(null, null),
          onPointerSignal: _roda,
          child: ClipRect(
            child: Stack(fit: StackFit.expand, children: [
              ColorFiltered(colorFilter: _cinza, child: CustomPaint(painter: widget.mapa)),
              CustomPaint(
                key: const ValueKey('ui-tela'),
                painter: PintorUi(
                  vp: widget.vp,
                  origem: _origem,
                  tela: _tela,
                  itens: _itens,
                  fundo: _m.atual != null && _verBase ? _dispor(_m.elementosDe(null)) : const [],
                  vars: _m.vars,
                  imagens: widget.imagens,
                  nome: _m.atual ?? 'Sempre na tela',
                  sel: _sel,
                  outros: [for (final c in _todos) if (!PintorUi.mesmo(_sel, c)) c],
                  sobre: _sobre,
                  linhas: _linhas,
                  efeito: _efeito == null ? null : (_efeito!, _anima.value),
                ),
              ),
              if (_marcaIni != null)
                Positioned.fromRect(
                  rect: Rect.fromPoints(_marcaIni!, _marcaFim!),
                  child: IgnorePointer(
                    child: Container(decoration: BoxDecoration(color: Cores.acento.withValues(alpha: 0.12), border: Border.all(color: Cores.acento))),
                  ),
                ),
              if (_m.raiz.isEmpty)
                IgnorePointer(
                  child: Center(
                    child: Text('Vazia. Clique em + Elemento para começar.', style: TextStyle(fontSize: 13, color: Cores.fraco)),
                  ),
                ),
            ]),
          ),
        );
      });

  // ---------- esquerda: interfaces e elementos ----------

  Future<void> _novaInterface() async {
    final n = await _pedirNome('Nova interface', 'loja, inventario, pausa…');
    if (n == null || !mounted) return;
    final nome = arrumarNome(n);
    _mudar(() {
      if (_m.criarInterface(nome)) {
        _sel = null;
      } else {
        widget.avisar(nome.isEmpty ? 'O nome precisa de letras ou números.' : 'Já existe uma interface "$nome".', erro: true);
      }
    });
  }

  Future<String?> _pedirNome(String titulo, String dica, [String inicial = '']) =>
      showDialog<String>(context: context, builder: (_) => _DialogoNome(titulo: titulo, dica: dica, inicial: inicial));

  Widget _linhaInterface(String? nome) {
    final ativa = _m.atual == nome;
    final aberta = nome != null && (_m.interfaces[nome] as Json?)?['aberta'] == true;
    return GestureDetector(
      key: ValueKey('ui-interface-${nome ?? '@base'}'),
      behavior: HitTestBehavior.opaque,
      onTap: () => _abrirInterface(nome),
      child: Container(
        height: 28,
        color: ativa ? Cores.selecao : Colors.transparent,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        child: Row(children: [
          Icon(nome == null ? Icons.push_pin_outlined : Icons.web_asset, size: 15, color: ativa ? Cores.acento : Cores.fraco),
          const SizedBox(width: 8),
          Expanded(
            child: Text(nome ?? 'Sempre na tela',
                overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, color: ativa ? Cores.acento : Cores.texto)),
          ),
          if (aberta) Tooltip(message: 'Já começa aberta', child: Icon(Icons.visibility_outlined, size: 14, color: Cores.fraco)),
        ]),
      ),
    );
  }

  Widget _botaozinho(String k, IconData i, String dica, Color cor, VoidCallback f) => Tooltip(
        message: dica,
        child: GestureDetector(
          key: ValueKey(k),
          behavior: HitTestBehavior.opaque,
          onTap: f,
          child: Padding(padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 5), child: Icon(i, size: 14, color: cor)),
        ),
      );

  String _chaveDoGrupo(List<int> c, Json e) => '${_m.atual ?? '@base'}/${e['id'] ?? c.join('-')}';
  bool _temDentro(Json e) => partesDoControle.containsKey(e['tipo']) || e['tipo'] != 'lista' && e['filhos'] is List && (e['filhos'] as List).isNotEmpty;

  Widget _linhaElemento(List<int> c, Json e) {
    final grupo = _temDentro(e), k = _chaveDoGrupo(c, e), fechado = _fechados.contains(k), visivel = aparece(e);
    final s = _todos.any((x) => PintorUi.mesmo(x, c));
    final linha = Container(
      height: 27,
      color: s ? Cores.selecao : Colors.transparent,
      padding: EdgeInsets.only(left: 2 + (c.length - 1) * 14, right: 4),
      child: Row(children: [
        GestureDetector(
          key: ValueKey('ui-abrir-${e['id'] ?? c.join('-')}'),
          behavior: HitTestBehavior.opaque,
          onTap: grupo ? () => setState(() => fechado ? _fechados.remove(k) : _fechados.add(k)) : null,
          child: SizedBox(width: 18, height: 27, child: grupo ? Icon(fechado ? Icons.chevron_right : Icons.expand_more, size: 16, color: Cores.fraco) : null),
        ),
        Icon(_iconesUi[_tipoDe(e)] ?? Icons.crop_square, size: 15, color: s ? Cores.acento : Cores.fraco),
        const SizedBox(width: 8),
        Expanded(
          child: Text(_rotuloDe(e),
              overflow: TextOverflow.ellipsis,
              style: TextStyle(fontSize: 12.5, color: s ? Cores.acento : (aparece(e) ? Cores.texto : Cores.fraco))),
        ),
        if (e['so_em'] is String)
          Tooltip(
              message: e['so_em'] == 'pc' ? 'Só no PC' : 'Só no celular',
              child: Icon(e['so_em'] == 'pc' ? Icons.desktop_windows_outlined : Icons.phone_android, size: 13, color: Cores.fraco)),
        if (s && ModeloUi.aceitaFilhos(e))
          _botaozinho('ui-filho-${e['id']}', Icons.add, 'Criar filho', Cores.acento, () => _criar(dentro: c)),
        if ((e['filhos'] is List && (e['filhos'] as List).isNotEmpty) || _m.travado(e))
          _botaozinho('ui-cadeado-${e['id']}', _m.travado(e) ? Icons.lock : Icons.lock_open,
              _m.travado(e) ? 'Trancado: só se escolhe por esta lista' : 'Trancar: o clique na tela passa por ele e pelos filhos',
              _m.travado(e) ? Cores.acento : Cores.fraco, () => _cadeado(c)),
        _botaozinho('ui-olho-${e['id'] ?? c.join('-')}', visivel ? Icons.visibility_outlined : Icons.visibility_off_outlined,
            visivel ? 'Esconder no jogo, com o que tem dentro (H)' : 'Escondido no jogo até um script o mostrar', visivel ? Cores.fraco.withValues(alpha: 0.6) : Cores.acento,
            () => _mudar(() => visivel ? e['visivel'] = false : e.remove('visivel'))),
      ]),
    );
    return DragTarget<List<int>>(
      onWillAcceptWithDetails: (d) => ModeloUi.aceitaFilhos(e) && !PintorUi.mesmo(d.data, c),
      onAcceptWithDetails: (d) => _levar(d.data, c),
      builder: (_, cand, __) => Draggable<List<int>>(
        data: c,
        maxSimultaneousDrags: 1,
        feedback: Material(
          color: Colors.transparent,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
            decoration: BoxDecoration(color: Cores.painel, border: Border.all(color: Cores.acento)),
            child: Text(_rotuloDe(e), style: letra(12, Cores.acento)),
          ),
        ),
        child: GestureDetector(
          key: ValueKey('ui-el-${e['id'] ?? c.join('-')}'),
          behavior: HitTestBehavior.opaque,
          onTap: () {
            _juntando ? _alternar(c) : _escolher(c);
            _foco.requestFocus();
          },
          onSecondaryTapDown: (d) {
            if (!s) _escolher(c);
            _menu(d.globalPosition);
          },
          child: Container(
            foregroundDecoration: cand.isEmpty ? null : BoxDecoration(border: Border.all(color: Cores.acento)),
            child: linha,
          ),
        ),
      ),
    );
  }

  /// Uma parte do controle: escolhe-se, mas não se arrasta, não se apaga e não recebe filhos.
  Widget _linhaParte(List<int> c, Json e, String parte, String nome) {
    final s = PintorUi.mesmo(_sel, c) && _parte == parte;
    return GestureDetector(
      key: ValueKey('ui-parte-${e['id'] ?? c.join('-')}-$parte'),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        setState(() {
          _sel = c;
          _multi = null;
          _daParte = (c, parte);
        });
        _foco.requestFocus();
      },
      child: Container(
        height: 25,
        color: s ? Cores.selecao : Colors.transparent,
        padding: EdgeInsets.only(left: 10 + c.length * 14, right: 8),
        child: Row(children: [
          Icon(parte == 'bola' ? Icons.circle : Icons.rectangle_rounded, size: 11, color: s ? Cores.acento : Cores.fraco),
          const SizedBox(width: 9),
          Expanded(child: Text(nome, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: s ? Cores.acento : Cores.fraco))),
          Tooltip(message: 'Faz parte do controle: só a aparência muda', child: Icon(Icons.lock_outline, size: 12, color: Cores.fraco)),
        ]),
      ),
    );
  }

  /// Inspetor de uma parte: só aparência.
  Widget _inspetorDaParte(Json e, String parte) {
    final nome = _nomeDaParte(e, parte);
    final List<Widget> campos;
    if (parte == 'bola') {
      final b = e['bola'] is Json ? e['bola'] as Json : null;
      campos = [
        _figura('Desenho', b?['arquivo'] as String?, (a) {
          if (a == null) {
            // a cor da imagem passa para o círculo
            if (b?['cor'] != null) e['cor_botao'] = b!['cor'];
            e.remove('bola');
          } else {
            e['bola'] = <String, dynamic>{if (e['cor_botao'] != null && imagemPronta(a)) 'cor': e['cor_botao'], ...?b, 'arquivo': a};
          }
        }, nenhuma: 'Círculo', k: 'ui-parte-desenho'),
        if (b != null)
          ..._daImagem(b, 'bola')
        else
          CampoCor(key: _k('bola'), rotulo: 'Cor', valor: _corEm(e, 'cor_botao'), onValor: (c) => _mudar(() => e['cor_botao'] = c), vazio: 'branco'),
        _num(e, 'bola_tamanho', 'Tamanho %', 1, min: 20, max: 300, largura: 88, fator: 100),
      ];
    } else {
      final est = e[parte] is Json ? e[parte] as Json : const <String, dynamic>{};
      final im = est['imagem'] is Json ? est['imagem'] as Json : null;
      // Sem nada escrito o player pinta de verde: o primeiro campo mudado guarda essa cor.
      Json meu() => e[parte] is Json ? e[parte] as Json : e[parte] = <String, dynamic>{'cor': <Object?>[80, 200, 120]};
      campos = [
        _figura('Desenho', im?['arquivo'] as String?, (a) => ModeloUi.porImagem(<String, dynamic>{'estilo': meu()}, a), nenhuma: 'Só cor', k: 'ui-parte-desenho'),
        if (im != null)
          ..._daImagem(im, parte)
        else ...[
          CampoCor(key: _k('$parte-cor'), rotulo: 'Cor', valor: _corEm(e[parte]) ?? (e[parte] == null ? const [80, 200, 120] : null), vazio: 'nenhuma', onValor: (c) => _mudar(() => meu()['cor'] = c)),
          CampoCor(
              key: _k('$parte-cor2'),
              rotulo: '2ª cor',
              valor: _corEm(e[parte], 'cor2'),
              vazio: 'nenhuma',
              onValor: (c) => _mudar(() => meu()['cor2'] = c),
              aoTirar: () => _mudar(() => meu().remove('cor2'))),
          if (parte == 'preenchimento')
            CampoNum(
                key: _k('$parte-raio'),
                rotulo: 'Cantos',
                largura: 88,
                valor: numero(est['raio'], numero(e['estilo'] is Json ? (e['estilo'] as Json)['raio'] : 0)),
                inteiro: true,
                min: 0,
                max: 256,
                onValor: (v) => _mudar(() => meu()['raio'] = redondo(v))),
          CampoNum(
              key: _k('$parte-alfa'),
              rotulo: 'Opaco %',
              largura: 88,
              valor: numero(est['alfa'], 1) * 100,
              inteiro: true,
              min: 0,
              max: 100,
              onValor: (v) => _mudar(() => meu()['alfa'] = redondo(v / 100))),
        ],
      ];
    }
    return Inspetor(
      alvo: '${_m.atual}-${_sel?.join('.')}-$parte',
      rodape: Wrap(spacing: 6, runSpacing: 6, children: [
        Botao('Voltar ao padrão', key: const ValueKey('ui-parte-padrao'), onPressed: () => _mudar(() => parteAoPadrao(e, parte))),
        Botao('Ver o dono', onPressed: () => _escolher(_sel)),
      ]),
      itens: [
        Text(nome, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 4),
        _dica('Parte de "${e['id'] ?? e['tipo']}". Aqui só muda a aparência.'),
        _titulo('Aparência', Icons.palette_outlined),
        ...campos,
      ],
    );
  }

  /// Inspetor de vários: o que vale para todos.
  Widget _inspetorDeVarios() {
    final l = [for (final c in _todos) _m.em(c)!];
    Widget icone(String k, IconData i, String dica, VoidCallback f, {bool on = true}) => BotaoIcone(i, key: ValueKey('ui-$k'), dica: dica, onPressed: on ? f : null);
    Widget linha(String t, List<Widget> b) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [SizedBox(width: 88, child: Text(t, style: TextStyle(fontSize: 11.5, color: Cores.fraco))), ...b]),
        );
    final soltos = _soltos.length;
    final todosVisiveis = l.every(aparece);
    final onde = {for (final e in l) '${e['so_em'] ?? ''}'};
    return Inspetor(
      alvo: 'varios-${_m.atual}-${_todos.map((c) => c.join('.')).join(',')}',
      rodape: Row(children: [
        Botao('Agrupar', key: const ValueKey('ui-agrupar'), dica: 'Ctrl+G', onPressed: _agrupar),
        const SizedBox(width: 6),
        Botao('Apagar', onPressed: _apagar),
      ]),
      itens: [
        Text('${l.length} elementos', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        _titulo('Alinhar', Icons.align_horizontal_left, 'distribuir tamanho'),
        if (soltos < 2)
          _dica('O painel arruma estes elementos sozinho.')
        else ...[
          linha('Na largura', [
            icone('al-esq', Icons.align_horizontal_left, 'Pela esquerda', () => _alinhar('esq')),
            icone('al-meio', Icons.align_horizontal_center, 'Pelo meio', () => _alinhar('meio')),
            icone('al-dir', Icons.align_horizontal_right, 'Pela direita', () => _alinhar('dir')),
          ]),
          linha('Na altura', [
            icone('al-topo', Icons.align_vertical_top, 'Por cima', () => _alinhar('topo')),
            icone('al-centro', Icons.align_vertical_center, 'Pelo centro', () => _alinhar('centro')),
            icone('al-base', Icons.align_vertical_bottom, 'Por baixo', () => _alinhar('base')),
          ]),
          linha('Espaços iguais', [
            icone('dist-lado', Icons.horizontal_distribute, 'De lado (3 ou mais)', () => _distribuir(true), on: soltos > 2),
            icone('dist-altura', Icons.vertical_distribute, 'De cima a baixo (3 ou mais)', () => _distribuir(false), on: soltos > 2),
          ]),
          linha('Mesmo tamanho', [
            icone('ig-w', Icons.swap_horiz, 'A largura do último escolhido', () => _igualar(true)),
            icone('ig-h', Icons.swap_vert, 'A altura do último escolhido', () => _igualar(false)),
          ]),
        ],
        _titulo('Quando aparece', Icons.visibility_outlined, 'visível opacidade'),
        _chave('Visíveis', todosVisiveis, (_) => _esconder()),
        _escolha('Aparece em', onde.length == 1 ? onde.first : '?', [if (onde.length > 1) ('?', 'Misturado'), ('', 'PC e celular'), ('celular', 'Só no celular'), ('pc', 'Só no PC')], (v) {
          if (v != '?') _mudar(() => l.forEach((e) => v.isEmpty ? e.remove('so_em') : e['so_em'] = v));
        }),
        CampoNum(
          key: const ValueKey('ui-varios-opacidade'),
          rotulo: 'Tudo %',
          largura: 88,
          valor: numero(l.last['opacidade'], 1) * 100,
          inteiro: true,
          min: 0,
          max: 100,
          onValor: (v) => _mudar(() => l.forEach((e) => e['opacidade'] = redondo(v / 100))),
        ),
      ],
    );
  }

  Widget _esquerda() {
    final linhas = <Widget>[];
    int quantos(List<dynamic> l) =>
        l.whereType<Json>().fold(0, (n, e) => n + 1 + (e['tipo'] != 'lista' && e['filhos'] is List ? quantos(e['filhos'] as List) : 0));
    void ver(List<Object?> l, List<int> base) {
      // de cima para baixo = da frente para trás, como a pilha que se vê
      for (var i = l.length - 1; i >= 0; i--) {
        final e = l[i];
        if (e is! Json) continue;
        final c = [...base, i];
        linhas.add(_linhaElemento(c, e));
        // Escolher na tela alguém de um grupo fechado abre o grupo.
        final escolhido = _sel != null && (_sel!.length > c.length || _parte != null && PintorUi.mesmo(_sel, c)) && PintorUi.mesmo(_sel!.sublist(0, c.length), c);
        if (_fechados.contains(_chaveDoGrupo(c, e)) && !escolhido) {
          continue;
        }
        for (final p in partesDoControle[e['tipo']] ?? const <(String, String)>[]) {
          linhas.add(_linhaParte([...base, i], e, p.$1, p.$2));
        }
        if (e['tipo'] != 'lista' && e['filhos'] is List) ver(e['filhos'] as List, [...base, i]);
      }
    }

    ver(_m.raiz, const []);
    return Container(
      color: Cores.painel,
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        TituloPainel('Interfaces',
            direita: BotaoIcone(Icons.add, key: const ValueKey('ui-nova'), dica: 'Nova interface (loja, inventário, menu…)', cor: Cores.acento, onPressed: _novaInterface)),
        ConstrainedBox(
          constraints: const BoxConstraints(maxHeight: 200),
          child: ListView(shrinkWrap: true, children: [
            _linhaInterface(null),
            for (final n in _m.interfaces.keys) _linhaInterface(n),
          ]),
        ),
        TituloPainel('Elementos', direita: Text('${quantos(_m.raiz)}', style: letra(11.5, Cores.fraco))),
        if (_m.controlesAntigos) _avisoControles(),
        Expanded(
          child: DragTarget<List<int>>(
            onWillAcceptWithDetails: (d) => d.data.length > 1,
            onAcceptWithDetails: (d) => _levar(d.data, const []),
            builder: (_, cand, __) => Container(
              decoration: BoxDecoration(border: Border.all(color: cand.isEmpty ? Colors.transparent : Cores.acento)),
              child: ListView(children: linhas),
            ),
          ),
        ),
      ]),
    );
  }

  Widget _avisoControles() {
    final auto = _m.joystickAutomatico;
    return Container(
      margin: const EdgeInsets.all(8),
      padding: const EdgeInsets.all(8),
      decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(8), border: Border.all(color: Cores.bordaCampo)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Text(auto ? 'No celular esta cena mostra um joystick automático.' : 'Esta cena tem controles de toque do jeito antigo.',
            style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
        const SizedBox(height: 6),
        Botao(auto ? 'Tirar o automático' : 'Trazer para cá', onPressed: () => _mudar(() => _m.converterControles(widget.tela.width, widget.tela.height))),
      ]),
    );
  }

  // ---------- direita: o que dá para mudar ----------

  TituloSecao _titulo(String t, IconData i, [String palavras = '', bool avancada = false]) =>
      TituloSecao('ui-$t', t, i, palavras: palavras, avancada: avancada);

  Widget _par(Widget a, Widget b) => Row(children: [Expanded(child: a), const SizedBox(width: 6), Expanded(child: b)]);

  /// Chave de campo: muda quando muda o elemento, para o campo não guardar o texto do anterior.
  ValueKey<String> _k(String n) => ValueKey('ui-$n-${_m.atual}-${_sel?.join('.')}');

  Widget _num(Json e, String chave, String rotulo, double padrao, {double? min, double? max, bool inteiro = true, double? largura, double fator = 1}) => CampoNum(
        key: _k('$chave$rotulo'),
        rotulo: rotulo,
        largura: largura,
        valor: numero(e[chave], padrao) * fator,
        inteiro: inteiro,
        min: min,
        max: max,
        onValor: (v) => _mudar(() => e[chave] = redondo(v / fator)),
      );

  Widget _chave(String texto, bool ligado, void Function(bool) f, {String? k}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: GestureDetector(
          key: k == null ? null : ValueKey(k),
          behavior: HitTestBehavior.opaque,
          onTap: () => f(!ligado),
          child: Row(children: [
            Icon(ligado ? Icons.check_box : Icons.check_box_outline_blank, size: 17, color: ligado ? Cores.acento : Cores.fraco),
            const SizedBox(width: 8),
            Expanded(child: Text(texto, style: const TextStyle(fontSize: 12))),
          ]),
        ),
      );

  List<int>? _corEm(Object? mapa, [String chave = 'cor']) {
    final c = mapa is Map ? mapa[chave] : null;
    return c is List && c.length == 3 ? [for (final v in c) (v as num).round()] : null;
  }

  Json _sub(Json e, String chave) => (e[chave] is Json ? e[chave] : e[chave] = <String, dynamic>{}) as Json;

  /// O botão sem `estilo` tem um visual do player que some quando o estilo aparece: escreve esse visual primeiro.
  Json _estilo(Json e) {
    if (e['tipo'] == 'botao' && e['estilo'] is! Json) {
      e['estilo'] = copiar({
        'cor': [150, 150, 160],
        if (e['forma'] != 'circulo') 'raio': 10,
        'borda': {
          'largura': 2,
          'cor': [230, 230, 240]
        },
      });
      e['opacidade'] ??= 0.45;
      e['hover'] ??= <String, dynamic>{'opacidade': 0.65};
      e['pressionado'] ??= <String, dynamic>{'opacidade': 0.85};
    }
    return _sub(e, 'estilo');
  }

  Widget _corDo(String rotulo, Json e, String parte, {String chave = 'cor', bool tirar = false, String vazio = 'padrão'}) => CampoCor(
        key: _k('$parte$chave'),
        rotulo: rotulo,
        valor: _corEm(e[parte], chave),
        vazio: vazio,
        onValor: (c) => _mudar(() => (parte == 'estilo' ? _estilo(e) : _sub(e, parte))[chave] = c),
        aoTirar: tirar ? () => _mudar(() => (e[parte] as Json).remove(chave)) : null,
      );

  Widget _escolha(String rotulo, String valor, List<(String, String)> opcoes, void Function(String) f, {String? k}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 88, child: Text(rotulo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          Expanded(
            child: PopupMenuButton<String>(
              key: k == null ? null : ValueKey(k),
              tooltip: '',
              color: Cores.painel,
              onSelected: f,
              itemBuilder: (_) => [
                for (final o in opcoes)
                  PopupMenuItem(
                    value: o.$1,
                    height: 32,
                    child: Text(o.$2, style: TextStyle(fontSize: 12.5, color: o.$1 == valor ? Cores.acento : Cores.texto)),
                  ),
              ],
              child: Container(
                height: 26,
                padding: const EdgeInsets.only(left: 8, right: 4),
                decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.bordaCampo)),
                child: Row(children: [
                  Expanded(
                    child: Text(opcoes.where((o) => o.$1 == valor).firstOrNull?.$2 ?? valor,
                        overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12)),
                  ),
                  Icon(Icons.expand_more, size: 16, color: Cores.fraco),
                ]),
              ),
            ),
          ),
        ]),
      );

  /// Escolhe uma variável do tipo certo, ou cria uma.
  Widget _variavel(String rotulo, String? atual, Object inicial, void Function(String) f) {
    final serve = [
      for (final v in _m.vars.entries)
        if (inicial is bool ? v.value is bool : v.value is num) (v.key, v.key)
    ];
    return _escolha(rotulo, atual ?? '', [...serve, ('+', '+ Nova variável…')], (v) async {
      var n = v;
      if (v == '+') {
        final r = await _pedirNome('Nova variável', 'vida, moedas…');
        if (r == null || !mounted) return;
        n = arrumarNome(r);
        if (n.isEmpty) return;
        final ja = _m.vars[n];
        if (ja != null && (ja is bool) != (inicial is bool)) {
          widget.avisar('"$n" já existe com outro tipo de valor.', erro: true);
          return;
        }
      }
      _mudar(() {
        _m.garantirVars({n: inicial});
        f(n);
      });
    });
  }

  Widget _imagemDe(String rotulo, String? atual, void Function(String?) f, {bool tirar = true}) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 88, child: Text(rotulo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          Expanded(
            child: Botao(atual == null ? 'Escolher…' : atual.split('/').last, onPressed: widget.raiz == null
                ? null
                : () async {
                    final a = await widget.pedirImagem();
                    if (a != null && mounted) _mudar(() => f(a));
                  }),
          ),
          if (atual != null && tirar) BotaoIcone(Icons.close, dica: 'Tirar', cor: Cores.fraco, onPressed: () => _mudar(() => f(null))),
        ]),
      );

  /// Imagem do motor (branca, pintada com qualquer cor), PNG do projeto ou, se [nenhuma], só cor.
  Widget _figura(String rotulo, String? atual, void Function(String?) f, {String? nenhuma, required String k}) => _escolha(rotulo, atual ?? '', [
        if (nenhuma != null) ('', nenhuma),
        ...imagensProntas,
        if (atual != null && !imagemPronta(atual)) (atual, atual.split('/').last),
        if (widget.raiz != null) ('+', 'PNG do projeto…'),
      ], (v) async {
        var a = v;
        if (v == '+') {
          final r = await widget.pedirImagem();
          if (r == null || !mounted) return;
          a = r;
        }
        if (a != (atual ?? '')) _mudar(() => f(a.isEmpty ? null : a));
      }, k: k);

  /// Cor, cantos e opacidade de uma imagem (`im` é o mapa que tem `arquivo`).
  List<Widget> _daImagem(Json im, String k, {bool alfa = true}) {
    final f = im['fatias'];
    final pronta = imagemPronta(im['arquivo']);
    return [
      CampoCor(
        key: _k('${k}cor'),
        rotulo: 'Cor',
        valor: _corEm(im),
        vazio: pronta ? 'branco' : 'a do desenho',
        onValor: (c) => _mudar(() => im['cor'] = c),
        aoTirar: () => _mudar(() => im.remove('cor')),
      ),
      if (!pronta && f is! List)
        CampoNum(
            key: _k('${k}fatias'),
            rotulo: 'Borda fixa',
            largura: 88,
            valor: numero(f),
            inteiro: true,
            min: 0,
            max: 512,
            onValor: (v) => _mudar(() {
                  if (v < 1) {
                    im
                      ..remove('fatias')
                      ..remove('canto');
                  } else {
                    im['fatias'] = redondo(v);
                  }
                })),
      if (f != null)
        CampoNum(
            key: _k('${k}canto'),
            rotulo: 'Cantos',
            largura: 88,
            valor: numero(im['canto'], f is num ? f.toDouble() : [for (final x in f as List) numero(x)].fold(0, math.max)),
            inteiro: true,
            min: 1,
            max: 256,
            onValor: (v) => _mudar(() => im['canto'] = redondo(v))),
      if (alfa)
        CampoNum(
            key: _k('${k}alfa'),
            rotulo: 'Fundo %',
            largura: 88,
            valor: numero(im['alfa'], 1) * 100,
            inteiro: true,
            min: 0,
            max: 100,
            onValor: (v) => _mudar(() => im['alfa'] = redondo(v / 100))),
    ];
  }

  /// Cor do botão com o mouse em cima ou apertado: da imagem, se ele tem uma, ou do fundo.
  Widget _corDoEstado(String rotulo, Json e, String estado) {
    if (ModeloUi.imagemDe(e) != null) {
      final v = e[estado];
      final im = v is Json ? v['imagem'] : null;
      return CampoCor(
        key: _k('$estado-im'),
        rotulo: rotulo,
        valor: _corEm(im),
        vazio: 'igual',
        onValor: (c) => _mudar(() => _sub(_sub(e, estado), 'imagem')['cor'] = c),
        aoTirar: () => _mudar(() {
          (im as Json).remove('cor');
          if (im.isEmpty) (v as Json).remove('imagem');
          if ((v as Json).isEmpty) e.remove(estado);
        }),
      );
    }
    return _corDo(rotulo, e, estado, tirar: true, vazio: 'igual');
  }

  List<Widget> _blocoTexto(Json e, {String chaveCor = 'cor'}) {
    final fontes = _fontes();
    final f = estiloDaLetra(e['fonte']) == null ? e['fonte'] : fontePadrao;
    final est = estiloDaLetra(e['fonte']);
    return [
      _escolha('Letra', f is String ? f : '', [
        (fontePadrao, 'Padrão (lisa)'),
        ('', 'Pixel (sem acentos)'),
        for (final x in fontes) (x, x.split('/').last),
        if (f is String && f != fontePadrao && !fontes.contains(f)) (f, f),
      ], (v) => _mudar(() => v.isEmpty ? e.remove('fonte') : e['fonte'] = v)),
      if (est != null)
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            SizedBox(width: 88, child: Text('Estilo', style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
            BotaoIcone(Icons.format_bold, key: const ValueKey('ui-negrito'), dica: 'Negrito (Ctrl+B)', ativo: est.$1, onPressed: () => _letra(negrito: true)),
            const SizedBox(width: 6),
            BotaoIcone(Icons.format_italic, key: const ValueKey('ui-italico'), dica: 'Itálico (Ctrl+I)', ativo: est.$2, onPressed: () => _letra(italico: true)),
          ]),
        ),
      if (f is String)
        _num(e, 'tamanho', 'Tamanho', 20, min: 6, max: 200, largura: 88)
      else if (e['tipo'] == 'texto')
        _num(e, 'escala', 'Tamanho', 1, min: 1, max: 8, largura: 88),
      CampoCor(key: _k('cortexto'), rotulo: 'Cor da letra', valor: _corEm(e, chaveCor), onValor: (c) => _mudar(() => e[chaveCor] = c), vazio: 'branco'),
    ];
  }

  Widget _campoTexto(Json e) => CampoTexto(
        key: _k('texto'),
        rotulo: 'Texto',
        largura: 88,
        permiteVazio: e['tipo'] == 'botao',
        valor: '${e['texto'] ?? ''}',
        onValor: (t) => _mudar(() => t.isEmpty ? e.remove('texto') : _m.definirTexto(e, t)),
      );

  static const _entradas = [
    ('acao', 'Ação (pular, atirar)'),
    ('esquerda', 'Esquerda'),
    ('direita', 'Direita'),
    ('cima', 'Cima'),
    ('baixo', 'Baixo'),
  ];

  /// Como o toque é sentido. O que ele faz fica no script.
  List<Widget> _blocoToque(Json e) {
    final a = _m.acaoDe(e);
    void por(AcaoToque n) => _mudar(() {
          if (e['id'] is! String) e['id'] = _m.idLivre('${e['tipo']}');
          _m.definirAcao(e, n);
        });
    final controla = a.tipo == 'entrada';
    return [
      _titulo('Toque', Icons.touch_app_outlined, 'segurar repetir recarga atraso controle'),
      if (e['tipo'] != 'botao')
        _chave('Pode ser tocado', e['clicavel'] == true, (v) => _mudar(() => v ? e['clicavel'] = true : e.remove('clicavel')), k: 'ui-clicavel'),
      if (controla || a.tipo == 'nada' && (e['tipo'] == 'botao' || e['clicavel'] == true))
        _chave('É um controle do jogo (como uma tecla)', controla, (v) => por(v ? const AcaoToque('entrada', 'acao') : const AcaoToque('nada')), k: 'ui-controle'),
      if (controla) ...[
        _escolha('Botão', _entradas.any((x) => x.$1 == a.valor) ? a.valor : '+', [..._entradas, ('+', 'Outro nome…')], (v) async {
          var n = v;
          if (v == '+') {
            final r = await _pedirNome('Nome do botão', 'atirar, correr…');
            if (r == null || !mounted) return;
            n = arrumarNome(r);
            if (n.isEmpty) return;
          }
          por(AcaoToque('entrada', n));
        }),
        if (!_entradas.any((x) => x.$1 == a.valor))
          _dica('No script: e:ler("botao_${a.valor}") é verdadeiro enquanto o dedo está em cima.'),
      ] else
        ..._blocoQuandoVale(e),
    ];
  }

  /// O script do elemento: os que já o usam e os botões para programar.
  List<Widget> _blocoScript(Json e) {
    final id = e['id'], tipo = e['tipo'];
    final toca = const {'botao', 'imagem', 'painel'}.contains(tipo);
    if (id is! String || !toca && tipo != 'texto') return const [];
    final a = _m.acaoDe(e);
    if (a.tipo == 'entrada') return const [];
    final quais = widget.scriptsDe(id);
    void programar(bool blocos, {Bloco? dentro}) {
      if (toca && tipo != 'botao' && e['clicavel'] != true) _mudar(() => e['clicavel'] = true);
      widget.programar(PedidoScript.de(id: id, texto: !toca, segura: numero(e['segurar']) > 0, interface: _m.atual, blocos: blocos, dentro: dentro));
    }

    const nomes = {'abrir_interface': 'Abre', 'fechar_interface': 'Fecha', 'trocar_interface': 'Troca para'};
    return [
      _titulo('Script', Icons.extension_outlined, 'blocos lua código ao tocar'),
      for (final n in quais) ...[
        LinhaScript(nome: n, aoAbrir: () => widget.abrirScript(n)),
        if (widget.elementosDe != null)
          if ((widget.elementosDe!(n)..remove(id)).toList() case final outros when outros.isNotEmpty) _dica('Este script também mexe em: ${outros.join(', ')}'),
        if (widget.tirarDoElemento != null)
          Align(
            alignment: Alignment.centerLeft,
            child: Padding(
              padding: const EdgeInsets.only(bottom: 8),
              child: Botao('Remover deste elemento', key: ValueKey('ui-tirar-$n'), dica: 'Apaga só os blocos deste elemento', onPressed: () => widget.tirarDoElemento!(n, id)),
            ),
          ),
      ],
      if (a.deInterface) ...[
        _dica('${nomes[a.tipo]} a interface "${a.valor}" (feito antes dos blocos).'),
        Align(
          alignment: Alignment.centerLeft,
          child: Padding(
            padding: const EdgeInsets.only(bottom: 8),
            child: Botao('Passar para blocos', key: const ValueKey('ui-passar-blocos'), onPressed: () {
              _mudar(() => _m.definirAcao(e, const AcaoToque('nada')));
              programar(true, dentro: {...novoBloco('interface'), 'f': a.tipo.split('_').first, 'n': a.valor});
            }),
          ),
        ),
      ] else if (a.tipo == 'pausar')
        _dica('Também pausa o jogo.')
      else if (a.tipo == 'propria')
        _dica('Também tem regras suas, em Configurar jogo → regras.'),
      if (quais.isEmpty) _dica(toca ? 'O que acontece quando tocam aqui.' : 'Para mudar este texto durante o jogo.'),
      BotoesProgramar(aoEscolher: programar),
    ];
  }

  /// Quando o toque vale: ao soltar, segurando ou a repetir; e a espera e o atraso.
  List<Widget> _blocoQuandoVale(Json e) {
    final quando = numero(e['segurar']) > 0 ? 'segurar' : (numero(e['repetir']) > 0 ? 'repetir' : 'toque');
    if (e['tipo'] != 'botao' && e['clicavel'] != true) return const [];
    Widget tempo(String chave, String rotulo) => CampoNum(
          key: _k('toque-$chave'),
          rotulo: rotulo,
          largura: 88,
          valor: numero(e[chave]),
          min: 0,
          max: 60,
          onValor: (v) => _mudar(() => v <= 0 ? e.remove(chave) : e[chave] = redondo(v)),
        );
    return [
      Avancado(mudado: quando != 'toque', _escolha('Conta', quando, const [('toque', 'Num toque'), ('segurar', 'Segurando um tempo'), ('repetir', 'Repete enquanto segura')],
          (v) => _mudar(() => _m.definirQuando(e, v)), k: 'ui-toque-quando')),
      if (quando != 'toque')
        CampoNum(
          key: _k('toque-tempo'),
          rotulo: quando == 'segurar' ? 'Segundos' : 'A cada (s)',
          largura: 88,
          valor: numero(e[quando]),
          min: 0.05,
          max: 60,
          onValor: (v) => _mudar(() => e[quando] = redondo(v)),
        ),
      Avancado(mudado: numero(e['espera']) > 0, Tooltip(message: 'Depois de valer, fica este tempo sem responder', child: tempo('espera', 'Recarga (s)'))),
      Avancado(mudado: numero(e['atraso']) > 0, Tooltip(message: 'Faz a ação este tempo depois do toque', child: tempo('atraso', 'Atraso (s)'))),
      if (quando == 'segurar' || numero(e['espera']) > 0) ...[
        _variavel('Progresso', e['progresso'] as String?, 0, (v) => e['progresso'] = v),
        if (e['progresso'] == null) _dica('Opcional: uma variável que vai de 0 a 1. Ponha-a numa barra para mostrar quanto falta.'),
      ],
    ];
  }

  Widget _dica(String t) => Padding(
        padding: const EdgeInsets.only(bottom: 6, top: 2),
        child: SelectableText(t, style: TextStyle(fontSize: 11, color: Cores.fraco, height: 1.35)),
      );

  void _modoDoTexto(Json e, String modo) {
    final w = _disposto(_sel)?.caixa.w ?? 160;
    _mudar(() {
      e.remove('h');
      if (modo == 'auto') {
        e
          ..remove('modo')
          ..remove('w');
      } else {
        e['modo'] = modo;
        e['w'] ??= redondo(math.max(60, w.ceilToDouble()));
      }
    });
  }

  List<Widget> _blocoTipo(Json e) => switch (e['tipo']) {
        'botao' => [
            _titulo('Botão', Icons.smart_button_outlined),
            if (ModeloUi.textoDe(e) case final t?) _campoTexto(t),
            _escolha('Forma', e['forma'] == 'circulo' ? 'circulo' : 'retangulo', const [('retangulo', 'Retângulo'), ('circulo', 'Círculo')], (v) {
              _mudar(() {
                if (v == 'circulo') {
                  e['forma'] = v;
                  if (e['estilo'] is Json) (e['estilo'] as Json).remove('raio');
                  if (const ['motor/arredondado.png', 'motor/quadrado.png'].contains(ModeloUi.imagemDe(e))) ModeloUi.porImagem(e, 'motor/circulo.png');
                  final l = math.min(numero(e['w'], 60), numero(e['h'], 60));
                  e['w'] = e['h'] = redondo(math.max(l, 60));
                } else {
                  e.remove('forma');
                  if (ModeloUi.imagemDe(e) == 'motor/circulo.png') ModeloUi.porImagem(e, 'motor/arredondado.png');
                }
              });
            }),
            _imagemDe('Ícone', e['icone'] as String?, (a) => a == null ? e.remove('icone') : e['icone'] = a),
            if (e['texto'] is String) ...[
              ..._blocoTexto(e, chaveCor: 'cor_texto'),
              Align(
                alignment: Alignment.centerLeft,
                child: Botao('Separar o texto num filho', key: const ValueKey('ui-separar'), onPressed: () => _mudar(() => _m.separarTexto(e))),
              ),
            ] else if (ModeloUi.textoDe(e) case final t?)
              ..._blocoTexto(t),
          ],
        'texto' => [
            _titulo('Texto', Icons.title),
            _campoTexto(e),
            _dica('Use {nome} para mostrar uma variável. Ex.: Pontos: {pontos}'),
            ..._blocoTexto(e),
            _escolha('Caixa', '${e['modo'] ?? 'auto'}',
                const [('auto', 'Linha livre (sem limite)'), ('uma', 'Uma linha (corta com …)'), ('quebrar', 'Quebra de linha')], (v) => _modoDoTexto(e, v), k: 'ui-modo-texto'),
            _escolha('Alinhar', '${e['alinhar'] ?? 'esq'}', const [('esq', 'Esquerda'), ('centro', 'Centro'), ('dir', 'Direita')],
                (v) => _mudar(() => e['alinhar'] = v)),
            if (e['modo'] == null) Avancado(_dica('Na linha livre, o texto cresce para o lado oposto à âncora.')),
            Avancado(mudado: e['abreviar'] == true, _chave('Números curtos (1000 vira 1K)', e['abreviar'] == true, (v) => _mudar(() => v ? e['abreviar'] = true : e.remove('abreviar')), k: 'ui-abreviar')),
          ],
        'imagem' => [
            _titulo('Imagem', Icons.image_outlined),
            _figura('Desenho', e['arquivo'] as String?, (a) {
              e
                ..['arquivo'] = a
                ..remove('fatias')
                ..remove('canto');
              if (a == 'motor/arredondado.png') {
                e
                  ..['fatias'] = 24
                  ..['canto'] = 12;
              }
            }, k: 'ui-figura'),
            ..._daImagem(e, 'img', alfa: false),
          ],
        'joystick' => [
            _titulo(_tipoDe(e) == 'joystick' ? 'Joystick' : 'Analógico', Icons.gamepad_outlined),
            _chave('Move o jogador', _tipoDe(e) == 'joystick', (v) => _mudar(() => e['mover'] = v)),
            Avancado(mudado: e['zona_morta'] != null && e['zona_morta'] != 0.2, _num(e, 'zona_morta', 'Folga %', 0.2, min: 0, max: 99, largura: 88, fator: 100)),
            if (e['vars'] is Json) ...[
              const SizedBox(height: 4),
              Text('Variáveis para o script', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
              const SizedBox(height: 4),
              for (final v in (e['vars'] as Json).entries)
                Row(children: [
                  SizedBox(width: 88, child: Text(_nomesJoy[v.key] ?? v.key, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
                  Expanded(child: SelectableText('${v.value}', style: mono(11.5))),
                ]),
              const SizedBox(height: 4),
              _dica('No script: e:ler("${(e['vars'] as Json).values.first}")'),
            ],
          ],
        'alternar' => [
            _titulo('Interruptor', Icons.toggle_on_outlined),
            _variavel('Variável', e['variavel'] as String?, false, (v) {
              final velha = e['variavel'];
              e['variavel'] = v;
              for (final r in _m.regras) {
                if (r case {'quando': {'nome': final String n}, 'fazer': [{'alternar': final Map<String, dynamic> al}]} when n == e['id'] && al['variavel'] == velha) {
                  al['variavel'] = v;
                }
              }
            }),
            _chave('Começa ligado', _m.vars[e['variavel']] == true, (v) => _mudar(() => _m.vars['${e['variavel']}'] = v)),
            Avancado(mudado: numero(e['duracao']) > 0, _num(e, 'duracao', 'Desliza (s)', 0, min: 0, max: 5, inteiro: false, largura: 88)),
          ],
        'slider' => [
            _titulo('Deslizante', Icons.linear_scale),
            _variavel('Variável', e['variavel'] as String?, 0, (v) => e['variavel'] = v),
            _valorInicial(e['variavel']),
            _par(_num(e, 'min', 'De', 0, largura: 26, inteiro: false), _num(e, 'max', 'até', 1, largura: 26, inteiro: false)),
            Avancado(mudado: numero(e['passo']) > 0, _num(e, 'passo', 'Passo', 0, min: 0, inteiro: false, largura: 88)),
          ],
        'barra' => [
            _titulo('Barra', Icons.battery_5_bar),
            _variavel('Mostra', e['valor'] is String ? e['valor'] as String : null, 0, (v) => e['valor'] = v),
            _valorInicial(e['valor']),
            if (e['max'] is String)
              _variavel('Cheia em', e['max'] as String, 100, (v) => e['max'] = v)
            else
              _num(e, 'max', 'Cheia em', 100, min: 0.01, inteiro: false, largura: 88),
            _escolha('Enche para', '${e['direcao'] ?? 'direita'}',
                const [('direita', 'Direita'), ('esquerda', 'Esquerda'), ('cima', 'Cima'), ('baixo', 'Baixo')], (v) => _mudar(() => e['direcao'] = v)),
          ],
        'painel' => [
            _titulo('Painel', Icons.crop_din),
            _escolha('Filhos', '${e['layout'] ?? ''}', const [('', 'Livres'), ('coluna', 'Em coluna'), ('linha', 'Em linha')], (v) {
              _mudar(() {
                if (v.isEmpty) {
                  e
                    ..remove('layout')
                    ..remove('margem')
                    ..remove('espaco');
                } else {
                  e['layout'] = v;
                }
              });
            }),
            if (e['layout'] is String)
              _par(_num(e, 'margem', 'Borda', 0, min: 0, max: 1000, largura: 42), _num(e, 'espaco', 'Espaço', 8, min: 0, max: 1000, largura: 46)),
            Avancado(mudado: e['recorta'] == true, _chave('Cortar o que passa da caixa', e['recorta'] == true, (v) => _mudar(() => v ? e['recorta'] = true : e.remove('recorta')))),
          ],
        _ => [_dica('Este tipo ("${e['tipo']}") se edita em Ver código.')],
      };

  static const _nomesJoy = {'x': 'Lado (x)', 'y': 'Altura (y)', 'angulo': 'Ângulo', 'forca': 'Força', 'ativo': 'Tocado'};

  Widget _valorInicial(Object? v) => v is! String || !_m.vars.containsKey(v)
      ? const SizedBox()
      : CampoNum(
          key: _k('inicial$v'),
          rotulo: 'Começa em',
          largura: 88,
          valor: numero(_m.vars[v]),
          onValor: (n) => _mudar(() => _m.vars[v] = redondo(n)));

  Widget _blocoAncora(Disposto d) => Column(mainAxisSize: MainAxisSize.min, children: [
        for (var l = 0; l < 3; l++)
          Row(mainAxisSize: MainAxisSize.min, children: [
            for (var c = 0; c < 3; c++)
              Builder(builder: (_) {
                final a = ancoras.keys.elementAt(l * 3 + c);
                final ativa = (d.el['ancora'] ?? 'topo_esq') == a;
                return GestureDetector(
                  key: ValueKey('ui-ancora-$a'),
                  onTap: () => _mudar(() => posicionar(d.el, d.caixa, d.pai, ancora: a)),
                  child: Container(
                    width: 20,
                    height: 20,
                    margin: const EdgeInsets.all(1.5),
                    alignment: Alignment((c - 1) * 0.7, (l - 1) * 0.7),
                    decoration: BoxDecoration(
                      color: ativa ? Cores.selecao : Cores.campo,
                      borderRadius: BorderRadius.circular(4),
                      border: Border.all(color: ativa ? Cores.acento : Cores.linha),
                    ),
                    child: Container(width: 6, height: 6, color: ativa ? Cores.acento : Cores.fraco),
                  ),
                );
              }),
          ]),
      ]);

  List<Widget> _blocoPosicao(Json e, Disposto d) => [
        _titulo('Posição e tamanho', Icons.control_camera, 'x y largura altura âncora canto'),
        DuplaCampos('Posição', _num(e, 'x', 'x', 0, largura: 14), _num(e, 'y', 'y', 0, largura: 14)),
        DuplaCampos(
          'Tamanho',
          CampoNum(key: _k('w'), rotulo: 'L', largura: 14, valor: d.caixa.w, inteiro: true, min: 1, max: 10000, onValor: (v) => _mudar(() => e['w'] = redondo(v))),
          CampoNum(key: _k('h'), rotulo: 'A', largura: 14, valor: d.caixa.h, inteiro: true, min: 1, max: 10000, onValor: (v) => _mudar(() => e['h'] = redondo(v))),
        ),
        const SizedBox(height: 4),
        Row(children: [
          SizedBox(width: 88, child: Text('Preso em', style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          Tooltip(message: 'O canto da tela (ou do painel) de onde a posição conta', child: _blocoAncora(d)),
        ]),
        if (e['tipo'] == 'texto' && (e['w'] != null || e['h'] != null))
          Align(
            alignment: Alignment.centerLeft,
            child: Botao('Do tamanho do texto', onPressed: () => _modoDoTexto(e, 'auto')),
          ),
        if (d.fila != null) _dica('O painel arruma os filhos em ${d.fila}: nesse sentido a posição é automática.'),
      ];

  List<Widget> _blocoAparencia(Json e) {
    final est = e['estilo'] is Json ? e['estilo'] as Json : const <String, dynamic>{};
    final borda = est['borda'];
    final circulo = e['forma'] == 'circulo';
    final im = est['imagem'] is Json ? est['imagem'] as Json : null;
    return [
      _titulo('Aparência', Icons.palette_outlined, 'contorno grossura neon brilho'),
      if (e['tipo'] != 'imagem')
        _figura('Desenho', im?['arquivo'] as String?, (a) {
          _estilo(e);
          ModeloUi.porImagem(e, a);
        }, nenhuma: 'Só cor', k: 'ui-desenho'),
      if (im != null) ..._daImagem(im, 'est'),
      if (e['tipo'] != 'imagem' && im == null) ...[
        _corDo('Cor', e, 'estilo', tirar: e['tipo'] != 'botao' && est['cor2'] == null, vazio: e['tipo'] == 'botao' ? 'padrão' : 'nenhuma'),
        if (est['cor'] != null) Avancado(mudado: est['cor2'] != null, _corDo('2ª cor', e, 'estilo', chave: 'cor2', tirar: true, vazio: 'nenhuma')),
        if (est['cor2'] != null)
          _escolha('Degradê', '${est['gradiente'] ?? 'vertical'}', const [('vertical', 'De cima para baixo'), ('horizontal', 'De lado')],
              (v) => _mudar(() => _estilo(e)['gradiente'] = v)),
        if (!circulo)
          CampoNum(
              key: _k('raio'),
              rotulo: 'Cantos',
              largura: 88,
              valor: numero(est['raio'], e['tipo'] == 'botao' && e['estilo'] == null ? 10 : 0),
              inteiro: true,
              min: 0,
              max: 256,
              onValor: (v) => _mudar(() => _estilo(e)['raio'] = redondo(v))),
        CampoNum(
            key: _k('fundo'),
            rotulo: 'Fundo %',
            largura: 88,
            valor: numero(est['alfa'], 1) * 100,
            inteiro: true,
            min: 0,
            max: 100,
            onValor: (v) => _mudar(() => _estilo(e)['alfa'] = redondo(v / 100))),
        // Num texto, a borda da caixa não segue as letras: só aparece se a cena já a tem, para dar para a tirar.
        if (e['tipo'] != 'texto' || borda is Json)
          CampoNum(
            key: _k('borda'),
            rotulo: 'Borda',
            largura: 88,
            valor: borda is Json ? numero(borda['largura'], 1) : 0,
            inteiro: true,
            min: 0,
            max: 32,
            onValor: (v) => _mudar(() {
                  final s = _estilo(e);
                  if (v < 1) {
                    s.remove('borda');
                  } else {
                    _sub(s, 'borda')['largura'] = redondo(v);
                  }
                })),
        if (borda is Json)
          CampoCor(key: _k('corborda'), rotulo: 'Cor da borda', valor: _corEm(borda), onValor: (c) => _mudar(() => _sub(_estilo(e), 'borda')['cor'] = c), vazio: 'branco'),
      ],
      if (e['tipo'] != 'imagem')
        // Desmarcar desliga e guarda os valores; marcar traz tudo de volta.
        _chave('Sombra', ligada(est['sombra']), (v) => _mudar(() {
              final s = _estilo(e);
              if (s['sombra'] is Json) {
                v ? (s['sombra'] as Json).remove('ligado') : (s['sombra'] as Json)['ligado'] = false;
              } else if (v) {
                s['sombra'] = <String, dynamic>{'x': 0, 'y': 4, 'cor': <Object?>[0, 0, 0], 'alfa': 0.4, 'suave': 10};
              }
            }), k: 'ui-sombra'),
      if (est['sombra'] case final Map<String, dynamic> sb when e['tipo'] != 'imagem' && ligada(sb)) ...[
        _num(sb, 'suave', 'Suave', 0, min: 0, max: 64, largura: 88),
        _num(sb, 'alfa', 'Força %', 0.5, min: 0, max: 100, largura: 88, fator: 100),
        _par(_num(sb, 'x', 'Lado', 0, min: -200, max: 200, largura: 40), _num(sb, 'y', 'Baixo', 4, min: -200, max: 200, largura: 40)),
        CampoCor(key: _k('corsombra'), rotulo: 'Cor', valor: _corEm(sb), onValor: (c) => _mudar(() => sb['cor'] = c), vazio: 'preto'),
      ],
      FormContorno(
        key: _k('contorno'),
        valor: est['contorno'] is Json ? est['contorno'] as Json : null,
        chave: 'ui',
        onMudar: (c) => _mudar(() => (e['tipo'] == 'botao' ? _estilo(e) : _sub(e, 'estilo'))['contorno'] = c),
      ),
      FormNeon(
        key: _k('neon'),
        valor: est['brilho'] is Json ? est['brilho'] as Json : null,
        chave: 'ui',
        onMudar: (b) => _mudar(() => (e['tipo'] == 'botao' ? _estilo(e) : _sub(e, 'estilo'))['brilho'] = b),
      ),
      _num(e, 'opacidade', 'Tudo %', e['tipo'] == 'botao' && e['estilo'] == null ? 0.45 : 1, min: 0, max: 100, largura: 88, fator: 100),
      if (e['tipo'] == 'botao') ...[
        Avancado(mudado: e['hover'] != null, _corDoEstado('Mouse em cima', e, 'hover')),
        Avancado(mudado: e['pressionado'] != null, _corDoEstado('Apertado', e, 'pressionado')),
      ],
    ];
  }

  List<Widget> _blocoQuando(Json e) {
    final se = e['se'];
    final c = se is List && se.length == 1 && se.first is Json ? se.first as Json : null;
    final complexo = se is List && se.isNotEmpty && (c == null || c['variavel'] is! String);
    final v = c == null ? null : _m.vars[c['variavel']];
    return [
      _titulo('Quando aparece', Icons.visibility_outlined, 'visível mostrar', aparece(e) && e['so_em'] == null && e['se'] == null),
      _chave('Visível', aparece(e), (x) => _mudar(() => x ? e.remove('visivel') : e['visivel'] = false)),
      _escolha('Aparece em', '${e['so_em'] ?? ''}', const [('', 'PC e celular'), ('celular', 'Só no celular'), ('pc', 'Só no PC')],
          (v) => _mudar(() => v.isEmpty ? e.remove('so_em') : e['so_em'] = v), k: 'ui-so-em'),
      if (e['so_em'] == 'celular') _dica('Para o ver a jogar no PC, use o botão do celular ao lado de Jogar.'),
      if (complexo)
        _dica('Tem várias condições: edite em Ver código.')
      else ...[
        _escolha('Só quando', c == null ? '' : '${c['variavel']}', [('', 'Sempre'), for (final n in _m.vars.keys) (n, n)], (n) {
          _mudar(() {
            if (n.isEmpty) {
              e.remove('se');
            } else {
              final x = _m.vars[n];
              e['se'] = <Object?>[
                <String, dynamic>{'variavel': n, 'op': x is num ? '>' : '==', 'valor': x is bool ? true : (x is num ? 0 : x)}
              ];
            }
          });
        }, k: 'ui-quando'),
        if (c != null && v is bool)
          _escolha('estiver', c['valor'] == true ? 'sim' : 'nao', const [('sim', 'Ligada'), ('nao', 'Desligada')],
              (x) => _mudar(() => c['valor'] = x == 'sim')),
        if (c != null && v is num) ...[
          _escolha('for', '${c['op']}', const [('>', 'maior que'), ('>=', 'maior ou igual a'), ('<', 'menor que'), ('<=', 'menor ou igual a'), ('==', 'igual a'), ('!=', 'diferente de')],
              (x) => _mudar(() => c['op'] = x)),
          CampoNum(key: _k('sevalor'), rotulo: 'número', largura: 88, valor: numero(c['valor']), onValor: (x) => _mudar(() => c['valor'] = redondo(x))),
        ],
      ],
    ];
  }

  List<Widget> _blocoEfeito(String titulo, IconData icone, Json c, String chave) {
    final e = c[chave] is Json ? c[chave] as Json : const <String, dynamic>{};
    final nome = '${e['efeito'] ?? 'fade'}';
    return [
      _titulo(titulo, icone),
      _escolha('Efeito', nome, efeitos, (v) => _mudar(() => _sub(c, chave)['efeito'] = v), k: 'ui-efeito-$chave'),
      if (nome != 'seco')
        CampoNum(
            key: _k('dur$chave'),
            rotulo: 'Segundos',
            largura: 88,
            valor: numero(e['duracao'], 0.25),
            min: 0,
            max: 5,
            onValor: (v) => _mudar(() => _sub(c, chave)['duracao'] = redondo(v))),
    ];
  }

  void _verEfeito(Json c) {
    final e = c['entrada'] is Json ? c['entrada'] as Json : const <String, dynamic>{};
    final s = numero(e['duracao'], 0.25);
    _anima.duration = Duration(milliseconds: math.max(1, (s * 1000).round()));
    setState(() => _efeito = '${e['efeito'] ?? 'fade'}');
    _anima.forward(from: 0);
  }

  Widget _interface() {
    final c = _m.config;
    final nome = _m.atual;
    if (c == null || nome == null) {
      return ListView(padding: const EdgeInsets.all(10), children: [
        Text('Sempre na tela', style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
        const SizedBox(height: 6),
        _dica('O que você põe aqui aparece o jogo todo: joystick, vida, pontos.'),
        _dica('Para uma loja, um inventário ou um menu, crie outra interface em Interfaces, à esquerda. Um botão pode abri-la: no script dele, use o bloco "abrir a interface".'),
        _dica('Clique num elemento para mudá-lo. Clique duplo entra no painel.'),
      ]);
    }
    return Inspetor(alvo: nome, itens: [
      _titulo('Interface', Icons.web_asset, 'nome'),
      CampoTexto(
        key: ValueKey('ui-nome-$nome'),
        rotulo: 'Nome',
        largura: 88,
        valor: nome,
        onValor: (t) {
          final n = arrumarNome(t);
          _mudar(() {
            if (!_m.renomearInterface(nome, n)) widget.avisar('Já existe ou não vale: "$n".', erro: true);
          });
        },
      ),
      _chave('Já começa aberta', c['aberta'] == true, (v) => _mudar(() => v ? c['aberta'] = true : c.remove('aberta')), k: 'ui-aberta'),
      _chave('O jogo para enquanto está aberta', c['congela'] == true, (v) => _mudar(() => v ? c['congela'] = true : c.remove('congela'))),
      if (c['congela'] == true) _dica('Os scripts também param. Ponha aqui um botão que feche a interface.'),
      ..._blocoEfeito('Ao abrir', Icons.login, c, 'entrada'),
      Align(alignment: Alignment.centerLeft, child: Botao('Ver o efeito', key: const ValueKey('ui-ver-efeito'), onPressed: () => _verEfeito(c))),
      ..._blocoEfeito('Ao fechar', Icons.logout, c, 'saida'),
      _titulo('No script', Icons.code),
      _dica('e:abrir_interface("$nome")\ne:fechar_interface("$nome")'),
      const SizedBox(height: 8),
      Align(
        alignment: Alignment.centerLeft,
        child: Botao('Apagar esta interface', onPressed: () => _mudar(() {
          _m.excluirInterface(nome);
          _sel = null;
          widget.avisar('Interface "$nome" apagada. Ctrl+Z traz de volta.');
        })),
      ),
    ]);
  }

  Widget _direita() {
    final e = _el, d = _disposto(_sel);
    Widget corpo;
    final parte = _parte;
    if (e != null && _varios) {
      corpo = _inspetorDeVarios();
    } else if (e != null && parte != null) {
      corpo = _inspetorDaParte(e, parte);
    } else if (e == null || d == null) {
      corpo = _interface();
    } else {
      final toca = const {'botao', 'imagem', 'painel'}.contains(e['tipo']);
      corpo = Inspetor(
        alvo: '${_m.atual}-${_sel?.join('.')}',
        rodape: Row(children: [
          if (modoCompleto.value) ...[Botao('Ver código', onPressed: _verCodigo), const SizedBox(width: 6)],
          Botao('Apagar', onPressed: _apagar),
        ]),
        itens: [
          CampoTexto(
            key: _k('id'),
            rotulo: 'Nome',
            largura: 88,
            valor: '${e['id'] ?? ''}',
            onValor: (t) => _mudar(() {
              if (!_m.renomear(e, t)) widget.avisar('Já existe um elemento "${t.trim()}".', erro: true);
            }),
          ),
          if (ModeloUi.aceitaFilhos(e))
            Align(
              alignment: Alignment.centerLeft,
              child: Botao('+ Criar filho', key: const ValueKey('ui-criar-filho'), onPressed: () => _criar(dentro: _sel)),
            ),
          // A mesma ordem do inspetor do mapa: lugar, o que é, aparência, script e o resto.
          ..._blocoPosicao(e, d),
          ..._blocoTipo(e),
          if (partesDoControle[e['tipo']] case final partes?)
            Padding(
              padding: const EdgeInsets.only(top: 4),
              child: Wrap(spacing: 4, runSpacing: 4, children: [
                for (final p in partes)
                  Botao(p.$2, key: ValueKey('ui-ir-parte-${p.$1}'), dica: 'Mudar a aparência desta parte', onPressed: () => setState(() => _daParte = ([..._sel!], p.$1))),
              ]),
            ),
          ..._blocoAparencia(e),
          ..._blocoScript(e),
          if (toca) ..._blocoToque(e),
          ..._blocoQuando(e),
        ],
      );
    }
    return Container(
      color: Cores.painel,
      child: Column(children: [TituloPainel(e == null ? 'Interface' : (_varios ? 'Seleção' : (parte == null ? 'Elemento' : 'Parte')), direita: const BotaoNivel()), Expanded(child: corpo)]),
    );
  }

  @override
  Widget build(BuildContext context) {
    _carregarUsados(_m.elementosDe(null));
    if (_m.atual != null) _carregarUsados(_m.raiz);
    final atalhos = <ShortcutActivator, VoidCallback>{
      const SingleActivator(LogicalKeyboardKey.delete): _apagar,
      const SingleActivator(LogicalKeyboardKey.keyD, control: true): _duplicar,
      const SingleActivator(LogicalKeyboardKey.keyC, control: true): _copiar,
      const SingleActivator(LogicalKeyboardKey.keyV, control: true): _colar,
      const SingleActivator(LogicalKeyboardKey.keyZ, control: true): () => widget.desfazer?.call(),
      const SingleActivator(LogicalKeyboardKey.keyY, control: true): () => widget.refazer?.call(),
      const SingleActivator(LogicalKeyboardKey.home): _enquadrar,
      const SingleActivator(LogicalKeyboardKey.escape): () =>
          _escolher(_varios || _sel == null || _sel!.length == 1 ? null : _sel!.sublist(0, _sel!.length - 1)),
      const SingleActivator(LogicalKeyboardKey.keyX, control: true): _recortar,
      const SingleActivator(LogicalKeyboardKey.keyG, control: true): _agrupar,
      const SingleActivator(LogicalKeyboardKey.keyA, control: true): _tudo,
      const SingleActivator(LogicalKeyboardKey.keyB, control: true): () => _letra(negrito: true),
      const SingleActivator(LogicalKeyboardKey.keyI, control: true): () => _letra(italico: true),
      const SingleActivator(LogicalKeyboardKey.tab): () => _vizinho(1),
      const SingleActivator(LogicalKeyboardKey.tab, shift: true): () => _vizinho(-1),
      const SingleActivator(LogicalKeyboardKey.enter): _entrar,
      const SingleActivator(LogicalKeyboardKey.f2): _renomearSel,
      const SingleActivator(LogicalKeyboardKey.keyH): _esconder,
      const SingleActivator(LogicalKeyboardKey.keyL): () {
        if (_sel != null) _cadeado(_sel!);
      },
      // Pelo caractere: em cada teclado o [ e o ] ficam numa tecla diferente.
      const CharacterActivator(']'): () {
        if (_sel != null) _mudar(() => _sel = _m.reordenar(_sel!, 1));
      },
      const CharacterActivator('['): () {
        if (_sel != null) _mudar(() => _sel = _m.reordenar(_sel!, -1));
      },
      for (final (t, dx, dy) in [
        (LogicalKeyboardKey.arrowLeft, -1.0, 0.0),
        (LogicalKeyboardKey.arrowRight, 1.0, 0.0),
        (LogicalKeyboardKey.arrowUp, 0.0, -1.0),
        (LogicalKeyboardKey.arrowDown, 0.0, 1.0),
      ]) ...{
        SingleActivator(t): () => _empurrar(dx, dy),
        SingleActivator(t, shift: true): () => _empurrar(dx * 10, dy * 10),
      },
    };
    // o quadro vem primeiro: ele calcula as posições que o painel da direita mostra
    _itens = _dispor(_m.raiz, ocultos: true);
    return Row(children: [
      Expanded(
        child: CallbackShortcuts(
          // com um script aberto, as teclas são dele
          bindings: widget.centro != null
              ? const {}
              : _parte == null
                  ? atalhos
                  : {
                      // Numa parte, o que mexeria no controle inteiro só avisa.
                      for (final a in atalhos.entries)
                        a.key: _livreNaParte(a.key) ? a.value : _avisarParte,
                      const SingleActivator(LogicalKeyboardKey.escape): () => _escolher(_sel),
                    },
          child: Focus(
            focusNode: _foco,
            autofocus: true,
            child: Row(children: [
              SizedBox(
                width: widget.larguraEsquerda,
                child: Column(children: [if (widget.abas != null) widget.abas!, Expanded(child: widget.arquivos ?? _esquerda())]),
              ),
              Container(width: 1, color: Cores.linha),
              Expanded(
                child: Column(children: [
                  FaixaAbas([
                    for (final n in [null, ..._m.interfaces.keys])
                      Aba('ui-aba-${n ?? '@base'}', n == null ? Icons.push_pin_outlined : Icons.web_asset, n ?? 'Sempre na tela',
                          ativa: widget.centro == null && _m.atual == n, aoTocar: () => _abrirInterface(n)),
                    ...widget.abasDosScripts,
                  ]),
                  if (widget.centro != null) Expanded(child: widget.centro!) else ...[_barraDoModo(), Expanded(child: _quadro())],
                ]),
              ),
            ]),
          ),
        ),
      ),
      Container(width: 1, color: Cores.linha),
      SizedBox(width: widget.larguraDireita, child: _direita()),
    ]);
  }
}

class _DialogoNome extends StatefulWidget {
  const _DialogoNome({required this.titulo, required this.dica, this.inicial = ''});
  final String titulo, dica, inicial;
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

  void _ok() {
    if (_c.text.trim().isNotEmpty) Navigator.of(context).pop(_c.text.trim());
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 320,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.titulo, style: const TextStyle(fontSize: 14, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('ui-campo-nome'),
              controller: _c,
              autofocus: true,
              style: const TextStyle(fontSize: 13),
              decoration: decoracaoCampo().copyWith(hintText: widget.dica),
              onSubmitted: (_) => _ok(),
            ),
            const SizedBox(height: 12),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 6),
              Botao('Criar', destaque: true, onPressed: _ok),
            ]),
          ]),
        ),
      );
}
