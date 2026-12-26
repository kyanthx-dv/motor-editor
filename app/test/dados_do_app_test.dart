import 'dart:io';

import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/dados_do_app.dart';

String _pem(String certificado) => '-----BEGIN PRIVATE KEY-----\nMII\n-----END PRIVATE KEY-----\n-----BEGIN CERTIFICATE-----\n$certificado\n-----END CERTIFICATE-----\n';

void main() {
  late Directory tmp;
  setUp(() => tmp = Directory.systemTemp.createTempSync('veyra_app_'));
  tearDown(() => tmp.deleteSync(recursive: true));

  test('a identificação nasce uma vez e fica igual', () {
    final a = DadosDoApp.garantir(tmp.path, 'Aventura do João 2!');
    expect(a.pacote, 'com.veyra.aventura_do_joao_2');
    expect(pacoteValido(a.pacote), isTrue);
    expect(RegExp(r'^aventura-do-joao-2-[0-9a-f]{6}$').hasMatch(a.idJogo), isTrue);
    expect(DadosDoApp.garantir(tmp.path, 'Outro nome').idJogo, a.idJogo);
    a
      ..codigo = 3
      ..versao = '1.2'
      ..gravar(tmp.path);
    final b = DadosDoApp.ler(tmp.path, 'x');
    expect((b.codigo, b.versao, b.exportado), (3, '1.2', true));
  });

  test('nomes difíceis dão uma identificação válida', () {
    for (final n in ['', '123', '東京', 'A' * 80, '__', 'ç']) {
      final d = DadosDoApp.novo(n);
      expect(pacoteValido(d.pacote), isTrue, reason: '$n: ${d.pacote}');
      expect(RegExp(r'^[a-zA-Z0-9_-]{1,40}$').hasMatch(d.idJogo), isTrue, reason: d.idJogo);
    }
  });

  test('um exportar.json estragado avisa em vez de trocar a identificação', () {
    DadosDoApp.arquivo(tmp.path).writeAsStringSync('{"id_jogo": ');
    expect(() => DadosDoApp.garantir(tmp.path, 'Jogo'), throwsA(isA<FileSystemException>()));
  });

  test('versão seguinte', () {
    expect([for (final v in ['1.0', '1.9', '2', 'beta', '1.0.4']) proximaVersao(v)], ['1.1', '1.10', '3', 'beta.1', '1.0.5']);
  });

  test('cada jogo volta a usar a sua assinatura', () {
    final a = Assinaturas('${tmp.path}${Platform.pathSeparator}usuario');
    final d = DadosDoApp.novo('Jogo');
    expect(a.para(d), a.padrao);
    // De outro computador, sem nenhuma aqui: passa a ser a padrão.
    final velha = File('${tmp.path}/velha.pem')..writeAsStringSync(_pem('AAAA'));
    final marca = a.trazer(velha.path)!;
    expect(File(a.padrao).existsSync(), isTrue);
    d.assinatura = marca;
    expect(a.para(d), a.padrao);
    // Outra fica ao lado e não substitui a primeira.
    final nova = File('${tmp.path}/nova.pem')..writeAsStringSync(_pem('BBBB'));
    final outra = a.trazer(nova.path)!;
    expect(outra, isNot(marca));
    expect(a.para(d), a.padrao);
    d.assinatura = outra;
    expect(File(a.para(d)!).readAsStringSync(), _pem('BBBB'));
    d.assinatura = 'nao-esta-aqui';
    expect(a.para(d), isNull);
    expect(a.trazer((File('${tmp.path}/x.pem')..writeAsStringSync('nada')).path), isNull);
  });
}
