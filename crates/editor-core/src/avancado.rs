//! Modo avançado do projeto: scripts (`assets/scripts/*.luau` e `*.rhai`) e arquivos de jogo (sons, fontes, scripts) que o
//! player lê de `assets/`. O editor só guarda e copia os arquivos; quem confere o conteúdo é o runtime.
use crate::{nome_de_arquivo_valido, Projeto};
use std::path::{Path, PathBuf};

type R<T> = Result<T, String>;

/// Tamanho máximo de um script (o mesmo limite do player).
pub const MAX_SCRIPT_BYTES: usize = 256 * 1024;
/// Tamanho máximo de um arquivo importado (som, fonte).
pub const MAX_ARQUIVO_BYTES: u64 = 16 * 1024 * 1024;

/// Linguagens de script do player: Luau (`.luau`) e Rhai (`.rhai`).
const EXT_SCRIPT: [&str; 2] = ["luau", "rhai"];

/// Categorias de arquivo de jogo e as extensões aceitas em cada uma.
fn extensoes(categoria: &str) -> R<&'static [&'static str]> {
    match categoria {
        "sons" => Ok(&["wav", "ogg"]),
        "fontes" => Ok(&["ttf", "otf"]),
        "scripts" => Ok(&EXT_SCRIPT),
        _ => Err("categoria desconhecida (use sons, fontes ou scripts)".into()),
    }
}

fn extensao_ok(p: &Path, aceitas: &[&str]) -> bool {
    p.extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| aceitas.iter().any(|a| e.eq_ignore_ascii_case(a)))
}

impl Projeto {
    fn pasta_categoria(&self, categoria: &str) -> PathBuf {
        self.pasta_assets().join(categoria)
    }

    /// Recusa `assets/` ou `assets/<categoria>` que sejam links simbólicos (o projeto pode vir de um zip alheio).
    pub(crate) fn conferir_pasta(&self, categoria: &str) -> R<()> {
        for p in [self.pasta_assets(), self.pasta_categoria(categoria)] {
            if let Ok(m) = std::fs::symlink_metadata(&p) {
                if m.file_type().is_symlink() || !m.is_dir() {
                    return Err(format!("{} precisa ser uma pasta comum", p.display()));
                }
            }
        }
        Ok(())
    }

    /// `assets/scripts/<nome>`; o nome é só o arquivo (sem pastas) e termina em `.luau` ou `.rhai`.
    fn caminho_script(&self, nome: &str) -> R<PathBuf> {
        nome_de_arquivo_valido(nome).map_err(|e| format!("nome de script inválido: {e}"))?;
        if !extensao_ok(Path::new(nome), &EXT_SCRIPT) {
            return Err("o script precisa terminar em .luau ou .rhai".into());
        }
        Ok(self.pasta_categoria("scripts").join(nome))
    }

    /// Nomes dos scripts de `assets/scripts/`, em ordem alfabética.
    pub fn listar_scripts(&self) -> R<Vec<String>> {
        let pasta = self.pasta_categoria("scripts");
        let mut v = Vec::new();
        if pasta.is_dir() {
            for e in std::fs::read_dir(&pasta)
                .map_err(|e| format!("não foi possível ler {}: {e}", pasta.display()))?
            {
                let e = e.map_err(|e| format!("não foi possível ler {}: {e}", pasta.display()))?;
                let Some(nome) = e.file_name().to_str().map(str::to_owned) else {
                    continue;
                };
                let arquivo = e.file_type().is_ok_and(|t| t.is_file());
                if arquivo && extensao_ok(Path::new(&nome), &EXT_SCRIPT) {
                    v.push(nome);
                }
            }
        }
        v.sort_by_key(|n| n.to_lowercase());
        Ok(v)
    }

    pub fn ler_script(&self, nome: &str) -> R<String> {
        let p = self.caminho_script(nome)?;
        self.conferir_pasta("scripts")?;
        let meta = std::fs::symlink_metadata(&p).map_err(|e| format!("script \"{nome}\": {e}"))?;
        if !meta.is_file() || meta.len() > MAX_SCRIPT_BYTES as u64 {
            return Err(format!(
                "script \"{nome}\": arquivo inválido ou grande demais"
            ));
        }
        std::fs::read_to_string(&p).map_err(|e| format!("script \"{nome}\": {e}"))
    }

    /// Cria um script novo; recusa se já existe um com esse nome (sem diferenciar maiúsculas).
    pub fn criar_script(&self, nome: &str, texto: &str) -> R<()> {
        let p = self.caminho_script(nome)?;
        self.conferir_pasta("scripts")?;
        let minusculo = nome.to_lowercase();
        if self
            .listar_scripts()?
            .iter()
            .any(|n| n.to_lowercase() == minusculo)
            || std::fs::symlink_metadata(&p).is_ok()
        {
            return Err(format!("já existe o script \"{nome}\""));
        }
        self.gravar_script(nome, texto)
    }

    /// Troca o conteúdo de um script (ou cria, se não existe). Grava por um temporário exclusivo e renomeia.
    pub fn gravar_script(&self, nome: &str, texto: &str) -> R<()> {
        let p = self.caminho_script(nome)?;
        if texto.len() > MAX_SCRIPT_BYTES {
            return Err(format!("o script passa de {MAX_SCRIPT_BYTES} bytes"));
        }
        self.conferir_pasta("scripts")?;
        let pasta = self.pasta_categoria("scripts");
        std::fs::create_dir_all(&pasta)
            .map_err(|e| format!("não foi possível criar {}: {e}", pasta.display()))?;
        let tmp = pasta.join(format!(".{}.{}.tmp", std::process::id(), nome));
        let mut f = std::fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&tmp)
            .map_err(|e| format!("não foi possível gravar {nome}: {e}"))?;
        let r = std::io::Write::write_all(&mut f, texto.as_bytes()).and_then(|_| f.sync_all());
        drop(f);
        if let Err(e) = r {
            let _ = std::fs::remove_file(&tmp);
            return Err(format!("não foi possível gravar {nome}: {e}"));
        }
        std::fs::rename(&tmp, &p).map_err(|e| {
            let _ = std::fs::remove_file(&tmp);
            format!("não foi possível gravar {nome}: {e}")
        })
    }

    /// Copia um arquivo do computador para `assets/<categoria>/` (sons `.wav`, fontes `.ttf`/`.otf`, scripts `.rhai`).
    /// Nunca sobrescreve. Devolve o caminho relativo a `assets/` (o que o jogo escreve em `estado.sons`, `fonte`...).
    pub fn importar_arquivo(&self, origem: &Path, categoria: &str) -> R<String> {
        let aceitas = extensoes(categoria)?;
        if !extensao_ok(origem, aceitas) {
            return Err(format!(
                "em {categoria} só entram arquivos {}",
                aceitas.join(", ")
            ));
        }
        let meta = std::fs::symlink_metadata(origem)
            .map_err(|e| format!("não foi possível ler {}: {e}", origem.display()))?;
        if meta.file_type().is_symlink() || !meta.is_file() {
            return Err("escolha um arquivo comum (sem links simbólicos)".into());
        }
        let teto = if categoria == "scripts" {
            MAX_SCRIPT_BYTES as u64
        } else {
            MAX_ARQUIVO_BYTES
        };
        if meta.len() > teto {
            return Err(format!("o arquivo passa de {teto} bytes"));
        }
        self.conferir_pasta(categoria)?;
        let nome = origem
            .file_name()
            .and_then(|n| n.to_str())
            .ok_or("o nome do arquivo não é UTF-8 válido")?
            .to_owned();
        nome_de_arquivo_valido(&nome).map_err(|e| format!("nome inválido: {e}"))?;
        let pasta = self.pasta_categoria(categoria);
        std::fs::create_dir_all(&pasta)
            .map_err(|e| format!("não foi possível criar {}: {e}", pasta.display()))?;
        let minusculo = nome.to_lowercase();
        for e in std::fs::read_dir(&pasta)
            .map_err(|e| format!("não foi possível ler {}: {e}", pasta.display()))?
        {
            let e = e.map_err(|e| format!("não foi possível ler {}: {e}", pasta.display()))?;
            if e.file_name().to_string_lossy().to_lowercase() == minusculo {
                return Err(format!("já existe \"{nome}\" em {categoria}"));
            }
        }
        let destino = pasta.join(&nome);
        let dados = std::fs::read(origem)
            .map_err(|e| format!("não foi possível ler {}: {e}", origem.display()))?;
        let mut f = std::fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(&destino)
            .map_err(|e| format!("não foi possível criar {}: {e}", destino.display()))?;
        let r = std::io::Write::write_all(&mut f, &dados).and_then(|_| f.sync_all());
        drop(f);
        if let Err(e) = r {
            let _ = std::fs::remove_file(&destino);
            return Err(format!("não foi possível copiar {nome}: {e}"));
        }
        Ok(format!("{categoria}/{nome}"))
    }

    /// Copia TODA a pasta `assets/` (imagens, sons, fontes, scripts) para `<destino>/assets/`, mantendo subpastas.
    /// Ignora links simbólicos e temporários (nome começando com ponto).
    pub fn exportar_tudo(&self, destino: &Path) -> R<()> {
        let raiz = self.pasta_assets();
        if !raiz.is_dir() {
            return Ok(());
        }
        copiar_pasta(&raiz, &destino.join("assets"), 0)
    }
}

fn copiar_pasta(de: &Path, para: &Path, nivel: usize) -> R<()> {
    if nivel > 8 {
        return Err("pastas fundo demais em assets/ (máximo 8 níveis)".into());
    }
    std::fs::create_dir_all(para)
        .map_err(|e| format!("não foi possível criar {}: {e}", para.display()))?;
    for e in
        std::fs::read_dir(de).map_err(|e| format!("não foi possível ler {}: {e}", de.display()))?
    {
        let e = e.map_err(|e| format!("não foi possível ler {}: {e}", de.display()))?;
        let nome = e.file_name();
        if nome.to_string_lossy().starts_with('.') {
            continue;
        }
        let Ok(tipo) = e.file_type() else { continue };
        let alvo = para.join(&nome);
        if tipo.is_dir() {
            copiar_pasta(&e.path(), &alvo, nivel + 1)?;
        } else if tipo.is_file() {
            std::fs::copy(e.path(), &alvo).map_err(|er| {
                format!(
                    "não foi possível copiar {} para o pacote: {er}",
                    nome.to_string_lossy()
                )
            })?;
        }
    }
    Ok(())
}
