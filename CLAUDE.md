# CLAUDE.md — motor-editor

Memória técnica do editor. As regras do projeto, do usuário e de segurança estão no `CLAUDE.md` do `motor-runtime` e valem aqui também: leia-o primeiro.

## Fluxo de um recurso novo

1. Motor primeiro: PR no `motor-runtime`, CI verde, merge.
2. O sha do merge vai para `MOTOR_RUNTIME_REF` em `.github/workflows/ci.yml`.
3. PR aqui, CI verde, fotos das telas vistas, merge (squash, por REST).
4. O CI da `main` gera o artefato `motor-editor-windows`: é o link do pacote para o usuário testar.

Junte o trabalho: cada volta do CI leva uns 5 minutos. Flutter só compila no CI.

## Ferramentas (`ferramentas/`)

- `ci.sh`: espera o CI. `telas.sh`: falhas dos testes e fotos das telas. `motor.sh`: checagens do motor.
- `dart/`: para analisar e correr os testes sem widgets nesta máquina (blocos, camadas, exemplo, modelos_projeto, paisagem, prontos). Precisa de um Dart SDK 3.14 e das fontes do Flutter e dos pacotes em `/tmp/dart` (caminhos em `pacotes.json`; `flutter_test` e `listen` são versões mínimas, em `dart/`). Depois: `dart analyze lib test` e `dart --packages=pacotes.json test/X_test.dart`. Sem isto, use o CI.
- Jogo sem janela: ver "Rodar o player sem janela" no `CLAUDE.md` do motor.

## Arquivos que têm de andar juntos

- Bloco novo: `lib/blocos.dart` (`definicoes` e a geração do Lua), `_simboloBloco` em `lib/editor_blocos.dart`, `todos()` em `test/blocos_test.dart`, e `BLOCOS_SAIDA=…/motor-runtime/examples/player_nativo/tests/dados/blocos_todos.luau` para o motor o testar. A chave `t` de um bloco é o tipo dele: um campo não pode chamar-se `t`.
- Objeto ou componente pronto: `lib/prontos.dart`; refaça `test/cena-prontos.json` com `PRONTOS_SAIDA=1`. O CI abre essa cena no player (Animação e Script ficam de fora).
- Campo de componente: `lib/campos.dart`; o nome tem de existir no motor, senão o jogo não abre.

## Onde está cada coisa (`app/lib`)

- `main.dart`: tela do editor, inspetor do mapa, menus, barra. `editor_ui.dart` e `ui_pintor.dart`: modo UI.
- `inspetor.dart`, `campos.dart`, `aparencia.dart`, `contorno.dart`, `luz.dart`: seções e formulários.
- `forms_jogo.dart` (menus e armas) e `conversas.dart` (diálogos e missões): páginas do menu ☰ → Jogo.
- `nivel.dart`: modo Simples e Completo. Campo raro vai em `Avancado(...)`; se já foi mudado, aparece sempre. Blocos raros: `blocosRaros`.
- `viewport.dart`: desenho do mapa. `camadas.dart` e `painel_camadas.dart`: camadas. `configuracoes.dart`: preferências.

## Regras de desenho

- Tema padrão: `cinza` (neutro); os outros continuam à escolha. A paleta da Veyra e o mascote são da plataforma, não do editor.
- Texto da interface: `letra`/`letraCampo`. `mono` só para código. Títulos com maiúscula só no início. A cor de destaque fica para a ação principal e o que está selecionado.
- Inspetor: nome do campo com 88 de largura; dois números juntos com `DuplaCampos`.
- O inspetor só configura. Ações de toque ficam nos scripts. Lua fica no menu ⋯ dos blocos.
- Ideias de outras engines, sem copiar. Mudança grande de desenho: prévia ao usuário antes.
- O Dev nunca é obrigado a usar Jogador nem iluminação.

## Lições

- Fechar uma `TelaEditor` libera a biblioteca Rust: usar o mesmo `EditorNativo` depois derruba o teste.
- Os testes partem do modo completo (`test/flutter_test_config.dart`).
- O clippy do CI é mais novo que o local. No motor, formate o workspace inteiro (`cargo fmt --all`).

## Próximo

Arma na mão que gira com a mira; velocidade por objeto; ícone no `.exe` exportado. Depois: APK (assinatura é do usuário), gamepad num aparelho, medir a luz no Redmi 13C.
