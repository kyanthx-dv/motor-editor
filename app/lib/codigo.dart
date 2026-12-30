// Editor de script em aba: cores para Luau e Rhai, números de linha, recuo automático e uma ajuda com trechos prontos.
// Só edita texto; quem grava é a tela do editor.
import 'dart:math' as math;

import 'package:flutter/material.dart';
import 'package:flutter/services.dart';

import 'interface.dart';
import 'blocos.dart';
import 'tema.dart';

const double _alturaLinha = 20;
const double _fonte = 14;

/// Arquivos `.luau` usam Lua; `.rhai` usam Rhai.
bool ehLua(String nome) => nome.toLowerCase().endsWith('.luau');

/// Controlador de texto que pinta Luau ou Rhai.
class ControleCodigo extends TextEditingController {
  ControleCodigo({super.text, this.lua = false});
  final bool lua;

  static final _pedacosLua = RegExp(
    r'(--[^\n]*)'
    r'|("(?:\\.|[^"\\\n])*"|\x27(?:\\.|[^\x27\\\n])*\x27)'
    r'|\b(function|end|local|if|then|else|elseif|for|in|while|do|repeat|until|return|break|continue|true|false|nil|and|or|not)\b'
    r'|\b(e|math|dados)\b(?=[.:\[])'
    r'|\b(\d+(?:\.\d+)?)\b',
  );

  static final _pedacos = RegExp(
    r'(//[^\n]*)'
    r'|("(?:\\.|[^"\\\n])*")'
    r'|\b(fn|let|const|if|else|for|in|while|loop|return|break|continue|true|false|switch)\b'
    r'|\b(e|math|dados)\b(?=[.\[])'
    r'|\b(\d+(?:\.\d+)?)\b',
  );

  @override
  TextSpan buildTextSpan({required BuildContext context, TextStyle? style, required bool withComposing}) {
    final claro = temaAtual.value.claro;
    final cores = <Color>[
      Cores.fraco, // comentário
      claro ? const Color(0xFF2E7D32) : const Color(0xFF9CD67A), // texto
      claro ? const Color(0xFF7B2FA8) : const Color(0xFFC792EA), // palavra da linguagem
      claro ? const Color(0xFF0D62B0) : const Color(0xFF6CC4F5), // e, math, dados
      Cores.acento, // número
    ];
    final partes = <TextSpan>[];
    var fim = 0;
    for (final m in (lua ? _pedacosLua : _pedacos).allMatches(text)) {
      if (m.start > fim) partes.add(TextSpan(text: text.substring(fim, m.start)));
      var cor = Cores.texto;
      for (var g = 1; g <= cores.length; g++) {
        if (m.group(g) != null) cor = cores[g - 1];
      }
      partes.add(TextSpan(text: m.group(0), style: TextStyle(color: cor)));
      fim = m.end;
    }
    if (fim < text.length) partes.add(TextSpan(text: text.substring(fim)));
    return TextSpan(style: style, children: partes);
  }
}

/// Onde um trecho da ajuda entra: comandos vão sempre para dentro de uma função; uma função que já
/// existe não é repetida. Devolve o texto novo e a posição do cursor.
(String, int) inserirTrecho(String texto, int cursor, String trecho, bool lua) {
  cursor = cursor.clamp(0, texto.length);
  final funcao = RegExp(r'^(?:function|fn)\s+(\w+)').firstMatch(trecho);
  String noFim(String bloco) {
    final sep = texto.isEmpty ? '' : (texto.endsWith('\n') ? '\n' : '\n\n');
    return '$texto$sep$bloco';
  }

  RegExpMatch? cabecalho(String nome) =>
      RegExp('^(?:function|fn)[ \\t]+$nome\\b[^\\n]*', multiLine: true).firstMatch(texto);

  if (funcao != null) {
    final ja = cabecalho(funcao.group(1)!);
    if (ja != null) return (texto, ja.end);
    final novo = noFim(trecho);
    return (novo, novo.length);
  }

  if (lua && RegExp(r'^(quando|a_cada)\(').hasMatch(trecho)) {
    // Evento novo: sempre fora das funções. O cursor fica na linha de dentro.
    final novo = noFim(trecho);
    final corpo = novo.indexOf('\n', novo.length - trecho.length) + 1;
    return (novo.replaceRange(corpo, corpo, '  \n'), corpo + 2);
  }

  final dentro = trecho.trimRight().split('\n').map((l) => '  $l\n').join();
  final inicio = cursor == 0 ? 0 : texto.lastIndexOf('\n', cursor - 1) + 1;
  var fim = texto.indexOf('\n', cursor);
  if (fim < 0) fim = texto.length;
  final linha = texto.substring(inicio, fim);

  // um evento registrado (`quando(..., function(e)`) também é uma função
  final abre = RegExp(lua ? r'^(function\b|(quando|a_cada)\s*\(.*\bfunction\b)' : r'^fn\b');
  var emFuncao = false;
  final antes = texto.substring(0, cursor == fim ? fim : inicio).split('\n');
  for (final l in antes) {
    if (abre.hasMatch(l)) {
      final t = l.trimRight();
      emFuncao = !(t.endsWith('}') || RegExp(r'\bend\)?$').hasMatch(t));
    } else if (RegExp(r'^(end\b|\})').hasMatch(l)) {
      emFuncao = false;
    }
  }

  String colocar(int de, int ate, String bloco) => texto.replaceRange(de, ate, bloco);
  if (emFuncao) {
    if (linha.trim().isEmpty) {
      final ate = fim < texto.length ? fim + 1 : fim;
      return (colocar(inicio, ate, dentro), inicio + dentro.length);
    }
    if (cursor == inicio) return (colocar(inicio, inicio, dentro), inicio + dentro.length);
    if (fim == texto.length) return (colocar(fim, fim, '\n$dentro'), fim + 1 + dentro.length);
    return (colocar(fim + 1, fim + 1, dentro), fim + 1 + dentro.length);
  }
  final passo = cabecalho('a_cada_passo');
  if (passo != null && !RegExp(r'(\}|\bend)\s*$').hasMatch(passo.group(0)!)) {
    if (passo.end == texto.length) return (colocar(passo.end, passo.end, '\n$dentro'), passo.end + 1 + dentro.length);
    return (colocar(passo.end + 1, passo.end + 1, dentro), passo.end + 1 + dentro.length);
  }
  final bloco = lua ? 'function a_cada_passo(e, dt)\n${dentro}end\n' : 'fn a_cada_passo(e, dt) {\n$dentro}\n';
  final novo = noFim(bloco);
  return (novo, novo.length);
}

const _campos = ['x', 'y', 'vx', 'vy', 'entrada_x', 'entrada_y', 'acao', 'id', 'nome', 'tempo'];
const _metodos = [
  'ler', 'definir', 'somar', 'emitir', 'tingir', 'piscar', 'destruir', 'clonar', 'parar', 'salvar', 'obter', 'velocidade',
  'hit_stop', 'interpolar', 'trocar_sprite', 'colorir', 'cobrir', 'arco_iris', 'mudar_luz', 'mudar_brilho', 'escurecer', 'mudar_ui', 'ligar', 'desligar', 'pai', 'filhos', 'filho', 'atributo', 'atributo_de', 'chamar', 'sortear',
  'dados_empurrar', 'dados_remover', 'dados_limpar', 'dados_definir', 'dados_apagar', 'dados_somar',
];
/// Só em Luau.
const _camposLua = [..._campos, 'vars', 'toque_x', 'toque_y'];
const _metodosLua = [
  ..._metodos, 'avisar', 'ir_para', 'reiniciar_cena', 'pausar', 'salvar_jogo', 'carregar_jogo', 'novo_jogo', 'tem_jogo_salvo', 'dialogo', 'tremer', 'efeito', 'particulas', 'camera_seguir', 'camera_zoom', 'animar', 'ritmo',
  'perto', 'sorteado', 'todos', 'contar', 'guardar', 'guardado', 'ultima_copia', 'lembrar', 'lembrado', 'criar', 'pintar', 'pintar_celula', 'tamanho_do_mapa', 'tile_em', 'tecla', 'tela_apertada', 'tocar', 'musica', 'parar_musica',
];
const _eventos = ['botao', 'tocar', 'clicado', 'comecar', 'passo', 'tecla', 'tela', 'acao', 'aviso', 'evento'];
const _tiposDeBotao = ['tocado', 'segurou', 'apertou', 'soltou', 'entrou', 'saiu'];
const _math = [
  'random', 'randomSeed', 'noise', 'noiseSeed', 'clamp', 'lerp', 'dist', 'floor', 'ceil', 'round', 'abs', 'sqrt', 'min', 'max',
  'sin', 'cos', 'atan2', 'pi',
];
const _palavrasLua = [
  'function', 'end', 'local', 'if', 'then', 'else', 'elseif', 'for', 'while', 'return', 'true', 'false', 'nil', 'and', 'not',
  'math', 'dados', 'jogo', 'quando', 'a_cada', 'esperar', 'esperar_quadro', 'esperar_ate', 'falar', 'perguntar', 'a_cada_passo', 'ao_iniciar', 'ao_colidir',
  'traduzir', 'lingua', 'na_app', 'tem_internet', 'nome_do_jogador', 'enviar_pontos', 'mostrar_ranking', 'guardar_na_nuvem', 'ler_da_nuvem',
];
const _palavrasRhai = [
  'fn', 'let', 'if', 'else', 'for', 'while', 'return', 'true', 'false', 'math', 'dados', 'a_cada_passo', 'ao_iniciar',
  'ao_colidir',
];

/// O que cada sugestão faz: como se escreve e uma frase.
const ajudas = <String, (String, String)>{
  'quando': ('quando("botao", "id", function(e) ... end)', 'roda quando algo acontece'),
  'a_cada': ('a_cada(segundos, function(e) ... end)', 'roda de tempos em tempos'),
  'esperar': ('esperar(segundos)', 'para aqui e continua depois; o jogo não para'),
  'esperar_quadro': ('esperar_quadro()', 'até o próximo passo do jogo'),
  'esperar_ate': ('esperar_ate(function() return ... end)', 'até a resposta ser verdadeira'),
  'falar': ('falar("Ana", "Olá!")', 'abre a caixa de fala e espera fechar'),
  'perguntar': ('perguntar("Ana", "Vamos?", "Sim", "Não")', 'devolve o número da resposta escolhida'),
  'traduzir': ('traduzir("Boa!")', 'o texto na língua de quem joga'),
  'lingua': ('lingua()', '"pt", "en", "es"…'),
  'na_app': ('na_app()', 'o jogo foi aberto na app da Veyra?'),
  'tem_internet': ('tem_internet()', 'a app tem internet agora?'),
  'nome_do_jogador': ('nome_do_jogador()', 'o nome de quem joga na app'),
  'enviar_pontos': ('enviar_pontos("Recorde", jogo.pontos)', 'só fica o melhor de cada jogador'),
  'mostrar_ranking': ('mostrar_ranking("Recorde")', 'abre o ranking; o jogo espera'),
  'guardar_na_nuvem': ('guardar_na_nuvem("nível", jogo.nivel)', 'guarda para este jogador, em qualquer aparelho'),
  'ler_da_nuvem': ('ler_da_nuvem("nível")', 'o que foi guardado, ou nil'),
  'ir_para': ('ir_para("cena", "circulo", segundos)', 'troca de cena'),
  'reiniciar_cena': ('reiniciar_cena()', 'recomeça a cena'),
  'pausar': ('pausar()', 'abre o menu de pausa'),
  'salvar_jogo': ('salvar_jogo()', 'grava o progresso'),
  'carregar_jogo': ('carregar_jogo()', 'volta ao progresso gravado; sem nenhum, não faz nada'),
  'novo_jogo': ('novo_jogo()', 'apaga o progresso e começa do zero'),
  'tem_jogo_salvo': ('tem_jogo_salvo()', 'há progresso gravado?'),
  'dialogo': ('dialogo("nome")', 'abre um diálogo pronto'),
  'tremer': ('tremer(força, segundos)', 'treme a câmera'),
  'efeito': ('efeito("flash", {cor = {255, 0, 0}, duracao = 0.2})', 'efeito na tela'),
  'particulas': ('particulas("faisca", x, y)', 'faisca, explosao, fumaca, poeira, brilho, folhas, confete'),
  'camera_seguir': ('camera_seguir("objeto")', 'a câmera segue o objeto; sem nome, para'),
  'camera_zoom': ('camera_zoom(vezes, segundos)', 'aproxima ou afasta'),
  'ritmo': ('ritmo(0.5, segundos)', 'velocidade do tempo só deste objeto: 0 a 4, 1 é o normal'),
  'animar': ('animar("animação")', 'toca uma animação do objeto'),
  'perto': ('perto("nome ou etiqueta", distância)', 'o objeto mais perto, ou nil'),
  'sorteado': ('sorteado("nome ou etiqueta")', 'um objeto qualquer, ou nil'),
  'todos': ('todos("nome ou etiqueta")', 'lista com todos'),
  'contar': ('contar("nome ou etiqueta")', 'quantos existem'),
  'guardar': ('guardar("alvo", objeto)', 'variável de objeto do jogo inteiro'),
  'guardado': ('guardado("alvo")', 'o objeto guardado, ou nil'),
  'ultima_copia': ('ultima_copia()', 'a cópia do clonar, no passo seguinte'),
  'lembrar': ('lembrar(objeto)', 'guarda os últimos dados dele, mesmo depois de sumir'),
  'lembrado': ('lembrado("alvo")', 'o objeto ou, se já sumiu, como ele era; .existe diz qual'),
  'criar': ('criar{forma = "circulo", x = 0, y = 0, cor = {255, 0, 0}}', 'objeto novo: forma ou imagem, w, h, corpo, vida, texto, script…'),
  'pintar': ('pintar("mapa", x, y, tile)', 'põe um tile no ponto do mundo; 0 apaga'),
  'pintar_celula': ('pintar_celula("mapa", coluna, linha, tile)', 'põe um tile na coluna e linha, a partir de 1'),
  'tamanho_do_mapa': ('tamanho_do_mapa("mapa")', 'colunas, linhas, tamanho do tile, x e y'),
  'tile_em': ('tile_em("mapa", x, y)', 'o tile que está ali'),
  'tela': ('tela', 'toque ou clique fora da interface'),
  'tela_apertada': ('tela_apertada()', 'o dedo ou o mouse está apertado agora'),
  'toque_x': ('toque_x', 'onde está o dedo ou o mouse'),
  'toque_y': ('toque_y', 'onde está o dedo ou o mouse'),
  'musica': ('musica("som", volume)', 'toca em laço; volume de 0 a 1'),
  'parar_musica': ('parar_musica()', 'silencia a música'),
  'jogo': ('jogo.variavel', 'variável do jogo: ler e mudar'),
  'vars': ('vars.nome', 'variável só deste objeto'),
  'avisar': ('avisar("nome", valor)', 'chega a quando("aviso", "nome", ...)'),
  'botao': ('botao', 'um botão da interface'),
  'tocar': ('tocar', 'encostar em outro objeto'),
  'clicado': ('clicado', 'clique ou toque neste objeto'),
  'comecar': ('comecar', 'uma vez, no começo'),
  'passo': ('passo', 'o tempo todo; não pode esperar'),
  'tecla': ('tecla', 'uma tecla do teclado'),
  'aviso': ('aviso', 'mandado por e:avisar'),
  'evento': ('evento', 'de um componente, como vida.morreu'),
  'x': ('x', 'posição horizontal'),
  'y': ('y', 'posição vertical'),
  'vx': ('vx', 'velocidade horizontal'),
  'vy': ('vy', 'velocidade vertical'),
  'entrada_x': ('entrada_x', 'direção esquerda/direita, de -1 a 1'),
  'entrada_y': ('entrada_y', 'direção cima/baixo, de -1 a 1'),
  'acao': ('acao', 'botão de ação apertado'),
  'id': ('id', 'número do objeto'),
  'nome': ('nome', 'nome do objeto'),
  'tempo': ('tempo', 'segundos de vida do objeto'),
  'ler': ('ler("variável")', 'lê uma variável do jogo'),
  'definir': ('definir("variável", valor)', 'muda uma variável do jogo'),
  'somar': ('somar("variável", n)', 'soma na variável'),
  'emitir': ('emitir("som")', 'toca um som ou avisa um evento'),
  'tingir': ('tingir(r, g, b, segundos)', 'muda a cor por um tempo'),
  'piscar': ('piscar(segundos)', 'o objeto pisca'),
  'destruir': ('destruir()', 'remove o objeto'),
  'clonar': ('clonar("modelo", x, y)', 'cria uma cópia do objeto "modelo"'),
  'parar': ('parar()', 'fim de partida'),
  'salvar': ('salvar("chave", valor)', 'guarda um valor no objeto'),
  'obter': ('obter("chave")', 'lê o que o objeto guardou'),
  'velocidade': ('velocidade(vezes, segundos)', 'câmera lenta'),
  'hit_stop': ('hit_stop(segundos)', 'congela o jogo um instante'),
  'interpolar': ('interpolar("propriedade", destino, segundos)', 'muda aos poucos'),
  'trocar_sprite': ('trocar_sprite("arquivo.png")', 'troca o desenho do objeto'),
  'colorir': ('colorir({r, g, b}, segundos)', 'muda a cor do objeto'),
  'cobrir': ('cobrir({r, g, b}, segundos)', 'cobre o desenho inteiro com a cor'),
  'arco_iris': ('arco_iris(segundos)', 'passa por todas as cores; 0 desliga'),
  'ligar': ('ligar("aparencia")', 'liga de novo, como estava; com um 2º texto, num elemento da interface'),
  'desligar': ('desligar("aparencia")', 'desliga sem perder os valores; na interface: desligar("sombra", "botao")'),
  'mudar_luz': ('mudar_luz{raio = 200, ligada = true}', 'acende ou muda a luz do objeto'),
  'mudar_brilho': ('mudar_brilho{cor = {80, 210, 255}, tamanho = 14}', 'põe ou muda o neon do objeto'),
  'escurecer': ('escurecer(0.85, 1)', 'escurece a cena: 0 = dia, 1 = só se vê o iluminado'),
  'mudar_ui': ('mudar_ui("elemento", "campo", valor, segundos)', 'muda um elemento da interface'),
  'pai': ('pai()', 'o objeto pai'),
  'filhos': ('filhos()', 'lista de filhos'),
  'filho': ('filho("nome")', 'um filho pelo nome ou número'),
  'atributo': ('atributo("Componente", "campo")', 'lê um campo deste objeto'),
  'atributo_de': ('atributo_de("objeto", "Componente", "campo")', 'lê um campo de outro objeto'),
  'chamar': ('chamar("alvo", "comando")', 'manda um comando a um componente'),
  'sortear': ('sortear(a, b)', 'número aleatório'),
  'dados_empurrar': ('dados_empurrar("lista", valor)', 'põe no fim da lista'),
  'dados_remover': ('dados_remover("lista", posição)', 'tira da lista'),
  'dados_limpar': ('dados_limpar("lista")', 'esvazia a lista'),
  'dados_definir': ('dados_definir("tabela", chave, valor)', 'muda um item'),
  'dados_apagar': ('dados_apagar("tabela", "chave")', 'apaga um item'),
  'dados_somar': ('dados_somar("tabela", "chave", n)', 'soma num item'),
  'random': ('random(a, b)', 'número aleatório'),
  'randomSeed': ('randomSeed(n)', 'fixa a sequência aleatória'),
  'noise': ('noise(x, y)', 'ruído suave de 0 a 1'),
  'noiseSeed': ('noiseSeed(n)', 'muda o ruído'),
  'clamp': ('clamp(v, mínimo, máximo)', 'limita o valor'),
  'lerp': ('lerp(a, b, t)', 'ponto entre a e b'),
  'dist': ('dist(x1, y1, x2, y2)', 'distância entre dois pontos'),
  'floor': ('floor(n)', 'arredonda para baixo'),
  'ceil': ('ceil(n)', 'arredonda para cima'),
  'round': ('round(n)', 'arredonda'),
  'abs': ('abs(n)', 'tira o sinal'),
  'sqrt': ('sqrt(n)', 'raiz quadrada'),
  'min': ('min(a, b)', 'o menor'),
  'max': ('max(a, b)', 'o maior'),
  'sin': ('sin(ângulo)', 'seno, em radianos'),
  'cos': ('cos(ângulo)', 'cosseno, em radianos'),
  'atan2': ('atan2(y, x)', 'ângulo até o ponto'),
  'pi': ('pi', '3,14159…'),
  'a_cada_passo': ('a_cada_passo(e, dt)', 'roda o tempo todo'),
  'ao_iniciar': ('ao_iniciar(e)', 'roda uma vez, no começo'),
  'ao_colidir': ('ao_colidir(e, outro)', 'roda ao encostar em algo'),
};

/// Autocompletar: onde começa a palavra que está sendo escrita no cursor e o que pode completá-la.
/// `pedido` (Ctrl+Espaço): sugere mesmo sem nada escrito.
(int, List<String>) sugestoes(String texto, int cursor, bool lua,
    {bool pedido = false, List<String> variaveis = const [], List<String> objetos = const [], List<String> botoes = const []}) {
  if (cursor < 0 || cursor > texto.length) return (0, const []);
  final antes = texto.substring(0, cursor);
  final linha = antes.substring(antes.lastIndexOf('\n') + 1);
  // Dentro de comentário não sugere.
  if (linha.contains(lua ? '--' : '//')) return (cursor, const []);
  // Entre aspas: nomes de variáveis ou de objetos, conforme a função.
  if ('"'.allMatches(linha).length.isOdd) {
    final parte = linha.substring(linha.lastIndexOf('"') + 1);
    final antesDasAspas = linha.substring(0, linha.lastIndexOf('"'));
    const deVariavel = r'\be[.:](?:ler|definir|somar)\(\s*';
    final List<String> nomes;
    if (RegExp('$deVariavel\$').hasMatch(antesDasAspas)) {
      nomes = {
        ...variaveis,
        ...RegExp('$deVariavel"([^"\\n]+)"').allMatches(texto).map((m) => m.group(1)!),
      }.toList();
    } else if (lua && RegExp(r'\bquando\(\s*$').hasMatch(antesDasAspas)) {
      nomes = _eventos;
    } else if (lua && RegExp(r'\bquando\(\s*"botao"\s*,\s*$').hasMatch(antesDasAspas)) {
      nomes = botoes;
    } else if (lua && RegExp(r'\bquando\(\s*"botao"\s*,\s*"[^"]*"\s*,\s*$').hasMatch(antesDasAspas)) {
      nomes = _tiposDeBotao;
    } else if (lua && RegExp(r'\bquando\(\s*"tocar"\s*,\s*$').hasMatch(antesDasAspas)) {
      nomes = objetos.toSet().toList();
    } else if (lua && RegExp(r'\b(?:avisar\(|quando\(\s*"aviso"\s*,)\s*$').hasMatch(antesDasAspas)) {
      nomes = RegExp(r'\b(?:avisar\(|quando\(\s*"aviso"\s*,)\s*"([^"\n]+)"').allMatches(texto).map((m) => m.group(1)!).toSet().toList();
    } else if (RegExp(r'\b(?:clonar|atributo_de|chamar|pintar|pintar_celula|tamanho_do_mapa|tile_em)\(\s*$').hasMatch(antesDasAspas)) {
      nomes = objetos.toSet().toList();
    } else {
      nomes = const [];
    }
    return (cursor - parte.length, [for (final n in nomes) if (n.startsWith(parte) && n != parte) n].take(8).toList());
  }
  final palavra = RegExp(r'[A-Za-z_]\w*$').firstMatch(antes)?.group(0) ?? '';
  final inicio = cursor - palavra.length;
  final dono = RegExp(lua ? r'(?<![\w.])(e|math|jogo|e\.vars)([.:])$' : r'(?<![\w.])(e|math)([.:])$').firstMatch(antes.substring(0, inicio));
  List<String> todas;
  if (dono != null) {
    if (dono.group(1) == 'math') {
      todas = dono.group(2) == '.' ? _math : const [];
    } else if (dono.group(1) == 'jogo') {
      todas = dono.group(2) == '.' ? variaveis : const [];
    } else if (dono.group(1) == 'e.vars') {
      todas = RegExp(r'\be\.vars\.(\w+)').allMatches(texto.replaceRange(inicio, cursor, ' ')).map((m) => m.group(1)!).toSet().toList();
    } else if (lua) {
      todas = dono.group(2) == ':' ? _metodosLua : _camposLua;
    } else {
      todas = dono.group(2) == '.' ? [..._campos, ..._metodos] : const [];
    }
  } else {
    final depoisDePonto = inicio > 0 && (antes[inicio - 1] == '.' || antes[inicio - 1] == ':');
    if ((palavra.length < 2 && !pedido) || depoisDePonto) return (inicio, const []);
    final daLinguagem = lua ? _palavrasLua : _palavrasRhai;
    // palavra completa (ex.: "else"): Enter não pode trocá-la por outra
    if (daLinguagem.contains(palavra)) return (inicio, const []);
    // nomes que o próprio script já usa (fora de comentários e de textos)
    final codigo = texto
        .replaceRange(inicio, cursor, ' ')
        .replaceAll(RegExp(lua ? r'--[^\n]*' : r'//[^\n]*'), ' ')
        .replaceAll(RegExp(r'"[^"\n]*"'), ' ');
    final doScript = RegExp(r'\b[A-Za-z_]\w+\b')
        .allMatches(codigo)
        .map((m) => m.group(0)!)
        .where((n) => !_metodos.contains(n) && !_campos.contains(n) && !_math.contains(n));
    todas = {...daLinguagem, ...doScript}.toList();
  }
  return (inicio, [for (final s in todas) if (s.startsWith(palavra) && s != palavra) s].take(8).toList());
}

/// Comenta ou descomenta a linha do cursor.
(String, int) alternarComentario(String texto, int cursor, bool lua) {
  cursor = cursor.clamp(0, texto.length);
  final inicio = cursor == 0 ? 0 : texto.lastIndexOf('\n', cursor - 1) + 1;
  var fim = texto.indexOf('\n', cursor);
  if (fim < 0) fim = texto.length;
  final linha = texto.substring(inicio, fim);
  final recuo = linha.length - linha.trimLeft().length;
  final marca = lua ? '--' : '//';
  final resto = linha.substring(recuo);
  final novo = resto.startsWith(marca)
      ? linha.substring(0, recuo) + resto.substring(resto.startsWith('$marca ') ? 3 : 2)
      : '${linha.substring(0, recuo)}$marca $resto';
  final pos = (cursor + novo.length - linha.length).clamp(inicio, inicio + novo.length);
  return (texto.replaceRange(inicio, fim, novo), pos);
}

/// Ao digitar `(`, `[` ou aspas, fecha sozinho; digitar o fechamento em cima dele só anda.
class _Pares extends TextInputFormatter {
  static const _abre = {'(': ')', '[': ']', '"': '"'};
  @override
  TextEditingValue formatEditUpdate(TextEditingValue antes, TextEditingValue depois) {
    final i = depois.selection.baseOffset;
    if (!antes.selection.isCollapsed || !depois.selection.isCollapsed) return depois;
    if (i <= 0 || depois.text.length != antes.text.length + 1) return depois;
    final c = depois.text[i - 1];
    final proximo = i < depois.text.length ? depois.text[i] : '';
    if (proximo == c && (c == ')' || c == ']' || c == '"')) {
      return TextEditingValue(text: antes.text, selection: TextSelection.collapsed(offset: i));
    }
    final fecha = _abre[c];
    if (fecha == null || !(proximo.isEmpty || ' \n)],'.contains(proximo))) return depois;
    // aspas depois de letra é o fim de um texto
    if (c == '"' && i >= 2 && RegExp(r'[\w"]').hasMatch(depois.text[i - 2])) return depois;
    return TextEditingValue(text: depois.text.replaceRange(i, i, fecha), selection: depois.selection);
  }
}

/// Um script aberto numa aba: o texto em edição e o que está gravado no disco.
class ScriptAberto {
  ScriptAberto(this.nome, String texto)
      : controle = ControleCodigo(text: texto, lua: ehLua(nome)),
        gravado = texto,
        blocos = ehLua(nome) ? lerBlocos(texto) : null;
  final String nome;
  final ControleCodigo controle;
  String gravado;
  bool get alterado => controle.text != gravado;

  /// Script de blocos: a árvore em edição (o texto do controle é o Lua gerado dela). `null` = código escrito à mão.
  List<Bloco>? blocos;
  final List<String> desfazer = [], refazer = [];

  /// Bloco que o editor escolhe e mostra ao abrir.
  Bloco? selecionar;
}

/// Ao apertar Enter, mantém o recuo da linha de cima (e recua mais quando a linha abre um bloco).
class _RecuoAutomatico extends TextInputFormatter {
  _RecuoAutomatico(this.lua);
  final bool lua;
  static final _abreLua = RegExp(r'(\b(then|do|else|repeat)|\bfunction\b[^)]*\)|\{)$');
  @override
  TextEditingValue formatEditUpdate(TextEditingValue antes, TextEditingValue depois) {
    final i = depois.selection.baseOffset;
    if (!depois.selection.isCollapsed || i <= 0 || depois.text.length != antes.text.length + 1) return depois;
    if (depois.text[i - 1] != '\n') return depois;
    final inicio = i < 2 ? 0 : depois.text.lastIndexOf('\n', i - 2) + 1;
    final linha = depois.text.substring(inicio, i - 1);
    var recuo = linha.substring(0, linha.length - linha.trimLeft().length);
    final fimLinha = linha.trimRight();
    if (lua ? _abreLua.hasMatch(fimLinha) : fimLinha.endsWith('{')) recuo += '  ';
    return TextEditingValue(
      text: depois.text.replaceRange(i, i, recuo),
      selection: TextSelection.collapsed(offset: i + recuo.length),
    );
  }
}

/// Trechos prontos da ajuda: título, explicação e o código que entra no cursor.
const trechos = <(String, String, String)>[
  ('Ao começar', 'roda uma vez', 'fn ao_iniciar(e) {\n}\n'),
  ('Todo passo', 'roda o tempo todo; dt em segundos', 'fn a_cada_passo(e, dt) {\n}\n'),
  ('Ao bater', 'ao encostar; o objeto precisa de Física', 'fn ao_colidir(e, outro) {\n}\n'),
  ('Andar', 'segue as setas ou o joystick', 'e.vx = e.entrada_x * 150.0;\ne.vy = e.entrada_y * 150.0;\n'),
  ('Botão de ação', 'só quando o botão está apertado', 'if e.acao {\n}\n'),
  ('Somar numa variável', 'pontos, moedas, madeira', 'e.somar("pontos", 1);\n'),
  ('Ler uma variável', 'para usar numa condição', 'if e.ler("pontos") >= 10 {\n}\n'),
  ('Tocar som', 'nome cadastrado nos sons do jogo', 'e.emitir("moeda");\n'),
  ('Piscar', 'por meio segundo', 'e.piscar(0.5);\n'),
  ('Sumir', 'remove o objeto', 'e.destruir();\n'),
  ('Criar cópia', 'copia o objeto chamado "modelo"', 'if e.acao {\n  // precisa de um objeto chamado "modelo"\n  e.clonar("modelo", e.x, e.y);\n}\n'),
  ('Número sorteado', 'entre 1 e 10', 'let n = math.random(1, 10);\n'),
];

/// Os mesmos trechos em Luau.
const trechosLua = <(String, String, String)>[
  ('Quando começar', 'roda uma vez', 'quando("comecar", function(e)\nend)\n'),
  ('Quando tocar um botão', 'troque pelo id do botão da interface', 'quando("botao", "botao", function(e)\nend)\n'),
  ('Quando clicar no objeto', 'clique ou toque', 'quando("clicado", function(e)\nend)\n'),
  ('Quando encostar', 'em outro objeto; precisa de Física', 'quando("tocar", function(e, outro)\nend)\n'),
  ('A cada segundo', 'troque o 1 pelo tempo', 'a_cada(1, function(e)\nend)\n'),
  ('Todo passo', 'roda o tempo todo; dt em segundos', 'function a_cada_passo(e, dt)\nend\n'),
  ('Andar', 'segue as setas ou o joystick', 'e.vx = e.entrada_x * 150\ne.vy = e.entrada_y * 150\n'),
  ('Botão de ação', 'só quando o botão está apertado', 'if e.acao then\nend\n'),
  ('Esperar', 'meio segundo; não serve em "Todo passo"', 'esperar(0.5)\n'),
  ('Somar numa variável', 'pontos, moedas, madeira', 'e:somar("pontos", 1)\n'),
  ('Ler uma variável', 'para usar numa condição', 'if (e:ler("pontos") or 0) >= 10 then\nend\n'),
  ('Avisar outros scripts', 'eles usam quando("aviso", ...)', 'e:avisar("abriu")\n'),
  ('Tocar som', 'nome cadastrado nos sons do jogo', 'e:emitir("moeda")\n'),
  ('Piscar', 'por meio segundo', 'e:piscar(0.5)\n'),
  ('Sumir', 'remove o objeto', 'e:destruir()\n'),
  ('Criar cópia', 'copia o objeto chamado "modelo"', 'if e.acao then\n  -- precisa de um objeto chamado "modelo"\n  e:clonar("modelo", e.x, e.y)\nend\n'),
  ('Número sorteado', 'entre 1 e 10', 'local n = math.random(1, 10)\n'),
];

class EditorScript extends StatefulWidget {
  const EditorScript(
      {super.key,
      required this.script,
      required this.aoSalvar,
      required this.aoMudar,
      this.aoUsarVariavel,
      this.variaveis,
      this.objetos,
      this.botoes});
  final List<String> Function()? variaveis;
  final List<String> Function()? objetos;

  /// Ids da interface, para `quando("botao", ...)`.
  final List<String> Function()? botoes;
  final ScriptAberto script;
  final VoidCallback aoSalvar;
  final VoidCallback aoMudar;
  final void Function(String nome)? aoUsarVariavel;
  @override
  State<EditorScript> createState() => _EditorScriptState();
}

class _EditorScriptState extends State<EditorScript> {
  final ScrollController _rolagem = ScrollController();
  final ScrollController _lateral = ScrollController();
  final ScrollController _numeros = ScrollController();
  final FocusNode _foco = FocusNode();
  final GlobalKey _area = GlobalKey();
  bool _ajuda = false;

  List<String> _lista = const [];
  int _escolha = 0;
  Offset? _cursor; // canto de cima do cursor, dentro da área do código
  String _texto = '';
  TextSelection? _sel;
  bool _programa = false; // mudança feita pelo editor: não abre a lista

  ControleCodigo get _c => widget.script.controle;

  @override
  void initState() {
    super.initState();
    _texto = _c.text;
    _c.addListener(_aoEditar);
    _rolagem.addListener(() {
      if (_numeros.hasClients) _numeros.jumpTo(_rolagem.offset);
      _medirDepois();
    });
    _lateral.addListener(_medirDepois);
    _medirDepois();
  }

  @override
  void dispose() {
    _c.removeListener(_aoEditar);
    _rolagem.dispose();
    _lateral.dispose();
    _numeros.dispose();
    _foco.dispose();
    super.dispose();
  }

  List<String> _sugerirEm(int cursor, {bool pedido = false}) => sugestoes(_c.text, cursor, _c.lua,
          pedido: pedido, variaveis: widget.variaveis?.call() ?? const [], objetos: widget.objetos?.call() ?? const [], botoes: widget.botoes?.call() ?? const [])
      .$2;

  /// O cursor está entre aspas: as sugestões são nomes, não funções.
  bool get _emAspas {
    final antes = _c.selection.isValid ? _c.text.substring(0, _c.selection.extentOffset.clamp(0, _c.text.length)) : '';
    return '"'.allMatches(antes.substring(antes.lastIndexOf('\n') + 1)).length.isOdd;
  }

  void _aoEditar() {
    final mudou = _c.text != _texto;
    _texto = _c.text;
    final sel = _c.selection;
    if (!mudou && sel == _sel) return; // só a composição mudou: não fecha a lista
    _sel = sel;
    setState(() {
      _lista = mudou && !_programa && sel.isValid && sel.isCollapsed ? _sugerirEm(sel.end) : const [];
      _escolha = 0;
    });
    _medirDepois();
  }

  void _medirDepois() => WidgetsBinding.instance.addPostFrameCallback((_) => _medir());

  void _medir() {
    if (!mounted) return;
    final campo = _foco.context?.findAncestorStateOfType<EditableTextState>();
    final area = _area.currentContext?.findRenderObject() as RenderBox?;
    final sel = _c.selection;
    Offset? novo;
    if (campo != null && area != null && sel.isValid) {
      final r = campo.renderEditable.getLocalRectForCaret(TextPosition(offset: sel.extentOffset.clamp(0, _c.text.length)));
      novo = area.globalToLocal(campo.renderEditable.localToGlobal(r.topLeft));
    }
    if (novo != _cursor) setState(() => _cursor = novo);
  }

  void _trocar(String texto, int cursor) {
    _programa = true;
    _c.value = TextEditingValue(text: texto, selection: TextSelection.collapsed(offset: cursor));
    _programa = false;
    _foco.requestFocus();
    widget.aoMudar();
  }

  /// Tab: dois espaços no cursor.
  void _inserir(String t) {
    final s = _c.selection;
    final ini = s.isValid ? s.start : _c.text.length;
    final fim = s.isValid ? s.end : _c.text.length;
    _trocar(_c.text.replaceRange(ini, fim, t), ini + t.length);
  }

  /// Troca a palavra começada pela sugestão. Devolve `false` se não há o que completar.
  bool _completar(String s) {
    if (!_c.selection.isCollapsed) return false;
    final pos = _c.selection.end;
    final (inicio, _) = sugestoes(_c.text, pos, _c.lua, pedido: true);
    final abre = !_emAspas && _metodos.contains(s) ? '(' : '';
    _trocar(_c.text.replaceRange(inicio, pos, '$s$abre'), inicio + s.length + abre.length);
    return true;
  }

  void _mover(int passo) => setState(() => _escolha = (_escolha + passo) % _lista.length);

  void _sugerir() {
    setState(() {
      _lista = _sugerirEm(_c.selection.end, pedido: true);
      _escolha = 0;
    });
  }

  /// Menu do botão direito: o de sempre (copiar, colar…) mais os comandos do script.
  Widget _menuTexto(BuildContext context, EditableTextState campo) {
    ContextMenuButtonItem item(String rotulo, VoidCallback f) => ContextMenuButtonItem(
        label: rotulo,
        onPressed: () {
          ContextMenuController.removeAny();
          f();
        });
    return AdaptiveTextSelectionToolbar.buttonItems(
      anchors: campo.contextMenuAnchors,
      buttonItems: [
        ...campo.contextMenuButtonItems,
        item('Sugerir  (Ctrl+Espaço)', _sugerir),
        item('Comentar linha  (Ctrl+Shift+7)', _comentar),
        item('Trechos prontos', () => setState(() => _ajuda = !_ajuda)),
        item('Salvar  (Ctrl+S)', widget.aoSalvar),
      ],
    );
  }

  void _comentar() {
    final (texto, cursor) = alternarComentario(_c.text, _c.selection.end, _c.lua);
    _trocar(texto, cursor);
  }

  Widget _popup(BoxConstraints area) {
    const largura = 380.0, altura = 26.0;
    final tamanho = _lista.length * altura + 8;
    final x = math.max(0.0, math.min(_cursor!.dx - 30, area.maxWidth - largura - 8));
    var y = _cursor!.dy + _alturaLinha + 2;
    if (y + tamanho > area.maxHeight) y = math.max(0.0, _cursor!.dy - tamanho - 2);
    return Positioned(
      left: x,
      top: y,
      width: largura,
      child: TextFieldTapRegion(
        child: Container(
          key: const ValueKey('lista-sugestoes'),
          padding: const EdgeInsets.symmetric(vertical: 3),
          decoration: BoxDecoration(
            color: Cores.painel,
            border: Border.all(color: Cores.linha),
            borderRadius: BorderRadius.circular(6),
            boxShadow: const [BoxShadow(color: Color(0x55000000), blurRadius: 10, offset: Offset(0, 4))],
          ),
          child: Column(mainAxisSize: MainAxisSize.min, children: [
            for (final (i, s) in _lista.indexed)
              InkWell(
                key: ValueKey('sugestao-$s'),
                canRequestFocus: false,
                onTap: () => _completar(s),
                child: Container(
                  height: altura,
                  color: i == _escolha ? Cores.selecao : null,
                  padding: const EdgeInsets.symmetric(horizontal: 8),
                  child: Row(children: [
                    Icon(
                        _emAspas
                            ? Icons.data_object
                            : _metodos.contains(s) || _math.contains(s)
                            ? Icons.functions
                            : _campos.contains(s)
                                ? Icons.tune
                                : Icons.abc,
                        size: 14,
                        color: Cores.acento),
                    const SizedBox(width: 8),
                    Text(s, style: mono(12.5, Cores.texto)),
                    const SizedBox(width: 12),
                    Expanded(
                      child: Text(_emAspas ? 'nome' : ajudas[s]?.$2 ?? '',
                          textAlign: TextAlign.right,
                          overflow: TextOverflow.ellipsis,
                          style: TextStyle(fontSize: 11, color: Cores.fraco)),
                    ),
                  ]),
                ),
              ),
          ]),
        ),
      ),
    );
  }

  /// Rodapé: como se usa a função em foco e onde está o cursor.
  Widget _rodape() {
    final sel = _c.selection;
    final antes = sel.isValid ? _c.text.substring(0, sel.extentOffset.clamp(0, _c.text.length)) : '';
    final linha = antes.substring(antes.lastIndexOf('\n') + 1);
    final nome = _lista.isNotEmpty
        ? _lista[_escolha]
        : RegExp(r'(?:\be[.:]|\bmath\.)(\w+)\([^()]*\)?$').firstMatch(linha)?.group(1);
    final ajuda = _lista.isNotEmpty && _emAspas ? null : ajudas[nome];
    return Container(
      height: 28,
      padding: const EdgeInsets.symmetric(horizontal: 10),
      decoration: BoxDecoration(color: Cores.painel, border: Border(top: BorderSide(color: Cores.linha))),
      child: Row(children: [
        Expanded(
          child: Text(ajuda == null ? 'Ctrl+Espaço sugere  ·  Ctrl+Shift+7 comenta  ·  Ctrl+S salva' : '${ajuda.$1}  —  ${ajuda.$2}',
              overflow: TextOverflow.ellipsis, style: mono(11.5, ajuda == null ? Cores.fraco : Cores.texto)),
        ),
        Text('Linha ${'\n'.allMatches(antes).length + 1}, coluna ${linha.length + 1}', style: mono(11.5, Cores.fraco)),
      ]),
    );
  }

  /// Trecho da ajuda: nunca apaga a seleção.
  void _usarTrecho(String t) {
    final c = widget.script.controle;
    final pos = c.selection.isValid ? c.selection.end : c.text.length;
    final (texto, cursor) = inserirTrecho(c.text, pos, t, c.lua);
    _trocar(texto, cursor);
    if (t.contains('"pontos"')) widget.aoUsarVariavel?.call('pontos');
  }

  Widget _campo() => LayoutBuilder(builder: (context, c) {
        final maior = widget.script.controle.text.split('\n').fold<int>(0, (m, l) => math.max(m, l.length));
        final largura = math.max(c.maxWidth, maior * _fonte * 0.62 + 60);
        return SingleChildScrollView(
          scrollDirection: Axis.horizontal,
          controller: _lateral,
          child: SizedBox(
            width: largura,
            height: c.maxHeight,
            child: CallbackShortcuts(
              bindings: {
                const SingleActivator(LogicalKeyboardKey.keyS, control: true): widget.aoSalvar,
                // "/" muda de lugar conforme o teclado (no português é Shift+7)
                const SingleActivator(LogicalKeyboardKey.slash, control: true): _comentar,
                const SingleActivator(LogicalKeyboardKey.digit7, control: true, shift: true): _comentar,
                const SingleActivator(LogicalKeyboardKey.numpadDivide, control: true): _comentar,
                const SingleActivator(LogicalKeyboardKey.semicolon, control: true): _comentar,
                const SingleActivator(LogicalKeyboardKey.space, control: true): _sugerir,
                const SingleActivator(LogicalKeyboardKey.keyJ, control: true): _sugerir,
                const SingleActivator(LogicalKeyboardKey.tab): () {
                  if (_lista.isEmpty || !_completar(_lista[_escolha])) _inserir('  ');
                },
                // só com a lista aberta: fechada, as teclas continuam do campo de texto
                if (_lista.isNotEmpty) ...{
                  const SingleActivator(LogicalKeyboardKey.arrowDown): () => _mover(1),
                  const SingleActivator(LogicalKeyboardKey.arrowUp): () => _mover(-1),
                  const SingleActivator(LogicalKeyboardKey.enter): () => _completar(_lista[_escolha]),
                  const SingleActivator(LogicalKeyboardKey.escape): () => setState(() => _lista = const []),
                },
              },
              child: TextField(
                key: const ValueKey('texto-script'),
                contextMenuBuilder: _menuTexto,
                controller: widget.script.controle,
                focusNode: _foco,
                scrollController: _rolagem,
                autofocus: true,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: mono(_fonte, Cores.texto),
                strutStyle: const StrutStyle(fontSize: _fonte, height: _alturaLinha / _fonte, forceStrutHeight: true),
                inputFormatters: [_Pares(), _RecuoAutomatico(widget.script.controle.lua)],
                decoration: const InputDecoration(
                    isCollapsed: true, filled: false, border: InputBorder.none, contentPadding: EdgeInsets.all(12)),
                onChanged: (_) => widget.aoMudar(),
              ),
            ),
          ),
        );
      });

  @override
  Widget build(BuildContext context) {
    final linhas = '\n'.allMatches(widget.script.controle.text).length + 1;
    return Material(
      color: Cores.campo,
      child: Column(children: [
        Container(
          height: 40,
          padding: const EdgeInsets.symmetric(horizontal: 10),
          decoration: BoxDecoration(color: Cores.painel, border: Border(bottom: BorderSide(color: Cores.linha))),
          child: Row(children: [
            Expanded(
              child: Text('scripts / ${widget.script.nome}  ·  ${widget.script.controle.lua ? 'Luau' : 'Rhai'}',
                  overflow: TextOverflow.ellipsis, style: mono(12, Cores.fraco)),
            ),
            TextButton.icon(
                key: const ValueKey('ajuda-script'),
                icon: const Icon(Icons.auto_awesome_motion_outlined, size: 16),
                label: const Text('Trechos prontos'),
                onPressed: () => setState(() => _ajuda = !_ajuda)),
            const SizedBox(width: 4),
            BotaoIcone(Icons.save_outlined,
                key: const ValueKey('salvar-script'),
                dica: 'Salvar script (Ctrl+S)',
                nome: 'Salvar script',
                onPressed: widget.script.alterado ? widget.aoSalvar : null),
          ]),
        ),
        Expanded(
          child: Row(crossAxisAlignment: CrossAxisAlignment.stretch, children: [
            Container(
              width: 48,
              color: Cores.painel,
              padding: const EdgeInsets.only(top: 12),
              child: ScrollConfiguration(
                behavior: ScrollConfiguration.of(context).copyWith(scrollbars: false),
                child: ListView.builder(
                  controller: _numeros,
                  physics: const NeverScrollableScrollPhysics(),
                  padding: const EdgeInsets.only(bottom: 200),
                  itemExtent: _alturaLinha,
                  itemCount: linhas,
                  itemBuilder: (_, i) => Padding(
                    padding: const EdgeInsets.only(right: 8),
                    child: Text('${i + 1}', textAlign: TextAlign.right, style: mono(12, Cores.fraco)),
                  ),
                ),
              ),
            ),
            Expanded(
              child: LayoutBuilder(builder: (_, area) {
                final y = _cursor?.dy;
                return ClipRect(
                  child: Stack(key: _area, children: [
                    if (y != null)
                      Positioned(
                          left: 0,
                          right: 0,
                          top: y,
                          height: _alturaLinha,
                          child: ColoredBox(color: Cores.texto.withValues(alpha: 0.05))),
                    Positioned.fill(child: _campo()),
                    if (_lista.isNotEmpty && _cursor != null) _popup(area),
                  ]),
                );
              }),
            ),
            if (_ajuda)
              Container(
                width: 220,
                decoration: BoxDecoration(color: Cores.painel, border: Border(left: BorderSide(color: Cores.linha))),
                child: ListView(children: [
                  const TituloPainel('Clique para inserir'),
                  for (final t in widget.script.controle.lua ? trechosLua : trechos)
                    InkWell(
                      key: ValueKey('trecho-${t.$1}'),
                      hoverColor: Cores.sobre,
                      onTap: () => _usarTrecho(t.$3),
                      child: Padding(
                        padding: const EdgeInsets.symmetric(horizontal: 10, vertical: 6),
                        child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                          Text(t.$1, style: const TextStyle(fontSize: 12.5, fontWeight: FontWeight.w600)),
                          Text(t.$2, style: TextStyle(fontSize: 11, color: Cores.fraco)),
                        ]),
                      ),
                    ),
                ]),
              ),
          ]),
        ),
        _rodape(),
      ]),
    );
  }
}
