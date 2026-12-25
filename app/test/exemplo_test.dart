import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/blocos.dart';
import 'package:motor_editor_app/exemplo.dart';

void main() {
  test('o jogo de exemplo está completo: blocos sem problema, arquivos que existem e ids únicos', () {
    final scripts = scriptsDoExemplo();
    for (final s in scripts.entries) {
      expect(gerarLua(s.value).problemas.values.toList(), isEmpty, reason: s.key);
    }
    final arquivos = {for (final a in arquivosDoExemplo.entries) '${a.value}/${a.key}', for (final s in scripts.keys) 'scripts/$s.luau'};
    for (final c in cenasDoExemplo().entries) {
      final l = c.value['entidades'] as List;
      expect({for (final e in l) e['id']}.length, l.length);
      final usados = RegExp(r'"((?:sprites|sons|scripts)/[^"]+)"').allMatches(textosDoExemplo()['cenas/${c.key}.json']!).map((m) => m[1]).toSet();
      expect(usados.difference(arquivos), isEmpty, reason: c.key);
    }
    expect((cenasDoExemplo()['principal']!['entidades'] as List).where((e) => e['nome'] == 'moeda').length, moedasDoExemplo);
    // Para abrir no player: EXEMPLO_SAIDA=pasta
    final saida = Platform.environment['EXEMPLO_SAIDA'];
    if (saida == null) return;
    for (final t in textosDoExemplo().entries) {
      File('$saida/${t.key}')
        ..parent.createSync(recursive: true)
        ..writeAsStringSync(t.value);
    }
    for (final a in arquivosDoExemplo.entries) {
      Directory('$saida/assets/${a.value}').createSync(recursive: true);
      File('exemplo/${a.key}').copySync('$saida/assets/${a.value}/${a.key}');
    }
  });
}
