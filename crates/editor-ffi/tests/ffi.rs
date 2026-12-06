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
    // bloco_a: id 1 com centro em (200,330), 60x40 => retângulo de desenho em (170,310)
    assert_eq!(&v[0..5], &[1.0, 170.0, 310.0, 60.0, 40.0]);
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
        // centro x = 70 => esquerda 60 (retângulo padrão 20x20); centro y = 20 => topo 10
        assert!((v[1] - 60.0).abs() < 1.5, "esq = {}", v[1]);
        assert_eq!(v[2], 10.0);
        // o documento não mudou (centro 10 => esquerda 0)
        assert_eq!(itens(e, false).1[1], 0.0);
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

#[test]
fn nomes_em_lote_e_renomear() {
    let e = ef_novo();
    assert_eq!(abrir(e, &fixture()), EF_OK);
    let ler = |e: *mut Editor| -> Vec<String> {
        let mut p: *const u8 = std::ptr::null();
        let mut n = 0usize;
        assert_eq!(unsafe { ef_nomes_documento(e, &mut p, &mut n) }, EF_OK);
        let b = unsafe { std::slice::from_raw_parts(p, n) };
        let mut v = vec![];
        let mut i = 0;
        while i < b.len() {
            let t = u32::from_le_bytes(b[i..i + 4].try_into().unwrap()) as usize;
            v.push(String::from_utf8(b[i + 4..i + 4 + t].to_vec()).unwrap());
            i += 4 + t;
        }
        v
    };
    let antes = ler(e);
    assert_eq!(antes.len(), 12);
    assert_eq!(antes[0], "bloco_a");
    let novo = "caixa ção";
    assert_eq!(
        unsafe { ef_definir_nome(e, 1, novo.as_ptr(), novo.len()) },
        EF_OK
    );
    assert_eq!(ler(e)[0], novo);
    assert_eq!(
        unsafe { ef_definir_nome(e, 1, std::ptr::null(), 0) },
        EF_RECUSADO
    ); // vazio
    unsafe { ef_liberar(e) };
}

#[test]
fn exportar_grava_o_pacote_e_recusa_pasta_vazia() {
    let e = ef_novo();
    assert_eq!(abrir(e, &fixture()), EF_OK);
    let dir = tempfile::tempdir().unwrap();
    let pasta = dir.path().join("jogo").to_string_lossy().into_owned();
    assert_eq!(
        unsafe { ef_exportar(e, pasta.as_ptr(), pasta.len()) },
        EF_OK
    );
    assert!(dir.path().join("jogo/cena.json").is_file());
    assert!(dir.path().join("jogo/assets").is_dir());
    assert_eq!(unsafe { ef_exportar(e, std::ptr::null(), 0) }, EF_ARGUMENTO);
    unsafe { ef_liberar(e) };
}

/// Linha no mesmo formato do `player --despejar`: `ret x y w h r g b` (canto superior esquerdo, 2 casas).
fn linha(v: &[f32]) -> String {
    format!(
        "ret {:.2} {:.2} {:.2} {:.2} {} {} {}\n",
        v[1], v[2], v[3], v[4], v[5] as u8, v[6] as u8, v[7] as u8
    )
}

/// Teste controlado da posição: entidade com centro em (100, 80), 20x20, parada e com velocidade.
/// Compara documento, prévia (runtime real), cena salva, cena reaberta e (na CI, ver abaixo) o player.
#[test]
fn posicao_controlada_100_80() {
    for (nome, vx, passos, esperado) in [
        (
            "parado",
            0.0,
            60u32,
            "ret 90.00 70.00 20.00 20.00 64 196 255\n",
        ),
        (
            "movendo",
            60.0,
            60u32,
            "ret 150.00 70.00 20.00 20.00 64 196 255\n",
        ),
    ] {
        let e = ef_novo();
        let mut id = 0u64;
        unsafe {
            assert_eq!(ef_criar(e, 100.0, 80.0, &mut id), EF_OK);
            assert_eq!(ef_definir_velocidade(e, id, vx, 0.0), EF_OK);
        }
        // 1) documento (editor): centro (100,80) => canto (90,70)
        assert_eq!(
            linha(&itens(e, false).1),
            "ret 90.00 70.00 20.00 20.00 64 196 255\n",
            "{nome}"
        );
        let mut p = [0f64; 9];
        assert_eq!(unsafe { ef_propriedades(e, id, p.as_mut_ptr(), 9) }, EF_OK);
        assert_eq!(
            (p[0], p[1], p[7]),
            (100.0, 80.0, vx),
            "{nome}: o painel mostra o centro"
        );

        // 2) prévia no runtime real
        unsafe {
            assert_eq!(ef_previa_iniciar(e), EF_OK);
            assert_eq!(
                linha(&itens(e, true).1),
                "ret 90.00 70.00 20.00 20.00 64 196 255\n",
                "{nome}: quadro 0"
            );
            let mut n = 0u32;
            for _ in 0..passos {
                // 1/60 s por chamada: exatamente um passo fixo cada
                assert_eq!(ef_previa_avancar(e, 1.0 / 60.0 + 1e-6, &mut n), EF_OK);
                assert_eq!(n, 1);
            }
        }
        let previa = linha(&itens(e, true).1);
        assert_eq!(previa, esperado, "{nome}: prévia depois de {passos} passos");
        unsafe { assert_eq!(ef_previa_parar(e), EF_OK) };

        // 3) cena salva: o JSON guarda o centro, nunca o canto
        let dir = tempfile::tempdir().unwrap();
        let caminho = dir.path().join("cena.json").to_string_lossy().into_owned();
        assert_eq!(
            unsafe { ef_salvar(e, caminho.as_ptr(), caminho.len()) },
            EF_OK
        );
        let j: serde_json::Value =
            serde_json::from_str(&std::fs::read_to_string(&caminho).unwrap()).unwrap();
        let ent = &j["entidades"][0];
        assert_eq!(
            (&ent["Transform"]["x"], &ent["Transform"]["y"]),
            (&serde_json::json!(100.0), &serde_json::json!(80.0)),
            "{nome}"
        );

        // 4) reabertura: mesmo retângulo no editor e mesma prévia
        let e2 = ef_novo();
        assert_eq!(abrir(e2, &caminho), EF_OK);
        assert_eq!(
            linha(&itens(e2, false).1),
            "ret 90.00 70.00 20.00 20.00 64 196 255\n",
            "{nome}: reaberto"
        );
        unsafe {
            assert_eq!(ef_previa_iniciar(e2), EF_OK);
            let mut n = 0u32;
            for _ in 0..passos {
                assert_eq!(ef_previa_avancar(e2, 1.0 / 60.0 + 1e-6, &mut n), EF_OK);
            }
        }
        assert_eq!(
            linha(&itens(e2, true).1),
            esperado,
            "{nome}: prévia reaberta"
        );

        // 5) player: a CI exporta cada caso e roda `player --despejar` (ver EDITOR_EXPORT_DIR)
        if let Ok(base) = std::env::var("EDITOR_EXPORT_DIR") {
            let pasta = format!("{base}/{nome}/jogo");
            assert_eq!(
                unsafe { ef_exportar(e, pasta.as_ptr(), pasta.len()) },
                EF_OK
            );
            std::fs::write(format!("{base}/{nome}/esperado.txt"), esperado).unwrap();
        }
        unsafe {
            ef_liberar(e);
            ef_liberar(e2);
        }
    }
}

/// Só roda quando a CI pede (EDITOR_EXPORT_DIR): exporta a cena de exemplo para o player abrir em seguida.
#[test]
fn exporta_para_o_player_quando_pedido() {
    let Ok(base) = std::env::var("EDITOR_EXPORT_DIR") else {
        return;
    };
    let pasta = format!("{base}/exemplo/jogo");
    let e = ef_novo();
    assert_eq!(abrir(e, &fixture()), EF_OK);
    assert_eq!(
        unsafe { ef_exportar(e, pasta.as_ptr(), pasta.len()) },
        EF_OK
    );
    unsafe { ef_liberar(e) };
}

#[test]
fn estado_de_nao_salvo_pela_abi() {
    let e = ef_novo();
    unsafe {
        assert_eq!(ef_alterado(e), 0);
        assert_eq!(abrir(e, &fixture()), EF_OK);
        assert_eq!(ef_alterado(e), 0);
        assert_eq!(ef_mover(e, 1, 250.0, 300.0), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(ef_mover(e, 1, 200.0, 330.0), EF_OK); // volta ao original
        assert_eq!(ef_alterado(e), 0);
        // operação recusada não marca
        assert_eq!(ef_mover(e, 12, 1.0, 1.0), EF_RECUSADO);
        assert_eq!(ef_alterado(e), 0);
        // falha ao salvar mantém marcado
        assert_eq!(ef_definir_cor(e, 1, 9, 9, 9), EF_OK);
        let ruim = "/nao/existe/cena.json";
        assert_eq!(ef_salvar(e, ruim.as_ptr(), ruim.len()), EF_RECUSADO);
        assert_eq!(ef_alterado(e), 1);
        // abrir de novo zera
        assert_eq!(abrir(e, &fixture()), EF_OK);
        assert_eq!(ef_alterado(e), 0);
        ef_liberar(e);
    }
}

fn texto_do_handle(e: *mut Editor, campo: u32) -> (c_int, String) {
    let mut p: *const u8 = std::ptr::null();
    let mut n = 0usize;
    let r = unsafe { ef_projeto_texto(e, campo, &mut p, &mut n) };
    let s = if n == 0 {
        String::new()
    } else {
        String::from_utf8(unsafe { std::slice::from_raw_parts(p, n) }.to_vec()).unwrap()
    };
    (r, s)
}

fn recentes(e: *mut Editor) -> Vec<(bool, String, String)> {
    let mut p: *const u8 = std::ptr::null();
    let mut n = 0usize;
    assert_eq!(unsafe { ef_recentes_listar(e, &mut p, &mut n) }, EF_OK);
    let b = if n == 0 {
        vec![]
    } else {
        unsafe { std::slice::from_raw_parts(p, n) }.to_vec()
    };
    let (mut i, mut v) = (0, vec![]);
    let campo = |i: &mut usize| {
        let t = u32::from_le_bytes(b[*i..*i + 4].try_into().unwrap()) as usize;
        let s = String::from_utf8(b[*i + 4..*i + 4 + t].to_vec()).unwrap();
        *i += 4 + t;
        s
    };
    while i < b.len() {
        let existe = b[i] == 1;
        i += 1;
        let nome = campo(&mut i);
        let caminho = campo(&mut i);
        v.push((existe, nome, caminho));
    }
    v
}

#[test]
fn projeto_criar_editar_salvar_fechar_e_reabrir_pela_abi() {
    let dir = tempfile::tempdir().unwrap();
    let cfg = dir
        .path()
        .join("cfg/recentes.json")
        .to_string_lossy()
        .into_owned();
    let pai = dir.path().to_string_lossy().into_owned();
    let e = ef_novo();
    unsafe {
        assert_eq!(ef_projeto_ativo(e), 0);
        assert_eq!(texto_do_handle(e, 0).0, EF_RECUSADO);
        assert_eq!(ef_recentes_config(e, cfg.as_ptr(), cfg.len()), EF_OK);
        assert!(recentes(e).is_empty());

        let nome = "MeuProjeto";
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), nome.as_ptr(), nome.len()),
            EF_OK
        );
        assert_eq!(ef_projeto_ativo(e), 1);
        assert_eq!(ef_alterado(e), 0);
        assert_eq!(texto_do_handle(e, 0).1, "MeuProjeto");
        assert_eq!(texto_do_handle(e, 2).1, "principal");
        let raiz = texto_do_handle(e, 1).1;
        assert!(raiz.ends_with("MeuProjeto"));
        let cena = texto_do_handle(e, 3).1;
        assert!(cena.ends_with("principal.json"));
        assert_eq!(texto_do_handle(e, 9).0, EF_ARGUMENTO);

        // editar e salvar sem informar caminho: grava em cenas/principal.json
        let mut id = 0u64;
        assert_eq!(ef_criar(e, 100.0, 80.0, &mut id), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(ef_salvar(e, std::ptr::null(), 0), EF_OK);
        assert_eq!(ef_alterado(e), 0);
        assert!(std::fs::read_to_string(&cena)
            .unwrap()
            .contains("\"x\": 100"));

        // fechar o projeto volta ao estado sem projeto e cena vazia
        assert_eq!(ef_projeto_fechar(e), EF_OK);
        assert_eq!(ef_projeto_ativo(e), 0);
        assert!(itens(e, false).1.is_empty());

        // reabrir pela pasta: a cena salva volta
        assert_eq!(ef_projeto_abrir(e, raiz.as_ptr(), raiz.len()), EF_OK);
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        assert_eq!(ef_alterado(e), 0);

        // recentes: um só registro (sem duplicar), com nome e caminho
        let r = recentes(e);
        assert_eq!(r.len(), 1);
        assert_eq!(
            (r[0].0, r[0].1.as_str(), r[0].2.as_str()),
            (true, "MeuProjeto", raiz.as_str())
        );
        assert_eq!(ef_recentes_remover(e, raiz.as_ptr(), raiz.len()), EF_OK);
        assert!(recentes(e).is_empty());
        ef_liberar(e);
    }
}

#[test]
fn projeto_erros_tem_codigo_e_nao_mudam_o_estado() {
    let dir = tempfile::tempdir().unwrap();
    let pai = dir.path().to_string_lossy().into_owned();
    let e = ef_novo();
    unsafe {
        let ruim = "a/b";
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), ruim.as_ptr(), ruim.len()),
            EF_RECUSADO
        );
        assert!(!erro(e).is_empty());
        assert_eq!(ef_projeto_ativo(e), 0);
        let vazia = dir.path().join("vazia").to_string_lossy().into_owned();
        assert_eq!(
            ef_projeto_abrir(e, vazia.as_ptr(), vazia.len()),
            EF_RECUSADO
        );
        assert_eq!(ef_projeto_ativo(e), 0);
        // um projeto que falha ao abrir não derruba o que estava aberto
        let nome = "Bom";
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), nome.as_ptr(), nome.len()),
            EF_OK
        );
        let mut id = 0u64;
        assert_eq!(ef_criar(e, 1.0, 2.0, &mut id), EF_OK);
        assert_eq!(
            ef_projeto_abrir(e, vazia.as_ptr(), vazia.len()),
            EF_RECUSADO
        );
        assert_eq!(ef_projeto_ativo(e), 1);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        ef_liberar(e);
    }
}
