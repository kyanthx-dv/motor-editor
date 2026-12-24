// Erros de execução do jogo (Play). O player grava o JSON de `--erros ARQUIVO` a cada erro novo; aqui só se lê,
// se resume (contador do botão) e se mostra. Modelo em Dart puro, testável sem janela.
import 'dart:convert';

import 'package:flutter/material.dart';

import 'tema.dart';

/// Um erro agrupado pelo player (mesma cena, origem e mensagem).
class ErroJogo {
  const ErroJogo({required this.cena, required this.origem, required this.mensagem, required this.contagem});
  final String cena, origem, mensagem;
  final int contagem;
}

/// Registro lido do arquivo de `--erros`.
class ErrosJogo {
  const ErrosJogo({required this.total, required this.itens});
  static const vazio = ErrosJogo(total: 0, itens: []);

  /// Soma de todas as ocorrências (inclui as que passaram do limite de itens diferentes do player).
  final int total;
  final List<ErroJogo> itens;

  bool get temErros => total > 0;

  /// Lê o JSON do player. Texto vazio, incompleto ou inválido (o arquivo pode estar sendo gravado) vira `null`,
  /// para o editor manter o que já mostrava em vez de apagar.
  static ErrosJogo? ler(String texto) {
    final Object? raiz;
    try {
      raiz = jsonDecode(texto);
    } on FormatException {
      return null;
    }
    if (raiz is! Map) return null;
    final lista = raiz['erros'];
    final itens = <ErroJogo>[];
    if (lista is List) {
      for (final e in lista) {
        if (e is! Map) continue;
        final c = e['contagem'];
        itens.add(ErroJogo(
          cena: '${e['cena'] ?? ''}',
          origem: '${e['origem'] ?? ''}',
          mensagem: '${e['mensagem'] ?? ''}',
          contagem: c is num ? c.toInt() : 1,
        ));
      }
    }
    final t = raiz['total'];
    final soma = itens.fold<int>(0, (a, e) => a + e.contagem);
    final total = t is num ? t.toInt() : soma;
    return ErrosJogo(total: total < soma ? soma : total, itens: itens);
  }

  /// Texto do botão da barra.
  String get rotuloBotao => temErros ? '⚠ Erros: $total' : 'Erros: 0';
}

/// Lista dos erros do último Play: cena, origem e mensagem de cada um, com quantas vezes aconteceu.
class DialogoErros extends StatelessWidget {
  const DialogoErros({super.key, required this.erros, required this.jogoAberto});
  final ErrosJogo erros;
  final bool jogoAberto;

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 640,
          constraints: const BoxConstraints(maxHeight: 460),
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text('ERROS DO ÚLTIMO PLAY', style: rotulo(Cores.acento)),
            const SizedBox(height: 6),
            Text(
              erros.temErros
                  ? 'O jogo não cai por esses erros: a parte com erro (script, componente, regra) é ignorada. '
                      'Total: ${erros.total}.${jogoAberto ? ' O jogo ainda está aberto; reabra a lista para ver os novos.' : ''}'
                  : 'Nenhum erro registrado.${jogoAberto ? ' O jogo ainda está aberto.' : ''}',
              style: TextStyle(fontSize: 12, color: Cores.fraco),
            ),
            const SizedBox(height: 10),
            Flexible(
              child: ListView.separated(
                shrinkWrap: true,
                itemCount: erros.itens.length,
                separatorBuilder: (_, __) => Divider(height: 12, color: Cores.linha),
                itemBuilder: (_, i) {
                  final e = erros.itens[i];
                  return Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                    Text(
                      '${e.origem.toUpperCase()} · cena “${e.cena}” · ${e.contagem}×',
                      style: TextStyle(fontSize: 11, color: Cores.erro, fontWeight: FontWeight.w600),
                    ),
                    const SizedBox(height: 2),
                    SelectableText(e.mensagem, style: const TextStyle(fontSize: 12.5)),
                  ]);
                },
              ),
            ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Fechar', destaque: true, onPressed: () => Navigator.of(context).pop()),
            ]),
          ]),
        ),
      );
}

/// Título da janela de erro do player: diz o arquivo e a linha quando dá para saber.
String tituloDoErro(String texto) {
  final arquivo = RegExp(r'script (scripts/.+?\.(?:luau|rhai))').firstMatch(texto)?.group(1);
  if (arquivo == null) return 'O jogo não abriu ou fechou com erro';
  final linha = RegExp('${RegExp.escape(arquivo)}:(\\d+):').firstMatch(texto)?.group(1) ??
      RegExp(r'\(line (\d+)').firstMatch(texto)?.group(1);
  return linha == null ? 'Erro no script $arquivo' : 'Erro no script $arquivo, linha $linha';
}
