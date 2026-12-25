// Modo avançado do editor: componentes e estado em JSON, scripts e arquivos de jogo (sons, fontes).
// Só interface: quem guarda, valida o nome e confere o contrato é o Rust (ver `ef_avancado`).
import 'dart:convert';

import 'package:flutter/material.dart';

import 'tema.dart';

/// Modelo inicial de cada componente que o runtime reconhece e que o painel da entidade não edita campo a campo.
const modelosComponente = <(String, String, String)>[
  ('Body', 'corpo físico (colisão, gravidade)', '{"raio": 10, "massa": 1, "amortecimento": 0}'),
  ('Controller', 'andar com setas, WASD ou toque', '{"aceleracao": 1700, "velMax": 270}'),
  ('Etiquetas', 'nomes para regras e scripts', '["jogador"]'),
  (
    'Animacao',
    'animação da folha de sprites',
    '{"atual": "andar", "animacoes": {"andar": {"linha": 0, "quadros": 4, "fps": 8}}}'
  ),
  ('vida', 'pontos de vida, dano e cura', '{"atual": 100, "max": 100}'),
  ('Script', 'comportamento em Luau', '{"arquivo": "scripts/meu_script.luau"}'),
  ('IA', 'inimigo que persegue, foge ou patrulha', '{"modo": "perseguir", "alvo": "jogador", "velocidade": 60}'),
  ('Texto', 'escrito no mapa, em cima do objeto', '{"texto": "Olá!", "tamanho": 16, "dy": -30, "contorno": {"grossura": 2, "cor": [0, 0, 0]}}'),
  ('Armas', 'usa as armas do jogo (menu → Armas…)', '{"tem": []}'),
  ('Coletavel', 'some ao ser pego pelo jogador', '{"modo": ["tocar"]}'),
];

/// Modelo inicial de cada chave de `estado` da cena.
const modelosEstado = <(String, String, String)>[
  ('vars', 'variáveis do jogo (pontos, vidas...)', '{"pontos": 0, "vidas": 3}'),
  (
    'regras',
    'quando algo acontece, faz algo',
    '[{"quando": {"evento": "gatilho", "a": {"etiqueta": "jogador"}, "b": {"etiqueta": "moeda"}}, "fazer": [{"somar": {"variavel": "pontos", "valor": 1}}, {"destruir": {"alvo": "b"}}]}]'
  ),
  (
    'hud',
    'textos na tela',
    '[{"id": "placar", "tipo": "texto", "texto": "Pontos: {pontos}", "x": 16, "y": 8, "cor": [255, 255, 255], "tamanho": 26}]'
  ),
  ('sons', 'nome do som e arquivo .wav ou .ogg', '{}'),
  ('musica', 'som que toca em loop', '"musica"'),
  ('botao_acao', 'botão de ação no toque', 'true'),
  ('tela', 'horizontal ou vertical, modo de tela, resoluções e tela cheia', '{"modo": "caber", "orientacao": "horizontal", "resolucoes": [[800, 450], [1280, 720]]}'),
  (
    'controles',
    'controles de toque simples (o modo UI faz melhor)',
    '[{"tipo": "direcional", "x": 0.14, "y": 0.74, "raio": 0.13}, {"tipo": "botao", "nome": "acao", "x": 0.88, "y": 0.76, "raio": 0.11}]'
  ),
  (
    'menus',
    'início, pausa e configurações (botões)',
    '{"inicio": "principal", "pausa": "pausa", "telas": {"principal": {"titulo": "Meu jogo", "botoes": [{"texto": "Jogar", "acao": "jogar"}, {"texto": "Sair", "acao": "sair"}]}, "pausa": {"titulo": "Pausado", "botoes": [{"texto": "Continuar", "acao": "continuar"}, {"texto": "Reiniciar", "acao": "reiniciar"}]}}}'
  ),
  ('gravidade', 'gravidade da física', '{"x": 0, "y": 0}'),
];

/// Modelo de um script novo.
const modeloScript = '''-- Eventos (fora das funções; podem usar esperar):
--   quando("comecar", function(e) end)            uma vez
--   quando("botao", "id", function(e) end)        botão da interface
--   quando("tocar", function(e, outro) end)       ao encostar
--   a_cada(1, function(e) end)                    a cada segundo
-- O tempo todo (sem esperar):

function a_cada_passo(e, dt)
end
''';

const modeloScriptRhai = '''// Funções (todas opcionais):
//   ao_iniciar(e)            uma vez, quando o jogo começa
//   a_cada_passo(e, dt)      a cada passo da simulação
//   ao_colidir(e, outro)     quando bate em outra entidade

fn a_cada_passo(e, dt) {
}
''';

String? erroDeJson(String texto) {
  if (texto.trim().isEmpty) return 'escreva um JSON';
  try {
    jsonDecode(texto);
    return null;
  } on FormatException catch (e) {
    return 'JSON inválido: ${e.message}';
  }
}

/// Editor de texto grande (JSON ou script). Devolve o texto novo ou `null` se cancelou.
/// [validar] devolve a mensagem de erro, ou `null` se o texto está bom.
class DialogoCodigo extends StatefulWidget {
  const DialogoCodigo({
    super.key,
    required this.titulo,
    required this.inicial,
    this.dica,
    this.validar,
    this.rotuloOk = 'Aplicar',
  });
  final String titulo;
  final String inicial;
  final String? dica;
  final String? Function(String)? validar;
  final String rotuloOk;
  @override
  State<DialogoCodigo> createState() => _DialogoCodigoState();
}

class _DialogoCodigoState extends State<DialogoCodigo> {
  late final TextEditingController _c = TextEditingController(text: widget.inicial);
  String? _erro;

  @override
  void initState() {
    super.initState();
    _erro = widget.validar?.call(widget.inicial);
  }

  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 560,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.titulo.toUpperCase(), style: rotulo(Cores.acento)),
            if (widget.dica != null) ...[
              const SizedBox(height: 6),
              Text(widget.dica!, style: mono(10, Cores.fraco)),
            ],
            const SizedBox(height: 10),
            SizedBox(
              height: 320,
              child: TextField(
                key: const ValueKey('codigo'),
                controller: _c,
                autofocus: true,
                maxLines: null,
                expands: true,
                textAlignVertical: TextAlignVertical.top,
                style: mono(12, Cores.texto),
                decoration: decoracaoCampo(),
                onChanged: (t) => setState(() => _erro = widget.validar?.call(t)),
              ),
            ),
            const SizedBox(height: 8),
            SizedBox(
              height: 16,
              child: Text(_erro ?? '', style: mono(10.5, Cores.erro), overflow: TextOverflow.ellipsis),
            ),
            const SizedBox(height: 8),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 6),
              Botao(widget.rotuloOk,
                  destaque: true, onPressed: _erro == null ? () => Navigator.of(context).pop(_c.text) : null),
            ]),
          ]),
        ),
      );
}

/// Pede um nome curto (novo script).
class DialogoNomeArquivo extends StatefulWidget {
  const DialogoNomeArquivo({super.key, required this.titulo, required this.dica, this.sufixo = '', this.aceitos = const []});
  final String titulo, dica, sufixo;

  /// Outras terminações que o nome já pode ter (não ganha o sufixo).
  final List<String> aceitos;
  @override
  State<DialogoNomeArquivo> createState() => _DialogoNomeArquivoState();
}

class _DialogoNomeArquivoState extends State<DialogoNomeArquivo> {
  final TextEditingController _c = TextEditingController();
  @override
  void dispose() {
    _c.dispose();
    super.dispose();
  }

  void _ok() {
    var t = _c.text.trim();
    if (t.isEmpty) return;
    final tem = [widget.sufixo, ...widget.aceitos].any((x) => t.toLowerCase().endsWith(x));
    if (widget.sufixo.isNotEmpty && !tem) t += widget.sufixo;
    Navigator.of(context).pop(t);
  }

  @override
  Widget build(BuildContext context) => Dialog(
        backgroundColor: Cores.painel,
        shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
        child: Container(
          width: 380,
          padding: const EdgeInsets.all(16),
          child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
            Text(widget.titulo.toUpperCase(), style: rotulo(Cores.acento)),
            const SizedBox(height: 10),
            TextField(
              controller: _c,
              autofocus: true,
              style: mono(12, Cores.texto),
              decoration: decoracaoCampo().copyWith(hintText: widget.dica),
              onSubmitted: (_) => _ok(),
            ),
            const SizedBox(height: 14),
            Row(mainAxisAlignment: MainAxisAlignment.end, children: [
              Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
              const SizedBox(width: 6),
              Botao('OK', destaque: true, onPressed: _ok),
            ]),
          ]),
        ),
      );
}

/// Escolha de um modelo para criar (componente ou chave de estado). Devolve o nome escolhido.
class DialogoModelos extends StatelessWidget {
  const DialogoModelos({super.key, required this.titulo, required this.modelos, required this.ocultos});
  final String titulo;
  final List<(String, String, String)> modelos;
  final Set<String> ocultos;
  @override
  Widget build(BuildContext context) {
    final lista = modelos.where((m) => !ocultos.contains(m.$1)).toList();
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
      child: Container(
        width: 380,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(titulo.toUpperCase(), style: rotulo(Cores.acento)),
          const SizedBox(height: 10),
          if (lista.isEmpty) Text('Já está tudo adicionado.', style: mono(11, Cores.fraco)),
          for (final m in lista)
            InkWell(
              onTap: () => Navigator.of(context).pop(m.$1),
              child: Container(
                padding: const EdgeInsets.symmetric(vertical: 8, horizontal: 6),
                decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
                child: Row(children: [
                  SizedBox(width: 110, child: Text(m.$1, style: mono(12, Cores.texto, FontWeight.w600))),
                  Expanded(child: Text(m.$2, style: mono(10.5, Cores.fraco))),
                ]),
              ),
            ),
          const SizedBox(height: 12),
          Align(
            alignment: Alignment.centerRight,
            child: Botao('Cancelar', onPressed: () => Navigator.of(context).pop()),
          ),
        ]),
      ),
    );
  }
}

/// Lista de itens com ações (estado da cena, scripts). A tela que chama cuida de ler e gravar; este diálogo só mostra.
class DialogoGerenciar extends StatefulWidget {
  const DialogoGerenciar({
    super.key,
    required this.titulo,
    required this.carregar,
    required this.aoEditar,
    required this.aoNovo,
    this.aoRemover,
    this.extras = const [],
    this.rotuloNovo = '+ Novo',
    this.vazio = 'Nada ainda.',
  });
  final String titulo;
  final List<(String, String)> Function() carregar;
  final Future<void> Function(String) aoEditar;
  final Future<void> Function() aoNovo;
  final Future<void> Function(String)? aoRemover;
  final List<(String, Future<void> Function())> extras;
  final String rotuloNovo;
  final String vazio;
  @override
  State<DialogoGerenciar> createState() => _DialogoGerenciarState();
}

class _DialogoGerenciarState extends State<DialogoGerenciar> {
  Future<void> _e(Future<void> Function() f) async {
    await f();
    if (mounted) setState(() {});
  }

  @override
  Widget build(BuildContext context) {
    final itens = widget.carregar();
    return Dialog(
      backgroundColor: Cores.painel,
      shape: RoundedRectangleBorder(side: BorderSide(color: Cores.linha)),
      child: Container(
        width: 520,
        padding: const EdgeInsets.all(16),
        child: Column(mainAxisSize: MainAxisSize.min, crossAxisAlignment: CrossAxisAlignment.start, children: [
          Text(widget.titulo.toUpperCase(), style: rotulo(Cores.acento)),
          const SizedBox(height: 10),
          ConstrainedBox(
            constraints: const BoxConstraints(maxHeight: 320),
            child: itens.isEmpty
                ? Padding(padding: const EdgeInsets.symmetric(vertical: 12), child: Text(widget.vazio, style: mono(11, Cores.fraco)))
                : ListView(shrinkWrap: true, children: [
                    for (final i in itens)
                      Container(
                        padding: const EdgeInsets.symmetric(vertical: 6, horizontal: 6),
                        decoration: BoxDecoration(border: Border(bottom: BorderSide(color: Cores.linha))),
                        child: Row(children: [
                          Expanded(
                            child: Column(crossAxisAlignment: CrossAxisAlignment.start, children: [
                              Text(i.$1, style: mono(12, Cores.texto, FontWeight.w600)),
                              if (i.$2.isNotEmpty)
                                Text(i.$2, maxLines: 1, overflow: TextOverflow.ellipsis, style: mono(10, Cores.fraco)),
                            ]),
                          ),
                          Botao('Editar', onPressed: () => _e(() => widget.aoEditar(i.$1))),
                          if (widget.aoRemover != null) ...[
                            const SizedBox(width: 4),
                            Botao('Remover', onPressed: () => _e(() => widget.aoRemover!(i.$1))),
                          ],
                        ]),
                      ),
                  ]),
          ),
          const SizedBox(height: 12),
          Wrap(spacing: 6, runSpacing: 6, children: [
            Botao(widget.rotuloNovo, destaque: true, onPressed: () => _e(widget.aoNovo)),
            for (final x in widget.extras) Botao(x.$1, onPressed: () => _e(x.$2)),
          ]),
          const SizedBox(height: 12),
          Align(alignment: Alignment.centerRight, child: Botao('Fechar', onPressed: () => Navigator.of(context).pop())),
        ]),
      ),
    );
  }
}

/// Resumo de uma linha de um valor JSON, para as listas.
String resumo(Object? v) {
  final t = jsonEncode(v);
  return t.length > 90 ? '${t.substring(0, 87)}...' : t;
}
