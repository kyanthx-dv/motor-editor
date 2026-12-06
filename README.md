# motor-editor (privado)

Editor do motor. **Esta primeira versão é só o núcleo de documento** (`crates/editor-core`): abre, edita e salva o `cena.json`
do contrato do runtime Rust (`motor-runtime`), e exporta `cena.json` + `assets/` vazia. Ainda não tem interface.

## Regras
- O editor edita **dados**; não duplica a lógica do runtime (sem simulação, física ou regras do contrato).
- A validação do contrato é do runtime: `ValidadorContrato` é o gancho e `crates/editor-validador` é a implementação real (usa `runtime-core`, a mesma função que o runtime usa para carregar uma cena).
  O `editor-validador` fica fora do workspace principal e a CI lê o `motor-runtime` (privado) com o segredo `MOTOR_RUNTIME_TOKEN`
  (fine-grained, só leitura de Contents nesse repositório, em versão fixa `MOTOR_RUNTIME_REF`). Localmente: clonar o `motor-runtime` em `./motor-runtime`.
- Só toca em `id`, `nome`, `Transform`, `Velocity` e `Retangulo`; o resto da cena volta idêntico ao salvar.
- `tests/fixtures/cena-jogo.json` é uma cópia da cena manual de `motor-runtime/examples/player_nativo/jogo/`.

## Fora do escopo agora
Blocos, scripts, física, áudio, sprites reais, várias cenas, rede social, autenticação, exportação para APK, integração com `motor-app`.

## Operações
`abrir`/`salvar`, `criar_retangulo`, `duplicar` (raiz: em cascata nos dependentes de `Pai`, com remapeamento da hierarquia), `duplicar_como_irmao` (entidade com `Pai`: a cópia mantém o mesmo `Pai` e leva os próprios dependentes),
`apagar` (em cascata nos dependentes de `Pai`), `mover` (os dependentes andam junto), `definir_nome`, `definir_cor`,
`definir_tamanho`, `definir_velocidade`, `validar`, `exportar`. Na interface, o botão `Duplicar` e `Ctrl+D` escolhem sozinhos entre as duas.

## Convenção de posição
`Transform.x/y` é o **centro** do retângulo (a regra do runtime e do player). O retângulo desenhado vai de
`(x - w/2, y - h/2)` até `(x + w/2, y + h/2)`. A conversão é feita em Rust (`Vista::retangulo`, `Item::retangulo`) e a
interface só desenha o retângulo que recebe. A CI exporta uma entidade em (100, 80) parada e com velocidade e compara
o editor com `player --despejar`.
