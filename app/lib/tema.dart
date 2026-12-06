// Visual do editor: bancada de trabalho escura, bordas de 1 px, cantos retos, tipografia densa e um único sinal
// (âmbar) para seleção e ação principal. Sem sombras, gradientes nem cantos arredondados.
import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

class Cores {
  static const fundo = Color(0xFF1A1C1E);
  static const painel = Color(0xFF212427);
  static const campo = Color(0xFF15171A);
  static const viewport = Color(0xFF0E0F10);
  static const linha = Color(0xFF383C40);
  static const texto = Color(0xFFD6D3CB);
  static const fraco = Color(0xFF8A8E93);
  static const acento = Color(0xFFE8A33D);
  static const erro = Color(0xFFD9604C);
  static const ok = Color(0xFF86B06E);
}

const _monoFamilia = 'Consolas';
const _monoReserva = ['Menlo', 'DejaVu Sans Mono', 'monospace'];

TextStyle mono([double tamanho = 11, Color cor = Cores.texto, FontWeight peso = FontWeight.w400]) => TextStyle(
      fontFamily: _monoFamilia,
      fontFamilyFallback: _monoReserva,
      fontSize: tamanho,
      color: cor,
      fontWeight: peso,
      height: 1.2,
    );

TextStyle rotulo([Color cor = Cores.fraco]) => TextStyle(
      fontSize: 10,
      letterSpacing: 1.4,
      fontWeight: FontWeight.w700,
      color: cor,
      height: 1.2,
    );

ThemeData temaEditor() => ThemeData(
      brightness: Brightness.dark,
      useMaterial3: false,
      scaffoldBackgroundColor: Cores.fundo,
      canvasColor: Cores.painel,
      dividerColor: Cores.linha,
      splashFactory: NoSplash.splashFactory,
      highlightColor: Colors.transparent,
      hoverColor: Colors.transparent,
      textTheme: ThemeData.dark().textTheme.apply(bodyColor: Cores.texto, displayColor: Cores.texto),
      textSelectionTheme: const TextSelectionThemeData(cursorColor: Cores.acento, selectionColor: Color(0x55E8A33D)),
    );

/// Cabeçalho de painel: título pequeno em caixa alta sobre uma linha.
class TituloPainel extends StatelessWidget {
  const TituloPainel(this.texto, {super.key, this.direita});
  final String texto;
  final Widget? direita;
  @override
  Widget build(BuildContext context) => Container(
        height: 24,
        padding: const EdgeInsets.symmetric(horizontal: 8),
        decoration: const BoxDecoration(
          color: Cores.fundo,
          border: Border(bottom: BorderSide(color: Cores.linha)),
        ),
        child: Row(children: [
          Text(texto.toUpperCase(), style: rotulo()),
          const Spacer(),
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
        ? (on ? (_sobre ? const Color(0xFFF2B454) : Cores.acento) : Cores.linha)
        : (widget.ativo ? const Color(0xFF3A3326) : (_sobre && on ? const Color(0xFF2C3034) : Colors.transparent));
    final cor = widget.destaque ? const Color(0xFF14110B) : (on ? Cores.texto : Cores.fraco.withValues(alpha: 0.5));
    final w = MouseRegion(
      onEnter: (_) => setState(() => _sobre = true),
      onExit: (_) => setState(() => _sobre = false),
      cursor: on ? SystemMouseCursors.click : SystemMouseCursors.basic,
      child: GestureDetector(
        onTap: widget.onPressed,
        child: Container(
          height: 22,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          alignment: Alignment.center,
          decoration: BoxDecoration(
            color: fundo,
            border: Border.all(color: widget.ativo ? Cores.acento : (widget.destaque ? fundo : Cores.linha)),
          ),
          child: Text(widget.texto, style: TextStyle(fontSize: 11.5, color: cor, fontWeight: FontWeight.w600)),
        ),
      ),
    );
    return widget.dica == null ? w : Tooltip(message: widget.dica!, waitDuration: const Duration(milliseconds: 600), child: w);
  }
}

InputDecoration _decoracao() => const InputDecoration(
      isDense: true,
      filled: true,
      fillColor: Cores.campo,
      contentPadding: EdgeInsets.symmetric(horizontal: 6, vertical: 6),
      border: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: Cores.linha)),
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: Cores.linha)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: Cores.acento)),
      disabledBorder: OutlineInputBorder(borderRadius: BorderRadius.zero, borderSide: BorderSide(color: Color(0xFF2A2D30))),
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
  });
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
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 26, child: Text(widget.rotulo, style: mono(11, Cores.fraco))),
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
  const CampoTexto({super.key, required this.rotulo, required this.valor, required this.onValor, this.habilitado = true});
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
    if (t.isEmpty) {
      _c.text = widget.valor;
      return;
    }
    if (t != widget.valor) widget.onValor(t);
  }

  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          SizedBox(width: 42, child: Text(widget.rotulo, style: mono(11, Cores.fraco))),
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
