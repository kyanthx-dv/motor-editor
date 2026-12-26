// O inspetor dos dois editores (mapa e UI): seções que abrem e fecham, sempre no mesmo desenho, com busca por nome do
// campo. Quem usa só entrega a lista de campos, com um [TituloSecao] no começo de cada seção.
import 'package:flutter/material.dart';

import 'cor.dart';
import 'interface.dart';
import 'nivel.dart';
import 'tema.dart';

/// Seções recolhidas, iguais nos dois editores.
final Set<String> secoesFechadas = {'Velocidade'};

/// Começo de uma seção: tudo o que vem depois, até o próximo título, é dela.
class TituloSecao extends StatelessWidget {
  const TituloSecao(this.id, this.titulo, this.icone, {super.key, this.acoes = const [], this.palavras = '', this.resumo = '', this.avancada = false});
  final String id, titulo;

  /// O que se vê à direita do título com a seção fechada.
  final String resumo;
  final IconData icone;
  final List<Widget> acoes;

  /// No modo simples fica no fim, atrás de "Mais seções".
  final bool avancada;

  /// Outros nomes pelos quais a busca acha a seção.
  final String palavras;

  /// Fora de um [Inspetor], é só o título.
  @override
  Widget build(BuildContext context) => Text(titulo);
}

/// Textos que se veem num campo, para a busca.
String textosDe(Widget w) => switch (w) {
      TituloSecao() => '${w.titulo} ${w.palavras}',
      CampoNum() => w.rotulo,
      CampoTexto() => w.rotulo,
      CampoCor() => w.rotulo,
      DuplaCampos() => '${w.nome} ${textosDe(w.a)} ${textosDe(w.b)}',
      Text() => w.data ?? '',
      Botao() => w.texto,
      Avancado() => textosDe(w.child),
      Flex() => w.children.map(textosDe).join(' '),
      Wrap() => w.children.map(textosDe).join(' '),
      ParentDataWidget() => textosDe(w.child),
      SizedBox() => w.child == null ? '' : textosDe(w.child!),
      Padding() => w.child == null ? '' : textosDe(w.child!),
      Align() => w.child == null ? '' : textosDe(w.child!),
      GestureDetector() => w.child == null ? '' : textosDe(w.child!),
      Tooltip() => w.child == null ? '' : textosDe(w.child!),
      Container() => w.child == null ? '' : textosDe(w.child!),
      _ => '',
    };

String _simples(String s) {
  const de = 'áàâãéêíóôõúç', para = 'aaaaeeiooouc';
  return s.toLowerCase().split('').map((c) => de.contains(c) ? para[de.indexOf(c)] : c).join();
}

class Inspetor extends StatefulWidget {
  const Inspetor({super.key, required this.itens, this.alvo, this.rodape});
  final List<Widget> itens;

  /// O que está sendo editado: quando muda, o inspetor volta ao topo.
  final Object? alvo;

  /// Fica no fim, também durante a busca.
  final Widget? rodape;
  @override
  State<Inspetor> createState() => _InspetorState();
}

class _InspetorState extends State<Inspetor> {
  final TextEditingController _busca = TextEditingController();

  @override
  void dispose() {
    _busca.dispose();
    super.dispose();
  }

  Widget _secao(TituloSecao t, List<Widget> campos, bool aberta) => Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
        Container(
          height: 34,
          decoration: BoxDecoration(border: Border(top: BorderSide(color: Cores.linha))),
          child: Row(children: [
            Expanded(
              child: GestureDetector(
                key: ValueKey('secao-${t.id}'),
                behavior: HitTestBehavior.opaque,
                onTap: () => setState(() {
                  if (!secoesFechadas.remove(t.id)) secoesFechadas.add(t.id);
                }),
                child: MouseRegion(
                  cursor: SystemMouseCursors.click,
                  child: Row(children: [
                    const SizedBox(width: 6),
                    Icon(aberta ? Icons.expand_more : Icons.chevron_right, size: 17, color: Cores.fraco),
                    const SizedBox(width: 4),
                    Icon(t.icone, size: 15, color: Cores.fraco),
                    const SizedBox(width: 7),
                    Expanded(child: Text(t.titulo, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600))),
                    if (!aberta && t.resumo.isNotEmpty)
                      Padding(padding: const EdgeInsets.only(right: 6), child: Text(t.resumo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
                  ]),
                ),
              ),
            ),
            ...t.acoes,
            const SizedBox(width: 4),
          ]),
        ),
        if (aberta && campos.isNotEmpty)
          Padding(
            padding: const EdgeInsets.fromLTRB(12, 4, 12, 12),
            child: Campos(t.id, campos),
          ),
      ]);

  @override
  Widget build(BuildContext context) {
    final topo = <Widget>[];
    final secoes = <(TituloSecao, List<Widget>)>[];
    for (final w in widget.itens) {
      if (w is TituloSecao) {
        secoes.add((w, <Widget>[]));
      } else {
        (secoes.isEmpty ? topo : secoes.last.$2).add(w);
      }
    }
    final b = _simples(_busca.text.trim());
    final achadas = <Widget>[], guardadas = <Widget>[];
    final simples = !modoCompleto.value && b.isEmpty;
    for (final (t, campos) in secoes) {
      if (b.isEmpty || _simples(textosDe(t)).contains(b)) {
        (simples && t.avancada ? guardadas : achadas).add(_secao(t, campos, b.isNotEmpty || !secoesFechadas.contains(t.id)));
        continue;
      }
      final so = [for (final c in campos) if (_simples(textosDe(c)).contains(b)) c];
      if (so.isNotEmpty) achadas.add(_secao(t, so, true));
    }
    final todas = {for (final s in secoes) s.$1.id};
    final algumaAberta = todas.any((s) => !secoesFechadas.contains(s));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (secoes.length > 1)
        Padding(
          padding: const EdgeInsets.fromLTRB(8, 6, 4, 6),
          child: Row(children: [
            Expanded(
              child: TextField(
                key: const ValueKey('busca-inspetor'),
                controller: _busca,
                style: const TextStyle(fontSize: 12),
                decoration: decoracaoCampo().copyWith(
                  hintText: 'Procurar campo',
                  prefixIcon: Icon(Icons.search, size: 15, color: Cores.fraco),
                  prefixIconConstraints: const BoxConstraints(minWidth: 28),
                ),
                onChanged: (_) => setState(() {}),
              ),
            ),
            const SizedBox(width: 2),
            BotaoIcone(algumaAberta ? Icons.unfold_less : Icons.unfold_more,
                key: const ValueKey('inspetor-tudo'),
                dica: algumaAberta ? 'Fechar todas as seções' : 'Abrir todas as seções',
                onPressed: () => setState(() => algumaAberta ? secoesFechadas.addAll(todas) : secoesFechadas.removeAll(todas))),
          ]),
        ),
      Expanded(
        child: MostrarTudo(
          sim: b.isNotEmpty,
          child: SingleChildScrollView(
            key: ValueKey(('inspetor', widget.alvo)),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              if (topo.isNotEmpty && b.isEmpty)
                Padding(
                  padding: EdgeInsets.fromLTRB(12, secoes.length > 1 ? 2 : 10, 10, 8),
                  child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: topo),
                ),
              ...achadas,
              if (guardadas.isNotEmpty) ...[
                Container(height: 1, color: Cores.linha),
                LinhaMais('secoes',
                    nome: 'Mais seções',
                    margem: const EdgeInsets.fromLTRB(6, 3, 6, 3),
                    aberto: maisAbertos.contains('secoes'),
                    aoTocar: () => setState(() {
                          if (!maisAbertos.remove('secoes')) maisAbertos.add('secoes');
                        })),
                if (maisAbertos.contains('secoes')) ...guardadas,
              ],
              if (b.isNotEmpty && achadas.isEmpty)
                Padding(padding: const EdgeInsets.all(12), child: Text('Nenhum campo com esse nome.', style: TextStyle(fontSize: 12, color: Cores.fraco))),
              Container(height: 1, color: Cores.linha),
              if (widget.rodape != null) Padding(padding: const EdgeInsets.fromLTRB(10, 10, 10, 16), child: widget.rodape),
            ]),
          ),
        ),
      ),
    ]);
  }
}

/// Um script ligado ao que está selecionado: clicar abre.
class LinhaScript extends StatelessWidget {
  const LinhaScript({super.key, required this.nome, required this.aoAbrir, this.acoes = const []});
  final String nome;
  final VoidCallback? aoAbrir;
  final List<Widget> acoes;
  @override
  Widget build(BuildContext context) => Padding(
        padding: const EdgeInsets.only(bottom: 6),
        child: Row(children: [
          Expanded(
            child: GestureDetector(
              key: ValueKey('abrir-script-$nome'),
              behavior: HitTestBehavior.opaque,
              onTap: aoAbrir,
              child: MouseRegion(
                cursor: SystemMouseCursors.click,
                child: Container(
                  height: 30,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(6), border: Border.all(color: Cores.bordaCampo)),
                  child: Row(children: [
                    Icon(Icons.description_outlined, size: 15, color: Cores.fraco),
                    const SizedBox(width: 7),
                    Expanded(child: Text(nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5))),
                    Icon(Icons.open_in_new, size: 13, color: Cores.fraco),
                  ]),
                ),
              ),
            ),
          ),
          ...acoes,
        ]),
      );
}

/// Os dois jeitos de programar, lado a lado.
class BotoesProgramar extends StatelessWidget {
  const BotoesProgramar({super.key, required this.aoEscolher});

  /// `true` = blocos, `false` = Lua. Nulo desliga.
  final void Function(bool blocos)? aoEscolher;
  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(child: Botao('Com blocos', key: const ValueKey('programar-blocos'), destaque: true, onPressed: aoEscolher == null ? null : () => aoEscolher!(true))),
        const SizedBox(width: 6),
        Expanded(child: Botao('Em Lua', key: const ValueKey('programar-lua'), onPressed: aoEscolher == null ? null : () => aoEscolher!(false))),
      ]);
}
