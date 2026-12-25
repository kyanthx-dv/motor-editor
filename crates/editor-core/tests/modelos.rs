//! Modelos: guardar, pôr no mapa, atualizar cópias, exportar num arquivo e trazer para outro projeto.
use editor_core::{Documento, Projeto};
use serde_json::{json, Value};
use std::fs;
use std::path::PathBuf;

fn projeto(nome: &str) -> (PathBuf, Projeto) {
    let pasta = std::env::temp_dir().join(format!("veyra-modelos-{}-{nome}", std::process::id()));
    let _ = fs::remove_dir_all(&pasta);
    fs::create_dir_all(&pasta).unwrap();
    let p = Projeto::criar(&pasta, "Jogo").unwrap();
    (pasta, p)
}

fn arvore() -> Value {
    json!([
        {"id": 4, "nome": "arvore", "Transform": {"x": 100, "y": 50}, "Sprite": {"arquivo": "sprites/a.png"},
         "Script": {"arquivo": "scripts/a.luau"}},
        {"id": 9, "nome": "copa", "Transform": {"x": 100, "y": 20}, "Pai": {"id": 4, "dx": 0, "dy": -30}}
    ])
}

fn asset(p: &Projeto, nome: &str, dados: &[u8]) {
    let c = p.raiz().join("assets").join(nome);
    fs::create_dir_all(c.parent().unwrap()).unwrap();
    fs::write(c, dados).unwrap();
}

fn asset_lido(p: &Projeto, nome: &str) -> String {
    fs::read_to_string(p.raiz().join("assets").join(nome)).unwrap()
}

#[test]
fn guardar_por_no_mapa_e_atualizar_as_copias() {
    let (pasta, p) = projeto("mapa");
    let mut d = Documento::novo();
    d.criar_retangulo("chao", 0.0, 0.0).unwrap();
    let raiz = d.inserir(arvore(), 10.0, 200.0, None).unwrap();
    let l = d.arvore(raiz).unwrap();
    assert_eq!(l[1]["Transform"]["y"], 170.0);
    assert_eq!(l[1]["Pai"]["id"], raiz);
    p.gravar_modelo("arvore", json!(l), false).unwrap();
    assert!(p.gravar_modelo("Arvore", json!(l), false).is_err());
    assert_eq!(p.listar_modelos(), ["arvore"]);

    let m = p.ler_modelo("arvore").unwrap();
    let a = d.inserir(m.clone(), 300.0, 0.0, Some("arvore")).unwrap();
    d.inserir(m, 400.0, 5.0, Some("arvore")).unwrap();
    assert_eq!(d.copias_de("arvore").len(), 2);
    let mut novo = l.clone();
    novo[0]["cor"] = json!(7);
    novo.truncate(1);
    assert_eq!(d.atualizar_copias("arvore", json!(novo)).unwrap(), 2);
    // chão, a original com a copa e as duas cópias, agora sem copa
    assert_eq!(d.len(), 5);
    let depois = d.arvore(a).unwrap();
    assert_eq!(depois.len(), 1);
    assert_eq!(depois[0]["Transform"]["x"], 300.0);
    assert_eq!(depois[0]["cor"], 7);
    // O componente `Modelo` esconderia o objeto no jogo.
    assert!(!d.json().to_string().contains("\"Modelo\""));
    assert_eq!(d.arvore(raiz).unwrap().len(), 2);

    let pac = pasta.join("pacote");
    fs::create_dir_all(&pac).unwrap();
    fs::write(
        pac.join("cena.json"),
        r#"{"formato":1,"estado":{},"entidades":[]}"#,
    )
    .unwrap();
    p.exportar_modelos(&pac).unwrap();
    let c: Value =
        serde_json::from_str(&fs::read_to_string(pac.join("cena.json")).unwrap()).unwrap();
    assert_eq!(c["estado"]["modelos"]["arvore"][1]["nome"], "copa");
    fs::remove_dir_all(pasta).unwrap();
}

#[test]
fn um_arquivo_leva_tudo_e_nao_troca_nada_do_outro_projeto() {
    let (pa, a) = projeto("de");
    let (pb, b) = projeto("para");
    asset(&a, "sprites/a.png", &[0, 1, 2, 250, 251]);
    asset(&a, "sprites/outra.png", b"nao vai");
    asset(&a, "sons/tiro.wav", b"som");
    asset(
        &a,
        "scripts/a.luau",
        b"e:clonar(\"bala\", 1, 2) e:tocar(\"sons/tiro.wav\")",
    );
    a.gravar_modelo("arvore", arvore(), false).unwrap();
    a.gravar_modelo(
        "bala",
        json!([{"id": 1, "nome": "bala", "Transform": {"x": 0, "y": 0}}]),
        false,
    )
    .unwrap();
    let arq = pa.join("arvore.veyra");
    a.exportar_modelo("arvore", &arq).unwrap();
    assert!(!fs::read_to_string(&arq).unwrap().contains("outra.png"));

    // O outro projeto já tem uma imagem e um modelo com estes nomes, mas diferentes.
    asset(&b, "sprites/a.png", b"minha");
    b.gravar_modelo(
        "bala",
        json!([{"id": 1, "nome": "outra", "Transform": {"x": 0, "y": 0}}]),
        false,
    )
    .unwrap();
    assert_eq!(b.importar_modelo(&arq).unwrap(), "arvore");
    assert_eq!(b.listar_modelos(), ["arvore", "bala", "bala_2"]);
    assert_eq!(asset_lido(&b, "sprites/a.png"), "minha");
    assert_eq!(
        fs::read(b.raiz().join("assets/sprites/a_2.png")).unwrap(),
        [0, 1, 2, 250, 251]
    );
    assert_eq!(
        b.ler_modelo("arvore").unwrap()[0]["Sprite"]["arquivo"],
        "sprites/a_2.png"
    );
    assert!(asset_lido(&b, "scripts/a.luau").contains("clonar(\"bala_2\""));
    // De novo: vira outro modelo, sem repetir os arquivos iguais.
    assert_eq!(b.importar_modelo(&arq).unwrap(), "arvore_2");

    for ruim in [
        "../fora.png",
        "sprites/../../x.png",
        "scripts/a.exe",
        "x.png",
        "sprites/.a.png",
    ] {
        let v = json!({"veyra_modelo": 1, "nome": "m", "modelos": {"m": arvore()}, "arquivos": {ruim: "AAAA"}});
        fs::write(&arq, v.to_string()).unwrap();
        assert!(b.importar_modelo(&arq).is_err(), "{ruim}");
    }
    assert!(b.importar_modelo(&pb.join("nada")).is_err());
    fs::remove_dir_all(pa).unwrap();
    fs::remove_dir_all(pb).unwrap();
}

#[test]
fn renomear_a_cena_acerta_scripts_blocos_e_regras() {
    let (pasta, p) = projeto("cenas");
    p.criar_script(
        "a.luau",
        "e:ir_para(\"caverna\", \"fade\")\n--[==[VEYRA_BLOCOS {\"t\":\"cena\",\"n\":\"caverna\"}]==]\nfalar(\"caverna\")",
    )
    .unwrap();
    fs::write(
        p.caminho_cena("outra"),
        r#"{"formato":1,"estado":{"regras":[{"fazer":[{"ir_para":{"cena":"caverna"}}]}]},"entidades":[]}"#,
    )
    .unwrap();
    p.acertar_quem_vai_para("caverna", "gruta", None).unwrap();
    let t = p.ler_script("a.luau").unwrap();
    assert!(
        t.contains("ir_para(\"gruta\"") && t.contains("\"n\":\"gruta\""),
        "{t}"
    );
    assert!(t.contains("falar(\"caverna\")"), "a fala não muda");
    assert!(fs::read_to_string(p.caminho_cena("outra"))
        .unwrap()
        .contains("gruta"));
    fs::remove_dir_all(pasta).unwrap();
}

#[test]
fn renomear_e_apagar_arquivo_acertam_quem_usa() {
    let (pasta, p) = projeto("arquivos");
    asset(&p, "sprites/a.png", b"x");
    asset(&p, "sprites/b.png", b"y");
    p.criar_script("a.luau", "e:trocar_sprite(\"sprites/a.png\")")
        .unwrap();
    p.gravar_modelo("arvore", arvore(), false).unwrap();
    let cena = r#"{"formato":1,"estado":{"scripts":["scripts/a.luau"]},"entidades":[{"id":1,"nome":"n","Script":{"arquivo":"scripts/a.luau"},"Sprite":{"arquivo":"sprites/a.png"}}]}"#;
    fs::write(p.caminho_cena("outra"), cena).unwrap();
    assert_eq!(
        p.quem_usa("sprites/a.png", None).unwrap(),
        ["cena outra", "modelo arvore", "script a.luau"]
    );
    assert!(
        p.renomear_arquivo("sprites/a.png", "B", None).is_err(),
        "já existe"
    );
    assert!(p.renomear_arquivo("sprites/a.png", "../x", None).is_err());
    assert!(p.renomear_arquivo("sprites/nada.png", "x", None).is_err());
    assert_eq!(
        p.renomear_arquivo("sprites/a.png", "novo.png", None)
            .unwrap(),
        "sprites/novo.png"
    );
    assert_eq!(p.quem_usa("sprites/novo.png", None).unwrap().len(), 3);
    assert!(p.quem_usa("sprites/a.png", None).unwrap().is_empty());

    p.excluir_arquivo("scripts/a.luau", None).unwrap();
    assert!(p.listar_scripts().unwrap().is_empty());
    let t = fs::read_to_string(p.caminho_cena("outra")).unwrap();
    assert!(
        !t.contains("a.luau") && t.contains("sprites/novo.png"),
        "{t}"
    );
    assert!(
        p.raiz().join(".lixeira/1-scripts-a.luau").exists(),
        "dá para buscar de volta"
    );
    fs::remove_dir_all(pasta).unwrap();
}

#[test]
fn apagar_a_imagem_de_uma_camada_deixa_a_camada() {
    let (pasta, p) = projeto("camadas");
    asset(&p, "sprites/ceu.png", b"x");
    let cena = r#"{"formato":1,"estado":{"camadas":[{"id":"ceu","itens":[{"forma":"imagem","arquivo":"sprites/ceu.png","x":0,"y":0,"w":1,"h":1}]}]},"entidades":[]}"#;
    fs::write(p.caminho_cena("outra"), cena).unwrap();
    p.excluir_arquivo("sprites/ceu.png", None).unwrap();
    let t = fs::read_to_string(p.caminho_cena("outra")).unwrap();
    assert!(
        !t.contains("ceu.png") && t.contains("\"id\": \"ceu\""),
        "{t}"
    );
    fs::remove_dir_all(pasta).unwrap();
}
