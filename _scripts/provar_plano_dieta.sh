#!/bin/bash
# provar_plano_dieta.sh — as duas provas que só o app RODANDO dá:
#
#   1. `-testePersistencia 1` — o harness de dentro do app, que exercita
#      `applyPlan` / `reavaliarDiaAtual` / `undoAppliedPlan` no `AppModel`
#      real, com o canário da virada do dia.
#   2. `-semearPlanoNaDieta 1` — põe o app no estado do print do Assis (plano
#      aplicado E dia virado) e DESENHA a `DietaView`, salvando o PNG.
#
# Build verde não é prova. Teste unitário prova a regra, não a tela.
#
# ⚠️ Por que não é `simctl io screenshot`: a folha do HealthKit e o alerta de
# notificações cobrem a tela do simulador na primeira execução e só saem com
# um toque humano. A captura do simulador fotografaria o alerta, não a Dieta —
# e chegar à aba Dieta exigiria automação de toque que este ambiente não tem.
# Por isso a `DietaView` é desenhada de dentro do app, pelo mesmo caminho do
# `SmokeTestTelas.render` (UIWindow + UIHostingController + layout forçado),
# que é o que faz o `body` realmente rodar.
#
# Uso: ./_scripts/provar_plano_dieta.sh [UDID]

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

UDID="${1:-$(cat /tmp/alma_plano_udid 2>/dev/null)}"
[ -n "$UDID" ] || { echo "✗ sem UDID (rode build_plano_dieta_sim.sh antes)"; exit 2; }
BUNDLE="com.almaapp.app"      # lido do Info.plist do .app, não de memória
EVID="_validacao_20260906_plano_dieta"
mkdir -p "$EVID"

xcrun simctl bootstatus "$UDID" -b >/dev/null 2>&1

capturar_log() {   # capturar_log <arquivo> <segundos> <flags do app...>
  local saida="$1"; shift
  local segundos="$1"; shift
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1
  xcrun simctl spawn "$UDID" log stream --style compact \
      --predicate 'eventMessage CONTAINS "[PERSIST]" OR eventMessage CONTAINS "[SEMEADO]"' \
      > "$saida" 2>/dev/null &
  local LOGPID=$!
  sleep 2
  xcrun simctl launch "$UDID" "$BUNDLE" "$@" >/dev/null 2>&1
  sleep "$segundos"
  kill $LOGPID 2>/dev/null
  xcrun simctl terminate "$UDID" "$BUNDLE" >/dev/null 2>&1
}

echo "═════ 1 · harness de dentro do app (-testePersistencia 1) ═════"
capturar_log "$EVID/30_persistencia_bruto.txt" 40 -semLogin 1 -testePersistencia 1
sed -n 's/.*\[PERSIST\] /[PERSIST] /p' "$EVID/30_persistencia_bruto.txt" \
  > "$EVID/31_persistencia.txt"
cat "$EVID/31_persistencia.txt"
FALHAS="$(grep -c '^\[PERSIST\] FALHA' "$EVID/31_persistencia.txt")"
echo "  → linhas de FALHA: $FALHAS"

echo
echo "═════ 2 · a Dieta desenhada depois da virada do dia ═════"
xcrun simctl uninstall "$UDID" "$BUNDLE" >/dev/null 2>&1   # estado limpo
DD="$HOME/Library/Developer/Xcode/DerivedData/$(basename "$PWD")_plano_dd"
xcrun simctl install "$UDID" "$DD/Build/Products/Debug-iphonesimulator/Alma.App.Oficial.app"
capturar_log "$EVID/32_semeadura_bruta.txt" 40 -semLogin 1 -soVisual 1 -semearPlanoNaDieta 1
sed -n 's/.*\[SEMEADO\] /[SEMEADO] /p' "$EVID/32_semeadura_bruta.txt" \
  | tee "$EVID/33_semeadura.txt"

CONT="$(xcrun simctl get_app_container "$UDID" "$BUNDLE" data 2>/dev/null)"
PNG="$CONT/Documents/dieta_apos_virada_do_dia.png"
if [ -f "$PNG" ]; then
  cp "$PNG" "$EVID/34_dieta_apos_virada.png"
  echo "✓ captura em $EVID/34_dieta_apos_virada.png ($(wc -c < "$PNG") bytes)"
else
  echo "✗ PNG não saiu — procurei em $PNG"
  ls -la "$CONT/Documents" 2>/dev/null | head
  exit 3
fi
