import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/mapa.dart';
import 'package:motor_editor_app/pintar.dart';

void main() {
  test('pincel, linha e balde mexem só onde devem', () {
    final t = mapaNovo(colunas: 4, linhas: 3);
    expect(MapaTiles.de(t), isNotNull);
    expect(linhaDeCelulas((0, 0), (3, 0)), [(0, 0), (1, 0), (2, 0), (3, 0)]);
    for (final c in linhaDeCelulas((1, 0), (1, 2))) {
      pintarCelula(t, c, 5);
    }
    expect(pintarCelula(t, (9, 9), 1), isFalse);
    expect(pintarCelula(t, (1, 1), 5), isFalse);
    expect(balde(t, (0, 0), 2), isTrue);
    expect(t['dados'], [2, 5, 0, 0, 2, 5, 0, 0, 2, 5, 0, 0]);
    expect(balde(t, (0, 0), 2), isFalse);
  });
}
