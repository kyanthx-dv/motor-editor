//! Projeto do editor: uma pasta com `projeto.json`, `cenas/` (uma cena por arquivo) e `assets/`.
//!
//! ```text
//! MeuProjeto/
//! ├── projeto.json      { "versao": 1, "nome": "MeuProjeto", "cena_inicial": "principal" }
//! ├── cenas/
//! │   └── principal.json
//! └── assets/
//! ```
//! Só isso. Sem templates, configurações avançadas, importação de assets, plugins ou rede.
use crate::Documento;
use serde_json::{json, Value};
use std::path::{Path, PathBuf};

type R<T> = Result<T, String>;

/// Versão do `projeto.json` que este editor escreve e entende.
pub const VERSAO_PROJETO: u64 = 1;
pub const ARQUIVO_PROJETO: &str = "projeto.json";
pub const PASTA_CENAS: &str = "cenas";
pub const PASTA_ASSETS: &str = "assets";
pub const CENA_PADRAO: &str = "principal";
const NOME_MAX: usize = 64;
const RECENTES_MAX: usize = 10;

/// Valida um nome que vira nome de arquivo ou de pasta (projeto ou cena): sem separadores nem caracteres proibidos no
/// Windows, sem ponto/espaço no fim, sem nomes reservados e com até 64 caracteres.
pub fn nome_de_arquivo_valido(nome: &str) -> R<()> {
    if nome.is_empty() || nome.chars().count() > NOME_MAX {
        return Err(format!("o nome precisa ter de 1 a {NOME_MAX} caracteres"));
    }
    if nome
        .chars()
        .any(|c| c.is_control() || r#"/\:*?"<>|"#.contains(c))
    {
        return Err(r#"o nome não pode ter / \ : * ? " < > | nem caracteres de controle"#.into());
    }
    if nome.starts_with(' ') || nome.ends_with(' ') || nome.ends_with('.') || nome.starts_with('.')
    {
        return Err(
            "o nome não pode começar com ponto ou espaço, nem terminar com ponto ou espaço".into(),
        );
    }
    let base = nome.split('.').next().unwrap_or("").to_ascii_uppercase();
    let reservado = matches!(base.as_str(), "CON" | "PRN" | "AUX" | "NUL")
        || (base.len() == 4
            && (base.starts_with("COM") || base.starts_with("LPT"))
            && base.as_bytes()[3].is_ascii_digit()
            && base.as_bytes()[3] != b'0');
    if reservado {
        return Err(format!("\"{nome}\" é um nome reservado do sistema"));
    }
    Ok(())
}

fn escrever_atomico(caminho: &Path, texto: &str) -> R<()> {
    let tmp = caminho.with_extension("json.tmp");
    std::fs::write(&tmp, texto)
        .map_err(|e| format!("não foi possível gravar {}: {e}", tmp.display()))?;
    std::fs::rename(&tmp, caminho)
        .map_err(|e| format!("não foi possível gravar {}: {e}", caminho.display()))
}

/// Um projeto aberto (só metadados; as cenas são abertas pelo `Documento`).
#[derive(Debug, Clone, PartialEq)]
pub struct Projeto {
    raiz: PathBuf,
    nome: String,
    cena_inicial: String,
}

impl Projeto {
    /// Cria `pai/nome/` com `projeto.json`, `cenas/principal.json` (cena vazia) e `assets/`.
    /// Recusa nome inválido, pai inexistente e pasta de destino que já tenha conteúdo.
    pub fn criar(pai: &Path, nome: &str) -> R<Self> {
        nome_de_arquivo_valido(nome)?;
        if !pai.is_dir() {
            return Err(format!("a pasta {} não existe", pai.display()));
        }
        let raiz = pai.join(nome);
        let existia = raiz.exists();
        if existia {
            let vazia = raiz.is_dir()
                && std::fs::read_dir(&raiz)
                    .map_err(|e| format!("não foi possível ler {}: {e}", raiz.display()))?
                    .next()
                    .is_none();
            if !vazia {
                return Err(format!(
                    "{} já existe e não está vazia: escolha outro nome",
                    raiz.display()
                ));
            }
        }
        let p = Self {
            raiz,
            nome: nome.to_string(),
            cena_inicial: CENA_PADRAO.to_string(),
        };
        if let Err(e) = p.gravar_estrutura() {
            // Não deixa um projeto pela metade: desfaz o que este método criou.
            if existia {
                let _ = std::fs::remove_dir_all(p.raiz.join(PASTA_CENAS));
                let _ = std::fs::remove_dir_all(p.raiz.join(PASTA_ASSETS));
                let _ = std::fs::remove_file(p.raiz.join(ARQUIVO_PROJETO));
            } else {
                let _ = std::fs::remove_dir_all(&p.raiz);
            }
            return Err(e);
        }
        Ok(p)
    }

    fn gravar_estrutura(&self) -> R<()> {
        for pasta in [
            self.raiz.clone(),
            self.raiz.join(PASTA_CENAS),
            self.raiz.join(PASTA_ASSETS),
        ] {
            std::fs::create_dir_all(&pasta)
                .map_err(|e| format!("não foi possível criar {}: {e}", pasta.display()))?;
        }
        // A cena primeiro, o projeto.json por último: só existe projeto.json em projeto completo.
        Documento::novo().salvar(&self.caminho_cena(CENA_PADRAO))?;
        escrever_atomico(&self.raiz.join(ARQUIVO_PROJETO), &self.para_texto())
    }

    fn para_texto(&self) -> String {
        let v = json!({
            "versao": VERSAO_PROJETO,
            "nome": self.nome,
            "cena_inicial": self.cena_inicial,
        });
        let mut t = serde_json::to_string_pretty(&v).expect("Value sempre serializa");
        t.push('\n');
        t
    }

    /// Abre `pasta`. Só lê: não cria nem altera nada. Confere versão, campos e a existência da cena inicial.
    pub fn abrir(pasta: &Path) -> R<Self> {
        let arq = pasta.join(ARQUIVO_PROJETO);
        let texto = std::fs::read_to_string(&arq).map_err(|e| {
            format!(
                "{} não parece um projeto (não foi possível ler {ARQUIVO_PROJETO}: {e})",
                pasta.display()
            )
        })?;
        let v: Value = serde_json::from_str(&texto).map_err(|e| {
            format!(
                "{ARQUIVO_PROJETO} inválido na linha {}, coluna {} ({e})",
                e.line(),
                e.column()
            )
        })?;
        let versao = v
            .get("versao")
            .and_then(Value::as_u64)
            .ok_or_else(|| format!("{ARQUIVO_PROJETO}: falta \"versao\" (inteiro)"))?;
        if versao > VERSAO_PROJETO {
            return Err(format!(
                "projeto na versão {versao}; este editor entende até a versão {VERSAO_PROJETO}: atualize o editor"
            ));
        }
        if versao == 0 {
            return Err(format!("{ARQUIVO_PROJETO}: \"versao\" inválida (0)"));
        }
        let texto_de = |campo: &str| -> R<String> {
            v.get(campo)
                .and_then(Value::as_str)
                .filter(|s| !s.is_empty())
                .map(str::to_string)
                .ok_or_else(|| format!("{ARQUIVO_PROJETO}: falta \"{campo}\" (texto)"))
        };
        let nome = texto_de("nome")?;
        let cena_inicial = texto_de("cena_inicial")?;
        nome_de_arquivo_valido(&cena_inicial)
            .map_err(|e| format!("{ARQUIVO_PROJETO}: \"cena_inicial\" inválida: {e}"))?;
        let p = Self {
            raiz: pasta.to_path_buf(),
            nome,
            cena_inicial,
        };
        if !pasta.join(PASTA_CENAS).is_dir() {
            return Err(format!(
                "falta a pasta {PASTA_CENAS}/ em {}",
                pasta.display()
            ));
        }
        let cena = p.caminho_cena(&p.cena_inicial);
        if !cena.is_file() {
            return Err(format!(
                "a cena inicial \"{}\" não existe ({} não encontrado)",
                p.cena_inicial,
                cena.display()
            ));
        }
        Ok(p)
    }

    pub fn raiz(&self) -> &Path {
        &self.raiz
    }

    pub fn nome(&self) -> &str {
        &self.nome
    }

    pub fn cena_inicial(&self) -> &str {
        &self.cena_inicial
    }

    /// `<raiz>/cenas/<nome>.json`.
    pub fn caminho_cena(&self, nome: &str) -> PathBuf {
        self.raiz.join(PASTA_CENAS).join(format!("{nome}.json"))
    }

    pub fn caminho_cena_inicial(&self) -> PathBuf {
        self.caminho_cena(&self.cena_inicial)
    }

    /// Abre o documento da cena inicial.
    pub fn abrir_cena_inicial(&self) -> R<Documento> {
        Documento::abrir(&self.caminho_cena_inicial())
    }
}

/// Uma linha da lista de projetos recentes.
#[derive(Debug, Clone, PartialEq)]
pub struct Recente {
    /// Nome do projeto (do `projeto.json`; se não der para ler, o nome da pasta).
    pub nome: String,
    pub caminho: PathBuf,
    /// A pasta ainda tem um `projeto.json`.
    pub existe: bool,
}

/// Lista de projetos recentes, num arquivo JSON (lista de caminhos), do mais novo para o mais antigo, até 10.
pub struct Recentes {
    arquivo: PathBuf,
    itens: Vec<PathBuf>,
}

impl Recentes {
    /// Lê `arquivo`. Arquivo ausente ou ilegível = lista vazia (nunca impede o editor de abrir).
    pub fn abrir(arquivo: &Path) -> Self {
        let itens = std::fs::read_to_string(arquivo)
            .ok()
            .and_then(|t| serde_json::from_str::<Value>(&t).ok())
            .and_then(|v| match v {
                Value::Array(l) => Some(
                    l.iter()
                        .filter_map(|x| x.as_str().map(PathBuf::from))
                        .take(RECENTES_MAX)
                        .collect(),
                ),
                _ => None,
            })
            .unwrap_or_default();
        Self {
            arquivo: arquivo.to_path_buf(),
            itens,
        }
    }

    /// Põe `pasta` no topo (sem duplicar) e grava.
    pub fn registrar(&mut self, pasta: &Path) -> R<()> {
        self.itens.retain(|p| p != pasta);
        self.itens.insert(0, pasta.to_path_buf());
        self.itens.truncate(RECENTES_MAX);
        self.gravar()
    }

    pub fn remover(&mut self, pasta: &Path) -> R<()> {
        self.itens.retain(|p| p != pasta);
        self.gravar()
    }

    pub fn listar(&self) -> Vec<Recente> {
        self.itens
            .iter()
            .map(|c| {
                let lido = std::fs::read_to_string(c.join(ARQUIVO_PROJETO))
                    .ok()
                    .and_then(|t| serde_json::from_str::<Value>(&t).ok());
                let nome = lido
                    .as_ref()
                    .and_then(|v| v.get("nome"))
                    .and_then(Value::as_str)
                    .map(str::to_string)
                    .or_else(|| c.file_name().map(|n| n.to_string_lossy().into_owned()))
                    .unwrap_or_else(|| c.display().to_string());
                Recente {
                    nome,
                    caminho: c.clone(),
                    existe: lido.is_some(),
                }
            })
            .collect()
    }

    fn gravar(&self) -> R<()> {
        if let Some(pai) = self.arquivo.parent() {
            std::fs::create_dir_all(pai)
                .map_err(|e| format!("não foi possível criar {}: {e}", pai.display()))?;
        }
        let v: Vec<String> = self
            .itens
            .iter()
            .map(|p| p.to_string_lossy().into_owned())
            .collect();
        escrever_atomico(
            &self.arquivo,
            &serde_json::to_string_pretty(&v).expect("lista serializa"),
        )
    }
}
