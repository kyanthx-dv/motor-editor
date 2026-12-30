// O caminho do jogo até à app da Veyra: a pasta onde ela procura os jogos prontos e o crédito de um modelo.
import 'dart:convert';
import 'dart:io';

/// Onde a app da Veyra procura o que o editor exportou, nesta conta do Windows. Fora do Windows não há: escolhe-se o lugar.
Directory? pastaProntos([Map<String, String>? ambiente]) {
  final base = (ambiente ?? Platform.environment)['LOCALAPPDATA'];
  return base == null || base.isEmpty ? null : Directory('$base${Platform.pathSeparator}Veyra${Platform.pathSeparator}prontos');
}

/// De quem é o modelo de onde este projeto saiu, ou `null` se foi feito do zero. A app põe `assets/veyra.json` ao criar
/// o projeto; o jogo leva-o consigo, e é por ele que a Veyra mostra o crédito.
String? creditoDoModelo(String raiz) {
  final f = File('$raiz/assets/veyra.json');
  try {
    if (!f.existsSync()) return null;
    final j = jsonDecode(f.readAsStringSync());
    if (j is! Map || j['base'] is! String) return null;
    final titulo = j['titulo'] is String ? j['titulo'] as String : 'um modelo', autor = j['autor'];
    return autor is String ? '$titulo, de @$autor' : titulo;
  } on FormatException {
    return null;
  } on FileSystemException {
    return null;
  }
}
