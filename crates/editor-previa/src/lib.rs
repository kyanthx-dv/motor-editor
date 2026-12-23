//! Prévia mínima: a simulação é do runtime (via ABI `runtime-ffi`); aqui só se junta posição (do runtime) com
//! aparência (do documento). Nada de física ou movimento é recalculado neste crate.
use editor_core::{Documento, Vista};
use runtime_ffi::*;

/// Passo fixo da prévia, igual ao do player (60 Hz).
pub const DT: f64 = 1.0 / 60.0;

/// Um retângulo pronto para desenhar (ordem do vetor = ordem de desenho). `x`/`y` são o CENTRO (convenção do runtime).
#[derive(Debug, Clone, PartialEq)]
pub struct Item {
    pub id: u64,
    pub x: f32,
    pub y: f32,
    pub w: u32,
    pub h: u32,
    pub cor: [u8; 3],
}

impl Item {
    /// Retângulo de desenho `(esquerda, topo, largura, altura)`: a posição é o centro. Mesma regra do player.
    pub fn retangulo(&self) -> (f32, f32, f32, f32) {
        let (w, h) = (self.w as f32, self.h as f32);
        (self.x - w / 2.0, self.y - h / 2.0, w, h)
    }
}

pub struct Previa {
    motor: *mut Motor,
    vistas: Vec<Vista>,
}

impl Previa {
    /// Inicia o runtime com as entidades do documento. Erro legível se o runtime recusar a cena.
    pub fn nova(doc: &Documento) -> Result<Self, String> {
        let ents = doc
            .json()
            .get("entidades")
            .ok_or("cena sem entidades")?
            .to_string();
        let motor = motor_novo();
        if motor.is_null() {
            return Err("não foi possível criar o motor".into());
        }
        let r = unsafe { motor_iniciar(motor, ents.as_ptr(), ents.len()) };
        if r != OK {
            let detalhe = saida_texto(motor);
            unsafe { motor_liberar(motor) };
            return Err(format!("runtime recusou a cena (código {r}): {detalhe}"));
        }
        Ok(Self {
            motor,
            vistas: doc.lista(),
        })
    }

    /// Avança `passos` passos fixos de 1/60 s no runtime.
    pub fn avancar(&mut self, passos: u32) -> Result<(), String> {
        for _ in 0..passos {
            let r = unsafe { motor_avancar(self.motor, DT + 1e-9) };
            if r < 0 {
                return Err(format!("runtime falhou ao avançar (código {r})"));
            }
        }
        Ok(())
    }

    /// Quadro atual: posições lidas do runtime, aparência do documento.
    pub fn quadro(&mut self) -> Result<Vec<Item>, String> {
        let mut dados: *const f32 = std::ptr::null();
        let mut n: usize = 0;
        let mut ger: u64 = 0;
        let r = unsafe { motor_instancias_obter(self.motor, &mut dados, &mut n, &mut ger) };
        if r != OK {
            return Err(format!("runtime sem instâncias (código {r})"));
        }
        // O runtime pode criar entidades próprias depois das do documento (colisores dos tiles sólidos):
        // as primeiras são as do documento, na mesma ordem; o resto não se desenha.
        if n < self.vistas.len() {
            return Err(format!(
                "runtime devolveu {n} instâncias, o documento tem {}",
                self.vistas.len()
            ));
        }
        let stride = motor_instancias_stride() as usize;
        let buf = if n == 0 {
            &[][..]
        } else {
            unsafe { std::slice::from_raw_parts(dados, n * stride) }
        };
        Ok(self
            .vistas
            .iter()
            .enumerate()
            .map(|(i, v)| Item {
                id: v.id,
                x: buf[i * stride + 2],
                y: buf[i * stride + 3],
                w: v.w,
                h: v.h,
                cor: v.cor,
            })
            .collect())
    }
}

impl Drop for Previa {
    fn drop(&mut self) {
        unsafe { motor_liberar(self.motor) };
    }
}

fn saida_texto(m: *mut Motor) -> String {
    unsafe {
        let n = motor_saida_len(m);
        let mut v = vec![0u8; n];
        motor_copiar_saida(m, v.as_mut_ptr(), n);
        String::from_utf8_lossy(&v).into_owned()
    }
}
