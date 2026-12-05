//! A ABI C do editor, usada como o Flutter a usa: só handle, números e buffers.
use editor_ffi::*;
use std::path::PathBuf;

fn fixture() -> String {
    PathBuf::from(env!("CARGO_MANIFEST_DIR"))
        .join("../editor-core/tests/fixtures/cena-jogo.json")
        .to_string_lossy()
        .into_owned()
}

fn erro(e: *mut Editor) -> String {
    unsafe {
        let n = ef_erro_len(e);
        let mut v = vec![0u8; n];
        assert_eq!(ef_erro_copiar(e, v.as_mut_ptr(), n), n);
        String::from_utf8(v).unwrap()
    }
}

fn itens(e: *mut Editor, previa: bool) -> (c_int, Vec<f32>) {
    let mut p: *const f32 = std::ptr::null();
    let mut n = 0usize;
    let r = unsafe {
        if previa {
            ef_itens_previa(e, &mut p, &mut n)
        } else {
            ef_itens_documento(e, &mut p, &mut n)
        }
    };
    let s = if n == 0 {
        vec![]
    } else {
        unsafe { std::slice::from_raw_parts(p, n * ef_itens_stride() as usize) }.to_vec()
    };
    (r, s)
}

use std::os::raw::c_int;

fn abrir(e: *mut Editor, c: &str) -> c_int {
    unsafe { ef_abrir(e, c.as_ptr(), c.len()) }
}

#[test]
fn abrir_selecionar_editar_e_salvar() {
    let e = ef_novo();
    assert_eq!(abrir(e, &fixture()), EF_OK);
    assert_eq!(unsafe { ef_alterado(e) }, 0);
    let (r, v) = itens(e, false);
    assert_eq!(r, EF_OK);
    assert_eq!(v.len(), 12 * ITEM_FLOATS as usize);
    // bloco_a: id 1 em (200,330), 60x40
    let mut id = 0u64;
    assert_eq!(unsafe { ef_escolher(e, 210.0, 340.0, &mut id) }, EF_OK);
    assert_eq!(id, 1);
    assert_eq!(
        unsafe { ef_escolher(e, 1.0, 1.0, &mut id) },
        EF_NAO_ENCONTRADO
    );

    unsafe {
        assert_eq!(ef_mover(e, 1, 250.0, 300.0), EF_OK);
        assert_eq!(ef_definir_cor(e, 1, 255, 0, 10), EF_OK);
        assert_eq!(ef_definir_tamanho(e, 1, 70, 50), EF_OK);
        assert_eq!(ef_definir_velocidade(e, 1, 5.0, -5.0), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        let mut p = [0f64; 9];
        assert_eq!(ef_propriedades(e, 1, p.as_mut_ptr(), 9), EF_OK);
        assert_eq!(p, [250.0, 300.0, 70.0, 50.0, 255.0, 0.0, 10.0, 5.0, -5.0]);
    }

    let dir = tempfile::tempdir().unwrap();
    let saida = dir.path().join("cena.json").to_string_lossy().into_owned();
    assert_eq!(unsafe { ef_salvar(e, saida.as_ptr(), saida.len()) }, EF_OK);
    assert_eq!(unsafe { ef_alterado(e) }, 0);

    // reabrir num editor novo: o que foi editado voltou
    let e2 = ef_novo();
    assert_eq!(abrir(e2, &saida), EF_OK);
    let mut p = [0f64; 9];
    assert_eq!(unsafe { ef_propriedades(e2, 1, p.as_mut_ptr(), 9) }, EF_OK);
    assert_eq!(p, [250.0, 300.0, 70.0, 50.0, 255.0, 0.0, 10.0, 5.0, -5.0]);
    unsafe {
        ef_liberar(e);
        ef_liberar(e2);
    }
}

#[test]
fn criar_e_apagar() {
    let e = ef_novo();
    let mut id = 0u64;
    unsafe {
        assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK);
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        assert_eq!(ef_apagar(e, id), EF_OK);
        assert!(itens(e, false).1.is_empty());
        assert_eq!(ef_apagar(e, id), EF_RECUSADO);
    }
    assert!(!erro(e).is_empty());
    unsafe { ef_liberar(e) };
}

#[test]
fn erros_tem_codigo_e_mensagem_recuperavel() {
    let e = ef_novo();
    let c = "/nao/existe/cena.json";
    assert_eq!(abrir(e, c), EF_RECUSADO);
    assert!(!erro(e).is_empty());
    // mensagem maior que o buffer: nada copiado, devolve o tamanho
    let n = unsafe { ef_erro_len(e) };
    let mut pequeno = [0u8; 2];
    assert_eq!(unsafe { ef_erro_copiar(e, pequeno.as_mut_ptr(), 2) }, n);
    assert_eq!(pequeno, [0, 0]);
    // sucesso limpa a mensagem
    assert_eq!(unsafe { ef_validar(e) }, EF_OK);
    assert_eq!(unsafe { ef_erro_len(e) }, 0);
    // argumentos inválidos
    assert_eq!(unsafe { ef_validar(std::ptr::null_mut()) }, EF_ARGUMENTO);
    assert_eq!(
        unsafe { ef_criar(e, 0.0, 0.0, std::ptr::null_mut()) },
        EF_ARGUMENTO
    );
    assert_eq!(unsafe { ef_salvar(e, std::ptr::null(), 0) }, EF_ARGUMENTO); // sem caminho
    assert_eq!(unsafe { ef_mover(e, 99, f64::NAN, 0.0) }, EF_RECUSADO);
    unsafe {
        ef_liberar(e);
        ef_liberar(std::ptr::null_mut());
    }
}

#[test]
fn previa_roda_o_runtime_e_edicao_a_encerra() {
    let e = ef_novo();
    let mut id = 0u64;
    unsafe {
        assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK);
        assert_eq!(ef_definir_velocidade(e, id, 60.0, 0.0), EF_OK);
        assert_eq!(ef_previa_ativa(e), 0);
        assert_eq!(itens(e, true).0, EF_SEM_PREVIA);
        assert_eq!(ef_previa_iniciar(e), EF_OK);
        assert_eq!(ef_previa_ativa(e), 1);
        let mut passos = 0u32;
        // 1 s reais em chamadas de 1/30 s => 2 passos cada
        for _ in 0..30 {
            assert_eq!(ef_previa_avancar(e, 1.0 / 30.0, &mut passos), EF_OK);
            assert!(passos <= 2 + 1);
        }
        let (r, v) = itens(e, true);
        assert_eq!(r, EF_OK);
        assert!((v[1] - 70.0).abs() < 1.5, "x = {}", v[1]);
        assert_eq!(v[2], 20.0);
        // o documento não mudou
        assert_eq!(itens(e, false).1[1], 10.0);
        // atraso grande: no máximo 4 passos
        assert_eq!(ef_previa_avancar(e, 5.0, &mut passos), EF_OK);
        assert_eq!(passos, 4);
        // editar encerra a prévia
        assert_eq!(ef_mover(e, id, 11.0, 20.0), EF_OK);
        assert_eq!(ef_previa_ativa(e), 0);
        assert_eq!(ef_previa_avancar(e, 0.1, &mut passos), EF_SEM_PREVIA);
        assert_eq!(ef_previa_iniciar(e), EF_OK);
        assert_eq!(ef_previa_parar(e), EF_OK);
        assert_eq!(ef_previa_ativa(e), 0);
        ef_liberar(e);
    }
}

#[test]
fn salvar_recusa_cena_invalida_sem_gravar() {
    let t = r#"{"formato":1,"estado":{},"entidades":[{"id":1,"Transform":{"x":0,"y":0}},{"id":1,"Transform":{"x":1,"y":1}}]}"#;
    let dir = tempfile::tempdir().unwrap();
    let origem = dir.path().join("invalida.json");
    std::fs::write(&origem, t).unwrap();
    let e = ef_novo();
    let o = origem.to_string_lossy().into_owned();
    // abrir já recusa (o editor-core valida a estrutura) ou salvar recusa; em ambos nada novo é gravado
    let r = abrir(e, &o);
    if r == EF_OK {
        let destino = dir.path().join("saida.json").to_string_lossy().into_owned();
        assert_eq!(
            unsafe { ef_salvar(e, destino.as_ptr(), destino.len()) },
            EF_RECUSADO
        );
        assert!(!std::path::Path::new(&destino).exists());
        assert_eq!(unsafe { ef_previa_iniciar(e) }, EF_RECUSADO);
    } else {
        assert_eq!(r, EF_RECUSADO);
    }
    assert!(!erro(e).is_empty());
    unsafe { ef_liberar(e) };
}

#[test]
fn constantes_da_abi() {
    assert_eq!(ef_abi_versao(), 1);
    assert_eq!(ef_itens_stride(), 8);
    let (mut w, mut h) = (0f32, 0f32);
    assert_eq!(unsafe { ef_tela(&mut w, &mut h) }, EF_OK);
    assert_eq!((w, h), (800.0, 450.0));
}
