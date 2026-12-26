// Diálogos e missões em campos, sem JSON. O que o formulário não conhece fica como estava. Os limites são os do player
// (`dialogo.rs` e `quests.rs`): aqui nada passa deles, porque um texto grande demais impediria o jogo de abrir.
import 'package:flutter/material.dart';

import 'blocos.dart' show nomeDeLista;
import 'forms_jogo.dart' show Escolha;
import 'interface.dart';
import 'tema.dart';
import 'ui_modelo.dart' show Json, numero;

const letrasPorLinha = 56, linhasPorFala = 3, letrasDaEscolha = 40;

/// O texto em pedaços que cabem na caixa: cada um vira uma fala.
List<String> partirFala(String texto, [int colunas = letrasPorLinha]) {
  final linhas = <String>[];
  var linha = '';
  for (var p in texto.trim().split(RegExp(r'\s+'))) {
    while (p.length > colunas) {
      if (linha.isNotEmpty) linhas.add(linha);
      linha = '';
      linhas.add(p.substring(0, colunas));
      p = p.substring(colunas);
    }
    if (p.isEmpty) continue;
    if (linha.isEmpty) {
      linha = p;
    } else if (linha.length + 1 + p.length <= colunas) {
      linha = '$linha $p';
    } else {
      linhas.add(linha);
      linha = p;
    }
  }
  if (linha.isNotEmpty) linhas.add(linha);
  return [
    for (var i = 0; i < linhas.length; i += linhasPorFala) linhas.sublist(i, i + linhasPorFala > linhas.length ? linhas.length : i + linhasPorFala).join(' '),
  ];
}

/// Um nome de missão que o motor aceita e que ainda não existe.
String idDeMissao(String nome, Iterable<String> usados) {
  var base = nomeDeLista(nome);
  if (base.length > 20) base = base.substring(0, 20);
  var id = base;
  for (var i = 2; usados.contains(id); i++) {
    id = '${base}_$i';
  }
  return id;
}

String _corta(String t, int n) => t.length > n ? t.substring(0, n) : t;

/// Um campo que cria algo com o nome escrito.
class _Novo extends StatefulWidget {
  const _Novo({super.key, required this.dica, required this.botao, required this.aoCriar});
  final String dica, botao;
  final void Function(String) aoCriar;
  @override
  State<_Novo> createState() => _NovoState();
}

class _NovoState extends State<_Novo> {
  final _c = TextEditingController();

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _criar() {
    final t = _c.text.trim();
    if (t.isEmpty) return;
    _c.clear();
    widget.aoCriar(t);
  }

  @override
  Widget build(BuildContext context) => Row(children: [
        Expanded(
          child: TextField(
            controller: _c,
            style: TextStyle(fontSize: 12.5, color: Cores.texto),
            decoration: InputDecoration(
              isDense: true,
              hintText: widget.dica,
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
        Botao(widget.botao, onPressed: _criar),
      ]);
}

Widget _cartao(List<Widget> filhos) => Container(
      margin: const EdgeInsets.only(bottom: 8),
      padding: const EdgeInsets.all(10),
      decoration: BoxDecoration(color: Cores.campo.withValues(alpha: .45), borderRadius: BorderRadius.circular(8), border: Border.all(color: Cores.linha)),
      child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: filhos),
    );

Widget _rotulo(String t) => Text(t, style: TextStyle(fontSize: 11.5, color: Cores.fraco));

/// `estado.dialogos`: os diálogos em cima, as falas do escolhido em baixo.
class PainelDialogos extends StatefulWidget {
  const PainelDialogos({super.key, required this.ler, required this.aoMudar});
  final Json Function() ler;

  /// Vazio = o jogo fica sem diálogos.
  final void Function(Json) aoMudar;
  @override
  State<PainelDialogos> createState() => _PainelDialogosState();
}

class _PainelDialogosState extends State<PainelDialogos> {
  String? _nome;

  @override
  Widget build(BuildContext context) {
    final d = widget.ler();
    final falas = d['falas'] is Map ? Json.from(d['falas'] as Map) : <String, dynamic>{};
    if (!falas.containsKey(_nome)) _nome = falas.keys.firstOrNull;
    final nome = _nome;
    final lista = [for (final f in falas[nome] as List? ?? const []) if (f is Map) Json.from(f)];
    final colunas = numero(d['colunas'], letrasPorLinha.toDouble()).round();

    void gravar(Json novas) {
      // A letra de pixels do motor não tem acentos: sem uma escolhida, entra a lisa.
      widget.aoMudar(novas.isEmpty ? {} : {if (!d.containsKey('fonte')) 'fonte': 'motor/padrao.ttf', ...d, 'falas': novas});
      setState(() {});
    }

    void porLista(List<Json> l) => gravar({...falas, nome!: l});
    void porFala(int i, String k, Object? v) {
      final n = {...lista[i]};
      v == null ? n.remove(k) : n[k] = v;
      porLista([...lista]..[i] = n);
    }

    void porTexto(int i, String t) {
      final partes = partirFala(t, colunas);
      if (partes.isEmpty) return setState(() {});
      // O nome da fala fica na primeira; as respostas e para onde vai, na última.
      final f = lista[i];
      porLista([
        ...lista.take(i),
        for (var k = 0; k < partes.length; k++)
          {
            if (k == 0 && f['id'] != null) 'id': f['id'],
            for (final e in f.entries)
              if (e.key != 'id' && e.key != 'texto' && (k == partes.length - 1 || const {'quem', 'retrato', 'icone'}.contains(e.key))) e.key: e.value,
            'texto': partes[k],
          },
        ...lista.skip(i + 1),
      ]);
    }

    /// Para onde ir: a fala escolhida ganha um nome se ainda não tem.
    void ir(int i, int? escolha, String destino) {
      final l = [for (final f in lista) {...f}];
      Object? para = destino.isEmpty ? null : destino;
      if (destino.startsWith('#')) {
        final alvo = l[int.parse(destino.substring(1))];
        if (alvo['id'] == null) {
          final usados = {for (final f in l) f['id']};
          var n = 1;
          while (usados.contains('fala$n')) {
            n++;
          }
          alvo['id'] = 'fala$n';
        }
        para = alvo['id'];
      }
      final dono = escolha == null ? l[i] : Json.from((l[i]['escolhas'] as List)[escolha] as Map);
      para == null ? dono.remove('ir') : dono['ir'] = para;
      if (escolha != null) l[i]['escolhas'] = [...l[i]['escolhas'] as List]..[escolha] = dono;
      porLista(l);
    }

    void tirar(int i) {
      final id = lista[i]['id'];
      Json solta(Map m) => {for (final e in m.entries) if (e.key != 'ir' || id == null || e.value != id) '${e.key}': e.value};
      porLista([
        for (var k = 0; k < lista.length; k++)
          if (k != i)
            {
              ...solta(lista[k]),
              if (lista[k]['escolhas'] is List) 'escolhas': [for (final e in lista[k]['escolhas'] as List) e is Map ? solta(e) : e],
            },
      ]);
    }

    Widget destino(int i, int? escolha, Object? ir_) {
      final opcoes = {
        '': 'a próxima fala',
        'fim': 'fechar a conversa',
        for (var k = 0; k < lista.length; k++) if (k != i) '#$k': 'fala ${k + 1}: ${_corta('${lista[k]['texto']}', 24)}',
      };
      final em = lista.indexWhere((f) => f['id'] != null && f['id'] == ir_);
      final agora = ir_ == null ? '' : (em >= 0 && em != i ? '#$em' : '$ir_');
      return Escolha(
        chave: 'fala-$i${escolha == null ? '' : '-$escolha'}-ir',
        valor: agora,
        opcoes: {...opcoes, if (!opcoes.containsKey(agora)) agora: agora},
        aoEscolher: (v) => ir(i, escolha, v),
      );
    }

    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (falas.isNotEmpty) ...[
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final n in falas.keys) Botao(n, key: ValueKey('dialogo-$n'), ativo: n == nome, onPressed: () => setState(() => _nome = n)),
        ]),
        const SizedBox(height: 10),
      ],
      _Novo(
        key: const ValueKey('novo-dialogo'),
        dica: 'Nome do diálogo novo, por exemplo: velho',
        botao: '+ Diálogo',
        aoCriar: (t) {
          _nome = t;
          if (!falas.containsKey(t) && falas.length < 64) {
            gravar({...falas, t: [{'quem': t, 'texto': 'Olá!'}]});
          } else {
            setState(() {});
          }
        },
      ),
      const SizedBox(height: 8),
      _rotulo('Para abrir: no personagem, Adicionar componente → Falar; ou o bloco "abrir o diálogo pronto".'),
      if (nome != null) ...[
        const SizedBox(height: 12),
        for (var i = 0; i < lista.length; i++)
          _cartao([
            Row(children: [
              Expanded(child: Text('Fala ${i + 1}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Cores.texto))),
              BotaoIcone(Icons.arrow_upward, dica: 'Subir', onPressed: i == 0 ? null : () => porLista([...lista]..insert(i - 1, lista[i])..removeAt(i + 1))),
              BotaoIcone(Icons.close, key: ValueKey('fala-$i-tirar'), dica: 'Apagar esta fala', onPressed: lista.length < 2 ? null : () => tirar(i)),
            ]),
            CampoTexto(
                key: ValueKey('fala-$nome-$i-${lista.length}-quem'),
                rotulo: 'Quem fala',
                largura: 80,
                permiteVazio: true,
                valor: '${lista[i]['quem'] ?? ''}',
                onValor: (t) => porFala(i, 'quem', t.trim())),
            CampoTexto(
                key: ValueKey('fala-$nome-$i-${lista.length}-texto'), rotulo: 'Texto', largura: 80, valor: '${lista[i]['texto'] ?? ''}', onValor: (t) => porTexto(i, t)),
            for (final (j, e) in (lista[i]['escolhas'] as List? ?? const []).indexed)
              if (e is Map)
                Padding(
                  padding: const EdgeInsets.only(bottom: 4),
                  child: Row(children: [
                    Expanded(
                      child: CampoTexto(
                          key: ValueKey('fala-$nome-$i-$j-${(lista[i]['escolhas'] as List).length}-resposta'),
                          rotulo: 'Resposta ${j + 1}',
                          largura: 80,
                          valor: '${e['texto'] ?? ''}',
                          onValor: (t) => porFala(i, 'escolhas', [...lista[i]['escolhas'] as List]..[j] = {...e, 'texto': _corta(t.trim().isEmpty ? '…' : t.trim(), letrasDaEscolha)})),
                    ),
                    const SizedBox(width: 6),
                    SizedBox(width: 170, child: destino(i, j, e['ir'])),
                    BotaoIcone(Icons.close, key: ValueKey('fala-$i-$j-tirar'), dica: 'Tirar esta resposta', onPressed: () {
                      final l = [...lista[i]['escolhas'] as List]..removeAt(j);
                      porFala(i, 'escolhas', l.isEmpty ? null : l);
                    }),
                  ]),
                ),
            if (lista[i]['escolhas'] == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [SizedBox(width: 80, child: _rotulo('Depois')), Expanded(child: destino(i, null, lista[i]['ir']))]),
              ),
            Row(children: [
              Botao('+ Resposta',
                  key: ValueKey('fala-$i-mais'),
                  onPressed: (lista[i]['escolhas'] as List? ?? const []).length >= 4
                      ? null
                      : () => porFala(i, 'escolhas', [...lista[i]['escolhas'] as List? ?? const [], {'texto': (lista[i]['escolhas'] as List? ?? const []).isEmpty ? 'Sim' : 'Não'}])),
              const SizedBox(width: 10),
              Expanded(
                child: CampoTexto(
                    key: ValueKey('fala-$nome-$i-${lista.length}-recado'),
                    rotulo: 'Recado',
                    largura: 48,
                    permiteVazio: true,
                    valor: '${lista[i]['emitir'] ?? ''}',
                    onValor: (t) => porFala(i, 'emitir', t.trim().isEmpty ? null : t.trim())),
              ),
            ]),
          ]),
        Wrap(spacing: 6, runSpacing: 6, children: [
          Botao('+ Fala', key: const ValueKey('mais-fala'), onPressed: () => porLista([...lista, {'quem': '${lista.lastOrNull?['quem'] ?? nome}', 'texto': '…'}])),
          Botao('Apagar este diálogo', key: const ValueKey('apagar-dialogo'), onPressed: () => gravar({...falas}..remove(nome))),
        ]),
        const SizedBox(height: 8),
        _rotulo('Recado: quando esta fala aparece e é passada, o bloco "Quando o diálogo mandar o recado" acorda. Texto grande vira duas falas sozinho.'),
      ],
    ]);
  }
}

/// `estado.quests`: até 8 missões, cada uma com até 3 objetivos que contam uma variável.
class PainelMissoes extends StatefulWidget {
  const PainelMissoes({super.key, required this.ler, required this.aoMudar, required this.variaveis, required this.aoPrecisar});
  final Json Function() ler;

  /// Vazio = o jogo fica sem missões.
  final void Function(Json) aoMudar;
  final List<String> Function() variaveis;

  /// Cria a variável se ela ainda não existe.
  final void Function(String) aoPrecisar;
  @override
  State<PainelMissoes> createState() => _PainelMissoesState();
}

class _PainelMissoesState extends State<PainelMissoes> {
  String? _id;

  @override
  Widget build(BuildContext context) {
    final todas = widget.ler();
    final ids = [for (final k in todas.keys) if (!k.startsWith('_')) k];
    if (!ids.contains(_id)) _id = ids.firstOrNull;
    final id = _id, m = todas[id] is Map ? Json.from(todas[id] as Map) : <String, dynamic>{};
    final objetivos = [for (final o in m['objetivos'] as List? ?? const []) if (o is Map) Json.from(o)];
    void gravar(Json n) {
      widget.aoMudar(n.keys.every((k) => k.startsWith('_')) ? {} : n);
      setState(() {});
    }

    void por(String k, Object v) => gravar({...todas, id!: {...m, k: v}});
    void porObjetivo(int i, String k, Object v) => por('objetivos', [...objetivos]..[i] = {...objetivos[i], k: v});
    Json novo() {
      widget.aoPrecisar('moedas');
      return {'texto': 'Moedas', 'variavel': 'moedas', 'alvo': 3};
    }

    final variaveis = widget.variaveis();
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      if (ids.isNotEmpty) ...[
        Wrap(spacing: 4, runSpacing: 4, children: [
          for (final k in ids)
            Botao('${todas[k] is Map ? (todas[k] as Map)['nome'] ?? k : k}', key: ValueKey('missao-$k'), ativo: k == id, onPressed: () => setState(() => _id = k)),
        ]),
        const SizedBox(height: 10),
      ],
      _Novo(
        key: const ValueKey('nova-missao'),
        dica: ids.length >= 8 ? 'No máximo 8 missões por cena' : 'Nome da missão nova, por exemplo: Moedas do velho',
        botao: '+ Missão',
        aoCriar: (t) {
          if (ids.length >= 8) return;
          _id = idDeMissao(t, ids);
          gravar({...todas, _id!: {'nome': _corta(t, 40), 'objetivos': [novo()]}});
        },
      ),
      const SizedBox(height: 8),
      _rotulo('Começa com o bloco "começar a missão" e termina sozinha quando os objetivos chegam ao número. O quadro aparece no jogo.'),
      if (id != null) ...[
        const SizedBox(height: 12),
        CampoTexto(key: ValueKey('missao-$id-nome'), rotulo: 'Nome', largura: 80, valor: '${m['nome'] ?? id}', onValor: (t) => por('nome', _corta(t.trim().isEmpty ? id : t.trim(), 40))),
        const SizedBox(height: 6),
        for (var i = 0; i < objetivos.length; i++)
          _cartao([
            Row(children: [
              Expanded(child: Text('Objetivo ${i + 1}', style: TextStyle(fontSize: 12.5, fontWeight: FontWeight.w700, color: Cores.texto))),
              BotaoIcone(Icons.close,
                  key: ValueKey('objetivo-$i-tirar'), dica: 'Apagar este objetivo', onPressed: objetivos.length < 2 ? null : () => por('objetivos', [...objetivos]..removeAt(i))),
            ]),
            CampoTexto(
                key: ValueKey('objetivo-$id-$i-${objetivos.length}-texto'),
                rotulo: 'No quadro',
                largura: 80,
                valor: '${objetivos[i]['texto'] ?? ''}',
                onValor: (t) => porObjetivo(i, 'texto', _corta(t.trim().isEmpty ? 'Objetivo' : t.trim(), 30))),
            if (objetivos[i]['item'] == null)
              Padding(
                padding: const EdgeInsets.only(bottom: 4),
                child: Row(children: [
                  SizedBox(width: 80, child: _rotulo('Conta')),
                  Expanded(
                    child: Escolha(
                        chave: 'objetivo-$i-variavel',
                        valor: '${objetivos[i]['variavel']}',
                        opcoes: {for (final v in {...variaveis, '${objetivos[i]['variavel']}'}) v: v},
                        aoEscolher: (v) => porObjetivo(i, 'variavel', v)),
                  ),
                ]),
              )
            else
              Padding(padding: const EdgeInsets.only(bottom: 4), child: _rotulo('Conta o item ${objetivos[i]['item']}')),
            CampoNum(
                key: ValueKey('objetivo-$id-$i-${objetivos.length}-alvo'),
                rotulo: 'Até chegar a',
                largura: 80,
                inteiro: true,
                min: 1,
                max: 1000000,
                valor: numero(objetivos[i]['alvo'], 1),
                onValor: (v) => porObjetivo(i, 'alvo', v.round())),
          ]),
        Wrap(spacing: 6, runSpacing: 6, children: [
          Botao('+ Objetivo', key: const ValueKey('mais-objetivo'), onPressed: objetivos.length >= 3 ? null : () => por('objetivos', [...objetivos, novo()])),
          Botao('Apagar esta missão', key: const ValueKey('apagar-missao'), onPressed: () => gravar({...todas}..remove(id))),
        ]),
      ],
    ]);
  }
}
