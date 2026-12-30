# CLAUDE.md — motor-editor

Memória técnica do editor. As regras do projeto, do usuário e de segurança estão no `CLAUDE.md` do `motor-runtime` e valem aqui também: leia-o primeiro.

## Fluxo de um recurso novo

1. Motor primeiro: PR no `motor-runtime`, CI verde, merge.
2. O sha do merge vai para `MOTOR_RUNTIME_REF` em `.github/workflows/ci.yml`.
3. PR aqui, CI verde, fotos das telas vistas, merge (squash, por REST).
4. O CI da `main` gera o artefato `motor-editor-windows`: é o link do pacote para o usuário testar.

Junte o trabalho: cada volta do CI leva uns 5 minutos. Flutter só compila no CI.

## Ferramentas (`ferramentas/`)

- `ci.sh`: espera o CI. `telas.sh`: falhas dos testes e fotos das telas. As fotos a ver estão em `fotos.txt`. `motor.sh`: checagens do motor.
- `dart/`: para analisar e correr os testes sem widgets nesta máquina (blocos, camadas, dados_do_app, exemplo, linguas, modelos_projeto, paisagem, prontos). `ferramentas/dart/montar.sh` baixa tudo para `/tmp/dart` (o Dart vem do conda-forge) e diz no começo o que fazer depois. Em `app/`: `dart analyze lib` e `dart --packages=.dart_tool/package_config.json test/X_test.dart`. `flutter_test` e `listen` são versões mínimas, em `dart/`. Os testes de widgets só correm no CI.
- Jogo sem janela: ver "Rodar o player sem janela" no `CLAUDE.md` do motor.

## Arquivos que têm de andar juntos

- Bloco novo: `lib/blocos.dart` (`definicoes` e a geração do Lua), `_simboloBloco` em `lib/editor_blocos.dart`, `todos()` em `test/blocos_test.dart`, e `BLOCOS_SAIDA=…/motor-runtime/examples/player_nativo/tests/dados/blocos_todos.luau` para o motor o testar. A chave `t` de um bloco é o tipo dele: um campo não pode chamar-se `t`.
- Objeto ou componente pronto: `lib/prontos.dart`; refaça `test/cena-prontos.json` com `PRONTOS_SAIDA=1`. O CI abre essa cena no player (Animação e Script ficam de fora).
- Exportação: `ef_exportar` começa na cena aberta (Jogar) e `ef_exportar_jogo` na inicial (o que se entrega). `preparar_progresso` (`varias_cenas.rs`) põe no jogo o `id_jogo` do `exportar.json` e o que se guarda. O `exportar.json` vai com o projeto; a assinatura (`.pem`) fica na pasta do usuário e nunca entra no projeto, no repositório nem em registros.
- Para a Veyra: `para_veyra.dart` grava o `.motor` em `%LOCALAPPDATA%\Veyra\prontos`, a pasta que a app lê (`Prontos`, em `publicar.dart` do `motor-app`). `assets/veyra.json` marca um projeto feito de um modelo: o crédito vai no jogo, e .exe e APK ficam desligados.
- Línguas do jogo: `linguas.dart` (acha os textos com as mesmas regras de `linguas.rs` e grava `assets/linguas.json`) e `painel_linguas.dart` (☰ → Línguas). Num texto feito de pedaços, o gerador de blocos põe `traduzir()` em cada pedaço escrito (`mostrado`, em `blocos.dart`).
- Rankings: `rankings.dart` grava `assets/rankings.json` (lido por `rede.rs`) e `painel_rankings.dart` é a página ☰ → Rankings; escrever um nome novo no bloco também o cria. A nuvem não se declara: os nomes saem dos scripts.
- APK: o `base.apk` do pacote sai de `motor-runtime/examples/player_nativo/android/base.sh` (job `apk-base`, guardado por versão do motor); quem o completa e assina é o player.
- Mapa: `_sob(p)` lista o que está sob o ponteiro (o filho antes do pai); um clique escolhe o primeiro e outro no mesmo lugar passa ao seguinte. `_familia` é a seção Pai e filhos do inspetor.
- `avisoDaCena` (`blocos.dart`): avisos que dependem da cena (falta Física, cópia fora da tela). Verdadeiro/falso passa por `condicao` no gerador: variável vazia ou 0 vale falso.
- Campo de componente: `lib/campos.dart`; o nome tem de existir no motor, senão o jogo não abre.

## Onde está cada coisa (`app/lib`)

- `main.dart`: tela do editor, inspetor do mapa, menus, barra. `editor_ui.dart` e `ui_pintor.dart`: modo UI.
- `inspetor.dart`, `campos.dart`, `aparencia.dart`, `contorno.dart`, `luz.dart`: seções e formulários.
- `forms_jogo.dart` (menus e armas) e `conversas.dart` (diálogos e missões): páginas do menu ☰ → Jogo.
- `exportar.dart` e `dados_do_app.dart`: janela do APK, identificação do jogo, versões e assinaturas.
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

Gamepad num aparelho, medir a luz e os scripts no Redmi 13C, arquivo `.aab` para a Play Store.
