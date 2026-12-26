use serde_json::{json, Map, Value};
use std::collections::BTreeMap;
use std::path::Path;

/// Quem decide se o JSON respeita o contrato. O editor não reimplementa essas regras.
pub trait ValidadorContrato {
    /// `Ok(())` se a cena (`{ formato, estado, entidades }`) é aceita; senão, uma mensagem legível.
    fn validar(&self, cena: &Value) -> Result<(), String>;
}

/// Visão de leitura de uma entidade com `Transform` (o que a interface precisa mostrar).
///
/// **Convenção de posição (a do runtime e do player):** `x`/`y` são o CENTRO do retângulo, não o canto. O retângulo
/// desenhado vai de `(x - w/2, y - h/2)` a `(x + w/2, y + h/2)`; ver [`Vista::retangulo`].
#[derive(Debug, Clone, PartialEq)]
pub struct Vista {
    pub id: u64,
    pub nome: String,
    pub x: f64,
    pub y: f64,
    pub w: u32,
    pub h: u32,
    pub cor: [u8; 3],
    pub vx: f64,
    pub vy: f64,
    /// Ponto da imagem que fica em `(x, y)`, de 0 a 1. `(0.5, 0.5)` (o padrão, e o do `Retangulo`) é o centro.
    pub origem: (f64, f64),
}

impl Vista {
    /// Retângulo de desenho `(esquerda, topo, largura, altura)`; a posição é o ponto de `origem` (o centro, por padrão).
    /// A rotação não entra: é a caixa de seleção sem girar.
    pub fn retangulo(&self) -> (f64, f64, f64, f64) {
        let (w, h) = (self.w as f64, self.h as f64);
        (self.x - w * self.origem.0, self.y - h * self.origem.1, w, h)
    }
}

/// Dados do componente `Sprite` (contrato Sprite v1) e a escala do `Transform`.
#[derive(Debug, Clone, PartialEq)]
pub struct InfoSprite {
    pub arquivo: String,
    pub origem: (f64, f64),
    pub flip_x: bool,
    pub flip_y: bool,
    pub escala: f64,
    /// Tamanho de um quadro (folha de sprites animada); `None` = a imagem inteira.
    pub quadro: Option<(u32, u32)>,
}

/// Componentes que a interface edita campo a campo: o modo avançado (JSON) não mexe neles.
const COMPONENTES_DA_INTERFACE: [&str; 7] = [
    "id",
    "nome",
    "Transform",
    "Velocity",
    "Retangulo",
    "Sprite",
    "Pai",
];

/// Nome de componente ou de chave de `estado`: começa com letra, só letras/dígitos/`_`, até 40 caracteres.
fn nome_json_valido(nome: &str) -> R<()> {
    let ok = !nome.is_empty()
        && nome.len() <= 40
        && nome.chars().next().is_some_and(|c| c.is_ascii_alphabetic())
        && nome.chars().all(|c| c.is_ascii_alphanumeric() || c == '_');
    if ok {
        Ok(())
    } else {
        Err("o nome precisa começar com letra e ter só letras, números e _ (até 40)".into())
    }
}

const ESCALA_MAX: f64 = 100.0;

const LADO_PADRAO: u32 = 20;
const LADO_MAX: u32 = 10_000;
const COR_PADRAO: [u8; 3] = [64, 196, 255];
const NOME_MAX: usize = 64;

/// A cena em edição. `alterado` diz se o conteúdo atual DIFERE do último salvo/aberto: editar e voltar ao mesmo valor,
/// ou fazer uma edição que não muda nada, deixa a cena como "não alterada". Falha ao salvar não limpa o estado.
pub struct Documento {
    raiz: Value,
    /// Conteúdo no último salvamento (ou abertura), para comparar.
    salvo: Value,
    alterado: bool,
    /// Dimensões (largura, altura) em pixels dos PNGs usados por `Sprite.arquivo`. Quem abre a cena (que conhece o
    /// projeto) registra; o documento só usa para calcular a caixa de seleção. Não faz parte do arquivo.
    dims: BTreeMap<String, (u32, u32)>,
}

/// Igualdade de conteúdo: números comparam por valor (100 e 100.0 são o mesmo), o resto estruturalmente.
fn semelhante(a: &Value, b: &Value) -> bool {
    match (a, b) {
        (Value::Number(x), Value::Number(y)) => x.as_f64() == y.as_f64(),
        (Value::Object(x), Value::Object(y)) => {
            x.len() == y.len()
                && x.iter()
                    .all(|(k, v)| y.get(k).is_some_and(|w| semelhante(v, w)))
        }
        (Value::Array(x), Value::Array(y)) => {
            x.len() == y.len() && x.iter().zip(y).all(|(p, q)| semelhante(p, q))
        }
        _ => a == b,
    }
}

type R<T> = Result<T, String>;

impl Documento {
    /// Cena vazia no formato atual.
    pub fn novo() -> Self {
        let raiz = json!({ "formato": 1, "estado": {}, "entidades": [] });
        Self {
            salvo: raiz.clone(),
            raiz,
            alterado: false,
            dims: BTreeMap::new(),
        }
    }

    /// Cena nova de um projeto: vazia e sem controles de toque automáticos (o dev coloca os que quiser).
    pub fn cena_de_jogo() -> Self {
        let mut d = Self::novo();
        d.raiz["estado"]["controles"] = json!([]);
        d.salvo = d.raiz.clone();
        d
    }

    /// Lê um `cena.json`. Só confere a estrutura mínima para poder editar; o contrato é do `ValidadorContrato`.
    pub fn de_texto(texto: &str) -> R<Self> {
        let raiz: Value = serde_json::from_str(texto).map_err(|e| {
            format!(
                "JSON inválido na linha {}, coluna {} ({e})",
                e.line(),
                e.column()
            )
        })?;
        match raiz.get("entidades") {
            Some(Value::Array(l)) if l.iter().all(Value::is_object) && raiz.is_object() => {}
            _ => {
                return Err(
                    "a raiz precisa ser um objeto com \"entidades\": lista de objetos".into(),
                )
            }
        }
        Ok(Self {
            salvo: raiz.clone(),
            raiz,
            alterado: false,
            dims: BTreeMap::new(),
        })
    }

    pub fn abrir(caminho: &Path) -> R<Self> {
        let t = std::fs::read_to_string(caminho)
            .map_err(|e| format!("não foi possível ler {}: {e}", caminho.display()))?;
        Self::de_texto(&t).map_err(|e| format!("{}: {e}", caminho.display()))
    }

    /// JSON com 2 espaços de indentação e quebra de linha final.
    pub fn para_texto(&self) -> String {
        let mut t = serde_json::to_string_pretty(&self.raiz).expect("Value sempre serializa");
        t.push('\n');
        t
    }

    /// Grava de forma segura (arquivo temporário e troca), para nunca deixar um `cena.json` pela metade.
    pub fn salvar(&mut self, caminho: &Path) -> R<()> {
        let tmp = caminho.with_extension("json.tmp");
        std::fs::write(&tmp, self.para_texto())
            .map_err(|e| format!("não foi possível gravar {}: {e}", tmp.display()))?;
        std::fs::rename(&tmp, caminho).map_err(|e| {
            let _ = std::fs::remove_file(&tmp);
            format!("não foi possível gravar {}: {e}", caminho.display())
        })?;
        self.salvo = self.raiz.clone();
        self.alterado = false;
        Ok(())
    }

    /// Recalcula `alterado` depois de uma edição que deu certo.
    pub(crate) fn tocou(&mut self) {
        self.alterado = !semelhante(&self.raiz, &self.salvo);
    }

    pub fn alterado(&self) -> bool {
        self.alterado
    }

    pub fn json(&self) -> &Value {
        &self.raiz
    }

    /// Compara o conteúdo ignorando diferenças de representação numérica, como `5` e `5.0`.
    pub fn mesmo_conteudo(&self, outro: &Value) -> bool {
        semelhante(&self.raiz, outro)
    }

    /// Substitui o conteúdo em memória por um snapshot já validado estruturalmente.
    /// O baseline salvo não é alterado: undo/redo deve continuar refletindo se o conteúdo
    /// atual difere do último salvamento.
    pub fn restaurar_json(&mut self, raiz: Value) -> R<()> {
        match raiz.get("entidades") {
            Some(Value::Array(l)) if l.iter().all(Value::is_object) && raiz.is_object() => {}
            _ => return Err("o snapshot precisa ter \"entidades\": lista de objetos".into()),
        }
        self.raiz = raiz;
        self.tocou();
        Ok(())
    }

    pub fn validar(&self, v: &dyn ValidadorContrato) -> R<()> {
        v.validar(&self.raiz)
    }

    /// Valida e só então escreve `<pasta>/cena.json` e `<pasta>/assets/` (vazia, com `.gitkeep`).
    pub fn exportar(&self, pasta: &Path, v: &dyn ValidadorContrato) -> R<()> {
        self.validar(v)?;
        let assets = pasta.join("assets");
        std::fs::create_dir_all(&assets)
            .map_err(|e| format!("não foi possível criar {}: {e}", assets.display()))?;
        let keep = assets.join(".gitkeep");
        if !keep.exists() {
            std::fs::write(&keep, "")
                .map_err(|e| format!("não foi possível criar {}: {e}", keep.display()))?;
        }
        let cena = pasta.join("cena.json");
        std::fs::write(&cena, self.para_texto())
            .map_err(|e| format!("não foi possível gravar {}: {e}", cena.display()))
    }

    // ---- leitura ----

    pub(crate) fn ents(&self) -> &Vec<Value> {
        self.raiz["entidades"]
            .as_array()
            .expect("conferido na abertura")
    }

    pub(crate) fn raiz_mut(&mut self) -> &mut Value {
        &mut self.raiz
    }

    pub(crate) fn ents_mut(&mut self) -> &mut Vec<Value> {
        self.raiz["entidades"]
            .as_array_mut()
            .expect("conferido na abertura")
    }

    pub(crate) fn id_de(e: &Value) -> Option<u64> {
        e.get("id").and_then(Value::as_u64)
    }

    fn pai_de(e: &Value) -> Option<u64> {
        e.get("Pai")
            .and_then(|p| p.get("id"))
            .and_then(Value::as_u64)
    }

    pub fn len(&self) -> usize {
        self.ents().len()
    }

    pub fn is_empty(&self) -> bool {
        self.ents().is_empty()
    }

    /// Entidades com `Transform`, na ordem do arquivo (a ordem é a de desenho).
    pub fn lista(&self) -> Vec<Vista> {
        self.ents()
            .iter()
            .filter_map(|e| vista_de(e, &self.dims))
            .collect()
    }

    pub fn vista(&self, id: u64) -> Option<Vista> {
        self.ents()
            .iter()
            .find(|e| Self::id_de(e) == Some(id))
            .and_then(|e| vista_de(e, &self.dims))
    }

    // ---- edição ----

    fn ent_mut(&mut self, id: u64) -> R<&mut Map<String, Value>> {
        self.ents_mut()
            .iter_mut()
            .find(|e| Self::id_de(e) == Some(id))
            .and_then(Value::as_object_mut)
            .ok_or_else(|| format!("entidade {id} não existe"))
    }

    pub(crate) fn proximo_id(&self) -> u64 {
        self.ents()
            .iter()
            .filter_map(Self::id_de)
            .max()
            .map_or(1, |m| m + 1)
    }

    /// Cria um retângulo (20x20, azul) com o CENTRO em `(x, y)` e devolve o id novo (maior id + 1).
    pub fn criar_retangulo(&mut self, nome: &str, x: f64, y: f64) -> R<u64> {
        nome_valido(nome)?;
        finito("x", x)?;
        finito("y", y)?;
        let id = self.proximo_id();
        self.ents_mut().push(json!({
            "id": id,
            "nome": nome,
            "Transform": { "x": x, "y": y },
            "Retangulo": { "w": LADO_PADRAO, "h": LADO_PADRAO, "cor": COR_PADRAO },
        }));
        self.tocou();
        Ok(id)
    }

    /// Cria uma entidade só com `Transform` em `(0, 0)` e o componente `Tiles` dado: um mapa não tem retângulo
    /// (ele apareceria no jogo). Devolve o id novo.
    pub fn criar_mapa(&mut self, tiles: Value) -> R<u64> {
        if !tiles.is_object() {
            return Err("Tiles precisa ser um objeto".into());
        }
        let id = self.proximo_id();
        self.ents_mut().push(json!({
            "id": id,
            "nome": "mapa",
            "Transform": { "x": 0, "y": 0 },
            "Tiles": tiles,
        }));
        self.tocou();
        Ok(id)
    }

    /// Apaga a entidade e, em cascata, as que dependem dela (`Pai.id`). Devolve os ids apagados.
    pub fn apagar(&mut self, id: u64) -> R<Vec<u64>> {
        if !self.ents().iter().any(|e| Self::id_de(e) == Some(id)) {
            return Err(format!("entidade {id} não existe"));
        }
        let apagar = self.com_descendentes(id);
        self.ents_mut()
            .retain(|e| !Self::id_de(e).is_some_and(|i| apagar.contains(&i)));
        self.tocou();
        Ok(apagar)
    }

    /// `Pai` da entidade: `None` se é raiz. Erro se a entidade não existe.
    pub fn pai(&self, id: u64) -> R<Option<u64>> {
        self.ents()
            .iter()
            .find(|e| Self::id_de(e) == Some(id))
            .map(Self::pai_de)
            .ok_or_else(|| format!("entidade {id} não existe"))
    }

    fn posicao(&self, id: u64) -> R<(f64, f64)> {
        let e = self
            .ents()
            .iter()
            .find(|e| Self::id_de(e) == Some(id))
            .ok_or_else(|| format!("entidade {id} não existe"))?;
        match e.get("Transform").and_then(Value::as_object) {
            Some(t) => Ok((num(t, "x"), num(t, "y"))),
            None => Err(format!("a entidade {id} não tem Transform")),
        }
    }

    /// Muda o Pai de `id` (`None` = vira raiz) SEM mexer na posição visual: o `Transform` fica como está e o offset
    /// `Pai.dx/dy` é recalculado para que `pai + offset` continue caindo no mesmo lugar (com `Pai.girar`, o offset
    /// é a rotação inversa do `rot` do pai). Campos desconhecidos do `Pai` antigo são preservados. Os descendentes de
    /// `id` não mudam (seus offsets são relativos a `id`, que não se move). Recusa: entidade inexistente ou sem
    /// `Transform`, pai inexistente ou sem `Transform`, ser pai de si mesma e ciclo (pai que é descendente de `id`).
    pub fn definir_pai(&mut self, id: u64, pai: Option<u64>) -> R<()> {
        let (ex, ey) = self.posicao(id)?;
        let atual = self.pai(id)?;
        let novo = match pai {
            None => None,
            Some(p) => {
                if p == id {
                    return Err(format!("a entidade {id} não pode ser pai de si mesma"));
                }
                let (px, py) = self.posicao(p).map_err(|e| format!("pai inválido: {e}"))?;
                if self.com_descendentes(id).contains(&p) {
                    return Err(format!(
                        "ciclo: a entidade {p} é descendente de {id} e não pode ser o pai dela"
                    ));
                }
                let prot = self
                    .ents()
                    .iter()
                    .find(|e| Self::id_de(e) == Some(p))
                    .and_then(|e| e.get("Transform"))
                    .and_then(|t| t.get("rot"))
                    .and_then(Value::as_f64)
                    .unwrap_or(0.0);
                Some((p, px, py, prot))
            }
        };
        // Só depois de validar o pai pedido: repetir um `Pai.id` que não existe (ou sem `Transform`) também é recusado.
        if atual == pai {
            return Ok(());
        }
        let e = self.ent_mut(id)?;
        match novo {
            None => {
                e.remove("Pai");
            }
            Some((p, px, py, prot)) => {
                let mut pai_obj = match e.get("Pai") {
                    Some(Value::Object(m)) => m.clone(),
                    _ => Map::new(),
                };
                let (wx, wy) = (ex - px, ey - py);
                let girar = matches!(pai_obj.get("girar"), Some(Value::Bool(true)));
                let (lx, ly) = if girar {
                    let (c, sn) = (prot.cos(), prot.sin());
                    (wx * c + wy * sn, -wx * sn + wy * c)
                } else {
                    (wx, wy)
                };
                pai_obj.insert("id".into(), json!(p));
                pai_obj.insert("dx".into(), json!(lx));
                pai_obj.insert("dy".into(), json!(ly));
                e.insert("Pai".into(), Value::Object(pai_obj));
            }
        }
        self.tocou();
        Ok(())
    }

    /// Duplica uma entidade RAIZ e todos os seus descendentes, deslocando a cópia por `(dx, dy)`.
    ///
    /// Preserva os campos que o editor não conhece. IDs e referências `Pai` internas são remapeados para os novos
    /// IDs. Para uma entidade que tem Pai, use `duplicar_como_irmao`.
    pub fn duplicar(&mut self, id: u64, dx: f64, dy: f64) -> R<u64> {
        if self.pai(id)?.is_some() {
            return Err(format!(
                "a entidade {id} tem Pai: use duplicar como irmão, ou selecione o pai para duplicar a hierarquia"
            ));
        }
        self.copiar_subarvore(id, dx, dy)
    }

    /// Duplica uma entidade que TEM Pai como irmã dela: a cópia mantém o mesmo `Pai.id` (o pai não é duplicado nem
    /// mexido; `Pai.dx/dy` ganham o deslocamento, pois o runtime posiciona o filho por esse offset); os descendentes da entidade também são copiados, ligados à cópia, e tudo é deslocado por `(dx, dy)`.
    /// Recusa uma entidade raiz (use `duplicar`).
    pub fn duplicar_como_irmao(&mut self, id: u64, dx: f64, dy: f64) -> R<u64> {
        if self.pai(id)?.is_none() {
            return Err(format!(
                "a entidade {id} é raiz (não tem Pai): use duplicar"
            ));
        }
        self.copiar_subarvore(id, dx, dy)
    }

    /// Copia `id` e seus descendentes. O `Pai` da raiz copiada fica como estava (se não houver, continua sem);
    /// os dos descendentes apontam para as cópias.
    fn copiar_subarvore(&mut self, id: u64, dx: f64, dy: f64) -> R<u64> {
        finito("dx", dx)?;
        finito("dy", dy)?;
        self.pai(id)?;
        let ids = self.com_descendentes(id);
        // Tudo é montado fora do documento: ids novos consecutivos a partir do maior id atual e só no fim as
        // cópias entram (`extend`). Um erro no meio não deixa nada pela metade.
        let base = self.proximo_id();
        let remap: std::collections::BTreeMap<u64, u64> = ids
            .iter()
            .enumerate()
            .map(|(i, antigo)| (*antigo, base + i as u64))
            .collect();
        let mut novos = Vec::with_capacity(ids.len());
        for antigo in &ids {
            let origem = self
                .ents()
                .iter()
                .find(|e| Self::id_de(e) == Some(*antigo))
                .ok_or_else(|| format!("entidade {antigo} desapareceu durante a duplicação"))?;
            let mut copia = origem
                .as_object()
                .cloned()
                .ok_or_else(|| format!("entidade {antigo} não é um objeto"))?;
            copia.insert("id".into(), json!(remap[antigo]));
            if let Some(novo_pai) = Self::pai_de(origem).and_then(|pai| remap.get(&pai)) {
                if let Some(Value::Object(p)) = copia.get_mut("Pai") {
                    p.insert("id".into(), json!(novo_pai));
                }
            }
            if let Some(Value::Object(t)) = copia.get_mut("Transform") {
                let x = num(t, "x");
                let y = num(t, "y");
                t.insert("x".into(), json!(x + dx));
                t.insert("y".into(), json!(y + dy));
            }
            // A raiz copiada que tem Pai: o runtime recalcula a posição como pai + (Pai.dx, Pai.dy) a cada passo, então
            // o deslocamento também precisa entrar no offset (senão a cópia voltaria para cima do original).
            // Com `Pai.girar`, o offset é rotacionado pelo `rot` do pai: aplica-se a rotação inversa ao deslocamento.
            if *antigo == id {
                if let Some(pai_id) = Self::pai_de(origem) {
                    let prot = self
                        .ents()
                        .iter()
                        .find(|e| Self::id_de(e) == Some(pai_id))
                        .and_then(|p| p.get("Transform"))
                        .and_then(|t| t.get("rot"))
                        .and_then(Value::as_f64)
                        .unwrap_or(0.0);
                    if let Some(Value::Object(p)) = copia.get_mut("Pai") {
                        let girar = matches!(p.get("girar"), Some(Value::Bool(true)));
                        let (lx, ly) = if girar {
                            let (c, sn) = (prot.cos(), prot.sin());
                            (dx * c + dy * sn, -dx * sn + dy * c)
                        } else {
                            (dx, dy)
                        };
                        let (ox, oy) = (num(p, "dx"), num(p, "dy"));
                        p.insert("dx".into(), json!(ox + lx));
                        p.insert("dy".into(), json!(oy + ly));
                    }
                }
            }
            novos.push(Value::Object(copia));
        }
        self.ents_mut().extend(novos);
        self.tocou();
        Ok(*remap.get(&id).expect("raiz duplicada"))
    }

    pub(crate) fn com_descendentes(&self, id: u64) -> Vec<u64> {
        let mut r = vec![id];
        let mut i = 0;
        while i < r.len() {
            let atual = r[i];
            for e in self.ents() {
                if let (Some(f), Some(p)) = (Self::id_de(e), Self::pai_de(e)) {
                    if p == atual && !r.contains(&f) {
                        r.push(f);
                    }
                }
            }
            i += 1;
        }
        r
    }

    /// Move a entidade para `(x, y)`; os dependentes (`Pai`) andam o mesmo deslocamento, para o arquivo continuar coerente.
    /// Num filho muda também `Pai.dx/dy`, que é de onde o runtime tira a posição dele a cada passo.
    pub fn mover(&mut self, id: u64, x: f64, y: f64) -> R<()> {
        finito("x", x)?;
        finito("y", y)?;
        // Onde está o pai e quanto está girado (se `Pai.girar`); um pai que já não existe não conta.
        let do_pai = match self.pai(id)? {
            Some(p) => self.posicao(p).ok().map(|(px, py)| (px, py, self.giro(p))),
            None => None,
        };
        let (ox, oy) = {
            let e = self.ent_mut(id)?;
            let t = e
                .get("Transform")
                .and_then(Value::as_object)
                .ok_or_else(|| format!("a entidade {id} não tem Transform"))?;
            (num(t, "x"), num(t, "y"))
        };
        if let Some((px, py, rot)) = do_pai {
            if let Some(Value::Object(p)) = self.ent_mut(id)?.get_mut("Pai") {
                let (wx, wy) = (x - px, y - py);
                let girar = matches!(p.get("girar"), Some(Value::Bool(true)));
                let (c, s) = if girar {
                    (rot.cos(), rot.sin())
                } else {
                    (1.0, 0.0)
                };
                p.insert("dx".into(), json!(wx * c + wy * s));
                p.insert("dy".into(), json!(-wx * s + wy * c));
            }
        }
        let (dx, dy) = (x - ox, y - oy);
        for d in self.com_descendentes(id) {
            let e = self.ent_mut(d)?;
            if let Some(Value::Object(t)) = e.get_mut("Transform") {
                let (nx, ny) = if d == id {
                    (x, y)
                } else {
                    (num(t, "x") + dx, num(t, "y") + dy)
                };
                t.insert("x".into(), json!(nx));
                t.insert("y".into(), json!(ny));
            }
        }
        self.tocou();
        Ok(())
    }

    fn giro(&self, id: u64) -> f64 {
        self.ents()
            .iter()
            .find(|e| Self::id_de(e) == Some(id))
            .and_then(|e| e["Transform"]["rot"].as_f64())
            .unwrap_or(0.0)
    }

    pub fn definir_nome(&mut self, id: u64, nome: &str) -> R<()> {
        nome_valido(nome)?;
        self.ent_mut(id)?.insert("nome".into(), json!(nome));
        self.tocou();
        Ok(())
    }

    pub fn definir_cor(&mut self, id: u64, cor: [u8; 3]) -> R<()> {
        self.retangulo_mut(id)?.insert("cor".into(), json!(cor));
        self.tocou();
        Ok(())
    }

    pub fn definir_tamanho(&mut self, id: u64, w: u32, h: u32) -> R<()> {
        for (k, v) in [("w", w), ("h", h)] {
            if !(1..=LADO_MAX).contains(&v) {
                return Err(format!("{k} precisa ser um inteiro de 1 a {LADO_MAX}"));
            }
        }
        let r = self.retangulo_mut(id)?;
        r.insert("w".into(), json!(w));
        r.insert("h".into(), json!(h));
        self.tocou();
        Ok(())
    }

    /// Define `Velocity` (cria o componente se não existir).
    pub fn definir_velocidade(&mut self, id: u64, vx: f64, vy: f64) -> R<()> {
        finito("vx", vx)?;
        finito("vy", vy)?;
        let e = self.ent_mut(id)?;
        e.insert("Velocity".into(), json!({ "vx": vx, "vy": vy }));
        self.tocou();
        Ok(())
    }

    // ---- sprites (contrato Sprite v1) ----

    /// Registra as dimensões de um PNG (usadas só para a caixa de seleção; não alteram o documento).
    pub fn registrar_dimensoes(&mut self, arquivo: &str, largura: u32, altura: u32) {
        if largura > 0 && altura > 0 {
            self.dims.insert(arquivo.to_string(), (largura, altura));
        }
    }

    /// Caminhos distintos de `Sprite.arquivo` usados na cena, na ordem em que aparecem.
    pub fn sprites_usados(&self) -> Vec<String> {
        let mut v: Vec<String> = Vec::new();
        for e in self.ents() {
            if let Some(a) = e
                .get("Sprite")
                .or_else(|| e.get("Prop"))
                .and_then(|s| s.get("arquivo"))
                .and_then(Value::as_str)
            {
                if !v.iter().any(|x| x == a) {
                    v.push(a.to_string());
                }
            }
        }
        v
    }

    /// Dados do `Sprite` da entidade, com os padrões do contrato (origem centro, flips falsos, escala 1).
    pub fn sprite(&self, id: u64) -> Option<InfoSprite> {
        let e = self.ents().iter().find(|e| Self::id_de(e) == Some(id))?;
        info_sprite(e)
    }

    /// Dá um `Sprite` à entidade (precisa de `Transform`). Se já tem, troca só o `arquivo` e preserva origem, flips e
    /// campos desconhecidos. O `Retangulo`, se existir, fica no arquivo (o sprite tem prioridade ao desenhar).
    /// `largura`/`altura` são as do PNG, lidas por quem conhece o projeto.
    pub fn definir_sprite(&mut self, id: u64, arquivo: &str, largura: u32, altura: u32) -> R<()> {
        crate::validar_caminho(arquivo)?;
        if largura == 0 || altura == 0 {
            return Err("as dimensões do sprite precisam ser maiores que zero".into());
        }
        let e = self.ent_mut(id)?;
        if !e.contains_key("Transform") {
            return Err(format!("a entidade {id} não tem Transform"));
        }
        match e.get_mut("Sprite") {
            Some(Value::Object(s)) => {
                s.insert("arquivo".into(), json!(arquivo));
            }
            Some(_) => return Err(format!("entidade {id}: Sprite precisa ser um objeto")),
            None => {
                e.insert(
                    "Sprite".into(),
                    json!({
                        "arquivo": arquivo,
                        "origem": { "x": 0.5, "y": 0.5 },
                        "flip_x": false,
                        "flip_y": false,
                    }),
                );
            }
        }
        self.dims.insert(arquivo.to_string(), (largura, altura));
        self.tocou();
        Ok(())
    }

    /// Tira o `Sprite` (o `Retangulo`, se havia, volta a ser o visual).
    pub fn remover_sprite(&mut self, id: u64) -> R<()> {
        let e = self.ent_mut(id)?;
        if e.remove("Sprite").is_none() {
            return Err(format!("a entidade {id} não tem Sprite"));
        }
        self.tocou();
        Ok(())
    }

    fn sprite_mut(&mut self, id: u64) -> R<&mut Map<String, Value>> {
        let e = self.ent_mut(id)?;
        match e.get_mut("Sprite") {
            Some(Value::Object(s)) => Ok(s),
            Some(_) => Err(format!("entidade {id}: Sprite precisa ser um objeto")),
            None => Err(format!("a entidade {id} não tem Sprite")),
        }
    }

    /// Origem normalizada (0 a 1 em cada eixo). Preserva campos desconhecidos de `origem`.
    pub fn definir_sprite_origem(&mut self, id: u64, x: f64, y: f64) -> R<()> {
        finito("origem x", x)?;
        finito("origem y", y)?;
        if !(0.0..=1.0).contains(&x) || !(0.0..=1.0).contains(&y) {
            return Err("a origem precisa estar entre 0 e 1".into());
        }
        let s = self.sprite_mut(id)?;
        let o = s
            .entry("origem")
            .or_insert_with(|| json!({ "x": 0.5, "y": 0.5 }));
        let o = o
            .as_object_mut()
            .ok_or_else(|| format!("entidade {id}: Sprite.origem precisa ser um objeto"))?;
        o.insert("x".into(), json!(x));
        o.insert("y".into(), json!(y));
        self.tocou();
        Ok(())
    }

    /// Tamanho de um quadro da folha de sprites (`Sprite.quadro`), de 1 a 4096; `None` tira o campo.
    pub fn definir_sprite_quadro(&mut self, id: u64, quadro: Option<(u32, u32)>) -> R<()> {
        if let Some((w, h)) = quadro {
            if !(1..=4096).contains(&w) || !(1..=4096).contains(&h) {
                return Err("o quadro precisa ter lados de 1 a 4096".into());
            }
        }
        let s = self.sprite_mut(id)?;
        match quadro {
            Some((w, h)) => {
                s.insert("quadro".into(), json!({ "w": w, "h": h }));
            }
            None => {
                s.remove("quadro");
            }
        }
        self.tocou();
        Ok(())
    }

    // ---- modo avançado: componentes e estado em JSON ----

    /// Componentes que a interface não edita campo a campo (`Body`, `Controller`, `Etiquetas`, `Animacao`, `Script`...),
    /// como um objeto JSON `{ nome: valor }`.
    pub fn componentes_avancados(&self, id: u64) -> R<Value> {
        let e = self
            .ents()
            .iter()
            .find(|e| Self::id_de(e) == Some(id))
            .and_then(Value::as_object)
            .ok_or_else(|| format!("entidade {id} não existe"))?;
        let m: Map<String, Value> = e
            .iter()
            .filter(|(k, _)| !COMPONENTES_DA_INTERFACE.contains(&k.as_str()))
            .map(|(k, v)| (k.clone(), v.clone()))
            .collect();
        Ok(Value::Object(m))
    }

    fn nome_de_componente_avancado(nome: &str) -> R<()> {
        nome_json_valido(nome)?;
        if COMPONENTES_DA_INTERFACE.contains(&nome) {
            return Err(format!(
                "\"{nome}\" é editado pelo painel da entidade, não pelo modo avançado"
            ));
        }
        Ok(())
    }

    /// Cria ou troca um componente pelo JSON dado (o contrato é conferido pelo runtime ao validar ou exportar).
    pub fn definir_componente(&mut self, id: u64, nome: &str, valor: Value) -> R<()> {
        Self::nome_de_componente_avancado(nome)?;
        let e = self.ent_mut(id)?;
        e.insert(nome.to_string(), valor);
        self.tocou();
        Ok(())
    }

    pub fn remover_componente(&mut self, id: u64, nome: &str) -> R<()> {
        Self::nome_de_componente_avancado(nome)?;
        let e = self.ent_mut(id)?;
        if e.remove(nome).is_none() {
            return Err(format!("a entidade {id} não tem {nome}"));
        }
        self.tocou();
        Ok(())
    }

    /// `estado` da cena (variáveis, câmera, regras, HUD, sons...), como JSON.
    pub fn estado_json(&self) -> Value {
        self.raiz
            .get("estado")
            .cloned()
            .unwrap_or_else(|| json!({}))
    }

    /// Troca uma chave de `estado` (`None` remove a chave).
    pub fn definir_estado(&mut self, chave: &str, valor: Option<Value>) -> R<()> {
        nome_json_valido(chave)?;
        let raiz = self
            .raiz
            .as_object_mut()
            .ok_or("a raiz precisa ser um objeto")?;
        let estado = raiz
            .entry("estado")
            .or_insert_with(|| json!({}))
            .as_object_mut()
            .ok_or("\"estado\" precisa ser um objeto")?;
        match valor {
            Some(v) => {
                estado.insert(chave.to_string(), v);
            }
            None => {
                estado.remove(chave);
            }
        }
        self.tocou();
        Ok(())
    }

    pub fn definir_sprite_flip(&mut self, id: u64, flip_x: bool, flip_y: bool) -> R<()> {
        let s = self.sprite_mut(id)?;
        s.insert("flip_x".into(), json!(flip_x));
        s.insert("flip_y".into(), json!(flip_y));
        self.tocou();
        Ok(())
    }

    /// `Transform.escala` (uniforme, maior que zero). Só para quem tem `Sprite`; não é herdada pelos filhos.
    pub fn definir_escala(&mut self, id: u64, escala: f64) -> R<()> {
        finito("escala", escala)?;
        if escala <= 0.0 || escala > ESCALA_MAX {
            return Err(format!(
                "a escala precisa estar entre 0 (exclusivo) e {ESCALA_MAX}"
            ));
        }
        let e = self.ent_mut(id)?;
        if !e.contains_key("Sprite") {
            return Err(format!("a entidade {id} não tem Sprite"));
        }
        match e.get_mut("Transform") {
            Some(Value::Object(t)) => {
                t.insert("escala".into(), json!(escala));
            }
            _ => return Err(format!("a entidade {id} não tem Transform")),
        }
        self.tocou();
        Ok(())
    }

    /// `Retangulo` da entidade; cria o componente (padrão) se a entidade ainda não tiver.
    fn retangulo_mut(&mut self, id: u64) -> R<&mut Map<String, Value>> {
        let e = self.ent_mut(id)?;
        if !e.contains_key("Transform") {
            return Err(format!("a entidade {id} não tem Transform"));
        }
        let r = e
            .entry("Retangulo")
            .or_insert_with(|| json!({ "w": LADO_PADRAO, "h": LADO_PADRAO, "cor": COR_PADRAO }));
        r.as_object_mut()
            .ok_or_else(|| format!("entidade {id}: Retangulo precisa ser um objeto"))
    }
}

fn num(m: &Map<String, Value>, k: &str) -> f64 {
    m.get(k).and_then(Value::as_f64).unwrap_or(0.0)
}

fn finito(campo: &str, v: f64) -> R<()> {
    if v.is_finite() {
        Ok(())
    } else {
        Err(format!("{campo} precisa ser um número finito"))
    }
}

fn nome_valido(n: &str) -> R<()> {
    if n.is_empty() || n.chars().count() > NOME_MAX {
        Err(format!("o nome precisa ter de 1 a {NOME_MAX} caracteres"))
    } else {
        Ok(())
    }
}

fn info_sprite(e: &Value) -> Option<InfoSprite> {
    let s = e.get("Sprite")?.as_object()?;
    let o = s.get("origem").and_then(Value::as_object);
    let eixo = |k: &str| {
        o.and_then(|o| o.get(k))
            .and_then(Value::as_f64)
            .filter(|v| v.is_finite())
            .map_or(0.5, |v| v.clamp(0.0, 1.0))
    };
    let escala = e
        .get("Transform")
        .and_then(|t| t.get("escala"))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0)
        .unwrap_or(1.0);
    Some(InfoSprite {
        arquivo: s.get("arquivo")?.as_str()?.to_string(),
        origem: (eixo("x"), eixo("y")),
        flip_x: s.get("flip_x").and_then(Value::as_bool).unwrap_or(false),
        flip_y: s.get("flip_y").and_then(Value::as_bool).unwrap_or(false),
        escala,
        quadro: s.get("quadro").and_then(|q| {
            let lado = |k: &str| {
                q.get(k)
                    .and_then(Value::as_u64)
                    .filter(|v| (1..=4096).contains(v))
                    .map(|v| v as u32)
            };
            Some((lado("w")?, lado("h")?))
        }),
    })
}

/// O desenho de um `Prop` sem `Sprite` próprio, com os padrões do player (pé em 0,92).
fn info_prop(e: &Value) -> Option<InfoSprite> {
    let p = e.get("Prop")?.as_object()?;
    let escala = p
        .get("escala")
        .or_else(|| e.get("Transform").and_then(|t| t.get("escala")))
        .and_then(Value::as_f64)
        .filter(|v| v.is_finite() && *v > 0.0 && *v <= ESCALA_MAX)
        .unwrap_or(1.0);
    let base = p
        .get("base")
        .and_then(Value::as_f64)
        .filter(|v| (0.0..=1.0).contains(v))
        .unwrap_or(0.92);
    let quadro = p.get("quadro").and_then(|q| {
        let lado = |k: &str| {
            q.get(k)
                .and_then(Value::as_u64)
                .filter(|v| (1..=4096).contains(v))
                .map(|v| v as u32)
        };
        Some((lado("w")?, lado("h")?))
    });
    Some(InfoSprite {
        arquivo: p.get("arquivo")?.as_str()?.to_string(),
        origem: (0.5, base),
        flip_x: false,
        flip_y: false,
        escala,
        quadro,
    })
}

fn vista_de(e: &Value, dims: &BTreeMap<String, (u32, u32)>) -> Option<Vista> {
    let t = e.get("Transform")?.as_object()?;
    let r = e.get("Retangulo").and_then(Value::as_object);
    let v = e.get("Velocity").and_then(Value::as_object);
    let lado = |k: &str| {
        r.and_then(|r| r.get(k))
            .and_then(Value::as_u64)
            .map_or(6, |n| n as u32)
    };
    let cor = r
        .and_then(|r| r.get("cor"))
        .and_then(Value::as_array)
        .filter(|a| a.len() == 3)
        .map(|a| {
            let c = |i: usize| a[i].as_u64().unwrap_or(200).min(255) as u8;
            [c(0), c(1), c(2)]
        })
        .unwrap_or([200, 200, 200]);
    // Sprite tem prioridade sobre o Retangulo (contrato); o tamanho vem da imagem x escala.
    // `Prop` (árvore, pedra...) vira Sprite no player: aqui a caixa e a seleção seguem o mesmo desenho.
    let sprite = info_sprite(e).or_else(|| info_prop(e)).and_then(|i| {
        let (w, h) = *dims.get(&i.arquivo)?;
        // Folha de sprites: a caixa é a de UM quadro.
        let (w, h) = i.quadro.unwrap_or((w, h));
        let lado = |n: u32| ((n as f64 * i.escala).round().max(1.0)) as u32;
        Some((lado(w), lado(h), i.origem))
    });
    let (w, h, origem) = match sprite {
        Some((w, h, o)) => (w, h, o),
        None => (lado("w"), lado("h"), (0.5, 0.5)),
    };
    Some(Vista {
        id: e.get("id")?.as_u64()?,
        nome: e
            .get("nome")
            .and_then(Value::as_str)
            .unwrap_or("")
            .to_string(),
        x: num(t, "x"),
        y: num(t, "y"),
        w,
        h,
        cor,
        vx: v.map_or(0.0, |v| num(v, "vx")),
        vy: v.map_or(0.0, |v| num(v, "vy")),
        origem,
    })
}
