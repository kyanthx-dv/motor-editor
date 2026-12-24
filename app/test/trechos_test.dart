import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/avancado.dart';
import 'package:motor_editor_app/codigo.dart';
import 'package:motor_editor_app/erros_jogo.dart';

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

  test('autocompletar', () {
    expect(sugestoes('e:so', 4, true).$2, contains('somar'));
    expect(sugestoes('e.v', 3, true).$2, ['vx', 'vy']);
    expect(sugestoes('e.so', 4, false).$2, contains('somar'));
    expect(sugestoes('math.ran', 8, true).$2, ['random', 'randomSeed']);
    expect(sugestoes('fun', 3, true).$2, ['function']);
    expect(sugestoes('-- fun', 6, true).$2, isEmpty);
    expect(sugestoes('nome.so', 7, true).$2, isEmpty);
    expect(sugestoes('else', 4, true).$2, isEmpty);
    expect(sugestoes('local abc = 0\nreturn ab', 23, true).$2, ['abc']);
    expect(sugestoes('e:somar("po', 11, true, variaveis: ['pontos', 'vida']).$2, ['pontos']);
    expect(sugestoes('e:ler("', 7, true, variaveis: ['vida']).$2, ['vida']);
    expect(sugestoes('e:clonar("mo', 12, true, objetos: ['modelo']).$2, ['modelo']);
    expect(sugestoes('e:emitir("po', 12, true, variaveis: ['pontos']).$2, isEmpty);
    expect(sugestoes('', 0, true).$2, isEmpty);
    expect(sugestoes('', 0, true, pedido: true).$2, contains('function'));
    expect(sugestoes('local passos = 1\npas', 20, true).$2, ['passos']);
    expect(alternarComentario('  a = 1', 4, true).$1, '  -- a = 1');
    expect(alternarComentario('  -- a = 1', 4, true).$1, '  a = 1');
  });

  test('título do erro diz o arquivo e a linha', () {
    expect(tituloDoErro("player: erro: script scripts/a.luau: syntax error: scripts/a.luau:3: Expected"),
        'Erro no script scripts/a.luau, linha 3');
    expect(tituloDoErro("player: erro: script scripts/a b.rhai: Unexpected '}' (line 3, position 1)"),
        'Erro no script scripts/a b.rhai, linha 3');
  });
}
