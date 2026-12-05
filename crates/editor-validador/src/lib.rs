//! Validação real do contrato: a MESMA função que o runtime usa para carregar uma cena (`serializador::de_json`).
//! O editor não reimplementa nenhuma regra; se o runtime mudar o contrato, a validação muda junto.

use editor_core::ValidadorContrato;
use runtime_core::{serializador, Cena};
use serde_json::Value;

/// Aceita a cena se, e somente se, o `runtime-core` consegue carregá-la. O erro é o do runtime
/// (`codigo_estavel: detalhe`), sem tradução nem reinterpretação.
pub struct ValidadorRuntime;

impl ValidadorContrato for ValidadorRuntime {
    fn validar(&self, cena: &Value) -> Result<(), String> {
        let mut c = Cena::nova();
        serializador::de_json(&mut c, cena).map_err(|e| e.to_string())
    }
}
