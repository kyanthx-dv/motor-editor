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
