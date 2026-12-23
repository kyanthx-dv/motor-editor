import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/avancado.dart';
import 'package:motor_editor_app/codigo.dart';

void main() {
  const andar = 'e.vx = 1\n';

  test('comando no fim do arquivo entra em a_cada_passo (Luau e Rhai)', () {
    final (lua, _) = inserirTrecho(modeloScript, modeloScript.length, andar, true);
    expect(lua, contains('function a_cada_passo(e, dt)\n  e.vx = 1\nend'));
    final (rhai, _) = inserirTrecho(modeloScriptRhai, modeloScriptRhai.length, andar, false);
    expect(rhai, contains('fn a_cada_passo(e, dt) {\n  e.vx = 1\n}'));
  });

  test('arquivo vazio ganha a função em volta', () {
    final (t, _) = inserirTrecho('', 0, andar, true);
    expect(t, 'function a_cada_passo(e, dt)\n  e.vx = 1\nend\n');
  });

  test('dentro de uma função, fica onde o cursor está', () {
    const base = 'function ao_colidir(e, outro)\n\nend\n';
    final (t, _) = inserirTrecho(base, base.indexOf('\n') + 1, andar, true);
    expect(t, 'function ao_colidir(e, outro)\n  e.vx = 1\nend\n');
  });

  test('função que já existe não é repetida', () {
    const todo = 'fn a_cada_passo(e, dt) {\n}\n';
    final (t, _) = inserirTrecho(modeloScriptRhai, 0, todo, false);
    expect(t, modeloScriptRhai);
  });
}
