// Quanto o editor mostra. No modo simples, o que é raro fica guardado atrás de "Mais opções", no mesmo lugar; um campo
// que já foi mudado aparece sempre. No completo, tudo à vista. Nada deixa de existir num modo ou no outro.
import 'package:flutter/material.dart';

import 'tema.dart';

final modoCompleto = ValueNotifier<bool>(false);

/// Guarda a escolha no disco (quem abre o editor põe aqui o jeito).
VoidCallback? guardarNivel;

void mudarNivel(bool completo) {
  modoCompleto.value = completo;
  redesenharTudo();
  guardarNivel?.call();
}

/// Grupos que o usuário já abriu, iguais em todos os objetos.
final Set<String> maisAbertos = {};

/// Um campo que quase ninguém mexe. [mudado] = já tem um valor diferente do normal: aparece mesmo no modo simples.
class Avancado extends StatelessWidget {
  const Avancado(this.child, {super.key, this.mudado = false});
  final Widget child;
  final bool mudado;
  @override
  Widget build(BuildContext context) => child;
}

/// Durante a busca tudo aparece.
class MostrarTudo extends InheritedWidget {
  const MostrarTudo({super.key, required this.sim, required super.child});
  final bool sim;
  static bool de(BuildContext c) => modoCompleto.value || (c.dependOnInheritedWidgetOfExactType<MostrarTudo>()?.sim ?? false);
  @override
  bool updateShouldNotify(MostrarTudo antes) => antes.sim != sim;
}

/// A linha que abre e fecha o que está guardado.
class LinhaMais extends StatelessWidget {
  const LinhaMais(this.id, {super.key, required this.aberto, required this.aoTocar, this.nome = 'Mais opções', this.margem = const EdgeInsets.only(top: 2)});
  final String id, nome;
  final bool aberto;
  final VoidCallback aoTocar;
  final EdgeInsets margem;
  @override
  Widget build(BuildContext context) => InkWell(
        key: ValueKey('mais-$id'),
        borderRadius: BorderRadius.circular(6),
        hoverColor: Cores.sobre,
        onTap: aoTocar,
        child: Padding(
          padding: margem,
          child: SizedBox(
            height: 24,
            child: Row(children: [
              Icon(aberto ? Icons.expand_less : Icons.expand_more, size: 16, color: Cores.fraco),
              const SizedBox(width: 5),
              Flexible(child: Text(aberto ? 'Menos' : nome, overflow: TextOverflow.ellipsis, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
            ]),
          ),
        ),
      );
}

/// Uma coluna de campos: os [Avancado] ficam atrás de "Mais opções".
class Campos extends StatefulWidget {
  const Campos(this.id, this.filhos, {super.key});
  final String id;
  final List<Widget> filhos;
  @override
  State<Campos> createState() => _CamposState();
}

class _CamposState extends State<Campos> {
  @override
  Widget build(BuildContext context) {
    final tudo = MostrarTudo.de(context);
    bool guardado(Widget w) => w is Avancado && !w.mudado;
    final raros = tudo ? const <Widget>[] : [for (final w in widget.filhos) if (guardado(w)) w];
    final aberto = maisAbertos.contains(widget.id);
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      for (final w in widget.filhos)
        if (tudo || !guardado(w)) w,
      if (raros.isNotEmpty)
        LinhaMais(widget.id, aberto: aberto, aoTocar: () => setState(() => aberto ? maisAbertos.remove(widget.id) : maisAbertos.add(widget.id))),
      if (aberto) ...raros,
    ]);
  }
}

/// Os dois modos, lado a lado.
class EscolhaDoNivel extends StatelessWidget {
  const EscolhaDoNivel({super.key});
  @override
  Widget build(BuildContext context) => ValueListenableBuilder<bool>(
        valueListenable: modoCompleto,
        builder: (_, completo, __) => Wrap(spacing: 4, children: [
          Botao('Simples', key: const ValueKey('nivel-simples'), dica: 'Só o que se usa todo dia; o resto fica em "Mais opções"', ativo: !completo, onPressed: () => mudarNivel(false)),
          Botao('Completo', key: const ValueKey('nivel-completo'), dica: 'Todos os campos e ferramentas à vista', ativo: completo, onPressed: () => mudarNivel(true)),
        ]),
      );
}
