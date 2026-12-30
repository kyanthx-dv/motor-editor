// Editor de programação visual: paleta à esquerda, scripts à direita. O que cada bloco é e o Lua que ele vira estão em
// `blocos.dart`; aqui só se desenha, arrasta e edita.
import 'dart:async';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'blocos.dart';
import 'codigo.dart';
import 'cor.dart';
import 'interface.dart';
import 'nivel.dart';
import 'tema.dart';
import 'tema_blocos.dart';

final _teclas = [
  'espaco', 'enter', 'esquerda', 'direita', 'cima', 'baixo', 'W', 'A', 'S', 'D', //
  for (final l in 'BCEFGHIJKLMNOPQRTUVXYZ'.split('')) l,
  for (var n = 0; n <= 9; n++) '$n',
  'shift', 'ctrl', 'tab',
];

String numeroCurto(num n) => numeroLua(n).replaceFirst('.', ',');

/// Número (aceita vírgula) ou o próprio texto.
Object lerDigitado(String t) => num.tryParse(t.trim().replaceFirst(',', '.')) ?? t;

/// Símbolo de cada bloco; os outros usam o da categoria.
const _simboloBloco = <String, IconData>{
  'comecar': Icons.flag, 'botao': Icons.smart_button, 'clicado': Icons.ads_click, 'criado': Icons.auto_awesome, 'sumiu': Icons.blur_off,
  'tocar': Icons.compress, 'cada': Icons.timer_outlined, 'tecla': Icons.keyboard_outlined, 'tela': Icons.touch_app, 'aviso': Icons.campaign_outlined,
  'quadro': Icons.all_inclusive, 'mudar': Icons.tune, 'somar': Icons.exposure, 'aos_poucos': Icons.trending_up, 'cor': Icons.palette_outlined,
  'copia': Icons.copy, 'copia_de': Icons.copy, 'criar': Icons.add_box_outlined, 'escrever': Icons.title, 'camada': Icons.layers_outlined, 'destruir': Icons.delete_outline,
  'piscar': Icons.flare, 'guardar': Icons.bookmark_border, 'para_objeto': Icons.loop, 'ligar': Icons.power_settings_new, 'animar': Icons.movie_outlined, 'ritmo': Icons.slow_motion_video,
  'luz': Icons.lightbulb_outline, 'virar': Icons.rotate_right, 'virar_para': Icons.rotate_right, 'atirar': Icons.north_east, 'neon': Icons.blur_on, 'escurecer': Icons.dark_mode_outlined,
  'ir': Icons.moving, 'seguir': Icons.near_me_outlined, 'angulo': Icons.explore_outlined, 'controle': Icons.gamepad_outlined, 'parado': Icons.pan_tool_outlined,
  'se': Icons.call_split, 'chance': Icons.casino_outlined, 'repetir': Icons.repeat, 'repetir_ate': Icons.repeat, 'sempre': Icons.all_inclusive,
  'sair': Icons.logout, 'parar': Icons.stop_circle_outlined, 'esperar': Icons.hourglass_empty, 'esperar_ate': Icons.hourglass_empty,
  'lenta': Icons.slow_motion_video, 'var_mudar': Icons.edit_outlined, 'var_somar': Icons.exposure, 'para_cada': Icons.loop, 'para_tile': Icons.loop,
  'ranking_enviar': Icons.emoji_events_outlined, 'ranking_mostrar': Icons.leaderboard_outlined, 'nuvem_guardar': Icons.cloud_upload_outlined, 'nuvem_ler': Icons.cloud_download_outlined,
  'cena': Icons.movie_filter_outlined, 'recomecar': Icons.replay, 'pausar': Icons.pause, 'jogo_salvar': Icons.save_outlined, 'jogo_carregar': Icons.play_circle_outline, 'jogo_novo': Icons.restart_alt, 'interface': Icons.web_asset, 'musica': Icons.music_note,
  'sem_musica': Icons.music_off, 'som': Icons.volume_up_outlined, 'avisar': Icons.campaign_outlined, 'fim': Icons.sports_score, 'texto_ui': Icons.title,
  'ui_mudar': Icons.tune, 'ui_ver': Icons.visibility_outlined, 'nota': Icons.sticky_note_2_outlined,
  'dialogo': Icons.forum_outlined, 'recado': Icons.mark_chat_read_outlined, 'missao': Icons.assignment_outlined, 'missao_fim': Icons.assignment_turned_in_outlined,
};
const _simboloCategoria = <String, IconData>{
  'listas': Icons.format_list_bulleted, 'conversa': Icons.chat_bubble_outline, 'mapa': Icons.grid_on, 'camera': Icons.videocam_outlined, 'meus': Icons.extension_outlined,
  'interface': Icons.web_asset, 'app': Icons.cloud_outlined,
};

/// Um encaixe da mesa, para copiar e colar com o mouse em cima.
typedef _Lugar = ({Cabe cabe, Object? agora, Object? dono, void Function(Object?) por});

/// Avisa quando o mouse está em cima; ao sumir da tela, também sai.
class _Sobre extends StatefulWidget {
  const _Sobre({required this.chave, required this.sobre, required this.child});
  final String chave;
  final Set<String> sobre;
  final Widget child;
  @override
  State<_Sobre> createState() => _SobreState();
}

class _SobreState extends State<_Sobre> {
  bool _em = false;

  @override
  void didUpdateWidget(_Sobre antes) {
    super.didUpdateWidget(antes);
    if (!_em || antes.chave == widget.chave) return;
    antes.sobre.remove(antes.chave);
    widget.sobre.add(widget.chave);
  }

  @override
  void dispose() {
    if (_em) widget.sobre.remove(widget.chave);
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => MouseRegion(
        onEnter: (_) {
          _em = true;
          widget.sobre.add(widget.chave);
        },
        onExit: (_) {
          _em = false;
          widget.sobre.remove(widget.chave);
        },
        child: widget.child,
      );
}

/// Uma pílula sendo levada: o valor e, se saiu de um encaixe, como esvaziar o lugar de onde saiu.
class _Pilula {
  const _Pilula(this.valor, [this.sair]);
  final Object valor;
  final VoidCallback? sair;
}

class _Item {
  const _Item(this.id, this.texto, this.icone, this.acao);
  final String id, texto;
  final IconData icone;
  final VoidCallback acao;
}

class EditorBlocos extends StatefulWidget {
  const EditorBlocos({
    super.key,
    required this.script,
    required this.aoMudar,
    required this.aoSalvar,
    required this.aoVirarLua,
    required this.nomes,
    required this.aoCriarVariavel,
    this.aoCriarLista, this.aoCriarRanking,
    this.semObjeto = false,
    this.avisoDe,
  });

  /// O que falta na cena para um bloco funcionar (ver `avisoDaCena`).
  final String? Function(Bloco)? avisoDe;

  /// O script só roda na cena: "este objeto" não existe.
  final bool semObjeto;
  final ScriptAberto script;
  final VoidCallback aoMudar, aoSalvar;

  /// O dono troca este editor pelo de código.
  final VoidCallback aoVirarLua;

  /// Nomes do jogo por fonte: `variavel`, `objeto`, `botao`, `interface`, `som`, `cena`, `lista`, `particulas`…
  final List<String> Function(String fonte) nomes;
  final void Function(String nome) aoCriarVariavel;
  final void Function(String nome)? aoCriarLista;

  /// Guarda um ranking novo no projeto; devolve o nome como ficou, ou nulo se não coube.
  final String? Function(String nome)? aoCriarRanking;
  @override
  State<EditorBlocos> createState() => _EditorBlocosState();
}

class _EditorBlocosState extends State<EditorBlocos> {
  final ScrollController _rolagem = ScrollController();
  final FocusNode _foco = FocusNode();
  final TextEditingController _procura = TextEditingController();
  final GlobalKey _mesa = GlobalKey();

  /// Onde o bloco arrastado vai cair: lista e posição.
  final ValueNotifier<(List<dynamic>, int)?> _cai = ValueNotifier(null);
  /// O que a coluna da paleta mostra: uma categoria de blocos ou um tipo de pílula (`tipo-numero`).
  String _cat = 'quando', _busca = '';

  /// Variáveis criadas agora, que nenhum bloco usa ainda: (onde, nome).
  final Set<(String, String)> _novas = {};

  // Continua escondida ao trocar de script.
  static bool _semPaleta = false;

  /// O que foi copiado (um bloco ou o valor de uma pílula); vale de um script para outro.
  static Object? _copiado;

  /// Chaves do que está debaixo do mouse, e o que há em cada chave da mesa.
  final Set<String> _sobre = {};
  final Map<String, _Lugar> _lugares = {};
  final Map<String, Bloco> _cabecas = {};

  /// Encaixe que recusou o que se colou: pisca em vermelho.
  String? _recusou;
  Timer? _apaga;

  /// Desenhando o bloco escolhido: as pílulas dele ganham o ×.
  bool _comTirar = false;

  /// Pílula no ar (arrastada) ou escolhida com um toque, à espera do encaixe.
  final ValueNotifier<_Pilula?> _levando = ValueNotifier(null);
  Object? _armada;
  bool _mudando = false;
  TemaBlocos get _tema => temaBlocos.value;
  Bloco? _sel;
  Map<Bloco, String> _problemas = const {};

  List<Bloco> get _blocos => widget.script.blocos!;

  @override
  void initState() {
    super.initState();
    temaBlocos.addListener(_redesenhar);
    _problemas = _conferir();
    _sel = widget.script.selecionar;
    widget.script.selecionar = null;
    if (_sel != null && _blocos.isNotEmpty && identical(_sel, _blocos.last)) {
      WidgetsBinding.instance.addPostFrameCallback((_) {
        if (_rolagem.hasClients) _rolagem.jumpTo(_rolagem.position.maxScrollExtent);
      });
    }
    if (_sel != null) {
      _cat = 'jogo';
    } else if (_blocos.any((b) => (b['corpo'] as List).isNotEmpty)) _cat = 'objeto';
  }

  void _redesenhar() => setState(() {});

  @override
  void didUpdateWidget(EditorBlocos antes) {
    super.didUpdateWidget(antes);
    _problemas = _conferir();
  }

  Map<Bloco, String> _conferir() {
    final p = gerarLua(_blocos).problemas;
    if (widget.avisoDe case final aviso?) {
      void ver(List<dynamic> l) {
        for (final b in l) {
          if (aviso(b as Bloco) case final t?) p.putIfAbsent(b, () => t);
          for (final k in const ['corpo', 'senao']) {
            if (b[k] is List) ver(b[k] as List);
          }
        }
      }

      ver(_blocos);
    }
    if (!widget.semObjeto) return p;
    void ver(List<dynamic> l) {
      for (final b in l) {
        if (precisaDeObjeto(b as Bloco)) p.putIfAbsent(b, () => 'este script roda na cena e não tem "este objeto": escolha qual, ou ponha o script num objeto');
        for (final k in const ['corpo', 'senao']) {
          if (b[k] is List) ver(b[k] as List);
        }
      }
    }

    for (final e in _blocos) {
      ver(e['corpo'] as List);
    }
    return p;
  }

  @override
  void dispose() {
    temaBlocos.removeListener(_redesenhar);
    _apaga?.cancel();
    _levando.dispose();
    _rolagem.dispose();
    _procura.dispose();
    _foco.dispose();
    _cai.dispose();
    super.dispose();
  }

  // ---------- mudanças ----------

  void _mudar(VoidCallback f) {
    if (_mudando) return f();
    final s = widget.script;
    s.desfazer.add(s.controle.text);
    if (s.desfazer.length > 100) s.desfazer.removeAt(0);
    s.refazer.clear();
    _mudando = true;
    try {
      f();
    } finally {
      _mudando = false;
    }
    _gravar();
  }

  void _gravar() {
    widget.script.controle.text = gravarBlocos(_blocos);
    setState(() => _problemas = _conferir());
    widget.aoMudar();
  }

  void _voltar(List<String> de, List<String> para) {
    if (de.isEmpty) return;
    para.add(widget.script.controle.text);
    final l = lerBlocos(de.removeLast());
    if (l == null) return;
    widget.script.blocos = l;
    _sel = null;
    _gravar();
  }

  void _desfazer() => _voltar(widget.script.desfazer, widget.script.refazer);
  void _refazer() => _voltar(widget.script.refazer, widget.script.desfazer);

  bool _naMesa(Bloco b) => achar(_blocos, b) != null;

  void _apagar(Bloco b) {
    final l = achar(_blocos, b);
    if (l == null) return;
    _mudar(() {
      l.$1.removeAt(l.$2);
      _sel = null;
    });
  }

  void _duplicar(Bloco b) {
    final l = achar(_blocos, b);
    if (l == null) return;
    _mudar(() {
      final n = copiarJson(b) as Bloco;
      l.$1.insert(l.$2 + 1, n);
      _sel = n;
    });
  }

  // ---------- copiar e colar ----------

  /// A chave mais funda debaixo do mouse: a pílula de dentro, e não a de fora.
  String? _embaixoDoMouse(Map<String, Object?> onde) {
    String? r;
    for (final k in _sobre) {
      if (onde.containsKey(k) && (r == null || k.length > r.length)) r = k;
    }
    return r;
  }

  /// O bloco debaixo do mouse ou, sem nenhum, o escolhido.
  Bloco? get _blocoAtual => _cabecas[_embaixoDoMouse(_cabecas)] ?? _sel;

  void _copiar({bool cortar = false}) {
    final k = _embaixoDoMouse(_lugares), l = _lugares[k], b = _blocoAtual;
    if (l != null) {
      _copiado = copiarJson(l.agora);
      if (cortar) _esvaziar(l);
    } else if (b != null) {
      _copiado = copiarJson(b);
      if (cortar) _apagar(b);
    }
  }

  void _esvaziar(_Lugar l) => _mudar(() => l.por(copiarJson(_vazio[l.cabe])));

  void _colar() {
    final c = _copiado;
    if (c == null) return;
    if (c is Map && c['t'] != null) return _colarBloco(copiarJson(c) as Bloco);
    final k = _embaixoDoMouse(_lugares), l = _lugares[k];
    if (l == null) return _armar(copiarJson(c));
    // Uma lista anda como texto simples; um texto não vira lista.
    final serve = l.cabe == Cabe.lista ? c is String && l.agora is String : encaixa(tipoDe(c), l.cabe);
    if (serve) return _mudar(() => l.por(copiarJson(c)));
    _apaga?.cancel();
    setState(() => _recusou = k);
    _apaga = Timer(const Duration(milliseconds: 450), () {
      if (mounted) setState(() => _recusou = null);
    });
  }

  void _colarBloco(Bloco n) {
    final s = _blocoAtual, onde = s == null ? null : achar(_blocos, s);
    _mudar(() {
      if (definicoes[n['t']]!.evento) {
        final i = _blocos.indexWhere((e) => s != null && (identical(e, s) || contem(e, onde?.$1 ?? const [])));
        _blocos.insert(i < 0 ? _blocos.length : i + 1, n);
      } else if (onde == null) {
        _noUltimo(n);
      } else if (definicoes[s!['t']]!.evento) {
        (s['corpo'] as List).insert(0, n);
      } else {
        onde.$1.insert(onde.$2 + 1, n);
      }
      _sel = n;
    });
  }

  /// Põe um script pronto no fim da mesa.
  void _juntarPronto(List<Bloco> l) {
    _mudar(() {
      _blocos.addAll(l);
      _sel = l.first;
    });
    WidgetsBinding.instance.addPostFrameCallback((_) {
      if (mounted && _rolagem.hasClients) _rolagem.jumpTo(_rolagem.position.maxScrollExtent);
    });
  }

  // ---------- pílulas ----------

  bool _pode(_Pilula? p, Cabe cabe, Object? agora, Object? dono) =>
      p != null && encaixa(tipoDe(p.valor), cabe) && !identical(p.valor, agora) && (p.sair == null || !contemValor(p.valor, dono));

  void _encaixar(_Pilula p, void Function(Object?) por) => _mudar(() {
        final v = p.sair == null ? copiarJson(p.valor) : p.valor;
        p.sair?.call();
        por(v is Map && v['v'] == 'lista' ? v['n'] : v);
      });

  void _armar(Object? v) {
    _armada = v;
    _levando.value = v == null ? null : _Pilula(v);
    setState(() {});
  }

  /// Toque num encaixe com uma pílula escolhida: encaixa em vez de abrir a janelinha.
  bool _usarArmada(Cabe cabe, Object? agora, Object? dono, void Function(Object?) por) {
    if (_armada == null) return false;
    final p = _Pilula(_armada!), pode = _pode(p, cabe, agora, dono);
    _armar(null);
    if (pode) _encaixar(p, por);
    return true;
  }

  static const _vazio = {Cabe.numero: 0, Cabe.texto: '', Cabe.logico: true, Cabe.tudo: 0, Cabe.objeto: {'o': 'eu'}, Cabe.lista: ''};

  /// Um lugar que recebe pílulas; o que está nele também pode ser arrastado para outro (ou para fora, que tira).
  Widget _encaixe(Widget ficha, Cabe cabe, Object? agora, Object? dono, void Function(Object?) por, {Widget Function()? solta, String chave = ''}) {
    final naMesa = chave.startsWith('b');
    if (naMesa) _lugares[chave] = (cabe: cabe, agora: agora, dono: dono, por: por);
    final alvo = DragTarget<_Pilula>(
      onWillAcceptWithDetails: (d) => _pode(d.data, cabe, agora, dono),
      onAcceptWithDetails: (d) => _encaixar(d.data, por),
      builder: (_, cand, __) => ValueListenableBuilder<_Pilula?>(
        valueListenable: _levando,
        child: ficha,
        builder: (_, p, f) {
          final pode = _pode(p, cabe, agora, dono);
          return Opacity(
            opacity: p == null || pode || contemValor(agora, p.valor) || agora is Map ? 1 : 0.35,
            child: DecoratedBox(
              position: DecorationPosition.foreground,
              decoration: BoxDecoration(
                borderRadius: BorderRadius.circular(9),
                border: Border.all(
                    width: cand.isEmpty ? 2 : 3, color: naMesa && chave == _recusou ? Cores.erro : (pode ? Cores.acento : Colors.transparent)),
              ),
              child: f,
            ),
          );
        },
      ),
    );
    final tudo = agora is! Map || solta == null ? alvo : _levavel(_Pilula(agora, () => por(copiarJson(_vazio[cabe]))), alvo, solta);
    return naMesa ? _Sobre(chave: chave, sobre: _sobre, child: tudo) : tudo;
  }

  Widget _levavel(_Pilula p, Widget filho, Widget Function() solta) => Draggable<_Pilula>(
        data: p,
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragStarted: () {
          _armada = null;
          _levando.value = p;
        },
        onDragUpdate: _rolarAoArrastar,
        onDragEnd: (_) => _levando.value = null,
        onDraggableCanceled: (_, __) {
          if (p.sair != null) _mudar(p.sair!);
        },
        feedback: Transform.translate(
          offset: const Offset(-14, -14),
          child: Material(color: Colors.transparent, child: IgnorePointer(child: Builder(builder: (_) => solta()))),
        ),
        childWhenDragging: p.sair == null ? filho : Opacity(opacity: 0.35, child: filho),
        child: filho,
      );

  /// Clique na paleta: entra depois do escolhido, dentro dele ou no fim do último script.
  void _juntar(String tipo) {
    _mudar(() {
      final b = novoBloco(tipo);
      if (definicoes[tipo]!.evento) {
        _blocos.add(b);
      } else {
        final s = _sel, onde = s == null ? null : achar(_blocos, s);
        if (onde == null) {
          _noUltimo(b);
        } else if (s!['corpo'] is List) {
          (s['corpo'] as List).add(b);
        } else {
          onde.$1.insert(onde.$2 + 1, b);
        }
      }
      _sel = b;
    });
  }

  void _noUltimo(Bloco b) {
    if (_blocos.isEmpty) _blocos.add(novoBloco('comecar'));
    (_blocos.last['corpo'] as List).add(b);
  }

  void _soltar(Bloco b) {
    final c = _cai.value;
    _cai.value = null;
    if (definicoes[b['t']]!.evento) {
      _mudar(() {
        mover(_blocos, b, _blocos, _blocos.length);
        _sel = b;
      });
      return;
    }
    if (c != null && contem(b, c.$1)) return;
    if (c == null && _naMesa(b)) return;
    _mudar(() {
      c == null ? _noUltimo(b) : mover(_blocos, b, c.$1, c.$2);
      _sel = b;
    });
  }

  void _rolarAoArrastar(DragUpdateDetails d) {
    final r = _mesa.currentContext?.findRenderObject();
    if (r is! RenderBox || !_rolagem.hasClients) return;
    final y = r.globalToLocal(d.globalPosition).dy;
    final passo = y < 40 ? -14.0 : (y > r.size.height - 40 ? 14.0 : 0.0);
    if (passo == 0) return;
    _rolagem.jumpTo((_rolagem.offset + passo).clamp(0.0, _rolagem.position.maxScrollExtent));
  }

  KeyEventResult _tecla(FocusNode n, KeyEvent e) {
    if (e is KeyUpEvent) return KeyEventResult.ignored;
    final ctrl = HardwareKeyboard.instance.isControlPressed || HardwareKeyboard.instance.isMetaPressed;
    final k = e.logicalKey, s = _blocoAtual;
    if (ctrl && k == LogicalKeyboardKey.keyZ) {
      HardwareKeyboard.instance.isShiftPressed ? _refazer() : _desfazer();
    } else if (ctrl && k == LogicalKeyboardKey.keyY) {
      _refazer();
    } else if (ctrl && k == LogicalKeyboardKey.keyS) {
      widget.aoSalvar();
    } else if (ctrl && k == LogicalKeyboardKey.keyC) {
      _copiar();
    } else if (ctrl && k == LogicalKeyboardKey.keyX) {
      _copiar(cortar: true);
    } else if (ctrl && k == LogicalKeyboardKey.keyV) {
      _colar();
    } else if (ctrl && k == LogicalKeyboardKey.keyD && s != null) {
      _duplicar(s);
    } else if (k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) {
      final l = _lugares[_embaixoDoMouse(_lugares)];
      if (l != null && l.agora is Map && '${(l.agora as Map)['o']}' != 'eu') {
        _esvaziar(l);
      } else if (_sel ?? s case final b?) {
        _apagar(b);
      }
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---------- janelinhas dos campos ----------

  /// Abre [itens] perto do campo tocado. Com [aoEscrever], um campo de texto em cima: filtra a lista e o Enter aceita.
  Future<void> _escolher(BuildContext campo, List<(String, List<_Item>)> itens,
      {String dica = '', String inicial = '', void Function(String)? aoEscrever, bool filtra = true, List<_Item> Function(String)? criar}) async {
    final caixa = campo.findRenderObject()! as RenderBox;
    final perto = caixa.localToGlobal(Offset.zero) & caixa.size;
    await showGeneralDialog<void>(
      context: context,
      barrierColor: Colors.transparent,
      barrierDismissible: true,
      barrierLabel: 'fechar',
      transitionDuration: Duration.zero,
      pageBuilder: (c, _, __) => CustomSingleChildLayout(
        delegate: _Perto(perto),
        child: _Janelinha(itens: itens, dica: dica, inicial: inicial, aoEscrever: aoEscrever, filtra: filtra, criar: criar),
      ),
    );
    if (mounted) _foco.requestFocus();
  }

  Set<String> _nomesVar(String onde) =>
      {if (onde == 'jogo') ...widget.nomes('variavel'), ...usados(_blocos, onde), for (final (o, n) in _novas) if (o == onde) n};

  List<_Item> _variaveis(String onde, void Function(Bloco) por) {
    return [for (final n in _nomesVar(onde)) _Item('var-$onde-$n', n, _iconeVar(onde), () => por({'v': 'var', 'onde': onde, 'n': n}))];
  }

  static IconData _iconeVar(Object? onde) =>
      const {'objeto': Icons.category_outlined, 'local': Icons.push_pin_outlined}[onde] ?? Icons.public;
  static const _ruido = {'v': 'ruido', 'x': {'v': 'do_tile', 'q': 'coluna'}, 'y': {'v': 'do_tile', 'q': 'linha'}, 's': 14};
  static const _tileEm = {'v': 'tile_em', 'm': '', 'x': {'v': 'attr', 'a': 'x', 'o': {'o': 'eu'}}, 'y': {'v': 'attr', 'a': 'y', 'o': {'o': 'eu'}}};
  static const _ondeVar = {'objeto': 'Deste script', 'jogo': 'Do jogo inteiro', 'local': 'Locais, só neste evento'};

  Future<void> _novaVariavel(void Function(Bloco) por) async {
    final r = await showDialog<Bloco>(context: context, builder: (_) => const _DialogoVariavel());
    if (r != null && mounted) por(_criarVar('${r['onde']}', '${r['n']}'));
  }

  Bloco _criarVar(String onde, String nome) {
    if (onde == 'jogo') {
      if (!widget.nomes('variavel').contains(nome)) widget.aoCriarVariavel(nome);
    }
    _novas.add((onde, nome));
    return {'v': 'var', 'onde': onde, 'n': nome};
  }

  /// O nome escrito ainda não existe: criar ali mesmo, sem abrir outra janela.
  List<_Item> _criarEscrita(String t, void Function(Bloco) por) {
    final n = t.trim();
    if (n.isEmpty || lerDigitado(n) is num || _ondeVar.keys.any((o) => _nomesVar(o).contains(n))) return const [];
    return [
      for (final (o, texto) in const [('objeto', 'neste script'), ('jogo', 'no jogo inteiro'), ('local', 'local, só neste evento')])
        _Item('criar-$o', 'Criar “$n” $texto', Icons.add, () => por(_criarVar(o, n))),
    ];
  }

  /// Menu de uma variável da paleta.
  void _menuVar(BuildContext c, String onde, String nome) => _escolher(c, [
        (nome, [
          _Item('var-usar', 'Escolher e tocar no encaixe', Icons.touch_app_outlined, () => _armar({'v': 'var', 'onde': onde, 'n': nome})),
          if (onde != 'jogo') _Item('var-renomear', 'Renomear', Icons.edit_outlined, () => _renomearVar(c, onde, nome)),
          if (_novas.contains((onde, nome)) && !usados(_blocos, onde).contains(nome) && onde != 'jogo')
            _Item('var-apagar', 'Apagar', Icons.delete_outline, () => setState(() => _novas.remove((onde, nome)))),
        ]),
      ]);

  Future<void> _renomearVar(BuildContext c, String onde, String nome) async {
    await Future<void>.delayed(Duration.zero);
    if (!mounted || !c.mounted) return;
    await _escolher(c, const [], dica: 'Nome novo', inicial: nome, filtra: false, aoEscrever: (t) {
      final n = t.trim();
      if (n.isEmpty || n == nome || _nomesVar(onde).contains(n)) return;
      if (_novas.remove((onde, nome))) _novas.add((onde, n));
      _mudar(() => renomearVariavel(_blocos, onde, nome, n));
    });
  }

  void _editarVariavel(BuildContext c, void Function(Bloco) por) => _escolher(c, [
        ('', [_Item('nova-variavel', 'Nova variável…', Icons.add, () => _novaVariavel(por))]),
        for (final o in _ondeVar.entries) (o.value, _variaveis(o.key, por)),
      ],
          dica: 'Escolha ou escreva uma nova',
          criar: (t) => _criarEscrita(t, por),
          aoEscrever: (t) {
            final n = t.trim(), onde = _ondeVar.keys.where((o) => _nomesVar(o).contains(n)).firstOrNull;
            if (n.isNotEmpty) por(onde == null ? _criarVar('objeto', n) : {'v': 'var', 'onde': onde, 'n': n});
          });

  void _editarValor(BuildContext c, Object? agora, Cabe cabe, void Function(Object?) por) {
    final cond = cabe == Cabe.logico;
    final simples = agora is! Map;
    final Object guardado = agora ?? 0;
    // O que já estava no encaixe vira a primeira parte da conta nova.
    _Item no(String id, String texto, IconData i, Object? Function() f) => _Item(id, texto, i, () => por(f()));
    Bloco cmp() => {'v': 'cmp', 'op': '>', 'a': cond ? 0 : guardado, 'b': 0};
    final logica = [
      no('comparar', _tema.simbolos ? '… > …  (maior que, igual a…)' : '… maior que …', Icons.compare_arrows, cmp),
      no('e', '… e …', Icons.join_inner, () => {'v': 'e_ou', 'op': 'and', 'a': cond ? guardado : cmp(), 'b': copiarJson(cmp())}),
      no('ou', '… ou …', Icons.join_full, () => {'v': 'e_ou', 'op': 'or', 'a': cond ? guardado : cmp(), 'b': copiarJson(cmp())}),
      no('nao', 'não …', Icons.block, () => {'v': 'nao', 'a': cond ? guardado : true}),
      no('verdadeiro', 'verdadeiro', Icons.check, () => true),
      no('falso', 'falso', Icons.close, () => false),
      no('lista-tem', 'a lista tem …', Icons.checklist, () => {'v': 'lista_tem', 'n': '', 'a': cond ? 'chave' : guardado}),
      no('existe', 'o objeto … existe', Icons.visibility_outlined, () => {'v': 'existe', 'o': {'o': 'var', 'onde': 'local', 'n': ''}}),
      no('tecla', 'a tecla … está apertada', Icons.keyboard_outlined, () => {'v': 'tecla', 'k': 'espaco'}),
      no('tela', 'a tela está apertada', Icons.touch_app_outlined, () => {'v': 'tela'}),
      no('ligado', 'a luz de … está ligada', Icons.lightbulb_outline, () => {'v': 'ligado', 'p': 'luz', 'o': {'o': 'eu'}}),
      no('celular', 'está no celular', Icons.phone_android, () => {'v': 'celular'}),
      no('na-app', 'está na app da Veyra', Icons.sports_esports_outlined, () => {'v': 'na_app'}),
      no('internet', 'tem internet', Icons.wifi, () => {'v': 'internet'}),
      no('tem-save', 'tem jogo salvo', Icons.save_outlined, () => {'v': 'tem_save'}),
      no('acao', 'botão de ação apertado', Icons.gamepad_outlined, () => {'v': 'controle', 'q': 'acao'}),
    ];
    _escolher(
      c,
      [
        if (!simples)
          ('', [
            no('tirar', 'Tirar daqui', Icons.close, () => copiarJson(_vazio[cabe])),
            if (agora['a'] != null && agora['v'] != 'attr') no('tirar-conta', 'Tirar só a conta e deixar o primeiro valor', Icons.undo, () => agora['a']),
          ]),
        if (cond) ('Condição', logica),
        ('Variáveis', [
          for (final o in _ondeVar.keys) ..._variaveis(o, por),
          _Item('nova-variavel', 'Nova variável…', Icons.add, () => _novaVariavel(por)),
        ]),
        if (!cond) ...[
          ('Contas', [
            for (final o in operacoes.entries)
              no('conta-${o.key}', '… ${o.value} …', Icons.calculate_outlined, () => {'v': 'conta', 'op': o.key, 'a': guardado, 'b': 1}),
            no('sorteio', 'sorteio de … a …', Icons.casino_outlined, () => {'v': 'sorteio', 'a': 1, 'b': 10}),
            for (final f in funcoes.entries)
              no('fun-${f.key}', '${f.value} …', Icons.functions, () => {'v': 'fun', 'f': f.key, 'a': guardado}),
          ]),
          ('Objeto', [
            for (final a in atributos.entries)
              if (a.value.$3)
                no('attr-${a.key}', a.value.$1, Icons.category_outlined, () => {'v': 'attr', 'a': a.key, 'o': {'o': 'eu'}}),
            no('ui', 'opacidade, posição ou tamanho de um elemento da interface', Icons.web_asset, () => {'v': 'ui', 'a': 'opaco', 'n': ''}),
            no('mira', 'ângulo da mira (mouse ou joystick)', Icons.my_location, () => {'v': 'mira'}),
            no('angulo-ate', 'ângulo até um objeto', Icons.architecture, () => {'v': 'angulo_ate', 'o': {'o': 'nome', 'n': ''}}),
            no('distancia', 'distância até um objeto', Icons.straighten, () => {'v': 'distancia', 'o': {'o': 'nome', 'n': ''}}),
            no('ruido', 'ruído (relevo natural, 0 a 100)', Icons.terrain_outlined, () => copiarJson(_ruido)),
            for (final q in doTile.entries)
              no('do-tile-${q.key}', '${q.value} (em "para cada tile")', Icons.grid_on, () => {'v': 'do_tile', 'q': q.key}),
            no('tile-em', 'o tile que está em x y', Icons.grid_on, () => copiarJson(_tileEm)),
            no('contar', 'quantos existem no mapa', Icons.numbers, () => {'v': 'contar', 'f': ''}),
          ]),
          ('Listas', [
            no('lista-item', 'item … da lista', Icons.format_list_numbered, () => {'v': 'lista_item', 'n': '', 'i': 1}),
            no('lista-tam', 'quantos itens tem a lista', Icons.tag, () => {'v': 'lista_tam', 'n': ''}),
            no('item', 'item atual (em "para cada item")', Icons.loop, () => {'v': 'item'}),
          ]),
          ('Texto e controle', [
            no('juntar', 'juntar … e …', Icons.text_fields, () => {'v': 'juntar', 'a': guardado, 'b': ''}),
            no('traduzir', 'traduzir …', Icons.translate, () => {'v': 'traduzir', 'a': guardado}),
            no('nome-jogador', 'nome do jogador', Icons.person_outline, () => {'v': 'nome_jogador'}),
            no('lingua', 'língua do jogo (pt, en, es)', Icons.language, () => {'v': 'lingua'}),
            no('abreviar', 'abreviar … (1000 vira 1K)', Icons.compress, () => {'v': 'abreviar', 'a': guardado}),
            no('controle-x', 'controle para os lados (−1 a 1)', Icons.gamepad_outlined, () => {'v': 'controle', 'q': 'x'}),
            no('controle-y', 'controle para cima e baixo', Icons.gamepad_outlined, () => {'v': 'controle', 'q': 'y'}),
            no('toque-x', 'x do toque ou do mouse', Icons.touch_app_outlined, () => {'v': 'toque', 'q': 'x'}),
            no('toque-y', 'y do toque ou do mouse', Icons.touch_app_outlined, () => {'v': 'toque', 'q': 'y'}),
            no('param', 'valor recebido (em Meu bloco)', Icons.input, () => {'v': 'param'}),
          ]),
          if (cabe == Cabe.tudo) ('Condição', logica),
        ],
      ],
      dica: cond ? 'Procurar' : 'Número ou texto',
      inicial: simples && !cond ? (agora is num ? numeroCurto(agora) : (agora is String ? agora : '')) : '',
      aoEscrever: cond ? null : (t) => por(lerDigitado(t)),
      criar: cond ? null : (t) => _criarEscrita(t, por),
    );
  }

  List<_Item> _guardados(void Function(Bloco) por) => [
        for (final o in _ondeVar.keys)
          for (final n in usados(_blocos, 'guarda:$o'))
            _Item('guarda-$o-$n', n, _iconeVar(o), () => por({'o': 'var', 'onde': o, 'n': n})),
        _Item('nova-guarda', 'Nova variável de objeto…', Icons.add, () async {
          final r = await showDialog<Bloco>(context: context, builder: (_) => const _DialogoVariavel(objeto: true));
          if (r != null && mounted) por({'o': 'var', 'onde': r['onde'], 'n': r['n']});
        }),
      ];

  /// Nome ou etiqueta para procurar no mapa.
  void _editarQuem(BuildContext c, Object? agora, void Function(Object?) por, {String vazio = 'qualquer objeto'}) => _escolher(
        c,
        [
          ('', [_Item('quem-', vazio, Icons.all_inclusive, () => por(''))]),
          ('Etiquetas', [for (final n in widget.nomes('etiqueta').toSet()) _Item('quem-$n', n, Icons.sell_outlined, () => por(n))]),
          ('Objetos', [for (final n in widget.nomes('objeto').toSet()) _Item('quem-obj-$n', n, Icons.category_outlined, () => por(n))]),
        ],
        dica: 'Nome ou etiqueta',
        inicial: '${agora ?? ''}',
        aoEscrever: por,
        filtra: false,
      );

  void _editarObjeto(BuildContext c, Object? agora, void Function(Bloco) por) => _escolher(
        c,
        [
          ('', [
            if (agora is Map && agora['o'] != 'eu') _Item('tirar', 'Tirar daqui', Icons.close, () => por({'o': 'eu'})),
            _Item('obj-eu', 'este objeto', Icons.my_location, () => por({'o': 'eu'})),
            _Item('obj-outro', 'objeto do evento', Icons.compress, () => por({'o': 'outro'})),
            _Item('obj-cada', 'objeto da vez (em "para cada objeto")', Icons.loop, () => por({'o': 'cada'})),
          ]),
          ('Procurar no mapa', [
            _Item('obj-perto', 'o mais perto…', Icons.near_me_outlined, () => por({'o': 'perto', 'f': '', 'd': null})),
            _Item('obj-sorteado', 'um qualquer…', Icons.casino_outlined, () => por({'o': 'sorteado', 'f': ''})),
          ]),
          ('Guardados', _guardados(por)),
          ('Da cena', [for (final n in widget.nomes('objeto').toSet()) _Item('obj-$n', n, Icons.category_outlined, () => por({'o': 'nome', 'n': n}))]),
          ('Filho deste objeto', [
            for (final n in widget.nomes('objeto').toSet())
              _Item('filho-$n', n, Icons.subdirectory_arrow_right, () => por({'o': 'filho', 'n': n})),
          ]),
        ],
        dica: 'Nome do objeto',
        aoEscrever: (t) => por({'o': 'nome', 'n': t}),
      );

  /// Escolher uma lista; um nome que ainda não existe cria a lista no jogo.
  void _editarLista(BuildContext c, Object? agora, void Function(Object?) por) => _escolher(
        c,
        [
          ('', [for (final n in {...widget.nomes('lista'), ...usados(_blocos, 'lista')}) _Item('nome-$n', n, Icons.format_list_bulleted, () => por(n))]),
        ],
        dica: 'Escolha ou escreva uma nova',
        inicial: '${agora ?? ''}',
        aoEscrever: (t) {
          if (t.trim().isEmpty) return;
          final n = nomeDeLista(t);
          if (!widget.nomes('lista').contains(n)) widget.aoCriarLista?.call(n);
          por(n);
        },
        filtra: false,
      );

  void _editarNome(BuildContext c, Bloco b, String k, Campo campo, void Function(Object?) por) {
    if (campo.fonte == 'quem') return _editarQuem(c, b[k], por, vazio: b['t'] == 'clicado' ? 'este objeto' : 'qualquer objeto');
    if (campo.fonte == 'lista') return _editarLista(c, b[k], por);
    final definindo = b['t'] == 'definir';
    final l = switch (campo.fonte) {
      'tecla' => _teclas,
      'aviso' || 'bloco' => usados(_blocos, campo.fonte).toList(),
      'nuvem' => {...usados(_blocos, 'nuvem'), ...widget.nomes('nuvem')}.toList(),
      final f => widget.nomes(f).toSet().toList(),
    };
    void aceitar(String t) {
      if (campo.fonte == 'ranking') {
        if (t.trim().isEmpty) return;
        final n = widget.aoCriarRanking?.call(t);
        return n == null ? null : por(n);
      }
      if (campo.fonte == 'nuvem') {
        final n = t.trim();
        return por(n.length > 40 ? n.substring(0, 40).trim() : n);
      }
      if (!definindo) return por(t);
      // Trocar o nome do bloco troca também onde ele é usado.
      final antes = b['n'];
      _mudar(() {
        void ver(List<dynamic> l) {
          for (final x in l) {
            if (x['t'] == 'usar' && x['n'] == antes) x['n'] = t;
            for (final f in const ['corpo', 'senao']) {
              if (x[f] is List) ver(x[f] as List);
            }
          }
        }

        ver(_blocos);
        b['n'] = t;
      });
    }

    _escolher(
      c,
      [
        if (b['t'] == 'camada') ('', [_Item('nome-', 'Mundo', Icons.public, () => por(''))]),
        if (b['t'] == 'tocar') ('', [_Item('nome-', 'qualquer um', Icons.all_inclusive, () => por(''))]),
        if (!definindo) ('', [for (final n in l) _Item('nome-$n', nomesBonitos[n] ?? n, Icons.label_outline, () => por(n))]),
      ],
      dica: campo.rotulo,
      inicial: '${b[k] ?? ''}',
      aoEscrever: aceitar,
      filtra: false,
    );
  }

  // ---------- desenho ----------

  Widget _ficha(String chave, Widget filho, Color fundo, void Function(BuildContext) aoTocar, {EdgeInsets? margem, Cabe? forma}) => Builder(
        builder: (c) => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: ValueKey(chave),
            behavior: HitTestBehavior.opaque,
            onTap: () => aoTocar(c),
            onSecondaryTap: () => aoTocar(c),
            child: Container(
              constraints: const BoxConstraints(minHeight: 24, minWidth: 28),
              padding: margem ?? EdgeInsets.symmetric(horizontal: forma == null ? 8 : (forma == Cabe.logico ? 13 : 10), vertical: 3),
              decoration: forma == null ? BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(6)) : formaDaPilula(forma, fundo),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: IconTheme.merge(
                  data: IconThemeData(color: letraSobre(fundo)),
                  child: DefaultTextStyle.merge(style: TextStyle(color: letraSobre(fundo), fontSize: 13, fontWeight: FontWeight.w600), child: filho),
                ),
              ),
            ),
          ),
        ),
      );

  /// O × das pílulas do bloco escolhido.
  List<Widget> _tirar(String chave, VoidCallback acao) => [
        if (_comTirar)
          GestureDetector(
            key: ValueKey('$chave.tirar'),
            behavior: HitTestBehavior.opaque,
            onTap: acao,
            child: const Tooltip(message: 'Tirar daqui', child: Padding(padding: EdgeInsets.all(2), child: Icon(Icons.close, size: 13))),
          ),
      ];

  Widget _escolha(String texto, {IconData? icone}) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (icone != null) ...[Icon(icone, size: 13), const SizedBox(width: 4)],
        Flexible(child: Text(texto, overflow: TextOverflow.ellipsis)),
        const Icon(Icons.arrow_drop_down, size: 16),
      ]);

  Widget _opcoes(String chave, Object? agora, Map<String, String> l, Color fundo, void Function(String) por, {Map<String, String> sinais = const {}}) => _ficha(
        chave,
        _escolha(sinais['$agora'] ?? l['$agora'] ?? '$agora'),
        fundo,
        (c) => _escolher(c, [
          ('', [for (final o in l.entries) _Item('op-${o.key}', sinais.containsKey(o.key) ? '${sinais[o.key]}   ${o.value}' : o.value, o.key == agora ? Icons.check : Icons.remove, () => por(o.key))]),
        ]),
      );

  Widget _objeto(String chave, Object? v, int nivel, void Function(Object?) por, {Object? dono}) {
    final m = v is Map ? v : const {'o': 'eu'};
    final n = '${m['n'] ?? ''}', fundo = _tema.tom(Cabe.objeto, nivel);
    void parte(String k, Object? x) => _mudar(() => m[k] = x);
    void abrir(BuildContext c) {
      if (!_usarArmada(Cabe.objeto, v, dono, por)) _editarObjeto(c, v, por);
    }

    final icone = switch (m['o']) {
      'var' => _iconeVar(m['onde']),
      'perto' => Icons.near_me_outlined,
      'sorteado' => Icons.casino_outlined,
      'cada' => Icons.loop,
      _ => Icons.category_outlined,
    };
    Widget ficha;
    if (m['o'] == 'perto' || m['o'] == 'sorteado') {
      final f = '${m['f'] ?? ''}', d = m['d'];
      final dentro = Color.lerp(fundo, letraSobre(fundo), 0.16)!;
      ficha = _ficha(
        chave,
        Wrap(spacing: 5, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [
          Icon(icone, size: 13),
          Text(m['o'] == 'perto' ? 'o mais perto:' : 'um qualquer:'),
          _ficha('$chave.f', _escolha(f.isEmpty ? 'qualquer objeto' : f), dentro, (c) => _editarQuem(c, f, (x) => parte('f', x))),
          if (m['o'] == 'perto') ...[
            const Text('até'),
            if (d == null)
              _encaixe(
                  _ficha('$chave.d', const Text('sem limite'), dentro, (c) {
                    if (!_usarArmada(Cabe.numero, d, m, (x) => parte('d', x))) parte('d', 200);
                  }),
                  Cabe.numero, d, m, (x) => parte('d', x), chave: '$chave.d')
            else ...[
              _valor('$chave.d', d, nivel + 1, Cabe.numero, (x) => parte('d', x), dono: m),
              GestureDetector(key: ValueKey('$chave.sem-limite'), onTap: () => parte('d', null), child: const Icon(Icons.close, size: 13)),
            ],
          ],
          ..._tirar(chave, () => por({'o': 'eu'})),
        ]),
        fundo,
        abrir,
        forma: Cabe.objeto,
      );
    } else {
      final texto = switch (m['o']) {
        'outro' => 'objeto do evento',
        'filho' => 'filho $n',
        'cada' => 'objeto da vez',
        'nome' => n.isEmpty ? 'objeto?' : n,
        'var' => n.isEmpty ? 'variável?' : n,
        _ => 'este objeto',
      };
      final x = m['o'] == 'eu' ? const <Widget>[] : _tirar(chave, () => por({'o': 'eu'}));
      ficha = _ficha(
          chave,
          x.isEmpty ? _escolha(texto, icone: icone) : Row(mainAxisSize: MainAxisSize.min, children: [Flexible(child: _escolha(texto, icone: icone)), ...x]),
          fundo,
          abrir,
          forma: Cabe.objeto);
    }
    return _encaixe(ficha, Cabe.objeto, v, dono, por, chave: chave, solta: () => _objeto('solta', copiarJson(v), 0, (_) {}));
  }

  /// Um encaixe. Contas desenham os encaixes delas por dentro, um nível abaixo.
  Widget _valor(String chave, Object? v, int nivel, Cabe cabe, void Function(Object?) por, {Object? dono}) {
    final tipo = tipoDe(v), fundo = _tema.tom(tipo, nivel);
    void abrir(BuildContext c) {
      if (!_usarArmada(cabe, v, dono, por)) _editarValor(c, v, cabe, por);
    }

    if (v is! Map) {
      final t = v is num ? numeroCurto(v) : (v is bool ? (v ? 'verdadeiro' : 'falso') : '“$v”');
      return _encaixe(_ficha(chave, Text(t), fundo, abrir, forma: tipo), cabe, v, dono, por, chave: chave);
    }
    void parte(String k, Object? x) => _mudar(() {
          v[k] = x;
          // Com verdadeiro ou falso só faz sentido "igual" ou "diferente".
          if (v['v'] == 'cmp' && k != 'op' && comparaLogico(v) && v['op'] != '~=') v['op'] = '==';
        });
    Widget dentro(String k, Cabe c) => _valor('$chave.$k', v[k], nivel + 1, c, (x) => parte(k, x), dono: v);
    final sub = Color.lerp(fundo, letraSobre(fundo), 0.16)!;
    Widget op(String k, Map<String, String> l) =>
        _opcoes('$chave.$k', v[k], l, sub, (x) => parte(k, x), sinais: _tema.simbolos && (identical(l, comparacoes) || v['v'] == 'cmp') ? simbolos : const {});
    Widget obj() => _objeto('$chave.o', v['o'], nivel + 1, (x) => parte('o', x), dono: v);
    Widget t(String s) => Text(s);
    Widget lista() => _listaNoEncaixe('$chave.n', v['n'], nivel + 1, v, (x) => parte('n', x));
    final partes = switch (v['v']) {
      'var' => [Icon(_iconeVar(v['onde']), size: 13), t('${v['n']}'.isEmpty ? 'variável?' : '${v['n']}')],
      'attr' => [op('a', {for (final a in atributos.entries) if (a.value.$3) a.key: a.value.$1}), t('de'), obj()],
      'param' => [const Icon(Icons.input, size: 13), t('valor recebido')],
      'conta' => [dentro('a', Cabe.numero), op('op', operacoes), dentro('b', Cabe.numero)],
      'cmp' => [dentro('a', Cabe.tudo), op('op', comparaLogico(v) ? const {'==': 'igual a', '~=': 'diferente de'} : comparacoes), dentro('b', Cabe.tudo)],
      'e_ou' => [dentro('a', Cabe.logico), op('op', const {'and': 'e', 'or': 'ou'}), dentro('b', Cabe.logico)],
      'nao' => [t('não'), dentro('a', Cabe.logico)],
      'fun' => [op('f', funcoes), dentro('a', Cabe.numero)],
      'sorteio' => [t('sorteio de'), dentro('a', Cabe.numero), t('a'), dentro('b', Cabe.numero)],
      'juntar' => [t('juntar'), dentro('a', Cabe.tudo), t('e'), dentro('b', Cabe.tudo)],
      'ui' => [
          op('a', {for (final a in atributosUi.entries) a.key: a.value.$1}),
          t('do elemento'),
          _ficha('$chave.n', _escolha('${v['n']}'.isEmpty ? 'elemento?' : '${v['n']}'), sub,
              (c) => _editarNome(c, v.cast<String, dynamic>(), 'n', const Campo(Tipo.nome, fonte: 'botao', rotulo: 'elemento'), (x) => parte('n', x))),
        ],
      'abreviar' => [t('abreviar'), dentro('a', Cabe.numero)],
      'distancia' => [t('distância até'), obj()],
      'angulo_ate' => [t('ângulo até'), obj()],
      'traduzir' => [const Icon(Icons.translate, size: 13), t('traduzir'), dentro('a', Cabe.tudo)],
      'lingua' => [const Icon(Icons.language, size: 13), t('língua do jogo')],
      'nome_jogador' => [const Icon(Icons.person_outline, size: 13), t('nome do jogador')],
      'na_app' => [const Icon(Icons.sports_esports_outlined, size: 13), t('está na app da Veyra')],
      'internet' => [const Icon(Icons.wifi, size: 13), t('tem internet')],
      'mira' => [const Icon(Icons.my_location, size: 13), t('ângulo da mira')],
      'celular' => [const Icon(Icons.phone_android, size: 13), t('está no celular')],
      'ligado' => [op('p', partesLigadas), t('de'), obj(), t('ligada')],
      'existe' => [obj(), t('existe')],
      'ruido' => [t('ruído em'), dentro('x', Cabe.numero), dentro('y', Cabe.numero), t('manchas de'), dentro('s', Cabe.numero)],
      'do_tile' => [const Icon(Icons.grid_on, size: 13), op('q', doTile)],
      'tile_em' => [
          t('tile do mapa'),
          _ficha('$chave.m', _escolha('${v['m']}'.isEmpty ? 'mapa?' : '${v['m']}'), sub,
              (c) => _editarNome(c, v.cast<String, dynamic>(), 'm', const Campo(Tipo.nome, fonte: 'mapa', rotulo: 'mapa'), (x) => parte('m', x))),
          t('em x'),
          dentro('x', Cabe.numero),
          t('y'),
          dentro('y', Cabe.numero),
        ],
      'tela' => [const Icon(Icons.touch_app_outlined, size: 13), t('tela apertada')],
      'tem_save' => [const Icon(Icons.save_outlined, size: 13), t('tem jogo salvo')],
      'toque' => [t(v['q'] == 'y' ? 'y do toque' : 'x do toque')],
      'tecla' => [
          t('tecla'),
          _ficha('$chave.k', _escolha(nomesBonitos[v['k']] ?? '${v['k']}'), sub, (c) => _escolher(
                c,
                [('', [for (final n in _teclas) _Item('tecla-$n', nomesBonitos[n] ?? n, Icons.keyboard_outlined, () => parte('k', n))])],
                dica: 'Nome da tecla',
                inicial: '${v['k']}',
                aoEscrever: (x) => parte('k', x.trim()),
                filtra: false,
              )),
          t('apertada'),
        ],
      'contar' => [
          t('quantos'),
          _ficha('$chave.f', _escolha('${v['f']}'.isEmpty ? 'objetos' : '${v['f']}'), sub, (c) => _editarQuem(c, v['f'], (x) => parte('f', x))),
          t('existem'),
        ],
      'item' => [const Icon(Icons.loop, size: 13), t('item atual')],
      'lista_item' => [t('item'), dentro('i', Cabe.numero), t('de'), lista()],
      'lista_tam' => [t('quantos itens em'), lista()],
      'lista_tem' => [lista(), t('tem'), dentro('a', Cabe.tudo)],
      'controle' => [t(const {'x': 'controle ↔', 'y': 'controle ↕', 'acao': 'botão de ação'}['${v['q']}'] ?? '')],
      _ => [t('?')],
    };
    return _encaixe(
      _ficha(
        chave,
        Wrap(spacing: 5, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: [...partes, ..._tirar(chave, () => por(copiarJson(_vazio[cabe])))]),
        fundo,
        abrir,
        margem: EdgeInsets.symmetric(horizontal: tipo == Cabe.logico ? 13 : 8, vertical: 3),
        forma: tipo,
      ),
      cabe,
      v,
      dono,
      por,
      chave: chave,
      solta: () => _valor('solta', copiarJson(v), 0, cabe, (_) {}),
    );
  }

  Widget _listaNoEncaixe(String chave, Object? n, int nivel, Object? dono, void Function(Object?) por) {
    final v = '${n ?? ''}';
    return _encaixe(
      _ficha(chave, _escolha(v.isEmpty ? 'lista?' : v, icone: Icons.format_list_bulleted), _tema.tom(Cabe.lista, nivel), (c) {
        if (!_usarArmada(Cabe.lista, n, dono, por)) _editarLista(c, n, por);
      }, forma: Cabe.lista),
      Cabe.lista,
      n,
      dono,
      por,
      chave: chave,
    );
  }

  Widget _campo(Bloco b, String k, Campo c, String cat, String chave) {
    final v = b[k], neutro = _tema.neutro(cat), letra = _tema.letra(cat);
    void por(Object? x) => _mudar(() => b[k] = x);
    switch (c.tipo) {
      case Tipo.valor || Tipo.cond:
        return _valor(chave, v, 0, cabeEm(c)!, por);
      case Tipo.opcao:
        return _opcoes(chave, v, c.opcoes, neutro, por);
      case Tipo.objeto:
        return _objeto(chave, v, 0, por);
      case Tipo.guarda:
        final m = v as Map, n = '${m['n']}';
        return _ficha(chave, _escolha(n.isEmpty ? 'variável?' : n, icone: _iconeVar(m['onde'])), _tema.tom(Cabe.objeto, 0),
            (x) => _escolher(x, [('Variáveis de objeto', _guardados((g) => por({'onde': g['onde'], 'n': g['n']})))]), forma: Cabe.objeto);
      case Tipo.nome:
        if (c.fonte == 'lista') return _listaNoEncaixe(chave, v, 0, b, por);
        final vazio = '$v'.isEmpty;
        final falta = b['t'] == 'tocar' || b['t'] == 'camada' ? c.rotulo : b['t'] == 'tile_celula' && c.fonte == 'mapa' ? 'este mapa' : (c.fonte == 'quem' ? (b['t'] == 'clicado' ? 'este objeto' : 'qualquer um') : '${c.rotulo}?');
        return _ficha(chave, _escolha(vazio ? falta : nomesBonitos[v] ?? '$v'), neutro, (x) => _editarNome(x, b, k, c, por));
      case Tipo.variavel:
        final n = '${(v as Map)['n']}';
        return _ficha(chave, _escolha(n.isEmpty ? 'variável?' : n, icone: _iconeVar(v['onde'])), _tema.tom(Cabe.variavel, 0), (x) => _editarVariavel(x, por),
            forma: Cabe.variavel);
      case Tipo.cor:
        final rgb = corDoHex('$v') ?? const [255, 255, 255];
        return _ficha(
          chave,
          Container(
            width: 30,
            height: 16,
            decoration: BoxDecoration(
                color: Color.fromARGB(255, rgb[0], rgb[1], rgb[2]), borderRadius: BorderRadius.circular(4), border: Border.all(color: letraSobre(neutro))),
          ),
          neutro,
          (_) async {
            final n = await showDialog<List<int>>(context: context, builder: (_) => DialogoCor(inicial: rgb));
            if (n != null && mounted) por(hexDaCor(n));
          },
        );
      case Tipo.texto:
        return _ficha(chave, Text('$v'), neutro, (x) => _escolher(x, const [], dica: c.rotulo.isEmpty ? 'Nota' : c.rotulo, inicial: '$v', aoEscrever: por, filtra: false));
      case Tipo.marca:
        final on = v == true;
        return GestureDetector(
          key: ValueKey(chave),
          behavior: HitTestBehavior.opaque,
          onTap: () => por(!on),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(on ? Icons.check_box : Icons.check_box_outline_blank, size: 17, color: letra),
            const SizedBox(width: 4),
            Flexible(child: Text(c.rotulo, style: TextStyle(fontSize: 12.5, color: letra))),
          ]),
        );
    }
  }

  Widget _frase(Bloco b, String chave) {
    final d = definicoes[b['t']]!, letra = _tema.letra(d.categoria);
    _comTirar = identical(b, _sel) && chave != 'solto';
    final partes = <Widget>[
      if (_tema.simbolos) Icon(_simboloBloco[b['t']] ?? _simboloCategoria[d.categoria] ?? Icons.circle, size: 15, color: letra.withValues(alpha: 0.75)),
    ];
    void por(String frase, Campo? Function(String k) campo) => frase.splitMapJoin(RegExp(r'\{(\w+)\}'), onMatch: (m) {
          final k = m.group(1)!;
          partes.add(_campo(b, k, campo(k)!, d.categoria, '$chave.$k'));
          return '';
        }, onNonMatch: (t) {
          if (t.trim().isNotEmpty) {
            partes.add(Text(t.trim(), style: TextStyle(fontSize: 13.5, color: letra, fontWeight: d.evento ? FontWeight.w700 : FontWeight.w500)));
          }
          return '';
        });
    por(d.frase, (k) => d.campos[k]);
    // Parâmetros do "+": só os que a pessoa pediu.
    for (final x in d.extras.entries) {
      if (!b.containsKey(x.key)) continue;
      por(x.value.$1.replaceFirst('{}', '{${x.key}}'), (_) => x.value.$2);
      partes.add(GestureDetector(
        key: ValueKey('$chave.tirar-${x.key}'),
        behavior: HitTestBehavior.opaque,
        onTap: () => _mudar(() => b.remove(x.key)),
        child: Tooltip(message: 'Tirar', child: Icon(Icons.close, size: 14, color: letra.withValues(alpha: 0.7))),
      ));
    }
    final faltam = [for (final x in d.extras.entries) if (!b.containsKey(x.key)) x];
    if (faltam.isNotEmpty && chave != 'solto' && !chave.startsWith('paleta-')) {
      partes.add(_ficha(
        '$chave.mais',
        const Icon(Icons.add, size: 15),
        _tema.neutro(d.categoria),
        (c) => _escolher(c, [
          (
            'Mais parâmetros',
            [
              for (final x in faltam)
                _Item('mais-${x.key}', x.value.$2.tipo == Tipo.marca ? x.value.$2.rotulo : x.value.$1.replaceAll('{}', '…'), Icons.add,
                    () => _mudar(() => b[x.key] = copiarJson(x.value.$2.padrao)))
            ]
          )
        ]),
        margem: const EdgeInsets.symmetric(horizontal: 4, vertical: 3),
      ));
    }
    _comTirar = false;
    return Wrap(spacing: 6, runSpacing: 5, crossAxisAlignment: WrapCrossAlignment.center, children: partes);
  }

  /// Faixa onde o bloco arrastado vai entrar.
  Widget _vao(List<dynamic> l, int i) => ValueListenableBuilder<(List<dynamic>, int)?>(
        valueListenable: _cai,
        builder: (_, c, __) => Container(
          height: 4,
          width: 180,
          decoration: BoxDecoration(
            color: c != null && identical(c.$1, l) && c.$2 == i ? Cores.acento : Colors.transparent,
            borderRadius: BorderRadius.circular(2),
          ),
        ),
      );

  /// Recebe blocos: a metade de cima aponta para [antes]; a de baixo, para [depois].
  Widget _alvo({required (List<dynamic>, int) antes, required (List<dynamic>, int) depois, required Widget child}) => Builder(
        builder: (c) => DragTarget<Bloco>(
          onWillAcceptWithDetails: (d) => !definicoes[d.data['t']]!.evento,
          onMove: (d) {
            final r = c.findRenderObject()! as RenderBox;
            final cima = r.globalToLocal(d.offset).dy < r.size.height / 2;
            _cai.value = cima ? antes : depois;
          },
          onLeave: (_) => _cai.value = null,
          onAcceptWithDetails: (d) => _soltar(d.data),
          builder: (_, __, ___) => child,
        ),
      );

  Widget _lista(List<dynamic> l, String chave) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        for (var i = 0; i < l.length; i++) ...[_vao(l, i), _bloco(l[i] as Bloco, l, i, '$chave.$i')],
        _vao(l, l.length),
        if (l.isEmpty)
          _alvo(
            antes: (l, 0),
            depois: (l, 0),
            child: Padding(
              key: ValueKey('vazio-$chave'),
              padding: const EdgeInsets.fromLTRB(8, 2, 40, 8),
              child: Text('Arraste um bloco para cá', style: TextStyle(fontSize: 12, color: _tema.textoMesa)),
            ),
          ),
      ]);

  Widget _caixa(Bloco b, Widget filho, {bool solto = false}) {
    final d = definicoes[b['t']]!;
    final erro = !solto && _problemas.containsKey(b);
    return Container(
      padding: const EdgeInsets.all(2),
      decoration: BoxDecoration(
        // A borda de escolha fica por fora, para aparecer em qualquer estilo.
        color: erro ? Cores.erro : (!solto && identical(b, _sel) ? Cores.acento : Colors.transparent),
        borderRadius: BorderRadius.circular(10),
      ),
      child: Container(
        padding: const EdgeInsets.only(left: 5),
        decoration: BoxDecoration(color: _tema.cor(d.categoria), borderRadius: BorderRadius.circular(8)),
        child: Container(
          constraints: const BoxConstraints(minHeight: 34),
          padding: const EdgeInsets.fromLTRB(9, 5, 10, 5),
          decoration: BoxDecoration(
            color: _tema.fundo(d.categoria),
            borderRadius: const BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(8)),
          ),
          child: filho,
        ),
      ),
    );
  }

  Widget _arrastavel(Bloco b, Widget filho, {Bloco Function()? novo}) => Draggable<Bloco>(
        data: novo == null ? b : novo(),
        dragAnchorStrategy: pointerDragAnchorStrategy,
        onDragUpdate: _rolarAoArrastar,
        onDragEnd: (_) => _cai.value = null,
        feedback: Transform.translate(
          offset: const Offset(-14, -16),
          child: Material(color: Colors.transparent, child: Opacity(opacity: 0.9, child: _caixa(b, IgnorePointer(child: _frase(b, 'solto')), solto: true))),
        ),
        childWhenDragging: novo == null ? Opacity(opacity: 0.35, child: filho) : filho,
        child: filho,
      );

  Widget _bloco(Bloco b, List<dynamic> pai, int i, String chave) {
    final d = definicoes[b['t']]!;
    final corpo = b['corpo'];
    final cor = _tema.cor(d.categoria);
    final erro = _problemas[b];
    _cabecas[chave] = b;
    final cabeca = _Sobre(chave: chave, sobre: _sobre, child: Builder(
      builder: (c) => GestureDetector(
        key: ValueKey(chave),
        behavior: HitTestBehavior.opaque,
        onTap: () {
          _foco.requestFocus();
          setState(() => _sel = identical(_sel, b) ? null : b);
        },
        onSecondaryTap: () {
          setState(() => _sel = b);
          _escolher(c, [
            ('', [
              _Item('bloco-copiar', 'Copiar  (Ctrl+C)', Icons.content_copy, () => _copiado = copiarJson(b)),
              if (_copiado is Map && (_copiado as Map)['t'] != null)
                _Item('bloco-colar', 'Colar abaixo  (Ctrl+V)', Icons.content_paste, () => _colarBloco(copiarJson(_copiado) as Bloco)),
              _Item('bloco-duplicar', 'Duplicar', Icons.copy, () => _duplicar(b)),
              _Item('bloco-apagar', corpo is List && corpo.isNotEmpty ? 'Apagar com o que tem dentro' : 'Apagar', Icons.delete_outline, () => _apagar(b)),
            ]),
          ]);
        },
        child: _caixa(b, _frase(b, chave)),
      ),
    ));
    Widget lado(Widget filho) => Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.only(left: 8),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: cor, width: _tema.estilo == EstiloBlocos.colorido ? 6 : 3))),
          child: filho,
        );
    Widget rodape(String texto, VoidCallback? acao, String k) => GestureDetector(
          key: ValueKey('$k-$chave'),
          onTap: acao,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: _tema.fundo(d.categoria), borderRadius: BorderRadius.circular(6), border: Border.all(color: cor, width: 1.5)),
            child: Text(texto, style: TextStyle(fontSize: 12, color: _tema.letra(d.categoria))),
          ),
        );
    final cabe = _alvo(
      antes: d.evento ? (corpo as List, 0) : (pai, i),
      depois: corpo is List ? (corpo, 0) : (pai, i + 1),
      child: cabeca,
    );
    final tudo = Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
      cabe,
      if (erro != null)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 2, 8, 2),
          child: Text(erro, style: TextStyle(fontSize: 11.5, color: Cores.erro, fontWeight: FontWeight.w600)),
        ),
      if (corpo is List && !d.evento) ...[
        lado(_lista(corpo, '$chave.corpo')),
        if (b['senao'] is List) ...[
          rodape('senão', null, 'senao'),
          lado(_lista(b['senao'] as List, '$chave.senao')),
        ],
        _alvo(
          antes: (pai, i + 1),
          depois: (pai, i + 1),
          child: !d.senao
              ? Container(width: 120, height: 8, decoration: BoxDecoration(color: cor, borderRadius: const BorderRadius.vertical(bottom: Radius.circular(8))))
              : b['senao'] is List
                  ? rodape('− senão', () => _mudar(() => b.remove('senao')), 'tirar-senao')
                  : rodape('+ senão', () => _mudar(() => b['senao'] = <dynamic>[]), 'por-senao'),
        ),
      ],
      if (d.evento) ...[
        _lista(corpo as List, '$chave.corpo'),
        if (corpo.isNotEmpty) _alvo(antes: (corpo, corpo.length), depois: (corpo, corpo.length), child: const SizedBox(width: 260, height: 26)),
      ],
    ]);
    return _arrastavel(b, tudo);
  }

  // ---------- paleta ----------

  /// As pílulas de um tipo: (id, nome, valor).
  List<(String, String, Object)> _pilulas(Cabe t) => switch (t) {
        Cabe.numero => [
            ('numero', '10', 10),
            for (final o in operacoes.entries.take(4)) ('conta${o.key}', '… ${o.value} …', {'v': 'conta', 'op': o.key, 'a': 1, 'b': 1}),
            ('sorteio', 'sorteio', {'v': 'sorteio', 'a': 1, 'b': 10}),
            for (final a in atributos.entries)
              if (a.value.$3) ('attr-${a.key}', a.value.$1, {'v': 'attr', 'a': a.key, 'o': {'o': 'eu'}}),
            ('ui', 'opacidade do elemento', {'v': 'ui', 'a': 'opaco', 'n': ''}),
            ('distancia', 'distância até', {'v': 'distancia', 'o': {'o': 'perto', 'f': '', 'd': null}}),
            ('mira', 'ângulo da mira', {'v': 'mira'}),
            ('angulo-ate', 'ângulo até', {'v': 'angulo_ate', 'o': {'o': 'perto', 'f': '', 'd': null}}),
            ('contar', 'quantos existem', {'v': 'contar', 'f': ''}),
            ('ruido', 'ruído', _ruido),
            for (final q in doTile.entries) ('do-tile-${q.key}', q.value, {'v': 'do_tile', 'q': q.key}),
            ('tile-em', 'tile em x y', _tileEm),
            ('tamanho', 'itens na lista', {'v': 'lista_tam', 'n': ''}),
            ('arredondar', 'arredondar', {'v': 'fun', 'f': 'round', 'a': 0}),
            ('toque-x', 'x do toque', {'v': 'toque', 'q': 'x'}),
            ('toque-y', 'y do toque', {'v': 'toque', 'q': 'y'}),
            ('controle-x', 'controle ↔', {'v': 'controle', 'q': 'x'}),
            ('controle-y', 'controle ↕', {'v': 'controle', 'q': 'y'}),
          ],
        Cabe.texto => [('texto', '“texto”', 'texto'), ('juntar', 'juntar … e …', {'v': 'juntar', 'a': 'Pontos: ', 'b': 0}), ('abreviar', 'abreviar … (1K)', {'v': 'abreviar', 'a': 1000}), ('traduzir', 'traduzir …', {'v': 'traduzir', 'a': 'texto'}), ('lingua', 'língua do jogo', {'v': 'lingua'}), ('nome-jogador', 'nome do jogador', {'v': 'nome_jogador'})],
        Cabe.logico => [
            ('verdadeiro', 'verdadeiro', true),
            ('falso', 'falso', false),
            ('comparar', _tema.simbolos ? '… > …' : '… maior que …', {'v': 'cmp', 'op': '>', 'a': 0, 'b': 0}),
            ('igual', _tema.simbolos ? '… = …' : '… igual a …', {'v': 'cmp', 'op': '==', 'a': 0, 'b': 0}),
            ('e', '… e …', {'v': 'e_ou', 'op': 'and', 'a': true, 'b': true}),
            ('ou', '… ou …', {'v': 'e_ou', 'op': 'or', 'a': true, 'b': true}),
            ('nao', 'não …', {'v': 'nao', 'a': true}),
            ('existe', '… existe', {'v': 'existe', 'o': {'o': 'perto', 'f': '', 'd': null}}),
            ('tem', 'a lista tem …', {'v': 'lista_tem', 'n': '', 'a': 'chave'}),
            ('tecla', 'tecla … apertada', {'v': 'tecla', 'k': 'espaco'}),
            ('tela', 'tela apertada', {'v': 'tela'}),
            ('ligado', 'luz ligada', {'v': 'ligado', 'p': 'luz', 'o': {'o': 'eu'}}),
            ('celular', 'está no celular', {'v': 'celular'}),
            ('na-app', 'está na app da Veyra', {'v': 'na_app'}),
            ('internet', 'tem internet', {'v': 'internet'}),
            ('tem-save', 'tem jogo salvo', {'v': 'tem_save'}),
            ('acao', 'botão de ação', {'v': 'controle', 'q': 'acao'}),
          ],
        Cabe.objeto => [
            ('eu', 'este objeto', {'o': 'eu'}),
            ('outro', 'objeto do evento', {'o': 'outro'}),
            ('perto', 'o mais perto', {'o': 'perto', 'f': '', 'd': null}),
            ('sorteado', 'um qualquer', {'o': 'sorteado', 'f': ''}),
            ('cada', 'objeto da vez', {'o': 'cada'}),
            for (final o in _ondeVar.keys)
              for (final n in usados(_blocos, 'guarda:$o')) ('guarda-$o-$n', n, {'o': 'var', 'onde': o, 'n': n}),
            for (final n in widget.nomes('objeto').toSet().take(12)) ('objeto-$n', n, {'o': 'nome', 'n': n}),
          ],
        Cabe.variavel => [
            for (final o in _ondeVar.keys)
              for (final n in _nomesVar(o)) ('var-$o-$n', n, {'v': 'var', 'onde': o, 'n': n}),
            ..._doItem,
            _recebido,
          ],
        _ => [
            for (final n in {...widget.nomes('lista'), ...usados(_blocos, 'lista')}) ('lista-$n', n, {'v': 'lista', 'n': n}),
          ],
      };

  static const _doItem = <(String, String, Object)>[
    ('item', 'item atual', {'v': 'item'}),
    ('item-n', 'item … da lista', {'v': 'lista_item', 'n': '', 'i': 1}),
  ];
  static const _recebido = ('param', 'valor recebido', {'v': 'param'});

  Widget _pilulaDaPaleta(Cabe tipo, (String, String, Object) p) {
    final cor = _tema.corPilula(tipo);
    Widget corpo(bool viva) => Container(
          constraints: const BoxConstraints(minHeight: 26),
          padding: EdgeInsets.symmetric(horizontal: tipo == Cabe.logico ? 13 : 10, vertical: 4),
          decoration: formaDaPilula(tipo, cor),
          foregroundDecoration: viva ? BoxDecoration(borderRadius: BorderRadius.circular(9), border: Border.all(color: Cores.texto, width: 2)) : null,
          child: Text(p.$2, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: letraSobre(cor))),
        );
    final escolhida = _armada != null && _armada.toString() == p.$3.toString();
    return _levavel(
      _Pilula(p.$3),
      MouseRegion(
        cursor: SystemMouseCursors.grab,
        child: GestureDetector(key: ValueKey('pilula-${p.$1}'), onTap: () => _armar(escolhida ? null : p.$3), child: corpo(escolhida)),
      ),
      () => corpo(false),
    );
  }

  Widget _grupoPilulas(Iterable<(Cabe, (String, String, Object))> l) =>
      Wrap(spacing: 5, runSpacing: 5, children: [for (final (t, p) in l) _pilulaDaPaleta(t, p)]);

  Widget _subtitulo(String t) => Padding(
        padding: const EdgeInsets.fromLTRB(2, 10, 2, 5),
        child: Text(t, style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      );

  Widget _nota(String t) => Padding(padding: const EdgeInsets.fromLTRB(2, 2, 2, 6), child: Text(t, style: TextStyle(fontSize: 12, color: Cores.fraco)));

  /// As variáveis que existem, por onde valem, e o botão de criar.
  List<Widget> _variaveisDaPaleta() => [
        Align(
          alignment: Alignment.centerLeft,
          child: Botao('+ Nova variável', key: const ValueKey('paleta-nova-variavel'), onPressed: () => _novaVariavel((v) => setState(() {}))),
        ),
        for (final o in _ondeVar.entries)
          if (_nomesVar(o.key).isNotEmpty) ...[
            _subtitulo(o.value),
            Wrap(spacing: 5, runSpacing: 5, children: [
              for (final n in _nomesVar(o.key))
                Builder(
                  builder: (c) => GestureDetector(
                    onSecondaryTap: () => _menuVar(c, o.key, n),
                    child: _pilulaDaPaleta(Cabe.variavel, ('var-${o.key}-$n', n, {'v': 'var', 'onde': o.key, 'n': n})),
                  ),
                ),
            ]),
          ],
        _subtitulo('Blocos'),
      ];

  /// O que vem antes dos blocos de uma categoria: os valores que andam com eles.
  List<Widget> _antes(String cat) => switch (cat) {
        'variaveis' => _variaveisDaPaleta(),
        'listas' => [
            _grupoPilulas([for (final p in _pilulas(Cabe.lista)) (Cabe.lista, p), for (final p in _doItem) (Cabe.variavel, p)]),
            _subtitulo('Blocos'),
          ],
        'meus' => [
            _grupoPilulas([(Cabe.variavel, _recebido)]),
            _subtitulo('Blocos'),
          ],
        _ => const [],
      };

  /// Os quatro blocos que este script mais usa.
  List<String> _maisUsados() {
    final n = <String, int>{};
    void ver(List<dynamic> l) {
      for (final b in l) {
        final t = '${b['t']}';
        if (!definicoes[t]!.evento) n[t] = (n[t] ?? 0) + 1;
        for (final k in const ['corpo', 'senao']) {
          if (b[k] is List) ver(b[k] as List);
        }
      }
    }

    ver(_blocos);
    final l = n.keys.toList()..sort((a, b) => n[b]!.compareTo(n[a]!));
    return {...l, 'se', 'esperar', 'mudar', 'falar'}.take(4).toList();
  }

  Widget _blocoDaPaleta(String tipo, {String chave = 'paleta'}) => Padding(
        padding: const EdgeInsets.only(bottom: 5),
        child: Align(
          alignment: Alignment.centerLeft,
          child: Builder(builder: (_) {
            final b = novoBloco(tipo);
            return _arrastavel(
              b,
              MouseRegion(
                cursor: SystemMouseCursors.grab,
                child: GestureDetector(
                  key: ValueKey('$chave-$tipo'),
                  behavior: HitTestBehavior.opaque,
                  onTap: () => _juntar(tipo),
                  child: _caixa(b, IgnorePointer(child: _frase(b, 'paleta-$tipo')), solto: true),
                ),
              ),
              novo: () => novoBloco(tipo),
            );
          }),
        ),
      );

  static const _curtos = {'mapa': 'Tiles', 'camera': 'Câmera', 'meus': 'Meus blocos'};

  /// Uma linha da coluna de categorias.
  Widget _categoria(String chave, String id, String nome, Widget sinal) {
    final on = _cat == id && _busca.trim().isEmpty;
    return InkWell(
      key: ValueKey(chave),
      hoverColor: Cores.sobre,
      onTap: () => setState(() {
        _cat = id;
        if (_busca.isNotEmpty) _procura.clear();
        _busca = '';
      }),
      child: Container(
        height: 28,
        padding: const EdgeInsets.only(left: 9, right: 4),
        color: on ? Cores.selecao : null,
        child: Row(children: [
          SizedBox(width: 16, child: Center(child: sinal)),
          const SizedBox(width: 7),
          Expanded(
            child: Text(nome, maxLines: 1, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12.5, fontWeight: on ? FontWeight.w700 : FontWeight.w500)),
          ),
        ]),
      ),
    );
  }

  Widget _trilho() {
    Widget titulo(String t) => Padding(padding: const EdgeInsets.fromLTRB(10, 10, 4, 4), child: Text(t, style: TextStyle(fontSize: 11, color: Cores.fraco)));
    Widget deBlocos(MapEntry<String, (String, int)> c) => _categoria('cat-${c.key}', c.key, _curtos[c.key] ?? c.value.$1,
        Container(width: 12, height: 12, decoration: BoxDecoration(color: _tema.cor(c.key), borderRadius: BorderRadius.circular(3))));
    return Container(
      width: 112,
      decoration: BoxDecoration(border: Border(right: BorderSide(color: Cores.linha))),
      child: SingleChildScrollView(
        padding: const EdgeInsets.only(bottom: 12),
        child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          _categoria('cat-usados', 'usados', 'Mais usados', Icon(Icons.star_outline, size: 15, color: Cores.fraco)),
          _categoria('cat-prontos', 'prontos', 'Prontos', Icon(Icons.auto_awesome_mosaic_outlined, size: 15, color: Cores.fraco)),
          titulo('Blocos'),
          for (final c in categorias.entries)
            if (modoCompleto.value || !categoriasRaras.contains(c.key)) deBlocos(c),
          if (!modoCompleto.value) ...[
            LinhaMais('categorias',
                nome: 'Mais',
                margem: const EdgeInsets.only(left: 9),
                aberto: maisAbertos.contains('categorias'),
                aoTocar: () => setState(() {
                      if (!maisAbertos.remove('categorias')) maisAbertos.add('categorias');
                    })),
            for (final c in categorias.entries)
              if (categoriasRaras.contains(c.key) && (maisAbertos.contains('categorias') || _cat == c.key)) deBlocos(c),
          ],
          titulo('Valores'),
          // Variáveis e listas têm a própria categoria de blocos.
          for (final t in coresDasPilulas.entries)
            if (t.key != Cabe.variavel && t.key != Cabe.lista)
              _categoria('tipo-${t.key.name}', 'tipo-${t.key.name}', t.value.$1,
                  Container(width: 15, height: 10, decoration: formaDaPilula(t.key == Cabe.logico ? Cabe.texto : t.key, _tema.corPilula(t.key)))),
        ]),
      ),
    );
  }

  List<Widget> _achados(String t) {
    bool serve(MapEntry<String, Definicao> e) => [
          e.value.frase,
          for (final x in e.value.extras.values) x.$1,
          for (final c in e.value.campos.values) ...c.opcoes.values,
          categorias[e.value.categoria]!.$1,
        ].join(' ').replaceAll(RegExp(r'\{\w*\}'), '').toLowerCase().contains(t);
    final blocos = [for (final e in definicoes.entries) if (serve(e)) e.key];
    final pilulas = [
      for (final c in coresDasPilulas.keys)
        for (final p in _pilulas(c))
          if (p.$2.toLowerCase().contains(t)) (c, p),
    ];
    return [
      if (blocos.isEmpty && pilulas.isEmpty) _nota('Nada com esse nome.'),
      if (pilulas.isNotEmpty) ...[_subtitulo('Valores'), _grupoPilulas(pilulas)],
      if (blocos.isNotEmpty) ...[_subtitulo('Blocos'), for (final x in blocos) _blocoDaPaleta(x)],
    ];
  }

  List<Widget> _conteudo() {
    final t = _busca.trim().toLowerCase();
    if (t.isNotEmpty) return _achados(t);
    if (_cat == 'usados') return [for (final x in _maisUsados()) _blocoDaPaleta(x, chave: 'usado')];
    if (_cat == 'prontos') {
      return [
        _nota('Entram inteiros no fim da mesa. Depois é só mudar.'),
        for (final p in prontos.entries)
          InkWell(
            key: ValueKey('pronto-${p.key}'),
            hoverColor: Cores.sobre,
            borderRadius: BorderRadius.circular(6),
            onTap: () => _juntarPronto(p.value.$2()),
            child: Padding(
              padding: const EdgeInsets.symmetric(horizontal: 4, vertical: 7),
              child: Row(children: [
                Icon(Icons.add, size: 15, color: Cores.fraco),
                const SizedBox(width: 8),
                Expanded(child: Text(p.value.$1, style: const TextStyle(fontSize: 12.5))),
              ]),
            ),
          ),
      ];
    }
    for (final c in coresDasPilulas.keys) {
      if (_cat == 'tipo-${c.name}') return [_nota('Arraste para um encaixe do mesmo tipo.'), _grupoPilulas([for (final p in _pilulas(c)) (c, p)])];
    }
    return [
      ..._antes(_cat),
      Campos('blocos-$_cat', key: ValueKey('blocos-$_cat'), [
        for (final e in definicoes.entries)
          if (e.value.categoria == _cat) blocosRaros.contains(e.key) ? Avancado(_blocoDaPaleta(e.key)) : _blocoDaPaleta(e.key),
      ]),
    ];
  }

  Widget _paleta() => DragTarget<Bloco>(
        onWillAcceptWithDetails: (d) => _naMesa(d.data),
        onAcceptWithDetails: (d) => _apagar(d.data),
        builder: (_, cand, __) => Container(
          width: 356,
          decoration: BoxDecoration(color: Cores.painel, border: Border(right: BorderSide(color: Cores.linha))),
          child: Stack(children: [
            Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Container(
                padding: const EdgeInsets.all(8),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
                child: TextField(
                  key: const ValueKey('busca-bloco'),
                  controller: _procura,
                  style: const TextStyle(fontSize: 13),
                  decoration: decoracaoCampo().copyWith(
                    hintText: 'Procurar bloco ou valor',
                    prefixIcon: Icon(Icons.search, size: 17, color: Cores.fraco),
                    prefixIconConstraints: const BoxConstraints(minWidth: 32),
                  ),
                  onChanged: (x) => setState(() => _busca = x),
                ),
              ),
              Expanded(
                child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  _trilho(),
                  Expanded(
                    child: SingleChildScrollView(
                      // Cada categoria começa do alto.
                      key: ValueKey('coluna-$_cat'),
                      padding: const EdgeInsets.fromLTRB(8, 8, 8, 16),
                      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: _conteudo()),
                    ),
                  ),
                ]),
              ),
              if (_armada != null)
                Container(
                  padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 7),
                  color: Cores.selecao,
                  child: Text('Toque num encaixe aceso para pôr o valor.', style: TextStyle(fontSize: 12, color: Cores.acento)),
                ),
            ]),
            if (cand.isNotEmpty)
              Positioned.fill(
                child: Container(
                  color: Cores.painel.withValues(alpha: 0.9),
                  alignment: Alignment.center,
                  child: Column(mainAxisSize: MainAxisSize.min, children: [
                    Icon(Icons.delete_outline, size: 34, color: Cores.erro),
                    const SizedBox(height: 6),
                    const Text('Soltar aqui apaga', style: TextStyle(fontSize: 13)),
                  ]),
                ),
              ),
          ]),
        ),
      );

  Widget _barra() {
    final s = _sel, n = _problemas.length;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: Cores.painel, border: Border(bottom: BorderSide(color: Cores.linha))),
      child: Row(children: [
        BotaoIcone(Icons.view_sidebar_outlined,
            key: const ValueKey('blocos-paleta'),
            dica: _semPaleta ? 'Mostrar a paleta' : 'Esconder a paleta',
            ativo: !_semPaleta,
            onPressed: () => setState(() => _semPaleta = !_semPaleta)),
        const SizedBox(width: 8),
        BotaoIcone(Icons.undo, key: const ValueKey('blocos-desfazer'), dica: 'Desfazer (Ctrl+Z)', onPressed: widget.script.desfazer.isEmpty ? null : _desfazer),
        BotaoIcone(Icons.redo, dica: 'Refazer (Ctrl+Y)', onPressed: widget.script.refazer.isEmpty ? null : _refazer),
        const SizedBox(width: 8),
        BotaoIcone(Icons.copy, key: const ValueKey('blocos-duplicar'), dica: 'Duplicar o bloco (Ctrl+D)', onPressed: s == null ? null : () => _duplicar(s)),
        BotaoIcone(Icons.delete_outline, key: const ValueKey('blocos-apagar'), dica: 'Apagar o bloco (Delete)', onPressed: s == null ? null : () => _apagar(s)),
        const SizedBox(width: 10),
        Expanded(
          child: n == 0
              ? const SizedBox()
              : Text(n == 1 ? '1 bloco precisa de atenção' : '$n blocos precisam de atenção',
                  key: const ValueKey('blocos-problemas'), overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 12, color: Cores.erro)),
        ),
        BotaoIcone(Icons.save_outlined, key: const ValueKey('blocos-salvar'), dica: 'Salvar (Ctrl+S)', onPressed: widget.script.alterado ? widget.aoSalvar : null),
        PopupMenuButton<String>(
          key: const ValueKey('blocos-menu'),
          tooltip: 'Mais',
          color: Cores.painel,
          icon: Icon(Icons.more_horiz, size: 18, color: Cores.texto),
          padding: EdgeInsets.zero,
          onSelected: (x) => switch (x) {
            'ver' => _verLua(),
            'exportar' => _exportar(),
            _ => showDialog<void>(context: context, builder: (_) => const DialogoBlocos()),
          },
          itemBuilder: (_) => const [
            PopupMenuItem(value: 'aparencia', height: 36, child: Text('Aparência dos blocos…', style: TextStyle(fontSize: 13))),
            PopupMenuItem(value: 'ver', height: 36, child: Text('Ver em Lua', style: TextStyle(fontSize: 13))),
            PopupMenuItem(value: 'exportar', height: 36, child: Text('Exportar para Lua…', style: TextStyle(fontSize: 13))),
          ],
        ),
      ]),
    );
  }

  Future<void> _verLua() => showDialog<void>(
        context: context,
        builder: (c) => Dialog(
          backgroundColor: Cores.painel,
          shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
          child: Container(
            width: 640,
            height: 460,
            padding: const EdgeInsets.all(14),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Row(children: [
                const Expanded(child: Text('Estes blocos em Lua', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
                BotaoIcone(Icons.copy, dica: 'Copiar', onPressed: () => Clipboard.setData(ClipboardData(text: soLua(_blocos)))),
                BotaoIcone(Icons.close, dica: 'Fechar', onPressed: () => Navigator.of(c).pop()),
              ]),
              const SizedBox(height: 8),
              Expanded(
                child: Container(
                  padding: const EdgeInsets.all(10),
                  color: Cores.campo,
                  child: SingleChildScrollView(child: SelectableText(soLua(_blocos), key: const ValueKey('lua-dos-blocos'), style: mono(12))),
                ),
              ),
            ]),
          ),
        ),
      );

  Future<void> _exportar() async {
    final ok = await showDialog<bool>(
      context: context,
      builder: (c) => AlertDialog(
        backgroundColor: Cores.painel,
        title: const Text('Exportar para Lua', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
        content: const Text('Este script vira só código. Depois de salvar, ele não volta a ser blocos.', style: TextStyle(fontSize: 13)),
        actions: [
          Botao('Cancelar', onPressed: () => Navigator.of(c).pop(false)),
          Botao('Exportar', destaque: true, onPressed: () => Navigator.of(c).pop(true)),
        ],
      ),
    );
    if (ok != true || !mounted) return;
    widget.script.controle.text = soLua(_blocos);
    widget.script.blocos = null;
    widget.aoVirarLua();
  }

  @override
  Widget build(BuildContext context) {
    _lugares.clear();
    _cabecas.clear();
    return _tela();
  }

  Widget _tela() => Focus(
        focusNode: _foco,
        autofocus: true,
        onKeyEvent: _tecla,
        child: Material(
          color: _tema.mesa,
          child: Column(children: [
            _barra(),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                if (!_semPaleta) _paleta(),
                Expanded(
                  child: DragTarget<Bloco>(
                    key: _mesa,
                    onAcceptWithDetails: (d) => _soltar(d.data),
                    builder: (_, __, ___) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _foco.requestFocus();
                        if (_armada != null) _armar(null);
                        if (_sel != null) setState(() => _sel = null);
                      },
                      child: SizedBox.expand(
                        child: SingleChildScrollView(
                          controller: _rolagem,
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (_blocos.isEmpty) Text('Comece por um bloco de Quando, ou por um script pronto.', style: TextStyle(fontSize: 13, color: _tema.textoMesa)),
                            for (var i = 0; i < _blocos.length; i++)
                              Padding(padding: const EdgeInsets.only(bottom: 16), child: _bloco(_blocos[i], _blocos, i, 'b$i')),
                          ]),
                        ),
                      ),
                    ),
                  ),
                ),
              ]),
            ),
          ]),
        ),
      );
}

/// Coloca a janelinha embaixo do campo, ou em cima quando não cabe.
class _Perto extends SingleChildLayoutDelegate {
  const _Perto(this.campo);
  final Rect campo;
  @override
  BoxConstraints getConstraintsForChild(BoxConstraints c) => BoxConstraints(maxWidth: 290, maxHeight: (c.maxHeight * 0.6).clamp(120.0, 380.0));
  @override
  Offset getPositionForChild(Size tela, Size s) {
    final x = campo.left.clamp(8.0, (tela.width - s.width - 8).clamp(8.0, double.infinity)).toDouble();
    final embaixo = campo.bottom + 4;
    final y = embaixo + s.height + 8 <= tela.height ? embaixo : (campo.top - s.height - 4).clamp(8.0, double.infinity).toDouble();
    return Offset(x, y);
  }

  @override
  bool shouldRelayout(_Perto antes) => antes.campo != campo;
}

class _Janelinha extends StatefulWidget {
  const _Janelinha({required this.itens, required this.dica, required this.inicial, required this.aoEscrever, required this.filtra, this.criar});
  final List<(String, List<_Item>)> itens;
  final String dica, inicial;
  final void Function(String)? aoEscrever;
  final bool filtra;

  /// Itens feitos do que está escrito (criar com esse nome).
  final List<_Item> Function(String)? criar;
  @override
  State<_Janelinha> createState() => _JanelinhaState();
}

class _JanelinhaState extends State<_Janelinha> {
  late final TextEditingController _c = TextEditingController(text: widget.inicial)
    ..selection = TextSelection(baseOffset: 0, extentOffset: widget.inicial.length);
  bool _mexeu = false;

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _aceitar() {
    Navigator.of(context).pop();
    widget.aoEscrever?.call(_c.text);
  }

  @override
  Widget build(BuildContext context) {
    final t = _mexeu && widget.filtra ? _c.text.trim().toLowerCase() : '';
    // Número digitado não é busca.
    final busca = lerDigitado(t) is num ? '' : t;
    final itens = [
      for (final (titulo, l) in widget.itens) (titulo, [for (final i in l) if (i.texto.toLowerCase().contains(busca)) i])
    ].where((x) => x.$2.isNotEmpty).toList();
    final criar = _mexeu ? widget.criar?.call(_c.text) ?? const <_Item>[] : const <_Item>[];
    if (criar.isNotEmpty) itens.insert(0, ('Variável nova', criar));
    return Material(
      color: Cores.painel,
      elevation: 10,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(10), side: BorderSide(color: Cores.linha)),
      clipBehavior: Clip.antiAlias,
      child: IntrinsicWidth(
        child: ConstrainedBox(
          constraints: const BoxConstraints(minWidth: 190),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            if (widget.aoEscrever != null)
              Padding(
                padding: const EdgeInsets.all(6),
                child: Row(children: [
                  Expanded(
                    child: TextField(
                      key: const ValueKey('campo-bloco'),
                      controller: _c,
                      autofocus: true,
                      style: const TextStyle(fontSize: 13),
                      decoration: decoracaoCampo().copyWith(hintText: widget.dica),
                      onChanged: (_) => setState(() => _mexeu = true),
                      onSubmitted: (_) => _aceitar(),
                    ),
                  ),
                  const SizedBox(width: 4),
                  BotaoIcone(Icons.check, key: const ValueKey('campo-bloco-ok'), dica: 'Usar (Enter)', onPressed: _aceitar),
                ]),
              ),
            if (itens.isNotEmpty)
              Flexible(
                child: SingleChildScrollView(
                  padding: const EdgeInsets.only(bottom: 6),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                    for (final (titulo, l) in itens) ...[
                      if (titulo.isNotEmpty)
                        Padding(
                          padding: const EdgeInsets.fromLTRB(12, 8, 12, 2),
                          child: Text(titulo, style: TextStyle(fontSize: 11, color: Cores.fraco)),
                        ),
                      for (final i in l)
                        InkWell(
                          key: ValueKey('item-${i.id}'),
                          hoverColor: Cores.sobre,
                          onTap: () {
                            Navigator.of(context).pop();
                            i.acao();
                          },
                          child: Padding(
                            padding: const EdgeInsets.symmetric(horizontal: 12, vertical: 6),
                            child: Row(children: [
                              Icon(i.icone, size: 15, color: Cores.fraco),
                              const SizedBox(width: 8),
                              Expanded(child: Text(i.texto, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                            ]),
                          ),
                        ),
                    ],
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }
}

class _DialogoVariavel extends StatefulWidget {
  const _DialogoVariavel({this.objeto = false});

  /// Guarda um objeto do mapa, e não um número ou texto.
  final bool objeto;
  @override
  State<_DialogoVariavel> createState() => _DialogoVariavelState();
}

class _DialogoVariavelState extends State<_DialogoVariavel> {
  final TextEditingController _c = TextEditingController();
  String _onde = 'objeto';
  static const _ajudaObjeto = {
    'jogo': 'Todos os scripts veem o mesmo objeto. Esvazia ao trocar de cena.',
    'objeto': 'Cada cópia guarda o seu. Ex.: o alvo de cada inimigo.',
    'local': 'Só enquanto este evento roda. Ex.: a cópia que acabou de nascer.',
  };
  static const _ajuda = {
    'objeto': 'Só este script usa, e o valor fica guardado entre os eventos. Cada cópia do objeto tem a sua. Ex.: cliques, vida do inimigo.',
    'jogo': 'Todos os scripts e a interface veem. Ex.: pontos.',
    'local': 'Some quando o evento termina e começa do zero na próxima vez. Ex.: uma conta no meio do caminho.',
  };

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    final n = _c.text.trim();
    if (n.isNotEmpty) Navigator.of(context).pop({'v': 'var', 'onde': _onde, 'n': n});
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 380,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Text(widget.objeto ? 'Nova variável de objeto' : 'Nova variável', style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
            const SizedBox(height: 10),
            TextField(
              key: const ValueKey('nome-variavel'),
              controller: _c,
              autofocus: true,
              style: const TextStyle(fontSize: 13),
              decoration: decoracaoCampo().copyWith(hintText: 'Nome'),
              onSubmitted: (_) => _ok(),
            ),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final o in const {'objeto': 'Deste script', 'jogo': 'Do jogo', 'local': 'Local (só neste evento)'}.entries)
                Botao(o.value, key: ValueKey('onde-${o.key}'), ativo: _onde == o.key, onPressed: () => setState(() => _onde = o.key)),
            ]),
            const SizedBox(height: 6),
            Text(widget.objeto ? _ajudaObjeto[_onde]! : _ajuda[_onde]!, style: TextStyle(fontSize: 12, color: Cores.fraco)),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 8),
              Botao('Criar', key: const ValueKey('criar-variavel'), destaque: true, onPressed: _ok),
            ]),
          ]),
        ),
      );
}
