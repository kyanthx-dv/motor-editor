import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/mapa.dart';

void main() {
  test('Tiles: lê a paleta e escolhe o quadro do auto-tile pelos vizinhos iguais', () {
    final m = MapaTiles.de({
      'tamanho': 32,
      'colunas': 3,
      'linhas': 2,
      'dados': [1, 1, 0, 0, 1, 2],
      'tileset': {'arquivo': 'sprites/t.png', 'w': 16, 'h': 16},
      'paleta': [
        {'auto': [for (var i = 0; i < 16; i++) [i, 0]]},
        {'cor': [1, 2, 3]},
      ],
    })!;
    expect(m.quadroEm(0, 0), (2, 0)); // direita
    expect(m.quadroEm(1, 0), (12, 0)); // baixo + esquerda
    expect(m.quadroEm(2, 0), isNull);
    expect(m.quadroEm(2, 1), isNull); // cor lisa
    expect(MapaTiles.de({'tamanho': 32}), isNull);
  });
}
