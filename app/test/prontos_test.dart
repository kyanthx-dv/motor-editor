import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/prontos.dart';

void main() {
  test('a cena com todos os objetos e componentes prontos está em dia', () {
    final entidades = <Object?>[];
    void por(String nome, int w, int h, List<int> cor, Map<String, String> comps) {
      final n = entidades.length;
      entidades.add({
        'id': n + 1,
        'nome': nome,
        'Transform': {'x': 60 + n % 6 * 130, 'y': 60 + n ~/ 6 * 110},
        'Velocity': {'vx': 0, 'vy': 0},
        'Retangulo': {'w': w, 'h': h, 'cor': cor},
        for (final c in comps.entries) c.key: jsonDecode(c.value),
      });
    }

    for (final o in objetosProntos.values) {
      por(o.nome, o.w, o.h, o.cor, o.comps);
    }
    for (final m in modelosComponente) {
      // Precisam de uma imagem ou de um script do projeto.
      if (const {'Animacao', 'Script'}.contains(m.$1)) continue;
      por('com-${m.$1}', 32, 32, const [120, 140, 160], {m.$1: m.$3});
    }
    final cena = jsonEncode({
      'formato': 1,
      'estado': {'luz': {'escuro': 0.5, 'cor': [18, 24, 60]}},
      'entidades': entidades,
    });
    final arquivo = File('test/cena-prontos.json');
    // Para refazer: PRONTOS_SAIDA=1
    if (Platform.environment['PRONTOS_SAIDA'] != null) arquivo.writeAsStringSync('$cena\n');
    expect(arquivo.readAsStringSync().trim(), cena);
  });
}
