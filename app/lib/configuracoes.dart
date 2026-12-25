// As configurações do editor num lugar só: as mesmas páginas na tela inicial e no menu do projeto.
import 'package:flutter/material.dart';

import 'interface.dart';
import 'nivel.dart';
import 'tema.dart';
import 'tema_blocos.dart';

class PaginaConfig {
  const PaginaConfig(this.id, this.nome, this.icone, this.conteudo);
  final String id, nome;
  final IconData icone;
  final WidgetBuilder conteudo;
}

/// Tema e tamanho; `aoTema` e `aoEscala` também guardam a escolha.
PaginaConfig paginaAparencia({required void Function(Paleta) aoTema, required void Function(double) aoEscala, required void Function(bool) aoAnimar}) => PaginaConfig(
      'aparencia',
      'Aparência',
      Icons.palette_outlined,
      (_) => ListenableBuilder(
        listenable: Listenable.merge([temaAtual, escalaEscolhida, animacoes]),
        builder: (_, __) => Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
          _rotulo('Quanto o editor mostra'),
          const EscolhaDoNivel(),
          const SizedBox(height: 22),
          _rotulo('Cores do editor'),
          Wrap(spacing: 10, runSpacing: 10, children: [
            for (final p in paletas) _CartaoTema(p, ativo: p.id == temaAtual.value.id, aoTocar: () => aoTema(p)),
          ]),
          const SizedBox(height: 22),
          _rotulo('Tamanho da interface'),
          Wrap(spacing: 4, runSpacing: 4, children: [
            for (final e in escalas)
              Botao(e.$2, key: ValueKey('escala-${e.$1}'), ativo: escalaEscolhida.value == e.$1, onPressed: () => aoEscala(e.$1)),
          ]),
          const SizedBox(height: 22),
          _rotulo('Abertura e fundo da tela inicial'),
          Wrap(spacing: 4, children: [
            Botao('Animados', key: const ValueKey('animar-sim'), ativo: animacoes.value, onPressed: () => aoAnimar(true)),
            Botao('Parados', key: const ValueKey('animar-nao'), ativo: !animacoes.value, onPressed: () => aoAnimar(false)),
          ]),
        ]),
      ),
    );

final paginaBlocos = PaginaConfig('blocos', 'Blocos', Icons.extension_outlined, (_) => const PainelBlocos());

Widget _rotulo(String t) => Padding(
      padding: const EdgeInsets.only(bottom: 8),
      child: Text(t, style: TextStyle(fontSize: 12.5, color: Cores.fraco)),
    );

/// Uma miniatura do editor com as cores do tema.
class _CartaoTema extends StatelessWidget {
  const _CartaoTema(this.p, {required this.ativo, required this.aoTocar});
  final Paleta p;
  final bool ativo;
  final VoidCallback aoTocar;
  @override
  Widget build(BuildContext context) => InkWell(
        key: ValueKey('tema-${p.id}'),
        borderRadius: BorderRadius.circular(8),
        onTap: aoTocar,
        child: Container(
          width: 128,
          decoration: BoxDecoration(
            border: Border.all(color: ativo ? Cores.acento : Cores.linha, width: 2),
            borderRadius: BorderRadius.circular(8),
          ),
          clipBehavior: Clip.antiAlias,
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            SizedBox(
              height: 58,
              child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
                Container(width: 30, color: p.painel),
                Expanded(
                  child: Container(
                    color: p.viewport,
                    alignment: Alignment.center,
                    child: Container(width: 24, height: 24, decoration: BoxDecoration(color: p.acento, borderRadius: BorderRadius.circular(4))),
                  ),
                ),
                Container(width: 30, color: p.painel),
              ]),
            ),
            Padding(
              padding: const EdgeInsets.all(7),
              child: Text(p.nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
            ),
          ]),
        ),
      );
}

/// Janela com as páginas à esquerda.
class DialogoConfiguracoes extends StatefulWidget {
  const DialogoConfiguracoes({super.key, required this.paginas, this.inicial, this.titulo = 'Configurações'});
  final String titulo;
  final List<PaginaConfig> paginas;
  final String? inicial;
  @override
  State<DialogoConfiguracoes> createState() => _DialogoConfiguracoesState();
}

class _DialogoConfiguracoesState extends State<DialogoConfiguracoes> {
  late String _id = widget.inicial ?? widget.paginas.first.id;

  @override
  Widget build(BuildContext context) {
    final p = widget.paginas.firstWhere((p) => p.id == _id);
    return Dialog(
      backgroundColor: Cores.painel,
      clipBehavior: Clip.antiAlias,
      shape: RoundedRectangleBorder(borderRadius: BorderRadius.circular(12), side: BorderSide(color: Cores.linha)),
      child: SizedBox(
        width: 780,
        height: 540,
        child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
          Container(
            width: 176,
            color: Cores.fundo,
            padding: const EdgeInsets.all(10),
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                  padding: const EdgeInsets.fromLTRB(8, 6, 0, 12), child: Text(widget.titulo, style: const TextStyle(fontSize: 15, fontWeight: FontWeight.w700))),
              for (final x in widget.paginas)
                InkWell(
                  key: ValueKey('config-${x.id}'),
                  borderRadius: BorderRadius.circular(6),
                  onTap: () => setState(() => _id = x.id),
                  child: Container(
                    height: 34,
                    padding: const EdgeInsets.symmetric(horizontal: 8),
                    decoration: BoxDecoration(color: x.id == _id ? Cores.selecao : null, borderRadius: BorderRadius.circular(6)),
                    child: Row(children: [
                      Icon(x.icone, size: 16, color: x.id == _id ? Cores.acento : Cores.fraco),
                      const SizedBox(width: 9),
                      Expanded(child: Text(x.nome, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13))),
                    ]),
                  ),
                ),
            ]),
          ),
          Expanded(
            child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
              Padding(
                padding: const EdgeInsets.fromLTRB(20, 12, 10, 4),
                child: Row(children: [
                  Expanded(child: Text(p.nome, style: const TextStyle(fontSize: 16, fontWeight: FontWeight.w700))),
                  BotaoIcone(Icons.close, key: const ValueKey('fechar-config'), dica: 'Fechar', onPressed: () => Navigator.of(context).pop()),
                ]),
              ),
              Expanded(child: SingleChildScrollView(padding: const EdgeInsets.fromLTRB(20, 8, 20, 20), child: p.conteudo(context))),
            ]),
          ),
        ]),
      ),
    );
  }
}
