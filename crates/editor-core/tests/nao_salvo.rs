//! Estado de "alterações não salvas": compara o conteúdo com o último salvo, não conta edições.
use editor_core::Documento;
use std::path::PathBuf;

fn fixture() -> PathBuf {
    PathBuf::from(env!("CARGO_MANIFEST_DIR")).join("tests/fixtures/cena-jogo.json")
}

#[test]
fn recem_aberto_e_cena_nova_nao_estao_alterados() {
    assert!(!Documento::abrir(&fixture()).unwrap().alterado());
    assert!(!Documento::novo().alterado());
}

#[test]
fn editar_marca_e_voltar_ao_valor_original_desmarca() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    d.mover(1, 250.0, 300.0).unwrap();
    assert!(d.alterado());
    d.mover(1, 200.0, 330.0).unwrap(); // valor original (no arquivo é inteiro, aqui vai como decimal)
    assert!(!d.alterado());

    d.definir_cor(1, [1, 2, 3]).unwrap();
    assert!(d.alterado());
    assert!(d.alterado(), "a edição da cor do bloco 1 continua pendente");
}

#[test]
fn edicao_que_nao_muda_nada_nao_marca() {
    let dir = tempfile::tempdir().unwrap();
    let mut d = Documento::novo();
    let id = d.criar_retangulo("a", 100.0, 80.0).unwrap();
    d.definir_velocidade(id, 3.0, 4.0).unwrap();
    d.salvar(&dir.path().join("cena.json")).unwrap();
    assert!(!d.alterado());
    let v = d.vista(id).unwrap();
    d.mover(id, v.x, v.y).unwrap();
    d.definir_cor(id, v.cor).unwrap();
    d.definir_tamanho(id, v.w, v.h).unwrap();
    d.definir_velocidade(id, v.vx, v.vy).unwrap();
    d.definir_nome(id, &v.nome).unwrap();
    assert!(!d.alterado());
}

#[test]
fn criar_e_apagar_o_criado_volta_ao_estado_salvo() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    let id = d.criar_retangulo("novo", 10.0, 10.0).unwrap();
    assert!(d.alterado());
    d.apagar(id).unwrap();
    assert!(!d.alterado());
}

#[test]
fn operacao_recusada_nao_altera_nada() {
    let mut d = Documento::abrir(&fixture()).unwrap();
    let antes = d.json().clone();
    assert!(d.mover(999, 1.0, 1.0).is_err()); // espada tem Pai
    assert!(d.mover(1, f64::NAN, 0.0).is_err());
    assert!(d.definir_tamanho(1, 0, 5).is_err());
    assert!(d.definir_nome(1, "").is_err());
    assert!(d.apagar(9999).is_err());
    assert!(!d.alterado());
    assert_eq!(&antes, d.json());
}

#[test]
fn salvar_limpa_e_nova_edicao_marca_de_novo() {
    let dir = tempfile::tempdir().unwrap();
    let arq = dir.path().join("cena.json");
    let mut d = Documento::abrir(&fixture()).unwrap();
    d.mover(1, 250.0, 300.0).unwrap();
    d.salvar(&arq).unwrap();
    assert!(!d.alterado());
    // voltar ao valor original agora É uma alteração (o salvo é o novo)
    d.mover(1, 200.0, 330.0).unwrap();
    assert!(d.alterado());
    // abrir o arquivo salvo dá um documento limpo
    assert!(!Documento::abrir(&arq).unwrap().alterado());
}

#[test]
fn falha_ao_salvar_mantem_alterado() {
    let dir = tempfile::tempdir().unwrap();
    let mut d = Documento::abrir(&fixture()).unwrap();
    d.mover(1, 250.0, 300.0).unwrap();
    let ruim = dir.path().join("nao/existe/cena.json");
    assert!(d.salvar(&ruim).is_err());
    assert!(d.alterado());
}
