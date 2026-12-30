// A tradução do jogo (`assets/linguas.json`, lido pelo motor em `linguas.rs`). Sem interface: a página é
// `painel_linguas.dart`.
import 'dart:convert';
import 'dart:io';

import 'blocos.dart' show temLetras;
import 'rankings.dart';

/// As línguas da app da Veyra; o motor aceita qualquer uma.
const nomesDasLinguas = {'pt': 'Português', 'en': 'Inglês', 'es': 'Espanhol'};

final _sep = Platform.pathSeparator;

class Traducoes {
  Traducoes({this.base = 'pt', Map<String, Map<String, String>>? textos}) : textos = textos ?? {};

  /// A língua em que o jogo foi escrito.
  String base;

  /// Texto como está no jogo → língua → tradução.
  final Map<String, Map<String, String>> textos;

  static File arquivo(String raiz) => File(['$raiz', 'assets', 'linguas.json'].join(_sep));

  /// Um arquivo estragado é erro: gravar por cima perdia o trabalho de quem traduziu.
  static Traducoes ler(String raiz) {
    final f = arquivo(raiz);
    if (!f.existsSync()) return Traducoes();
    final Object? j;
    try {
      j = jsonDecode(f.readAsStringSync());
    } on FormatException {
      throw const FileSystemException('O assets/linguas.json do projeto está estragado: corrija-o ou apague-o');
    }
    final t = Traducoes();
    if (j is! Map) return t;
    if (j['base'] is String) t.base = j['base'] as String;
    if (j['textos'] case final Map m) {
      for (final e in m.entries) {
        if (e.value case final Map l) t.textos['${e.key}'] = {for (final x in l.entries) if (x.value is String) '${x.key}': x.value as String};
      }
    }
    return t;
  }

  /// Sem nada traduzido não fica arquivo nenhum.
  void gravar(String raiz) {
    final f = arquivo(raiz);
    if (textos.isEmpty && base == 'pt') {
      if (f.existsSync()) f.deleteSync();
      return;
    }
    f.parent.createSync(recursive: true);
    final novo = File('${f.path}.novo')..writeAsStringSync('${const JsonEncoder.withIndent('  ').convert({'base': base, 'textos': textos})}\n', flush: true);
    novo.renameSync(f.path);
  }

  String? de(String texto, String lingua) => textos[texto]?[lingua];

  void por(String texto, String lingua, String traducao) {
    final t = traducao.trim();
    if (t.isEmpty) {
      textos[texto]?.remove(lingua);
      if (textos[texto]?.isEmpty ?? false) textos.remove(texto);
    } else {
      (textos[texto] ??= {})[lingua] = traducao;
    }
  }

  /// Os que faltam, um por linha, para mandar a quem traduz.
  String lista(Iterable<String> doJogo, String lingua) => [for (final t in doJogo) if (de(t, lingua) == null) '${_linha(t)} = '].join('\n');

  /// Lê de volta a [lista] preenchida. Só entram textos que o jogo tem; devolve quantos entraram.
  int colar(String texto, Set<String> doJogo, String lingua) {
    var n = 0;
    for (final l in const LineSplitter().convert(texto)) {
      // O próprio texto pode ter " = ": vale o primeiro corte que dá um texto do jogo.
      for (var i = l.indexOf('='); i >= 0; i = l.indexOf('=', i + 1)) {
        final k = _solta(l.substring(0, i).trim());
        final achado = doJogo.contains(k) ? k : doJogo.where((x) => x.trim() == k).firstOrNull;
        if (achado == null) continue;
        final v = _solta(l.substring(i + 1).trim());
        if (v.isNotEmpty) {
          por(achado, lingua, comOsEspacosDe(achado, v));
          n++;
        }
        break;
      }
    }
    return n;
  }

  static String _linha(String t) => t.trim().replaceAll(r'\', r'\\').replaceAll('\n', r'\n');
  static String _solta(String t) => t.replaceAllMapped(RegExp(r'\\(.)'), (m) => m[1] == 'n' ? '\n' : m[1]!);
}

/// "Moedas: " traduz-se por "Coins: ", com o mesmo espaço no fim: senão o número colava-se à palavra.
String comOsEspacosDe(String original, String traducao) {
  final t = traducao.trim();
  if (t.isEmpty) return '';
  final antes = original.substring(0, original.length - original.trimLeft().length), depois = original.substring(original.trimRight().length);
  return '$antes$t$depois';
}

/// As `{variáveis}` que a tradução perdeu ou inventou; vazio = está certa.
String variaveisDiferentes(String original, String traducao) {
  Set<String> v(String t) => {for (final m in RegExp(r'\{([^{}]*)\}').allMatches(t)) m[0]!};
  final a = v(original), b = v(traducao);
  final falta = a.difference(b), mais = b.difference(a);
  return [if (falta.isNotEmpty) 'falta ${falta.join(', ')}', if (mais.isNotEmpty) '${mais.join(', ')} não existe'].join('; ');
}

const _campos = {'texto', 'titulo', 'quem', 'descricao'}, _comNome = {'itens', 'quests', 'armas'};

/// Os textos de uma cena que o motor traduz (as mesmas regras de `na_cena`, em `linguas.rs`).
Iterable<String> textosDaCena(Object? v, {bool nome = false}) sync* {
  if (v is List) {
    for (final x in v) {
      yield* textosDaCena(x, nome: nome);
    }
  } else if (v is Map) {
    for (final e in v.entries) {
      final x = e.value;
      if (x is String) {
        if ((_campos.contains(e.key) || nome && e.key == 'nome') && temLetras(x)) yield x;
      } else {
        yield* textosDaCena(x, nome: nome || _comNome.contains(e.key));
      }
    }
  }
}

final _simbolo = RegExp(
    r'--\[(=*)\[[\s\S]*?\]\1\]|--[^\n]*|\[(=*)\[([\s\S]*?)\]\2\]|"((?:\\[\s\S]|[^"\\\n])*)"|' "'((?:\\\\[\\s\\S]|[^'\\\\\\n])*)'" r'|[A-Za-z_]\w*|\.\.|\S');

/// Os textos que um script mostra: os escritos em `falar`, `perguntar`, `escrever`, `mudar_ui(.., "texto", ..)`,
/// `texto = "..."` e `traduzir`. Um pedaço junto a outro com `..` só conta dentro de `traduzir`.
Iterable<String> textosDoScript(String lua) sync* {
  // (texto, ou nulo se não é um texto; o símbolo)
  final s = <(String?, String)>[
    for (final m in _simbolo.allMatches(lua))
      if (!m[0]!.startsWith('--')) (m[3] ?? (m[4] ?? m[5])?.replaceAllMapped(_escapes, _escape), m[0]!),
  ];
  const mostram = {'falar', 'perguntar', 'escrever', 'mudar_ui', 'traduzir', 'say', 'ask', 'write', 'translate'};
  final pilha = <(String, int, bool)>[]; // função, argumento, é o campo "texto"
  for (var i = 0; i < s.length; i++) {
    final (texto, t) = s[i];
    final antes = i == 0 ? '' : s[i - 1].$2, depois = i + 1 == s.length ? '' : s[i + 1].$2;
    if (texto == null) {
      if (t == '(' || t == '{' || t == '[') {
        pilha.add((t == '(' && mostram.contains(antes) ? antes : '', 0, false));
      } else if (t == ')' || t == '}' || t == ']') {
        if (pilha.isNotEmpty) pilha.removeLast();
      } else if (t == ',' && pilha.isNotEmpty) {
        final (f, n, c) = pilha.removeLast();
        pilha.add((f, n + 1, c));
      }
      continue;
    }
    final (f, n, campo) = pilha.isEmpty ? ('', 0, false) : pilha.last;
    if (f == 'mudar_ui' && n == 1 && texto == 'texto') {
      pilha.last = (f, n, true);
      continue;
    }
    final inteiro = antes != '..' && depois != '..';
    final mostra = switch (f) {
      'traduzir' || 'translate' => true,
      'mudar_ui' => inteiro && campo && n == 2,
      '' => inteiro && antes == '=' && i > 1 && s[i - 2].$2 == 'texto',
      _ => inteiro,
    };
    if (mostra && temLetras(texto)) yield texto;
  }
}

final _escapes = RegExp(r'\\(\d{1,3}|x[0-9a-fA-F]{2}|u\{[0-9a-fA-F]+\}|[\s\S])');
String _escape(Match m) {
  final x = m[1]!;
  if (x.startsWith('x') && x.length == 3) return String.fromCharCode(int.parse(x.substring(1), radix: 16));
  if (x.startsWith('u{')) return String.fromCharCode(int.parse(x.substring(2, x.length - 1), radix: 16));
  final n = int.tryParse(x);
  return n != null ? String.fromCharCode(n) : const {'n': '\n', 't': '\t', 'r': '\r'}[x] ?? x;
}

/// Tudo o que se lê no jogo, sem repetir: as cenas e os scripts gravados no projeto.
Set<String> textosDoProjeto(String raiz) {
  final achados = <String>{};
  List<File> arquivos(List<String> pasta, List<String> fins) {
    final d = Directory([raiz, ...pasta].join(_sep));
    if (!d.existsSync()) return const [];
    return [for (final f in d.listSync(recursive: true)) if (f is File && fins.any(f.path.endsWith)) f]..sort((a, b) => a.path.compareTo(b.path));
  }

  for (final f in arquivos(['cenas'], ['.json'])) {
    try {
      achados.addAll(textosDaCena(jsonDecode(f.readAsStringSync())));
    } on FormatException {
      continue; // uma cena estragada já se queixa ao abrir
    }
  }
  for (final f in arquivos(['assets', 'scripts'], ['.luau', '.lua'])) {
    achados.addAll(textosDoScript(f.readAsStringSync()));
  }
  try {
    achados.addAll(lerRankings(raiz).keys.where(temLetras));
  } on FileSystemException {
    // a página dos rankings já se queixa
  }
  return achados;
}
