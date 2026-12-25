import 'dart:convert';
import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/blocos.dart';
import 'package:motor_editor_app/modelos_projeto.dart';

void main() {
  test('os começos prontos estão completos', () {
    final saida = Platform.environment['MODELOS_SAIDA'];
    for (final m in modelosDeProjeto) {
      for (final v in [false, if (m.emPe) true]) {
        final t = m.textos(v);
        final tem = {for (final a in m.arquivos.entries) '${a.value}/${a.key}', for (final k in t.keys) k.replaceFirst('assets/', '')};
        for (final e in t.entries) {
          if (e.key.endsWith('.luau')) expect(gerarLua(lerBlocos(e.value)!).problemas.values, isEmpty, reason: '${m.id} ${e.key}');
          final usados = RegExp(r'"((?:sprites|sons|scripts)/[^"]+)"').allMatches(e.value).map((x) => x[1]).toSet();
          expect(usados.difference(tem), isEmpty, reason: '${m.id} ${e.key}');
          if (e.key.endsWith('.json')) {
            final l = jsonDecode(e.value)['entidades'] as List;
            expect({for (final o in l) o['id']}.length, l.length);
          }
        }
        for (final a in m.arquivos.keys) {
          expect(File('exemplo/$a').existsSync(), isTrue, reason: a);
        }
        // Para abrir no player: MODELOS_SAIDA=pasta
        if (saida == null || t.isEmpty) continue;
        final raiz = '$saida/${m.id}${v ? '-em-pe' : ''}';
        for (final e in t.entries) {
          File('$raiz/${e.key == 'cenas/principal.json' ? 'cena.json' : e.key}')
            ..parent.createSync(recursive: true)
            ..writeAsStringSync(e.value);
        }
        for (final a in m.arquivos.entries) {
          Directory('$raiz/assets/${a.value}').createSync(recursive: true);
          File('exemplo/${a.key}').copySync('$raiz/assets/${a.value}/${a.key}');
        }
      }
    }
  });
}
