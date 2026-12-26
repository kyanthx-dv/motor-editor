//! Várias cenas por projeto: listar, criar, renomear, excluir com proteção, cena inicial e erros de escrita.
use editor_core::{Documento, Projeto};
use serde_json::{json, Value};
use std::fs;
use std::path::Path;

fn lido(p: &Path) -> Value {
    serde_json::from_str(&fs::read_to_string(p).unwrap()).unwrap()
}

fn projeto() -> (tempfile::TempDir, Projeto) {
    let t = tempfile::tempdir().unwrap();
    let p = Projeto::criar(t.path(), "Jogo").unwrap();
    (t, p)
}

fn sem_tmp(raiz: &Path) {
    for pasta in [raiz.to_path_buf(), raiz.join("cenas")] {
        for e in fs::read_dir(pasta).unwrap() {
            let n = e.unwrap().file_name().to_string_lossy().into_owned();
            assert!(!n.ends_with(".tmp"), "sobrou arquivo temporário: {n}");
        }
    }
}

#[test]
fn projeto_com_varias_cenas_lista_em_ordem_e_abre_cada_uma() {
    let (_t, p) = projeto();
    assert_eq!(p.listar_cenas().unwrap(), ["principal"]);
    p.criar_cena("menu").unwrap();
    p.criar_cena("fase-01").unwrap();
    p.criar_cena("Fase-02").unwrap();
    assert_eq!(
        p.listar_cenas().unwrap(),
        ["fase-01", "Fase-02", "menu", "principal"]
    );
    for n in ["menu", "fase-01", "Fase-02", "principal"] {
        let d = p.abrir_cena(n).unwrap();
        assert!(d.is_empty() && !d.alterado());
    }
    // Cada cena é um arquivo independente: salvar uma não toca nas outras.
    let mut d = p.abrir_cena("menu").unwrap();
    d.criar_retangulo("botao", 100.0, 80.0).unwrap();
    let antes = fs::read(p.caminho_cena("principal")).unwrap();
    d.salvar(&p.caminho_cena("menu")).unwrap();
    assert_eq!(fs::read(p.caminho_cena("principal")).unwrap(), antes);
    assert_eq!(p.abrir_cena("menu").unwrap().len(), 1);
    assert_eq!(p.abrir_cena("fase-01").unwrap().len(), 0);
    // Arquivos que não são cena não aparecem.
    fs::write(p.raiz().join("cenas/notas.txt"), "x").unwrap();
    fs::write(p.raiz().join("cenas/lixo.json.tmp"), "x").unwrap();
    fs::create_dir(p.raiz().join("cenas/pasta.json")).unwrap();
    assert_eq!(p.listar_cenas().unwrap().len(), 4);
}

#[test]
fn nomes_invalidos_e_duplicados_sao_recusados_sem_escrever_nada() {
    let (t, p) = projeto();
    let longo = "a".repeat(65);
    for ruim in [
        "",
        "..",
        ".",
        "../fora",
        "a/b",
        "a\\b",
        "C:x",
        "x:y",
        "con",
        "NUL",
        "com1",
        "fim.",
        " espaco",
        ".oculta",
        "a*b",
        longo.as_str(),
    ] {
        assert!(p.criar_cena(ruim).is_err(), "devia recusar {ruim:?}");
        assert!(p.abrir_cena(ruim).is_err(), "devia recusar abrir {ruim:?}");
        assert!(p.caminho_cena_valido(ruim).is_err());
    }
    assert_eq!(p.listar_cenas().unwrap(), ["principal"]);
    // Nada foi escrito fora de cenas/ (nem dentro).
    let mut raiz: Vec<_> = fs::read_dir(t.path().join("Jogo"))
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .collect();
    raiz.sort();
    assert_eq!(raiz, ["assets", "cenas", "projeto.json"]);
    assert_eq!(fs::read_dir(t.path()).unwrap().count(), 1);
    // Duplicada, inclusive só com maiúsculas diferentes.
    p.criar_cena("menu").unwrap();
    assert!(p.criar_cena("menu").is_err());
    assert!(p.criar_cena("MENU").is_err());
    assert!(p.criar_cena("Principal").is_err());
    let mut p = p;
    assert!(p.renomear_cena("menu", "").is_err());
    assert!(p.renomear_cena("menu", "../x").is_err());
    assert!(p.renomear_cena("menu", "principal").is_err());
    assert!(p.renomear_cena("menu", "PRINCIPAL").is_err());
    assert!(p.renomear_cena("menu", "menu").is_err());
    assert!(p.renomear_cena("nao-existe", "x").is_err());
    assert!(p.renomear_cena("../principal", "x").is_err());
    assert_eq!(p.listar_cenas().unwrap(), ["menu", "principal"]);
}

#[test]
fn renomear_cena_comum_nao_mexe_no_projeto_json() {
    let (_t, mut p) = projeto();
    p.criar_cena("fase-01").unwrap();
    let mut d = p.abrir_cena("fase-01").unwrap();
    d.criar_retangulo("a", 10.0, 10.0).unwrap();
    d.salvar(&p.caminho_cena("fase-01")).unwrap();
    let proj_antes = fs::read(p.raiz().join("projeto.json")).unwrap();
    p.renomear_cena("fase-01", "fase-um").unwrap();
    assert_eq!(p.listar_cenas().unwrap(), ["fase-um", "principal"]);
    assert_eq!(p.abrir_cena("fase-um").unwrap().len(), 1);
    assert!(p.abrir_cena("fase-01").is_err());
    assert_eq!(fs::read(p.raiz().join("projeto.json")).unwrap(), proj_antes);
    assert_eq!(p.cena_inicial(), "principal");
    sem_tmp(p.raiz());
}

#[test]
fn renomear_a_cena_inicial_atualiza_o_projeto_json_e_reabre() {
    let (_t, mut p) = projeto();
    p.renomear_cena("principal", "menu").unwrap();
    assert_eq!(p.cena_inicial(), "menu");
    assert_eq!(
        lido(&p.raiz().join("projeto.json")),
        json!({ "versao": 1, "nome": "Jogo", "cena_inicial": "menu" })
    );
    assert_eq!(p.listar_cenas().unwrap(), ["menu"]);
    // Reabrir o projeto do disco dá o mesmo estado e a cena inicial existe.
    let de_novo = Projeto::abrir(p.raiz()).unwrap();
    assert_eq!(de_novo, p);
    assert!(de_novo.abrir_cena_inicial().is_ok());
    // Só mudar maiúsculas também funciona.
    let mut p = de_novo;
    p.renomear_cena("menu", "Menu").unwrap();
    assert_eq!(p.cena_inicial(), "Menu");
    assert_eq!(Projeto::abrir(p.raiz()).unwrap().cena_inicial(), "Menu");
    sem_tmp(p.raiz());
}

#[test]
fn excluir_cena_e_protegido_pela_cena_inicial() {
    let (_t, mut p) = projeto();
    // A única cena é a inicial: não pode ser excluída (o projeto nunca fica sem cenas).
    assert!(p.excluir_cena("principal").is_err());
    assert!(p.excluir_cena("PRINCIPAL").is_err());
    assert_eq!(p.listar_cenas().unwrap(), ["principal"]);
    p.criar_cena("menu").unwrap();
    // A inicial continua protegida mesmo havendo outras.
    assert!(p.excluir_cena("principal").is_err());
    assert_eq!(p.listar_cenas().unwrap(), ["menu", "principal"]);
    // Excluir uma comum funciona e não toca em mais nada.
    p.excluir_cena("menu").unwrap();
    assert_eq!(p.listar_cenas().unwrap(), ["principal"]);
    assert!(p.excluir_cena("menu").is_err(), "já não existe");
    assert!(p.excluir_cena("../projeto").is_err());
    assert!(p.raiz().join("projeto.json").is_file());
    // Trocando a inicial, a antiga deixa de ser protegida e a nova passa a ser.
    p.criar_cena("fase-01").unwrap();
    p.definir_cena_inicial("fase-01").unwrap();
    assert!(p.excluir_cena("fase-01").is_err());
    p.excluir_cena("principal").unwrap();
    assert_eq!(p.listar_cenas().unwrap(), ["fase-01"]);
    assert_eq!(Projeto::abrir(p.raiz()).unwrap().cena_inicial(), "fase-01");
}

#[test]
fn definir_cena_inicial_exige_cena_existente_e_persiste() {
    let (_t, mut p) = projeto();
    p.criar_cena("menu").unwrap();
    assert!(p.definir_cena_inicial("nada").is_err());
    assert!(p.definir_cena_inicial("../x").is_err());
    assert!(p.definir_cena_inicial("").is_err());
    assert_eq!(p.cena_inicial(), "principal");
    p.definir_cena_inicial("menu").unwrap();
    assert_eq!(p.cena_inicial(), "menu");
    assert_eq!(
        lido(&p.raiz().join("projeto.json")),
        json!({ "versao": 1, "nome": "Jogo", "cena_inicial": "menu" })
    );
    assert_eq!(p.abrir_cena_inicial().unwrap().len(), 0);
    p.definir_cena_inicial("menu").unwrap();
    // Se a cena inicial sumir do disco, abrir o projeto acusa em vez de apontar para o nada.
    fs::remove_file(p.caminho_cena("menu")).unwrap();
    assert!(Projeto::abrir(p.raiz()).is_err());
}

/// Troca o `projeto.json` por uma pasta: gravar o projeto passa a falhar de verdade, em qualquer sistema.
fn quebrar_projeto_json(p: &Projeto) {
    let arq = p.raiz().join("projeto.json");
    fs::remove_file(&arq).unwrap();
    fs::create_dir(&arq).unwrap();
}

#[test]
fn erro_ao_gravar_o_projeto_ao_renomear_a_inicial_desfaz_tudo() {
    let (_t, mut p) = projeto();
    let cena = fs::read(p.caminho_cena("principal")).unwrap();
    quebrar_projeto_json(&p);
    assert!(p.renomear_cena("principal", "menu").is_err());
    // O arquivo voltou ao nome antigo, o estado em memória não mudou e nada ficou pela metade.
    assert_eq!(p.cena_inicial(), "principal");
    assert_eq!(p.listar_cenas().unwrap(), ["principal"]);
    assert_eq!(fs::read(p.caminho_cena("principal")).unwrap(), cena);
    assert!(!p.caminho_cena("menu").exists());
    sem_tmp(p.raiz());
}

#[test]
fn erro_ao_gravar_o_projeto_ao_definir_a_inicial_nao_muda_nada() {
    let (_t, mut p) = projeto();
    p.criar_cena("menu").unwrap();
    quebrar_projeto_json(&p);
    assert!(p.definir_cena_inicial("menu").is_err());
    assert_eq!(p.cena_inicial(), "principal");
    assert_eq!(p.listar_cenas().unwrap(), ["menu", "principal"]);
    sem_tmp(p.raiz());
}

#[test]
fn erro_ao_gravar_a_cena_nao_deixa_arquivo_nem_perde_o_que_estava_salvo() {
    let (_t, p) = projeto();
    // Criar: o temporário não pode ser gravado (há uma pasta no lugar dele).
    fs::create_dir(p.raiz().join("cenas/fase.json.tmp")).unwrap();
    assert!(p.criar_cena("fase").is_err());
    assert_eq!(p.listar_cenas().unwrap(), ["principal"]);
    assert!(!p.caminho_cena("fase").exists());
    fs::remove_dir(p.raiz().join("cenas/fase.json.tmp")).unwrap();
    p.criar_cena("fase").unwrap();
    // Salvar: se falhar, o arquivo antigo continua intacto e o documento segue "não salvo".
    let mut d = p.abrir_cena("fase").unwrap();
    let id = d.criar_retangulo("a", 5.0, 5.0).unwrap();
    d.salvar(&p.caminho_cena("fase")).unwrap();
    let bom = fs::read(p.caminho_cena("fase")).unwrap();
    d.mover(id, 50.0, 60.0).unwrap();
    assert!(d.alterado());
    fs::create_dir(p.raiz().join("cenas/fase.json.tmp")).unwrap();
    assert!(d.salvar(&p.caminho_cena("fase")).is_err());
    assert!(d.alterado(), "falha ao salvar não pode limpar o não salvo");
    assert_eq!(fs::read(p.caminho_cena("fase")).unwrap(), bom);
    // Depois de resolver o problema, salvar volta a funcionar.
    fs::remove_dir(p.raiz().join("cenas/fase.json.tmp")).unwrap();
    d.salvar(&p.caminho_cena("fase")).unwrap();
    assert!(!d.alterado());
    assert_eq!(Documento::abrir(&p.caminho_cena("fase")).unwrap().len(), 1);
    sem_tmp(p.raiz());
}

#[test]
fn nomes_de_cena_precisam_ser_exatos_inclusive_maiusculas() {
    // No Windows `MENU.json` acharia `menu.json`: o nome guardado ficaria diferente do arquivo.
    let (_t, mut p) = projeto();
    p.criar_cena("menu").unwrap();
    assert!(p.abrir_cena("MENU").is_err());
    assert!(p.definir_cena_inicial("MENU").is_err());
    assert!(p.renomear_cena("MENU", "outra").is_err());
    assert!(p.excluir_cena("MENU").is_err());
    assert_eq!(p.listar_cenas().unwrap(), ["menu", "principal"]);
    assert_eq!(p.cena_inicial(), "principal");
    // projeto.json editado à mão com a caixa errada não abre.
    fs::write(
        p.raiz().join("projeto.json"),
        r#"{ "versao": 1, "nome": "Jogo", "cena_inicial": "Principal" }"#,
    )
    .unwrap();
    assert!(Projeto::abrir(p.raiz()).is_err());
}

fn gravar(p: &Projeto, cena: &str, v: Value) {
    fs::write(p.caminho_cena(cena), v.to_string()).unwrap();
}

#[test]
fn o_jogo_exportado_leva_so_as_cenas_usadas_e_junta_as_variaveis() {
    let (t, p) = projeto();
    for n in ["menu", "fase2", "fase3", "rascunho", "Com Espaço"] {
        p.criar_cena(n).unwrap();
    }
    fs::create_dir_all(p.raiz().join("assets/scripts")).unwrap();
    fs::write(
        p.raiz().join("assets/scripts/porta.luau"),
        "quando(\"tocar\", function(e) e:ir_para(\"fase2\", \"circulo\") end)",
    )
    .unwrap();
    gravar(
        &p,
        "fase2",
        json!({"formato": 1, "entidades": [], "estado": {
            "vars": {"moedas": 5, "vidas": 3, "nome": 1}, "dados": {"mochila": []},
            "sons": {"porta": "sons/porta.wav"}, "tela": {"modo": "ajustar"},
            "regras": [{"fazer": [{"ir_para": {"cena": "fase3"}}]}]}}),
    );
    let pacote = t.path().join("pacote");
    fs::create_dir_all(&pacote).unwrap();
    fs::write(
        pacote.join("cena.json"),
        json!({"formato": 1, "entidades": [], "estado": {"vars": {"moedas": 0, "nome": "Ana"}}})
            .to_string(),
    )
    .unwrap();
    p.exportar_outras_cenas(&pacote, "menu").unwrap();
    let e = &lido(&pacote.join("cena.json"))["estado"];
    assert_eq!(e["cenas"], json!(["fase2", "fase3"]));
    assert_eq!(e["nome_da_cena"], "menu");
    assert_eq!(e["vars"], json!({"moedas": 0, "nome": "Ana", "vidas": 3}));
    let mut l: Vec<_> = e["persistir"].as_array().unwrap().iter().collect();
    l.sort_by_key(|v| v.to_string());
    assert_eq!(l, ["moedas", "vidas"], "`nome` tem tipos diferentes");
    assert_eq!(e["persistir_dados"], json!(["mochila"]));
    assert_eq!(e["sons"]["porta"], "sons/porta.wav");
    let f = &lido(&pacote.join("cenas/fase2.json"))["estado"];
    assert!(f.get("sons").is_none() && f.get("tela").is_none());
    assert_eq!(
        lido(&pacote.join("cenas/fase3.json"))["estado"]["vars"]["vidas"],
        3
    );
    assert!(!pacote.join("cenas/rascunho.json").exists());
}

#[test]
fn jogo_de_uma_cena_nao_muda_na_exportacao() {
    let (t, p) = projeto();
    p.criar_cena("rascunho").unwrap();
    let texto = r#"{"formato":1,"estado":{},"entidades":[]}"#;
    fs::write(t.path().join("cena.json"), texto).unwrap();
    p.exportar_outras_cenas(t.path(), "principal").unwrap();
    assert_eq!(
        fs::read_to_string(t.path().join("cena.json")).unwrap(),
        texto
    );
    assert!(!t.path().join("cenas").exists());
}

#[test]
fn o_jogo_exportado_guarda_o_progresso_com_a_identificacao_do_projeto() {
    let (t, p) = projeto();
    let cena = r#"{"formato":1,"estado":{"vars":{"moedas":0,"nome":"Ana","x":[1]},"dados":{"mochila":[]}},"entidades":[]}"#;
    let arq = t.path().join("cena.json");
    fs::write(&arq, cena).unwrap();
    // Sem `exportar.json` nada muda.
    p.preparar_progresso(t.path()).unwrap();
    assert_eq!(fs::read_to_string(&arq).unwrap(), cena);
    fs::write(
        p.raiz().join("exportar.json"),
        r#"{"id_jogo":"meu-jogo-a1b2c3","pacote":"com.veyra.meu_jogo"}"#,
    )
    .unwrap();
    p.preparar_progresso(t.path()).unwrap();
    let e = &lido(&arq)["estado"];
    assert_eq!(e["id_jogo"], "meu-jogo-a1b2c3");
    assert_eq!(e["salvar_ao_trocar"], false);
    assert_eq!(e["persistir"], json!(["moedas", "nome"]));
    assert_eq!(e["persistir_dados"], json!(["mochila"]));
    // Um jogo que já tem a sua identificação fica como está.
    let dele = r#"{"formato":1,"estado":{"id_jogo":"antigo"},"entidades":[]}"#;
    fs::write(&arq, dele).unwrap();
    p.preparar_progresso(t.path()).unwrap();
    assert_eq!(fs::read_to_string(&arq).unwrap(), dele);
}
