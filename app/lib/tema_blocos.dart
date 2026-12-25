// Aparência dos blocos: três estilos e as cores de cada categoria e de cada tipo de pílula, escolhidas pelo dev e
// guardadas por usuário (nada disso vai para o jogo).
import 'dart:convert';
import 'dart:io';

import 'package:flutter/material.dart';

import 'blocos.dart';
import 'cor.dart';
import 'tema.dart';

enum EstiloBlocos {
  discreto('Discreto', 'bloco neutro, faixa da categoria'),
  colorido('Colorido', 'o bloco inteiro na cor da categoria'),
  claro('Claro', 'fundo branco, bom para telas no sol');

  const EstiloBlocos(this.nome, this.detalhe);
  final String nome, detalhe;
}

const coresDasPilulas = <Cabe, (String, int)>{
  Cabe.numero: ('Número', 0xFFB5D4F4),
  Cabe.texto: ('Texto', 0xFFC0DD97),
  Cabe.logico: ('Sim ou não', 0xFFFAC775),
  Cabe.objeto: ('Objeto', 0xFFCECBF6),
  Cabe.variavel: ('Variável', 0xFFF4C0D1),
  Cabe.lista: ('Lista', 0xFFF5C4B3),
};

/// Letra legível em cima de qualquer cor escolhida, puxada para o mesmo tom.
Color letraSobre(Color c) =>
    c.computeLuminance() > 0.3 ? Color.lerp(c, const Color(0xFF0B0D11), 0.86)! : Color.lerp(c, Colors.white, 0.94)!;

class TemaBlocos {
  const TemaBlocos({this.estilo = EstiloBlocos.discreto, this.categoria = const {}, this.pilula = const {}, this.simbolos = true});
  final EstiloBlocos estilo;

  /// Desenho no começo de cada bloco e comparações com `>` em vez de "maior que".
  final bool simbolos;

  /// Só as cores trocadas; o resto é o padrão.
  final Map<String, int> categoria, pilula;

  Color cor(String c) => Color(categoria[c] ?? categorias[c]!.$2);
  Color corPilula(Cabe t) => Color(pilula[t.name] ?? (coresDasPilulas[t] ?? coresDasPilulas[Cabe.variavel]!).$2);

  Color get mesa => estilo == EstiloBlocos.claro ? const Color(0xFFECEEF2) : Cores.viewport;
  Color get textoMesa => estilo == EstiloBlocos.claro ? const Color(0xFF565D6B) : Cores.fraco;
  Color fundo(String c) => switch (estilo) {
        EstiloBlocos.colorido => cor(c),
        EstiloBlocos.claro => Colors.white,
        EstiloBlocos.discreto => Color.alphaBlend(Cores.texto.withValues(alpha: 0.07), Cores.painel),
      };
  Color letra(String c) => letraSobre(fundo(c));

  /// Escolhas de lista (não são pílulas): discretas, no tom do bloco.
  Color neutro(String c) => switch (estilo) {
        EstiloBlocos.colorido => Color.lerp(cor(c), Colors.white, 0.84)!,
        EstiloBlocos.claro => Color.lerp(Colors.white, cor(c), 0.16)!,
        EstiloBlocos.discreto => Color.alphaBlend(Cores.texto.withValues(alpha: 0.13), fundo(c)),
      };

  /// Uma pílula dentro de outra muda de tom a cada nível, para nunca sumir no fundo.
  Color tom(Cabe t, int nivel) {
    final c = corPilula(t);
    if (nivel.isEven) return c;
    return Color.lerp(c, c.computeLuminance() > 0.3 ? Colors.black : Colors.white, 0.2)!;
  }

  TemaBlocos com({EstiloBlocos? estilo, Map<String, int>? categoria, Map<String, int>? pilula, bool? simbolos}) =>
      TemaBlocos(simbolos: simbolos ?? this.simbolos, estilo: estilo ?? this.estilo, categoria: categoria ?? this.categoria, pilula: pilula ?? this.pilula);

  String get json => jsonEncode({'estilo': estilo.name, 'categoria': categoria, 'pilula': pilula, 'simbolos': simbolos});

  static TemaBlocos doJson(String texto) {
    try {
      final j = jsonDecode(texto);
      if (j is! Map) return const TemaBlocos();
      Map<String, int> cores(Object? m, Iterable<String> aceitas) =>
          m is Map ? {for (final e in m.entries) if (aceitas.contains(e.key) && e.value is int) '${e.key}': (e.value as int) | 0xFF000000} : const {};
      return TemaBlocos(
        estilo: EstiloBlocos.values.where((e) => e.name == j['estilo']).firstOrNull ?? EstiloBlocos.discreto,
        categoria: cores(j['categoria'], categorias.keys),
        simbolos: j['simbolos'] != false,
        pilula: cores(j['pilula'], coresDasPilulas.keys.map((t) => t.name)),
      );
    } on FormatException {
      return const TemaBlocos();
    }
  }
}

final ValueNotifier<TemaBlocos> temaBlocos = ValueNotifier<TemaBlocos>(const TemaBlocos());
String? _arquivo;

/// Lê o tema dos blocos ao lado do tema do editor. Sem arquivo, vale o padrão.
void carregarTemaBlocos(String arquivo) {
  _arquivo = arquivo;
  try {
    temaBlocos.value = TemaBlocos.doJson(File(arquivo).readAsStringSync());
  } on FileSystemException {
    temaBlocos.value = const TemaBlocos();
  }
}

void trocarTemaBlocos(TemaBlocos t) {
  temaBlocos.value = t;
  final a = _arquivo;
  if (a == null) return;
  try {
    File(a)
      ..parent.createSync(recursive: true)
      ..writeAsStringSync(t.json);
  } on FileSystemException {
    // não conseguir guardar a aparência não atrapalha o editor
  }
}

/// O formato também diz o tipo, para quem não distingue bem as cores.
Decoration formaDaPilula(Cabe t, Color cor) => switch (t) {
      Cabe.logico => ShapeDecoration(color: cor, shape: const BeveledRectangleBorder(borderRadius: BorderRadius.all(Radius.circular(9)))),
      Cabe.texto => BoxDecoration(color: cor, borderRadius: BorderRadius.circular(4)),
      Cabe.objeto => BoxDecoration(color: cor, borderRadius: const BorderRadius.horizontal(left: Radius.circular(4), right: Radius.circular(13))),
      Cabe.lista => BoxDecoration(color: cor, borderRadius: const BorderRadius.horizontal(left: Radius.circular(13), right: Radius.circular(4))),
      _ => BoxDecoration(color: cor, borderRadius: BorderRadius.circular(13)),
    };

/// Configurações > Blocos: estilo e cores, com um bloco de amostra que muda na hora.
class DialogoBlocos extends StatelessWidget {
  const DialogoBlocos({super.key});
  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
        child: SizedBox(
          width: 560,
          child: SingleChildScrollView(
            padding: const EdgeInsets.all(16),
            child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              const Text('Aparência dos blocos', style: TextStyle(fontSize: 15, fontWeight: FontWeight.w700)),
              const SizedBox(height: 10),
              const PainelBlocos(),
              const SizedBox(height: 8),
              Align(alignment: Alignment.centerRight, child: Botao('Pronto', destaque: true, onPressed: () => Navigator.of(context).pop())),
            ]),
          ),
        ),
      );
}

/// Estilo e cores dos blocos e das pílulas.
class PainelBlocos extends StatelessWidget {
  const PainelBlocos({super.key});

  Widget _amostra(BuildContext c, String chave, String nome, Color cor, bool mudada, void Function(int?) por) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Row(children: [
          GestureDetector(
            key: ValueKey(chave),
            onTap: () async {
              final n = await showDialog<List<int>>(
                  context: c, builder: (_) => DialogoCor(inicial: [(cor.r * 255).round(), (cor.g * 255).round(), (cor.b * 255).round()]));
              if (n != null) por(0xFF000000 | n[0] << 16 | n[1] << 8 | n[2]);
            },
            child: Container(
              width: 34,
              height: 22,
              decoration: BoxDecoration(color: cor, borderRadius: BorderRadius.circular(5), border: Border.all(color: Cores.linha)),
            ),
          ),
          const SizedBox(width: 8),
          Expanded(child: Text(nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
          if (mudada)
            GestureDetector(
              key: ValueKey('$chave-padrao'),
              onTap: () => por(null),
              child: Tooltip(message: 'Voltar à cor padrão', child: Icon(Icons.undo, size: 15, color: Cores.fraco)),
            ),
        ]),
      );

  Widget _previa(TemaBlocos t) {
    Widget pilula(Cabe c, String s) => Container(
          padding: const EdgeInsets.symmetric(horizontal: 11, vertical: 4),
          decoration: formaDaPilula(c, t.corPilula(c)),
          child: Text(s, style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600, color: letraSobre(t.corPilula(c)))),
        );
    Widget bloco(String cat, List<Widget> l) => Container(
          margin: const EdgeInsets.only(bottom: 5),
          padding: const EdgeInsets.only(left: 5),
          decoration: BoxDecoration(color: t.cor(cat), borderRadius: BorderRadius.circular(7)),
          child: Container(
            padding: const EdgeInsets.symmetric(horizontal: 9, vertical: 6),
            decoration: BoxDecoration(color: t.fundo(cat), borderRadius: const BorderRadius.horizontal(left: Radius.circular(2), right: Radius.circular(7))),
            child: Wrap(spacing: 6, runSpacing: 4, crossAxisAlignment: WrapCrossAlignment.center, children: l),
          ),
        );
    Widget s(String cat, String x) => Text(x, style: TextStyle(fontSize: 13, color: t.letra(cat)));
    return Container(
      padding: const EdgeInsets.all(12),
      decoration: BoxDecoration(color: t.mesa, borderRadius: BorderRadius.circular(8)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
        bloco('controle', [s('controle', 'se'), pilula(Cabe.logico, 'tem chave')]),
        bloco('mover', [s('mover', 'levar'), pilula(Cabe.objeto, 'este objeto'), s('mover', 'até x'), pilula(Cabe.numero, '200')]),
        bloco('listas', [s('listas', 'pôr'), pilula(Cabe.texto, '“ouro”'), s('listas', 'na lista'), pilula(Cabe.lista, 'mochila')]),
      ]),
    );
  }

  @override
  Widget build(BuildContext context) => ValueListenableBuilder<TemaBlocos>(
        valueListenable: temaBlocos,
        builder: (c, t, _) {
          Map<String, int> trocar(Map<String, int> m, String k, int? v) => {...m}..remove(k)..addAll({if (v != null) k: v});
          return Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final e in EstiloBlocos.values)
                Botao(e.nome, key: ValueKey('estilo-${e.name}'), ativo: e == t.estilo, onPressed: () => trocarTemaBlocos(t.com(estilo: e))),
            ]),
            const SizedBox(height: 6),
            Text(t.estilo.detalhe, style: TextStyle(fontSize: 12, color: Cores.fraco)),
            const SizedBox(height: 10),
            Wrap(spacing: 6, runSpacing: 6, children: [
              for (final (on, nome) in const [(true, 'Símbolos  >  ≠  ≥'), (false, 'Palavras  maior que')])
                Botao(nome, key: ValueKey('simbolos-$on'), ativo: t.simbolos == on, onPressed: () => trocarTemaBlocos(t.com(simbolos: on))),
            ]),
            const SizedBox(height: 10),
            _previa(t),
            const SizedBox(height: 14),
            Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Categorias', style: TextStyle(fontSize: 12, color: Cores.fraco)),
                  const SizedBox(height: 6),
                  for (final k in categorias.keys)
                    _amostra(c, 'cor-cat-$k', categorias[k]!.$1, t.cor(k), t.categoria.containsKey(k),
                        (v) => trocarTemaBlocos(t.com(categoria: trocar(t.categoria, k, v)))),
                ]),
              ),
              const SizedBox(width: 18),
              Expanded(
                child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                  Text('Pílulas', style: TextStyle(fontSize: 12, color: Cores.fraco)),
                  const SizedBox(height: 6),
                  for (final k in coresDasPilulas.keys)
                    _amostra(c, 'cor-pil-${k.name}', coresDasPilulas[k]!.$1, t.corPilula(k), t.pilula.containsKey(k.name),
                        (v) => trocarTemaBlocos(t.com(pilula: trocar(t.pilula, k.name, v)))),
                ]),
              ),
            ]),
            const SizedBox(height: 12),
            Align(
              alignment: Alignment.centerLeft,
              child: Botao('Voltar ao padrão', key: const ValueKey('blocos-padrao'), onPressed: () => trocarTemaBlocos(const TemaBlocos())),
            ),
          ]);
        },
      );
}
