// O que identifica o jogo de uma versão para a outra (`exportar.json`, na pasta do projeto) e as assinaturas dos APK (na
// pasta do usuário, nunca no projeto). Sem interface.
import 'dart:convert';
import 'dart:io';
import 'dart:math';

import 'blocos.dart' show nomeDeLista;

final _sep = Platform.pathSeparator;

/// O que identifica o jogo de uma versão para a outra.
class DadosDoApp {
  DadosDoApp({required this.idJogo, required this.pacote, required this.nome, this.versao = '1.0', this.codigo = 0, this.assinatura = ''});

  factory DadosDoApp.novo(String nome) {
    final s = nomeDeLista(nome).replaceAll(RegExp('_+'), '_').replaceAll(RegExp(r'^_|_$'), '');
    final base = RegExp('^[a-z]').hasMatch(s) ? s : 'jogo${s.isEmpty ? '' : '_$s'}';
    final r = Random();
    final fim = [for (var i = 0; i < 6; i++) r.nextInt(16).toRadixString(16)].join();
    return DadosDoApp(idJogo: '${base.replaceAll('_', '-')}-$fim', pacote: 'com.veyra.$base', nome: nome);
  }

  /// Pasta do progresso no computador ou no celular. Nunca muda: é ela que faz a versão nova achar o progresso.
  final String idJogo;
  String pacote, nome, versao;

  /// Número da última exportação; 0 = nunca exportado. O Android só atualiza para um maior.
  int codigo;

  /// Marca da assinatura usada (ver [marcaDaAssinatura]).
  String assinatura;

  bool get exportado => codigo > 0;

  static File arquivo(String raiz) => File('$raiz${_sep}exportar.json');

  /// Os do projeto; um arquivo que não existe ou não se lê dá novos (que só ficam com [gravar]).
  static DadosDoApp ler(String raiz, String nomeDoProjeto) {
    final f = arquivo(raiz);
    if (!f.existsSync()) return DadosDoApp.novo(nomeDoProjeto);
    // Um arquivo estragado é erro, não um começo novo: com outra identificação os jogadores perdiam o progresso.
    final Object? j;
    try {
      j = jsonDecode(f.readAsStringSync());
    } on FormatException {
      throw const FileSystemException('O exportar.json do projeto está estragado: corrija-o ou recupere-o de uma cópia');
    }
    final novo = DadosDoApp.novo(nomeDoProjeto);
    if (j is! Map) return novo;
    String t(String k, String padrao) => j is Map && j[k] is String && (j[k] as String).isNotEmpty ? j[k] as String : padrao;
    return DadosDoApp(
      idJogo: t('id_jogo', novo.idJogo),
      pacote: t('pacote', novo.pacote),
      nome: t('nome', novo.nome),
      versao: t('versao', '1.0'),
      codigo: j['codigo'] is int ? j['codigo'] as int : 0,
      assinatura: t('assinatura', ''),
    );
  }

  void gravar(String raiz) {
    final f = arquivo(raiz), novo = File('${f.path}.novo');
    novo.writeAsStringSync(const JsonEncoder.withIndent('  ').convert({
      'id_jogo': idJogo,
      'pacote': pacote,
      'nome': nome,
      'versao': versao,
      'codigo': codigo,
      if (assinatura.isNotEmpty) 'assinatura': assinatura,
    }));
    novo.renameSync(f.path);
  }

  /// Garante que o projeto tem identificação antes de jogar ou exportar.
  static DadosDoApp garantir(String raiz, String nomeDoProjeto) {
    final d = ler(raiz, nomeDoProjeto);
    if (!arquivo(raiz).existsSync()) d.gravar(raiz);
    return d;
  }
}

/// `1.0` → `1.1`; sem número no fim, junta `.1`.
String proximaVersao(String v) {
  final m = RegExp(r'^(.*?)(\d+)$').firstMatch(v.trim());
  if (m == null) return '${v.trim()}.1';
  final n = int.tryParse(m[2]!);
  return n == null ? '${v.trim()}.1' : '${m[1]}${n + 1}';
}

bool pacoteValido(String p) => p.length <= 120 && RegExp(r'^[a-z][a-z0-9_]*(\.[a-z][a-z0-9_]*)+$').hasMatch(p);

/// Marca do certificado (a parte pública) de um arquivo de assinatura; `null` = não é um. Serve só para as distinguir.
String? marcaDaAssinatura(String texto) {
  final m = RegExp('-----BEGIN CERTIFICATE-----([^-]+)-----END CERTIFICATE-----').firstMatch(texto);
  if (m == null || !texto.contains('-----BEGIN PRIVATE KEY-----')) return null;
  var a = 0x811c9dc5, b = 0x1000193;
  for (final c in m[1]!.replaceAll(RegExp(r'\s'), '').codeUnits) {
    a = ((a ^ c) * 0x01000193) & 0xffffffff;
    b = ((b + c) * 0x01000193) & 0xffffffff;
  }
  return '${a.toRadixString(16).padLeft(8, '0')}${b.toRadixString(16).padLeft(8, '0')}';
}

/// As assinaturas deste computador. A primeira (`assinatura.pem`) é criada na primeira exportação e serve a todos os jogos;
/// as trazidas de outro computador ficam ao lado, sem substituir nada.
class Assinaturas {
  const Assinaturas(this.pasta);
  final String pasta;

  String get padrao => '$pasta${_sep}assinatura.pem';

  static String? _marca(File f) {
    try {
      return marcaDaAssinatura(f.readAsStringSync());
    } on FileSystemException {
      return null;
    }
  }

  /// Com que arquivo assinar um jogo: o da assinatura que ele já usou, ou o padrão. `null` = a dele não está aqui.
  String? para(DadosDoApp d) {
    if (d.assinatura.isEmpty) return padrao;
    final p = Directory(pasta);
    if (!p.existsSync()) return null;
    for (final f in p.listSync().whereType<File>()) {
      if (f.path.endsWith('.pem') && _marca(f) == d.assinatura) return f.path;
    }
    return null;
  }

  /// Traz uma cópia guardada. Devolve a marca dela, ou `null` se o arquivo não é uma assinatura.
  String? trazer(String arquivo) {
    final marca = _marca(File(arquivo));
    if (marca == null) return null;
    Directory(pasta).createSync(recursive: true);
    final destino = File(padrao).existsSync() ? '$pasta${_sep}assinatura-$marca.pem' : padrao;
    if (!File(destino).existsSync() && _marca(File(padrao)) != marca) File(arquivo).copySync(destino);
    return marca;
  }
}
