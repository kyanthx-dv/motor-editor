//! Arquivos de `assets/`: ver quem usa, renomear (acertando quem usa) e apagar (para `.lixeira/`, nunca de vez).
use crate::{nome_de_arquivo_valido, Documento, Projeto};
use serde_json::Value;
use std::path::PathBuf;

type R<T> = Result<T, String>;

const LIXEIRA: &str = ".lixeira";

/// Troca o caminho em todo o JSON. Devolve se mudou.
pub fn trocar(v: &mut Value, de: &str, para: &str) -> bool {
    match v {
        Value::String(s) if s == de => {
            *s = para.to_string();
            true
        }
        // `count`: precisa passar por todos, não parar no primeiro.
        Value::Array(l) => {
            l.iter_mut()
                .filter_map(|x| trocar(x, de, para).then_some(()))
                .count()
                > 0
        }
        Value::Object(o) => {
            o.values_mut()
                .filter_map(|x| trocar(x, de, para).then_some(()))
                .count()
                > 0
        }
        _ => false,
    }
}

fn cita(v: &Value, rel: &str) -> bool {
    match v {
        Value::String(s) => s == rel,
        Value::Array(l) => l.iter().any(|x| cita(x, rel)),
        Value::Object(o) => o.values().any(|x| cita(x, rel)),
        _ => false,
    }
}

/// Tira o arquivo dos objetos e das listas da cena que não abririam sem ele.
pub fn soltar(v: &mut Value, rel: &str) -> bool {
    let e_dele = |c: Option<&Value>| c.is_some_and(|c| c["arquivo"].as_str() == Some(rel));
    let mut mudou = false;
    let lista = if v.is_array() {
        v.as_array_mut()
    } else {
        if let Some(e) = v.get_mut("estado") {
            if let Some(Value::Array(l)) = e.get_mut("scripts") {
                let n = l.len();
                l.retain(|x| x.as_str() != Some(rel));
                mudou |= l.len() != n;
            }
            // A imagem de fundo de uma camada: sai só ela.
            for c in e
                .get_mut("camadas")
                .and_then(Value::as_array_mut)
                .into_iter()
                .flatten()
            {
                if let Some(l) = c.get_mut("itens").and_then(Value::as_array_mut) {
                    let n = l.len();
                    l.retain(|i| i["arquivo"].as_str() != Some(rel));
                    mudou |= l.len() != n;
                }
            }
            if let Some(Value::Object(s)) = e.get_mut("sons") {
                let n = s.len();
                s.retain(|_, x| x.as_str() != Some(rel));
                mudou |= s.len() != n;
            }
        }
        v.get_mut("entidades").and_then(Value::as_array_mut)
    };
    for o in lista.into_iter().flatten().filter_map(Value::as_object_mut) {
        for c in ["Script", "Sprite"] {
            if e_dele(o.get(c)) {
                o.remove(c);
                mudou = true;
            }
        }
        if let Some(a) = o.get_mut("Aparencia").and_then(Value::as_object_mut) {
            if a.get("imagem").and_then(Value::as_str) == Some(rel) {
                a.remove("imagem");
                mudou = true;
            }
        }
    }
    mudou
}

impl Documento {
    /// O arquivo mudou de nome: acerta esta cena.
    pub fn trocar_arquivo(&mut self, de: &str, para: &str) -> R<()> {
        if trocar(self.raiz_mut(), de, para) {
            self.tocou();
        }
        Ok(())
    }

    /// O arquivo foi apagado: ninguém desta cena pode continuar precisando dele.
    pub fn soltar_arquivo(&mut self, rel: &str) -> R<()> {
        if soltar(self.raiz_mut(), rel) {
            self.tocou();
        }
        Ok(())
    }

    pub fn cita_arquivo(&self, rel: &str) -> bool {
        cita(self.json(), rel)
    }
}

impl Projeto {
    /// `sprites/a.png` de um arquivo que existe em `assets/`.
    fn arquivo(&self, rel: &str) -> R<PathBuf> {
        if !self.todos_os_assets().iter().any(|a| a == rel) {
            return Err(format!("não existe o arquivo {rel}"));
        }
        Ok(self.pasta_assets().join(rel))
    }

    /// Cenas e modelos (o caminho e o JSON). Um arquivo estragado fica de fora.
    fn jsons(&self, menos: Option<&str>) -> R<Vec<(String, PathBuf, Value)>> {
        let mut l = Vec::new();
        for n in self.listar_cenas()? {
            if Some(n.as_str()) != menos {
                l.push((format!("cena {n}"), self.caminho_cena(&n)));
            }
        }
        for n in self.listar_modelos() {
            let p = self.raiz().join("modelos").join(format!("{n}.json"));
            l.push((format!("modelo {n}"), p));
        }
        Ok(l.into_iter()
            .filter_map(|(n, p)| {
                let v = serde_json::from_str(&std::fs::read_to_string(&p).ok()?).ok()?;
                Some((n, p, v))
            })
            .collect())
    }

    /// Onde o arquivo aparece, menos na cena `aberta` (que está na memória).
    pub fn quem_usa(&self, rel: &str, aberta: Option<&str>) -> R<Vec<String>> {
        let mut r: Vec<String> = self
            .jsons(aberta)?
            .into_iter()
            .filter(|(_, _, v)| cita(v, rel))
            .map(|(n, _, _)| n)
            .collect();
        for n in self.listar_scripts()? {
            let t = self.ler_script(&n).unwrap_or_default();
            if format!("scripts/{n}") != rel
                && (t.contains(&format!("\"{rel}\"")) || t.contains(&format!("'{rel}'")))
            {
                r.push(format!("script {n}"));
            }
        }
        Ok(r)
    }

    fn em_todos(&self, aberta: Option<&str>, f: impl Fn(&mut Value) -> bool) -> R<()> {
        for (_, p, mut v) in self.jsons(aberta)? {
            if f(&mut v) {
                let t = serde_json::to_string_pretty(&v).map_err(|e| e.to_string())?;
                crate::projeto::escrever_atomico(&p, &t)?;
            }
        }
        Ok(())
    }

    /// Troca o nome (a pasta e a extensão ficam) e acerta quem usa. Devolve o caminho novo.
    pub fn renomear_arquivo(&self, rel: &str, nome: &str, aberta: Option<&str>) -> R<String> {
        let de = self.arquivo(rel)?;
        let ext = rel.rsplit_once('.').map(|(_, e)| e).unwrap_or_default();
        let nome = nome.trim();
        let nome = nome.strip_suffix(&format!(".{ext}")).unwrap_or(nome);
        let nome = format!("{nome}.{ext}");
        nome_de_arquivo_valido(&nome).map_err(|e| format!("nome inválido: {e}"))?;
        let novo = match rel.rsplit_once('/') {
            Some((pasta, _)) => format!("{pasta}/{nome}"),
            None => nome,
        };
        if novo == rel {
            return Ok(novo);
        }
        let igual = novo.to_lowercase();
        if self
            .todos_os_assets()
            .iter()
            .any(|a| a != rel && a.to_lowercase() == igual)
        {
            return Err(format!("já existe {novo}"));
        }
        std::fs::rename(&de, self.pasta_assets().join(&novo))
            .map_err(|e| format!("não foi possível renomear {rel}: {e}"))?;
        for n in self.listar_scripts()? {
            let t = self.ler_script(&n)?;
            let t2 = t
                .replace(&format!("\"{rel}\""), &format!("\"{novo}\""))
                .replace(&format!("'{rel}'"), &format!("'{novo}'"));
            if t2 != t {
                self.gravar_script(&n, &t2)?;
            }
        }
        self.em_todos(aberta, |v| trocar(v, rel, &novo))?;
        Ok(novo)
    }

    /// Move para `.lixeira/` (dá para buscar de volta à mão) e solta quem dependia dele.
    pub fn excluir_arquivo(&self, rel: &str, aberta: Option<&str>) -> R<()> {
        let de = self.arquivo(rel)?;
        let lixo = self.raiz().join(LIXEIRA);
        std::fs::create_dir_all(&lixo)
            .map_err(|e| format!("não foi possível criar {LIXEIRA}: {e}"))?;
        let nome = rel.replace('/', "-");
        let destino = (1..10_000)
            .map(|i| lixo.join(format!("{i}-{nome}")))
            .find(|p| !p.exists())
            .ok_or("a lixeira do projeto está cheia")?;
        std::fs::rename(&de, destino).map_err(|e| format!("não foi possível apagar {rel}: {e}"))?;
        self.em_todos(aberta, |v| soltar(v, rel))
    }
}
