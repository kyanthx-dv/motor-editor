// Visual do editor: fundo escuro e calmo, cantos levemente arredondados, ícones e um único sinal (âmbar) para
// seleção e ação principal. Sem gradientes.
import 'dart:io';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

/// Uma paleta completa. Os temas são só cores: a forma do editor não muda.
class Paleta {
  const Paleta({
    required this.id,
    required this.nome,
    required this.fundo,
    required this.painel,
    required this.campo,
    required this.viewport,
    required this.linha,
    required this.texto,
    required this.fraco,
    required this.acento,
    required this.sobreAcento,
    required this.grade,
    required this.gradeForte,
    this.erro = const Color(0xFFD9604C),
    this.ok = const Color(0xFF86B06E),
    this.claro = false,
  });
  final String id, nome;
  final Color fundo, painel, campo, viewport, linha, texto, fraco, acento, sobreAcento, grade, gradeForte, erro, ok;
  final bool claro;
}

const paletas = <Paleta>[
  Paleta(
    id: 'ambar', nome: 'Âmbar',
    fundo: Color(0xFF101114), painel: Color(0xFF1A1C21), campo: Color(0xFF121317), viewport: Color(0xFF141519),
    linha: Color(0xFF2C2F37), texto: Color(0xFFE8E9EC), fraco: Color(0xFF9CA1AC), acento: Color(0xFFF2A93B),
    sobreAcento: Color(0xFF1B1306), grade: Color(0xFF1C1E23), gradeForte: Color(0xFF272A31),
  ),
  Paleta(
    id: 'grafite', nome: 'Grafite',
    fundo: Color(0xFF16181D), painel: Color(0xFF1D2027), campo: Color(0xFF121419), viewport: Color(0xFF0C0E12),
    linha: Color(0xFF30343E), texto: Color(0xFFD5D9E2), fraco: Color(0xFF858B99), acento: Color(0xFF6CA8E8),
    sobreAcento: Color(0xFF08131F), grade: Color(0xFF161920), gradeForte: Color(0xFF222631),
  ),
  Paleta(
    id: 'claro', nome: 'Claro', claro: true,
    fundo: Color(0xFFE7E5E0), painel: Color(0xFFF3F1EC), campo: Color(0xFFFFFFFF), viewport: Color(0xFFD9D7D1),
    linha: Color(0xFFC3C0B8), texto: Color(0xFF1F2123), fraco: Color(0xFF66696E), acento: Color(0xFF9A5B00),
    sobreAcento: Color(0xFFFFFFFF), grade: Color(0xFFD0CDC6), gradeForte: Color(0xFFBDBAB2),
    erro: Color(0xFFB23A27), ok: Color(0xFF3F7A2A),
  ),
  Paleta(
    id: 'contraste', nome: 'Alto contraste',
    fundo: Color(0xFF000000), painel: Color(0xFF0A0A0A), campo: Color(0xFF000000), viewport: Color(0xFF000000),
    linha: Color(0xFF7A7A7A), texto: Color(0xFFFFFFFF), fraco: Color(0xFFC4C4C4), acento: Color(0xFFFFD000),
    sobreAcento: Color(0xFF000000), grade: Color(0xFF1C1C1C), gradeForte: Color(0xFF383838),
  ),
];

final ValueNotifier<Paleta> temaAtual = ValueNotifier<Paleta>(paletas.first);

/// Cores do tema em uso. São lidas na hora de desenhar (por isso não são `const`).
class Cores {
  static Paleta get _p => temaAtual.value;
  static Color get fundo => _p.fundo;
  static Color get painel => _p.painel;
  static Color get campo => _p.campo;
  static Color get viewport => _p.viewport;
  static Color get linha => _p.linha;
  static Color get texto => _p.texto;
  static Color get fraco => _p.fraco;
  static Color get acento => _p.acento;
  static Color get sobreAcento => _p.sobreAcento;
  static Color get grade => _p.grade;
  static Color get gradeForte => _p.gradeForte;
  static Color get erro => _p.erro;
  static Color get ok => _p.ok;
  static Color get selecao => Color.alphaBlend(acento.withValues(alpha: 0.18), painel);
  static Color get marcado => Color.alphaBlend(acento.withValues(alpha: 0.10), painel);
  static Color get sobre => Color.alphaBlend(texto.withValues(alpha: 0.08), painel);
}

/// Escolhe o tema salvo em [arquivo] (se houver); arquivo ausente ou desconhecido mantém o atual.
void carregarTema(String arquivo) {
  try {
    final id = File(arquivo).readAsStringSync().trim();
    for (final p in paletas) {
      if (p.id == id) temaAtual.value = p;
    }
  } on FileSystemException {
    // sem tema salvo
  }
}

void redesenharTudo() {
  void redesenhar(Element e) {
    e.markNeedsBuild();
    e.visitChildren(redesenhar);
  }

  WidgetsBinding.instance.rootElement?.visitChildren(redesenhar);
}

/// Troca o tema, redesenha a árvore inteira (inclusive widgets `const`) e guarda a escolha.
void trocarTema(Paleta p, {String? arquivo}) {
  temaAtual.value = p;
  redesenharTudo();
  if (arquivo == null) return;
  try {
    File(arquivo)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(p.id);
  } on FileSystemException {
    // não conseguir salvar o tema não atrapalha o editor
  }
}

const _monoFamilia = 'Consolas';
const _monoReserva = ['Menlo', 'DejaVu Sans Mono', 'monospace'];

TextStyle mono([double tamanho = 11, Color? cor, FontWeight peso = FontWeight.w400]) => TextStyle(
      fontFamily: _monoFamilia,
      fontFamilyFallback: _monoReserva,
      fontSize: tamanho,
      color: cor ?? Cores.texto,
      fontWeight: peso,
      height: 1.2,
    );

TextStyle rotulo([Color? cor]) => TextStyle(
      fontSize: 10,
      letterSpacing: 1.4,
      fontWeight: FontWeight.w700,
      color: cor ?? Cores.fraco,
      height: 1.2,
    );

ThemeData temaEditor() => ThemeData(
      brightness: temaAtual.value.claro ? Brightness.light : Brightness.dark,
      useMaterial3: false,
      scaffoldBackgroundColor: Cores.fundo,
      canvasColor: Cores.painel,
      dividerColor: Cores.linha,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      textTheme: (temaAtual.value.claro ? ThemeData.light() : ThemeData.dark()).textTheme.apply(bodyColor: Cores.texto, displayColor: Cores.texto),
      textSelectionTheme: TextSelectionThemeData(cursorColor: Cores.acento, selectionColor: Cores.acento.withValues(alpha: 0.33)),
    );

/// Cabeçalho de painel: título pequeno em caixa alta sobre uma linha.
class TituloPainel extends StatelessWidget {
  const TituloPainel(this.texto, {super.key, this.direita});
  final String texto;
  final Widget? direita;
  @override
  Widget build(BuildContext context) => Container(
        height: 30,
        padding: const EdgeInsets.symmetric(horizontal: 10),
        decoration: BoxDecoration(
          color: Cores.painel,
          border: Border(bottom: BorderSide(color: Cores.linha)),
        ),
        child: Row(children: [
          Expanded(child: Text(texto.toUpperCase(), maxLines: 1, overflow: TextOverflow.ellipsis, style: rotulo())),
          if (direita != null) direita!,
        ]),
      );
}

/// Botão chapado de uma linha. `destaque` = ação principal (âmbar); `ativo` = ligado.
class Botao extends StatefulWidget {
  const Botao(this.texto, {super.key, this.onPressed, this.destaque = false, this.ativo = false, this.dica});
  final String texto;
  final VoidCallback? onPressed;
  final bool destaque;
  final bool ativo;
  final String? dica;
  @override
  State<Botao> createState() => _BotaoState();
}

class _BotaoState extends State<Botao> {
  bool _sobre = false;
  @override
  Widget build(BuildContext context) {
    final on = widget.onPressed != null;
    final fundo = widget.destaque
        ? (on ? (_sobre ? Color.alphaBlend(Colors.white24, Cores.acento) : Cores.acento) : Cores.linha)
        : (widget.ativo ? Cores.selecao : (_sobre && on ? Cores.sobre : Colors.transparent));
    final cor = widget.destaque ? Cores.sobreAcento : (on ? Cores.texto : Cores.fraco.withValues(alpha: 0.5));
    final w = MouseRegion(
      onEnter: (_) => setState(() => _sobre = true),
      onExit: (_) => setState(() => _sobre = false),
      cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          height: 26,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(
            color: fundo,
            borderRadius: BorderRadius.circular(6),
            border: Border.all(color: widget.ativo ? Cores.acento : (widget.destaque ? fundo : Cores.linha)),
          ),
          // widthFactor: do tamanho do texto quando há folga; centralizado quando o pai estica.
          child: Center(widthFactor: 1, child: Text(widget.texto, style: TextStyle(fontSize: 11.5, color: cor, fontWeight: FontWeight.w600))),
        ),
      ),
    );
    return widget.dica == null ? w : Tooltip(message: widget.dica!, waitDuration: const Duration(milliseconds: 600), child: w);
  }
}

InputDecoration _decoracao() => InputDecoration(
      isDense: true,
      filled: true,
      fillColor: Cores.campo,
      contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      border: OutlineInputBorder(borderRadius: const BorderRadius.all(Radius.circular(6)), borderSide: BorderSide(color: Cores.linha)),
      enabledBorder: OutlineInputBorder(borderRadius: const BorderRadius.all(Radius.circular(6)), borderSide: BorderSide(color: Cores.linha)),
      focusedBorder: OutlineInputBorder(borderRadius: const BorderRadius.all(Radius.circular(6)), borderSide: BorderSide(color: Cores.acento)),
      disabledBorder: OutlineInputBorder(borderRadius: const BorderRadius.all(Radius.circular(6)), borderSide: BorderSide(color: Cores.linha)),
    );

InputDecoration decoracaoCampo() => _decoracao();

/// Campo numérico: aplica ao sair do campo ou com Enter; valor inválido volta ao anterior.
class CampoNum extends StatefulWidget {
  const CampoNum({
    super.key,
    required this.rotulo,
    required this.valor,
    required this.onValor,
    this.inteiro = false,
    this.habilitado = true,
    this.min,
    this.max,
    this.largura,
  });
  final double? largura;
  final String rotulo;
  final double valor;
  final void Function(double) onValor;
  final bool inteiro;
  final bool habilitado;
  final double? min;
  final double? max;
  @override
  State<CampoNum> createState() => _CampoNumState();
}

class _CampoNumState extends State<CampoNum> {
  late final TextEditingController _c = TextEditingController(text: _fmt(widget.valor));
  final FocusNode _f = FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus) _aplicar();
    });
  }

  @override
  void didUpdateWidget(CampoNum old) {
    super.didUpdateWidget(old);
    if (!_f.hasFocus && old.valor != widget.valor) _c.text = _fmt(widget.valor);
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  String _fmt(double v) =>
      widget.inteiro || v == v.roundToDouble() ? v.round().toString() : v.toStringAsFixed(2);

  void _aplicar() {
    final t = double.tryParse(_c.text.trim().replaceAll(',', '.'));
    if (t == null || !t.isFinite) {
      _c.text = _fmt(widget.valor);
      return;
    }
    var v = widget.inteiro ? t.roundToDouble() : t;
    if (widget.min != null && v < widget.min!) v = widget.min!;
    if (widget.max != null && v > widget.max!) v = widget.max!;
    if (v != widget.valor) widget.onValor(v);
    _c.text = _fmt(v);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 3),
        child: Row(children: [
          SizedBox(width: widget.largura ?? (widget.rotulo.length > 2 ? 46 : 16), child: Text(widget.rotulo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          Expanded(
            child: TextField(
              controller: _c,
              focusNode: _f,
              enabled: widget.habilitado,
              style: mono(12),
              decoration: _decoracao(),
              inputFormatters: [FilteringTextInputFormatter.allow(RegExp(r'[0-9\-\.,]'))],
              onSubmitted: (_) => _aplicar(),
            ),
          ),
        ]),
      );
}

/// Campo de texto (nome): aplica ao sair do campo ou com Enter.
class CampoTexto extends StatefulWidget {
  const CampoTexto(
      {super.key, required this.rotulo, required this.valor, required this.onValor, this.habilitado = true, this.permiteVazio = false, this.largura = 42});
  final bool permiteVazio;
  final double largura;
  final String rotulo;
  final String valor;
  final void Function(String) onValor;
  final bool habilitado;
  @override
  State<CampoTexto> createState() => _CampoTextoState();
}

class _CampoTextoState extends State<CampoTexto> {
  late final TextEditingController _c = TextEditingController(text: widget.valor);
  final FocusNode _f = FocusNode();

  @override
  void initState() {
    super.initState();
    _f.addListener(() {
      if (!_f.hasFocus) _aplicar();
    });
  }

  @override
  void didUpdateWidget(CampoTexto old) {
    super.didUpdateWidget(old);
    if (!_f.hasFocus && old.valor != widget.valor) _c.text = widget.valor;
  }

  @override
  void dispose() {
    _c.dispose();
    _f.dispose();
    super.dispose();
  }

  void _aplicar() {
    final t = _c.text;
    if (t.isEmpty && !widget.permiteVazio) {
      _c.text = widget.valor;
      return;
    }
    if (t != widget.valor) widget.onValor(t);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: widget.largura, child: Text(widget.rotulo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          Expanded(
            child: TextField(
              controller: _c,
              focusNode: _f,
              enabled: widget.habilitado,
              style: mono(12),
              decoration: _decoracao(),
              onSubmitted: (_) => _aplicar(),
            ),
          ),
        ]),
      );
}
