// Editor de programação visual: paleta à esquerda, scripts à direita. O que cada bloco é e o Lua que ele vira estão em
// `blocos.dart`; aqui só se desenha, arrasta e edita.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'blocos.dart';
import 'codigo.dart';
import 'cor.dart';
import 'interface.dart';
import 'tema.dart';

const _escuro = Color(0xFF14171D);
const _teclas = ['espaco', 'enter', 'esquerda', 'direita', 'cima', 'baixo', 'W', 'A', 'S', 'D', 'E', 'F', 'Q', '1', '2', '3'];

Color corDaCategoria(String c) => Color(categorias[c]!.$2);

/// Tom do encaixe pelo nível: claro, médio, claro… Uma conta dentro de outra nunca some no fundo.
Color tomDoNivel(Color cor, int nivel) => Color.lerp(cor, Colors.white, nivel.isEven ? 0.84 : 0.42)!;

String numeroCurto(num n) => numeroLua(n).replaceFirst('.', ',');

/// Número (aceita vírgula) ou o próprio texto.
Object lerDigitado(String t) => num.tryParse(t.trim().replaceFirst(',', '.')) ?? t;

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
    this.aoCriarLista,
  });
  final ScriptAberto script;
  final VoidCallback aoMudar, aoSalvar;

  /// O dono troca este editor pelo de código.
  final VoidCallback aoVirarLua;

  /// Nomes do jogo por fonte: `variavel`, `objeto`, `botao`, `interface`, `som`, `cena`, `lista`, `particulas`…
  final List<String> Function(String fonte) nomes;
  final void Function(String nome) aoCriarVariavel;
  final void Function(String nome)? aoCriarLista;
  @override
  State<EditorBlocos> createState() => _EditorBlocosState();
}

class _EditorBlocosState extends State<EditorBlocos> {
  final ScrollController _rolagem = ScrollController();
  final FocusNode _foco = FocusNode();
  final GlobalKey _mesa = GlobalKey();

  /// Onde o bloco arrastado vai cair: lista e posição.
  final ValueNotifier<(List<dynamic>, int)?> _cai = ValueNotifier(null);
  String _cat = 'quando', _busca = '';
  Bloco? _sel;
  Map<Bloco, String> _problemas = const {};

  List<Bloco> get _blocos => widget.script.blocos!;

  @override
  void initState() {
    super.initState();
    _problemas = gerarLua(_blocos).problemas;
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

  @override
  void dispose() {
    _rolagem.dispose();
    _foco.dispose();
    _cai.dispose();
    super.dispose();
  }

  // ---------- mudanças ----------

  void _mudar(VoidCallback f) {
    final s = widget.script;
    s.desfazer.add(s.controle.text);
    if (s.desfazer.length > 100) s.desfazer.removeAt(0);
    s.refazer.clear();
    f();
    _gravar();
  }

  void _gravar() {
    widget.script.controle.text = gravarBlocos(_blocos);
    setState(() => _problemas = gerarLua(_blocos).problemas);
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
    final k = e.logicalKey, s = _sel;
    if (ctrl && k == LogicalKeyboardKey.keyZ) {
      HardwareKeyboard.instance.isShiftPressed ? _refazer() : _desfazer();
    } else if (ctrl && k == LogicalKeyboardKey.keyY) {
      _refazer();
    } else if (ctrl && k == LogicalKeyboardKey.keyS) {
      widget.aoSalvar();
    } else if (ctrl && k == LogicalKeyboardKey.keyD && s != null) {
      _duplicar(s);
    } else if ((k == LogicalKeyboardKey.delete || k == LogicalKeyboardKey.backspace) && s != null) {
      _apagar(s);
    } else {
      return KeyEventResult.ignored;
    }
    return KeyEventResult.handled;
  }

  // ---------- janelinhas dos campos ----------

  /// Abre [itens] perto do campo tocado. Com [aoEscrever], um campo de texto em cima: filtra a lista e o Enter aceita.
  Future<void> _escolher(BuildContext campo, List<(String, List<_Item>)> itens,
      {String dica = '', String inicial = '', void Function(String)? aoEscrever, bool filtra = true}) async {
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
        child: _Janelinha(itens: itens, dica: dica, inicial: inicial, aoEscrever: aoEscrever, filtra: filtra),
      ),
    );
    if (mounted) _foco.requestFocus();
  }

  List<_Item> _variaveis(String onde, void Function(Bloco) por) {
    final l = {if (onde == 'jogo') ...widget.nomes('variavel'), ...usados(_blocos, onde)}.toList();
    return [for (final n in l) _Item('var-$onde-$n', n, _iconeVar(onde), () => por({'v': 'var', 'onde': onde, 'n': n}))];
  }

  static IconData _iconeVar(Object? onde) =>
      const {'objeto': Icons.category_outlined, 'local': Icons.push_pin_outlined}[onde] ?? Icons.public;
  static const _ondeVar = {'jogo': 'Do jogo inteiro', 'objeto': 'Só deste objeto', 'local': 'Local, só neste evento'};

  Future<void> _novaVariavel(void Function(Bloco) por) async {
    final r = await showDialog<Bloco>(context: context, builder: (_) => const _DialogoVariavel());
    if (r == null || !mounted) return;
    if (r['onde'] == 'jogo') widget.aoCriarVariavel('${r['n']}');
    por(r);
  }

  void _editarVariavel(BuildContext c, void Function(Bloco) por) => _escolher(c, [
        ('', [_Item('nova-variavel', 'Nova variável…', Icons.add, () => _novaVariavel(por))]),
        for (final o in _ondeVar.entries) (o.value, _variaveis(o.key, por)),
      ]);

  void _editarValor(BuildContext c, Object? agora, bool cond, void Function(Object?) por) {
    final simples = agora is! Map;
    final Object guardado = agora ?? 0;
    // O que já estava no encaixe vira a primeira parte da conta nova.
    _Item no(String id, String texto, IconData i, Object? Function() f) => _Item(id, texto, i, () => por(f()));
    Bloco cmp() => {'v': 'cmp', 'op': '>', 'a': cond ? 0 : guardado, 'b': 0};
    final logica = [
      no('comparar', '… maior que …', Icons.compare_arrows, cmp),
      no('e', '… e …', Icons.join_inner, () => {'v': 'e_ou', 'op': 'and', 'a': cond ? guardado : cmp(), 'b': copiarJson(cmp())}),
      no('ou', '… ou …', Icons.join_full, () => {'v': 'e_ou', 'op': 'or', 'a': cond ? guardado : cmp(), 'b': copiarJson(cmp())}),
      no('nao', 'não …', Icons.block, () => {'v': 'nao', 'a': cond ? guardado : true}),
      no('verdadeiro', 'verdadeiro', Icons.check, () => true),
      no('falso', 'falso', Icons.close, () => false),
      no('lista-tem', 'a lista tem …', Icons.checklist, () => {'v': 'lista_tem', 'n': '', 'a': cond ? 'chave' : guardado}),
      no('acao', 'botão de ação apertado', Icons.gamepad_outlined, () => {'v': 'controle', 'q': 'acao'}),
    ];
    _escolher(
      c,
      [
        if (!simples && agora['a'] != null && agora['v'] != 'attr')
          ('', [no('tirar-conta', 'Tirar esta conta', Icons.undo, () => agora['a'])]),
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
            no('distancia', 'distância até um objeto', Icons.straighten, () => {'v': 'distancia', 'o': {'o': 'nome', 'n': ''}}),
          ]),
          ('Listas', [
            no('lista-item', 'item … da lista', Icons.format_list_numbered, () => {'v': 'lista_item', 'n': '', 'i': 1}),
            no('lista-tam', 'quantos itens tem a lista', Icons.tag, () => {'v': 'lista_tam', 'n': ''}),
            no('item', 'item atual (em "para cada item")', Icons.loop, () => {'v': 'item'}),
          ]),
          ('Texto e controle', [
            no('juntar', 'juntar … e …', Icons.text_fields, () => {'v': 'juntar', 'a': guardado, 'b': ''}),
            no('controle-x', 'controle para os lados (−1 a 1)', Icons.gamepad_outlined, () => {'v': 'controle', 'q': 'x'}),
            no('controle-y', 'controle para cima e baixo', Icons.gamepad_outlined, () => {'v': 'controle', 'q': 'y'}),
            no('param', 'valor recebido (em Meu bloco)', Icons.input, () => {'v': 'param'}),
          ]),
          ('Condição', logica),
        ],
      ],
      dica: cond ? 'Procurar' : 'Número ou texto',
      inicial: simples && !cond ? (agora is num ? numeroCurto(agora) : (agora is String ? agora : '')) : '',
      aoEscrever: cond ? null : (t) => por(lerDigitado(t)),
    );
  }

  void _editarObjeto(BuildContext c, void Function(Bloco) por) => _escolher(
        c,
        [
          ('', [
            _Item('obj-eu', 'este objeto', Icons.my_location, () => por({'o': 'eu'})),
            _Item('obj-outro', 'o que encostou', Icons.compress, () => por({'o': 'outro'})),
          ]),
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
    if (campo.fonte == 'lista') return _editarLista(c, b[k], por);
    final definindo = b['t'] == 'definir';
    final l = switch (campo.fonte) {
      'tecla' => _teclas,
      'aviso' || 'bloco' => usados(_blocos, campo.fonte).toList(),
      final f => widget.nomes(f).toSet().toList(),
    };
    void aceitar(String t) {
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
        if (b['t'] == 'tocar') ('', [_Item('nome-', 'qualquer um', Icons.all_inclusive, () => por(''))]),
        if (!definindo) ('', [for (final n in l) _Item('nome-$n', n, Icons.label_outline, () => por(n))]),
      ],
      dica: campo.rotulo,
      inicial: '${b[k] ?? ''}',
      aoEscrever: aceitar,
      filtra: false,
    );
  }

  // ---------- desenho ----------

  Widget _ficha(String chave, Widget filho, Color fundo, void Function(BuildContext) aoTocar, {EdgeInsets? margem}) => Builder(
        builder: (c) => MouseRegion(
          cursor: SystemMouseCursors.click,
          child: GestureDetector(
            key: ValueKey(chave),
            behavior: HitTestBehavior.opaque,
            onTap: () => aoTocar(c),
            child: Container(
              constraints: const BoxConstraints(minHeight: 24, minWidth: 28),
              padding: margem ?? const EdgeInsets.symmetric(horizontal: 8, vertical: 3),
              decoration: BoxDecoration(color: fundo, borderRadius: BorderRadius.circular(6)),
              child: Center(
                widthFactor: 1,
                heightFactor: 1,
                child: DefaultTextStyle.merge(style: const TextStyle(color: _escuro, fontSize: 13), child: filho),
              ),
            ),
          ),
        ),
      );

  Widget _escolha(String texto, {IconData? icone}) => Row(mainAxisSize: MainAxisSize.min, children: [
        if (icone != null) ...[Icon(icone, size: 13, color: _escuro), const SizedBox(width: 4)],
        Flexible(child: Text(texto, overflow: TextOverflow.ellipsis)),
        const Icon(Icons.arrow_drop_down, size: 16, color: _escuro),
      ]);

  Widget _opcoes(String chave, Object? agora, Map<String, String> l, Color fundo, void Function(String) por) => _ficha(
        chave,
        _escolha(l['$agora'] ?? '$agora'),
        fundo,
        (c) => _escolher(c, [
          ('', [for (final o in l.entries) _Item('op-${o.key}', o.value, o.key == agora ? Icons.check : Icons.remove, () => por(o.key))]),
        ]),
      );

  Widget _objeto(String chave, Object? v, Color fundo, void Function(Bloco) por) {
    final m = v is Map ? v : const {'o': 'eu'};
    final n = '${m['n'] ?? ''}';
    final texto = switch (m['o']) {
      'outro' => 'o que encostou',
      'filho' => 'filho $n',
      'nome' => n.isEmpty ? 'objeto?' : n,
      _ => 'este objeto',
    };
    return _ficha(chave, _escolha(texto, icone: Icons.category_outlined), fundo, (c) => _editarObjeto(c, por));
  }

  /// Um encaixe. Contas desenham os encaixes delas por dentro, um nível abaixo.
  Widget _valor(String chave, Object? v, Color cor, int nivel, bool cond, void Function(Object?) por) {
    final fundo = tomDoNivel(cor, nivel);
    void abrir(BuildContext c) => _editarValor(c, v, cond, por);
    if (v is! Map) {
      final t = v is num ? numeroCurto(v) : (v is bool ? (v ? 'verdadeiro' : 'falso') : '“$v”');
      return _ficha(chave, Text(t), fundo, abrir);
    }
    void parte(String k, Object? x) => _mudar(() => v[k] = x);
    Widget dentro(String k, {bool cond = false}) => _valor('$chave.$k', v[k], cor, nivel + 1, cond, (x) => parte(k, x));
    Widget op(String k, Map<String, String> l) => _opcoes('$chave.$k', v[k], l, tomDoNivel(cor, nivel + 1), (x) => parte(k, x));
    Widget t(String s) => Text(s);
    Widget lista() => _ficha('$chave.n', _escolha('${v['n']}'.isEmpty ? 'lista?' : '${v['n']}', icone: Icons.format_list_bulleted),
        tomDoNivel(cor, nivel + 1), (c) => _editarLista(c, v['n'], (x) => parte('n', x)));
    final partes = switch (v['v']) {
      'var' => [Icon(_iconeVar(v['onde']), size: 13, color: _escuro), t('${v['n']}'.isEmpty ? 'variável?' : '${v['n']}')],
      'attr' => [op('a', {for (final a in atributos.entries) if (a.value.$3) a.key: a.value.$1}), t('de'), _objeto('$chave.o', v['o'], tomDoNivel(cor, nivel + 1), (x) => parte('o', x))],
      'param' => [const Icon(Icons.input, size: 13, color: _escuro), t('valor recebido')],
      'conta' => [dentro('a'), op('op', operacoes), dentro('b')],
      'cmp' => [dentro('a'), op('op', comparacoes), dentro('b')],
      'e_ou' => [dentro('a', cond: true), op('op', const {'and': 'e', 'or': 'ou'}), dentro('b', cond: true)],
      'nao' => [t('não'), dentro('a', cond: true)],
      'fun' => [op('f', funcoes), dentro('a')],
      'sorteio' => [t('sorteio de'), dentro('a'), t('a'), dentro('b')],
      'juntar' => [t('juntar'), dentro('a'), t('e'), dentro('b')],
      'distancia' => [t('distância até'), _objeto('$chave.o', v['o'], tomDoNivel(cor, nivel + 1), (x) => parte('o', x))],
      'item' => [const Icon(Icons.loop, size: 13, color: _escuro), t('item atual')],
      'lista_item' => [t('item'), dentro('i'), t('de'), lista()],
      'lista_tam' => [t('quantos itens em'), lista()],
      'lista_tem' => [lista(), t('tem'), dentro('a')],
      'controle' => [t(const {'x': 'controle ↔', 'y': 'controle ↕', 'acao': 'botão de ação'}['${v['q']}'] ?? '')],
      _ => [t('?')],
    };
    return _ficha(
      chave,
      Wrap(spacing: 5, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: partes),
      fundo,
      abrir,
      margem: const EdgeInsets.symmetric(horizontal: 6, vertical: 3),
    );
  }

  Widget _campo(Bloco b, String k, Campo c, Color cor, String chave) {
    final v = b[k], claro = tomDoNivel(cor, 0);
    void por(Object? x) => _mudar(() => b[k] = x);
    switch (c.tipo) {
      case Tipo.valor || Tipo.cond:
        return _valor(chave, v, cor, 0, c.tipo == Tipo.cond, por);
      case Tipo.opcao:
        return _opcoes(chave, v, c.opcoes, claro, por);
      case Tipo.objeto:
        return _objeto(chave, v, claro, por);
      case Tipo.nome:
        final vazio = '$v'.isEmpty;
        return _ficha(chave, _escolha(vazio ? (b['t'] == 'tocar' ? c.rotulo : '${c.rotulo}?') : '$v'), claro, (x) => _editarNome(x, b, k, c, por));
      case Tipo.variavel:
        final n = '${(v as Map)['n']}';
        return _ficha(chave, _escolha(n.isEmpty ? 'variável?' : n, icone: _iconeVar(v['onde'])), claro, (x) => _editarVariavel(x, por));
      case Tipo.cor:
        final rgb = corDoHex('$v') ?? const [255, 255, 255];
        return _ficha(
          chave,
          Container(
            width: 30,
            height: 16,
            decoration: BoxDecoration(color: Color.fromARGB(255, rgb[0], rgb[1], rgb[2]), borderRadius: BorderRadius.circular(4), border: Border.all(color: _escuro)),
          ),
          claro,
          (_) async {
            final n = await showDialog<List<int>>(context: context, builder: (_) => DialogoCor(inicial: rgb));
            if (n != null && mounted) por(hexDaCor(n));
          },
        );
      case Tipo.texto:
        return _ficha(chave, Text('$v'), claro, (x) => _escolher(x, const [], dica: 'Nota', inicial: '$v', aoEscrever: por, filtra: false));
      case Tipo.marca:
        final on = v == true;
        return GestureDetector(
          key: ValueKey(chave),
          behavior: HitTestBehavior.opaque,
          onTap: () => por(!on),
          child: Row(mainAxisSize: MainAxisSize.min, children: [
            Icon(on ? Icons.check_box : Icons.check_box_outline_blank, size: 17, color: Colors.white),
            const SizedBox(width: 4),
            Text(c.rotulo, style: const TextStyle(fontSize: 12.5, color: Colors.white)),
          ]),
        );
    }
  }

  Widget _frase(Bloco b, String chave) {
    final d = definicoes[b['t']]!, cor = corDaCategoria(d.categoria);
    final partes = <Widget>[];
    d.frase.splitMapJoin(RegExp(r'\{(\w+)\}'), onMatch: (m) {
      final k = m.group(1)!;
      partes.add(_campo(b, k, d.campos[k]!, cor, '$chave.$k'));
      return '';
    }, onNonMatch: (t) {
      if (t.trim().isNotEmpty) {
        partes.add(Text(t.trim(), style: TextStyle(fontSize: 13.5, color: Colors.white, fontWeight: d.evento ? FontWeight.w700 : FontWeight.w500)));
      }
      return '';
    });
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
              child: Text('Arraste um bloco para cá', style: TextStyle(fontSize: 12, color: Cores.fraco)),
            ),
          ),
      ]);

  Widget _caixa(Bloco b, Widget filho, {bool solto = false}) {
    final d = definicoes[b['t']]!;
    final erro = !solto && _problemas.containsKey(b);
    return Container(
      constraints: const BoxConstraints(minHeight: 34),
      padding: const EdgeInsets.fromLTRB(10, 5, 10, 5),
      decoration: BoxDecoration(
        color: corDaCategoria(d.categoria),
        borderRadius: d.evento ? const BorderRadius.vertical(top: Radius.circular(14), bottom: Radius.circular(8)) : BorderRadius.circular(8),
        border: Border.all(
          width: 2,
          color: erro ? Cores.erro : (!solto && identical(b, _sel) ? Colors.white : Colors.transparent),
        ),
      ),
      child: filho,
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
    final cor = corDaCategoria(d.categoria);
    final erro = _problemas[b];
    final cabeca = GestureDetector(
      key: ValueKey(chave),
      behavior: HitTestBehavior.opaque,
      onTap: () {
        _foco.requestFocus();
        setState(() => _sel = identical(_sel, b) ? null : b);
      },
      child: _caixa(b, _frase(b, chave)),
    );
    Widget lado(Widget filho) => Container(
          margin: const EdgeInsets.only(left: 6),
          padding: const EdgeInsets.only(left: 8),
          decoration: BoxDecoration(border: Border(left: BorderSide(color: cor, width: 6))),
          child: filho,
        );
    Widget rodape(String texto, VoidCallback? acao, String k) => GestureDetector(
          key: ValueKey('$k-$chave'),
          onTap: acao,
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 3),
            decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(6)),
            child: Text(texto, style: const TextStyle(fontSize: 12, color: Colors.white)),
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

  Widget _paleta() {
    final t = _busca.trim().toLowerCase();
    bool serve(MapEntry<String, Definicao> e) => t.isEmpty
        ? e.value.categoria == _cat
        : '${e.value.frase.replaceAll(RegExp(r'\{\w+\}'), '')} ${categorias[e.value.categoria]!.$1}'.toLowerCase().contains(t);
    final l = definicoes.entries.where(serve).toList();
    return DragTarget<Bloco>(
      onWillAcceptWithDetails: (d) => _naMesa(d.data),
      onAcceptWithDetails: (d) => _apagar(d.data),
      builder: (_, cand, __) => Container(
        width: 270,
        decoration: BoxDecoration(color: Cores.painel, border: Border(right: BorderSide(color: Cores.linha))),
        child: Stack(children: [
          Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Padding(
              padding: const EdgeInsets.all(8),
              child: TextField(
                key: const ValueKey('busca-bloco'),
                style: const TextStyle(fontSize: 13),
                decoration: decoracaoCampo().copyWith(
                  hintText: 'Procurar bloco',
                  prefixIcon: Icon(Icons.search, size: 17, color: Cores.fraco),
                  prefixIconConstraints: const BoxConstraints(minWidth: 32),
                ),
                onChanged: (x) => setState(() => _busca = x),
              ),
            ),
            Padding(
              padding: const EdgeInsets.fromLTRB(8, 0, 8, 8),
              child: Wrap(spacing: 4, runSpacing: 4, children: [
                for (final c in categorias.entries)
                  GestureDetector(
                    key: ValueKey('cat-${c.key}'),
                    onTap: () => setState(() {
                      _cat = c.key;
                      _busca = '';
                    }),
                    child: Container(
                      padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 5),
                      decoration: BoxDecoration(
                        color: t.isEmpty && c.key == _cat ? Color(c.value.$2) : Cores.campo,
                        borderRadius: BorderRadius.circular(6),
                        border: Border.all(color: Color(c.value.$2), width: 1.5),
                      ),
                      child: Text(c.value.$1, style: TextStyle(fontSize: 12, color: t.isEmpty && c.key == _cat ? Colors.white : Cores.texto)),
                    ),
                  ),
              ]),
            ),
            Divider(height: 1, color: Cores.linha),
            Expanded(
              child: ListView(padding: const EdgeInsets.all(8), children: [
                if (l.isEmpty) Text('Nenhum bloco com esse nome.', style: TextStyle(fontSize: 12, color: Cores.fraco)),
                for (final e in l)
                  Padding(
                    padding: const EdgeInsets.only(bottom: 7),
                    child: Align(
                      alignment: Alignment.centerLeft,
                      child: Builder(builder: (_) {
                        final b = novoBloco(e.key);
                        return _arrastavel(
                          b,
                          MouseRegion(
                            cursor: SystemMouseCursors.grab,
                            child: GestureDetector(
                              key: ValueKey('paleta-${e.key}'),
                              behavior: HitTestBehavior.opaque,
                              onTap: () => _juntar(e.key),
                              child: _caixa(b, IgnorePointer(child: _frase(b, 'paleta-${e.key}')), solto: true),
                            ),
                          ),
                          novo: () => novoBloco(e.key),
                        );
                      }),
                    ),
                  ),
              ]),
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
  }

  Widget _barra() {
    final s = _sel, n = _problemas.length;
    return Container(
      height: 36,
      padding: const EdgeInsets.symmetric(horizontal: 8),
      decoration: BoxDecoration(color: Cores.painel, border: Border(bottom: BorderSide(color: Cores.linha))),
      child: Row(children: [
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
          onSelected: (x) => x == 'ver' ? _verLua() : _exportar(),
          itemBuilder: (_) => const [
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
  Widget build(BuildContext context) => Focus(
        focusNode: _foco,
        autofocus: true,
        onKeyEvent: _tecla,
        child: Material(
          color: Cores.viewport,
          child: Column(children: [
            _barra(),
            Expanded(
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                _paleta(),
                Expanded(
                  child: DragTarget<Bloco>(
                    key: _mesa,
                    onAcceptWithDetails: (d) => _soltar(d.data),
                    builder: (_, __, ___) => GestureDetector(
                      behavior: HitTestBehavior.opaque,
                      onTap: () {
                        _foco.requestFocus();
                        if (_sel != null) setState(() => _sel = null);
                      },
                      child: SizedBox.expand(
                        child: SingleChildScrollView(
                          controller: _rolagem,
                          padding: const EdgeInsets.fromLTRB(18, 14, 18, 120),
                          child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                            if (_blocos.isEmpty) Text('Comece por um bloco verde, em Quando.', style: TextStyle(fontSize: 13, color: Cores.fraco)),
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
  const _Janelinha({required this.itens, required this.dica, required this.inicial, required this.aoEscrever, required this.filtra});
  final List<(String, List<_Item>)> itens;
  final String dica, inicial;
  final void Function(String)? aoEscrever;
  final bool filtra;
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
  const _DialogoVariavel();
  @override
  State<_DialogoVariavel> createState() => _DialogoVariavelState();
}

class _DialogoVariavelState extends State<_DialogoVariavel> {
  final TextEditingController _c = TextEditingController();
  String _onde = 'jogo';
  static const _ajuda = {
    'jogo': 'Todos os scripts e a interface veem. Ex.: pontos.',
    'objeto': 'Cada cópia do objeto tem a sua. Ex.: vida do inimigo.',
    'local': 'Só existe enquanto este evento roda. Ex.: contador.',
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
            const Text('Nova variável', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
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
              for (final o in const {'jogo': 'Do jogo', 'objeto': 'Deste objeto', 'local': 'Local'}.entries)
                Botao(o.value, key: ValueKey('onde-${o.key}'), ativo: _onde == o.key, onPressed: () => setState(() => _onde = o.key)),
            ]),
            const SizedBox(height: 6),
            Text(_ajuda[_onde]!, style: TextStyle(fontSize: 12, color: Cores.fraco)),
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
