import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/para_veyra.dart';

void main() {
  test('a pasta dos jogos prontos é a que a app da Veyra lê', () {
    final s = Platform.pathSeparator;
    expect(pastaProntos({'LOCALAPPDATA': 'X'})!.path, 'X${s}Veyra${s}prontos');
    expect(pastaProntos({}), isNull);
  });

  test('o crédito do modelo vem do projeto, e um arquivo estragado não impede nada', () {
    final d = Directory.systemTemp.createTempSync('veyra_credito');
    expect(creditoDoModelo(d.path), isNull);
    final f = File('${d.path}/assets/veyra.json')..createSync(recursive: true);
    for (final (texto, espera) in [
      ('{"base":"1","titulo":"Labirinto","autor":"zed"}', 'Labirinto, de @zed'),
      ('{"base":"1"}', 'um modelo'),
      ('{"titulo":"x"}', null),
      ('nada', null),
    ]) {
      f.writeAsStringSync(texto);
      expect(creditoDoModelo(d.path), espera);
    }
    d.deleteSync(recursive: true);
  });
}
