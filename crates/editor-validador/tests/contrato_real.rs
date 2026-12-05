//! O editor contra o contrato de verdade (runtime-core).
use editor_core::Documento;
use editor_validador::ValidadorRuntime;
use std::path::PathBuf;

fn fixture() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("../editor-core/tests/fixtures/cena-jogo.json")
}

fn doc(t: &str) -> Documento {
    Documento::de_texto(t).unwrap()
}

#[test]
fn a_cena_manual_do_repositorio_e_valida() {
    Documento::abrir(&fixture())
        .unwrap()
        .validar(&ValidadorRuntime)
        .unwrap();
}

#[test]
fn cena_nova_vazia_e_valida() {
    Documento::novo().validar(&ValidadorRuntime).unwrap();
}

/// O que importa: tudo que o editor produz continua sendo aceito pelo runtime.
#[test]
fn edicoes_do_editor_continuam_validas() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    d.definir_nome(11, "heroi_novo").unwrap();
    d.definir_cor(11, [1, 2, 3]).unwrap();
    d.definir_tamanho(11, 30, 40).unwrap();
    d.definir_velocidade(11, 3.5, -1.0).unwrap();
    d.mover(11, 300.0, 120.0).unwrap();
    let a = d.criar_retangulo("a", 10.0, 20.0).unwrap();
    let b = d.criar_retangulo("b", -5.5, 1e6).unwrap();
    d.definir_velocidade(a, 0.0, 0.0).unwrap();
    d.apagar(b).unwrap();
    d.apagar(5).unwrap();
    d.validar(&ValidadorRuntime).unwrap();
    // e o texto salvo, reaberto, também
    Documento::de_texto(&d.para_texto())
        .unwrap()
        .validar(&ValidadorRuntime)
        .unwrap();
}

#[test]
fn apagar_o_pai_em_cascata_nao_deixa_dependente_orfao() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    d.apagar(11).unwrap(); // herói e a espada (Pai = 11)
    d.validar(&ValidadorRuntime).unwrap();
}

#[test]
fn erros_do_runtime_chegam_com_codigo_estavel() {
    let casos = [
        ("{\"formato\":99,\"entidades\":[]}", "formato_futuro"),
        ("{\"formato\":0,\"entidades\":[]}", "formato_invalido"),
        ("{\"estado\":3,\"entidades\":[]}", "estado_invalido"),
        (
            "{\"entidades\":[{\"id\":1,\"nome\":\"a\"},{\"id\":1,\"nome\":\"b\"}]}",
            "id_duplicado",
        ),
        (
            "{\"entidades\":[{\"id\":1,\"nome\":\"a\",\"Transform\":{\"x\":\"zero\",\"y\":0}}]}",
            "transform_invalido",
        ),
    ];
    for (texto, codigo) in casos {
        let e = doc(texto).validar(&ValidadorRuntime).unwrap_err();
        assert!(e.contains(codigo), "{texto}: {e}");
    }
}

#[test]
fn exportar_com_o_validador_real_recusa_cena_invalida_e_nao_escreve() {
    let d = doc("{\"entidades\":[{\"id\":1,\"nome\":\"a\"},{\"id\":1,\"nome\":\"b\"}]}");
    let dir = tempfile::tempdir().unwrap();
    let pacote = dir.path().join("jogo");
    let e = d.exportar(&pacote, &ValidadorRuntime).unwrap_err();
    assert!(e.contains("id_duplicado"), "{e}");
    assert!(!pacote.exists());

    Documento::abrir(&fixture())
        .unwrap()
        .exportar(&pacote, &ValidadorRuntime)
        .unwrap();
    assert!(pacote.join("cena.json").is_file() && pacote.join("assets").is_dir());
}
