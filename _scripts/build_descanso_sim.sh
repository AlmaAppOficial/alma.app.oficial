#!/bin/bash
# Build de simulador DESTA worktree (não do checkout principal, que está com a
# 2.6/106 na fila da Apple e não pode ser tocado).
#
# Roda em segundo plano e escreve num log: um `xcodebuild` em primeiro plano
# estoura o tempo do chamador e deixa processo órfão segurando o `.git/index.lock`
# — a lição registrada em `build202_fundo.sh`.
set -u
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ" || exit 1
LOG="${1:-/tmp/alma_descanso_build.log}"
DERIVED="${2:-/tmp/alma_descanso_dd}"
: > "$LOG"
nohup /usr/bin/xcodebuild -project Alma.App.Oficial.xcodeproj \
  -scheme "Alma.App.Oficial (iOS)" \
  -destination "platform=iOS Simulator,id=C9FE7224-677D-4B38-9F94-9C7BCE331053" \
  -derivedDataPath "$DERIVED" \
  build >> "$LOG" 2>&1 &
echo "INICIADO pid=$! log=$LOG"
