#!/bin/bash
# build_plano_dieta_sim.sh — compila para o simulador e instala, com o
# DerivedData FORA da worktree (ver `_scripts/LEIAME.md`: caminho absoluto,
# dentro do DerivedData padrão do Xcode, com sufixo do nome da worktree).
#
# O simulador é resolvido em tempo de execução por NOME, e não por UDID fixo —
# UDIDs são recriados quando o Xcode atualiza, e um UDID morto vira "falha de
# build" enganosa (a armadilha 2 do LEIAME).
#
# Uso: ./_scripts/build_plano_dieta_sim.sh ["iPhone 17 Pro"]

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1
RAIZ="$PWD"

SIM_NOME="${1:-iPhone 17 Pro}"
UDID="$(xcrun simctl list devices available \
        | grep -m1 -F "$SIM_NOME (" | sed -E 's/.*\(([-0-9A-F]{36})\).*/\1/')"
if [ -z "$UDID" ]; then
  echo "✗ simulador '$SIM_NOME' não existe. Disponíveis:"
  xcrun simctl list devices available | grep -i iphone
  exit 2
fi

DD_BASE="$HOME/Library/Developer/Xcode/DerivedData"
DD="$DD_BASE/$(basename "$RAIZ")_plano_dd"
mkdir -p "$DD"

echo "═ build · sim=$SIM_NOME ($UDID) · DerivedData=$DD"
xcodebuild -project Alma.App.Oficial.xcodeproj \
           -scheme "Alma.App.Oficial (iOS)" \
           -configuration Debug \
           -destination "id=$UDID" \
           -derivedDataPath "$DD" \
           build 2>&1 | tail -40

APP="$DD/Build/Products/Debug-iphonesimulator/Alma.App.Oficial.app"
[ -d "$APP" ] || { echo "✗ .app não saiu em $APP"; exit 3; }

xcrun simctl boot "$UDID" 2>/dev/null
xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1
xcrun simctl install "$UDID" "$APP" || exit 4
echo "✓ instalado. UDID=$UDID"

# O DerivedData não pode ter nascido dentro da worktree (defeito do LEIAME).
RESIDUO="$(find . -maxdepth 2 \( -name 'Build' -o -name '*_dd' -o -name '*.xcresult' \) 2>/dev/null)"
if [ -n "$RESIDUO" ]; then
  echo "✗✗ ARTEFATO DENTRO DA WORKTREE:"; echo "$RESIDUO"; exit 5
fi
echo "✓ nenhum artefato de build dentro da worktree"
echo "$UDID" > /tmp/alma_plano_udid
