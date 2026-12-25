//! Núcleo do editor: um `Documento` é o `cena.json` (formato do contrato do runtime Rust) em memória.
//!
//! Princípios:
//! - O editor edita DADOS. Não simula, não calcula física e não decide o que é válido: a validação do contrato é do
//!   runtime (`ValidadorContrato`; a implementação com `runtime-core` entra quando o repositório puder depender dele).
//! - Só toca no que conhece (`Transform`, `Velocity`, `Retangulo`, `nome`, `id`). Todo o resto (`Attr`, `Etiquetas`, `Pai`,
//!   `estado`, campos futuros) volta idêntico ao salvar.
//! - Sem interface ainda: a interface virá depois, em cima disto.

mod arquivos;
mod avancado;
mod documento;
mod modelos;
mod projeto;
mod sprite;
mod varias_cenas;

pub use arquivos::{soltar as soltar_arquivo, trocar as trocar_arquivo};
pub use avancado::{MAX_ARQUIVO_BYTES, MAX_SCRIPT_BYTES};
pub use documento::{Documento, InfoSprite, ValidadorContrato, Vista};
pub use projeto::{
    nome_de_arquivo_valido, Projeto, Recente, Recentes, ARQUIVO_PROJETO, CENA_PADRAO, PASTA_ASSETS,
    PASTA_CENAS, VERSAO_PROJETO,
};
pub use sprite::{inspecionar_png, validar_caminho, PngInfo, PNG_MAX_BYTES, PNG_MAX_LADO};
