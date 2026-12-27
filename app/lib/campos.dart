// Componentes em campos (em vez de JSON). Só muda o que o usuário mexe: chaves que o formulário não conhece ficam
// como estavam, e o botão de editar continua abrindo o JSON inteiro. Os nomes e limites são os do runtime.
import 'package:flutter/material.dart';

import 'cor.dart';
import 'forms_jogo.dart' show Escolha;
import 'luz.dart';
import 'nivel.dart';
import 'tema.dart';
import 'ui_modelo.dart' show Json, numero, redondo;

const _comFormulario = {'Body', 'Controller', 'IA', 'vida', 'Coletavel', 'Etiquetas', 'Texto', 'Armas', 'Luz', 'Falar', 'Ritmo'};

bool temFormulario(String nome) => _comFormulario.contains(nome);

/// `"a, b"` -> `['a', 'b']`.
List<String> palavras(String t) => [
      for (final p in t.split(','))
        if (p.trim().isNotEmpty) p.trim()
    ];

/// Pontos de patrulha: `"10,20; 30,40"`. `null` se algum par está errado.
List<List<num>>? lerPontos(String t) {
  final r = <List<num>>[];
  for (final par in t.split(';')) {
    if (par.trim().isEmpty) continue;
    final xy = par.split(',').map((v) => num.tryParse(v.trim())).toList();
    if (xy.length != 2 || xy[0] == null || xy[1] == null) return null;
    r.add([xy[0]!, xy[1]!]);
  }
  return r;
}

/// Liga ou desliga um jeito de coletar, mantendo pelo menos um e os campos que o runtime exige para cada um.
Map<String, dynamic> alternarModoColeta(Map<String, dynamic> c, String modo) {
  final atual = c['modo'] is String ? [c['modo'] as String] : [...(c['modo'] as List? ?? const ['tocar']).cast<String>()];
  if (atual.contains(modo)) {
    if (atual.length == 1) return c;
    atual.remove(modo);
  } else {
    atual.add(modo);
  }
  final r = {...c, 'modo': atual};
  if (!atual.contains('ima')) r.remove('ima');
  if (atual.contains('botao')) r['botao'] ??= 'acao';
  return r;
}

class FormComponente extends StatelessWidget {
  const FormComponente({
    super.key,
    required this.chave,
    required this.nome,
    required this.valor,
    required this.onMudar,
    this.habilitado = true,
    this.posicao = (0, 0),
    this.nomes,
    this.aoPrecisar,
  });

  /// Nomes do jogo por fonte (`mapa`, `arma`…) e como criar uma variável que o componente usa.
  final List<String> Function(String fonte)? nomes;
  final void Function(String variavel)? aoPrecisar;

  /// Identifica objeto + componente nas chaves dos campos.
  final String chave, nome;
  final Object valor;
  final void Function(Object) onMudar;
  final bool habilitado;
  final (double, double) posicao;

  Map<String, dynamic> get _m => valor is Map ? Map<String, dynamic>.from(valor as Map) : <String, dynamic>{};

  void _por(String k, Object? v) {
    final m = _m;
    if (v == null) {
      m.remove(k);
    } else {
      m[k] = v;
    }
    onMudar(m);
  }

  Widget _numero(String k, String rotulo, double padrao, {double min = 0, double? max}) => CampoNum(
        key: ValueKey('campo-$chave-$k'),
        rotulo: rotulo,
        largura: 78,
        valor: _m[k] is num ? (_m[k] as num).toDouble() : padrao,
        min: min,
        max: max,
        habilitado: habilitado,
        onValor: (v) => _por(k, v == v.roundToDouble() ? v.round() : v),
      );

  Widget _texto(String k, String rotulo, {String padrao = ''}) => CampoTexto(
        key: ValueKey('campo-$chave-$k'),
        rotulo: rotulo,
        largura: 78,
        permiteVazio: true,
        valor: _m[k] is String ? _m[k] as String : padrao,
        habilitado: habilitado,
        onValor: (t) => _por(k, t.trim().isEmpty ? null : t.trim()),
      );

  Widget _opcoes(List<(String, String)> itens, bool Function(String) ativo, void Function(String) aoTocar) => Padding(
        padding: const EdgeInsets.only(bottom: 4),
        child: Wrap(spacing: 4, runSpacing: 4, children: [
          for (final i in itens)
            Botao(i.$2,
                key: ValueKey('op-$chave-${i.$1}'),
                ativo: ativo(i.$1),
                onPressed: habilitado ? () => aoTocar(i.$1) : null),
        ]),
      );

  /// Um campo raro: no modo simples só aparece à vista se já foi mudado.
  Widget _raro(List<String> chaves, Widget campo) => Avancado(campo, mudado: chaves.any((k) => _m[k] != null && _m[k] != false && _m[k] != 0));

  Widget _porcento(String k, String rotulo, double padrao, {double max = 100}) => CampoNum(
        key: ValueKey('campo-$chave-$k'),
        rotulo: rotulo,
        largura: 78,
        valor: numero(_m[k], padrao) * 100,
        inteiro: true,
        min: 0,
        max: max,
        habilitado: habilitado,
        onValor: (v) => _por(k, redondo(v / 100)),
      );

  Widget _simNao(String k, String rotulo) =>
      _opcoes([(k, '$rotulo: ${_m[k] == true ? 'sim' : 'não'}')], (_) => _m[k] == true, (_) => _por(k, _m[k] != true));

  List<Widget> _corpo() {
    final m = _m;
    final redondo = m['raio'] is num;
    final poligono = m.containsKey('pontos') || m.containsKey('forma');
    return [
      if (!poligono) ...[
        _opcoes([('ret', 'Retângulo'), ('circ', 'Círculo')], (v) => (v == 'circ') == redondo, (v) {
          final n = _m;
          if (v == 'circ' && !redondo) {
            n['raio'] = (((n.remove('w') as num?) ?? 32) / 2).round();
            n.remove('h');
          } else if (v == 'ret' && redondo) {
            final d = ((n.remove('raio') as num) * 2).round();
            n['w'] = d;
            n['h'] = d;
          }
          onMudar(n);
        }),
        if (redondo)
          _numero('raio', 'raio', 16, min: 1)
        else ...[
          _numero('w', 'largura', 32, min: 1),
          _numero('h', 'altura', 32, min: 1),
        ],
      ],
      _numero('massa', 'massa', 0),
      Text('massa 0 = parado (chão, parede)', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      _numero('elasticidade', 'quica', 0.3, max: 1),
      _raro(['amortecimento'], _numero('amortecimento', 'freio', 0)),
      _simNao('sensor', 'Só avisa (sensor)'),
      _raro(['semGravidade'], _simNao('semGravidade', 'Sem gravidade')),
    ];
  }

  List<Widget> _ia() {
    final m = _m;
    final modo = m['modo'] is String ? m['modo'] as String : 'parado';
    final pontos = m['pontos'] is List
        ? [for (final p in m['pontos'] as List) if (p is List && p.length == 2) '${p[0]},${p[1]}'].join('; ')
        : '';
    return [
      _opcoes([('perseguir', 'Perseguir'), ('fugir', 'Fugir'), ('patrulhar', 'Patrulhar'), ('parado', 'Parado')], (v) => v == modo, (v) {
        final n = _m..['modo'] = v;
        // Patrulha sem pontos é erro no jogo: nasce indo 100 para a direita e voltando.
        if (v == 'patrulhar' && (n['pontos'] is! List || (n['pontos'] as List).isEmpty)) {
          final x = posicao.$1.round(), y = posicao.$2.round();
          n['pontos'] = [[x, y], [x + 100, y]];
        }
        onMudar(n);
      }),
      _texto('alvo', 'alvo', padrao: 'jogador'),
      _numero('velocidade', 'velocidade', 80, max: 2000),
      _numero('ver', 'enxerga até', 0),
      Avancado(mudado: (m['parar_a'] ?? 4) != 4, _numero('parar_a', 'para a', 4)),
      if (m['eixo'] != 'x' && (nomes?.call('mapa') ?? const []).isNotEmpty)
        _raro(['mapa'], _opcoes([('', 'Linha reta'), for (final n in nomes!('mapa')) (n, 'Contorna $n')], (v) => v == (m['mapa'] ?? ''), (v) => _por('mapa', v.isEmpty ? null : v))),
      _raro(['eixo'], _opcoes([('x', 'Só para os lados (plataforma)')], (_) => m['eixo'] == 'x', (_) {
        final n = _m;
        n['eixo'] == 'x' ? n.remove('eixo') : n['eixo'] = 'x';
        if (n['eixo'] == 'x') n.remove('mapa');
        onMudar(n);
      })),
      if (modo == 'patrulhar') ...[
        CampoTexto(
          key: ValueKey('campo-$chave-pontos'),
          rotulo: 'pontos',
          largura: 78,
          valor: pontos,
          habilitado: habilitado,
          onValor: (t) {
            final p = lerPontos(t);
            if (p != null && p.isNotEmpty) _por('pontos', p);
          },
        ),
        Text('x,y; x,y', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
        _numero('esperar', 'espera (s)', 0, max: 60),
      ],
    ];
  }

  List<Widget> _coleta() {
    final m = _m;
    final modos = m['modo'] is String ? [m['modo']] : (m['modo'] is List ? m['modo'] as List : const ['tocar']);
    return [
      _opcoes([('tocar', 'Encostar'), ('ima', 'Ímã'), ('tecla', 'Tecla'), ('botao', 'Botão')], modos.contains,
          (v) => onMudar(alternarModoColeta(_m, v))),
      if (modos.contains('botao')) _texto('botao', 'botão'),
      _numero('distancia', 'distância', 24, min: 1, max: 400),
      _opcoes([('some', 'Some ao pegar: ${m['some'] == false ? 'não' : 'sim'}')], (_) => m['some'] != false,
          (_) => _por('some', m['some'] == false)),
    ];
  }

  List<Widget> _escrito() {
    final m = _m, borda = m['contorno'];
    List<int>? cor(Object? c) => c is List && c.length == 3 ? [for (final x in c) (x as num).round()] : null;
    return [
      _texto('texto', 'texto', padrao: ''),
      Text('{pontos} mostra a variável', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      _numero('tamanho', 'tamanho', 16, min: 4, max: 200),
      _raro(['dy'], _numero('dy', 'sobe/desce', 0, min: -2000, max: 2000)),
      _raro(['abreviar'], _opcoes([('abreviar', 'Números curtos (1K): ${m['abreviar'] == true ? 'sim' : 'não'}')], (_) => m['abreviar'] == true,
          (_) => _por('abreviar', m['abreviar'] == true ? null : true))),
      Avancado(_opcoes([('so', 'Só o texto, sem a caixa: ${m['so'] == true ? 'sim' : 'não'}')], (_) => m['so'] == true,
          (_) => _por('so', m['so'] == true ? null : true))),
      CampoCor(key: ValueKey('campo-$chave-cor'), rotulo: 'cor', valor: cor(m['cor']) ?? const [255, 255, 255], onValor: (c) => _por('cor', c)),
      _opcoes([('contorno', 'Contorno: ${borda is Map ? 'sim' : 'não'}')], (_) => borda is Map,
          (_) => _por('contorno', borda is Map ? null : {'grossura': 2, 'cor': [0, 0, 0]})),
      if (borda is Map)
        CampoCor(
            key: ValueKey('campo-$chave-cor-contorno'),
            rotulo: 'cor do contorno',
            valor: cor(borda['cor']) ?? const [0, 0, 0],
            onValor: (c) => _por('contorno', {...borda, 'cor': c})),
      FormNeon(valor: m['brilho'] is Json ? m['brilho'] as Json : null, chave: chave, habilitado: habilitado, onMudar: (b) => _por('brilho', b)),
    ];
  }

  List<Widget> _luz() {
    final m = _m;
    final cone = m['abertura'] is num, aponta = '${m['aponta'] ?? 'fixa'}';
    return [
      _opcoes([('volta', 'À volta'), ('lanterna', 'Lanterna')], (v) => (v == 'lanterna') == cone, (v) {
        final n = _m;
        if (v == 'lanterna') {
          n['abertura'] ??= 60;
          n['aponta'] ??= 'anda';
        } else {
          ['abertura', 'aponta', 'angulo'].forEach(n.remove);
        }
        onMudar(n);
      }),
      _numero('raio', 'alcance', 150, min: 1, max: 2000),
      CampoCor(
          key: ValueKey('campo-$chave-cor'),
          rotulo: 'cor',
          valor: m['cor'] is List ? [for (final x in m['cor'] as List) numero(x).round()] : corDaLuz,
          onValor: (c) => _por('cor', c)),
      _porcento('forca', 'força %', 1, max: 200),
      if (cone) ...[
        _numero('abertura', 'abertura °', 60, min: 5, max: 180),
        _opcoes([('anda', 'Para onde anda'), ('mouse', 'Mouse ou joystick'), ('fixa', 'Fixa')], (v) => v == aponta, (v) => _por('aponta', v)),
        if (aponta != 'mouse') _raro(aponta == 'fixa' ? ['aponta'] : ['angulo'], _numero('angulo', 'ângulo °', 0, min: -360, max: 360)),
      ],
      _raro(['tremor'], _porcento('tremor', 'treme %', 0)),
      _raro(['dx'], _numero('dx', 'desvio x', 0, min: -2000, max: 2000)),
      _raro(['dy'], _numero('dy', 'desvio y', 0, min: -2000, max: 2000)),
      Avancado(mudado: _m['ligada'] == false, _opcoes([('ligada', 'Começa acesa: ${m['ligada'] == false ? 'não' : 'sim'}')], (_) => m['ligada'] != false,
          (_) => _por('ligada', m['ligada'] == false ? null : false))),
    ];
  }

  List<Widget> _falar() {
    final m = _m, d = m['dialogo'];
    final todos = nomes?.call('dialogo') ?? const <String>[];
    final chamar = m['chamar'] is List ? [for (final c in m['chamar'] as List) '$c'] : ['${m['chamar'] ?? 'tecla'}'];
    return [
      if (d is List)
        Text('A fala muda conforme as condições (ver código)', style: TextStyle(fontSize: 11.5, color: Cores.fraco))
      else if (todos.isEmpty)
        Text('Crie a conversa no menu ☰ → Diálogos…', style: TextStyle(fontSize: 11.5, color: Cores.fraco))
      else
        Padding(
          padding: const EdgeInsets.only(bottom: 4),
          child: Row(children: [
            SizedBox(width: 78, child: Text('diálogo', style: TextStyle(fontSize: 11.5, color: Cores.fraco))),
            Expanded(
              child: IgnorePointer(
                ignoring: !habilitado,
                child: Escolha(
                    chave: 'campo-$chave-dialogo',
                    valor: '${d ?? ''}',
                    opcoes: {if (!todos.contains(d)) '${d ?? ''}': d == null || d == '' ? 'escolha…' : '$d (não existe)', for (final t in todos) t: t},
                    aoEscolher: (v) => _por('dialogo', v)),
              ),
            ),
          ]),
        ),
      Text('abre', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      _opcoes([('tecla', 'Tecla E'), ('toque', 'Toque nele'), ('botao', 'Botão na tela'), ('aproximacao', 'Ao chegar perto')], chamar.contains, (c) {
        if (chamar.contains(c) && chamar.length == 1) return;
        _por('chamar', chamar.contains(c) ? [for (final x in chamar) if (x != c) x] : [...chamar, c]);
      }),
      _numero('distancia', 'distância', 70, min: 10, max: 2000),
      _texto('texto', 'aviso', padrao: 'Falar'),
    ];
  }

  List<Widget> _armas() {
    final m = _m, tem = m['tem'] is List ? [...m['tem'] as List] : <Object?>[];
    final todas = {...?nomes?.call('arma'), for (final t in tem) '$t'}.toList();
    final mira = m['mira'];
    final modo = mira is Map ? (mira.containsKey('ponto') ? 'ponto' : (mira.containsKey('mais_proximo') ? 'mais_proximo' : 'outra')) : 'anda';
    return [
      if (todas.isEmpty)
        Text('Crie as armas no menu ☰ → Armas…', style: TextStyle(fontSize: 11.5, color: Cores.fraco))
      else ...[
        Text('tem estas armas', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
        _opcoes([for (final a in todas) (a, a)], tem.contains, (a) {
          tem.contains(a) ? tem.remove(a) : tem.add(a);
          final n = _m..['tem'] = tem;
          if (!tem.contains(n['atual'])) n.remove('atual');
          onMudar(n);
        }),
      ],
      Text('mira', style: TextStyle(fontSize: 11.5, color: Cores.fraco)),
      _opcoes([('anda', 'Para onde anda'), ('ponto', 'Mouse ou toque'), ('mais_proximo', 'O mais perto')], (v) => v == modo, (v) {
        if (v == 'ponto') ['mouse_x', 'mouse_y'].forEach(aoPrecisar ?? (_) {});
        _por('mira', switch (v) {
          'ponto' => {'ponto': {'x': 'mouse_x', 'y': 'mouse_y'}},
          'mais_proximo' => {'mais_proximo': {'alcance': 240}},
          _ => null,
        });
      }),
      _opcoes([('botao', 'Ataca no botão'), ('automatico', 'Ataca sozinho')], (v) => v == (m['disparo'] ?? 'botao'),
          (v) => _por('disparo', v == 'botao' ? null : v)),
    ];
  }

  @override
  Widget build(BuildContext context) {
    final campos = switch (nome) {
      'Texto' => _escrito(),
      'Armas' => _armas(),
      'Falar' => _falar(),
      'Luz' => _luz(),
      'Body' => _corpo(),
      'IA' => _ia(),
      'Coletavel' => _coleta(),
      'Controller' => [
          _numero('velMax', 'velocidade', 300),
          Avancado(_numero('aceleracao', 'aceleração', 1500)),
        ],
      'vida' => [
          _numero('atual', 'vida', 100),
          _numero('max', 'máximo', 100, min: 1),
          _simNao('invencivel', 'Invencível'),
        ],
      'Ritmo' => [
          CampoNum(
            key: ValueKey('campo-$chave-valor'),
            rotulo: 'velocidade %',
            largura: 78,
            valor: numero(_m['valor'], 1) * 100,
            min: 0,
            max: 400,
            habilitado: habilitado,
            onValor: (v) => _por('valor', redondo(v) / 100),
          ),
          Text('100 é o normal, 50 é câmera lenta, 0 fica parado. Vale só para este objeto: movimento, animação, IA e script.',
              style: TextStyle(fontSize: 11, color: Cores.fraco, height: 1.35)),
        ],
      'Etiquetas' => [
          CampoTexto(
            key: ValueKey('campo-$chave-lista'),
            rotulo: 'nomes',
            largura: 78,
            permiteVazio: true,
            valor: valor is List ? (valor as List).join(', ') : '',
            habilitado: habilitado,
            onValor: (t) => onMudar(palavras(t)),
          ),
        ],
      _ => const <Widget>[],
    };
    return Campos('rec:$nome', campos);
  }
}
