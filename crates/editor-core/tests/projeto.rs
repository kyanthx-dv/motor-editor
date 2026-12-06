//! Formato de projeto: criar, abrir, recusar o inválido e lista de recentes.
use editor_core::{nome_de_arquivo_valido, Documento, Projeto, Recentes};
use serde_json::{json, Value};
use std::fs;

fn lido(p: &std::path::Path) -> Value {
    serde_json::from_str(&fs::read_to_string(p).unwrap()).unwrap()
}

#[test]
fn criar_gera_exatamente_a_estrutura_combinada() {
    let t = tempfile::tempdir().unwrap();
    let p = Projeto::criar(t.path(), "MeuProjeto").unwrap();
    let raiz = t.path().join("MeuProjeto");
    assert_eq!(p.raiz(), raiz);
    assert_eq!(p.nome(), "MeuProjeto");
    assert_eq!(p.cena_inicial(), "principal");
    assert_eq!(
        lido(&raiz.join("projeto.json")),
        json!({ "versao": 1, "nome": "MeuProjeto", "cena_inicial": "principal" })
    );
    assert!(raiz.join("assets").is_dir());
    let mut filhos: Vec<_> = fs::read_dir(&raiz)
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .collect();
    filhos.sort();
    assert_eq!(filhos, ["assets", "cenas", "projeto.json"]);
    let cenas: Vec<_> = fs::read_dir(raiz.join("cenas")).unwrap().collect();
    assert_eq!(cenas.len(), 1);
    let d = Documento::abrir(&raiz.join("cenas/principal.json")).unwrap();
    assert!(d.is_empty() && !d.alterado());
    assert_eq!(p.abrir_cena_inicial().unwrap().len(), 0);
}

#[test]
fn abrir_devolve_o_mesmo_projeto_e_nao_altera_a_pasta() {
    let t = tempfile::tempdir().unwrap();
    let criado = Projeto::criar(t.path(), "Jogo").unwrap();
    let antes = fs::read(t.path().join("Jogo/projeto.json")).unwrap();
    let cena_antes = fs::read(t.path().join("Jogo/cenas/principal.json")).unwrap();
    let aberto = Projeto::abrir(&t.path().join("Jogo")).unwrap();
    assert_eq!(aberto, criado);
    assert_eq!(fs::read(t.path().join("Jogo/projeto.json")).unwrap(), antes);
    assert_eq!(
        fs::read(t.path().join("Jogo/cenas/principal.json")).unwrap(),
        cena_antes
    );
    assert_eq!(
        aberto.caminho_cena_inicial(),
        t.path().join("Jogo/cenas/principal.json")
    );
}

#[test]
fn nomes_invalidos_sao_recusados() {
    let t = tempfile::tempdir().unwrap();
    let longo = "a".repeat(65);
    for ruim in [
        "",
        "a/b",
        "a\\b",
        "..",
        ".",
        ".oculto",
        "nome.",
        "nome ",
        " nome",
        "a:b",
        "a*b",
        "a?b",
        "a\"b",
        "a<b",
        "a>b",
        "a|b",
        "CON",
        "con",
        "Nul.txt",
        "COM1",
        "lpt9",
        "a\nb",
        longo.as_str(),
    ] {
        assert!(
            nome_de_arquivo_valido(ruim).is_err(),
            "{ruim:?} deveria ser recusado"
        );
        assert!(Projeto::criar(t.path(), ruim).is_err(), "{ruim:?}");
    }
    for bom in [
        "Jogo", "meu jogo", "Jogo-2", "ação_1", "COM10", "COM0", "a.b",
    ] {
        assert!(
            nome_de_arquivo_valido(bom).is_ok(),
            "{bom:?} deveria ser aceito"
        );
    }
    assert_eq!(
        fs::read_dir(t.path()).unwrap().count(),
        0,
        "nada foi criado"
    );
}

#[test]
fn destino_existente_so_se_estiver_vazio_e_pai_precisa_existir() {
    let t = tempfile::tempdir().unwrap();
    fs::create_dir(t.path().join("Cheia")).unwrap();
    fs::write(t.path().join("Cheia/algo.txt"), "x").unwrap();
    assert!(Projeto::criar(t.path(), "Cheia")
        .unwrap_err()
        .contains("não está vazia"));
    assert_eq!(
        fs::read_to_string(t.path().join("Cheia/algo.txt")).unwrap(),
        "x"
    );
    fs::create_dir(t.path().join("Vazia")).unwrap();
    assert!(Projeto::criar(t.path(), "Vazia").is_ok());
    assert!(Projeto::criar(&t.path().join("nao_existe"), "X")
        .unwrap_err()
        .contains("não existe"));
    // criar duas vezes o mesmo projeto recusa a segunda
    Projeto::criar(t.path(), "Uma").unwrap();
    assert!(Projeto::criar(t.path(), "Uma").is_err());
}

#[test]
fn abrir_recusa_projetos_invalidos_com_mensagem() {
    let t = tempfile::tempdir().unwrap();
    let nova = |nome: &str, projeto: Option<&str>, com_cena: bool| {
        let d = t.path().join(nome);
        fs::create_dir_all(d.join("cenas")).unwrap();
        if com_cena {
            fs::write(d.join("cenas/principal.json"), "{}").unwrap();
        }
        if let Some(p) = projeto {
            fs::write(d.join("projeto.json"), p).unwrap();
        }
        d
    };
    let ok = r#"{"versao":1,"nome":"X","cena_inicial":"principal"}"#;
    assert!(Projeto::abrir(&t.path().join("nao_existe"))
        .unwrap_err()
        .contains("não parece um projeto"));
    assert!(Projeto::abrir(&nova("sem_json", None, true))
        .unwrap_err()
        .contains("não parece um projeto"));
    assert!(Projeto::abrir(&nova("lixo", Some("{ nao é json"), true))
        .unwrap_err()
        .contains("inválido na linha"));
    assert!(Projeto::abrir(&nova(
        "futuro",
        Some(r#"{"versao":2,"nome":"X","cena_inicial":"principal"}"#),
        true
    ))
    .unwrap_err()
    .contains("versão 2"));
    assert!(Projeto::abrir(&nova(
        "v0",
        Some(r#"{"versao":0,"nome":"X","cena_inicial":"principal"}"#),
        true
    ))
    .is_err());
    assert!(Projeto::abrir(&nova(
        "sem_versao",
        Some(r#"{"nome":"X","cena_inicial":"principal"}"#),
        true
    ))
    .unwrap_err()
    .contains("versao"));
    assert!(Projeto::abrir(&nova(
        "sem_nome",
        Some(r#"{"versao":1,"cena_inicial":"principal"}"#),
        true
    ))
    .unwrap_err()
    .contains("nome"));
    assert!(Projeto::abrir(&nova(
        "sem_inicial",
        Some(r#"{"versao":1,"nome":"X"}"#),
        true
    ))
    .unwrap_err()
    .contains("cena_inicial"));
    assert!(Projeto::abrir(&nova(
        "fora",
        Some(r#"{"versao":1,"nome":"X","cena_inicial":"../fora"}"#),
        true
    ))
    .unwrap_err()
    .contains("inválida"));
    assert!(Projeto::abrir(&nova("sem_cena", Some(ok), false))
        .unwrap_err()
        .contains("não existe"));
    let sem_pasta = t.path().join("sem_cenas");
    fs::create_dir_all(&sem_pasta).unwrap();
    fs::write(sem_pasta.join("projeto.json"), ok).unwrap();
    assert!(Projeto::abrir(&sem_pasta).unwrap_err().contains("cenas/"));
    assert!(Projeto::abrir(&nova("bom", Some(ok), true)).is_ok());
}

#[test]
fn recentes_ordem_duplicata_limite_e_persistencia() {
    let t = tempfile::tempdir().unwrap();
    let arq = t.path().join("config/recentes.json");
    let mut r = Recentes::abrir(&arq);
    assert!(r.listar().is_empty());
    let projetos: Vec<_> = (0..12)
        .map(|i| Projeto::criar(t.path(), &format!("P{i}")).unwrap())
        .collect();
    for p in &projetos {
        r.registrar(p.raiz()).unwrap();
    }
    let l = r.listar();
    assert_eq!(l.len(), 10, "limite de 10");
    assert_eq!(l[0].nome, "P11");
    assert_eq!(l[9].nome, "P2");
    assert!(l.iter().all(|e| e.existe));
    // reabrir um antigo traz ao topo, sem duplicar
    r.registrar(projetos[5].raiz()).unwrap();
    let l = r.listar();
    assert_eq!(l.len(), 10);
    assert_eq!(l[0].nome, "P5");
    assert_eq!(l.iter().filter(|e| e.nome == "P5").count(), 1);
    // persistência
    let r2 = Recentes::abrir(&arq);
    assert_eq!(r2.listar(), l);
}

#[test]
fn recentes_marca_ausente_remove_e_aguenta_arquivo_corrompido() {
    let t = tempfile::tempdir().unwrap();
    let arq = t.path().join("recentes.json");
    let p = Projeto::criar(t.path(), "Some").unwrap();
    let mut r = Recentes::abrir(&arq);
    r.registrar(p.raiz()).unwrap();
    fs::remove_dir_all(p.raiz()).unwrap();
    let l = r.listar();
    assert_eq!(l.len(), 1);
    assert!(!l[0].existe);
    assert_eq!(l[0].nome, "Some", "sem projeto.json usa o nome da pasta");
    r.remover(p.raiz()).unwrap();
    assert!(r.listar().is_empty());
    fs::write(&arq, "isso não é json").unwrap();
    assert!(Recentes::abrir(&arq).listar().is_empty());
    fs::write(&arq, r#"{"nao":"lista"}"#).unwrap();
    assert!(Recentes::abrir(&arq).listar().is_empty());
}
