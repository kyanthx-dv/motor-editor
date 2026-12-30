// Os rankings do jogo (`assets/rankings.json`, lido pelo motor em `rede.rs`). A app da Veyra cria-os ao publicar.
import 'dart:convert';
import 'dart:io';

const maxRankings = 10, maxNomeRanking = 30;

File _arquivo(String raiz) => File([raiz, 'assets', 'rankings.json'].join(Platform.pathSeparator));

/// Nome → ganha o maior número.
Map<String, bool> lerRankings(String raiz) {
  final f = _arquivo(raiz);
  if (!f.existsSync()) return {};
  final Object? j;
  try {
    j = jsonDecode(f.readAsStringSync());
  } on FormatException {
    throw const FileSystemException('O assets/rankings.json do projeto está estragado: corrija-o ou apague-o');
  }
  return {if (j is Map) for (final e in j.entries) '${e.key}': !(e.value is Map && (e.value as Map)['ganha'] == 'menor')};
}

void gravarRankings(String raiz, Map<String, bool> r) {
  final f = _arquivo(raiz);
  if (r.isEmpty) {
    if (f.existsSync()) f.deleteSync();
    return;
  }
  f.parent.createSync(recursive: true);
  final novo = File('${f.path}.novo')
    ..writeAsStringSync('${const JsonEncoder.withIndent('  ').convert({for (final e in r.entries) e.key: {'ganha': e.value ? 'maior' : 'menor'}})}\n', flush: true);
  novo.renameSync(f.path);
}

/// O nome como o motor e o servidor o aceitam; vazio = não serve.
String nomeDeRanking(String t) {
  final n = t.replaceAll(RegExp(r'[\x00-\x1f\x7f"\\]'), '').trim().replaceAll(RegExp(r'\s+'), ' ');
  return n.length > maxNomeRanking ? n.substring(0, maxNomeRanking).trim() : n;
}

/// Junta um ranking novo, se couber.
bool garantirRanking(String raiz, String nome) {
  final r = lerRankings(raiz);
  if (nome.isEmpty || r.containsKey(nome)) return true;
  if (r.length >= maxRankings) return false;
  gravarRankings(raiz, {...r, nome: true});
  return true;
}

final _daNuvem = RegExp(r'(?:guardar_na_nuvem|ler_da_nuvem)\("((?:[^"\\]|\\.)*)"');

/// Os nomes que os scripts já usam na nuvem, para escolher em vez de escrever outra vez.
Set<String> nomesDaNuvem(Iterable<String> scripts) => {for (final s in scripts) for (final m in _daNuvem.allMatches(s)) if (!m[1]!.contains(r'\')) m[1]!};
