import 'package:flutter_test/flutter_test.dart';
import 'package:motor_editor_app/ui_modelo.dart';

(double, double) medir(Json e) => (100, 20);

Json el(ModeloUi m, String id) {
  Json? achar(List<Object?> l) {
    for (final e in l) {
      if (e is! Json) continue;
      if (e['id'] == id) return e;
      final f = achar(e['filhos'] is List ? e['filhos'] as List : const []);
      if (f != null) return f;
    }
    return null;
  }

  return achar(m.raiz)!;
}

void main() {
  test('posição pela âncora, como no player', () {
    final d = dispor([
      {'tipo': 'painel', 'ancora': 'base_dir', 'x': -10, 'y': -20, 'w': 100, 'h': 50, 'filhos': [
        {'tipo': 'texto', 'texto': 'a', 'ancora': 'centro'}
      ]},
      {'tipo': 'painel', 'visivel': false, 'w': 10, 'h': 10},
    ], 800, 450, medir);
    expect(d.length, 2);
    expect((d[0].caixa.x, d[0].caixa.y), (690, 380));
    expect((d[1].caixa.x, d[1].caixa.y, d[1].caixa.w), (690, 395, 100));
    expect(d[1].caminho, [0, 0]);
  });

  test('coluna e linha arrumam os filhos; o oculto não ocupa lugar', () {
    List<Disposto> com(String l) => dispor([
          {'tipo': 'painel', 'w': 200, 'h': 200, 'layout': l, 'margem': 10, 'espaco': 5, 'filhos': [
            {'tipo': 'painel', 'w': 30, 'h': 20},
            {'tipo': 'painel', 'w': 30, 'h': 20, 'visivel': false},
            {'tipo': 'painel', 'w': 30, 'h': 20},
          ]},
        ], 800, 450, medir);
    expect(com('coluna').last.caixa.y, 35);
    expect(com('linha').last.caixa.x, 45);
    expect(com('linha').last.fila, 'linha');
  });

  test('trocar a âncora não tira o elemento do lugar', () {
    const tela = Caixa(0, 0, 800, 450);
    final e = <String, dynamic>{'tipo': 'painel', 'x': 600, 'y': 300, 'w': 100, 'h': 40};
    final antes = dispor([e], 800, 450, medir).single.caixa;
    for (final a in ancoras.keys) {
      posicionar(e, antes, tela, ancora: a);
      final d = dispor([e], 800, 450, medir).single.caixa;
      expect((d.x, d.y), (antes.x, antes.y), reason: a);
    }
    expect(ancoraPerto(antes, tela), 'base_dir');
    expect(ancoraPerto(const Caixa(350, 10, 100, 30), tela), 'topo');
  });

  test('encaixar puxa para o centro e as bordas', () {
    const tela = Caixa(0, 0, 800, 450);
    final (c, linhas) = encaixar(const Caixa(347, 3, 100, 50), [tela], 6);
    expect((c.x, c.y), (350, 0));
    expect(linhas, [(true, 400.0), (false, 0.0)]);
    expect(encaixar(const Caixa(200, 100, 100, 50), [tela], 6).$2, isEmpty);
  });

  test('criar elementos: ids livres, variáveis declaradas e nada além do necessário muda', () {
    final original = <String, dynamic>{'vars': {'pontos': 3}, 'gravidade': {'x': 0, 'y': 0}, 'controles': []};
    final m = ModeloUi(original);
    for (final t in tiposUi) {
      expect(m.inserir(m.novo(t.$1, arquivo: 'a.png', tamanho: (900, 300)), const []), isNotNull);
      expect(m.inserir(m.novo(t.$1, arquivo: 'a.png'), const []), isNotNull);
    }
    final ids = m.ids;
    expect(ids, containsAll(['botao', 'botao_2', 'analogico_2']));
    expect(ids.length, tiposUi.length * 2 + 2); // cada botão traz o texto como filho
    expect(m.vars.keys, containsAll(['pontos', 'analogico_forca', 'joystick_angulo', 'barra_valor', 'barra_2_valor']));
    expect(el(m, 'joystick')['mover'], isTrue);
    expect(el(m, 'analogico')['mover'], isFalse);
    expect(el(m, 'imagem')['w'], 300);
    expect(m.mudancas(original).keys.toSet(), {'interface', 'vars'});
    expect(ModeloUi(original).mudancas(original), isEmpty);
    m.definirTexto(el(m, 'texto'), 'Ouro {ouro} de {pontos}');
    expect(m.vars['ouro'], 0);
    expect(m.vars['pontos'], 3);
    expect(expandirTexto('{pontos} {nada}', m.vars), '3 {nada}');
  });

  test('ação do botão vira regra, volta igual e acompanha o id', () {
    final m = ModeloUi({'controles': []});
    expect(m.criarInterface('loja'), isTrue);
    m.atual = null;
    m.inserir(m.novo('botao'), const []);
    final b = el(m, 'botao');
    expect(m.acaoDe(b), const AcaoToque('nada'));
    m.definirAcao(b, const AcaoToque('abrir_interface', 'loja'));
    expect(m.regras, [
      {'quando': {'evento': 'ui', 'nome': 'botao'}, 'fazer': [{'abrir_interface': {'nome': 'loja'}}]}
    ]);
    expect(m.renomear(b, 'abrir'), isTrue);
    expect(m.acaoDe(b), const AcaoToque('abrir_interface', 'loja'));
    expect(m.renomearInterface('loja', 'mercado'), isTrue);
    expect(m.acaoDe(b).valor, 'mercado');
    m.definirAcao(b, const AcaoToque('entrada', 'tiro'));
    expect(m.regras, isEmpty);
    expect(b['entrada'], 'tiro');
    expect(m.vars['botao_tiro'], isFalse);
    // Regra com condição é do dev: fica como está.
    m.definirAcao(b, const AcaoToque('nada'));
    (m.estado['regras'] as List).add(<String, dynamic>{
      'quando': <String, dynamic>{'evento': 'ui', 'nome': 'abrir'},
      'se': [],
      'fazer': [],
    });
    expect(m.acaoDe(b).tipo, 'propria');
    m.definirAcao(b, const AcaoToque('propria'));
    expect(m.regras.length, 1);
    m.remover(m.caminhoDe(b)!);
    expect(m.regras, isEmpty);
  });

  test('excluir uma interface leva junto quem a abria', () {
    final m = ModeloUi({'controles': []})..criarInterface('loja');
    m.inserir(m.novo('botao'), const []);
    m.definirAcao(m.em([0])!, const AcaoToque('fechar_interface', 'loja'));
    m.atual = null;
    m.inserir(m.novo('botao'), const []);
    expect(m.em([0])!['id'], 'botao_2');
    m.definirAcao(m.em([0])!, const AcaoToque('abrir_interface', 'loja'));
    m.excluirInterface('loja');
    expect(m.regras, isEmpty);
    expect(m.mudancas({'controles': []}).containsKey('interfaces'), isFalse);
    expect(m.criarInterface('Loja do Zé'), isFalse);
    expect(arrumarNome('Loja do Zé'), 'loja_do_ze');
  });

  test('mover entre painéis, reordenar, duplicar e o limite de níveis', () {
    final m = ModeloUi({});
    final p = m.inserir(m.novo('painel'), const [])!;
    m.inserir(m.novo('botao'), const []);
    m.definirAcao(m.em([1])!, const AcaoToque('pausar'));
    expect(m.levarPara([1], p), [0, 0]);
    expect(m.levarPara([0], [0, 0]), isNull, reason: 'dentro dele mesmo');
    final d = m.duplicar([0])!;
    expect(d, [1]);
    expect(m.em([1, 0])!['id'], 'botao_2');
    expect(m.acaoDe(m.em([1, 0])!), const AcaoToque('pausar'), reason: 'a cópia faz o mesmo que o original');
    expect(m.reordenar([1], -1), [0]);
    expect(m.em([0])!['id'], 'painel_2');
    expect(m.levarPara([0, 0], const []), [2]);
    var pai = <int>[];
    for (var i = 0; i < maxNiveis; i++) {
      pai = m.inserir(m.novo('painel'), pai)!;
    }
    expect(m.inserir(m.novo('painel'), pai), isNull);
  });

  test('controles antigos viram elementos no mesmo lugar', () {
    final m = ModeloUi({
      'controles': [
        {'tipo': 'direcional', 'x': 0.2, 'y': 0.8, 'raio': 0.1},
        {'tipo': 'botao', 'nome': 'acao', 'x': 0.9, 'y': 0.8, 'raio': 0.1},
      ]
    });
    expect(m.controlesAntigos, isTrue);
    m.converterControles(800, 450);
    expect(m.controlesAntigos, isFalse);
    final d = dispor(m.raiz, 800, 450, medir);
    expect((d[0].caixa.cx, d[0].caixa.cy, d[0].caixa.w), (160, 360, 90));
    expect((d[1].caixa.cx, d[1].caixa.cy), (720, 360));
    expect(m.em([0])!['ancora'], 'base_esq');
    expect(m.acaoDe(m.em([1])!), const AcaoToque('entrada', 'acao'));
    expect(ModeloUi({}).joystickAutomatico, isTrue);
  });

  test('trocar a imagem do fundo guarda a cor e os cantos', () {
    final m = ModeloUi({'controles': []});
    final b = m.novo('botao');
    expect(ModeloUi.imagemDe(b), 'motor/arredondado.png');
    ModeloUi.porImagem(b, null);
    expect(b['estilo'], {'cor': [58, 96, 190], 'raio': 12});
    expect(b['hover'], {'cor': [76, 116, 214]});
    ModeloUi.porImagem(b, 'motor/arredondado.png');
    expect(b, {...m.novo('botao'), 'id': b['id']});
    // Um PNG colorido não fica pintado com a cor de antes, nem no hover.
    ModeloUi.porImagem(b, 'ui/botao.png');
    expect(b['estilo']['imagem'], {'arquivo': 'ui/botao.png'});
    expect(b.containsKey('hover'), false);
    ModeloUi.porImagem(b, 'motor/circulo.png');
    expect(b['estilo']['imagem'], {'arquivo': 'motor/circulo.png'});
  });

  test('o texto do botão é um filho; o antigo pode ser separado', () {
    final m = ModeloUi({'controles': []});
    final b = m.novo('botao');
    expect(ModeloUi.textoDe(b)!['texto'], 'Botão');
    final velho = <String, dynamic>{'id': 'ok', 'tipo': 'botao', 'texto': 'OK', 'cor_texto': [1, 2, 3], 'tamanho': 18, 'fonte': fontePadrao};
    m.inserir(velho, const []);
    expect(identical(ModeloUi.textoDe(velho), velho), true);
    m.separarTexto(velho);
    expect(velho, {
      'id': 'ok',
      'tipo': 'botao',
      'filhos': [
        {'id': 'ok_texto', 'tipo': 'texto', 'texto': 'OK', 'ancora': 'centro', 'fonte': fontePadrao, 'tamanho': 18, 'cor': [1, 2, 3]}
      ]
    });
  });

  test('cadeado vale para os filhos, acompanha o nome e some da cena vazio', () {
    final original = <String, dynamic>{
      'controles': [],
      'interface': [
        {'id': 'p', 'tipo': 'painel', 'w': 50, 'h': 50, 'filhos': [
          {'id': 't', 'tipo': 'texto', 'texto': 'a'}
        ]}
      ]
    };
    final m = ModeloUi(original);
    m.alternarCadeado(el(m, 'p'));
    expect((m.trancado([0]), m.trancado([0, 0])), (true, true));
    m.renomear(el(m, 'p'), 'caixa');
    expect(m.travado(el(m, 'caixa')), true);
    m.alternarCadeado(el(m, 'caixa'));
    expect(m.estado.containsKey('editor'), false);
  });

  test('agrupar não tira o elemento do lugar', () {
    final m = ModeloUi({'controles': [], 'interface': [{'id': 'x', 'tipo': 'painel', 'ancora': 'centro', 'x': 30, 'w': 100, 'h': 40}]});
    final antes = dispor(m.raiz, 800, 450, medir).single;
    m.agrupar([0], antes.caixa, antes.pai);
    final d = dispor(m.raiz, 800, 450, medir);
    expect(d.length, 2);
    expect((d[1].caixa.x, d[1].caixa.y, d[1].caixa.w), (antes.caixa.x, antes.caixa.y, 100));
    expect(d[0].caixa.x, antes.caixa.x - 12);
  });

  test('só no PC ou só no celular', () {
    final l = [
      {'tipo': 'painel', 'w': 5, 'h': 5, 'so_em': 'celular'},
      {'tipo': 'painel', 'w': 5, 'h': 5, 'so_em': 'pc'},
    ];
    expect(dispor(l, 800, 450, medir).length, 2);
    expect(dispor(l, 800, 450, medir, celular: true).single.el['so_em'], 'celular');
    expect(dispor(l, 800, 450, medir, celular: false).single.el['so_em'], 'pc');
  });

  test('sombra suave soma a força pedida', () {
    expect(camadasDaSombra(0, 0.4), [(0, 0.4)]);
    final soma = 1 - camadasDaSombra(8, 0.5).fold<double>(1, (f, c) => f * (1 - c.$2));
    expect((soma - 0.5).abs() < 0.01, true);
  });

  test('texto quebra e encurta como no player', () {
    double medir(String s) => s.length.toDouble();
    expect(quebrarTexto('um dois tres quatro', 9, medir), ['um dois', 'tres', 'quatro']);
    expect(quebrarTexto('abcdefghij kl', 4, medir), ['abcd', 'efgh', 'ij', 'kl']);
    expect(encurtarTexto('abcdef', 5, medir), 'abcd…');
    expect(encurtarTexto('abc', 5, medir), 'abc');
  });

  test('segurar passa as regras do botão para o evento certo e volta', () {
    final m = ModeloUi({'controles': []});
    m.criarInterface('loja');
    m.atual = null;
    final b = m.novo('botao');
    m.inserir(b, const []);
    m.definirAcao(b, const AcaoToque('abrir_interface', 'loja'));
    m.definirQuando(b, 'segurar');
    expect(b['segurar'], 1);
    expect((m.regras.single as Json)['quando'], {'evento': 'ui', 'nome': 'botao', 'tipo': 'segurou'});
    expect(m.acaoDe(b), const AcaoToque('abrir_interface', 'loja'));
    m.definirAcao(b, const AcaoToque('fechar_interface', 'loja'));
    expect((m.regras.single as Json)['quando']['tipo'], 'segurou');
    m.definirQuando(b, 'repetir');
    expect(b.containsKey('segurar'), false);
    expect((m.regras.single as Json)['quando'], {'evento': 'ui', 'nome': 'botao'});
    m.definirAcao(b, const AcaoToque('entrada', 'acao'));
    expect(b.containsKey('repetir'), false);
  });

  test('espaços iguais e agrupar vários', () {
    final r = distribuir(const [Caixa(0, 5, 10, 10), Caixa(90, 0, 10, 10), Caixa(12, 9, 20, 10)], true);
    expect([for (final c in r) c.x], [0, 90, 40]);
    expect([for (final c in r) c.y], [5, 0, 9]);
    final m = ModeloUi({
      'controles': [],
      'interface': [
        for (final (i, id) in ['a', 'b', 'c'].indexed) {'id': id, 'tipo': 'painel', 'x': i * 50, 'y': 10, 'w': 20, 'h': 20}
      ]
    });
    final c = m.agruparVarios([[0], [2]], const [Caixa(0, 10, 20, 20), Caixa(100, 10, 20, 20)], const Caixa(0, 0, 800, 450));
    expect(c, [0]);
    expect([for (final e in m.raiz) (e as Map)['id']], ['painel', 'b']);
    final p = m.em([0])!;
    expect([p['x'], p['y'], p['w'], p['h']], [-12, -2, 144, 44]);
    expect([for (final f in p['filhos'] as List) (f['id'], f['x'], f['y'])], [('a', 12, 12), ('c', 112, 12)]);
  });

  test('números curtos no texto, como no jogo', () {
    String pronto(String t) => textoPronto({'texto': t, 'abreviar': true}, {'n': 2500000});
    expect(pronto('Ouro {n}, 1540, 999 e 1000'), 'Ouro 2.5M, 1.5K, 999 e 1K');
    expect(textoPronto({'texto': '1540'}, const {}), '1540');
  });
}
