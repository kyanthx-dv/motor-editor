# Todas as checagens do motor antes de um PR. Uso: bash ferramentas/motor.sh PASTA_DO_MOTOR_RUNTIME
cd "$1/examples/player_nativo" && cargo fmt --all
cargo test --no-default-features 2>&1 | grep -E "^error|FAILED|panicked"
cargo clippy --all-targets --no-default-features -- -D warnings 2>&1 | grep -E "^error" -A8
cargo clippy --all-targets --features bundled -- -D warnings 2>&1 | grep -E "^error" -A8
echo fim
