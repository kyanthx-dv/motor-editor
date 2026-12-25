# Espera o CI do commit atual, mostra as falhas dos testes Flutter e tira as fotos do registro para /tmp/NOME.png.
# Para as fotos aparecerem, ponha por uns instantes no ci.yml, depois do `cp -r test/capturas ...`:
#   for f in NOMES; do echo "IMG $f $(base64 -w0 test/capturas/$f.png)"; done
# e tire a linha antes do merge.
cd "$(git rev-parse --show-toplevel)"
bash ferramentas/ci.sh motor-editor "$(git rev-parse HEAD)" | tee /tmp/ck
id=$(grep "^app" /tmp/ck | awk '{print $NF}')
gh api repos/kyanthx-dv/motor-editor/actions/jobs/$id/logs > /tmp/l.txt
grep -nE "❌|Expected:|Actual:|overflowed|Bad state|tests passed|crashed|_test.dart:[0-9]+:[0-9]+|error •|The following|Found [0-9]+ widg" /tmp/l.txt | cut -c30-260 | head -60
python3 - <<'P'
import re, base64
for m in re.finditer(r'IMG (\S+) ([A-Za-z0-9+/=]+)', open('/tmp/l.txt').read()):
    open(f'/tmp/{m[1]}.png', 'wb').write(base64.b64decode(m[2])); print(m[1])
P
