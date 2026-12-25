//! Modelos: objetos (com os filhos) guardados em `modelos/<nome>.json` para pôr no mapa quantas vezes quiser ou nascer
//! por script (`estado.modelos` do player). Um modelo também sai num arquivo só, com as imagens, os sons e os scripts
//! que ele usa, para entrar noutro projeto.
use crate::{nome_de_arquivo_valido, Documento, Projeto};
use serde_json::{json, Map, Value};
use std::collections::{BTreeMap, BTreeSet};
use std::path::{Path, PathBuf};

type R<T> = Result<T, String>;

const PASTA_MODELOS: &str = "modelos";
/// Limites do player.
const MAX_OBJETOS: usize = 64;
const MAX_MODELOS: usize = 256;
/// Um modelo exportado cabe na memória e num zap.
const MAX_ARQUIVO: u64 = 32 * 1024 * 1024;
/// Liga uma cópia do mapa ao modelo de onde ela veio.
/// (`Modelo` já existe no motor e esconde o objeto do jogo.)
const MARCA: &str = "CopiaDe";

/// Confere a lista: objetos com `Transform`, a raiz primeiro e os outros ligados a alguém da lista.
fn conferir(lista: &[Value]) -> R<()> {
    if lista.is_empty() || lista.len() > MAX_OBJETOS {
        return Err(format!("um modelo tem de 1 a {MAX_OBJETOS} objetos"));
    }
    let mut ids = BTreeSet::new();
    for (i, o) in lista.iter().enumerate() {
        let id = o["id"].as_u64().ok_or("objeto do modelo sem id")?;
        let t = &o["Transform"];
        if ["x", "y"]
            .iter()
            .any(|k| !t[*k].as_f64().is_some_and(f64::is_finite))
        {
            return Err("objeto do modelo sem posição".into());
        }
        let pai = o["Pai"]["id"].as_u64();
        if i > 0 && !pai.is_some_and(|p| ids.contains(&p)) {
            return Err("os objetos do modelo precisam ser filhos do primeiro".into());
        }
        if !ids.insert(id) {
            return Err("dois objetos do modelo têm o mesmo id".into());
        }
    }
    Ok(())
}

fn como_lista(v: Value) -> R<Vec<Value>> {
    let Value::Array(mut l) = v else {
        return Err("o modelo precisa ser uma lista de objetos".into());
    };
    if let Some(Value::Object(m)) = l.first_mut() {
        m.remove("Pai");
        m.remove(MARCA);
    }
    conferir(&l)?;
    Ok(l)
}

impl Documento {
    /// Uma cena do projeto mudou de nome: acerta as regras desta.
    pub fn trocar_cena(&mut self, de: &str, para: &str) -> R<()> {
        if crate::varias_cenas::trocar_nas_regras(self.raiz_mut(), de, para) {
            self.tocou();
        }
        Ok(())
    }

    /// O objeto e os descendentes, a raiz primeiro e sem `Pai`.
    pub fn arvore(&self, id: u64) -> R<Vec<Value>> {
        let ids = self.com_descendentes(id);
        let achados: Vec<Value> = ids
            .iter()
            .filter_map(|i| self.ents().iter().find(|e| Self::id_de(e) == Some(*i)))
            .cloned()
            .collect();
        if achados.len() != ids.len() {
            return Err(format!("não existe a entidade {id}"));
        }
        como_lista(Value::Array(achados))
    }

    /// Põe uma cópia de `lista` com a raiz em `(x, y)`; devolve o id da raiz nova. `modelo` liga a cópia a ele.
    pub fn inserir(&mut self, lista: Value, x: f64, y: f64, modelo: Option<&str>) -> R<u64> {
        let lista = como_lista(lista)?;
        if !x.is_finite() || !y.is_finite() {
            return Err("posição inválida".into());
        }
        let base = self.proximo_id();
        let novos = remontar(&lista, (x, y), |i| base + i as u64, modelo);
        self.ents_mut().extend(novos);
        self.tocou();
        Ok(base)
    }

    /// Ids das cópias do modelo que estão no mapa.
    pub fn copias_de(&self, modelo: &str) -> Vec<u64> {
        self.ents()
            .iter()
            .filter(|e| e[MARCA]["nome"].as_str() == Some(modelo))
            .filter_map(Self::id_de)
            .collect()
    }

    /// Refaz as cópias do mapa a partir do modelo. Cada uma fica com o id, o nome, o lugar e o pai que tinha.
    pub fn atualizar_copias(&mut self, modelo: &str, lista: Value) -> R<usize> {
        let lista = como_lista(lista)?;
        let copias = self.copias_de(modelo);
        for id in &copias {
            let velhos = self.com_descendentes(*id);
            let Some(antes) = self
                .ents()
                .iter()
                .find(|e| Self::id_de(e) == Some(*id))
                .cloned()
            else {
                continue; // era filho de outra cópia
            };
            let onde = |k: &str| antes["Transform"][k].as_f64().unwrap_or(0.0);
            let base = self.proximo_id();
            let mut novos = remontar(
                &lista,
                (onde("x"), onde("y")),
                |i| if i == 0 { *id } else { base + i as u64 - 1 },
                Some(modelo),
            );
            for k in ["nome", "Pai"] {
                if let Some(v) = antes.get(k) {
                    novos[0][k] = v.clone();
                }
            }
            let lugar = self
                .ents()
                .iter()
                .position(|e| Self::id_de(e) == Some(*id))
                .unwrap_or(0);
            let ents = self.ents_mut();
            // A raiz continua na mesma altura da lista (é a ordem de desenho).
            let antes_dela = ents[..lugar]
                .iter()
                .filter(|e| Self::id_de(e).is_some_and(|i| velhos.contains(&i)))
                .count();
            ents.retain(|e| Self::id_de(e).is_none_or(|i| !velhos.contains(&i)));
            let lugar = lugar - antes_dela;
            ents.splice(lugar..lugar, novos);
        }
        if !copias.is_empty() {
            self.tocou();
        }
        Ok(copias.len())
    }
}

/// Copia a lista com ids novos e a raiz em `(x, y)`.
fn remontar(
    lista: &[Value],
    (x, y): (f64, f64),
    novo_id: impl Fn(usize) -> u64,
    modelo: Option<&str>,
) -> Vec<Value> {
    let n = |v: &Value, k: &str| v["Transform"][k].as_f64().unwrap_or(0.0);
    let (dx, dy) = (x - n(&lista[0], "x"), y - n(&lista[0], "y"));
    let ids: BTreeMap<u64, u64> = lista
        .iter()
        .enumerate()
        .filter_map(|(i, o)| Some((o["id"].as_u64()?, novo_id(i))))
        .collect();
    let mut saida = lista.to_vec();
    for (i, o) in saida.iter_mut().enumerate() {
        let (nx, ny) = (n(o, "x") + dx, n(o, "y") + dy);
        o["Transform"]["x"] = json!(nx);
        o["Transform"]["y"] = json!(ny);
        o["id"] = json!(novo_id(i));
        if let Some(p) = o["Pai"]["id"].as_u64().and_then(|p| ids.get(&p)) {
            o["Pai"]["id"] = json!(p);
        }
        if let (0, Some(m)) = (i, modelo) {
            o[MARCA] = json!({ "nome": m });
        }
    }
    // Indexar para ler `Pai` não pode deixar um `Pai: null` na raiz.
    for o in &mut saida {
        if let Some(m) = o.as_object_mut() {
            m.retain(|_, v| !v.is_null());
        }
    }
    saida
}

impl Projeto {
    fn caminho_modelo(&self, nome: &str) -> R<PathBuf> {
        nome_de_arquivo_valido(nome).map_err(|e| format!("nome de modelo inválido: {e}"))?;
        if nome.len() > 40 || nome.starts_with('.') {
            return Err("o nome do modelo tem até 40 letras".into());
        }
        let pasta = self.raiz().join(PASTA_MODELOS);
        if let Ok(m) = std::fs::symlink_metadata(&pasta) {
            if !m.is_dir() {
                return Err("modelos/ precisa ser uma pasta comum".into());
            }
        }
        Ok(pasta.join(format!("{nome}.json")))
    }

    pub fn listar_modelos(&self) -> Vec<String> {
        let mut l: Vec<String> = std::fs::read_dir(self.raiz().join(PASTA_MODELOS))
            .into_iter()
            .flatten()
            .flatten()
            .filter(|e| e.file_type().is_ok_and(|t| t.is_file()))
            .filter_map(|e| Some(e.file_name().to_str()?.strip_suffix(".json")?.to_owned()))
            .filter(|n| self.caminho_modelo(n).is_ok())
            .collect();
        l.sort_by_key(|n| n.to_lowercase());
        l.truncate(MAX_MODELOS);
        l
    }

    pub fn ler_modelo(&self, nome: &str) -> R<Value> {
        let t = std::fs::read_to_string(self.caminho_modelo(nome)?)
            .map_err(|e| format!("modelo \"{nome}\": {e}"))?;
        let v = serde_json::from_str(&t)
            .map_err(|e| format!("o modelo \"{nome}\" está estragado: {e}"))?;
        como_lista(v)
            .map(Value::Array)
            .map_err(|e| format!("modelo \"{nome}\": {e}"))
    }

    /// Guarda o modelo. Sem `trocar`, recusa um nome que já existe (sem diferenciar maiúsculas).
    pub fn gravar_modelo(&self, nome: &str, lista: Value, trocar: bool) -> R<()> {
        let p = self.caminho_modelo(nome)?;
        let lista = como_lista(lista)?;
        let todos = self.listar_modelos();
        let igual = todos
            .iter()
            .find(|n| n.to_lowercase() == nome.to_lowercase());
        match igual {
            Some(n) if !trocar || n != nome => {
                return Err(format!("já existe o modelo \"{n}\""));
            }
            None if todos.len() >= MAX_MODELOS => {
                return Err(format!("o jogo aceita até {MAX_MODELOS} modelos"));
            }
            _ => {}
        }
        std::fs::create_dir_all(self.raiz().join(PASTA_MODELOS))
            .map_err(|e| format!("não foi possível criar modelos/: {e}"))?;
        let t = serde_json::to_string_pretty(&lista).map_err(|e| e.to_string())?;
        crate::projeto::escrever_atomico(&p, &t)
    }

    pub fn excluir_modelo(&self, nome: &str) -> R<()> {
        std::fs::remove_file(self.caminho_modelo(nome)?)
            .map_err(|e| format!("não foi possível excluir \"{nome}\": {e}"))
    }

    /// Escreve `estado.modelos` em cada cena do pacote já exportado. O que a cena já tinha com o mesmo nome fica.
    pub fn exportar_modelos(&self, pacote: &Path) -> R<()> {
        let nomes = self.listar_modelos();
        if nomes.is_empty() {
            return Ok(());
        }
        let mut modelos = Map::new();
        for n in nomes {
            let v = self.ler_modelo(&n)?;
            modelos.insert(n, v);
        }
        let mut cenas = vec![pacote.join("cena.json")];
        if let Ok(l) = std::fs::read_dir(pacote.join(crate::PASTA_CENAS)) {
            cenas.extend(l.flatten().map(|e| e.path()));
        }
        for c in cenas {
            let erro =
                |e: String| format!("não foi possível pôr os modelos em {}: {e}", c.display());
            let t = std::fs::read_to_string(&c).map_err(|e| erro(e.to_string()))?;
            let mut v: Value = serde_json::from_str(&t).map_err(|e| erro(e.to_string()))?;
            if !v["estado"]["modelos"].is_object() {
                v["estado"]["modelos"] = json!({});
            }
            if let Some(m) = v["estado"]["modelos"].as_object_mut() {
                for (n, l) in &modelos {
                    m.entry(n.clone()).or_insert_with(|| l.clone());
                }
            }
            let t = serde_json::to_string_pretty(&v).map_err(|e| erro(e.to_string()))?;
            std::fs::write(&c, t).map_err(|e| erro(e.to_string()))?;
        }
        Ok(())
    }

    // ---------- um arquivo só, para outro projeto ----------

    /// Todos os arquivos de `assets/`, como o jogo os escreve (`sprites/a.png`).
    pub fn todos_os_assets(&self) -> Vec<String> {
        fn ver(pasta: &Path, antes: &str, nivel: usize, l: &mut Vec<String>) {
            for e in std::fs::read_dir(pasta).into_iter().flatten().flatten() {
                let Ok(n) = e.file_name().into_string() else {
                    continue;
                };
                let Ok(t) = e.file_type() else { continue };
                if n.starts_with('.') {
                    continue;
                }
                if t.is_dir() && nivel < 8 {
                    ver(&e.path(), &format!("{antes}{n}/"), nivel + 1, l);
                } else if t.is_file() {
                    l.push(format!("{antes}{n}"));
                }
            }
        }
        let mut l = Vec::new();
        ver(&self.pasta_assets(), "", 0, &mut l);
        l.sort();
        l
    }

    /// Grava em `destino` o modelo com tudo o que ele usa: outros modelos, imagens, sons, fontes e scripts.
    pub fn exportar_modelo(&self, nome: &str, destino: &Path) -> R<()> {
        let assets = self.todos_os_assets();
        let nomes = self.listar_modelos();
        let mut modelos = Map::new();
        let mut arquivos = Map::new();
        let mut textos = vec![self.ler_modelo(nome)?];
        modelos.insert(nome.to_string(), textos[0].clone());
        let mut total = 0u64;
        // O que um modelo ou um script cita entre aspas pode citar mais coisas.
        while let Some(v) = textos.pop() {
            let t = match &v {
                Value::String(s) => s.clone(),
                v => v.to_string(),
            };
            let cita = |n: &str| t.contains(&format!("\"{n}\""));
            for a in assets.iter().filter(|a| cita(a)) {
                if arquivos.contains_key(a) {
                    continue;
                }
                let b = std::fs::read(self.pasta_assets().join(a))
                    .map_err(|e| format!("não foi possível ler {a}: {e}"))?;
                total += b.len() as u64;
                if total > MAX_ARQUIVO / 2 {
                    return Err("o modelo usa mais de 16 MB de arquivos".into());
                }
                if a.starts_with("scripts/") {
                    textos.push(Value::String(String::from_utf8_lossy(&b).into_owned()));
                }
                arquivos.insert(a.clone(), Value::String(para_base64(&b)));
            }
            for m in nomes.iter().filter(|m| cita(m)) {
                if !modelos.contains_key(m) {
                    let l = self.ler_modelo(m)?;
                    textos.push(l.clone());
                    modelos.insert(m.clone(), l);
                }
            }
        }
        let t = json!({"veyra_modelo": 1, "nome": nome, "modelos": modelos, "arquivos": arquivos});
        std::fs::write(destino, t.to_string())
            .map_err(|e| format!("não foi possível gravar {}: {e}", destino.display()))
    }

    /// Traz um modelo exportado. Nada do projeto é trocado: um arquivo diferente com o mesmo nome entra com outro nome,
    /// e um modelo que já existe também. Devolve o nome com que o modelo ficou.
    pub fn importar_modelo(&self, origem: &Path) -> R<String> {
        let tamanho = std::fs::metadata(origem)
            .map_err(|e| format!("não foi possível ler {}: {e}", origem.display()))?
            .len();
        if tamanho > MAX_ARQUIVO {
            return Err("o arquivo é grande demais para um modelo".into());
        }
        let t = std::fs::read_to_string(origem).map_err(|_| "isto não é um modelo da Veyra")?;
        let v: Value = serde_json::from_str(&t).map_err(|_| "isto não é um modelo da Veyra")?;
        if v["veyra_modelo"].as_u64() != Some(1) {
            return Err("isto não é um modelo da Veyra (ou é de uma versão mais nova)".into());
        }
        let principal = v["nome"].as_str().ok_or("modelo sem nome")?;
        let vazio = Map::new();
        let modelos = v["modelos"].as_object().ok_or("modelo vazio")?;
        let arquivos = v["arquivos"].as_object().unwrap_or(&vazio);
        // Confere tudo antes de gravar a primeira coisa.
        let mut dados: BTreeMap<String, Vec<u8>> = BTreeMap::new();
        for (a, b) in arquivos {
            conferir_caminho(a)?;
            let b = b.as_str().and_then(de_base64);
            dados.insert(a.clone(), b.ok_or_else(|| format!("{a} está estragado"))?);
        }
        let mut trocas: Vec<(String, String)> = Vec::new();
        let ja: BTreeSet<String> = self
            .todos_os_assets()
            .iter()
            .map(|a| a.to_lowercase())
            .collect();
        for (a, b) in &dados {
            let existe = ja.contains(&a.to_lowercase());
            let igual = std::fs::read(self.pasta_assets().join(a)).is_ok_and(|x| x == *b);
            if existe && !igual {
                let (base, ext) = a.rsplit_once('.').expect("conferido");
                let novo = (2..1000)
                    .map(|i| format!("{base}_{i}.{ext}"))
                    .find(|n| !ja.contains(&n.to_lowercase()) && !dados.contains_key(n))
                    .ok_or("há arquivos demais com o mesmo nome")?;
                trocas.push((a.clone(), novo));
            }
        }
        let meus: BTreeSet<String> = self
            .listar_modelos()
            .iter()
            .map(|n| n.to_lowercase())
            .collect();
        for n in modelos.keys() {
            self.caminho_modelo(n)?;
            if meus.contains(&n.to_lowercase()) {
                let novo = (2..1000)
                    .map(|i| format!("{n}_{i}"))
                    .find(|x| !meus.contains(&x.to_lowercase()) && !modelos.contains_key(x))
                    .ok_or("há modelos demais com o mesmo nome")?;
                trocas.push((n.clone(), novo));
            }
        }
        let trocar = |t: &str| {
            trocas.iter().fold(t.to_string(), |t, (de, para)| {
                t.replace(&format!("\"{de}\""), &format!("\"{para}\""))
            })
        };
        let nome_novo = |n: &str| {
            let t = trocas.iter().find(|(de, _)| de == n);
            t.map_or_else(|| n.to_string(), |(_, para)| para.clone())
        };
        let mut prontos = Vec::new();
        for (n, l) in modelos {
            // O nome do objeto não muda; só os caminhos e os modelos citados.
            let l: Value = serde_json::from_str(&trocar(&l.to_string()))
                .map_err(|e| format!("modelo \"{n}\": {e}"))?;
            prontos.push((nome_novo(n), como_lista(l)?));
        }
        if !modelos.contains_key(principal) {
            return Err("modelo vazio".into());
        }
        for (a, b) in dados {
            let destino = self.pasta_assets().join(nome_novo(&a));
            if destino.exists() {
                continue; // o mesmo arquivo já está no projeto
            }
            let b = if a.starts_with("scripts/") {
                let t = String::from_utf8(b).map_err(|_| format!("{a} não é um texto"))?;
                trocar(&t).into_bytes()
            } else {
                b
            };
            self.conferir_pasta(a.split('/').next().unwrap_or_default())?;
            let pasta = destino.parent().expect("dentro de assets");
            std::fs::create_dir_all(pasta)
                .and_then(|()| std::fs::write(&destino, b))
                .map_err(|e| format!("não foi possível gravar {}: {e}", destino.display()))?;
        }
        for (n, l) in prontos {
            self.gravar_modelo(&n, Value::Array(l), false)?;
        }
        Ok(nome_novo(principal))
    }
}

/// `sprites/a.png`: pasta conhecida, nomes comuns e a extensão certa. O arquivo pode vir de um desconhecido.
fn conferir_caminho(a: &str) -> R<()> {
    let ruim = || format!("o modelo traz um arquivo que não entra num jogo: {a}");
    let partes: Vec<&str> = a.split('/').collect();
    let ext = a.rsplit_once('.').map(|(_, e)| e).unwrap_or_default();
    let serve = match partes[0] {
        "sprites" => ext == "png",
        "sons" => matches!(ext, "wav" | "ogg"),
        "fontes" => matches!(ext, "ttf" | "otf"),
        "scripts" => matches!(ext, "luau" | "rhai"),
        _ => false,
    };
    let nomes = partes.len() >= 2
        && partes.len() <= 8
        && partes
            .iter()
            .all(|p| !p.starts_with('.') && nome_de_arquivo_valido(p).is_ok());
    if serve && nomes {
        Ok(())
    } else {
        Err(ruim())
    }
}

const LETRAS: &[u8; 64] = b"ABCDEFGHIJKLMNOPQRSTUVWXYZabcdefghijklmnopqrstuvwxyz0123456789+/";

fn para_base64(b: &[u8]) -> String {
    let mut s = String::with_capacity(b.len().div_ceil(3) * 4);
    for t in b.chunks(3) {
        let n = (0..3).fold(0u32, |n, i| n << 8 | u32::from(*t.get(i).unwrap_or(&0)));
        for i in 0..4 {
            s.push(if i <= t.len() {
                char::from(LETRAS[(n >> (18 - 6 * i) & 63) as usize])
            } else {
                '='
            });
        }
    }
    s
}

fn de_base64(s: &str) -> Option<Vec<u8>> {
    let s = s.trim_end_matches('=');
    let mut r = Vec::with_capacity(s.len() * 3 / 4);
    let (mut n, mut bits) = (0u32, 0);
    for c in s.bytes() {
        n = n << 6 | LETRAS.iter().position(|l| *l == c)? as u32;
        bits += 6;
        if bits >= 8 {
            bits -= 8;
            r.push((n >> bits) as u8);
            n &= (1 << bits) - 1;
        }
    }
    Some(r)
}
