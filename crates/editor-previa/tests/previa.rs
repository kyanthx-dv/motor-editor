//! A prévia contra o runtime de verdade.
use editor_core::Documento;
use editor_previa::Previa;
use std::path::PathBuf;

fn fixture() -> Documento {
    Documento::abrir(
        &PathBuf::from(env!("CARGO_MANIFEST_DIR"))
            .join("../editor-core/tests/fixtures/cena-jogo.json"),
    )
    .unwrap()
}

#[test]
fn quadro_inicial_bate_com_o_documento() {
    let d = fixture();
    let mut p = Previa::nova(&d).unwrap();
    let q = p.quadro().unwrap();
    let l = d.lista();
    assert_eq!(q.len(), l.len());
    for (i, v) in q.iter().zip(&l) {
        assert_eq!(i.id, v.id);
        assert_eq!((i.x as f64, i.y as f64), (v.x, v.y));
        assert_eq!((i.w, i.h, i.cor), (v.w, v.h, v.cor));
    }
}

#[test]
fn velocidade_move_pelo_runtime() {
    let mut d = Documento::novo();
    let id = d.criar_retangulo("a", 10.0, 20.0).unwrap();
    d.definir_velocidade(id, 60.0, 0.0).unwrap();
    let mut p = Previa::nova(&d).unwrap();
    p.avancar(60).unwrap();
    let q = p.quadro().unwrap();
    assert!((q[0].x - 70.0).abs() < 0.5, "x = {}", q[0].x);
    assert_eq!(q[0].y, 20.0);
    // o documento não é alterado pela prévia
    assert_eq!(d.vista(id).unwrap().x, 10.0);
}

#[test]
fn ordem_de_desenho_e_a_do_documento() {
    let mut d = Documento::novo();
    let a = d.criar_retangulo("a", 1.0, 1.0).unwrap();
    let b = d.criar_retangulo("b", 2.0, 2.0).unwrap();
    let mut p = Previa::nova(&d).unwrap();
    p.avancar(3).unwrap();
    let ids: Vec<u64> = p.quadro().unwrap().iter().map(|i| i.id).collect();
    assert_eq!(ids, vec![a, b]);
}

#[test]
fn cena_vazia_tem_quadro_vazio() {
    let mut p = Previa::nova(&Documento::novo()).unwrap();
    p.avancar(5).unwrap();
    assert!(p.quadro().unwrap().is_empty());
}

#[test]
fn runtime_recusa_cena_invalida_com_erro_legivel() {
    let t = r#"{"formato":1,"estado":{},"entidades":[{"id":1,"Transform":{"x":0,"y":0}},{"id":1,"Transform":{"x":1,"y":1}}]}"#;
    let d = Documento::de_texto(t).unwrap();
    let e = Previa::nova(&d).err().expect("deveria recusar");
    assert!(e.contains("recusou"), "{e}");
}

#[test]
fn mapa_com_tiles_solidos_nao_derruba_a_previa() {
    let mut d = Documento::novo();
    let mapa = d
        .criar_mapa(serde_json::json!({"tamanho": 32, "colunas": 3, "linhas": 2,
            "paleta": [{"cor": [1, 2, 3], "solido": true}], "dados": [1, 1, 0, 0, 0, 1]}))
        .unwrap();
    let a = d.criar_retangulo("a", 200.0, 200.0).unwrap();
    let mut p = Previa::nova(&d).unwrap();
    p.avancar(3).unwrap();
    let ids: Vec<u64> = p.quadro().unwrap().iter().map(|i| i.id).collect();
    assert_eq!(ids, vec![mapa, a]);
}
