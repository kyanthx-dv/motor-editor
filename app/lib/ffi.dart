// Ligação Dart <-> editor Rust (crates/editor-ffi). Só tipos C simples cruzam a fronteira; nenhuma regra do editor,
// do contrato ou da simulação é reimplementada aqui. Ver a documentação no topo de crates/editor-ffi/src/lib.rs.
import 'dart:convert';
import 'dart:ffi';
import 'dart:io';
import 'dart:typed_data';

import 'package:ffi/ffi.dart';

const int efOk = 0;
const int efArgumento = 1;
const int efRecusado = 2;
const int efPanico = 3;
const int efSemPrevia = 4;
const int efNaoEncontrado = 5;

/// Erro com a mensagem legível vinda do Rust.
class ErroEditor implements Exception {
  ErroEditor(this.codigo, this.mensagem);
  final int codigo;
  final String mensagem;
  @override
  String toString() => mensagem;
}

/// Um retângulo do buffer em lote. `[id, x, y, w, h, r, g, b]`.
class Quadro {
  Quadro(this.dados, this.stride);
  final Float32List dados;
  final int stride;
  int get n => dados.length ~/ stride;
  int id(int i) => dados[i * stride].round();
  double x(int i) => dados[i * stride + 1];
  double y(int i) => dados[i * stride + 2];
  double w(int i) => dados[i * stride + 3];
  double h(int i) => dados[i * stride + 4];
  int r(int i) => dados[i * stride + 5].round();
  int g(int i) => dados[i * stride + 6].round();
  int b(int i) => dados[i * stride + 7].round();
}

/// Uma linha dos projetos recentes.
class Recente {
  Recente(this.existe, this.nome, this.caminho);
  final bool existe;
  final String nome;
  final String caminho;
}

/// Uma cena do projeto.
class Cena {
  Cena(this.nome, this.inicial, this.aberta);
  final String nome;
  final bool inicial;
  final bool aberta;
}

/// Dados do `Sprite` de uma entidade (contrato Sprite v1). `escala` é a `Transform.escala`.
class InfoSprite {
  InfoSprite(this.arquivo, this.origemX, this.origemY, this.flipX, this.flipY, this.escala, [this.quadro]);
  final String arquivo;

  /// Tamanho de um quadro da folha de sprites (`Sprite.quadro`); `null` = imagem inteira.
  final (int, int)? quadro;
  final double origemX, origemY, escala;
  final bool flipX, flipY;
}

class Propriedades {
  Propriedades(this.x, this.y, this.w, this.h, this.r, this.g, this.b, this.vx, this.vy);
  final double x, y, w, h, vx, vy;
  final int r, g, b;
}

typedef _P = Pointer<Void>;

/// Um editor Rust (handle opaco). Uma thread só. Chame `liberar` uma vez.
class EditorNativo {
  EditorNativo._(this._lib) {
    final novo = _lib.lookupFunction<_P Function(), _P Function()>('ef_novo');
    _h = novo();
    if (_h == nullptr) throw ErroEditor(efPanico, 'não foi possível criar o editor');
    _stride = _lib.lookupFunction<Uint32 Function(), int Function()>('ef_itens_stride')();
    _outDados = calloc<Pointer<Float>>();
    _outN = calloc<IntPtr>();
    _out64 = calloc<Uint64>();
    _outProp = calloc<Double>(9);
    _outPassos = calloc<Uint32>();
  }

  /// [caminho] só é usado em testes; no app a biblioteca é achada pelo nome.
  static EditorNativo abrirBiblioteca({String? caminho}) {
    final nome = caminho ??
        (Platform.isWindows
            ? 'editor_ffi.dll'
            : Platform.isMacOS
                ? 'libeditor_ffi.dylib'
                : 'libeditor_ffi.so');
    return EditorNativo._(DynamicLibrary.open(nome));
  }

  /// Outro editor (cena vazia) sobre a mesma biblioteca já carregada.
  EditorNativo novoEditor() => EditorNativo._(_lib);

  final DynamicLibrary _lib;
  late _P _h;
  late int _stride;
  late Pointer<Pointer<Float>> _outDados;
  late Pointer<IntPtr> _outN;
  late Pointer<Uint64> _out64;
  late Pointer<Double> _outProp;
  late Pointer<Uint32> _outPassos;
  bool _liberado = false;

  late final _liberar = _lib.lookupFunction<Void Function(_P), void Function(_P)>('ef_liberar');
  late final _erroLen = _lib.lookupFunction<IntPtr Function(_P), int Function(_P)>('ef_erro_len');
  late final _erroCopiar = _lib.lookupFunction<IntPtr Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_erro_copiar');
  late final _abrir = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_abrir');
  late final _salvar = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_salvar');
  late final _validar = _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_validar');
  late final _alterado = _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_alterado');
  late final _podeDesfazer =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_pode_desfazer');
  late final _podeRefazer =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_pode_refazer');
  late final _desfazer =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_desfazer');
  late final _refazer =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_refazer');
  late final _historicoIniciar =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_historico_iniciar');
  late final _historicoConcluir =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_historico_concluir');
  late final _criar = _lib.lookupFunction<Int32 Function(_P, Double, Double, Pointer<Uint64>),
      int Function(_P, double, double, Pointer<Uint64>)>('ef_criar');
  late final _apagar =
      _lib.lookupFunction<Int32 Function(_P, Uint64), int Function(_P, int)>('ef_apagar');
  late final _duplicar = _lib.lookupFunction<
      Int32 Function(_P, Uint64, Double, Double, Pointer<Uint64>),
      int Function(_P, int, double, double, Pointer<Uint64>)>('ef_duplicar');
  late final _duplicarIrmao = _lib.lookupFunction<
      Int32 Function(_P, Uint64, Double, Double, Pointer<Uint64>),
      int Function(_P, int, double, double, Pointer<Uint64>)>('ef_duplicar_como_irmao');
  late final _pai = _lib.lookupFunction<Int32 Function(_P, Uint64, Pointer<Uint64>),
      int Function(_P, int, Pointer<Uint64>)>('ef_pai');
  late final _assetsListar = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>),
      int Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>)>('ef_assets_listar');
  late final _assetImportar = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Uint8>, IntPtr, Pointer<Pointer<Uint8>>, Pointer<IntPtr>),
      int Function(_P, Pointer<Uint8>, int, Pointer<Pointer<Uint8>>, Pointer<IntPtr>)>('ef_asset_importar');
  late final _avancado = _lib.lookupFunction<
      Int32 Function(_P, Int32, Uint64, Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr, Pointer<Pointer<Uint8>>,
          Pointer<IntPtr>),
      int Function(_P, int, int, Pointer<Uint8>, int, Pointer<Uint8>, int, Pointer<Pointer<Uint8>>,
          Pointer<IntPtr>)>('ef_avancado');
  late final _spriteDefinir = _lib.lookupFunction<Int32 Function(_P, Uint64, Pointer<Uint8>, IntPtr),
      int Function(_P, int, Pointer<Uint8>, int)>('ef_sprite_definir');
  late final _spriteRemover =
      _lib.lookupFunction<Int32 Function(_P, Uint64), int Function(_P, int)>('ef_sprite_remover');
  late final _spriteOrigem = _lib.lookupFunction<Int32 Function(_P, Uint64, Double, Double),
      int Function(_P, int, double, double)>('ef_sprite_origem');
  late final _spriteFlip = _lib.lookupFunction<Int32 Function(_P, Uint64, Int32, Int32),
      int Function(_P, int, int, int)>('ef_sprite_flip');
  late final _spriteEscala = _lib.lookupFunction<Int32 Function(_P, Uint64, Double),
      int Function(_P, int, double)>('ef_sprite_escala');
  late final _spriteInfo = _lib.lookupFunction<Int32 Function(_P, Uint64, Pointer<Double>, IntPtr),
      int Function(_P, int, Pointer<Double>, int)>('ef_sprite_info');
  late final _spriteArquivo = _lib.lookupFunction<
      Int32 Function(_P, Uint64, Pointer<Pointer<Uint8>>, Pointer<IntPtr>),
      int Function(_P, int, Pointer<Pointer<Uint8>>, Pointer<IntPtr>)>('ef_sprite_arquivo');
  late final _definirPai = _lib.lookupFunction<Int32 Function(_P, Uint64, Uint64),
      int Function(_P, int, int)>('ef_definir_pai');
  late final _mover = _lib.lookupFunction<Int32 Function(_P, Uint64, Double, Double),
      int Function(_P, int, double, double)>('ef_mover');
  late final _cor = _lib.lookupFunction<Int32 Function(_P, Uint64, Uint8, Uint8, Uint8),
      int Function(_P, int, int, int, int)>('ef_definir_cor');
  late final _tamanho = _lib.lookupFunction<Int32 Function(_P, Uint64, Uint32, Uint32),
      int Function(_P, int, int, int)>('ef_definir_tamanho');
  late final _velocidade = _lib.lookupFunction<Int32 Function(_P, Uint64, Double, Double),
      int Function(_P, int, double, double)>('ef_definir_velocidade');
  late final _escolher = _lib.lookupFunction<Int32 Function(_P, Double, Double, Pointer<Uint64>),
      int Function(_P, double, double, Pointer<Uint64>)>('ef_escolher');
  late final _prop = _lib.lookupFunction<Int32 Function(_P, Uint64, Pointer<Double>, IntPtr),
      int Function(_P, int, Pointer<Double>, int)>('ef_propriedades');
  late final _itensDoc = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Pointer<Float>>, Pointer<IntPtr>),
      int Function(_P, Pointer<Pointer<Float>>, Pointer<IntPtr>)>('ef_itens_documento');
  late final _itensPrevia = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Pointer<Float>>, Pointer<IntPtr>),
      int Function(_P, Pointer<Pointer<Float>>, Pointer<IntPtr>)>('ef_itens_previa');
  late final _nomeDefinir = _lib.lookupFunction<Int32 Function(_P, Uint64, Pointer<Uint8>, IntPtr),
      int Function(_P, int, Pointer<Uint8>, int)>('ef_definir_nome');
  late final _nomesDoc = _lib.lookupFunction<Int32 Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>),
      int Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>)>('ef_nomes_documento');
  late final _exportarJogo = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_exportar_jogo');
  late final _exportar = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_exportar');
  late final _projCriar = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int, Pointer<Uint8>, int)>('ef_projeto_criar');
  late final _projAbrir = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_projeto_abrir');
  late final _projFechar =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_projeto_fechar');
  late final _projAtivo =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_projeto_ativo');
  late final _projTexto = _lib.lookupFunction<
      Int32 Function(_P, Uint32, Pointer<Pointer<Uint8>>, Pointer<IntPtr>),
      int Function(_P, int, Pointer<Pointer<Uint8>>, Pointer<IntPtr>)>('ef_projeto_texto');
  late final _cenasListar = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>),
      int Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>)>('ef_cenas_listar');
  late final _cenaAbrir = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr, Int32),
      int Function(_P, Pointer<Uint8>, int, int)>('ef_cena_abrir');
  late final _cenaCriar = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr, Int32),
      int Function(_P, Pointer<Uint8>, int, int)>('ef_cena_criar');
  late final _cenaRenomear = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Uint8>, IntPtr, Pointer<Uint8>, IntPtr, Int32),
      int Function(_P, Pointer<Uint8>, int, Pointer<Uint8>, int, int)>('ef_cena_renomear');
  late final _cenaExcluir = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_cena_excluir');
  late final _cenaInicial = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_cena_definir_inicial');
  late final _recConfig = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_recentes_config');
  late final _recListar = _lib.lookupFunction<
      Int32 Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>),
      int Function(_P, Pointer<Pointer<Uint8>>, Pointer<IntPtr>)>('ef_recentes_listar');
  late final _recRemover = _lib.lookupFunction<Int32 Function(_P, Pointer<Uint8>, IntPtr),
      int Function(_P, Pointer<Uint8>, int)>('ef_recentes_remover');
  late final _previaIniciar =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_previa_iniciar');
  late final _previaParar =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_previa_parar');
  late final _previaAtiva =
      _lib.lookupFunction<Int32 Function(_P), int Function(_P)>('ef_previa_ativa');
  late final _previaAvancar = _lib.lookupFunction<Int32 Function(_P, Double, Pointer<Uint32>),
      int Function(_P, double, Pointer<Uint32>)>('ef_previa_avancar');
  late final _tela = _lib.lookupFunction<Int32 Function(Pointer<Float>, Pointer<Float>),
      int Function(Pointer<Float>, Pointer<Float>)>('ef_tela');

  String _mensagem(int codigo) {
    final n = _erroLen(_h);
    if (n == 0) return 'erro $codigo';
    final buf = calloc<Uint8>(n);
    try {
      final total = _erroCopiar(_h, buf, n);
      if (total > n) return 'erro $codigo';
      return utf8.decode(buf.asTypedList(total), allowMalformed: true);
    } finally {
      calloc.free(buf);
    }
  }

  void _ok(int codigo) {
    if (codigo != efOk) throw ErroEditor(codigo, _mensagem(codigo));
  }

  int _comTexto(String t, int Function(Pointer<Uint8>, int) f) {
    final bytes = utf8.encode(t);
    final p = calloc<Uint8>(bytes.isEmpty ? 1 : bytes.length);
    try {
      if (bytes.isNotEmpty) p.asTypedList(bytes.length).setAll(0, bytes);
      return f(p, bytes.length);
    } finally {
      calloc.free(p);
    }
  }

  /// Tamanho lógico da tela da prévia (vem do Rust).
  (double, double) tela() {
    final w = calloc<Float>();
    final h = calloc<Float>();
    try {
      _ok(_tela(w, h));
      return (w.value, h.value);
    } finally {
      calloc.free(w);
      calloc.free(h);
    }
  }

  void abrir(String caminho) => _ok(_comTexto(caminho, (p, n) => _abrir(_h, p, n)));

  /// Sem [caminho], salva onde a cena foi aberta/salva por último.
  void salvar([String? caminho]) =>
      _ok(_comTexto(caminho ?? '', (p, n) => _salvar(_h, p, n)));

  void validar() => _ok(_validar(_h));
  bool get alterado => _alterado(_h) == 1;
  bool get podeDesfazer => _podeDesfazer(_h) == 1;
  bool get podeRefazer => _podeRefazer(_h) == 1;
  void desfazer() => _ok(_desfazer(_h));
  void refazer() => _ok(_refazer(_h));
  void iniciarHistorico() => _ok(_historicoIniciar(_h));
  void concluirHistorico() => _ok(_historicoConcluir(_h));

  int criar(double x, double y) {
    _ok(_criar(_h, x, y, _out64));
    return _out64.value;
  }

  void apagar(int id) => _ok(_apagar(_h, id));
  int duplicar(int id, {double dx = 20, double dy = 20}) {
    _ok(_duplicar(_h, id, dx, dy, _out64));
    return _out64.value;
  }

  /// Duplica uma entidade que tem Pai como irmã (mesmo Pai); devolve o novo id.
  int duplicarComoIrmao(int id, {double dx = 20, double dy = 20}) {
    _ok(_duplicarIrmao(_h, id, dx, dy, _out64));
    return _out64.value;
  }

  /// Id do Pai da entidade, ou 0 se é raiz.
  int pai(int id) {
    _ok(_pai(_h, id, _out64));
    return _out64.value;
  }

  /// Muda o Pai de `id` sem mover visualmente; `pai == 0` tira do pai. O Rust recusa ciclos.
  void definirPai(int id, int pai) => _ok(_definirPai(_h, id, pai));

  // ---------- sprites e assets do projeto ----------

  String _bufferTexto(int Function(Pointer<Pointer<Uint8>>, Pointer<IntPtr>) chamar) {
    final dados = calloc<Pointer<Uint8>>();
    final len = calloc<IntPtr>();
    try {
      _ok(chamar(dados, len));
      if (len.value == 0) return '';
      return utf8.decode(dados.value.asTypedList(len.value), allowMalformed: true);
    } finally {
      calloc.free(dados);
      calloc.free(len);
    }
  }

  /// PNGs de `assets/` do projeto (caminhos relativos com `/`). Exige projeto aberto.
  List<String> assets() {
    final dados = calloc<Pointer<Uint8>>();
    final len = calloc<IntPtr>();
    try {
      _ok(_assetsListar(_h, dados, len));
      if (len.value == 0) return [];
      final b = Uint8List.fromList(dados.value.asTypedList(len.value));
      final bd = ByteData.sublistView(b);
      final r = <String>[];
      var i = 0;
      while (i + 4 <= b.length) {
        final t = bd.getUint32(i, Endian.little);
        r.add(utf8.decode(b.sublist(i + 4, i + 4 + t), allowMalformed: true));
        i += 4 + t;
      }
      return r;
    } finally {
      calloc.free(dados);
      calloc.free(len);
    }
  }

  /// Copia um PNG para `assets/` (o Rust valida e nunca sobrescreve). Devolve o caminho relativo.
  String importarAsset(String caminho) =>
      _bufferTexto((d, l) => _comTexto(caminho, (p, n) => _assetImportar(_h, p, n, d, l)));

  /// Modo avançado (ver `ef_avancado` no Rust). Devolve o texto do resultado, se a operação tem um.
  String avancado(int op, {int id = 0, String a = '', String b = ''}) => _bufferTexto((d, l) => _comTexto(
      a,
      (pa, na) => _comTexto(b, (pb, nb) => _avancado(_h, op, id, pa, na, pb, nb, d, l))));

  /// Cria um mapa de tiles (entidade sem retângulo) e devolve o id.
  int criarMapa(String tilesJson) => int.parse(avancado(12, a: tilesJson));

  // ---------- modelos (`modelos/<nome>.json`) ----------

  List<String> modelos() => [for (final n in avancado(14).split('\n')) if (n.isNotEmpty) n];
  void modeloGravar(int id, String nome, {bool trocar = false}) => avancado(15, id: id, a: nome, b: trocar ? 'trocar' : '');

  /// Põe o modelo no mapa e devolve o id.
  int modeloPor(String nome, double x, double y) => int.parse(avancado(16, a: nome, b: '$x,$y'));
  void modeloExcluir(String nome) => avancado(17, a: nome);
  void modeloExportar(String nome, String destino) => avancado(18, a: nome, b: destino);
  String modeloImportar(String arquivo) => avancado(19, a: arquivo);

  /// Quantas cópias do modelo estão na cena aberta; `modeloAtualizar` refaz todas.
  int modeloCopias(String nome) => int.parse(avancado(23, a: nome));
  int modeloAtualizar(String nome) => int.parse(avancado(22, a: nome));

  // ---------- arquivos de `assets/` (caminhos como `sprites/a.png`) ----------

  List<String> arquivos() => [for (final n in avancado(25).split('\n')) if (n.isNotEmpty) n];

  /// "cena x", "script y"… que usam o arquivo.
  List<String> quemUsa(String arquivo) => [for (final n in avancado(26, a: arquivo).split('\n')) if (n.isNotEmpty) n];

  /// Troca o nome e acerta quem usa; devolve o caminho novo.
  String arquivoRenomear(String arquivo, String nome) => avancado(27, a: arquivo, b: nome);

  /// Vai para `.lixeira/` do projeto e sai de quem usava.
  void arquivoExcluir(String arquivo) => avancado(28, a: arquivo);

  /// A cena aberta inteira, como está no editor (o player com `--ao-vivo` aplica o que mudou).
  String cenaJson() => avancado(24);

  /// O objeto e os filhos como JSON, e o caminho de volta (copiar e colar, até entre cenas).
  String arvore(int id) => avancado(20, id: id);
  int inserir(String arvore, double x, double y) => int.parse(avancado(21, a: arvore, b: '$x,$y'));

  /// Componentes que o painel da entidade não edita campo a campo, como texto JSON.
  String componentesJson(int id) => avancado(0, id: id);
  void definirComponente(int id, String nome, String json) => avancado(1, id: id, a: nome, b: json);
  void removerComponente(int id, String nome) => avancado(2, id: id, a: nome);
  String estadoJson() => avancado(3);

  /// `estado.tela` que vale para o jogo todo (a da cena inicial), como JSON; `null` se está no padrão.
  String telaDoJogoJson() => avancado(13);

  /// Define a chave de `estado`; [json] vazio remove a chave.
  void definirEstado(String chave, String json) => avancado(4, a: chave, b: json);
  List<String> scripts() {
    final t = avancado(5);
    return t.isEmpty ? [] : t.split('\n');
  }

  String lerScript(String nome) => avancado(6, a: nome);
  void gravarScript(String nome, String texto) => avancado(7, a: nome, b: texto);

  /// Cria um script novo; recusa nome que já existe.
  void criarScript(String nome, String texto) => avancado(11, a: nome, b: texto);

  /// Copia um arquivo para `assets/<categoria>/` (sons, fontes, scripts) e devolve o caminho em `assets/`.
  String importarArquivo(String categoria, String caminho) => avancado(8, a: categoria, b: caminho);

  /// `Sprite.quadro`: [w] e [h] nulos tiram o campo.
  void spriteQuadro(int id, int? w, int? h) => avancado(9, id: id, a: (w == null || h == null) ? '' : '$w,$h');

  void spriteDefinir(int id, String arquivo) =>
      _ok(_comTexto(arquivo, (p, n) => _spriteDefinir(_h, id, p, n)));
  void spriteRemover(int id) => _ok(_spriteRemover(_h, id));
  void spriteOrigem(int id, double x, double y) => _ok(_spriteOrigem(_h, id, x, y));
  void spriteFlip(int id, bool x, bool y) => _ok(_spriteFlip(_h, id, x ? 1 : 0, y ? 1 : 0));
  void spriteEscala(int id, double escala) => _ok(_spriteEscala(_h, id, escala));

  /// `null` se a entidade não tem `Sprite`.
  InfoSprite? sprite(int id) {
    final out = calloc<Double>(6);
    try {
      _ok(_spriteInfo(_h, id, out, 6));
      if (out[0] == 0) return null;
      final arquivo = _bufferTexto((d, l) => _spriteArquivo(_h, id, d, l));
      final q = avancado(10, id: id).split(',');
      final quadro = q.length == 2 ? (int.tryParse(q[0]) ?? 0, int.tryParse(q[1]) ?? 0) : null;
      return InfoSprite(arquivo, out[1], out[2], out[3] != 0, out[4] != 0, out[5],
          (quadro != null && quadro.$1 > 0 && quadro.$2 > 0) ? quadro : null);
    } finally {
      calloc.free(out);
    }
  }

  void mover(int id, double x, double y) => _ok(_mover(_h, id, x, y));
  void cor(int id, int r, int g, int b) => _ok(_cor(_h, id, r, g, b));
  void tamanho(int id, int w, int h) => _ok(_tamanho(_h, id, w, h));
  void velocidade(int id, double vx, double vy) => _ok(_velocidade(_h, id, vx, vy));

  /// Id do retângulo mais acima no ponto, ou null.
  int? escolher(double x, double y) {
    final r = _escolher(_h, x, y, _out64);
    if (r == efNaoEncontrado) return null;
    _ok(r);
    return _out64.value;
  }

  Propriedades propriedades(int id) {
    _ok(_prop(_h, id, _outProp, 9));
    final v = _outProp.asTypedList(9);
    return Propriedades(v[0], v[1], v[2], v[3], v[4].round(), v[5].round(), v[6].round(), v[7], v[8]);
  }

  /// Um único acesso em lote. O buffer do Rust só vale até a próxima chamada; por isso é copiado aqui, uma vez por quadro.
  Quadro _ler(int codigo) {
    _ok(codigo);
    final n = _outN.value;
    if (n == 0) return Quadro(Float32List(0), _stride);
    return Quadro(Float32List.fromList(_outDados.value.asTypedList(n * _stride)), _stride);
  }

  Quadro itensDocumento() => _ler(_itensDoc(_h, _outDados, _outN));
  Quadro itensPrevia() => _ler(_itensPrevia(_h, _outDados, _outN));

  void nome(int id, String nome) =>
      _ok(_comTexto(nome, (p, n) => _nomeDefinir(_h, id, p, n)));

  /// O jogo que se entrega: começa na cena inicial, seja qual for a aberta (que tem de estar salva).
  void exportarJogo(String pasta) => _ok(_comTexto(pasta, (p, n) => _exportarJogo(_h, p, n)));

  /// Valida pelo contrato real e grava `<pasta>/cena.json` + `<pasta>/assets/` (o pacote que o player abre). Começa na cena
  /// aberta.
  void exportar(String pasta) => _ok(_comTexto(pasta, (p, n) => _exportar(_h, p, n)));

  /// Nomes na ordem de [itensDocumento]. Um único acesso em lote (4 bytes de tamanho + UTF-8 por nome), copiado aqui.
  List<String> nomesDocumento() {
    final dados = calloc<Pointer<Uint8>>();
    final len = calloc<IntPtr>();
    try {
      _ok(_nomesDoc(_h, dados, len));
      final b = len.value == 0
          ? Uint8List(0)
          : Uint8List.fromList(dados.value.asTypedList(len.value));
      final bd = ByteData.sublistView(b);
      final r = <String>[];
      var i = 0;
      while (i + 4 <= b.length) {
        final t = bd.getUint32(i, Endian.little);
        r.add(utf8.decode(b.sublist(i + 4, i + 4 + t), allowMalformed: true));
        i += 4 + t;
      }
      return r;
    } finally {
      calloc.free(dados);
      calloc.free(len);
    }
  }

  // ---------- projeto e recentes ----------

  /// Cria `<pai>/<nome>` (projeto.json, cenas/principal.json, assets/), abre a cena inicial e a torna a atual.
  void projetoCriar(String pai, String nome) {
    final bp = utf8.encode(pai), bn = utf8.encode(nome);
    final pp = calloc<Uint8>(bp.isEmpty ? 1 : bp.length);
    final pn = calloc<Uint8>(bn.isEmpty ? 1 : bn.length);
    try {
      if (bp.isNotEmpty) pp.asTypedList(bp.length).setAll(0, bp);
      if (bn.isNotEmpty) pn.asTypedList(bn.length).setAll(0, bn);
      _ok(_projCriar(_h, pp, bp.length, pn, bn.length));
    } finally {
      calloc.free(pp);
      calloc.free(pn);
    }
  }

  void projetoAbrir(String pasta) => _ok(_comTexto(pasta, (p, n) => _projAbrir(_h, p, n)));
  void projetoFechar() => _ok(_projFechar(_h));
  bool get projetoAtivo => _projAtivo(_h) == 1;

  /// 0 = nome, 1 = pasta, 2 = cena inicial, 3 = arquivo da cena aberta, 4 = nome da cena aberta.
  String projetoTexto(int campo) {
    final dados = calloc<Pointer<Uint8>>();
    final len = calloc<IntPtr>();
    try {
      _ok(_projTexto(_h, campo, dados, len));
      if (len.value == 0) return '';
      return utf8.decode(dados.value.asTypedList(len.value), allowMalformed: true);
    } finally {
      calloc.free(dados);
      calloc.free(len);
    }
  }

  // ---------- cenas do projeto ----------

  /// Cenas do projeto atual, em ordem alfabética.
  List<Cena> cenas() {
    final dados = calloc<Pointer<Uint8>>();
    final len = calloc<IntPtr>();
    try {
      _ok(_cenasListar(_h, dados, len));
      if (len.value == 0) return [];
      final b = Uint8List.fromList(dados.value.asTypedList(len.value));
      final bd = ByteData.sublistView(b);
      final r = <Cena>[];
      var i = 0;
      while (i < b.length) {
        final flags = b[i];
        final t = bd.getUint32(i + 1, Endian.little);
        final nome = utf8.decode(b.sublist(i + 5, i + 5 + t), allowMalformed: true);
        i += 5 + t;
        r.add(Cena(nome, flags & 1 != 0, flags & 2 != 0));
      }
      return r;
    } finally {
      calloc.free(dados);
      calloc.free(len);
    }
  }

  /// Nome da cena aberta.
  String get cenaAtual => projetoTexto(4);

  /// `forcar` descarta alterações não salvas: só depois de perguntar ao usuário.
  void cenaAbrir(String nome, {bool forcar = false}) =>
      _ok(_comTexto(nome, (p, n) => _cenaAbrir(_h, p, n, forcar ? 1 : 0)));
  void cenaCriar(String nome, {bool forcar = false}) =>
      _ok(_comTexto(nome, (p, n) => _cenaCriar(_h, p, n, forcar ? 1 : 0)));
  void cenaExcluir(String nome) => _ok(_comTexto(nome, (p, n) => _cenaExcluir(_h, p, n)));
  void cenaDefinirInicial(String nome) => _ok(_comTexto(nome, (p, n) => _cenaInicial(_h, p, n)));

  void cenaRenomear(String de, String para, {bool forcar = false}) {
    final bd = utf8.encode(de), bp = utf8.encode(para);
    final pd = calloc<Uint8>(bd.isEmpty ? 1 : bd.length);
    final pp = calloc<Uint8>(bp.isEmpty ? 1 : bp.length);
    try {
      if (bd.isNotEmpty) pd.asTypedList(bd.length).setAll(0, bd);
      if (bp.isNotEmpty) pp.asTypedList(bp.length).setAll(0, bp);
      _ok(_cenaRenomear(_h, pd, bd.length, pp, bp.length, forcar ? 1 : 0));
    } finally {
      calloc.free(pd);
      calloc.free(pp);
    }
  }

  void recentesConfig(String arquivo) => _ok(_comTexto(arquivo, (p, n) => _recConfig(_h, p, n)));
  void recentesRemover(String pasta) => _ok(_comTexto(pasta, (p, n) => _recRemover(_h, p, n)));

  List<Recente> recentes() {
    final dados = calloc<Pointer<Uint8>>();
    final len = calloc<IntPtr>();
    try {
      _ok(_recListar(_h, dados, len));
      if (len.value == 0) return [];
      final b = Uint8List.fromList(dados.value.asTypedList(len.value));
      final bd = ByteData.sublistView(b);
      final r = <Recente>[];
      var i = 0;
      String campo() {
        final t = bd.getUint32(i, Endian.little);
        final s = utf8.decode(b.sublist(i + 4, i + 4 + t), allowMalformed: true);
        i += 4 + t;
        return s;
      }

      while (i < b.length) {
        final existe = b[i] == 1;
        i += 1;
        final nome = campo();
        r.add(Recente(existe, nome, campo()));
      }
      return r;
    } finally {
      calloc.free(dados);
      calloc.free(len);
    }
  }

  void previaIniciar() => _ok(_previaIniciar(_h));
  void previaParar() => _ok(_previaParar(_h));
  bool get previaAtiva => _previaAtiva(_h) == 1;

  /// Avança a prévia [segundos] de tempo real; o Rust decide quantos passos fixos dar. Devolve os passos dados.
  int previaAvancar(double segundos) {
    _ok(_previaAvancar(_h, segundos, _outPassos));
    return _outPassos.value;
  }

  void liberar() {
    if (_liberado) return;
    _liberado = true;
    _liberar(_h);
    calloc.free(_outDados);
    calloc.free(_outN);
    calloc.free(_out64);
    calloc.free(_outProp);
    calloc.free(_outPassos);
  }
}
