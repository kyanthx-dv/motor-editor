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
fn undo_redo_apagar_e_nova_edicao_limpa_refazer() {
    let e = ef_novo();
    let mut id = 0;
    unsafe {
        assert_eq!(ef_pode_desfazer(e), 0);
        assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK);
        assert_eq!(ef_pode_desfazer(e), 1);
        assert_eq!(ef_apagar(e, id), EF_OK);
        assert!(itens(e, false).1.is_empty());
        assert_eq!(ef_desfazer(e), EF_OK);
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        assert_eq!(ef_pode_refazer(e), 1);
        assert_eq!(ef_mover(e, 999, 1.0, 1.0), EF_RECUSADO);
        assert_eq!(ef_refazer(e), EF_OK);
        assert!(itens(e, false).1.is_empty());
        assert_eq!(ef_desfazer(e), EF_OK);
        assert_eq!(ef_criar(e, 30.0, 40.0, &mut id), EF_OK);
        assert_eq!(ef_pode_refazer(e), 0);
        ef_liberar(e);
    }
}

#[test]
fn undo_respeita_o_estado_de_nao_salvo_do_ultimo_salvamento() {
    let e = ef_novo();
    let mut id = 0;
    let dir = tempfile::tempdir().unwrap();
    let caminho = dir.path().join("cena.json").to_string_lossy().into_owned();
    unsafe {
        assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK);
        assert_eq!(ef_salvar(e, caminho.as_ptr(), caminho.len()), EF_OK);
        assert_eq!(ef_mover(e, id, 50.0, 60.0), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(ef_desfazer(e), EF_OK);
        assert_eq!(ef_alterado(e), 0);
        assert_eq!(ef_refazer(e), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        ef_liberar(e);
    }
}

#[test]
fn historico_agrupa_movimentos_continuos_em_uma_entrada() {
    let e = ef_novo();
    let mut id = 0;
    unsafe {
        assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK);
        assert_eq!(ef_historico_iniciar(e), EF_OK);
        assert_eq!(ef_mover(e, id, 20.0, 30.0), EF_OK);
        assert_eq!(ef_mover(e, id, 30.0, 40.0), EF_OK);
        assert_eq!(ef_mover(e, id, 40.0, 50.0), EF_OK);
        assert_eq!(ef_historico_concluir(e), EF_OK);
        assert_eq!(ef_desfazer(e), EF_OK);
        let mut p = [0f64; 9];
        assert_eq!(ef_propriedades(e, id, p.as_mut_ptr(), 9), EF_OK);
        assert_eq!((p[0], p[1]), (10.0, 20.0));
        assert_eq!(
            ef_pode_desfazer(e),
            1,
            "a criação continua sendo uma entrada separada"
        );
        ef_liberar(e);
    }
}

#[test]
fn historico_mantem_no_maximo_cem_entradas() {
    let e = ef_novo();
    let mut id = 0;
    unsafe {
        assert_eq!(ef_criar(e, 0.0, 0.0, &mut id), EF_OK);
        for i in 1..=101 {
            assert_eq!(ef_mover(e, id, i as f64, 0.0), EF_OK);
        }
        for _ in 0..100 {
            assert_eq!(ef_desfazer(e), EF_OK);
        }
        assert_eq!(
            ef_pode_desfazer(e),
            0,
            "a entrada mais antiga foi descartada"
        );
        let mut p = [0f64; 9];
        assert_eq!(ef_propriedades(e, id, p.as_mut_ptr(), 9), EF_OK);
        assert_eq!(p[0], 1.0);
        ef_liberar(e);
    }
}

#[test]
fn duplicar_pela_abi_devolve_novo_id_e_preserva_hierarquia() {
    let e = ef_novo();
    assert_eq!(abrir(e, &fixture()), EF_OK);
    let mut novo = 0u64;
    unsafe {
        assert_eq!(ef_duplicar(e, 11, 20.0, 30.0, &mut novo), EF_OK);
        assert_eq!(novo, 13);
        let mut p = [0f64; 9];
        assert_eq!(ef_propriedades(e, novo, p.as_mut_ptr(), 9), EF_OK);
        assert_eq!(p, [120.0, 280.0, 18.0, 18.0, 64.0, 196.0, 255.0, 12.0, 0.0]);
        assert_eq!(ef_propriedades(e, 14, p.as_mut_ptr(), 9), EF_OK);
        assert_eq!(&p[0..2], &[138.0, 280.0]);
        ef_liberar(e);
    }
}

#[test]
fn duplicar_como_irmao_pela_abi() {
    let e = ef_novo();
    assert_eq!(abrir(e, &fixture()), EF_OK);
    let (mut pai, mut novo) = (7u64, 0u64);
    unsafe {
        assert_eq!(ef_pai(e, 11, &mut pai), EF_OK);
        assert_eq!(pai, 0, "raiz");
        assert_eq!(ef_pai(e, 12, &mut pai), EF_OK);
        assert_eq!(pai, 11);
        assert_eq!(ef_pai(e, 999, &mut pai), EF_RECUSADO);
        // raiz: recusado pela ABI, com mensagem; o documento não muda
        assert_eq!(
            ef_duplicar_como_irmao(e, 11, 20.0, 20.0, &mut novo),
            EF_RECUSADO
        );
        assert!(erro(e).contains("raiz"));
        assert_eq!(ef_alterado(e), 0);
        // filho: a cópia fica sob o mesmo pai
        assert_eq!(ef_duplicar_como_irmao(e, 12, 20.0, 20.0, &mut novo), EF_OK);
        assert_eq!(novo, 13);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(ef_pai(e, novo, &mut pai), EF_OK);
        assert_eq!(pai, 11);
        let mut p = [0f64; 9];
        let mut o = [0f64; 9];
        assert_eq!(ef_propriedades(e, 12, o.as_mut_ptr(), 9), EF_OK);
        assert_eq!(ef_propriedades(e, novo, p.as_mut_ptr(), 9), EF_OK);
        assert_eq!((p[0], p[1]), (o[0] + 20.0, o[1] + 20.0));
        assert_eq!(
            ef_duplicar_como_irmao(e, 12, 0.0, 0.0, std::ptr::null_mut()),
            EF_ARGUMENTO
        );
        ef_liberar(e);
    }
}

#[test]
fn definir_pai_pela_abi() {
    let e = ef_novo();
    assert_eq!(abrir(e, &fixture()), EF_OK);
    let mut pai = 99u64;
    unsafe {
        // heroi(11) e bloco_a(1) são raízes; a espada(12) é filha do heroi
        assert_eq!(ef_definir_pai(e, 1, 11), EF_OK);
        assert_eq!(ef_pai(e, 1, &mut pai), EF_OK);
        assert_eq!(pai, 11);
        assert_eq!(ef_alterado(e), 1);
        // a posição visual não mudou (bloco_a: centro 200,330, 60x40 -> topo-esquerda 170,310)
        let (_, it) = itens(e, false);
        let b = it
            .chunks(ITEM_FLOATS as usize)
            .find(|c| c[0] == 1.0)
            .unwrap();
        assert_eq!((b[1], b[2]), (170.0, 310.0));
        // ciclo: o heroi não pode ser filho do próprio descendente
        assert_eq!(ef_definir_pai(e, 11, 1), EF_RECUSADO);
        assert_eq!(ef_definir_pai(e, 11, 12), EF_RECUSADO);
        assert!(erro(e).contains("ciclo"));
        // tirar do pai (0 = raiz)
        assert_eq!(ef_definir_pai(e, 1, 0), EF_OK);
        assert_eq!(ef_pai(e, 1, &mut pai), EF_OK);
        assert_eq!(pai, 0);
        assert_eq!(ef_alterado(e), 0, "voltou ao estado salvo");
        assert_eq!(ef_definir_pai(e, 999, 11), EF_RECUSADO);
        ef_liberar(e);
    }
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
        assert_eq!(ef_mover(e, 999, 1.0, 1.0), EF_RECUSADO);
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

/// Cenas do projeto: (nome, inicial, aberta).
fn cenas(e: *mut Editor) -> Vec<(String, bool, bool)> {
    let mut p: *const u8 = std::ptr::null();
    let mut n = 0usize;
    assert_eq!(unsafe { ef_cenas_listar(e, &mut p, &mut n) }, EF_OK);
    let b = if n == 0 {
        vec![]
    } else {
        unsafe { std::slice::from_raw_parts(p, n) }.to_vec()
    };
    let (mut i, mut v) = (0, vec![]);
    while i < b.len() {
        let flags = b[i];
        let t = u32::from_le_bytes(b[i + 1..i + 5].try_into().unwrap()) as usize;
        let nome = String::from_utf8(b[i + 5..i + 5 + t].to_vec()).unwrap();
        i += 5 + t;
        v.push((nome, flags & 1 != 0, flags & 2 != 0));
    }
    v
}

fn aberta(e: *mut Editor) -> String {
    texto_do_handle(e, 4).1
}

unsafe fn cena_abrir(e: *mut Editor, n: &str, forcar: c_int) -> c_int {
    ef_cena_abrir(e, n.as_ptr(), n.len(), forcar)
}
unsafe fn cena_criar(e: *mut Editor, n: &str, forcar: c_int) -> c_int {
    ef_cena_criar(e, n.as_ptr(), n.len(), forcar)
}
unsafe fn cena_renomear(e: *mut Editor, de: &str, para: &str, forcar: c_int) -> c_int {
    ef_cena_renomear(e, de.as_ptr(), de.len(), para.as_ptr(), para.len(), forcar)
}
unsafe fn cena_excluir(e: *mut Editor, n: &str) -> c_int {
    ef_cena_excluir(e, n.as_ptr(), n.len())
}
unsafe fn cena_inicial(e: *mut Editor, n: &str) -> c_int {
    ef_cena_definir_inicial(e, n.as_ptr(), n.len())
}

#[test]
fn cenas_trocar_com_alteracoes_pendentes_pela_abi() {
    let dir = tempfile::tempdir().unwrap();
    let pai = dir.path().to_string_lossy().into_owned();
    let e = ef_novo();
    unsafe {
        // sem projeto, tudo de cenas é recusado
        assert_eq!(cena_abrir(e, "x", 0), EF_RECUSADO);
        assert_eq!(cena_criar(e, "x", 0), EF_RECUSADO);
        assert_eq!(
            ef_cenas_listar(e, &mut std::ptr::null(), &mut 0),
            EF_RECUSADO
        );
        let nome = "Jogo";
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), nome.as_ptr(), nome.len()),
            EF_OK
        );
        assert_eq!(cenas(e), [("principal".to_string(), true, true)]);
        assert_eq!(aberta(e), "principal");

        // criar cena: vazia e já aberta
        assert_eq!(cena_criar(e, "menu", 0), EF_OK);
        assert_eq!(aberta(e), "menu");
        assert!(itens(e, false).1.is_empty());
        assert_eq!(
            cenas(e),
            [
                ("menu".to_string(), false, true),
                ("principal".to_string(), true, false)
            ]
        );
        assert!(texto_do_handle(e, 3).1.ends_with("menu.json"));
        // criar de novo / nome ruim: recusado, nada muda
        assert_eq!(cena_criar(e, "menu", 0), EF_RECUSADO);
        assert_eq!(cena_criar(e, "../fora", 0), EF_RECUSADO);
        assert_eq!(cena_criar(e, "a/b", 0), EF_RECUSADO);
        assert_eq!(cena_criar(e, "", 0), EF_RECUSADO);
        assert_eq!(cenas(e).len(), 2);
        assert_eq!(aberta(e), "menu");

        // alteração pendente impede trocar, criar e renomear a aberta; nada é perdido nem criado
        let mut id = 0u64;
        assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(cena_abrir(e, "principal", 0), EF_RECUSADO);
        assert!(erro(e).contains("não salvas"));
        assert_eq!(cena_criar(e, "fase-01", 0), EF_RECUSADO);
        assert_eq!(cenas(e).len(), 2, "recusou antes de criar o arquivo");
        assert_eq!(cena_renomear(e, "menu", "menu2", 0), EF_RECUSADO);
        assert_eq!(aberta(e), "menu");
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        // renomear OUTRA cena não perde nada e mantém o não salvo
        assert_eq!(cena_renomear(e, "principal", "inicio", 0), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(texto_do_handle(e, 2).1, "inicio");

        // salvar e então trocar: o estado de não salvo acompanha a cena aberta
        assert_eq!(ef_salvar(e, std::ptr::null(), 0), EF_OK);
        assert_eq!(cena_abrir(e, "inicio", 0), EF_OK);
        assert_eq!(aberta(e), "inicio");
        assert_eq!(ef_alterado(e), 0);
        assert!(itens(e, false).1.is_empty());
        assert_eq!(cena_abrir(e, "menu", 0), EF_OK);
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        assert_eq!(ef_alterado(e), 0);

        // forçar descarta de propósito
        assert_eq!(ef_mover(e, id, 99.0, 99.0), EF_OK);
        assert_eq!(ef_alterado(e), 1);
        assert_eq!(cena_abrir(e, "inicio", 1), EF_OK);
        assert_eq!(ef_alterado(e), 0);
        assert_eq!(cena_abrir(e, "menu", 0), EF_OK);
        let (_, it) = itens(e, false);
        assert_eq!(
            (it[1], it[2]),
            (0.0, 10.0),
            "o disco tem a posição salva (centro 10,20)"
        );
        // abrir cena que não existe não derruba a aberta
        assert_eq!(cena_abrir(e, "nada", 0), EF_RECUSADO);
        assert_eq!(cena_abrir(e, "../projeto", 0), EF_RECUSADO);
        assert_eq!(aberta(e), "menu");
        ef_liberar(e);
    }
}

#[test]
fn cenas_renomear_inicial_excluir_protegido_e_inicial_pela_abi() {
    let dir = tempfile::tempdir().unwrap();
    let pai = dir.path().to_string_lossy().into_owned();
    let e = ef_novo();
    unsafe {
        let nome = "Jogo";
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), nome.as_ptr(), nome.len()),
            EF_OK
        );
        let raiz = std::path::PathBuf::from(texto_do_handle(e, 1).1);

        // excluir: a inicial e a aberta são protegidas
        assert_eq!(cena_excluir(e, "principal"), EF_RECUSADO);
        assert_eq!(cena_criar(e, "fase-01", 0), EF_OK);
        assert_eq!(cena_excluir(e, "fase-01"), EF_RECUSADO, "está aberta");
        assert_eq!(cena_excluir(e, "principal"), EF_RECUSADO, "é a inicial");
        assert_eq!(cena_excluir(e, "../projeto"), EF_RECUSADO);
        assert_eq!(cenas(e).len(), 2);
        assert!(raiz.join("cenas/principal.json").is_file());

        // renomear a inicial (não aberta): projeto.json acompanha
        assert_eq!(cena_renomear(e, "principal", "menu", 0), EF_OK);
        assert_eq!(texto_do_handle(e, 2).1, "menu");
        assert!(std::fs::read_to_string(raiz.join("projeto.json"))
            .unwrap()
            .contains("\"cena_inicial\": \"menu\""));
        assert_eq!(
            cena_renomear(e, "menu", "fase-01", 0),
            EF_RECUSADO,
            "duplicada"
        );
        assert_eq!(cena_renomear(e, "menu", "a/b", 0), EF_RECUSADO);
        assert_eq!(texto_do_handle(e, 2).1, "menu");

        // renomear a aberta (limpa): continua aberta com o novo nome
        assert_eq!(cena_renomear(e, "fase-01", "fase-um", 0), EF_OK);
        assert_eq!(aberta(e), "fase-um");
        assert!(texto_do_handle(e, 3).1.ends_with("fase-um.json"));
        assert_eq!(ef_alterado(e), 0);

        // trocar a inicial e então excluir a antiga
        assert_eq!(cena_inicial(e, "nada"), EF_RECUSADO);
        assert_eq!(cena_inicial(e, "fase-um"), EF_OK);
        assert_eq!(texto_do_handle(e, 2).1, "fase-um");
        assert_eq!(cena_excluir(e, "menu"), EF_OK);
        assert_eq!(cenas(e), [("fase-um".to_string(), true, true)]);

        // com projeto aberto, nada é aberto nem salvo fora de cenas/
        let fora = dir.path().join("fora.json").to_string_lossy().into_owned();
        assert_eq!(ef_salvar(e, fora.as_ptr(), fora.len()), EF_RECUSADO);
        assert!(!std::path::Path::new(&fora).exists());
        assert_eq!(abrir(e, &fixture()), EF_RECUSADO);
        assert_eq!(aberta(e), "fase-um");

        // reabrir o projeto do disco: cena inicial existe e é a mesma
        assert_eq!(ef_projeto_fechar(e), EF_OK);
        assert_eq!(texto_do_handle(e, 4).0, EF_RECUSADO);
        let r = raiz.to_string_lossy().into_owned();
        assert_eq!(ef_projeto_abrir(e, r.as_ptr(), r.len()), EF_OK);
        assert_eq!(aberta(e), "fase-um");
        ef_liberar(e);
    }
}

#[test]
fn cenas_erro_de_escrita_nao_perde_alteracoes_pela_abi() {
    let dir = tempfile::tempdir().unwrap();
    let pai = dir.path().to_string_lossy().into_owned();
    let e = ef_novo();
    unsafe {
        let nome = "Jogo";
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), nome.as_ptr(), nome.len()),
            EF_OK
        );
        let raiz = std::path::PathBuf::from(texto_do_handle(e, 1).1);
        let mut id = 0u64;
        assert_eq!(ef_criar(e, 1.0, 2.0, &mut id), EF_OK);
        // salvar falha: o temporário não pode ser gravado
        let tmp = raiz.join("cenas/principal.json.tmp");
        std::fs::create_dir(&tmp).unwrap();
        assert_eq!(ef_salvar(e, std::ptr::null(), 0), EF_RECUSADO);
        assert!(!erro(e).is_empty());
        assert_eq!(ef_alterado(e), 1, "continua não salvo");
        assert_eq!(
            cena_criar(e, "outra", 0),
            EF_RECUSADO,
            "não troca com pendência"
        );
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        // problema resolvido: salva e segue
        std::fs::remove_dir(&tmp).unwrap();
        assert_eq!(ef_salvar(e, std::ptr::null(), 0), EF_OK);
        assert_eq!(ef_alterado(e), 0);

        // renomear a inicial com o projeto.json impossível de gravar: tudo volta
        let proj = raiz.join("projeto.json");
        std::fs::remove_file(&proj).unwrap();
        std::fs::create_dir(&proj).unwrap();
        assert_eq!(cena_renomear(e, "principal", "menu", 0), EF_RECUSADO);
        assert_eq!(aberta(e), "principal");
        assert_eq!(texto_do_handle(e, 2).1, "principal");
        assert!(raiz.join("cenas/principal.json").is_file());
        assert!(!raiz.join("cenas/menu.json").exists());
        assert_eq!(
            cena_inicial(e, "principal"),
            EF_OK,
            "já é a inicial: nada a gravar"
        );
        assert_eq!(ef_alterado(e), 0);
        assert_eq!(itens(e, false).1.len(), ITEM_FLOATS as usize);
        ef_liberar(e);
    }
}

// ---------- sprites pela ABI ----------

fn escrever_png(dir: &std::path::Path, nome: &str, w: u32, h: u32) -> String {
    let mut b = vec![137u8, 80, 78, 71, 13, 10, 26, 10];
    b.extend_from_slice(&13u32.to_be_bytes());
    b.extend_from_slice(b"IHDR");
    b.extend_from_slice(&w.to_be_bytes());
    b.extend_from_slice(&h.to_be_bytes());
    b.extend_from_slice(&[8, 6, 0, 0, 0]);
    b.extend_from_slice(&[0; 4]);
    let p = dir.join(nome);
    std::fs::write(&p, b).unwrap();
    p.to_string_lossy().into_owned()
}

fn bytes_do_buffer(r: c_int, p: *const u8, n: usize) -> (c_int, Vec<u8>) {
    let v = if n == 0 {
        vec![]
    } else {
        unsafe { std::slice::from_raw_parts(p, n) }.to_vec()
    };
    (r, v)
}

fn caixa(e: *mut Editor, id: u64) -> [f32; 4] {
    let (_, v) = itens(e, false);
    let s = ITEM_FLOATS as usize;
    for k in 0..v.len() / s {
        if v[k * s] as u64 == id {
            return [v[k * s + 1], v[k * s + 2], v[k * s + 3], v[k * s + 4]];
        }
    }
    panic!("entidade {id} não está no quadro");
}

#[test]
fn sprite_pela_abi_importar_definir_editar_desfazer_e_reabrir() {
    let dir = tempfile::tempdir().unwrap();
    let cfg = dir
        .path()
        .join("cfg/recentes.json")
        .to_string_lossy()
        .into_owned();
    let pai = dir.path().to_string_lossy().into_owned();
    let png = escrever_png(dir.path(), "heroi.png", 32, 48);
    let e = ef_novo();
    unsafe {
        // sem projeto não há assets
        assert_eq!(
            ef_sprite_definir(e, 1, "heroi.png".as_ptr(), 9),
            EF_RECUSADO
        );
        let (mut p, mut n) = (std::ptr::null(), 0usize);
        assert_eq!(ef_assets_listar(e, &mut p, &mut n), EF_RECUSADO);

        assert_eq!(ef_recentes_config(e, cfg.as_ptr(), cfg.len()), EF_OK);
        let nome = "Jogo";
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), nome.as_ptr(), nome.len()),
            EF_OK
        );
        let mut id = 0u64;
        assert_eq!(ef_criar(e, 100.0, 200.0, &mut id), EF_OK);

        // importar: devolve o nome relativo e aparece na lista
        let r = ef_asset_importar(e, png.as_ptr(), png.len(), &mut p, &mut n);
        assert_eq!(bytes_do_buffer(r, p, n), (EF_OK, b"heroi.png".to_vec()));
        let r = ef_assets_listar(e, &mut p, &mut n);
        let (r, buf) = bytes_do_buffer(r, p, n);
        assert_eq!(r, EF_OK);
        assert_eq!(buf, [&9u32.to_le_bytes()[..], b"heroi.png"].concat());
        // importar de novo é recusado (não sobrescreve)
        assert_eq!(
            ef_asset_importar(e, png.as_ptr(), png.len(), &mut p, &mut n),
            EF_RECUSADO
        );

        // definir: caixa 32x48 centrada em (100,200)
        assert_eq!(
            ef_sprite_definir(e, id, "../x.png".as_ptr(), 8),
            EF_RECUSADO
        );
        assert_eq!(
            ef_sprite_definir(e, id, "Heroi.png".as_ptr(), 9),
            EF_RECUSADO
        );
        assert_eq!(ef_sprite_definir(e, id, "heroi.png".as_ptr(), 9), EF_OK);
        assert_eq!(caixa(e, id), [84.0, 176.0, 32.0, 48.0]);
        let mut info = [0f64; 6];
        assert_eq!(ef_sprite_info(e, id, info.as_mut_ptr(), 6), EF_OK);
        assert_eq!(info, [1.0, 0.5, 0.5, 0.0, 0.0, 1.0]);
        let r = ef_sprite_arquivo(e, id, &mut p, &mut n);
        assert_eq!(bytes_do_buffer(r, p, n), (EF_OK, b"heroi.png".to_vec()));

        // escala e origem mudam a caixa; flip entra na info
        assert_eq!(ef_sprite_escala(e, id, 2.0), EF_OK);
        assert_eq!(ef_sprite_origem(e, id, 0.5, 1.0), EF_OK);
        assert_eq!(ef_sprite_flip(e, id, 1, 0), EF_OK);
        assert_eq!(caixa(e, id), [68.0, 104.0, 64.0, 96.0]);
        assert_eq!(ef_sprite_info(e, id, info.as_mut_ptr(), 6), EF_OK);
        assert_eq!(info, [1.0, 0.5, 1.0, 1.0, 0.0, 2.0]);
        assert_eq!(ef_sprite_escala(e, id, 0.0), EF_RECUSADO);
        assert_eq!(ef_sprite_origem(e, id, 2.0, 0.0), EF_RECUSADO);

        // cada edição é uma entrada de histórico: desfazer 3x volta ao sprite padrão
        for _ in 0..3 {
            assert_eq!(ef_desfazer(e), EF_OK);
        }
        assert_eq!(ef_sprite_info(e, id, info.as_mut_ptr(), 6), EF_OK);
        assert_eq!(info, [1.0, 0.5, 0.5, 0.0, 0.0, 1.0]);
        assert_eq!(caixa(e, id), [84.0, 176.0, 32.0, 48.0]);
        for _ in 0..3 {
            assert_eq!(ef_refazer(e), EF_OK);
        }

        // salvar, fechar e reabrir: as dimensões voltam a ser lidas do projeto
        assert_eq!(ef_salvar(e, std::ptr::null(), 0), EF_OK);
        let raiz = texto_do_handle(e, 1).1;
        assert_eq!(ef_projeto_fechar(e), EF_OK);
        assert_eq!(ef_projeto_abrir(e, raiz.as_ptr(), raiz.len()), EF_OK);
        assert_eq!(caixa(e, id), [68.0, 104.0, 64.0, 96.0]);

        // exportar: o pacote leva cena.json e o PNG usado, na subpasta certa
        let pacote = dir.path().join("pacote");
        let pp = pacote.to_string_lossy().into_owned();
        assert_eq!(ef_exportar(e, pp.as_ptr(), pp.len()), EF_OK);
        assert!(std::fs::read_to_string(pacote.join("cena.json"))
            .unwrap()
            .contains("\"Sprite\""));
        assert_eq!(
            std::fs::metadata(pacote.join("assets/heroi.png"))
                .unwrap()
                .len(),
            std::fs::metadata(&png).unwrap().len()
        );
        // asset apagado do projeto: a exportação é recusada e não cria o pacote novo
        std::fs::remove_file(texto_do_handle(e, 1).1 + "/assets/heroi.png").unwrap();
        let pacote2 = dir.path().join("pacote2");
        let pp2 = pacote2.to_string_lossy().into_owned();
        assert_eq!(ef_exportar(e, pp2.as_ptr(), pp2.len()), EF_RECUSADO);
        assert!(!pacote2.join("cena.json").exists());

        // remover volta ao visual do Retangulo
        assert_eq!(ef_sprite_remover(e, id), EF_OK);
        assert_eq!(ef_sprite_remover(e, id), EF_RECUSADO);
        assert_eq!(caixa(e, id), [90.0, 190.0, 20.0, 20.0]);
        ef_liberar(e);
    }
}

fn avancado(e: *mut Editor, op: i32, id: u64, a: &str, b: &str) -> (c_int, String) {
    let mut p: *const u8 = std::ptr::null();
    let mut n = 0usize;
    let r = unsafe {
        ef_avancado(
            e,
            op,
            id,
            a.as_ptr(),
            a.len(),
            b.as_ptr(),
            b.len(),
            &mut p,
            &mut n,
        )
    };
    let t = if p.is_null() {
        String::new()
    } else {
        String::from_utf8(unsafe { std::slice::from_raw_parts(p, n) }.to_vec()).unwrap()
    };
    (r, t)
}

#[test]
fn a_tela_do_jogo_vem_do_documento_aberto() {
    let e = ef_novo();
    assert_eq!(avancado(e, 13, 0, "", "").1, "null");
    let vertical = r#"{"orientacao":"vertical"}"#;
    assert_eq!(avancado(e, 4, 0, "tela", vertical).0, EF_OK);
    assert_eq!(avancado(e, 13, 0, "", "").1, vertical);
    unsafe { ef_liberar(e) };
}

#[test]
fn avancado_componentes_estado_e_undo() {
    let e = ef_novo();
    let mut id = 0u64;
    unsafe { assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK) };
    assert_eq!(
        avancado(e, 1, id, "Body", r#"{"raio":8,"massa":1}"#).0,
        EF_OK
    );
    assert!(avancado(e, 0, id, "", "").1.contains("\"raio\":8"));
    // JSON inválido, nome da interface e operação inexistente são recusados sem mexer no documento
    assert_eq!(avancado(e, 1, id, "Body", "{quebrado").0, EF_RECUSADO);
    assert_eq!(avancado(e, 1, id, "Transform", "{}").0, EF_RECUSADO);
    assert_eq!(avancado(e, 99, id, "", "").0, EF_ARGUMENTO);
    // estado
    assert_eq!(avancado(e, 4, 0, "musica", "\"musica\"").0, EF_OK);
    assert!(avancado(e, 3, 0, "", "").1.contains("musica"));
    assert_eq!(avancado(e, 4, 0, "musica", "").0, EF_OK);
    assert!(!avancado(e, 3, 0, "", "").1.contains("musica"));
    // quadro
    assert_eq!(
        avancado(e, 9, id, "24,24", "").0,
        EF_RECUSADO,
        "sem Sprite não há quadro"
    );
    // sem projeto, scripts são recusados
    assert_eq!(avancado(e, 5, 0, "", "").0, EF_RECUSADO);
    // desfazer volta o componente
    unsafe {
        for _ in 0..3 {
            assert_eq!(ef_desfazer(e), EF_OK);
        }
    }
    assert_eq!(avancado(e, 0, id, "", "").1, "{}");
    unsafe { ef_liberar(e) };
}

#[test]
fn o_jogo_que_se_entrega_comeca_na_cena_inicial_seja_qual_for_a_aberta() {
    let dir = tempfile::tempdir().unwrap();
    let pai = dir.path().to_string_lossy().into_owned();
    let e = ef_novo();
    let quantas = |pasta: &str| {
        let t = std::fs::read_to_string(format!("{pasta}/cena.json")).unwrap();
        let v: serde_json::Value = serde_json::from_str(&t).unwrap();
        v["entidades"].as_array().unwrap().len()
    };
    unsafe {
        assert_eq!(
            ef_projeto_criar(e, pai.as_ptr(), pai.len(), "Jogo".as_ptr(), 4),
            EF_OK
        );
        let mut id = 0u64;
        assert_eq!(ef_criar(e, 10.0, 20.0, &mut id), EF_OK);
        assert_eq!(ef_salvar(e, std::ptr::null(), 0), EF_OK);
        assert_eq!(cena_criar(e, "fase2", 0), EF_OK);
        assert_eq!(ef_criar(e, 1.0, 1.0, &mut id), EF_OK);
        assert_eq!(ef_criar(e, 2.0, 2.0, &mut id), EF_OK);
        let (jogar, entregar) = (format!("{pai}/jogar"), format!("{pai}/entregar"));
        assert_eq!(ef_exportar(e, jogar.as_ptr(), jogar.len()), EF_OK);
        assert_eq!(
            ef_exportar_jogo(e, entregar.as_ptr(), entregar.len()),
            EF_OK
        );
        assert_eq!((quantas(&jogar), quantas(&entregar)), (2, 1));
        ef_liberar(e);
    }
}
