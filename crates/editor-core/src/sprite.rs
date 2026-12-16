//! Sprites no editor: validação do descritor `Sprite.arquivo` e assets do projeto (`assets/`).
//!
//! Espelha o contrato Sprite v1 do runtime (`runtime-core/src/sprite.rs`): caminho relativo sem `\`, `:`, NUL,
//! `.` nem `..`; PNG RGB/RGBA de 8 bits, lado de 1 a 4096 e até 16 MiB. Só lê a assinatura e o IHDR: o editor não
//! decodifica imagens aqui (a pré-visualização é da interface). A decisão final de validade continua sendo do runtime.
use crate::{nome_de_arquivo_valido, Projeto, PASTA_ASSETS};
use std::path::{Component, Path, PathBuf};

type R<T> = Result<T, String>;

pub const PNG_MAX_LADO: u32 = 4096;
pub const PNG_MAX_BYTES: u64 = 16 * 1024 * 1024;
/// Profundidade máxima de subpastas em `assets/` ao listar.
const PROFUNDIDADE_MAX: usize = 8;

#[derive(Debug, Clone, Copy, PartialEq, Eq)]
pub struct PngInfo {
    pub largura: u32,
    pub altura: u32,
    pub rgba: bool,
}

/// Valida o caminho relativo escrito em `Sprite.arquivo`.
pub fn validar_caminho(caminho: &str) -> R<()> {
    if caminho.is_empty()
        || caminho.contains('\\')
        || caminho.contains(':')
        || caminho.contains('\0')
    {
        return Err("o caminho do sprite precisa ser relativo e sem \\, : ou NUL".into());
    }
    let p = Path::new(caminho);
    if p.is_absolute() {
        return Err("o caminho do sprite não pode ser absoluto".into());
    }
    for c in p.components() {
        match c {
            Component::Normal(_) => {}
            Component::CurDir | Component::ParentDir => {
                return Err("o caminho do sprite não pode conter . ou ..".into())
            }
            Component::RootDir | Component::Prefix(_) => {
                return Err("o caminho do sprite precisa ser relativo".into())
            }
        }
    }
    Ok(())
}

/// Lê só a assinatura e o IHDR do PNG; não decodifica os pixels.
pub fn inspecionar_png(path: &Path) -> R<PngInfo> {
    use std::io::Read;
    let meta = std::fs::metadata(path).map_err(|e| format!("não foi possível ler o PNG: {e}"))?;
    if !meta.is_file() {
        return Err("o asset não é um arquivo regular".into());
    }
    if meta.len() > PNG_MAX_BYTES {
        return Err(format!("o PNG excede o limite de {PNG_MAX_BYTES} bytes"));
    }
    let mut f =
        std::fs::File::open(path).map_err(|e| format!("não foi possível abrir o PNG: {e}"))?;
    let mut h = [0u8; 33];
    f.read_exact(&mut h)
        .map_err(|_| "o arquivo não é um PNG (IHDR incompleto)".to_string())?;
    const SIG: [u8; 8] = [137, 80, 78, 71, 13, 10, 26, 10];
    if h[..8] != SIG
        || u32::from_be_bytes([h[8], h[9], h[10], h[11]]) != 13
        || &h[12..16] != b"IHDR"
    {
        return Err("o arquivo não é um PNG válido (IHDR ausente)".into());
    }
    let largura = u32::from_be_bytes([h[16], h[17], h[18], h[19]]);
    let altura = u32::from_be_bytes([h[20], h[21], h[22], h[23]]);
    if largura == 0 || altura == 0 || largura > PNG_MAX_LADO || altura > PNG_MAX_LADO {
        return Err(format!(
            "o PNG precisa ter lados de 1 a {PNG_MAX_LADO} pixels"
        ));
    }
    let (profundidade, tipo) = (h[24], h[25]);
    if profundidade != 8 || !matches!(tipo, 2 | 6) {
        return Err("o PNG precisa ser RGB ou RGBA de 8 bits por canal".into());
    }
    Ok(PngInfo {
        largura,
        altura,
        rgba: tipo == 6,
    })
}

fn tem_extensao_png(p: &Path) -> bool {
    p.extension()
        .and_then(|e| e.to_str())
        .is_some_and(|e| e.eq_ignore_ascii_case("png"))
}

impl Projeto {
    /// `<raiz>/assets`.
    pub fn pasta_assets(&self) -> PathBuf {
        self.raiz().join(PASTA_ASSETS)
    }

    /// Caminho real de um asset a partir de `Sprite.arquivo`. Confere cada componente com o nome EXATO no disco
    /// (maiúsculas incluídas, como no Android) e recusa links simbólicos: nunca sai de `assets/`.
    fn resolver_asset(&self, rel: &str) -> R<PathBuf> {
        validar_caminho(rel)?;
        let mut atual = self.pasta_assets();
        for parte in rel.split('/') {
            let mut achou = None;
            for e in std::fs::read_dir(&atual)
                .map_err(|_| format!("o asset \"{rel}\" não foi encontrado"))?
            {
                let e = e.map_err(|e| format!("não foi possível ler {}: {e}", atual.display()))?;
                if e.file_name().to_str() == Some(parte) {
                    let tipo = e
                        .file_type()
                        .map_err(|e| format!("não foi possível ler {}: {e}", atual.display()))?;
                    if tipo.is_symlink() {
                        return Err(format!("o asset \"{rel}\" passa por um link simbólico"));
                    }
                    achou = Some(e.path());
                    break;
                }
            }
            atual = achou.ok_or_else(|| {
                format!("o asset \"{rel}\" não foi encontrado (confira as maiúsculas)")
            })?;
        }
        Ok(atual)
    }

    /// Lê as dimensões e o formato de um asset PNG do projeto.
    pub fn dimensoes_asset(&self, rel: &str) -> R<PngInfo> {
        let p = self.resolver_asset(rel)?;
        inspecionar_png(&p).map_err(|e| format!("{rel}: {e}"))
    }

    /// PNGs de `assets/` (com subpastas), como caminhos relativos com `/`, em ordem alfabética sem distinguir
    /// maiúsculas. Ignora links simbólicos, nomes que não seriam um `Sprite.arquivo` válido e a profundidade excessiva.
    pub fn listar_assets(&self) -> R<Vec<String>> {
        let mut saida = Vec::new();
        let raiz = self.pasta_assets();
        if raiz.is_dir() {
            Self::varrer_assets(&raiz, "", 0, &mut saida)?;
        }
        saida.sort_by(|a, b| {
            a.to_lowercase()
                .cmp(&b.to_lowercase())
                .then_with(|| a.cmp(b))
        });
        Ok(saida)
    }

    fn varrer_assets(pasta: &Path, prefixo: &str, nivel: usize, saida: &mut Vec<String>) -> R<()> {
        if nivel > PROFUNDIDADE_MAX {
            return Ok(());
        }
        for e in std::fs::read_dir(pasta)
            .map_err(|e| format!("não foi possível ler {}: {e}", pasta.display()))?
        {
            let e = e.map_err(|e| format!("não foi possível ler {}: {e}", pasta.display()))?;
            let Some(nome) = e.file_name().to_str().map(str::to_owned) else {
                continue;
            };
            let rel = if prefixo.is_empty() {
                nome
            } else {
                format!("{prefixo}/{nome}")
            };
            let Ok(tipo) = e.file_type() else { continue };
            if tipo.is_dir() {
                Self::varrer_assets(&e.path(), &rel, nivel + 1, saida)?;
            } else if tipo.is_file()
                && tem_extensao_png(Path::new(&rel))
                && validar_caminho(&rel).is_ok()
            {
                saida.push(rel);
            }
        }
        Ok(())
    }

    /// Copia um PNG para a raiz de `assets/` e devolve o caminho relativo (o nome do arquivo). Valida o PNG ANTES de
    /// copiar, recusa links simbólicos na origem e nunca sobrescreve: recusa se já existe um asset com esse nome
    /// (maiúsculas ignoradas, para o projeto abrir igual no Windows e no Android). A cópia vai para um temporário
    /// único (criado com `create_new`) e só entra no destino por `hard_link`, que falha se o destino já existe, então
    /// nem uma corrida entre a verificação e a gravação sobrescreve um asset.
    pub fn importar_asset(&self, origem: &Path) -> R<String> {
        if !tem_extensao_png(origem) {
            return Err("só PNG pode ser importado como sprite".into());
        }
        let meta = std::fs::symlink_metadata(origem)
            .map_err(|e| format!("não foi possível ler {}: {e}", origem.display()))?;
        if meta.file_type().is_symlink() {
            return Err("não é possível importar um link simbólico: escolha o arquivo real".into());
        }
        if !meta.is_file() {
            return Err("a origem não é um arquivo regular".into());
        }
        let nome = origem
            .file_name()
            .and_then(|n| n.to_str())
            .ok_or("o nome do arquivo não é UTF-8 válido")?
            .to_owned();
        nome_de_arquivo_valido(&nome).map_err(|e| format!("nome de asset inválido: {e}"))?;
        inspecionar_png(origem).map_err(|e| format!("{nome}: {e}"))?;
        let assets = self.pasta_assets();
        std::fs::create_dir_all(&assets)
            .map_err(|e| format!("não foi possível criar {}: {e}", assets.display()))?;
        let minusculo = nome.to_lowercase();
        for e in std::fs::read_dir(&assets)
            .map_err(|e| format!("não foi possível ler {}: {e}", assets.display()))?
        {
            let e = e.map_err(|e| format!("não foi possível ler {}: {e}", assets.display()))?;
            if e.file_name().to_string_lossy().to_lowercase() == minusculo {
                return Err(format!("já existe um asset chamado \"{nome}\""));
            }
        }
        let destino = assets.join(&nome);
        let (tmp, mut saida) = Self::temporario_unico(&assets, &nome)?;
        let copiado = std::fs::File::open(origem)
            .and_then(|mut f| std::io::copy(&mut f, &mut saida))
            .and_then(|_| saida.sync_all());
        drop(saida);
        if let Err(e) = copiado {
            let _ = std::fs::remove_file(&tmp);
            return Err(format!("não foi possível copiar {nome}: {e}"));
        }
        // o que foi copiado precisa continuar sendo um PNG válido (a origem pode ter mudado no meio)
        if let Err(e) = inspecionar_png(&tmp) {
            let _ = std::fs::remove_file(&tmp);
            return Err(format!("{nome}: {e}"));
        }
        let r = match std::fs::hard_link(&tmp, &destino) {
            Ok(()) => Ok(()),
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {
                Err(format!("já existe um asset chamado \"{nome}\""))
            }
            // sem hard link (ex.: FAT/exFAT): cria o destino com `create_new` (falha se existir, sem corrida) e copia
            Err(_) => Self::gravar_novo(&tmp, &destino, &nome),
        };
        let _ = std::fs::remove_file(&tmp);
        r?;
        Ok(nome)
    }

    /// Copia `tmp` para `destino` criando o destino com `create_new` (nunca sobrescreve, mesmo numa corrida). Se a cópia
    /// falhar, remove o destino parcial que ela mesma criou.
    fn gravar_novo(tmp: &Path, destino: &Path, nome: &str) -> R<()> {
        let mut d = match std::fs::OpenOptions::new()
            .write(true)
            .create_new(true)
            .open(destino)
        {
            Ok(d) => d,
            Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => {
                return Err(format!("já existe um asset chamado \"{nome}\""))
            }
            Err(e) => {
                return Err(format!(
                    "não foi possível gravar {}: {e}",
                    destino.display()
                ))
            }
        };
        let r = std::fs::File::open(tmp)
            .and_then(|mut f| std::io::copy(&mut f, &mut d))
            .and_then(|_| d.sync_all());
        drop(d);
        if let Err(e) = r {
            let _ = std::fs::remove_file(destino);
            return Err(format!(
                "não foi possível gravar {}: {e}",
                destino.display()
            ));
        }
        Ok(())
    }

    /// Confere (sem gravar nada) que todos os assets existem com o nome exato e são PNGs válidos. Devolve o caminho real
    /// de cada um, na mesma ordem.
    pub fn conferir_assets(&self, usados: &[String]) -> R<Vec<PathBuf>> {
        usados
            .iter()
            .map(|rel| {
                let p = self.resolver_asset(rel)?;
                inspecionar_png(&p).map_err(|e| format!("{rel}: {e}"))?;
                Ok(p)
            })
            .collect()
    }

    /// Copia os assets usados para `<destino>/assets/<caminho relativo>` (mantendo subpastas), para o pacote exportado
    /// rodar sozinho no player. Confere todos ANTES de copiar o primeiro; no pacote o arquivo pode ser regravado
    /// (o pacote é gerado de novo a cada exportação).
    pub fn exportar_assets(&self, destino: &Path, usados: &[String]) -> R<()> {
        let origens = self.conferir_assets(usados)?;
        for (rel, origem) in usados.iter().zip(origens) {
            let alvo = destino.join("assets").join(rel);
            if let Some(pai) = alvo.parent() {
                std::fs::create_dir_all(pai)
                    .map_err(|e| format!("não foi possível criar {}: {e}", pai.display()))?;
            }
            std::fs::copy(&origem, &alvo)
                .map_err(|e| format!("não foi possível copiar {rel} para o pacote: {e}"))?;
        }
        Ok(())
    }

    /// Cria, sem sobrescrever nada, um arquivo temporário de nome único dentro de `assets/`.
    fn temporario_unico(assets: &Path, nome: &str) -> R<(PathBuf, std::fs::File)> {
        use std::sync::atomic::{AtomicU64, Ordering};
        static CONTADOR: AtomicU64 = AtomicU64::new(0);
        for _ in 0..100 {
            let n = CONTADOR.fetch_add(1, Ordering::Relaxed);
            let tmp = assets.join(format!(".{nome}.{}.{n}.tmp", std::process::id()));
            match std::fs::OpenOptions::new()
                .write(true)
                .create_new(true)
                .open(&tmp)
            {
                Ok(f) => return Ok((tmp, f)),
                Err(e) if e.kind() == std::io::ErrorKind::AlreadyExists => continue,
                Err(e) => return Err(format!("não foi possível criar {}: {e}", tmp.display())),
            }
        }
        Err("não foi possível criar um arquivo temporário".into())
    }
}
