// O JSON que o "Ver código" mostra: cores em #RRGGBB, imagens e letras do motor pelo nome curto, sem o que já é padrão, e
// várias chaves por linha. Só o que se vê muda: `abrir...` desfaz tudo antes de ir para a cena. Dart puro.
import 'dart:convert';

import 'ui_modelo.dart';

final _hex = RegExp(r'^#[0-9A-Fa-f]{6}$');
const _doDev = {'vars', 'dados'};

/// Troca as cores `[r, g, b]` (chaves que começam por `cor`) por `#RRGGBB`.
Object? curtoCores(Object? v) => _cores(v, (x) {
      if (x is! List || x.length != 3 || !x.every((n) => n is int && n >= 0 && n <= 255)) return x;
      return '#${[for (final n in x) (n as int).toRadixString(16).padLeft(2, '0')].join().toUpperCase()}';
    });

Object? abrirCores(Object? v) => _cores(v, (x) {
      if (x is! String || !_hex.hasMatch(x)) return x;
      final n = int.parse(x.substring(1), radix: 16);
      return <Object?>[n >> 16, (n >> 8) & 255, n & 255];
    });

Object? _cores(Object? v, Object? Function(Object?) troca) => switch (v) {
      Map m => <String, dynamic>{
          for (final e in m.entries)
            '${e.key}': _doDev.contains(e.key)
                ? e.value
                : '${e.key}'.startsWith('cor') && (e.value is List || e.value is String)
                    ? troca(e.value)
                    : _cores(e.value, troca)
        },
      List l => <Object?>[for (final x in l) _cores(x, troca)],
      _ => v,
    };

const _letras = {
  'negrito': fontePadrao,
  'normal': 'motor/padrao-normal.ttf',
  'italico': 'motor/padrao-italico.ttf',
  'negrito-italico': 'motor/padrao-negrito-italico.ttf',
};
const _imagens = {
  'quadrado': 'motor/quadrado.png',
  'arredondado': 'motor/arredondado.png',
  'circulo': 'motor/circulo.png',
  'bola': 'motor/bola.png',
  'aro': 'motor/aro.png',
};
const _daImagem = ['cor', 'canto', 'alfa', 'fatias'];
const _estados = ['hover', 'pressionado'];
const _padroes = <String, Object>{'x': 0, 'y': 0, 'opacidade': 1, 'visivel': true, 'ancora': 'topo_esq'};

String _nomeDe(Map<String, String> nomes, String caminho) => nomes.entries.where((e) => e.value == caminho).firstOrNull?.key ?? caminho;

/// O elemento da interface na forma curta.
Json curtoElemento(Json e) => curtoCores(_curto(copiar(e)! as Json))! as Json;

Json _curto(Json e) {
  for (final p in _padroes.entries) {
    if (e[p.key] == p.value) e.remove(p.key);
  }
  if (e['fonte'] is String) e['fonte'] = _nomeDe(_letras, e['fonte'] as String);
  final est = e['estilo'];
  final im = est is Json ? est['imagem'] : null;
  // Só encurta quando dá para voltar exatamente ao mesmo.
  final limpo = est is Json &&
      im is Json &&
      im['arquivo'] is String &&
      im.keys.every((k) => k == 'arquivo' || _daImagem.contains(k)) &&
      !_daImagem.any(est.containsKey) &&
      _estados.every((k) => e[k] is! Json || !_daImagem.any((e[k] as Json).containsKey));
  if (limpo) {
    final nome = _nomeDe(_imagens, im['arquivo'] as String);
    final arredondado = nome == 'arredondado';
    if (!arredondado || im['fatias'] == 24) {
      e['estilo'] = <String, dynamic>{
        'imagem': nome,
        for (final k in _daImagem)
          if (im[k] != null && !(arredondado && k == 'fatias')) k: im[k],
        for (final k in est.keys)
          if (k != 'imagem') k: est[k],
      };
      for (final k in _estados) {
        final v = e[k];
        final vi = v is Json ? v['imagem'] : null;
        if (v is Json && vi is Json && !vi.containsKey('arquivo') && vi.keys.every(_daImagem.contains)) {
          e[k] = <String, dynamic>{
            ...vi,
            for (final x in v.keys)
              if (x != 'imagem') x: v[x]
          };
        }
      }
    }
  }
  final f = e['filhos'];
  if (f is List) {
    e['filhos'] = <Object?>[for (final x in f) x is Json ? _curto(x) : x];
  }
  return e;
}

/// A forma curta de volta para a que vai na cena.
Json abrirElemento(Json e) => _abrir(abrirCores(e)! as Json);

Json _abrir(Json e) {
  if (e['fonte'] is String) e['fonte'] = _letras[e['fonte']] ?? e['fonte'];
  final est = e['estilo'];
  if (est is Json && est['imagem'] is String) {
    Json tirar(Json de) => <String, dynamic>{
          for (final k in _daImagem)
            if (de.containsKey(k)) k: de.remove(k)
        };
    final nome = est['imagem'] as String;
    final arquivo = _imagens[nome] ?? nome;
    final resto = tirar(est);
    est['imagem'] = <String, dynamic>{'arquivo': arquivo, if (nome == 'arredondado') 'fatias': 24, ...resto};
    for (final k in _estados) {
      final v = e[k];
      if (v is! Json || v.containsKey('imagem')) continue;
      final muda = tirar(v);
      if (muda.isNotEmpty) v['imagem'] = muda;
    }
  }
  final f = e['filhos'];
  if (f is List) {
    e['filhos'] = <Object?>[for (final x in f) x is Json ? _abrir(x) : x];
  }
  return e;
}

/// Erro para quem escreveu um nome que não existe; `null` se está bom.
String? erroNoElemento(Object? v) {
  if (v is! Json) return 'Precisa ser um objeto { }';
  final est = v['estilo'];
  final im = est is Json ? est['imagem'] : null;
  if (im is String && !_imagens.containsKey(im) && !im.toLowerCase().endsWith('.png')) {
    return 'Imagem "$im" não existe: use ${_imagens.keys.join(', ')} ou um .png do projeto';
  }
  final f = v['filhos'];
  if (f is List) {
    for (final x in f) {
      final erro = erroNoElemento(x);
      if (erro != null) return erro;
    }
  }
  return null;
}

/// JSON com várias chaves por linha enquanto couberem em [largura].
String compacto(Object? v, {int largura = 84}) {
  String um(Object? x) => switch (x) {
        Map m => m.isEmpty ? '{}' : '{ ${[for (final e in m.entries) '${jsonEncode('${e.key}')}: ${um(e.value)}'].join(', ')} }',
        List l => '[${[for (final i in l) um(i)].join(', ')}]',
        _ => jsonEncode(x),
      };
  String ver(Object? x, int recuo) {
    final curto = um(x);
    if (x is! Map && x is! List || recuo + curto.length <= largura) return curto;
    final dentro = recuo + 2;
    final itens = x is Map
        ? [for (final e in x.entries) (e.value is! Map && e.value is! List, '${jsonEncode('${e.key}')}: ${ver(e.value, dentro)}')]
        : [for (final i in x as List) (i is! Map && i is! List, ver(i, dentro))];
    final linhas = <String>[];
    var junta = false; // a última linha aceita mais um valor simples?
    for (final (simples, t) in itens) {
      if (simples && junta && dentro + linhas.last.length + 2 + t.length < largura) {
        linhas.last = '${linhas.last}, $t';
      } else {
        linhas.add(t);
      }
      junta = simples;
    }
    final margem = ' ' * dentro;
    final (abre, fecha) = x is Map ? ('{', '}') : ('[', ']');
    return '$abre\n${linhas.map((l) => '$margem$l').join(',\n')}\n${' ' * recuo}$fecha';
  }

  return ver(v, 0);
}
