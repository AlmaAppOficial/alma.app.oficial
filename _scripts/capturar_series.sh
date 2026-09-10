#!/bin/bash
# Evidência visual do controle de séries — 10/09/2026.
#
# As capturas vêm do mesmo mecanismo de `conferenciaDeAparencia`: a View de
# produção montada num `UIWindow` de verdade e desenhada com `drawHierarchy`.
# Não depende de navegação, de toque nem de diálogo do sistema — os três
# caminhos que já falharam neste projeto (ver o cabeçalho daquela função).
#
# LIMITE HONESTO, o mesmo de lá: `drawHierarchy` não reproduz blur, vibrancy
# nem o vidro do iOS 26. Serve para julgar PRESENÇA, POSIÇÃO e CONTRASTE DE
# TEXTO — que é o que estas capturas afirmam. Não serve para julgar a barra de
# abas flutuante nem animação.
set -u
DEV=C9FE7224-677D-4B38-9F94-9C7BCE331053
APP=/tmp/alma_series_dd/Build/Products/Debug-iphonesimulator/Alma.App.Oficial.app
BUNDLE=com.almaapp.app
OUT="$(cd "$(dirname "$0")/.." && pwd)/_validacao_20260910_series/telas"
rm -rf "$OUT"; mkdir -p "$OUT"

[ -d "$APP" ] || { echo "✗ não achei $APP — rode o build primeiro"; exit 1; }

xcrun simctl boot "$DEV" 2>/dev/null
xcrun simctl bootstatus "$DEV" -b >/dev/null 2>&1
xcrun simctl terminate "$DEV" "$BUNDLE" 2>/dev/null

# ⚠️ A DESINSTALAÇÃO NÃO É OPCIONAL, e é a causa raiz de uma rodada inválida em
# 03/09: `UserDefaults` sobrevive ao relançamento, então um app não desinstalado
# começa com o estado da execução anterior — e a captura rotulada "inicial" sai
# com o número que a rodada passada deixou. Aqui o risco é o mesmo com a sessão
# de treino no App Group.
xcrun simctl uninstall "$DEV" "$BUNDLE" 2>/dev/null
xcrun simctl install "$DEV" "$APP" || exit 1
xcrun simctl privacy "$DEV" grant all "$BUNDLE" 2>/dev/null

# `-onboardingComplete 1` não é opcional: o smoke roda no `.task` da HomeView, e
# sem isto o app para no onboarding e o harness nunca começa.
xcrun simctl launch "$DEV" "$BUNDLE" \
  -capturarTelas 1 -conferenciaSeries 1 -semearPerfil 1 -semPermissoes 1 \
  -onboardingComplete 1 > /dev/null 2>&1
sleep 40

CONTAINER=$(xcrun simctl get_app_container "$DEV" "$BUNDLE" data 2>/dev/null)
[ -n "$CONTAINER" ] || { echo "✗ container não encontrado"; exit 1; }
cp "$CONTAINER/Documents/capturas/"*.png "$OUT/" 2>/dev/null

echo "── capturas de série ──"
ls -1 "$OUT" | grep -i "serie" || { echo "  ✗ NENHUMA — a tela não foi renderizada"; exit 1; }

echo
# ⚠️ `stat -f`, e não `ls -l | awk | sed`: a primeira versão desta linha
# aplicava `sed 's|.*/||'` DEPOIS do awk e apagava o tamanho junto com o
# caminho, imprimindo só o nome. Uma coluna de bytes que não mostra bytes é
# exatamente o tipo de "prova" que este arquivo existe para não produzir.
echo "── tamanho em bytes (duas telas diferentes não dão o mesmo) ──"
( cd "$OUT" && stat -f '  %9z  %N' *serie*.png )

echo
echo "── md5 ──"
md5 "$OUT"/*serie*.png 2>/dev/null | sed 's|.*/||'

# ── O CANÁRIO, do lado de fora ────────────────────────────────────────────
# O harness já compara os bytes por dentro. Isto é a segunda tranca, e existe
# porque em 03/09 a primeira rodada entregou duas capturas com nomes diferentes
# e o MESMO md5, e ninguém percebeu até o Assis conferir à mão. Duas imagens
# iguais com nomes diferentes não são evidência — são um rótulo.
echo
echo "── são imagens DISTINTAS? ──"
python3 - "$OUT" <<'PY'
import hashlib, sys, pathlib, collections
pasta = pathlib.Path(sys.argv[1])
por_hash = collections.defaultdict(list)
for p in sorted(pasta.glob("*serie*.png")):
    por_hash[hashlib.md5(p.read_bytes()).hexdigest()].append(p.name)
ruim = False
for h, nomes in por_hash.items():
    if len(nomes) > 1:
        ruim = True
        print(f"  ✗✗ IDÊNTICAS ({h[:8]}): {', '.join(nomes)}")
        print("     Duas capturas iguais com nomes diferentes NÃO são prova.")
if not ruim:
    print(f"  ✓ as {sum(len(v) for v in por_hash.values())} capturas são todas distintas")
raise SystemExit(1 if ruim else 0)
PY
