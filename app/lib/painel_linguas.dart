// Página "Línguas" do menu ☰ → Jogo: os textos do jogo à esquerda, a tradução à direita.
import 'dart:convert';

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'forms_jogo.dart' show Escolha;
import 'linguas.dart';
import 'tema.dart';

class PainelLinguas extends StatefulWidget {
  const PainelLinguas({super.key, required this.raiz, required this.cena, required this.aoJogar, required this.aviso});

  /// Pasta do projeto.
  final String raiz;

  /// A cena aberta, com o que ainda não se salvou.
  final String Function() cena;
  final void Function(String lingua) aoJogar;
  final void Function(String texto, {bool erro}) aviso;
  @override
  State<PainelLinguas> createState() => _PainelLinguasState();
}

class _PainelLinguasState extends State<PainelLinguas> {
  static const _porVez = 60;
  late final Traducoes _t;
  late final Set<String> _doJogo;
  String? _erro;
  late String _lingua;
  String _busca = '';
  bool _soFalta = false;
  int _mostra = _porVez;

  /// Os que estavam por traduzir ao ligar "só os que faltam": não somem da vista enquanto se escreve.
  Set<String> _faltavam = {};
  final _novo = TextEditingController();

  /// Muda quando se cola: os campos leem tudo de novo.
  int _volta = 0;

  @override
  void initState() {
    super.initState();
    try {
      _t = Traducoes.ler(widget.raiz);
      _doJogo = {...textosDaCena(jsonDecode(widget.cena())), ...textosDoProjeto(widget.raiz)};
    } catch (e) {
      _t = Traducoes();
      _doJogo = {};
      _erro = e is Exception && '$e'.contains('estragado') ? 'O assets/linguas.json do projeto está estragado. Corrija-o ou apague-o e abra esta página de novo.' : 'Não deu para ler os textos do projeto: $e';
    }
    _lingua = _outras.first;
  }

  @override
  void dispose() {
    _novo.dispose();
    super.dispose();
  }

  List<String> get _outras => [for (final l in const ['en', 'es', 'pt']) if (l != _t.base) l];
  List<String> get _todos => [..._doJogo, for (final k in _t.textos.keys) if (!_doJogo.contains(k)) k];

  void _gravar() {
    try {
      _t.gravar(widget.raiz);
    } catch (e) {
      widget.aviso('Não deu para gravar as traduções: $e', erro: true);
    }
    if (mounted) setState(() {});
  }

  void _filtrar(bool so) => setState(() {
        _soFalta = so;
        _mostra = _porVez;
        _faltavam = {for (final t in _todos) if (_t.de(t, _lingua) == null) t};
      });

  Future<void> _copiar() async {
    final l = _t.lista(_todos, _lingua);
    if (l.isEmpty) return widget.aviso('Não falta nenhum texto em ${nomesDasLinguas[_lingua]!.toLowerCase()}.');
    await Clipboard.setData(ClipboardData(text: l));
    widget.aviso('Copiados. Escreva a tradução depois do “=” e use Colar traduções.');
  }

  Future<void> _colar() async {
    final c = (await Clipboard.getData(Clipboard.kTextPlain))?.text ?? '';
    if (!mounted) return;
    final n = _t.colar(c, _todos.toSet(), _lingua);
    if (n == 0) return widget.aviso('Nada para colar: cada linha precisa de ser “texto do jogo = tradução”.', erro: true);
    _volta++;
    _gravar();
    widget.aviso(n == 1 ? '1 tradução colada.' : '$n traduções coladas.');
  }

  void _juntar() {
    final t = _novo.text;
    if (t.trim().isEmpty) return;
    _novo.clear();
    // Fica na lista mesmo por traduzir, até fechar a página.
    setState(() {
      _doJogo.add(t);
      _busca = '';
      _faltavam.add(t);
      _mostra = _todos.length;
    });
  }

  @override
  Widget build(BuildContext context) {
    final fraco = TextStyle(fontSize: 12.5, color: Cores.fraco, height: 1.4);
    if (_erro != null) return Text(_erro!, style: TextStyle(fontSize: 13, color: Cores.erro));
    final todos = _todos, prontos = todos.where((t) => _t.de(t, _lingua) != null).length;
    final b = _busca.toLowerCase();
    final vistos = [
      for (final t in todos)
        if ((!_soFalta || _faltavam.contains(t)) && (b.isEmpty || t.toLowerCase().contains(b) || (_t.de(t, _lingua) ?? '').toLowerCase().contains(b))) t,
    ];
    return Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
      Text('O jogo abre na língua de quem joga. O que não tiver tradução aparece como está.', style: fraco),
      const SizedBox(height: 12),
      Row(children: [
        Text('O jogo está em', style: fraco),
        const SizedBox(width: 8),
        SizedBox(
          width: 120,
          child: Escolha(
            chave: 'lingua-base',
            valor: nomesDasLinguas.containsKey(_t.base) ? _t.base : 'pt',
            opcoes: nomesDasLinguas,
            aoEscolher: (v) {
              _t.base = v;
              if (_lingua == v) _lingua = _outras.first;
              _gravar();
            },
          ),
        ),
        const SizedBox(width: 18),
        Text('Traduzir para', style: fraco),
        const SizedBox(width: 8),
        for (final l in _outras) ...[
          Botao(nomesDasLinguas[l]!, key: ValueKey('lingua-$l'), ativo: l == _lingua, onPressed: () {
            _lingua = l;
            _filtrar(_soFalta);
          }),
          const SizedBox(width: 4),
        ],
      ]),
      const SizedBox(height: 14),
      if (todos.isEmpty)
        Text('Ainda não há textos no jogo. Os dos menus, da interface, dos diálogos e dos scripts aparecem aqui.', style: fraco)
      else ...[
        Wrap(spacing: 6, runSpacing: 6, crossAxisAlignment: WrapCrossAlignment.center, children: [
          SizedBox(
            width: 180,
            child: TextField(
              key: const ValueKey('lingua-busca'),
              style: TextStyle(fontSize: 12.5, color: Cores.texto),
              decoration: _campo('Procurar'),
              onChanged: (v) => setState(() {
                _busca = v.trim();
                _mostra = _porVez;
              }),
            ),
          ),
          Botao('Só os que faltam', key: const ValueKey('lingua-falta'), ativo: _soFalta, onPressed: () => _filtrar(!_soFalta)),
          Botao('Copiar os que faltam', key: const ValueKey('lingua-copiar'), onPressed: _copiar),
          Botao('Colar traduções', key: const ValueKey('lingua-colar'), onPressed: _colar),
        ]),
        const SizedBox(height: 10),
        Row(children: [
          Expanded(child: Text(prontos == todos.length ? 'Tudo traduzido' : '$prontos de ${todos.length} traduzidos', style: fraco)),
          Botao('Jogar em ${nomesDasLinguas[_lingua]!.toLowerCase()}', key: const ValueKey('lingua-jogar'), destaque: true, onPressed: () => widget.aoJogar(_lingua)),
        ]),
        const SizedBox(height: 10),
        for (final t in vistos.take(_mostra))
          _Linha(
            key: ValueKey('texto-$_lingua-$_volta-$t'),
            original: t,
            traducao: _t.de(t, _lingua) ?? '',
            aoMudar: (v) {
              _t.por(t, _lingua, comOsEspacosDe(t, v));
              _gravar();
            },
          ),
        if (vistos.isEmpty) Text(_soFalta && _busca.isEmpty ? 'Não falta nenhum.' : 'Nenhum texto com “$_busca”.', style: fraco),
        if (vistos.length > _mostra)
          Align(alignment: Alignment.centerLeft, child: Botao('Mostrar mais ${vistos.length - _mostra}', onPressed: () => setState(() => _mostra += _porVez * 2))),
      ],
      const SizedBox(height: 16),
      Text('Um texto que não está na lista, como o de uma variável: escreva-o aqui e use o bloco “traduzir” no script.', style: fraco),
      const SizedBox(height: 6),
      Row(children: [
        Expanded(
          child: TextField(
            key: const ValueKey('lingua-novo'),
            controller: _novo,
            style: TextStyle(fontSize: 12.5, color: Cores.texto),
            decoration: _campo('Texto como está no jogo'),
            onSubmitted: (_) => _juntar(),
          ),
        ),
        const SizedBox(width: 6),
        Botao('Juntar', key: const ValueKey('lingua-juntar'), onPressed: _juntar),
      ]),
    ]);
  }
}

InputDecoration _campo(String dica, {bool alerta = false}) => InputDecoration(
      isDense: true,
      hintText: dica,
      hintStyle: TextStyle(fontSize: 12.5, color: Cores.fraco),
      contentPadding: const EdgeInsets.symmetric(horizontal: 8, vertical: 8),
      filled: true,
      fillColor: Cores.campo,
      enabledBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide(color: alerta ? Cores.erro : Cores.linha)),
      focusedBorder: OutlineInputBorder(borderRadius: BorderRadius.circular(5), borderSide: BorderSide(color: alerta ? Cores.erro : Cores.acento)),
    );

class _Linha extends StatefulWidget {
  const _Linha({super.key, required this.original, required this.traducao, required this.aoMudar});
  final String original, traducao;
  final void Function(String) aoMudar;
  @override
  State<_Linha> createState() => _LinhaState();
}

class _LinhaState extends State<_Linha> {
  late final _c = TextEditingController(text: widget.traducao.trim());

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) {
    final v = _c.text.trim(), mal = v.isEmpty ? '' : variaveisDiferentes(widget.original, v);
    return Padding(
      padding: const EdgeInsets.only(bottom: 6),
      child: Row(crossAxisAlignment: CrossAxisAlignment.start, children: [
        Expanded(
          child: Padding(
            padding: const EdgeInsets.only(top: 7, right: 12),
            child: Text(widget.original.trim(), maxLines: 4, overflow: TextOverflow.ellipsis, style: const TextStyle(fontSize: 12.5, height: 1.35)),
          ),
        ),
        Expanded(
          child: Column(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            TextField(
              controller: _c,
              minLines: 1,
              maxLines: 4,
              style: TextStyle(fontSize: 12.5, color: Cores.texto),
              decoration: _campo('Sem tradução', alerta: mal.isNotEmpty),
              onChanged: widget.aoMudar,
            ),
            if (mal.isNotEmpty) Padding(padding: const EdgeInsets.only(top: 3), child: Text(mal, style: TextStyle(fontSize: 11.5, color: Cores.erro))),
          ]),
        ),
      ]),
    );
  }
}
