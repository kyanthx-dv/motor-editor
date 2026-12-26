//! ABI C do editor. Todo o estado e toda a lógica (documento, validação, simulação da prévia) ficam em Rust; quem chama
//! (Flutter) só desenha e manda gestos.
//!
//! # Regras
//! - `Editor` é um handle opaco: criado por `ef_novo`, liberado por `ef_liberar` (uma vez; `NULL` é aceito). Uma thread só.
//! - Só tipos C simples cruzam a fronteira. Texto entra como `ponteiro + tamanho` em UTF-8 (sem depender de `\0`).
//! - Toda função devolve um código (`EF_*`). Em erro, a mensagem legível fica no handle: `ef_erro_len` e
//!   `ef_erro_copiar` (copia para um buffer de quem chama; se `cap` for menor que o tamanho, nada é copiado e o retorno
//!   é o tamanho necessário). A mensagem vale até a próxima chamada que falhe; uma chamada que dá certo a limpa.
//! - Panics nunca atravessam a fronteira: viram `EF_PANICO` e o handle fica quebrado (todas as chamadas seguintes
//!   devolvem `EF_PANICO`; só `ef_liberar` continua válida).
//!
//! # Buffer de retângulos (acesso em lote)
//! `ef_itens_documento` e `ef_itens_previa` preenchem um buffer **do handle** com `n` itens de `ef_itens_stride()`
//! floats: `[id, esq, topo, w, h, r, g, b]` (retângulo de desenho: canto superior esquerdo, já calculado em Rust a partir da posição, que é o CENTRO), na ordem de desenho. Um único ponteiro por quadro, sem JSON.
//! - Propriedade: o buffer é do handle; quem chama só lê, nunca grava nem libera.
//! - Validade: ponteiro e `n` valem até a próxima chamada de qualquer função **que receba este handle** (menos as de
//!   leitura de erro/estado `ef_erro_*`, `ef_previa_ativa`, `ef_alterado`) ou até `ef_liberar`. Depois, obtenha de novo.
//! - `id` é exato em float até 2^24 (16.777.216); o editor não passa disso.
//!
//! # Nomes (acesso em lote)
//! `ef_nomes_documento` preenche um buffer de bytes **do handle**: para cada item de `ef_itens_documento` (mesma ordem),
//! 4 bytes little-endian com o tamanho do nome em bytes, seguidos do nome em UTF-8. Mesma propriedade e validade do
//! buffer de retângulos.
//!
//! # Projeto e recentes
//! `ef_projeto_criar`/`ef_projeto_abrir` criam/abrem a pasta do projeto, abrem a cena inicial no documento e passam a
//! guardar o projeto atual. `ef_projeto_texto` e `ef_recentes_listar` devolvem texto no buffer `texto` **do handle**
//! (mesma propriedade e validade dos outros buffers). `ef_recentes_listar`: para cada entrada, 1 byte (`existe`), 4
//! bytes little-endian + nome UTF-8, 4 bytes little-endian + caminho UTF-8.
//!
//! # Cenas
//! Um projeto tem várias cenas (`cenas/<nome>.json`), uma aberta por vez. `ef_cenas_listar` devolve no buffer `texto` do
//! handle, para cada cena: 1 byte de flags (bit 0 = cena inicial, bit 1 = cena aberta), 4 bytes little-endian + nome
//! UTF-8. Trocar de cena (`ef_cena_abrir`, `ef_cena_criar`, e `ef_cena_renomear` da cena aberta) recusa com
//! `EF_RECUSADO` se há alterações não salvas, a menos que `forcar != 0` (quem chama já perguntou ao usuário; forçar
//! DESCARTA as alterações). Com projeto aberto, `ef_abrir` e `ef_salvar` com caminho são recusados: nada é escrito fora
//! de `cenas/`. A cena inicial e a cena aberta não podem ser excluídas.
//!
//! # Prévia
//! `ef_previa_iniciar` congela uma cópia da cena e roda o runtime real. Qualquer edição do documento encerra a prévia
//! (a cena em edição nunca é alterada pela prévia). `ef_previa_avancar` recebe segundos reais; o acumulador de passos
//! fixos (60 Hz, no máximo 4 passos por chamada, atraso real máximo de 0,25 s) fica aqui em Rust.
use editor_core::{Documento, Projeto, Recentes};
use editor_previa::{Previa, DT};
use editor_validador::ValidadorRuntime;
use serde_json::Value;
use std::os::raw::c_int;
use std::panic::{catch_unwind, AssertUnwindSafe};
use std::path::PathBuf;

pub const ABI_VERSAO: u32 = 1;
pub const ITEM_FLOATS: u32 = 8;
/// Tela lógica da prévia (a mesma do runtime-ffi).
pub const TELA_W: f32 = 800.0;
pub const TELA_H: f32 = 450.0;

pub const EF_OK: c_int = 0;
pub const EF_ARGUMENTO: c_int = 1;
/// Operação recusada (arquivo, contrato, edição inválida...). Mensagem em `ef_erro_*`.
pub const EF_RECUSADO: c_int = 2;
pub const EF_PANICO: c_int = 3;
/// Não há prévia ativa.
pub const EF_SEM_PREVIA: c_int = 4;
/// Nada encontrado nesse ponto.
pub const EF_NAO_ENCONTRADO: c_int = 5;

const MAX_PASSOS: u32 = 4;
const MAX_ATRASO: f64 = 0.25;
const MAX_HISTORICO: usize = 100;

pub struct Editor {
    doc: Documento,
    caminho: Option<PathBuf>,
    previa: Option<Previa>,
    acc: f64,
    erro: String,
    itens: Vec<f32>,
    nomes: Vec<u8>,
    texto: Vec<u8>,
    projeto: Option<Projeto>,
    /// Nome da cena aberta (só com projeto).
    cena: Option<String>,
    recentes: Option<Recentes>,
    /// Snapshots anteriores do documento; o estado salvo continua sendo responsabilidade do Documento.
    undo: Vec<Value>,
    /// Snapshots retirados pelo desfazer, para refazer.
    redo: Vec<Value>,
    /// Snapshot inicial de uma edição contínua (por exemplo, um arrasto do mouse).
    grupo: Option<Value>,
    quebrado: bool,
}

fn texto<'a>(p: *const u8, n: usize) -> Option<&'a str> {
    if n == 0 {
        return Some("");
    }
    if p.is_null() {
        return None;
    }
    std::str::from_utf8(unsafe { std::slice::from_raw_parts(p, n) }).ok()
}

/// Executa `f` com o handle, com proteção contra panic e controle da mensagem de erro.
fn com<F>(e: *mut Editor, f: F) -> c_int
where
    F: FnOnce(&mut Editor) -> Result<(), (c_int, String)>,
{
    let Some(ed) = (unsafe { e.as_mut() }) else {
        return EF_ARGUMENTO;
    };
    if ed.quebrado {
        return EF_PANICO;
    }
    ed.erro.clear();
    match catch_unwind(AssertUnwindSafe(|| f(ed))) {
        Ok(Ok(())) => EF_OK,
        Ok(Err((c, m))) => {
            ed.erro = m;
            c
        }
        Err(_) => {
            ed.quebrado = true;
            ed.erro = "falha interna do editor (panic)".into();
            EF_PANICO
        }
    }
}

fn recusa<T>(r: Result<T, String>) -> Result<T, (c_int, String)> {
    r.map_err(|m| (EF_RECUSADO, m))
}

/// Com projeto aberto, as cenas só existem dentro de `cenas/`: abrir/salvar por caminho livre é recusado.
fn sem_projeto(ed: &Editor, acao: &str) -> Result<(), (c_int, String)> {
    if ed.projeto.is_some() {
        return Err((
            EF_RECUSADO,
            format!("com um projeto aberto não é possível {acao}: use as cenas do projeto"),
        ));
    }
    Ok(())
}

/// Edita o documento: encerra a prévia antes (a prévia é uma cópia congelada).
fn editar<T>(
    ed: &mut Editor,
    f: impl FnOnce(&mut Documento) -> Result<T, String>,
) -> Result<T, (c_int, String)> {
    // Dentro de um grupo o snapshot é o do início: copiar o documento a cada passo só gastava tempo.
    let antes = ed.grupo.is_none().then(|| ed.doc.json().clone());
    ed.previa = None;
    ed.acc = 0.0;
    let resultado = recusa(f(&mut ed.doc));
    if let Some(antes) = antes {
        if resultado.is_ok() && !ed.doc.mesmo_conteudo(&antes) {
            registrar_undo(ed, antes);
        }
    }
    resultado
}

fn registrar_undo(ed: &mut Editor, antes: Value) {
    ed.undo.push(antes);
    if ed.undo.len() > MAX_HISTORICO {
        ed.undo.remove(0);
    }
    ed.redo.clear();
}

/// O arquivo mudou no disco: desfazer não pode voltar a apontar para o que não existe mais.
fn no_historico(ed: &mut Editor, f: impl Fn(&mut Value) -> bool) {
    ed.previa = None;
    ed.acc = 0.0;
    for v in ed.undo.iter_mut().chain(ed.redo.iter_mut()) {
        f(v);
    }
}

fn limpar_historico(ed: &mut Editor) {
    ed.undo.clear();
    ed.redo.clear();
    ed.grupo = None;
}

#[no_mangle]
pub extern "C" fn ef_abi_versao() -> u32 {
    ABI_VERSAO
}

#[no_mangle]
pub extern "C" fn ef_itens_stride() -> u32 {
    ITEM_FLOATS
}

/// Tamanho lógico da tela da prévia.
///
/// # Safety
/// `w` e `h` apontam para floats graváveis.
#[no_mangle]
pub unsafe extern "C" fn ef_tela(w: *mut f32, h: *mut f32) -> c_int {
    if w.is_null() || h.is_null() {
        return EF_ARGUMENTO;
    }
    *w = TELA_W;
    *h = TELA_H;
    EF_OK
}

/// Cria um editor com a cena vazia.
#[no_mangle]
pub extern "C" fn ef_novo() -> *mut Editor {
    catch_unwind(|| {
        Box::into_raw(Box::new(Editor {
            doc: Documento::novo(),
            caminho: None,
            previa: None,
            acc: 0.0,
            erro: String::new(),
            itens: Vec::new(),
            nomes: Vec::new(),
            texto: Vec::new(),
            projeto: None,
            cena: None,
            recentes: None,
            undo: Vec::new(),
            redo: Vec::new(),
            grupo: None,
            quebrado: false,
        }))
    })
    .unwrap_or(std::ptr::null_mut())
}

/// Libera o editor (e a prévia). `NULL` é aceito. Não use o handle depois.
///
/// # Safety
/// `e` veio de `ef_novo` e ainda não foi liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_liberar(e: *mut Editor) {
    if !e.is_null() {
        let _ = catch_unwind(AssertUnwindSafe(|| drop(Box::from_raw(e))));
    }
}

/// Tamanho da última mensagem de erro, em bytes (0 se não há).
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_erro_len(e: *mut Editor) -> usize {
    e.as_ref().map_or(0, |ed| ed.erro.len())
}

/// Copia a última mensagem de erro (UTF-8, sem `\0`) para `dst` (capacidade `cap`). Devolve o tamanho total; se for
/// maior que `cap`, nada foi copiado.
///
/// # Safety
/// `e` válido; `dst` aponta para `cap` bytes graváveis (ou `cap == 0`).
#[no_mangle]
pub unsafe extern "C" fn ef_erro_copiar(e: *mut Editor, dst: *mut u8, cap: usize) -> usize {
    let Some(ed) = e.as_ref() else {
        return 0;
    };
    let n = ed.erro.len();
    if n <= cap && n > 0 && !dst.is_null() {
        std::ptr::copy_nonoverlapping(ed.erro.as_ptr(), dst, n);
    }
    n
}

/// Abre um `cena.json` (substitui o documento e encerra a prévia).
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_abrir(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        sem_projeto(ed, "abrir um arquivo solto")?;
        let t = texto(p, n).ok_or((EF_ARGUMENTO, "caminho inválido".to_string()))?;
        let caminho = PathBuf::from(t);
        let d = recusa(Documento::abrir(&caminho))?;
        ed.doc = d;
        limpar_historico(ed);
        ed.caminho = Some(caminho);
        ed.previa = None;
        ed.acc = 0.0;
        Ok(())
    })
}

/// Valida pelo contrato real do runtime.
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_validar(e: *mut Editor) -> c_int {
    com(e, |ed| recusa(ed.doc.validar(&ValidadorRuntime)))
}

/// Salva. Com `n == 0` usa o caminho de onde a cena foi aberta/salva por último. O documento só é salvo se o contrato
/// real o aceitar.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis (ou `n == 0`).
#[no_mangle]
pub unsafe extern "C" fn ef_salvar(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let caminho = if n == 0 {
            ed.caminho
                .clone()
                .ok_or((EF_ARGUMENTO, "sem caminho: informe onde salvar".to_string()))?
        } else {
            sem_projeto(ed, "salvar fora de cenas/")?;
            PathBuf::from(texto(p, n).ok_or((EF_ARGUMENTO, "caminho inválido".to_string()))?)
        };
        recusa(ed.doc.validar(&ValidadorRuntime))?;
        recusa(ed.doc.salvar(&caminho))?;
        ed.caminho = Some(caminho);
        Ok(())
    })
}

/// 1 se há alterações não salvas, 0 se não, ou um código de erro negativo (`-EF_*`).
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_alterado(e: *mut Editor) -> c_int {
    match e.as_ref() {
        None => -EF_ARGUMENTO,
        Some(ed) if ed.quebrado => -EF_PANICO,
        Some(ed) => ed.doc.alterado() as c_int,
    }
}

/// 1 se há um estado para desfazer, 0 se não, ou `-EF_*`.
///
/// # Safety
/// `e` é um handle válido criado por `ef_novo` e ainda não liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_pode_desfazer(e: *mut Editor) -> c_int {
    match e.as_ref() {
        None => -EF_ARGUMENTO,
        Some(ed) if ed.quebrado => -EF_PANICO,
        Some(ed) => (!ed.undo.is_empty()) as c_int,
    }
}

/// 1 se há um estado para refazer, 0 se não, ou `-EF_*`.
///
/// # Safety
/// `e` é um handle válido criado por `ef_novo` e ainda não liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_pode_refazer(e: *mut Editor) -> c_int {
    match e.as_ref() {
        None => -EF_ARGUMENTO,
        Some(ed) if ed.quebrado => -EF_PANICO,
        Some(ed) => (!ed.redo.is_empty()) as c_int,
    }
}

/// Começa uma edição contínua. Alterações feitas até `ef_historico_concluir` viram uma única entrada.
///
/// # Safety
/// `e` é um handle válido criado por `ef_novo` e ainda não liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_historico_iniciar(e: *mut Editor) -> c_int {
    com(e, |ed| {
        if ed.grupo.is_some() {
            return Err((
                EF_RECUSADO,
                "já há uma edição contínua em andamento".to_string(),
            ));
        }
        ed.grupo = Some(ed.doc.json().clone());
        Ok(())
    })
}

/// Finaliza uma edição contínua, registrando no máximo uma entrada se o conteúdo mudou.
///
/// # Safety
/// `e` é um handle válido criado por `ef_novo` e ainda não liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_historico_concluir(e: *mut Editor) -> c_int {
    com(e, |ed| {
        let Some(antes) = ed.grupo.take() else {
            return Ok(());
        };
        if !ed.doc.mesmo_conteudo(&antes) {
            registrar_undo(ed, antes);
        }
        Ok(())
    })
}

/// Desfaz a última edição que mudou o documento.
///
/// # Safety
/// `e` é um handle válido criado por `ef_novo` e ainda não liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_desfazer(e: *mut Editor) -> c_int {
    com(e, |ed| {
        let anterior = ed
            .undo
            .pop()
            .ok_or((EF_RECUSADO, "não há alterações para desfazer".to_string()))?;
        let atual = ed.doc.json().clone();
        if let Err(m) = ed.doc.restaurar_json(anterior.clone()) {
            ed.undo.push(anterior);
            return Err((EF_RECUSADO, m));
        }
        ed.redo.push(atual);
        if ed.redo.len() > MAX_HISTORICO {
            ed.redo.remove(0);
        }
        ed.previa = None;
        ed.acc = 0.0;
        Ok(())
    })
}

/// Refaz a última edição desfeita.
///
/// # Safety
/// `e` é um handle válido criado por `ef_novo` e ainda não liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_refazer(e: *mut Editor) -> c_int {
    com(e, |ed| {
        let seguinte = ed
            .redo
            .pop()
            .ok_or((EF_RECUSADO, "não há alterações para refazer".to_string()))?;
        let atual = ed.doc.json().clone();
        if let Err(m) = ed.doc.restaurar_json(seguinte.clone()) {
            ed.redo.push(seguinte);
            return Err((EF_RECUSADO, m));
        }
        ed.undo.push(atual);
        if ed.undo.len() > MAX_HISTORICO {
            ed.undo.remove(0);
        }
        ed.previa = None;
        ed.acc = 0.0;
        Ok(())
    })
}

/// Cria um retângulo com valores padrão com o CENTRO em `(x, y)`; devolve o id em `*out_id`.
///
/// # Safety
/// `e` válido; `out_id` aponta para um `u64` gravável.
#[no_mangle]
pub unsafe extern "C" fn ef_criar(e: *mut Editor, x: f64, y: f64, out_id: *mut u64) -> c_int {
    if out_id.is_null() {
        return EF_ARGUMENTO;
    }
    com(e, |ed| {
        let id = editar(ed, |d| d.criar_retangulo("retangulo", x, y))?;
        *out_id = id;
        Ok(())
    })
}

/// Apaga a entidade (e os dependentes `Pai`).
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_apagar(e: *mut Editor, id: u64) -> c_int {
    com(e, |ed| editar(ed, |d| d.apagar(id)).map(|_| ()))
}

/// Duplica a entidade raiz e os seus descendentes, deslocando a cópia por `(dx, dy)`; devolve o novo ID.
///
/// # Safety
/// `e` válido; `out_id` aponta para um `u64` gravável.
#[no_mangle]
pub unsafe extern "C" fn ef_duplicar(
    e: *mut Editor,
    id: u64,
    dx: f64,
    dy: f64,
    out_id: *mut u64,
) -> c_int {
    if out_id.is_null() {
        return EF_ARGUMENTO;
    }
    com(e, |ed| {
        let novo = editar(ed, |d| d.duplicar(id, dx, dy))?;
        *out_id = novo;
        Ok(())
    })
}

/// Duplica uma entidade que tem Pai como irmã: a cópia mantém o mesmo Pai, leva os descendentes e é deslocada por
/// `(dx, dy)`; devolve o novo ID. `EF_RECUSADO` para entidade raiz (use `ef_duplicar`).
///
/// # Safety
/// `e` válido; `out_id` aponta para um `u64` gravável.
#[no_mangle]
pub unsafe extern "C" fn ef_duplicar_como_irmao(
    e: *mut Editor,
    id: u64,
    dx: f64,
    dy: f64,
    out_id: *mut u64,
) -> c_int {
    if out_id.is_null() {
        return EF_ARGUMENTO;
    }
    com(e, |ed| {
        let novo = editar(ed, |d| d.duplicar_como_irmao(id, dx, dy))?;
        *out_id = novo;
        Ok(())
    })
}

/// `Pai` da entidade em `out_pai`: o ID do pai, ou 0 se é raiz (os ids começam em 1).
///
/// # Safety
/// `e` válido; `out_pai` aponta para um `u64` gravável.
#[no_mangle]
pub unsafe extern "C" fn ef_pai(e: *mut Editor, id: u64, out_pai: *mut u64) -> c_int {
    if out_pai.is_null() {
        return EF_ARGUMENTO;
    }
    com(e, |ed| {
        *out_pai = recusa(ed.doc.pai(id))?.unwrap_or(0);
        Ok(())
    })
}

/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_mover(e: *mut Editor, id: u64, x: f64, y: f64) -> c_int {
    com(e, |ed| editar(ed, |d| d.mover(id, x, y)))
}

/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_definir_cor(e: *mut Editor, id: u64, r: u8, g: u8, b: u8) -> c_int {
    com(e, |ed| editar(ed, |d| d.definir_cor(id, [r, g, b])))
}

/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_definir_tamanho(e: *mut Editor, id: u64, w: u32, h: u32) -> c_int {
    com(e, |ed| editar(ed, |d| d.definir_tamanho(id, w, h)))
}

/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_definir_velocidade(e: *mut Editor, id: u64, vx: f64, vy: f64) -> c_int {
    com(e, |ed| editar(ed, |d| d.definir_velocidade(id, vx, vy)))
}

/// Retângulo mais acima (último no desenho) que contém o ponto `(x, y)` da tela lógica. `EF_NAO_ENCONTRADO` se nenhum.
///
/// # Safety
/// `e` válido; `out_id` aponta para um `u64` gravável.
#[no_mangle]
pub unsafe extern "C" fn ef_escolher(e: *mut Editor, x: f64, y: f64, out_id: *mut u64) -> c_int {
    if out_id.is_null() {
        return EF_ARGUMENTO;
    }
    let mut achou = false;
    let r = com(e, |ed| {
        // Mesmo retângulo que o viewport desenha (a posição é o centro).
        if let Some(v) = ed.doc.lista().iter().rev().find(|v| {
            let (l, t, w, h) = v.retangulo();
            x >= l && x < l + w && y >= t && y < t + h
        }) {
            *out_id = v.id;
            achou = true;
        }
        Ok(())
    });
    if r == EF_OK && !achou {
        return EF_NAO_ENCONTRADO;
    }
    r
}

/// Propriedades de uma entidade em `out[0..9]` (doubles): `[x, y, w, h, r, g, b, vx, vy]`. `cap` precisa ser >= 9.
///
/// # Safety
/// `e` válido; `out` aponta para `cap` doubles graváveis.
#[no_mangle]
pub unsafe extern "C" fn ef_propriedades(
    e: *mut Editor,
    id: u64,
    out: *mut f64,
    cap: usize,
) -> c_int {
    if out.is_null() || cap < 9 {
        return EF_ARGUMENTO;
    }
    com(e, |ed| {
        let v = ed.doc.vista(id).ok_or((
            EF_RECUSADO,
            format!("entidade {id} não existe ou não tem Transform"),
        ))?;
        let a = [
            v.x,
            v.y,
            v.w as f64,
            v.h as f64,
            v.cor[0] as f64,
            v.cor[1] as f64,
            v.cor[2] as f64,
            v.vx,
            v.vy,
        ];
        std::ptr::copy_nonoverlapping(a.as_ptr(), out, 9);
        Ok(())
    })
}

unsafe fn entregar(ed: &mut Editor, dados: *mut *const f32, n: *mut usize) {
    *dados = ed.itens.as_ptr();
    *n = ed.itens.len() / ITEM_FLOATS as usize;
}

/// Itens do documento em edição (ver "Buffer de retângulos").
///
/// # Safety
/// `e` válido; `out_dados` e `out_n` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_itens_documento(
    e: *mut Editor,
    out_dados: *mut *const f32,
    out_n: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_n.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_n = 0;
    com(e, |ed| {
        ed.itens.clear();
        for v in ed.doc.lista() {
            let (esq, topo, w, h) = v.retangulo();
            ed.itens.extend_from_slice(&[
                v.id as f32,
                esq as f32,
                topo as f32,
                w as f32,
                h as f32,
                v.cor[0] as f32,
                v.cor[1] as f32,
                v.cor[2] as f32,
            ]);
        }
        entregar(ed, out_dados, out_n);
        Ok(())
    })
}

/// Itens do quadro atual da prévia (ver "Buffer de retângulos"). `EF_SEM_PREVIA` se não há prévia ativa.
///
/// # Safety
/// `e` válido; `out_dados` e `out_n` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_itens_previa(
    e: *mut Editor,
    out_dados: *mut *const f32,
    out_n: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_n.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_n = 0;
    com(e, |ed| {
        let p = ed
            .previa
            .as_mut()
            .ok_or((EF_SEM_PREVIA, "a prévia não está ativa".to_string()))?;
        let q = recusa(p.quadro())?;
        ed.itens.clear();
        for i in q {
            let (esq, topo, w, h) = i.retangulo();
            ed.itens.extend_from_slice(&[
                i.id as f32,
                esq,
                topo,
                w,
                h,
                i.cor[0] as f32,
                i.cor[1] as f32,
                i.cor[2] as f32,
            ]);
        }
        entregar(ed, out_dados, out_n);
        Ok(())
    })
}

/// Inicia a prévia a partir do estado atual do documento (valida antes, pelo contrato real).
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_previa_iniciar(e: *mut Editor) -> c_int {
    com(e, |ed| {
        recusa(ed.doc.validar(&ValidadorRuntime))?;
        ed.previa = Some(recusa(Previa::nova(&ed.doc))?);
        ed.acc = 0.0;
        Ok(())
    })
}

/// Encerra a prévia (sem erro se não havia).
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_previa_parar(e: *mut Editor) -> c_int {
    com(e, |ed| {
        ed.previa = None;
        ed.acc = 0.0;
        Ok(())
    })
}

/// 1 se a prévia está ativa, 0 se não, ou `-EF_*`.
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_previa_ativa(e: *mut Editor) -> c_int {
    match e.as_ref() {
        None => -EF_ARGUMENTO,
        Some(ed) if ed.quebrado => -EF_PANICO,
        Some(ed) => ed.previa.is_some() as c_int,
    }
}

/// Avança a prévia `segundos` de tempo real (passos fixos de 1/60 s; no máximo 4 por chamada). Pausar é simplesmente
/// não chamar. `*out_passos` recebe quantos passos foram dados.
///
/// # Safety
/// `e` válido; `out_passos` aponta para um `u32` gravável (ou é `NULL`).
#[no_mangle]
pub unsafe extern "C" fn ef_previa_avancar(
    e: *mut Editor,
    segundos: f64,
    out_passos: *mut u32,
) -> c_int {
    com(e, |ed| {
        let p = ed
            .previa
            .as_mut()
            .ok_or((EF_SEM_PREVIA, "a prévia não está ativa".to_string()))?;
        if !segundos.is_finite() || segundos < 0.0 {
            return Err((EF_ARGUMENTO, "tempo inválido".to_string()));
        }
        ed.acc += segundos.min(MAX_ATRASO);
        let mut passos = 0u32;
        while ed.acc >= DT && passos < MAX_PASSOS {
            ed.acc -= DT;
            passos += 1;
        }
        if passos == MAX_PASSOS {
            ed.acc = ed.acc.min(DT); // descarta o atraso que passou do limite
        }
        recusa(p.avancar(passos))?;
        if !out_passos.is_null() {
            *out_passos = passos;
        }
        Ok(())
    })
}

/// Muda o nome da entidade.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis (ou `n == 0`).
#[no_mangle]
pub unsafe extern "C" fn ef_definir_nome(e: *mut Editor, id: u64, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let t = texto(p, n).ok_or((EF_ARGUMENTO, "nome inválido".to_string()))?;
        editar(ed, |d| d.definir_nome(id, t))
    })
}

/// Nomes das entidades do documento, na ordem de `ef_itens_documento` (ver "Nomes").
///
/// # Safety
/// `e` válido; `out_dados` e `out_len` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_nomes_documento(
    e: *mut Editor,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        ed.nomes.clear();
        for v in ed.doc.lista() {
            ed.nomes
                .extend_from_slice(&(v.nome.len() as u32).to_le_bytes());
            ed.nomes.extend_from_slice(v.nome.as_bytes());
        }
        *out_dados = ed.nomes.as_ptr();
        *out_len = ed.nomes.len();
        Ok(())
    })
}

/// Grava em `pasta` o pacote com `doc` (a cena `cena`) como primeira cena.
fn gravar_pacote(
    ed: &Editor,
    pasta: &std::path::Path,
    doc: &Documento,
    cena: Option<&str>,
) -> Result<(), (c_int, String)> {
    // Sprites precisam dos PNGs do projeto: confere tudo antes de gravar qualquer coisa e copia depois da cena.
    let usados = doc.sprites_usados();
    if !usados.is_empty() {
        let proj = ed.projeto.as_ref().ok_or((
            EF_RECUSADO,
            "a cena usa Sprite: abra um projeto para exportar com os assets".to_string(),
        ))?;
        recusa(proj.conferir_assets(&usados))?;
    }
    recusa(doc.exportar(pasta, &ValidadorRuntime))?;
    if let Some(proj) = ed.projeto.as_ref() {
        if !usados.is_empty() {
            recusa(proj.exportar_assets(pasta, &usados))?;
        }
        // Sons, fontes e scripts (o que não é PNG) vão inteiros para o pacote.
        recusa(proj.exportar_tudo(pasta))?;
        if let Some(cena) = cena {
            recusa(proj.exportar_outras_cenas(pasta, cena))?;
        }
        recusa(proj.preparar_progresso(pasta))?;
        recusa(proj.exportar_modelos(pasta))?;
    }
    Ok(())
}

/// Valida pelo contrato real e grava `<pasta>/cena.json` e `<pasta>/assets/` (o pacote que o player abre). Começa na
/// cena aberta: é o "Jogar".
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_exportar(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let t = texto(p, n)
            .filter(|t| !t.is_empty())
            .ok_or((EF_ARGUMENTO, "pasta inválida".to_string()))?;
        gravar_pacote(ed, std::path::Path::new(t), &ed.doc, ed.cena.as_deref())
    })
}

/// O mesmo, a começar na cena inicial do projeto, seja qual for a cena aberta: é o jogo que se entrega. As outras
/// cenas saem dos arquivos: salve a aberta antes.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_exportar_jogo(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let t = texto(p, n)
            .filter(|t| !t.is_empty())
            .ok_or((EF_ARGUMENTO, "pasta inválida".to_string()))?;
        let pasta = std::path::Path::new(t);
        match ed.projeto.as_ref() {
            Some(proj) if ed.cena.as_deref() != Some(proj.cena_inicial()) => {
                let doc = recusa(proj.abrir_cena_inicial())?;
                gravar_pacote(ed, pasta, &doc, Some(proj.cena_inicial()))
            }
            _ => gravar_pacote(ed, pasta, &ed.doc, ed.cena.as_deref()),
        }
    })
}

fn registrar_recente(ed: &mut Editor, pasta: &std::path::Path) {
    if let Some(r) = ed.recentes.as_mut() {
        // A lista de recentes nunca impede abrir o projeto: falha ao gravar é ignorada.
        let _ = r.registrar(pasta);
    }
}

fn adotar_projeto(ed: &mut Editor, p: Projeto) -> Result<(), (c_int, String)> {
    let d = recusa(p.abrir_cena_inicial())?;
    ed.caminho = Some(p.caminho_cena_inicial());
    ed.cena = Some(p.cena_inicial().to_string());
    ed.doc = d;
    limpar_historico(ed);
    ed.previa = None;
    ed.acc = 0.0;
    registrar_recente(ed, p.raiz());
    ed.projeto = Some(p);
    carregar_dimensoes(ed);
    Ok(())
}

/// Com projeto, registra no documento as dimensões dos PNGs usados pelos `Sprite` (só para a caixa de seleção).
/// Asset ausente ou inválido não é erro aqui: a caixa cai no `Retangulo` e a validação do contrato avisa ao exportar.
fn carregar_dimensoes(ed: &mut Editor) {
    let Some(proj) = ed.projeto.as_ref() else {
        return;
    };
    for a in ed.doc.sprites_usados() {
        if let Ok(i) = proj.dimensoes_asset(&a) {
            ed.doc.registrar_dimensoes(&a, i.largura, i.altura);
        }
    }
}

/// Cria o projeto `<pai>/<nome>` (projeto.json, cenas/principal.json, assets/), abre a cena inicial e o torna o atual.
///
/// # Safety
/// `e` válido; `pai` e `nome` apontam para `n_pai`/`n_nome` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_projeto_criar(
    e: *mut Editor,
    pai: *const u8,
    n_pai: usize,
    nome: *const u8,
    n_nome: usize,
) -> c_int {
    com(e, |ed| {
        let pai = texto(pai, n_pai).ok_or((EF_ARGUMENTO, "pasta inválida".to_string()))?;
        let nome = texto(nome, n_nome).ok_or((EF_ARGUMENTO, "nome inválido".to_string()))?;
        let p = recusa(Projeto::criar(&PathBuf::from(pai), nome))?;
        adotar_projeto(ed, p)
    })
}

/// Abre o projeto em `pasta`, abre a cena inicial e o torna o atual.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_projeto_abrir(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let t = texto(p, n).ok_or((EF_ARGUMENTO, "pasta inválida".to_string()))?;
        let proj = recusa(Projeto::abrir(&PathBuf::from(t)))?;
        adotar_projeto(ed, proj)
    })
}

/// Fecha o projeto atual: cena vazia, sem projeto. Quem chama pergunta antes se há alterações (`ef_alterado`).
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_projeto_fechar(e: *mut Editor) -> c_int {
    com(e, |ed| {
        ed.projeto = None;
        ed.cena = None;
        ed.caminho = None;
        ed.doc = Documento::novo();
        limpar_historico(ed);
        ed.previa = None;
        ed.acc = 0.0;
        Ok(())
    })
}

/// 1 se há projeto aberto, 0 se não, ou `-EF_*`.
///
/// # Safety
/// `e` válido.
#[no_mangle]
pub unsafe extern "C" fn ef_projeto_ativo(e: *mut Editor) -> c_int {
    match e.as_ref() {
        None => -EF_ARGUMENTO,
        Some(ed) if ed.quebrado => -EF_PANICO,
        Some(ed) => ed.projeto.is_some() as c_int,
    }
}

/// Texto de um campo do projeto atual, no buffer do handle: `campo` 0 = nome, 1 = pasta, 2 = cena inicial,
/// 3 = arquivo da cena aberta, 4 = nome da cena aberta. `EF_RECUSADO` se não há projeto.
///
/// # Safety
/// `e` válido; `out_dados` e `out_len` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_projeto_texto(
    e: *mut Editor,
    campo: u32,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        let p = ed
            .projeto
            .as_ref()
            .ok_or((EF_RECUSADO, "não há projeto aberto".to_string()))?;
        let t = match campo {
            0 => p.nome().to_string(),
            1 => p.raiz().to_string_lossy().into_owned(),
            2 => p.cena_inicial().to_string(),
            4 => ed.cena.clone().unwrap_or_default(),
            3 => ed
                .caminho
                .as_ref()
                .map(|c| c.to_string_lossy().into_owned())
                .unwrap_or_default(),
            _ => return Err((EF_ARGUMENTO, "campo inválido".to_string())),
        };
        ed.texto = t.into_bytes();
        *out_dados = ed.texto.as_ptr();
        *out_len = ed.texto.len();
        Ok(())
    })
}

/// Define o arquivo da lista de projetos recentes e a carrega (ausente/ilegível = vazia).
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_recentes_config(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let t = texto(p, n).ok_or((EF_ARGUMENTO, "caminho inválido".to_string()))?;
        ed.recentes = Some(Recentes::abrir(&PathBuf::from(t)));
        Ok(())
    })
}

/// Lista de recentes (ver "Projeto e recentes"), no buffer do handle.
///
/// # Safety
/// `e` válido; `out_dados` e `out_len` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_recentes_listar(
    e: *mut Editor,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        ed.texto.clear();
        if let Some(r) = ed.recentes.as_ref() {
            for item in r.listar() {
                ed.texto.push(item.existe as u8);
                let nome = item.nome.as_bytes();
                ed.texto
                    .extend_from_slice(&(nome.len() as u32).to_le_bytes());
                ed.texto.extend_from_slice(nome);
                let c = item.caminho.to_string_lossy().into_owned();
                ed.texto.extend_from_slice(&(c.len() as u32).to_le_bytes());
                ed.texto.extend_from_slice(c.as_bytes());
            }
        }
        *out_dados = ed.texto.as_ptr();
        *out_len = ed.texto.len();
        Ok(())
    })
}

/// Tira uma pasta da lista de recentes.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_recentes_remover(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let t = texto(p, n).ok_or((EF_ARGUMENTO, "caminho inválido".to_string()))?;
        if let Some(r) = ed.recentes.as_mut() {
            recusa(r.remover(&PathBuf::from(t)))?;
        }
        Ok(())
    })
}

fn nome_da_cena<'a>(p: *const u8, n: usize) -> Result<&'a str, (c_int, String)> {
    texto(p, n).ok_or((EF_ARGUMENTO, "nome de cena inválido".to_string()))
}

/// `estado.tela` que vale para o jogo: a da cena inicial (a do disco, se outra cena está aberta). `null` = padrão.
fn tela_do_jogo(ed: &Editor) -> Value {
    let da_cena = |d: &Documento| d.estado_json().get("tela").cloned().unwrap_or(Value::Null);
    match (&ed.projeto, &ed.cena) {
        (Some(p), Some(c)) if c != p.cena_inicial() => {
            p.abrir_cena_inicial().map_or(Value::Null, |d| da_cena(&d))
        }
        _ => da_cena(&ed.doc),
    }
}

fn projeto_atual(ed: &Editor) -> Result<&Projeto, (c_int, String)> {
    ed.projeto
        .as_ref()
        .ok_or((EF_RECUSADO, "não há projeto aberto".to_string()))
}

/// "x,y" no mundo.
fn ponto(t: &str) -> Result<(f64, f64), (c_int, String)> {
    t.split_once(',')
        .and_then(|(x, y)| Some((x.trim().parse().ok()?, y.trim().parse().ok()?)))
        .ok_or((EF_ARGUMENTO, "a posição precisa ser \"x,y\"".to_string()))
}

fn exige_salvo(ed: &Editor, forcar: c_int) -> Result<(), (c_int, String)> {
    if ed.doc.alterado() && forcar == 0 {
        return Err((
            EF_RECUSADO,
            "há alterações não salvas: salve ou descarte antes".to_string(),
        ));
    }
    Ok(())
}

/// Abre a cena `nome` do projeto atual no documento (descarta o que estava em memória).
fn carregar_cena(ed: &mut Editor, nome: &str) -> Result<(), (c_int, String)> {
    let proj = projeto_atual(ed)?;
    let d = recusa(proj.abrir_cena(nome))?;
    let caminho = proj.caminho_cena(nome);
    ed.doc = d;
    limpar_historico(ed);
    ed.caminho = Some(caminho);
    ed.cena = Some(nome.to_string());
    ed.previa = None;
    ed.acc = 0.0;
    carregar_dimensoes(ed);
    Ok(())
}

/// Lista as cenas do projeto atual (ver "Cenas"), no buffer do handle.
///
/// # Safety
/// `e` válido; `out_dados` e `out_len` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_cenas_listar(
    e: *mut Editor,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        let proj = projeto_atual(ed)?;
        let nomes = recusa(proj.listar_cenas())?;
        let mut buf = Vec::new();
        for n in nomes {
            let mut flags = 0u8;
            if n == proj.cena_inicial() {
                flags |= 1;
            }
            if ed.cena.as_deref() == Some(n.as_str()) {
                flags |= 2;
            }
            buf.push(flags);
            buf.extend_from_slice(&(n.len() as u32).to_le_bytes());
            buf.extend_from_slice(n.as_bytes());
        }
        ed.texto = buf;
        *out_dados = ed.texto.as_ptr();
        *out_len = ed.texto.len();
        Ok(())
    })
}

/// Abre a cena `nome` do projeto. Recusa se há alterações não salvas e `forcar == 0`; `forcar != 0` as descarta.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_cena_abrir(
    e: *mut Editor,
    p: *const u8,
    n: usize,
    forcar: c_int,
) -> c_int {
    com(e, |ed| {
        let nome = nome_da_cena(p, n)?;
        projeto_atual(ed)?;
        exige_salvo(ed, forcar)?;
        carregar_cena(ed, nome)
    })
}

/// Cria uma cena vazia e a abre. Recusa (sem criar nada) se há alterações não salvas e `forcar == 0`.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_cena_criar(
    e: *mut Editor,
    p: *const u8,
    n: usize,
    forcar: c_int,
) -> c_int {
    com(e, |ed| {
        let nome = nome_da_cena(p, n)?;
        projeto_atual(ed)?;
        exige_salvo(ed, forcar)?;
        recusa(projeto_atual(ed)?.criar_cena(nome))?;
        carregar_cena(ed, nome)
    })
}

/// Renomeia a cena `de` para `para` (a inicial leva o `projeto.json` junto). Se `de` é a cena aberta, recusa com
/// alterações não salvas e `forcar == 0`; e a cena é reaberta do disco com o novo nome (`forcar != 0` descarta).
///
/// # Safety
/// `e` válido; `de` e `para` apontam para `n_de`/`n_para` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_cena_renomear(
    e: *mut Editor,
    de: *const u8,
    n_de: usize,
    para: *const u8,
    n_para: usize,
    forcar: c_int,
) -> c_int {
    com(e, |ed| {
        let de = nome_da_cena(de, n_de)?;
        let para = nome_da_cena(para, n_para)?;
        projeto_atual(ed)?;
        let aberta = ed.cena.as_deref() == Some(de);
        if aberta {
            exige_salvo(ed, forcar)?;
        }
        let proj = ed
            .projeto
            .as_mut()
            .ok_or((EF_RECUSADO, "não há projeto aberto".to_string()))?;
        recusa(proj.renomear_cena(de, para))?;
        // Quem ia para ela continua indo.
        recusa(proj.acertar_quem_vai_para(de, para, ed.cena.as_deref().filter(|_| !aberta)))?;
        if !aberta {
            editar(ed, |d| d.trocar_cena(de, para))?;
        }
        if aberta {
            carregar_cena(ed, para)?;
        }
        Ok(())
    })
}

/// Exclui a cena `nome`. Recusa a cena inicial e a cena aberta.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_cena_excluir(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let nome = nome_da_cena(p, n)?;
        projeto_atual(ed)?;
        if ed
            .cena
            .as_deref()
            .is_some_and(|a| a.to_lowercase() == nome.to_lowercase())
        {
            return Err((
                EF_RECUSADO,
                format!("\"{nome}\" está aberta: abra outra cena antes de excluir"),
            ));
        }
        let proj = ed
            .projeto
            .as_mut()
            .ok_or((EF_RECUSADO, "não há projeto aberto".to_string()))?;
        recusa(proj.excluir_cena(nome))
    })
}

/// Define a cena inicial do projeto (não muda a cena aberta nem o estado de não salvo).
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_cena_definir_inicial(e: *mut Editor, p: *const u8, n: usize) -> c_int {
    com(e, |ed| {
        let nome = nome_da_cena(p, n)?;
        let proj = ed
            .projeto
            .as_mut()
            .ok_or((EF_RECUSADO, "não há projeto aberto".to_string()))?;
        recusa(proj.definir_cena_inicial(nome))
    })
}

/// Lista os PNGs de `assets/` do projeto no buffer `texto` do handle: para cada um, 4 bytes little-endian + caminho
/// relativo UTF-8 (com `/`).
///
/// # Safety
/// `e` válido; `out_dados` e `out_len` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_assets_listar(
    e: *mut Editor,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        let lista = recusa(projeto_atual(ed)?.listar_assets())?;
        let mut buf = Vec::new();
        for n in lista {
            buf.extend_from_slice(&(n.len() as u32).to_le_bytes());
            buf.extend_from_slice(n.as_bytes());
        }
        ed.texto = buf;
        *out_dados = ed.texto.as_ptr();
        *out_len = ed.texto.len();
        Ok(())
    })
}

/// Copia um PNG para `assets/` do projeto (valida antes; nunca sobrescreve). Devolve o caminho relativo no buffer
/// `texto`. Não é uma edição da cena: não entra no histórico nem encerra a prévia.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis; `out_dados` e `out_len` para memória gravável.
#[no_mangle]
pub unsafe extern "C" fn ef_asset_importar(
    e: *mut Editor,
    p: *const u8,
    n: usize,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        let t = texto(p, n).ok_or((EF_ARGUMENTO, "caminho inválido".to_string()))?;
        let nome = recusa(projeto_atual(ed)?.importar_asset(&PathBuf::from(t)))?;
        ed.texto = nome.into_bytes();
        *out_dados = ed.texto.as_ptr();
        *out_len = ed.texto.len();
        Ok(())
    })
}

/// Dá um `Sprite` à entidade com o asset `arquivo` (caminho relativo a `assets/`). As dimensões vêm do PNG no projeto.
///
/// # Safety
/// `e` válido; `p` aponta para `n` bytes legíveis.
#[no_mangle]
pub unsafe extern "C" fn ef_sprite_definir(
    e: *mut Editor,
    id: u64,
    p: *const u8,
    n: usize,
) -> c_int {
    com(e, |ed| {
        let t = texto(p, n).ok_or((EF_ARGUMENTO, "caminho inválido".to_string()))?;
        let info = recusa(projeto_atual(ed)?.dimensoes_asset(t))?;
        editar(ed, |d| d.definir_sprite(id, t, info.largura, info.altura))
    })
}

/// Tira o `Sprite` da entidade.
///
/// # Safety
/// `e` é um handle válido.
#[no_mangle]
pub unsafe extern "C" fn ef_sprite_remover(e: *mut Editor, id: u64) -> c_int {
    com(e, |ed| editar(ed, |d| d.remover_sprite(id)))
}

/// Origem do sprite, de 0 a 1 em cada eixo.
///
/// # Safety
/// `e` é um handle válido.
#[no_mangle]
pub unsafe extern "C" fn ef_sprite_origem(e: *mut Editor, id: u64, x: f64, y: f64) -> c_int {
    com(e, |ed| editar(ed, |d| d.definir_sprite_origem(id, x, y)))
}

/// Espelhamentos do sprite (`!= 0` liga).
///
/// # Safety
/// `e` é um handle válido.
#[no_mangle]
pub unsafe extern "C" fn ef_sprite_flip(e: *mut Editor, id: u64, fx: c_int, fy: c_int) -> c_int {
    com(e, |ed| {
        editar(ed, |d| d.definir_sprite_flip(id, fx != 0, fy != 0))
    })
}

/// `Transform.escala` (uniforme, > 0) de uma entidade com `Sprite`.
///
/// # Safety
/// `e` é um handle válido.
#[no_mangle]
pub unsafe extern "C" fn ef_sprite_escala(e: *mut Editor, id: u64, escala: f64) -> c_int {
    com(e, |ed| editar(ed, |d| d.definir_escala(id, escala)))
}

/// Dados do sprite em `out[0..6]` (doubles): `[tem (0/1), origem_x, origem_y, flip_x, flip_y, escala]`. Sem `Sprite`,
/// `tem = 0` e o resto é o padrão. `cap` precisa ser >= 6.
///
/// # Safety
/// `e` válido; `out` aponta para `cap` doubles graváveis.
#[no_mangle]
pub unsafe extern "C" fn ef_sprite_info(
    e: *mut Editor,
    id: u64,
    out: *mut f64,
    cap: usize,
) -> c_int {
    if out.is_null() || cap < 6 {
        return EF_ARGUMENTO;
    }
    com(e, |ed| {
        let a = match ed.doc.sprite(id) {
            Some(s) => [
                1.0,
                s.origem.0,
                s.origem.1,
                f64::from(u8::from(s.flip_x)),
                f64::from(u8::from(s.flip_y)),
                s.escala,
            ],
            None => [0.0, 0.5, 0.5, 0.0, 0.0, 1.0],
        };
        std::ptr::copy_nonoverlapping(a.as_ptr(), out, 6);
        Ok(())
    })
}

/// Caminho do asset do sprite da entidade no buffer `texto` (vazio se não tem `Sprite`).
///
/// # Safety
/// `e` válido; `out_dados` e `out_len` apontam para memória gravável do tipo certo.
#[no_mangle]
pub unsafe extern "C" fn ef_sprite_arquivo(
    e: *mut Editor,
    id: u64,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        ed.texto = ed
            .doc
            .sprite(id)
            .map(|s| s.arquivo.into_bytes())
            .unwrap_or_default();
        *out_dados = ed.texto.as_ptr();
        *out_len = ed.texto.len();
        Ok(())
    })
}

/// Muda o Pai de `id` sem mexer na posição visual; `pai == 0` tira a entidade do pai (vira raiz). `EF_RECUSADO` para
/// ciclo, pai inexistente ou sem `Transform`, ou entidade inexistente.
///
/// # Safety
/// `e` é um handle válido criado por `ef_novo` e ainda não liberado.
#[no_mangle]
pub unsafe extern "C" fn ef_definir_pai(e: *mut Editor, id: u64, pai: u64) -> c_int {
    com(e, |ed| {
        let p = if pai == 0 { None } else { Some(pai) };
        editar(ed, |d| d.definir_pai(id, p))
    })
}

/// Operações do modo avançado, numa só porta. `a` e `b` são textos UTF-8 (o significado depende de `op`); o resultado
/// (se houver) fica no buffer `texto`.
///
/// | op | faz                                                   | a            | b          | resultado          |
/// |----|-------------------------------------------------------|--------------|------------|--------------------|
/// | 0  | componentes avançados da entidade `id`                | -            | -          | JSON `{nome: valor}` |
/// | 1  | cria/troca o componente                               | nome         | JSON       | -                  |
/// | 2  | remove o componente                                   | nome         | -          | -                  |
/// | 3  | `estado` da cena                                      | -            | -          | JSON               |
/// | 4  | define a chave de `estado` (`b` vazio remove)         | chave        | JSON       | -                  |
/// | 5  | lista os scripts                                      | -            | -          | um nome por linha  |
/// | 6  | lê um script                                          | nome         | -          | texto              |
/// | 7  | grava um script                                       | nome         | texto      | -                  |
/// | 8  | importa arquivo (categoria sons/fontes/scripts)       | categoria    | caminho    | caminho em assets/ |
/// | 9  | `Sprite.quadro` (`b` vazio remove)                    | "w,h" ou ""  | -          | -                  |
/// | 11 | cria um script novo (recusa nome existente)           | nome         | texto      | -                  |
/// | 12 | cria um mapa (entidade sem retângulo)                 | JSON `Tiles` | -          | id novo            |
/// | 10 | lê o `Sprite.quadro`                                  | -            | -          | "w,h" ou vazio     |
///
/// # Safety
/// `e` válido; `a_p`/`b_p` apontam para `a_n`/`b_n` bytes legíveis; `out_dados` e `out_len` para memória gravável.
#[no_mangle]
#[allow(clippy::too_many_arguments)]
pub unsafe extern "C" fn ef_avancado(
    e: *mut Editor,
    op: c_int,
    id: u64,
    a_p: *const u8,
    a_n: usize,
    b_p: *const u8,
    b_n: usize,
    out_dados: *mut *const u8,
    out_len: *mut usize,
) -> c_int {
    if out_dados.is_null() || out_len.is_null() {
        return EF_ARGUMENTO;
    }
    *out_dados = std::ptr::null();
    *out_len = 0;
    com(e, |ed| {
        let a = texto(a_p, a_n).ok_or((EF_ARGUMENTO, "texto inválido".to_string()))?;
        let b = texto(b_p, b_n).ok_or((EF_ARGUMENTO, "texto inválido".to_string()))?;
        let json = |t: &str| -> Result<Value, (c_int, String)> {
            serde_json::from_str(t).map_err(|er| {
                (
                    EF_RECUSADO,
                    format!(
                        "JSON inválido na linha {}, coluna {}",
                        er.line(),
                        er.column()
                    ),
                )
            })
        };
        let saida: Option<String> = match op {
            0 => Some(recusa(ed.doc.componentes_avancados(id))?.to_string()),
            1 => {
                let v = json(b)?;
                editar(ed, |d| d.definir_componente(id, a, v))?;
                None
            }
            2 => {
                editar(ed, |d| d.remover_componente(id, a))?;
                None
            }
            3 => Some(ed.doc.estado_json().to_string()),
            4 => {
                let v = if b.trim().is_empty() {
                    None
                } else {
                    Some(json(b)?)
                };
                editar(ed, |d| d.definir_estado(a, v))?;
                None
            }
            5 => Some(recusa(projeto_atual(ed)?.listar_scripts())?.join("\n")),
            6 => Some(recusa(projeto_atual(ed)?.ler_script(a))?),
            7 => {
                recusa(projeto_atual(ed)?.gravar_script(a, b))?;
                None
            }
            8 => Some(recusa(
                projeto_atual(ed)?.importar_arquivo(&PathBuf::from(b), a),
            )?),
            11 => {
                recusa(projeto_atual(ed)?.criar_script(a, b))?;
                None
            }
            9 => {
                let q = if a.trim().is_empty() {
                    None
                } else {
                    let (w, h) = a
                        .split_once(',')
                        .and_then(|(w, h)| Some((w.trim().parse().ok()?, h.trim().parse().ok()?)))
                        .ok_or((EF_ARGUMENTO, "quadro precisa ser \"w,h\"".to_string()))?;
                    Some((w, h))
                };
                editar(ed, |d| d.definir_sprite_quadro(id, q))?;
                None
            }
            10 => Some(
                ed.doc
                    .sprite(id)
                    .and_then(|s| s.quadro)
                    .map(|(w, h)| format!("{w},{h}"))
                    .unwrap_or_default(),
            ),
            12 => {
                let v = json(a)?;
                Some(editar(ed, |d| d.criar_mapa(v))?.to_string())
            }
            13 => Some(tela_do_jogo(ed).to_string()),
            14 => Some(projeto_atual(ed)?.listar_modelos().join("\n")),
            15 => {
                let l = recusa(ed.doc.arvore(id))?;
                recusa(projeto_atual(ed)?.gravar_modelo(a, Value::Array(l), b == "trocar"))?;
                None
            }
            16 => {
                let (x, y) = ponto(b)?;
                let l = recusa(projeto_atual(ed)?.ler_modelo(a))?;
                Some(editar(ed, |d| d.inserir(l, x, y, Some(a)))?.to_string())
            }
            17 => {
                recusa(projeto_atual(ed)?.excluir_modelo(a))?;
                None
            }
            18 => {
                recusa(projeto_atual(ed)?.exportar_modelo(a, &PathBuf::from(b)))?;
                None
            }
            19 => Some(recusa(
                projeto_atual(ed)?.importar_modelo(&PathBuf::from(a)),
            )?),
            20 => Some(Value::Array(recusa(ed.doc.arvore(id))?).to_string()),
            21 => {
                let ((x, y), l) = (ponto(b)?, json(a)?);
                Some(editar(ed, |d| d.inserir(l, x, y, None))?.to_string())
            }
            22 => {
                let l = recusa(projeto_atual(ed)?.ler_modelo(a))?;
                Some(editar(ed, |d| d.atualizar_copias(a, l))?.to_string())
            }
            23 => Some(ed.doc.copias_de(a).len().to_string()),
            24 => Some(ed.doc.json().to_string()),
            25 => Some(projeto_atual(ed)?.todos_os_assets().join("\n")),
            26 => {
                let mut l = recusa(projeto_atual(ed)?.quem_usa(a, ed.cena.as_deref()))?;
                if ed.doc.cita_arquivo(a) {
                    l.insert(0, "esta cena".into());
                }
                Some(l.join("\n"))
            }
            27 => {
                let novo = recusa(projeto_atual(ed)?.renomear_arquivo(a, b, ed.cena.as_deref()))?;
                recusa(ed.doc.trocar_arquivo(a, &novo))?;
                no_historico(ed, |v| editor_core::trocar_arquivo(v, a, &novo));
                Some(novo)
            }
            28 => {
                recusa(projeto_atual(ed)?.excluir_arquivo(a, ed.cena.as_deref()))?;
                recusa(ed.doc.soltar_arquivo(a))?;
                no_historico(ed, |v| editor_core::soltar_arquivo(v, a));
                None
            }
            _ => return Err((EF_ARGUMENTO, "operação desconhecida".to_string())),
        };
        if let Some(t) = saida {
            ed.texto = t.into_bytes();
            *out_dados = ed.texto.as_ptr();
            *out_len = ed.texto.len();
        }
        Ok(())
    })
}
