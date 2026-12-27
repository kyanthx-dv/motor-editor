//! O jogo exportado leva a cena aberta como `cena.json` e as outras a que os scripts ou as regras vão (`ir_para`) em
//! `cenas/`. As variáveis e listas passam de uma cena para a outra.
use crate::projeto::{Projeto, PASTA_CENAS};
use serde_json::{json, Map, Value};
use std::path::Path;

type R<T> = Result<T, String>;

/// O player só aceita estas configurações no `cena.json`.
const SO_NA_PRINCIPAL: &[&str] = &[
    "tela",
    "controles",
    "menus",
    "sons",
    "botao_acao",
    "cenas",
    "nome_da_cena",
    "persistir",
    "id_jogo",
    "salvar_ao_trocar",
    "cursor",
    "acoes",
    "pausa_padrao",
    "esc",
    "pausa_congela",
    "persistir_dados",
];
/// Limites do player.
const MAX_NOME: usize = 40;
const MAX_PERSISTIR: usize = 256;
const MAX_DADOS: usize = 60 * 1024;
const MAX_DADOS_NO_SAVE: usize = 32 * 1024;
/// Dados da exportação, na pasta do projeto (quem os escreve é a interface).
const EXPORTAR: &str = "exportar.json";

/// O player aceita este nome no `ir_para`?
pub fn nome_de_cena_no_jogo(n: &str) -> bool {
    !n.is_empty()
        && n.len() <= MAX_NOME
        && n.bytes()
            .all(|c| c.is_ascii_lowercase() || c.is_ascii_digit() || c == b'_' || c == b'-')
}

fn vai_para(texto: &str, nome: &str) -> bool {
    texto.contains("ir_para") && texto.contains(&format!("\"{nome}\""))
}

fn ler_scripts(pasta: &Path, nivel: usize, saida: &mut Vec<String>) {
    let Ok(l) = std::fs::read_dir(pasta) else {
        return;
    };
    for e in l.flatten() {
        let c = e.path();
        if c.is_dir() && nivel < 8 {
            ler_scripts(&c, nivel + 1, saida);
        } else if c.extension().is_some_and(|x| x == "luau" || x == "rhai") {
            saida.extend(std::fs::read_to_string(&c));
        }
    }
}

fn tipo(v: &Value) -> u8 {
    match v {
        Value::Number(_) => 1,
        Value::String(_) => 2,
        Value::Bool(_) => 3,
        Value::Array(_) => 4,
        Value::Object(_) => 5,
        Value::Null => 0,
    }
}

/// Junta `estado.<chave>` de todas as cenas: cada nome passa a existir em todas, com o valor da primeira que o tem.
/// Devolve os nomes que têm o mesmo tipo em todas.
fn igualar(estados: &mut [&mut Map<String, Value>], chave: &str) -> Vec<String> {
    let mut todos = Map::new();
    for e in estados.iter() {
        if let Some(Value::Object(m)) = e.get(chave) {
            for (k, v) in m {
                todos.entry(k.clone()).or_insert_with(|| v.clone());
            }
        }
    }
    if todos.is_empty() {
        return Vec::new();
    }
    let mut iguais: Vec<String> = todos.keys().cloned().collect();
    for e in estados.iter_mut() {
        let m = e.entry(chave.to_string()).or_insert_with(|| json!({}));
        let Value::Object(m) = m else {
            return Vec::new();
        };
        for (k, v) in &todos {
            let meu = m.entry(k.clone()).or_insert_with(|| v.clone());
            if tipo(meu) != tipo(v) {
                iguais.retain(|n| n != k);
            }
        }
    }
    iguais
}

fn somar_nomes(estado: &mut Map<String, Value>, chave: &str, novos: Vec<String>, vagas: usize) {
    if novos.is_empty() {
        return;
    }
    let l = estado.entry(chave.to_string()).or_insert_with(|| json!([]));
    let Value::Array(l) = l else { return };
    for n in novos {
        if l.len() < vagas && !l.iter().any(|x| x.as_str() == Some(&n)) {
            l.push(Value::String(n));
        }
    }
}

/// Troca o nome da cena em tudo o que vai até ela: scripts, blocos (`"t":"cena"`) e regras.
pub(crate) fn trocar_no_script(t: &str, de: &str, para: &str) -> String {
    ["ir_para(\"", "ir_para('", "\"t\":\"cena\",\"n\":\""]
        .iter()
        .fold(t.to_string(), |t, antes| {
            let fim = if antes.ends_with('\'') { '\'' } else { '"' };
            t.replace(&format!("{antes}{de}{fim}"), &format!("{antes}{para}{fim}"))
        })
}

/// O mesmo nas regras de uma cena. Diz se mudou algo.
pub(crate) fn trocar_nas_regras(v: &mut Value, de: &str, para: &str) -> bool {
    let mut mudou = false;
    match v {
        Value::Object(m) => {
            for (k, x) in m.iter_mut() {
                if k == "ir_para" {
                    let alvo = if x.get("cena").is_some() {
                        &mut x["cena"]
                    } else {
                        &mut *x
                    };
                    if alvo.as_str() == Some(de) {
                        *alvo = json!(para);
                        mudou = true;
                    }
                }
                mudou |= trocar_nas_regras(x, de, para);
            }
        }
        Value::Array(l) => {
            for x in l {
                mudou |= trocar_nas_regras(x, de, para);
            }
        }
        _ => {}
    }
    mudou
}

impl Projeto {
    /// Depois de renomear uma cena: acerta os scripts e as outras cenas (menos a `aberta`, que está na memória).
    pub fn acertar_quem_vai_para(&self, de: &str, para: &str, aberta: Option<&str>) -> R<()> {
        for n in self.listar_scripts()? {
            let t = self.ler_script(&n)?;
            let novo = trocar_no_script(&t, de, para);
            if novo != t {
                self.gravar_script(&n, &novo)?;
            }
        }
        for n in self.listar_cenas()? {
            if Some(n.as_str()) == aberta {
                continue;
            }
            let p = self.caminho_cena(&n);
            let lida = std::fs::read_to_string(&p).ok();
            let Some(mut v) = lida.and_then(|t| serde_json::from_str::<Value>(&t).ok()) else {
                continue; // estragada: quem abrir verá o erro
            };
            if trocar_nas_regras(&mut v, de, para) {
                let t = serde_json::to_string_pretty(&v).map_err(|e| e.to_string())?;
                crate::projeto::escrever_atomico(&p, &t)?;
            }
        }
        Ok(())
    }

    /// Deixa o jogo guardar o progresso: a identificação do `exportar.json`, que nunca muda (é ela que faz uma versão
    /// nova achar o progresso da antiga), e as variáveis e listas no que se guarda. Grava só quando o jogo manda, para
    /// ir do menu à primeira fase não apagar o que estava guardado. O que a cena já define fica como está.
    pub fn preparar_progresso(&self, pasta: &Path) -> R<()> {
        let id = std::fs::read_to_string(self.raiz().join(EXPORTAR))
            .ok()
            .and_then(|t| serde_json::from_str::<Value>(&t).ok())
            .and_then(|v| v["id_jogo"].as_str().map(str::to_string));
        let Some(id) = id else { return Ok(()) };
        let arq = pasta.join("cena.json");
        let texto = std::fs::read_to_string(&arq)
            .map_err(|e| format!("não foi possível ler {}: {e}", arq.display()))?;
        let mut cena: Value =
            serde_json::from_str(&texto).map_err(|e| format!("cena.json inválido: {e}"))?;
        if !cena["estado"].is_object() {
            cena["estado"] = json!({});
        }
        let Some(e) = cena["estado"].as_object_mut() else {
            return Ok(());
        };
        if e.contains_key("id_jogo") {
            return Ok(());
        }
        e.insert("id_jogo".into(), json!(id));
        e.entry("salvar_ao_trocar").or_insert(json!(false));
        // Com várias cenas, `exportar_outras_cenas` já escolheu o que dá para guardar; e o jogo pode escolher ele mesmo.
        if !e.contains_key("cenas") && !e.contains_key("persistir") {
            let nomes = |chave: &str| -> Vec<String> {
                let m = e.get(chave).and_then(Value::as_object);
                m.into_iter()
                    .flatten()
                    .filter(|(_, v)| chave != "vars" || (1..=3).contains(&tipo(v)))
                    .map(|(k, _)| k.clone())
                    .collect()
            };
            let vars = nomes("vars");
            let cabe = e
                .get("dados")
                .is_some_and(|d| d.to_string().len() <= MAX_DADOS_NO_SAVE);
            let dados = if cabe { nomes("dados") } else { Vec::new() };
            let vagas = MAX_PERSISTIR.saturating_sub(dados.len()).max(1);
            somar_nomes(e, "persistir_dados", dados, MAX_PERSISTIR - 1);
            somar_nomes(e, "persistir", vars, vagas);
        }
        let t = serde_json::to_string_pretty(&cena).map_err(|e| e.to_string())?;
        std::fs::write(&arq, t)
            .map_err(|e| format!("não foi possível gravar {}: {e}", arq.display()))
    }

    /// Completa o pacote que já tem o `cena.json` (a cena `aberta`). Um jogo de uma cena só não muda.
    pub fn exportar_outras_cenas(&self, pasta: &Path, aberta: &str) -> R<()> {
        let arq = pasta.join("cena.json");
        let texto = std::fs::read_to_string(&arq)
            .map_err(|e| format!("não foi possível ler {}: {e}", arq.display()))?;
        let mut textos = vec![texto.clone()];
        ler_scripts(&self.pasta_assets(), 0, &mut textos);
        let mut faltam: Vec<String> = self
            .listar_cenas()?
            .into_iter()
            .filter(|n| n != aberta && nome_de_cena_no_jogo(n))
            .collect();
        let mut outras: Vec<(String, Value)> = Vec::new();
        // Uma cena incluída pode levar a mais outras.
        while let Some(i) = faltam
            .iter()
            .position(|n| textos.iter().any(|t| vai_para(t, n)))
        {
            let n = faltam.remove(i);
            let t = std::fs::read_to_string(self.caminho_cena(&n))
                .map_err(|e| format!("não foi possível ler a cena \"{n}\": {e}"))?;
            let v = serde_json::from_str(&t)
                .map_err(|e| format!("a cena \"{n}\" está com o arquivo estragado: {e}"))?;
            textos.push(t);
            outras.push((n, v));
        }
        if outras.is_empty() {
            return Ok(());
        }
        let mut cena: Value =
            serde_json::from_str(&texto).map_err(|e| format!("cena.json inválido: {e}"))?;
        let nomes: Vec<String> = outras.iter().map(|(n, _)| n.clone()).collect();
        let mut estados = Vec::new();
        for v in std::iter::once(&mut cena).chain(outras.iter_mut().map(|(_, v)| v)) {
            if !v["estado"].is_object() {
                v["estado"] = json!({});
            }
            estados.extend(v["estado"].as_object_mut());
        }
        // Os sons valem para o jogo todo, mas só podem ficar no `cena.json`.
        igualar(&mut estados, "sons");
        let vars = igualar(&mut estados, "vars");
        let dados = igualar(&mut estados, "dados");
        let (principal, extras) = estados.split_first_mut().expect("tem a principal");
        for e in extras {
            for k in SO_NA_PRINCIPAL {
                e.remove(*k);
            }
        }
        principal.insert("cenas".into(), json!(nomes));
        if nome_de_cena_no_jogo(aberta) {
            principal.insert("nome_da_cena".into(), json!(aberta));
        }
        let cabe = principal
            .get("dados")
            .is_some_and(|d| d.to_string().len() <= MAX_DADOS);
        let dados = if cabe { dados } else { Vec::new() };
        let vagas = MAX_PERSISTIR.saturating_sub(dados.len()).max(1);
        somar_nomes(principal, "persistir_dados", dados, MAX_PERSISTIR - 1);
        somar_nomes(principal, "persistir", vars, vagas);

        let destino = pasta.join(PASTA_CENAS);
        std::fs::create_dir_all(&destino)
            .map_err(|e| format!("não foi possível criar {}: {e}", destino.display()))?;
        outras.push((String::new(), cena));
        for (n, v) in &outras {
            let c = if n.is_empty() {
                arq.clone()
            } else {
                destino.join(format!("{n}.json"))
            };
            let t = serde_json::to_string_pretty(v).map_err(|e| e.to_string())?;
            std::fs::write(&c, t)
                .map_err(|e| format!("não foi possível gravar {}: {e}", c.display()))?;
        }
        Ok(())
    }
}
