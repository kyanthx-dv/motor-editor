// Armas e menus do jogo em campos, sem JSON. O que o formulário não conhece fica como estava. Os limites são os do player.
import 'package:flutter/material.dart';

import 'cor.dart';
import 'interface.dart';
import 'tema.dart';
import 'ui_modelo.dart' show Json, numero;

Object _redondo(double v) => v == v.roundToDouble() ? v.round() : v;

/// Armas para começar: cada uma já funciona como está.
const armasProntas = <(String, String, IconData, Json)>[
  ('espada', 'Espada', Icons.gavel, {'nome': 'Espada', 'tipo': 'corpo', 'dano': 1, 'knockback': 300, 'cadencia': 0.4, 'alcance': 36, 'arco': 150}),
  ('pistola', 'Pistola', Icons.adjust, {
    'nome': 'Pistola', 'tipo': 'distancia', 'dano': 1, 'knockback': 160, 'cadencia': 0.3, 'municao': 8, 'recarga': 1.1,
    'projetil': {'velocidade': 420, 'alcance': 320, 'tamanho': 6, 'cor': [255, 236, 130]},
  }),
  ('espingarda', 'Espingarda', Icons.scatter_plot_outlined, {
    'nome': 'Espingarda', 'tipo': 'distancia', 'dano': 1, 'knockback': 260, 'cadencia': 0.85, 'municao': 4, 'recarga': 1.8,
    'projetil': {'velocidade': 400, 'alcance': 170, 'tamanho': 5, 'cor': [255, 200, 110], 'quantidade': 5, 'espalhamento': 34},
  }),
  ('metralhadora', 'Metralhadora', Icons.more_horiz, {
    'nome': 'Metralhadora', 'tipo': 'distancia', 'dano': 1, 'knockback': 60, 'cadencia': 0.09, 'municao': 30, 'recarga': 2,
    'projetil': {'velocidade': 520, 'alcance': 360, 'tamanho': 4, 'cor': [255, 244, 180], 'espalhamento': 6},
  }),
  ('arco', 'Arco', Icons.north_east, {
    'nome': 'Arco', 'tipo': 'distancia', 'dano': 2, 'knockback': 120, 'cadencia': 0.7,
    'projetil': {'velocidade': 360, 'alcance': 420, 'tamanho': 6, 'cor': [214, 178, 120], 'atravessa': true},
  }),
];

/// `estado.armas`: lista à esquerda, os números da escolhida à direita.
class PainelArmas extends StatefulWidget {
  const PainelArmas({super.key, required this.ler, required this.aoMudar, this.sons = const [], this.pedirImagem});
  final Json Function() ler;
  final void Function(Json) aoMudar;
  final List<String> sons;

  /// Escolhe uma imagem do projeto; nulo quando não há projeto.
  final Future<String?> Function()? pedirImagem;
  @override
  State<PainelArmas> createState() => _PainelArmasState();
}

class _PainelArmasState extends State<PainelArmas> {
  String? _id;

  void _gravar(Json armas) {
    widget.aoMudar(armas);
    setState(() {});
  }

  void _nova((String, String, IconData, Json) p) {
    final m = Json.of(widget.ler());
    var id = p.$1;
    for (var i = 2; m.containsKey(id); i++) {
      id = '${p.$1}$i';
    }
    m[id] = p.$4;
    _id = id;
    _gravar(m);
  }

  @override
  Widget build(BuildContext context) {
    final armas = widget.ler();
    if (!armas.containsKey(_id)) _id = armas.keys.firstOrNull;
    final id = _id, a = armas[id] is Map ? Json.from(armas[id] as Map) : <String, dynamic>{};
    void por(String k, Object? v) {
      final n = {...a};
      v == null ? n.remove(k) : n[k] = v;
      _gravar({...armas, id!: n});
    }

    final bala = a['projetil'] is Map ? Json.from(a['projetil'] as Map) : <String, dynamic>{};
    void porBala(String k, Object? v) => por('projetil', {...bala, k: v});
    final mao = a['na_mao'] is Map ? Json.from(a['na_mao'] as Map) : <String, dynamic>{};
    final imagem = mao['imagem'] is String ? mao['imagem'] as String : '';
    Widget daMao(String k, String rotulo, double padrao, {double min = 0, double max = 200}) => CampoNum(
          key: ValueKey('arma-$id-mao-$k'),
          rotulo: rotulo,
          largura: 150,
          valor: numero(mao[k], padrao),
          min: min,
          max: max,
          onValor: (v) => por('na_mao', {...mao, k: _redondo(v)}),
        );
    Widget num_(String k, String rotulo, double padrao, {double min = 0, double max = 2000, bool daBala = false}) => CampoNum(
          key: ValueKey('arma-$id-$k'),
          rotulo: rotulo,
          largura: 150,
          valor: numero((daBala ? bala : a)[k], padrao),
          min: min,
          max: max,
          onValor: (v) => daBala ? porBala(k, _redondo(v)) : por(k, _redondo(v)),
        );
    Widget som(String k, String rotulo) => Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            SizedBox(width: 150, child: Text(rotulo, style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
            Expanded(
              child: Escolha(
                  chave: 'arma-$id-$k',
                  valor: a[k] is String ? a[k] as String : '',
                  opcoes: {'': 'nenhum', for (final s in widget.sons) s: s, if (a[k] is String) a[k] as String: a[k] as String},
                  aoEscolher: (v) => por(k, v.isEmpty ? null : v)),
            ),
          ]),
        );
    final longe = a['tipo'] == 'distancia';
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (final e in armas.entries)
          Botao(e.value is Map ? '${(e.value as Map)['nome'] ?? e.key}' : e.key,
              key: ValueKey('arma-${e.key}'), ativo: e.key == id, onPressed: () => setState(() => _id = e.key)),
      ]),
      const SizedBox(height: 12),
      Text('Adicionar', style: TextStyle(fontSize: 12, color: Cores.fraco)),
      const SizedBox(height: 5),
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (final p in armasProntas) Botao('+ ${p.$2}', key: ValueKey('nova-${p.$1}'), onPressed: armas.length >= 128 ? null : () => _nova(p)),
      ]),
      const SizedBox(height: 6),
      Text('Depois, no objeto que usa a arma: Adicionar componente → Armas. Quem leva dano precisa de Vida.',
          style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      if (id != null) ...[
        const SizedBox(height: 12),
        Divider(height: 1, color: Cores.linha),
        const SizedBox(height: 12),
        CampoTexto(
            key: ValueKey('arma-$id-nome'), rotulo: 'Nome', largura: 150, valor: '${a['nome'] ?? id}', onValor: (t) => por('nome', t.trim().isEmpty ? id : t.trim())),
        Padding(
          padding: const EdgeInsets.only(bottom: 6),
          child: Wrap(spacing: 4, children: [
            Botao('Corpo a corpo', ativo: !longe, onPressed: () => por('tipo', 'corpo')),
            Botao('À distância',
                key: const ValueKey('arma-distancia'),
                ativo: longe,
                onPressed: () => _gravar({...armas, id: {...a, 'tipo': 'distancia', if (bala.isEmpty) 'projetil': armasProntas[1].$4['projetil']}})),
          ]),
        ),
        num_('dano', 'Dano', 1, max: 1000),
        num_('cadencia', 'Segundos entre ataques', 0.4, min: 0.05, max: 10),
        num_('knockback', 'Empurrão', 0),
        if (!longe) ...[
          num_('alcance', 'Alcance', 34, min: 10, max: 300),
          num_('arco', 'Abertura do golpe (graus)', 120, min: 10, max: 360),
        ] else ...[
          num_('velocidade', 'Velocidade da bala', 420, min: 50, daBala: true),
          num_('alcance', 'Até onde vai', 300, min: 20, max: 3000, daBala: true),
          num_('tamanho', 'Tamanho da bala', 6, min: 2, max: 40, daBala: true),
          num_('quantidade', 'Balas por tiro', 1, min: 1, max: 12, daBala: true),
          num_('espalhamento', 'Espalhar (graus)', 0, max: 180, daBala: true),
          CampoCor(
            key: ValueKey('arma-$id-cor'),
            rotulo: 'Cor da bala',
            valor: bala['cor'] is List ? [for (final x in bala['cor'] as List) numero(x).round()] : null,
            onValor: (c) => porBala('cor', c),
          ),
          num_('municao', 'Munição (0 = sem fim)', 0, max: 999),
          if (a['municao'] != null && a['municao'] != 0) num_('recarga', 'Segundos para recarregar', 1, max: 10),
          Align(
            alignment: Alignment.centerLeft,
            child: Botao('Atravessa os alvos: ${bala['atravessa'] == true ? 'sim' : 'não'}',
                ativo: bala['atravessa'] == true, onPressed: () => porBala('atravessa', bala['atravessa'] != true)),
          ),
          const SizedBox(height: 4),
        ],
        som('som_disparo', 'Som do ataque'),
        som('som_acerto', 'Som ao acertar'),
        const SizedBox(height: 10),
        Text('Na mão', style: tituloDialogo()),
        const SizedBox(height: 3),
        Text('O desenho gira com a mira. A imagem deve olhar para a direita; se não, acerte no giro (espada em pé: 90).',
            style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
        const SizedBox(height: 6),
        Row(children: [
          SizedBox(width: 150, child: Text('Imagem', style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
          Flexible(
            child: Botao(imagem.isEmpty ? 'Escolher…' : imagem.split('/').last,
                key: const ValueKey('arma-imagem'),
                dica: widget.pedirImagem == null ? 'Precisa de um projeto' : 'PNG da arma',
                onPressed: widget.pedirImagem == null
                    ? null
                    : () async {
                        final i = await widget.pedirImagem!();
                        if (i != null && i.isNotEmpty && mounted) por('na_mao', {...mao, 'imagem': i});
                      }),
          ),
          if (imagem.isNotEmpty) ...[
            const SizedBox(width: 6),
            Botao('Tirar', key: const ValueKey('arma-sem-imagem'), onPressed: () => por('na_mao', null)),
          ],
        ]),
        const SizedBox(height: 6),
        if (imagem.isNotEmpty) ...[
          daMao('distancia', 'Distância do corpo', 14),
          daMao('altura', 'Sobe ou desce', 0, min: -200),
          daMao('escala', 'Tamanho (vezes)', 1, min: 0.05, max: 20),
          daMao('giro', 'Giro (graus)', 0, min: -360, max: 360),
        ],
        const SizedBox(height: 8),
        Align(
          alignment: Alignment.centerLeft,
          child: Botao('Apagar esta arma', key: const ValueKey('apagar-arma'), onPressed: () => _gravar({...armas}..remove(id))),
        ),
      ],
    ]);
  }
}

/// `municao: 0` no formulário quer dizer sem fim, que no jogo é não ter o campo.
Json armasParaOJogo(Json armas) => {
      for (final e in armas.entries)
        e.key: e.value is Map && (e.value as Map)['municao'] == 0 ? ({...(e.value as Map)}..remove('municao')) : e.value,
    };

/// O que um botão de menu faz.
const acoesDeMenu = <String, String>{
  'jogar': 'jogar',
  'continuar': 'continuar',
  'reiniciar': 'recomeçar',
  'carregar': 'continuar do jogo salvo',
  'novo_jogo': 'começar do zero',
  'voltar': 'voltar',
  'tela_cheia': 'tela cheia',
  'resolucao': 'resolução',
  'volume': 'volume',
  'sair': 'sair do jogo',
};

const _botoesNovos = {
  'principal': [{'texto': 'Jogar', 'acao': 'jogar'}, {'texto': 'Sair', 'acao': 'sair'}],
  'pausa': [{'texto': 'Continuar', 'acao': 'continuar'}, {'texto': 'Recomeçar', 'acao': 'reiniciar'}, {'texto': 'Volume: {valor}', 'acao': 'volume'}],
  'config': [{'texto': 'Volume: {valor}', 'acao': 'volume'}, {'texto': 'Tela cheia: {valor}', 'acao': 'tela_cheia'}, {'texto': 'Voltar', 'acao': 'voltar'}],
};
const _titulosNovos = {'principal': 'Meu jogo', 'pausa': 'Pausado', 'config': 'Configurações'};
const _nomesDasTelas = {'principal': 'Início', 'pausa': 'Pausa', 'config': 'Configurações'};

/// `estado.menus`: início, pausa e configurações.
class PainelMenus extends StatefulWidget {
  const PainelMenus({super.key, required this.ler, required this.aoMudar});
  final Json Function() ler;

  /// Vazio = o jogo fica sem menus próprios.
  final void Function(Json) aoMudar;
  @override
  State<PainelMenus> createState() => _PainelMenusState();
}

class _PainelMenusState extends State<PainelMenus> {
  String _tela = 'principal';

  @override
  Widget build(BuildContext context) {
    final m = widget.ler();
    final telas = m['telas'] is Map ? Json.from(m['telas'] as Map) : <String, dynamic>{};
    final nomes = {..._nomesDasTelas, for (final k in telas.keys) if (!_nomesDasTelas.containsKey(k)) k: k};
    void gravar(Json novas) {
      final n = {...m, 'telas': novas};
      // Uma tela que saiu não pode continuar sendo aberta por ninguém.
      for (final (chave, tela) in [('inicio', 'principal'), ('pausa', 'pausa')]) {
        if (!novas.containsKey(n[chave])) n.remove(chave);
        if (novas.containsKey(tela)) n[chave] ??= tela;
      }
      for (final e in novas.entries) {
        final t = e.value;
        if (t is Map && t['botoes'] is List) {
          novas[e.key] = {
            ...t,
            'botoes': [
              for (final b in t['botoes'] as List)
                if (b is! Map || !'${b['acao']}'.startsWith('menu:') || novas.containsKey('${b['acao']}'.substring(5))) b,
            ],
          };
        }
      }
      widget.aoMudar(novas.isEmpty ? {} : n);
      setState(() {});
    }

    final t = telas[_tela] is Map ? Json.from(telas[_tela] as Map) : null;
    final botoes = t?['botoes'] is List ? [...t!['botoes'] as List] : <dynamic>[];
    void porTela(String k, Object v) => gravar({...telas, _tela: {...t!, k: v}});
    void porBotao(int i, String k, String v) => porTela('botoes', [...botoes]..[i] = {...(botoes[i] as Map), k: v});
    final acoes = {...acoesDeMenu, for (final k in telas.keys) if (k != _tela) 'menu:$k': 'abrir ${nomes[k]}'};
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Wrap(spacing: 4, runSpacing: 4, children: [
        for (final n in nomes.entries)
          Botao(telas.containsKey(n.key) ? n.value : '+ ${n.value}',
              key: ValueKey('menu-${n.key}'),
              ativo: n.key == _tela && t != null,
              onPressed: () {
                _tela = n.key;
                telas.containsKey(n.key)
                    ? setState(() {})
                    : gravar({...telas, n.key: {'titulo': _titulosNovos[n.key], 'botoes': _botoesNovos[n.key]}});
              }),
      ]),
      const SizedBox(height: 12),
      if (t == null)
        Text('Toque num menu acima para criar. Início abre antes do jogo; Pausa abre com Esc ou com o botão de pausa.',
            style: TextStyle(fontSize: 12, color: Cores.fraco))
      else ...[
        CampoTexto(key: ValueKey('menu-$_tela-titulo'), rotulo: 'Título', largura: 70, permiteVazio: true, valor: '${t['titulo'] ?? ''}', onValor: (v) => porTela('titulo', v)),
        const SizedBox(height: 6),
        for (var i = 0; i < botoes.length; i++)
          if (botoes[i] is Map)
            Padding(
              padding: const EdgeInsets.only(bottom: 4),
              child: Row(children: [
                Expanded(
                  child: CampoTexto(
                      key: ValueKey('menu-$_tela-$i-${botoes.length}'),
                      rotulo: 'Botão',
                      largura: 70,
                      valor: '${(botoes[i] as Map)['texto'] ?? ''}',
                      onValor: (v) => porBotao(i, 'texto', v)),
                ),
                const SizedBox(width: 8),
                SizedBox(
                  width: 170,
                  child: Escolha(
                      chave: 'menu-$_tela-$i-acao',
                      valor: '${(botoes[i] as Map)['acao']}',
                      opcoes: {...acoes, if (!acoes.containsKey((botoes[i] as Map)['acao'])) '${(botoes[i] as Map)['acao']}': '${(botoes[i] as Map)['acao']}'},
                      aoEscolher: (v) => porBotao(i, 'acao', v)),
                ),
                BotaoIcone(Icons.arrow_upward, dica: 'Subir', onPressed: i == 0 ? null : () => porTela('botoes', [...botoes]..insert(i - 1, botoes[i])..removeAt(i + 1))),
                BotaoIcone(Icons.close,
                    key: ValueKey('menu-$_tela-$i-tirar'), dica: 'Tirar', onPressed: botoes.length < 2 ? null : () => porTela('botoes', [...botoes]..removeAt(i))),
              ]),
            ),
        const SizedBox(height: 6),
        Wrap(spacing: 6, children: [
          Botao('+ Botão', key: const ValueKey('menu-mais'), onPressed: botoes.length >= 8 ? null : () => porTela('botoes', [...botoes, {'texto': 'Botão', 'acao': 'continuar'}])),
          Botao('Apagar este menu', key: const ValueKey('menu-apagar'), onPressed: () => gravar({...telas}..remove(_tela))),
        ]),
        const SizedBox(height: 8),
        Text('{valor} no texto mostra o volume, a tela cheia ou a resolução de agora.', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      ],
    ]);
  }
}

/// Uma opção entre poucas, em lista suspensa.
class Escolha extends StatelessWidget {
  const Escolha({super.key, required this.chave, required this.valor, required this.opcoes, required this.aoEscolher});
  final String chave, valor;
  final Map<String, String> opcoes;
  final void Function(String) aoEscolher;
  @override
  Widget build(BuildContext context) => Container(
        height: 28,
        padding: const EdgeInsets.only(left: 8),
        decoration: BoxDecoration(color: Cores.campo, borderRadius: BorderRadius.circular(5), border: Border.all(color: Cores.bordaCampo)),
        child: DropdownButtonHideUnderline(
          child: DropdownButton<String>(
            key: ValueKey(chave),
            value: valor,
            isExpanded: true,
            isDense: true,
            dropdownColor: Cores.painel,
            style: TextStyle(fontSize: 12.5, color: Cores.texto),
            items: [for (final o in opcoes.entries) DropdownMenuItem(value: o.key, child: Text(o.value, overflow: TextOverflow.ellipsis))],
            onChanged: (v) {
              if (v != null) aoEscolher(v);
            },
          ),
        ),
      );
}
