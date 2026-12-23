//! Assets de sprite: importar PNG para `assets/`, listar, ler dimensões e recusar o que o contrato Sprite v1 recusa.
use editor_core::{inspecionar_png, validar_caminho, Projeto};
use std::fs;
use std::path::{Path, PathBuf};

/// PNG mínimo: assinatura + IHDR (basta para o editor, que não decodifica).
fn png(dir: &Path, nome: &str, w: u32, h: u32, profundidade: u8, tipo: u8) -> PathBuf {
    let mut b = vec![137u8, 80, 78, 71, 13, 10, 26, 10];
    b.extend_from_slice(&13u32.to_be_bytes());
    b.extend_from_slice(b"IHDR");
    b.extend_from_slice(&w.to_be_bytes());
    b.extend_from_slice(&h.to_be_bytes());
    b.extend_from_slice(&[profundidade, tipo, 0, 0, 0]);
    b.extend_from_slice(&[0; 4]);
    let p = dir.join(nome);
    fs::write(&p, b).unwrap();
    p
}

fn projeto() -> (tempfile::TempDir, Projeto) {
    let t = tempfile::tempdir().unwrap();
    let p = Projeto::criar(t.path(), "Jogo").unwrap();
    (t, p)
}

#[test]
fn importa_lista_e_le_dimensoes() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir(&fora).unwrap();
    let a = png(&fora, "heroi.png", 32, 48, 8, 6);
    let b = png(&fora, "Fundo.PNG", 800, 450, 8, 2);
    assert_eq!(p.importar_asset(&a).unwrap(), "heroi.png");
    assert_eq!(p.importar_asset(&b).unwrap(), "Fundo.PNG");
    assert_eq!(p.listar_assets().unwrap(), ["Fundo.PNG", "heroi.png"]);
    let i = p.dimensoes_asset("heroi.png").unwrap();
    assert_eq!((i.largura, i.altura, i.rgba), (32, 48, true));
    let i = p.dimensoes_asset("Fundo.PNG").unwrap();
    assert_eq!((i.largura, i.altura, i.rgba), (800, 450, false));
    // sem restos temporários
    for e in fs::read_dir(p.pasta_assets()).unwrap() {
        let n = e.unwrap().file_name().to_string_lossy().into_owned();
        assert!(!n.ends_with(".tmp"), "sobrou {n}");
    }
}

#[test]
fn recusa_png_fora_do_contrato_sem_copiar_nada() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir(&fora).unwrap();
    let casos = [
        png(&fora, "paleta.png", 16, 16, 8, 3),
        png(&fora, "cinza.png", 16, 16, 8, 0),
        png(&fora, "dezesseis.png", 16, 16, 16, 6),
        png(&fora, "enorme.png", 4097, 16, 8, 6),
        png(&fora, "zero.png", 0, 16, 8, 6),
    ];
    for c in &casos {
        assert!(p.importar_asset(c).is_err(), "aceitou {c:?}");
    }
    let lixo = fora.join("nao_e_png.png");
    fs::write(&lixo, b"texto qualquer, nao e png").unwrap();
    assert!(p.importar_asset(&lixo).is_err());
    let gif = fora.join("a.gif");
    fs::write(&gif, b"GIF89a").unwrap();
    assert!(p.importar_asset(&gif).is_err());
    assert!(p.importar_asset(&fora.join("nao_existe.png")).is_err());
    assert!(p.listar_assets().unwrap().is_empty());
}

#[test]
fn nao_sobrescreve_nem_aceita_nome_so_na_caixa() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    let outra = t.path().join("outra");
    fs::create_dir(&fora).unwrap();
    fs::create_dir(&outra).unwrap();
    p.importar_asset(&png(&fora, "heroi.png", 32, 48, 8, 6))
        .unwrap();
    // mesmo nome (de outra pasta) e nome que só difere na caixa: recusados, o original continua intacto
    assert!(p
        .importar_asset(&png(&outra, "heroi.png", 10, 10, 8, 6))
        .is_err());
    assert!(p
        .importar_asset(&png(&outra, "HEROI.png", 10, 10, 8, 6))
        .is_err());
    assert_eq!(p.dimensoes_asset("heroi.png").unwrap().largura, 32);
    assert_eq!(p.listar_assets().unwrap(), ["heroi.png"]);
}

#[test]
fn nome_de_asset_invalido_e_recusado() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir(&fora).unwrap();
    for n in [".oculto.png", "con.png", "a?b.png"] {
        let f = png(&fora, n, 8, 8, 8, 6);
        assert!(p.importar_asset(&f).is_err(), "aceitou {n:?}");
    }
}

#[test]
fn dimensoes_exigem_caminho_seguro_e_nome_exato() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir(&fora).unwrap();
    p.importar_asset(&png(&fora, "heroi.png", 32, 48, 8, 6))
        .unwrap();
    // subpasta criada à mão
    let sub = p.pasta_assets().join("personagens");
    fs::create_dir(&sub).unwrap();
    png(&sub, "slime.png", 20, 10, 8, 6);
    assert_eq!(
        p.listar_assets().unwrap(),
        ["heroi.png", "personagens/slime.png"]
    );
    assert_eq!(
        p.dimensoes_asset("personagens/slime.png").unwrap().altura,
        10
    );
    for ruim in [
        "",
        "../projeto.json",
        "personagens/../heroi.png",
        "/heroi.png",
        "C:heroi.png",
        "personagens\\slime.png",
        "Heroi.png",
        "Personagens/slime.png",
        "personagens",
        "naoexiste.png",
    ] {
        assert!(p.dimensoes_asset(ruim).is_err(), "aceitou {ruim:?}");
    }
}

#[test]
fn funcoes_de_validacao_publicas() {
    assert!(validar_caminho("personagens/Heroi.PNG").is_ok());
    assert!(validar_caminho("a/../b.png").is_err());
    let t = tempfile::tempdir().unwrap();
    let f = png(t.path(), "x.png", 5, 6, 8, 2);
    let i = inspecionar_png(&f).unwrap();
    assert_eq!((i.largura, i.altura), (5, 6));
}

// ---------- componente Sprite no documento ----------

use editor_core::Documento;
use serde_json::json;

fn doc() -> Documento {
    Documento::de_texto(
        &json!({
            "formato": 1,
            "estado": {},
            "entidades": [
                { "id": 1, "nome": "heroi", "Transform": { "x": 100, "y": 250 },
                  "Retangulo": { "w": 20, "h": 20, "cor": [1, 2, 3] } },
                { "id": 2, "nome": "sem_transform" }
            ]
        })
        .to_string(),
    )
    .unwrap()
}

#[test]
fn sprite_novo_tem_padroes_do_contrato_e_mantem_o_retangulo() {
    let mut d = doc();
    d.definir_sprite(1, "personagens/heroi.png", 32, 48)
        .unwrap();
    assert!(d.alterado());
    let s = d.sprite(1).unwrap();
    assert_eq!(s.arquivo, "personagens/heroi.png");
    assert_eq!(
        (s.origem, s.flip_x, s.flip_y, s.escala),
        ((0.5, 0.5), false, false, 1.0)
    );
    let j = d.json()["entidades"][0].clone();
    assert!(j.get("Retangulo").is_some(), "o Retangulo não é apagado");
    assert_eq!(j["Sprite"]["origem"], json!({ "x": 0.5, "y": 0.5 }));
    // o tamanho vem da imagem; a posição continua sendo o centro (origem padrão)
    let v = d.vista(1).unwrap();
    assert_eq!((v.w, v.h), (32, 48));
    assert_eq!(v.retangulo(), (84.0, 226.0, 32.0, 48.0));
}

#[test]
fn escala_e_origem_mudam_a_caixa() {
    let mut d = doc();
    d.definir_sprite(1, "a.png", 32, 48).unwrap();
    d.definir_escala(1, 2.0).unwrap();
    d.definir_sprite_origem(1, 0.5, 1.0).unwrap();
    let v = d.vista(1).unwrap();
    assert_eq!((v.w, v.h), (64, 96));
    // centro inferior: x - 32, y - 96
    assert_eq!(v.retangulo(), (68.0, 154.0, 64.0, 96.0));
    d.definir_sprite_origem(1, 0.0, 0.0).unwrap();
    assert_eq!(d.vista(1).unwrap().retangulo(), (100.0, 250.0, 64.0, 96.0));
}

#[test]
fn sprite_sem_dimensoes_conhecidas_cai_no_retangulo() {
    let t = json!({
        "formato": 1, "estado": {},
        "entidades": [ { "id": 1, "Transform": { "x": 10, "y": 10 },
            "Retangulo": { "w": 20, "h": 20 }, "Sprite": { "arquivo": "x.png" } } ]
    })
    .to_string();
    let mut d = Documento::de_texto(&t).unwrap();
    assert_eq!(d.vista(1).unwrap().retangulo(), (0.0, 0.0, 20.0, 20.0));
    assert_eq!(d.sprites_usados(), ["x.png"]);
    d.registrar_dimensoes("x.png", 8, 8);
    assert_eq!(d.vista(1).unwrap().retangulo(), (6.0, 6.0, 8.0, 8.0));
    assert!(!d.alterado(), "registrar dimensões não altera o documento");
}

#[test]
fn trocar_o_arquivo_preserva_origem_flip_e_campos_desconhecidos() {
    let t = json!({
        "formato": 1, "estado": {},
        "entidades": [ { "id": 1, "Transform": { "x": 0, "y": 0 },
            "Sprite": { "arquivo": "a.png", "origem": { "x": 0.5, "y": 1, "extra": 7 },
                        "flip_x": true, "campo_futuro": "preservar" } } ]
    })
    .to_string();
    let mut d = Documento::de_texto(&t).unwrap();
    d.definir_sprite(1, "b.png", 4, 4).unwrap();
    let s = &d.json()["entidades"][0]["Sprite"];
    assert_eq!(s["arquivo"], "b.png");
    assert_eq!(s["origem"]["extra"], 7);
    assert_eq!(s["flip_x"], true);
    assert_eq!(s["campo_futuro"], "preservar");
    d.definir_sprite_origem(1, 0.0, 0.5).unwrap();
    assert_eq!(d.json()["entidades"][0]["Sprite"]["origem"]["extra"], 7);
    d.definir_sprite_flip(1, false, true).unwrap();
    let s = d.sprite(1).unwrap();
    assert_eq!((s.flip_x, s.flip_y, s.origem), (false, true, (0.0, 0.5)));
}

#[test]
fn recusas_do_documento() {
    let mut d = doc();
    // caminho inseguro, dimensões zero, entidade sem Transform ou inexistente
    for ruim in ["../a.png", "/a.png", "a\\b.png", "C:a.png", ""] {
        assert!(d.definir_sprite(1, ruim, 8, 8).is_err(), "aceitou {ruim:?}");
    }
    assert!(d.definir_sprite(1, "a.png", 0, 8).is_err());
    assert!(d.definir_sprite(2, "a.png", 8, 8).is_err());
    assert!(d.definir_sprite(99, "a.png", 8, 8).is_err());
    assert!(!d.alterado(), "recusas não alteram o documento");
    // sem Sprite não há origem, flip, escala nem remoção
    assert!(d.definir_sprite_origem(1, 0.5, 0.5).is_err());
    assert!(d.definir_sprite_flip(1, true, false).is_err());
    assert!(d.definir_escala(1, 2.0).is_err());
    assert!(d.remover_sprite(1).is_err());
    d.definir_sprite(1, "a.png", 8, 8).unwrap();
    for (x, y) in [
        (-0.1, 0.5),
        (0.5, 1.1),
        (f64::NAN, 0.5),
        (0.5, f64::INFINITY),
    ] {
        assert!(d.definir_sprite_origem(1, x, y).is_err());
    }
    for e in [0.0, -1.0, f64::NAN, 100.5] {
        assert!(d.definir_escala(1, e).is_err(), "aceitou escala {e}");
    }
}

#[test]
fn remover_volta_ao_retangulo_e_salvar_reabrir_preserva() {
    let mut d = doc();
    d.definir_sprite(1, "a.png", 32, 48).unwrap();
    d.definir_escala(1, 1.5).unwrap();
    let texto = d.para_texto();
    let mut r = Documento::de_texto(&texto).unwrap();
    assert_eq!(r.sprite(1).unwrap().escala, 1.5);
    r.remover_sprite(1).unwrap();
    assert!(r.sprite(1).is_none());
    assert_eq!(r.vista(1).unwrap().retangulo(), (90.0, 240.0, 20.0, 20.0));
}

#[cfg(unix)]
#[test]
fn symlink_na_origem_e_dentro_de_assets_sao_recusados() {
    use std::os::unix::fs::symlink;
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir(&fora).unwrap();
    let real = png(&fora, "real.png", 8, 8, 8, 6);
    // origem que é link para um PNG válido: recusada, nada copiado
    let ln = fora.join("atalho.png");
    symlink(&real, &ln).unwrap();
    assert!(p.importar_asset(&ln).is_err());
    assert!(p.listar_assets().unwrap().is_empty());
    // link dentro de assets/: não aparece na lista e não resolve
    p.importar_asset(&real).unwrap();
    symlink(&real, p.pasta_assets().join("link.png")).unwrap();
    symlink(&fora, p.pasta_assets().join("pasta_link")).unwrap();
    assert_eq!(p.listar_assets().unwrap(), ["real.png"]);
    assert!(p.dimensoes_asset("link.png").is_err());
    assert!(p.dimensoes_asset("pasta_link/real.png").is_err());
}

#[test]
fn temporario_antigo_nao_atrapalha_e_nao_sobra_lixo() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir(&fora).unwrap();
    // um temporário "antigo" com o nome que a versão anterior usava
    fs::write(p.pasta_assets().join("heroi.png.tmp"), b"lixo").unwrap();
    let a = png(&fora, "heroi.png", 32, 48, 8, 6);
    assert_eq!(p.importar_asset(&a).unwrap(), "heroi.png");
    assert_eq!(p.listar_assets().unwrap(), ["heroi.png"]);
    assert_eq!(
        fs::read(p.pasta_assets().join("heroi.png.tmp")).unwrap(),
        b"lixo"
    );
    for e in fs::read_dir(p.pasta_assets()).unwrap() {
        let n = e.unwrap().file_name().to_string_lossy().into_owned();
        assert!(
            !(n.starts_with('.') && n.ends_with(".tmp")),
            "sobrou temporário {n}"
        );
    }
}

#[test]
fn exportar_assets_copia_com_subpastas_e_confere_antes_de_gravar() {
    let (t, p) = projeto();
    let fora = t.path().join("fora");
    fs::create_dir(&fora).unwrap();
    p.importar_asset(&png(&fora, "heroi.png", 32, 48, 8, 6))
        .unwrap();
    let sub = p.pasta_assets().join("cenarios");
    fs::create_dir(&sub).unwrap();
    png(&sub, "fundo.png", 64, 36, 8, 2);
    let pacote = t.path().join("pacote");
    let usados = vec!["heroi.png".to_string(), "cenarios/fundo.png".to_string()];
    p.exportar_assets(&pacote, &usados).unwrap();
    assert!(pacote.join("assets/heroi.png").is_file());
    assert!(pacote.join("assets/cenarios/fundo.png").is_file());
    // refazer a exportação sobre o mesmo pacote é permitido
    p.exportar_assets(&pacote, &usados).unwrap();
    // um asset ruim (ausente, caixa errada, caminho inseguro) impede a cópia de TODOS
    let outro = t.path().join("outro");
    for ruim in ["nao_existe.png", "Heroi.png", "../x.png"] {
        let lista = vec!["heroi.png".to_string(), ruim.to_string()];
        assert!(
            p.exportar_assets(&outro, &lista).is_err(),
            "aceitou {ruim:?}"
        );
        assert!(!outro.exists(), "copiou algo apesar de {ruim:?}");
    }
}

#[test]
fn prop_tem_caixa_do_desenho_com_o_pe_na_posicao() {
    let mut d = Documento::de_texto(
        r#"{"formato":1,"estado":{},"entidades":[{"id":1,"Transform":{"x":100,"y":200},"Prop":{"arquivo":"a.png","escala":2,"base":1}}]}"#,
    )
    .unwrap();
    assert_eq!(d.sprites_usados(), ["a.png"]);
    d.registrar_dimensoes("a.png", 10, 20);
    assert_eq!(d.lista()[0].retangulo(), (90.0, 160.0, 20.0, 40.0));
}

#[test]
fn mapa_novo_nao_ganha_retangulo() {
    let mut d = Documento::novo();
    let id = d.criar_mapa(serde_json::json!({"tamanho": 32})).unwrap();
    let comps = d.componentes_avancados(id).unwrap();
    assert!(comps.get("Tiles").is_some() && comps.get("Retangulo").is_none());
    assert!(d.criar_mapa(serde_json::json!(1)).is_err());
}
