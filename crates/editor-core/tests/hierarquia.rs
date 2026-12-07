//! `definir_pai`: reparentar sem mover visualmente, recusar ciclos, preservar campos desconhecidos.
use editor_core::Documento;
use serde_json::Value;

const CENA: &str = r#"{ "versao": 1, "entidades": [
  { "id": 1, "nome": "a", "Transform": { "x": 100.0, "y": 100.0 }, "Retangulo": { "w": 10, "h": 10, "cor": [1, 2, 3] } },
  { "id": 2, "nome": "b", "Transform": { "x": 300.0, "y": 50.0, "rot": 0.0 }, "Attr": { "k": 1 } },
  { "id": 3, "nome": "filho", "Pai": { "id": 1, "dx": 10.0, "dy": 5.0, "extra": "x" },
    "Transform": { "x": 110.0, "y": 105.0 }, "Futuro": [1] },
  { "id": 4, "nome": "neto", "Pai": { "id": 3, "dx": 7.0, "dy": 0.0 }, "Transform": { "x": 117.0, "y": 105.0 } },
  { "id": 5, "nome": "solto", "Transform": { "x": 40.0, "y": 60.0 } },
  { "id": 6, "nome": "sem-transform" }
] }"#;

fn ent(d: &Documento, id: u64) -> Value {
    d.json()["entidades"]
        .as_array()
        .unwrap()
        .iter()
        .find(|e| e["id"] == id)
        .unwrap()
        .clone()
}

fn xy(e: &Value) -> (f64, f64) {
    (
        e["Transform"]["x"].as_f64().unwrap(),
        e["Transform"]["y"].as_f64().unwrap(),
    )
}

fn perto(a: f64, b: f64) -> bool {
    (a - b).abs() < 1e-9
}

#[test]
fn raiz_vira_filha_sem_mover_e_com_offset_certo() {
    let mut d = Documento::de_texto(CENA).unwrap();
    d.definir_pai(5, Some(2)).unwrap();
    let e = ent(&d, 5);
    assert_eq!(e["Pai"]["id"], 2);
    // posição visual igual; offset = posição - posição do pai
    assert_eq!(xy(&e), (40.0, 60.0));
    assert_eq!(e["Pai"]["dx"].as_f64(), Some(-260.0));
    assert_eq!(e["Pai"]["dy"].as_f64(), Some(10.0));
    assert!(d.alterado());
    assert_eq!(d.pai(5).unwrap(), Some(2));
}

#[test]
fn trocar_de_pai_preserva_posicao_e_campos_desconhecidos_e_nao_mexe_nos_descendentes() {
    let mut d = Documento::de_texto(CENA).unwrap();
    let neto = ent(&d, 4);
    d.definir_pai(3, Some(2)).unwrap();
    let f = ent(&d, 3);
    assert_eq!(f["Pai"]["id"], 2);
    assert_eq!(xy(&f), (110.0, 105.0), "Transform não muda");
    assert!(perto(f["Pai"]["dx"].as_f64().unwrap(), 110.0 - 300.0));
    assert!(perto(f["Pai"]["dy"].as_f64().unwrap(), 105.0 - 50.0));
    assert_eq!(f["Pai"]["extra"], "x", "campo desconhecido do Pai");
    assert_eq!(f["Futuro"], serde_json::json!([1]));
    assert_eq!(
        ent(&d, 4),
        neto,
        "o neto não muda: o offset dele é relativo ao filho"
    );
    assert_eq!(d.pai(4).unwrap(), Some(3));
}

#[test]
fn tirar_do_pai_vira_raiz_sem_mover() {
    let mut d = Documento::de_texto(CENA).unwrap();
    d.definir_pai(3, None).unwrap();
    let f = ent(&d, 3);
    assert!(f.get("Pai").is_none());
    assert_eq!(xy(&f), (110.0, 105.0));
    assert_eq!(f["Futuro"], serde_json::json!([1]));
    assert_eq!(d.pai(3).unwrap(), None);
    // a raiz que já é raiz: nada a fazer, nada muda
    let antes = d.json().clone();
    d.definir_pai(5, None).unwrap();
    assert_eq!(d.json(), &antes);
}

#[test]
fn mesmo_pai_nao_faz_nada() {
    let mut d = Documento::de_texto(CENA).unwrap();
    d.definir_pai(3, Some(1)).unwrap();
    assert!(!d.alterado());
    assert_eq!(ent(&d, 3)["Pai"]["dx"].as_f64(), Some(10.0));
}

#[test]
fn ciclos_e_entradas_invalidas_sao_recusados_sem_mudar_nada() {
    let mut d = Documento::de_texto(CENA).unwrap();
    let antes = d.json().clone();
    // a si mesma, ao filho e ao neto
    assert!(d.definir_pai(1, Some(1)).unwrap_err().contains("si mesma"));
    assert!(d.definir_pai(1, Some(3)).unwrap_err().contains("ciclo"));
    assert!(d.definir_pai(1, Some(4)).unwrap_err().contains("ciclo"));
    assert!(d.definir_pai(3, Some(4)).unwrap_err().contains("ciclo"));
    // inexistentes e sem Transform
    assert!(d.definir_pai(99, Some(1)).is_err());
    assert!(d.definir_pai(5, Some(99)).is_err());
    assert!(d.definir_pai(5, Some(6)).is_err(), "pai sem Transform");
    assert!(d.definir_pai(6, Some(1)).is_err(), "entidade sem Transform");
    assert!(d.definir_pai(99, None).is_err());
    assert_eq!(d.json(), &antes);
    assert!(!d.alterado());
}

#[test]
fn pai_girado_com_girar_usa_a_rotacao_inversa_e_mantem_a_posicao() {
    let json = r#"{ "versao": 1, "entidades": [
      { "id": 1, "nome": "pai", "Transform": { "x": 0.0, "y": 0.0, "rot": 1.5707963267948966 } },
      { "id": 2, "nome": "x", "Pai": { "id": 9, "girar": true, "rot": 0.5 }, "Transform": { "x": 20.0, "y": 0.0 } },
      { "id": 9, "nome": "outro", "Transform": { "x": 0.0, "y": 0.0 } } ] }"#;
    let mut d = Documento::de_texto(json).unwrap();
    d.definir_pai(2, Some(1)).unwrap();
    let e = ent(&d, 2);
    // mundo (20, 0) com o pai girado 90°: offset local (0, -20); rodando de volta dá (20, 0)
    let (dx, dy) = (
        e["Pai"]["dx"].as_f64().unwrap(),
        e["Pai"]["dy"].as_f64().unwrap(),
    );
    assert!(perto(dx, 0.0) && perto(dy, -20.0), "{dx},{dy}");
    let (c, s) = (
        std::f64::consts::FRAC_PI_2.cos(),
        std::f64::consts::FRAC_PI_2.sin(),
    );
    assert!(perto(dx * c - dy * s, 20.0) && perto(dx * s + dy * c, 0.0));
    assert_eq!(e["Pai"]["girar"], true);
    assert_eq!(
        e["Pai"]["rot"].as_f64(),
        Some(0.5),
        "campo do Pai preservado"
    );
    assert_eq!(xy(&e), (20.0, 0.0));
}

#[test]
fn ir_e_voltar_deixa_o_documento_igual_ao_salvo() {
    let mut d = Documento::de_texto(CENA).unwrap();
    d.definir_pai(5, Some(2)).unwrap();
    assert!(d.alterado());
    d.definir_pai(5, None).unwrap();
    assert!(!d.alterado(), "voltou ao estado salvo");
    // filho -> outro pai -> pai original: offsets voltam aos valores originais
    d.definir_pai(3, Some(2)).unwrap();
    d.definir_pai(3, Some(1)).unwrap();
    assert!(!d.alterado());
    assert_eq!(ent(&d, 3)["Pai"]["dx"].as_f64(), Some(10.0));
}

#[test]
fn repetir_um_pai_invalido_do_documento_tambem_e_recusado() {
    // o documento já chega com Pai.id inexistente (99) ou apontando para entidade sem Transform (6)
    let json = r#"{ "versao": 1, "entidades": [
      { "id": 1, "nome": "a", "Transform": { "x": 0.0, "y": 0.0 } },
      { "id": 2, "nome": "orfa", "Pai": { "id": 99, "dx": 1.0, "dy": 1.0 }, "Transform": { "x": 1.0, "y": 1.0 } },
      { "id": 3, "nome": "sem", "Pai": { "id": 6 }, "Transform": { "x": 2.0, "y": 2.0 } },
      { "id": 6, "nome": "sem-transform" } ] }"#;
    let mut d = Documento::de_texto(json).unwrap();
    let antes = d.json().clone();
    assert!(
        d.definir_pai(2, Some(99)).is_err(),
        "pai inexistente, mesmo sendo o atual"
    );
    assert!(
        d.definir_pai(3, Some(6)).is_err(),
        "pai sem Transform, mesmo sendo o atual"
    );
    assert_eq!(d.json(), &antes);
    assert!(!d.alterado());
    // tirar do pai inválido ou trocar para um válido continua funcionando
    d.definir_pai(2, None).unwrap();
    d.definir_pai(3, Some(1)).unwrap();
    assert_eq!(d.pai(2).unwrap(), None);
    assert_eq!(d.pai(3).unwrap(), Some(1));
}
