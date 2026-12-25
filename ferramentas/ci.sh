# Espera o CI de um commit e mostra o resultado. Uso: bash ferramentas/ci.sh motor-editor SHA
for i in $(seq 1 17); do
  sleep 32
  r=$(gh api repos/kyanthx-dv/$1/commits/$2/check-runs --jq '.check_runs[]|"\(.name) \(.status) \(.conclusion) \(.id)"')
  echo "$r" | grep -q " failure " && break
  [ -n "$r" ] && ! echo "$r" | grep -qE "in_progress|queued" && break
done
echo "$r"
