#!/usr/bin/env bash
# Monta em /tmp/dart o Dart e as fontes que o `pacotes.json` pede, para `dart analyze` e os testes sem widgets.
# Depois: export PATH=/tmp/dart/sdk/bin:$PATH; mkdir -p app/.dart_tool; cp ferramentas/dart/pacotes.json app/.dart_tool/package_config.json
set -euo pipefail
AQUI="$(cd "$(dirname "$0")" && pwd)"
D=/tmp/dart
mkdir -p "$D/pk" "$D/baixado"
cd "$D"
if [ ! -x sdk/bin/dart ]; then
  curl -fsS -o baixado/sdk.conda https://conda.anaconda.org/conda-forge/linux-64/dart-sdk-3.14.5-hfc2019e_0.conda
  (cd baixado && unzip -qo sdk.conda)
  python3 -c "import zstandard" 2>/dev/null || pip install -q --break-system-packages zstandard
  mkdir -p conda
  python3 - <<'P'
import glob, tarfile, zstandard
with open(glob.glob('/tmp/dart/baixado/pkg-*.tar.zst')[0], 'rb') as f:
    tarfile.open(fileobj=zstandard.ZstdDecompressor().stream_reader(f), mode='r|').extractall('/tmp/dart/conda', filter='data')
P
  ln -sfn conda sdk
  printf '3.14.5\n' > sdk/version   # o pacote do conda não o traz e o `dart analyze` pede-o
fi
# repo pasta ramo caminhos...
baixar() {
  local repo="$1" onde="$2" ramo="$3"; shift 3
  [ -d "$onde/.git" ] && return
  git clone -q --depth 1 --filter=blob:none --sparse ${ramo:+--branch "$ramo"} "https://github.com/$repo" "$onde"
  [ $# -eq 0 ] || git -C "$onde" sparse-checkout set "$@"
}
baixar flutter/flutter fl stable packages/flutter/lib engine/src/flutter/lib/ui engine/src/flutter/sky/packages/sky_engine &
baixar dart-lang/core pk/core "" pkgs &
baixar dart-lang/tools pk/tools "" pkgs &
baixar dart-lang/test pk/test "" pkgs &
baixar dart-lang/leak_tracker pk/leak "" pkgs &
baixar google/vector_math.dart pk/vm "" lib &
baixar material-foundation/material-color-utilities pk/mcu "" dart &
baixar dart-lang/native pk/native "" pkgs/ffi &
baixar dart-lang/sdk pk/dsdk "" pkg/meta &
baixar flutter/packages pk/fp "" packages/plugin_platform_interface packages/cross_file packages/file_selector &
wait
rm -rf ft listen sky
cp -r "$AQUI/flutter_test" ft
cp -r "$AQUI/listen" listen
mkdir -p sky/lib
cp -r fl/engine/src/flutter/lib/ui sky/lib/ui
# O analisador pede ao `sky_engine` todas as bibliotecas, não só a dart:ui.
echo 'embedded_libs:' > sky/lib/_embedder.yaml
echo '  "dart:ui": "ui/ui.dart"' >> sky/lib/_embedder.yaml
for l in async collection convert core developer ffi io isolate math typed_data concurrent js_interop js_interop_unsafe js_util html; do
  [ -d "sdk/lib/$l" ] || continue
  cp -r "sdk/lib/$l" "sky/lib/$l"
  f="$l"; [ "$l" = html ] && f=dart2js/html_dart2js
  echo "  \"dart:$l\": \"$l/$f.dart\"" >> sky/lib/_embedder.yaml
done
for l in internal _http _internal; do cp -r "sdk/lib/$l" "sky/lib/$l"; done
echo '  "dart:_internal": "internal/internal.dart"' >> sky/lib/_embedder.yaml
echo '  "dart:_http": "_http/http.dart"' >> sky/lib/_embedder.yaml
printf 'name: sky_engine\n' > sky/pubspec.yaml
ls "$D" sdk/bin
