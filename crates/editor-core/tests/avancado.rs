//! Modo avançado: componentes e estado em JSON, `Sprite.quadro`, scripts e arquivos de jogo do projeto.
use editor_core::{Documento, Projeto};
use serde_json::json;
use std::fs;

fn doc_com_entidade() -> (Documento, u64) {
    let mut d = Documento::novo();
    let id = d.criar_retangulo("a", 10.0, 20.0).unwrap();
    (d, id)
}

#[test]
fn componente_avancado_entra_sai_e_aparece_na_lista() {
    let (mut d, id) = doc_com_entidade();
    assert_eq!(d.componentes_avancados(id).unwrap(), json!({}));
    d.definir_componente(id, "Body", json!({"raio": 8, "massa": 1}))
        .unwrap();
    d.definir_componente(id, "Etiquetas", json!(["jogador"]))
        .unwrap();
    let c = d.componentes_avancados(id).unwrap();
    assert_eq!(c["Body"]["raio"], 8);
    assert_eq!(c["Etiquetas"], json!(["jogador"]));
    assert!(
        c.get("Transform").is_none(),
        "Transform é do painel da entidade"
    );
    assert!(d.alterado());
    d.remover_componente(id, "Body").unwrap();
    assert!(d.componentes_avancados(id).unwrap().get("Body").is_none());
    assert!(d.remover_componente(id, "Body").is_err());
}

#[test]
fn nomes_de_componente_invalidos_ou_da_interface_sao_recusados() {
    let (mut d, id) = doc_com_entidade();
    for ruim in [
        "",
        "1x",
        "a b",
        "a.b",
        "Transform",
        "Sprite",
        "Velocity",
        "Retangulo",
        "id",
        "nome",
        "Pai",
    ] {
        assert!(d.definir_componente(id, ruim, json!({})).is_err(), "{ruim}");
    }
    assert!(d.definir_componente(999, "Body", json!({})).is_err());
}

#[test]
fn estado_define_troca_e_remove_chaves() {
    let (mut d, _) = doc_com_entidade();
    assert_eq!(d.estado_json(), json!({}));
    d.definir_estado("vars", Some(json!({"pontos": 0})))
        .unwrap();
    d.definir_estado("musica", Some(json!("musica"))).unwrap();
    assert_eq!(d.estado_json()["vars"]["pontos"], 0);
    d.definir_estado("musica", None).unwrap();
    assert!(d.estado_json().get("musica").is_none());
    assert!(d.definir_estado("", Some(json!(1))).is_err());
    assert!(d.definir_estado("a-b", Some(json!(1))).is_err());
}

#[test]
fn estado_ausente_e_criado_ao_definir() {
    let mut d = Documento::de_texto(r#"{"entidades": []}"#).unwrap();
    d.definir_estado("gravidade", Some(json!({"x": 0, "y": 0})))
        .unwrap();
    assert_eq!(d.estado_json()["gravidade"]["y"], 0);
}

#[test]
fn quadro_do_sprite_define_a_caixa_de_um_quadro() {
    let (mut d, id) = doc_com_entidade();
    d.definir_sprite(id, "nave.png", 96, 24).unwrap();
    assert_eq!(d.vista(id).unwrap().w, 96);
    d.definir_sprite_quadro(id, Some((24, 24))).unwrap();
    let v = d.vista(id).unwrap();
    assert_eq!((v.w, v.h), (24, 24));
    assert_eq!(d.sprite(id).unwrap().quadro, Some((24, 24)));
    d.definir_escala(id, 2.0).unwrap();
    assert_eq!(d.vista(id).unwrap().w, 48);
    d.definir_sprite_quadro(id, None).unwrap();
    assert_eq!(d.sprite(id).unwrap().quadro, None);
    assert_eq!(d.vista(id).unwrap().w, 192);
    assert!(d.definir_sprite_quadro(id, Some((0, 8))).is_err());
    assert!(d.definir_sprite_quadro(id, Some((8, 5000))).is_err());
}

fn projeto() -> (tempfile::TempDir, Projeto) {
    let t = tempfile::tempdir().unwrap();
    let p = Projeto::criar(t.path(), "Jogo").unwrap();
    (t, p)
}

#[test]
fn scripts_criam_leem_listam_e_atualizam() {
    let (_t, p) = projeto();
    assert!(p.listar_scripts().unwrap().is_empty());
    p.gravar_script("nave.rhai", "fn a_cada_passo(e, dt) { }")
        .unwrap();
    p.gravar_script("Bala.rhai", "// bala").unwrap();
    assert_eq!(p.listar_scripts().unwrap(), ["Bala.rhai", "nave.rhai"]);
    assert_eq!(p.ler_script("Bala.rhai").unwrap(), "// bala");
    p.gravar_script("Bala.rhai", "// nova").unwrap();
    assert_eq!(p.ler_script("Bala.rhai").unwrap(), "// nova");
    let sobras: Vec<_> = fs::read_dir(p.pasta_assets().join("scripts"))
        .unwrap()
        .map(|e| e.unwrap().file_name().to_string_lossy().into_owned())
        .filter(|n| n.ends_with(".tmp"))
        .collect();
    assert!(sobras.is_empty(), "{sobras:?}");
}

#[test]
fn nomes_de_script_perigosos_ou_grandes_sao_recusados() {
    let (_t, p) = projeto();
    for ruim in [
        "",
        "a.txt",
        "../fora.rhai",
        "a/b.rhai",
        "a\\b.rhai",
        ".oculto.rhai",
        "x.rhai.",
    ] {
        assert!(p.gravar_script(ruim, "x").is_err(), "{ruim}");
        assert!(p.ler_script(ruim).is_err(), "{ruim}");
    }
    let grande = "a".repeat(editor_core::MAX_SCRIPT_BYTES + 1);
    assert!(p.gravar_script("grande.rhai", &grande).is_err());
    assert!(p.ler_script("nao_existe.rhai").is_err());
}

#[test]
fn importar_arquivo_copia_sem_sobrescrever_e_confere_a_extensao() {
    let (t, p) = projeto();
    let origem = t.path().join("tiro.wav");
    fs::write(&origem, b"RIFFxxxx").unwrap();
    assert_eq!(
        p.importar_arquivo(&origem, "sons").unwrap(),
        "sons/tiro.wav"
    );
    assert_eq!(
        fs::read(p.pasta_assets().join("sons/tiro.wav")).unwrap(),
        b"RIFFxxxx"
    );
    assert!(p
        .importar_arquivo(&origem, "sons")
        .unwrap_err()
        .contains("já existe"));
    assert!(
        p.importar_arquivo(&origem, "fontes").is_err(),
        "extensão errada para a categoria"
    );
    assert!(p.importar_arquivo(&origem, "outra").is_err());
    let fonte = t.path().join("Letra.TTF");
    fs::write(&fonte, b"ttf").unwrap();
    assert_eq!(
        p.importar_arquivo(&fonte, "fontes").unwrap(),
        "fontes/Letra.TTF"
    );
}

#[test]
fn exportar_tudo_copia_a_pasta_assets_inteira_menos_temporarios() {
    let (t, p) = projeto();
    p.gravar_script("a.rhai", "// a").unwrap();
    let wav = t.path().join("s.wav");
    fs::write(&wav, b"RIFF").unwrap();
    p.importar_arquivo(&wav, "sons").unwrap();
    fs::write(p.pasta_assets().join(".segredo.tmp"), "x").unwrap();
    let destino = t.path().join("saida");
    fs::create_dir_all(&destino).unwrap();
    p.exportar_tudo(&destino).unwrap();
    assert_eq!(
        fs::read_to_string(destino.join("assets/scripts/a.rhai")).unwrap(),
        "// a"
    );
    assert!(destino.join("assets/sons/s.wav").is_file());
    assert!(!destino.join("assets/.segredo.tmp").exists());
}

#[test]
fn criar_script_nao_sobrescreve_e_scripts_grandes_nao_entram_por_importacao() {
    let (t, p) = projeto();
    p.criar_script("nave.rhai", "// um").unwrap();
    assert!(p
        .criar_script("nave.rhai", "// dois")
        .unwrap_err()
        .contains("já existe"));
    assert!(
        p.criar_script("NAVE.rhai", "// dois").is_err(),
        "sem diferenciar maiúsculas"
    );
    assert_eq!(p.ler_script("nave.rhai").unwrap(), "// um");
    let grande = t.path().join("grande.rhai");
    fs::write(&grande, "a".repeat(editor_core::MAX_SCRIPT_BYTES + 1)).unwrap();
    assert!(p.importar_arquivo(&grande, "scripts").is_err());
}

#[cfg(unix)]
#[test]
fn assets_que_e_link_simbolico_e_recusado() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir_all(&fora).unwrap();
    let scripts = p.pasta_assets().join("scripts");
    fs::create_dir_all(p.pasta_assets()).unwrap();
    std::os::unix::fs::symlink(&fora, &scripts).unwrap();
    assert!(p.gravar_script("a.rhai", "x").is_err());
    assert!(p.criar_script("a.rhai", "x").is_err());
    assert!(
        fs::read_dir(&fora).unwrap().next().is_none(),
        "nada pode cair fora do projeto"
    );
}

#[test]
fn script_luau_tambem_vale() {
    let (_t, p) = projeto();
    p.criar_script("nave.luau", "-- um").unwrap();
    p.criar_script("bala.rhai", "// dois").unwrap();
    assert_eq!(p.listar_scripts().unwrap(), ["bala.rhai", "nave.luau"]);
    assert_eq!(p.ler_script("nave.luau").unwrap(), "-- um");
    assert!(p.criar_script("x.lua", "").is_err());
}
