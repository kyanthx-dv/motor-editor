// Página "Rankings" do menu ☰ → Jogo.
import 'dart:io' show FileSystemException;

import 'package:flutter/material.dart';

import 'forms_jogo.dart' show Escolha;
import 'interface.dart';
import 'rankings.dart';
import 'tema.dart';

class PainelRankings extends StatefulWidget {
  const PainelRankings({super.key, required this.raiz, required this.aviso});
  final String raiz;
  final void Function(String texto, {bool erro}) aviso;
  @override
  State<PainelRankings> createState() => _PainelRankingsState();
}

class _PainelRankingsState extends State<PainelRankings> {
  final _novo = TextEditingController();
  Map<String, bool> _r = {};
  String? _erro;

  @override
  void initState() {
    super.initState();
    try {
      _r = lerRankings(widget.raiz);
    } on FileSystemException catch (e) {
      _erro = e.message;
    }
  }

  @override
  void dispose() {
    _novo.dispose();
    super.dispose();
  }

  void _por(Map<String, bool> r) {
    try {
      gravarRankings(widget.raiz, r);
      setState(() => _r = r);
    } on FileSystemException catch (e) {
      widget.aviso('Não deu para gravar os rankings: ${e.message}', erro: true);
    }
  }

  void _criar() {
    final n = nomeDeRanking(_novo.text);
    if (n.isEmpty) return;
    if (_r.containsKey(n)) return widget.aviso('Já há um ranking “$n”.', erro: true);
    if (_r.length >= maxRankings) return widget.aviso('No máximo $maxRankings rankings por jogo.', erro: true);
    _novo.clear();
    _por({..._r, n: true});
  }

  @override
  Widget build(BuildContext context) {
    final fraco = TextStyle(fontSize: 12.5, color: Cores.fraco, height: 1.4);
    if (_erro != null) return Text(_erro!, style: TextStyle(fontSize: 13, color: Cores.erro));
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('Use os blocos “enviar … para o ranking” e “mostrar o ranking”. Ao publicar, o ranking aparece na página do jogo, na app da Veyra. Só fica o melhor de cada jogador.', style: fraco),
      const SizedBox(height: 14),
      for (final e in _r.entries)
        Padding(
          padding: const EdgeInsets.only(bottom: 8),
          child: Row(children: [
            Expanded(child: Text(e.key, maxLines: 1, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 13.5, fontWeight: FontWeight.w600))),
            Text('Ganha', style: fraco),
            const SizedBox(width: 8),
            SizedBox(
              width: 170,
              child: Escolha(
                chave: 'ranking-${e.key}',
                valor: e.value ? 'maior' : 'menor',
                opcoes: const {'maior': 'o maior número', 'menor': 'o menor número'},
                aoEscolher: (v) => _por({..._r, e.key: v == 'maior'}),
              ),
            ),
            BotaoIcone(Icons.close, key: ValueKey('ranking-${e.key}-tirar'), dica: 'Tirar', onPressed: () => _por({..._r}..remove(e.key))),
          ]),
        ),
      if (_r.isNotEmpty) ...[
        Text('O menor número serve para tempos: quem acaba mais depressa fica em primeiro.', style: fraco),
        const SizedBox(height: 12),
      ],
      Row(children: [
        Expanded(
          child: TextField(
            key: const ValueKey('ranking-novo'),
            controller: _novo,
            maxLength: maxNomeRanking,
            style: TextStyle(fontSize: 12.5, color: Cores.texto),
            decoration: InputDecoration(
              isDense: true,
              counterText: '',
              hintText: 'Nome do ranking, por exemplo: Recorde',
              hintStyle: TextStyle(fontSize: 12.5, color: Cores.fraco),
              contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
              filled: true,
              fillColor: Cores.campo,
              enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide(color: Cores.linha)),
              focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide(color: Cores.acento)),
            ),
            onSubmitted: (_) => _criar(),
          ),
        ),
        const SizedBox(width: 6),
        Botao('+ Ranking', key: const ValueKey('ranking-criar'), onPressed: _criar),
      ]),
    ]);
  }
}
