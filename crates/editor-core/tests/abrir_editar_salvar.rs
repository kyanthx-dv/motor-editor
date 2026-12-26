//! Primeiro teste do editor: abrir uma cena do contrato, editar, salvar e reabrir.
use editor_core::{Documento, ValidadorContrato, Vista};
use serde_json::Value;
use std::path::PathBuf;

fn fixture() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/cena-jogo.json")
}

fn entidade(d: &Documento, id: u64) -> Value {
    d.json()["entidades"]
        .as_array()
        .unwrap()
        .iter()
        .find(|e| e["id"] == id)
        .cloned()
        .unwrap()
}

#[test]
fn abrir_editar_salvar_e_reabrir() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    assert_eq!(d.len(), 12);
    assert!(!d.alterado());

    // editar: nome, cor, tamanho, velocidade e posição do herói (id 11, tem a espada como dependente, id 12)
    d.definir_nome(11, "heroi_novo").unwrap();
    d.definir_cor(11, [10, 20, 30]).unwrap();
    d.definir_tamanho(11, 24, 30).unwrap();
    d.definir_velocidade(11, 5.0, -2.0).unwrap();
    d.mover(11, 150.0, 260.0).unwrap();
    let novo = d.criar_retangulo("caixa", 40.0, 50.0).unwrap();
    assert_eq!(novo, 13);
    assert!(d.alterado());

    let dir = tempfile::tempdir().unwrap();
    let arq = dir.path().join("cena.json");
    d.salvar(&arq).unwrap();
    assert!(!d.alterado());
    assert!(!dir.path().join("cena.json.tmp").exists());

    let r = Documento::abrir(&arq).unwrap();
    assert_eq!(r.len(), 13);
    assert_eq!(
        r.vista(11).unwrap(),
        Vista {
            id: 11,
            nome: "heroi_novo".into(),
            x: 150.0,
            y: 260.0,
            w: 24,
            h: 30,
            cor: [10, 20, 30],
            vx: 5.0,
            vy: -2.0,
            origem: (0.5, 0.5)
        }
    );
    // o dependente (espada, Pai = 11) andou o mesmo deslocamento: de (118,250) para (168,260)
    let esp = r.vista(12).unwrap();
    assert_eq!((esp.x, esp.y), (168.0, 260.0));
    assert_eq!(r.vista(13).unwrap().nome, "caixa");
    // salvar e reabrir não muda nada (idempotente)
    assert_eq!(r.para_texto(), d.para_texto());
}

#[test]
fn campos_que_o_editor_nao_conhece_voltam_identicos() {
    let original = Documento::abrir(&fixture()).unwrap();
    let mut d = Documento::abrir(&fixture()).unwrap();
    d.definir_cor(1, [1, 2, 3]).unwrap(); // mexe só no bloco_a
    for id in [5u64, 11, 12] {
        // Etiquetas (moeda), Attr (herói), Pai (espada) e `estado` não são tocados
        assert_eq!(entidade(&d, id), entidade(&original, id), "entidade {id}");
    }
    assert_eq!(d.json()["estado"], original.json()["estado"]);
    assert_eq!(d.json()["formato"], original.json()["formato"]);
    assert_ne!(entidade(&d, 1), entidade(&original, 1));
}

#[test]
fn salvar_sem_editar_mantem_o_conteudo_do_arquivo() {
    let original: Value =
        serde_json::from_str(&std::fs::read_to_string(fixture()).unwrap()).unwrap();
    let d = Documento::abrir(&fixture()).unwrap();
    let de_volta: Value = serde_json::from_str(&d.para_texto()).unwrap();
    assert_eq!(de_volta, original);
}

#[test]
fn apagar_leva_os_dependentes_junto() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    let apagados = d.apagar(11).unwrap();
    assert_eq!(apagados, vec![11, 12]); // herói e a espada
    assert_eq!(d.len(), 10);
    assert!(d.vista(11).is_none() && d.vista(12).is_none());
    assert!(d.apagar(11).is_err());
}

#[test]
fn duplicar_preserva_campos_desconhecidos_e_remapeia_hierarquia() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    let novo = d.duplicar(11, 20.0, 30.0).unwrap();
    assert_eq!(novo, 13);
    assert_eq!(d.len(), 14);

    let copia = entidade(&d, 13);
    assert_eq!(copia["nome"], "heroi");
    assert_eq!(copia["Attr"], serde_json::json!({ "vida": 3 }));
    assert_eq!(
        copia["Transform"],
        serde_json::json!({ "x": 120.0, "y": 280.0 })
    );

    let espada = entidade(&d, 14);
    assert_eq!(espada["Pai"]["id"], 13);
    assert_eq!(
        espada["Transform"],
        serde_json::json!({ "x": 138.0, "y": 280.0 })
    );
    assert_eq!(espada["Retangulo"], entidade(&d, 12)["Retangulo"]);
}

#[test]
fn duplicar_hierarquia_de_tres_niveis() {
    let json = r#"{
      "versao": 1,
      "entidades": [
        { "id": 1, "nome": "pai", "Transform": { "x": 100.0, "y": 100.0, "rot": 7 },
          "Retangulo": { "w": 10, "h": 10, "cor": [1, 2, 3] }, "Attr": { "k": "pai" }, "Futuro": [1, 2] },
        { "id": 2, "nome": "filho", "Pai": { "id": 1, "extra": true, "dx": 10.0, "dy": 0.0 }, "Transform": { "x": 110.0, "y": 100.0 },
          "Retangulo": { "w": 8, "h": 8, "cor": [4, 5, 6] }, "Etiquetas": ["a"] },
        { "id": 3, "nome": "neto", "Pai": { "id": 2, "dx": 10.0, "dy": 5.0 }, "Transform": { "x": 120.0, "y": 105.0 },
          "Retangulo": { "w": 6, "h": 6, "cor": [7, 8, 9] }, "estado": { "n": 1 } }
      ]
    }"#;
    let mut d = Documento::de_texto(json).unwrap();
    let originais: Vec<Value> = (1..=3).map(|i| entidade(&d, i)).collect();

    let novo = d.duplicar(1, 20.0, 30.0).unwrap();
    assert_eq!(d.len(), 6);
    assert_eq!(novo, 4);
    assert!(d.alterado());

    // os três originais continuam exatamente iguais
    for (i, o) in originais.iter().enumerate() {
        assert_eq!(&entidade(&d, i as u64 + 1), o);
    }

    // pai, filho e neto foram duplicados com ids novos e distintos
    let (c_pai, c_filho, c_neto) = (entidade(&d, 4), entidade(&d, 5), entidade(&d, 6));
    for (c, nome) in [(&c_pai, "pai"), (&c_filho, "filho"), (&c_neto, "neto")] {
        assert_eq!(c["nome"], nome);
    }

    // cada referência aponta para o novo pai correspondente, nunca para um id original
    assert!(c_pai.get("Pai").is_none());
    assert_eq!(c_filho["Pai"]["id"], 4);
    assert_eq!(c_neto["Pai"]["id"], 5);
    for c in [&c_filho, &c_neto] {
        let pai = c["Pai"]["id"].as_u64().unwrap();
        assert!(pai > 3, "Pai.id {pai} aponta para um original");
    }

    // campos desconhecidos preservados (inclusive dentro de Transform e Pai)
    assert_eq!(c_pai["Transform"]["rot"], 7);
    assert_eq!(c_pai["Attr"], originais[0]["Attr"]);
    assert_eq!(c_pai["Futuro"], originais[0]["Futuro"]);
    assert_eq!(c_filho["Pai"]["extra"], true);
    assert_eq!(c_filho["Etiquetas"], originais[1]["Etiquetas"]);
    assert_eq!(c_neto["estado"], originais[2]["estado"]);
    for (c, o) in [(&c_pai, 0), (&c_filho, 1), (&c_neto, 2)] {
        assert_eq!(c["Retangulo"], originais[o]["Retangulo"]);
    }

    // o deslocamento vale para os três níveis (a relação entre eles se mantém)
    assert_eq!(
        (
            c_pai["Transform"]["x"].as_f64(),
            c_pai["Transform"]["y"].as_f64()
        ),
        (Some(120.0), Some(130.0))
    );
    assert_eq!(
        (
            c_filho["Transform"]["x"].as_f64(),
            c_filho["Transform"]["y"].as_f64()
        ),
        (Some(130.0), Some(130.0))
    );
    assert_eq!(
        (
            c_neto["Transform"]["x"].as_f64(),
            c_neto["Transform"]["y"].as_f64()
        ),
        (Some(140.0), Some(135.0))
    );

    // duplicar de novo continua gerando ids novos
    assert_eq!(d.duplicar(1, 0.0, 0.0).unwrap(), 7);
    assert_eq!(d.len(), 9);
}

#[test]
fn duplicar_filhos_isolados_e_entradas_invalidas_sao_recusados() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    let antes = d.para_texto();
    assert!(d.duplicar(12, 20.0, 20.0).unwrap_err().contains("tem Pai"));
    assert!(d.duplicar(999, 20.0, 20.0).is_err());
    assert!(d.duplicar(11, f64::NAN, 0.0).is_err());
    assert_eq!(d.para_texto(), antes);
}

#[test]
fn ids_novos_nao_repetem() {
    let mut d = Documento::novo();
    let a = d.criar_retangulo("a", 0.0, 0.0).unwrap();
    let b = d.criar_retangulo("b", 1.0, 1.0).unwrap();
    d.apagar(a).unwrap();
    let c = d.criar_retangulo("c", 2.0, 2.0).unwrap();
    assert_eq!((a, b, c), (1, 2, 3));
}

#[test]
fn entrada_invalida_e_recusada_sem_mudar_nada() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    let antes = d.para_texto();
    assert!(d.definir_tamanho(1, 0, 10).is_err());
    assert!(d.definir_tamanho(1, 10, 10_001).is_err());
    assert!(d.definir_velocidade(1, f64::NAN, 0.0).is_err());
    assert!(d.mover(1, f64::INFINITY, 0.0).is_err());
    assert!(d.mover(999, 1.0, 1.0).unwrap_err().contains("não existe"));
    assert!(d.definir_nome(1, "").is_err());
    assert!(d.criar_retangulo(&"x".repeat(65), 0.0, 0.0).is_err());
    assert_eq!(d.para_texto(), antes);
    assert!(!d.alterado());
}

#[test]
fn json_ruim_ao_abrir_da_erro_legivel() {
    let Err(e) = Documento::de_texto("{\n \"entidades\": [,]\n}") else {
        panic!("devia falhar");
    };
    assert!(e.contains("linha 2"), "{e}");
    let Err(e) = Documento::de_texto("{\"entidades\": 3}") else {
        panic!("devia falhar");
    };
    assert!(e.contains("entidades"), "{e}");
    let Err(e) = Documento::abrir(std::path::Path::new("/nao/existe/cena.json")) else {
        panic!("devia falhar");
    };
    assert!(e.contains("não foi possível ler"), "{e}");
}

/// Validador de mentira só para provar o gancho: a regra de verdade é do runtime.
struct Recusa;
impl ValidadorContrato for Recusa {
    fn validar(&self, _: &Value) -> Result<(), String> {
        Err("save_invalido: recusado pelo validador".into())
    }
}
struct Aceita;
impl ValidadorContrato for Aceita {
    fn validar(&self, c: &Value) -> Result<(), String> {
        assert!(c["entidades"].is_array());
        Ok(())
    }
}

#[test]
fn exportar_grava_cena_e_assets_vazia_so_se_o_contrato_aceitar() {
    let d = Documento::abrir(&fixture()).unwrap();
    let dir = tempfile::tempdir().unwrap();
    let pacote = dir.path().join("meu_jogo");

    assert!(d
        .exportar(&pacote, &Recusa)
        .unwrap_err()
        .contains("save_invalido"));
    assert!(!pacote.exists(), "validador recusou: nada pode ser escrito");

    d.exportar(&pacote, &Aceita).unwrap();
    assert!(pacote.join("cena.json").is_file());
    assert!(pacote.join("assets").is_dir());
    assert_eq!(std::fs::read_dir(pacote.join("assets")).unwrap().count(), 1); // só o .gitkeep
                                                                              // o que foi exportado reabre igual
    assert_eq!(
        Documento::abrir(&pacote.join("cena.json"))
            .unwrap()
            .para_texto(),
        d.para_texto()
    );
}

#[test]
fn posicao_e_o_centro_do_retangulo() {
    let mut d = Documento::novo();
    let id = d.criar_retangulo("a", 100.0, 80.0).unwrap();
    let v = d.vista(id).unwrap();
    assert_eq!((v.x, v.y), (100.0, 80.0));
    assert_eq!(v.retangulo(), (90.0, 70.0, 20.0, 20.0));
    d.definir_tamanho(id, 60, 40).unwrap();
    assert_eq!(d.vista(id).unwrap().retangulo(), (70.0, 60.0, 60.0, 40.0));
}

const ARVORE: &str = r#"{
  "versao": 1,
  "entidades": [
    { "id": 1, "nome": "pai", "Transform": { "x": 100.0, "y": 100.0 }, "Retangulo": { "w": 10, "h": 10, "cor": [1, 2, 3] } },
    { "id": 2, "nome": "filho", "Pai": { "id": 1, "extra": true, "dx": 10.0, "dy": 0.0 }, "Transform": { "x": 110.0, "y": 100.0, "rot": 7 },
      "Retangulo": { "w": 8, "h": 8, "cor": [4, 5, 6] }, "Attr": { "k": "filho" }, "Futuro": [1, 2], "Etiquetas": ["a"] },
    { "id": 3, "nome": "neto", "Pai": { "id": 2, "dx": 10.0, "dy": 5.0 }, "Transform": { "x": 120.0, "y": 105.0 },
      "Retangulo": { "w": 6, "h": 6, "cor": [7, 8, 9] }, "estado": { "n": 1 } },
    { "id": 4, "nome": "irmao", "Pai": { "id": 1, "dx": -10.0, "dy": 0.0 }, "Transform": { "x": 90.0, "y": 100.0 },
      "Retangulo": { "w": 5, "h": 5, "cor": [9, 9, 9] } }
  ]
}"#;

fn xy(e: &Value) -> (f64, f64) {
    (
        e["Transform"]["x"].as_f64().unwrap(),
        e["Transform"]["y"].as_f64().unwrap(),
    )
}

#[test]
fn irmao_de_filho_simples_mantem_o_mesmo_pai_e_preserva_tudo() {
    let mut d = Documento::de_texto(ARVORE).unwrap();
    let originais: Vec<Value> = (1..=4).map(|i| entidade(&d, i)).collect();
    let novo = d.duplicar_como_irmao(4, 20.0, 20.0).unwrap();
    assert_eq!(novo, 5, "id novo = maior + 1");
    assert_eq!(d.len(), 5);
    assert!(d.alterado());
    for (i, o) in originais.iter().enumerate() {
        assert_eq!(&entidade(&d, i as u64 + 1), o, "original {} mudou", i + 1);
    }
    let c = entidade(&d, 5);
    assert_eq!(c["nome"], "irmao");
    assert_eq!(c["Pai"]["id"], 1, "mesmo Pai");
    // o runtime posiciona o filho por pai + (dx, dy): o offset acompanha o deslocamento da cópia
    assert_eq!(
        (c["Pai"]["dx"].as_f64(), c["Pai"]["dy"].as_f64()),
        (Some(10.0), Some(20.0))
    );
    assert_eq!(
        (
            entidade(&d, 4)["Pai"]["dx"].as_f64(),
            entidade(&d, 4)["Pai"]["dy"].as_f64()
        ),
        (Some(-10.0), Some(0.0))
    );
    assert_eq!(c["Retangulo"], originais[3]["Retangulo"]);
    assert_eq!(xy(&c), (110.0, 120.0));
    // o pai não foi duplicado nem movido
    assert_eq!(xy(&entidade(&d, 1)), (100.0, 100.0));
    assert_eq!(d.pai(5).unwrap(), Some(1));
}

#[test]
fn irmao_de_filho_com_neto_copia_a_subarvore_ligada_a_copia() {
    let mut d = Documento::de_texto(ARVORE).unwrap();
    let originais: Vec<Value> = (1..=4).map(|i| entidade(&d, i)).collect();
    let novo = d.duplicar_como_irmao(2, 20.0, 20.0).unwrap();
    assert_eq!(novo, 5);
    assert_eq!(d.len(), 6);
    for (i, o) in originais.iter().enumerate() {
        assert_eq!(&entidade(&d, i as u64 + 1), o, "original {} mudou", i + 1);
    }
    let (filho, neto) = (entidade(&d, 5), entidade(&d, 6));
    // a cópia do filho continua sob o MESMO pai (1); o neto copiado fica sob a cópia do filho, não sob o original
    assert_eq!(filho["Pai"]["id"], 1);
    assert_eq!(neto["Pai"]["id"], 5);
    assert_ne!(neto["Pai"]["id"], 2);
    // offset do filho copiado ganha o deslocamento; o do neto (relativo ao filho) não muda
    assert_eq!(
        (filho["Pai"]["dx"].as_f64(), filho["Pai"]["dy"].as_f64()),
        (Some(30.0), Some(20.0))
    );
    assert_eq!(
        (neto["Pai"]["dx"].as_f64(), neto["Pai"]["dy"].as_f64()),
        (Some(10.0), Some(5.0))
    );
    assert_eq!(filho["nome"], "filho");
    assert_eq!(neto["nome"], "neto");
    // deslocamento nos dois níveis; o pai fica onde estava
    assert_eq!(xy(&filho), (130.0, 120.0));
    assert_eq!(xy(&neto), (140.0, 125.0));
    assert_eq!(xy(&entidade(&d, 1)), (100.0, 100.0));
}

#[test]
fn irmao_preserva_campos_desconhecidos() {
    let mut d = Documento::de_texto(ARVORE).unwrap();
    let o = entidade(&d, 2);
    d.duplicar_como_irmao(2, 20.0, 20.0).unwrap();
    let c = entidade(&d, 5);
    assert_eq!(c["Transform"]["rot"], 7);
    assert_eq!(c["Pai"]["extra"], true);
    assert_eq!(c["Attr"], o["Attr"]);
    assert_eq!(c["Futuro"], o["Futuro"]);
    assert_eq!(c["Etiquetas"], o["Etiquetas"]);
    assert_eq!(c["Retangulo"], o["Retangulo"]);
    assert_eq!(entidade(&d, 6)["estado"], entidade(&d, 3)["estado"]);
}

#[test]
fn irmao_gera_ids_sem_colisao_em_copias_repetidas() {
    let mut d = Documento::de_texto(ARVORE).unwrap();
    let mut vistos: Vec<u64> = vec![1, 2, 3, 4];
    for _ in 0..3 {
        let n = d.duplicar_como_irmao(2, 20.0, 20.0).unwrap();
        for id in [n, n + 1] {
            assert!(!vistos.contains(&id), "id {id} repetido");
            vistos.push(id);
        }
    }
    // duplicar a cópia (que também tem Pai) segue valendo
    let copia = *vistos.iter().rev().nth(1).unwrap();
    let n = d.duplicar_como_irmao(copia, 20.0, 20.0).unwrap();
    assert!(!vistos.contains(&n));
    let ids: Vec<u64> = d.json()["entidades"]
        .as_array()
        .unwrap()
        .iter()
        .map(|e| e["id"].as_u64().unwrap())
        .collect();
    let mut unicos = ids.clone();
    unicos.sort();
    unicos.dedup();
    assert_eq!(unicos.len(), ids.len(), "há ids duplicados: {ids:?}");
}

#[test]
fn irmao_so_vale_para_entidade_com_pai_e_erros_nao_mudam_nada() {
    let mut d = Documento::de_texto(ARVORE).unwrap();
    let antes = d.para_texto();
    // raiz: a regra é recusar (use `duplicar`)
    let e = d.duplicar_como_irmao(1, 20.0, 20.0).unwrap_err();
    assert!(e.contains("raiz"), "{e}");
    assert!(d.duplicar_como_irmao(999, 20.0, 20.0).is_err());
    assert!(d.duplicar_como_irmao(2, f64::NAN, 0.0).is_err());
    assert!(d.duplicar_como_irmao(2, 0.0, f64::INFINITY).is_err());
    assert_eq!(d.para_texto(), antes);
    assert!(!d.alterado());
    // e o inverso: `duplicar` continua recusando quem tem Pai
    assert!(d.duplicar(2, 20.0, 20.0).unwrap_err().contains("tem Pai"));
    // `duplicar` da raiz continua copiando a hierarquia inteira (1, 2, 3, 4)
    assert_eq!(d.duplicar(1, 20.0, 20.0).unwrap(), 5);
    assert_eq!(d.len(), 8);
    assert_eq!(d.pai(1).unwrap(), None);
    assert!(d.pai(999).is_err());
}

#[test]
fn irmao_com_pai_que_gira_ajusta_o_offset_pela_rotacao_inversa() {
    // pai girado 90° e filho com Pai.girar: um deslocamento de mundo (20, 0) vira offset local (0, -20)
    let json = r#"{ "versao": 1, "entidades": [
      { "id": 1, "nome": "pai", "Transform": { "x": 0.0, "y": 0.0, "rot": 1.5707963267948966 } },
      { "id": 2, "nome": "filho", "Pai": { "id": 1, "dx": 5.0, "dy": 0.0, "girar": true },
        "Transform": { "x": 0.0, "y": 5.0 } } ] }"#;
    let mut d = Documento::de_texto(json).unwrap();
    let novo = d.duplicar_como_irmao(2, 20.0, 0.0).unwrap();
    let c = entidade(&d, novo);
    let (dx, dy) = (
        c["Pai"]["dx"].as_f64().unwrap(),
        c["Pai"]["dy"].as_f64().unwrap(),
    );
    assert!(
        (dx - 5.0).abs() < 1e-9 && (dy + 20.0).abs() < 1e-9,
        "offset {dx},{dy}"
    );
    assert_eq!(c["Pai"]["girar"], true);
    assert_eq!(
        xy(&c),
        (20.0, 5.0),
        "Transform recebe o deslocamento de mundo"
    );
}

#[test]
fn mover_um_filho_muda_a_distancia_ao_pai_e_leva_os_dele() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    let pai = d.criar_retangulo("pai", 100.0, 100.0).unwrap();
    let filho = d.criar_retangulo("filho", 110.0, 100.0).unwrap();
    let neto = d.criar_retangulo("neto", 115.0, 100.0).unwrap();
    d.definir_pai(filho, Some(pai)).unwrap();
    d.definir_pai(neto, Some(filho)).unwrap();
    d.mover(filho, 130.0, 80.0).unwrap();
    let ent = |d: &Documento, id: u64| -> serde_json::Value {
        let j: serde_json::Value = serde_json::from_str(&d.para_texto()).unwrap();
        let l = j["entidades"].as_array().unwrap().clone();
        l.into_iter().find(|e| e["id"] == id).unwrap()
    };
    let f = ent(&d, filho);
    assert_eq!(
        (f["Pai"]["dx"].as_f64(), f["Pai"]["dy"].as_f64()),
        (Some(30.0), Some(-20.0))
    );
    assert_eq!(f["Transform"]["x"].as_f64(), Some(130.0));
    let n = ent(&d, neto);
    assert_eq!(n["Transform"]["x"].as_f64(), Some(135.0));
    assert_eq!(n["Pai"]["dx"].as_f64(), Some(5.0));
    // O pai anda e o filho mantém a distância.
    d.mover(pai, 0.0, 0.0).unwrap();
    let f = ent(&d, filho);
    assert_eq!(
        (f["Transform"]["x"].as_f64(), f["Pai"]["dx"].as_f64()),
        (Some(30.0), Some(30.0))
    );
}
