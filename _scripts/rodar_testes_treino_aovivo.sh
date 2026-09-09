#!/bin/bash
# Compila o domínio do treino na tela bloqueada com swiftc e roda as asserções.
#
# Só entram arquivos que importam apenas Foundation. Se alguém acrescentar
# `import SwiftUI` a qualquer um deles, este script para de compilar — e é essa
# a intenção: é o que mantém a decisão fora da View.
#
# ⚠️ O `cd` é RELATIVO ao próprio script, de propósito. Os arnêses antigos
# (`rodar_testes_jejum.sh`, `mutacao_jejum.sh`) fazem `cd "$HOME/Desktop/ALMA/
# alma.app.oficial-main"` — o checkout principal, que está com a 2.6/build 106
# na fila da Apple. Rodar um harness de worktree contra o tronco mede o arquivo
# errado e, pior, dá verde por medir o que não mudou.
#
# Saída: 0 = verde · 1 = vermelho · 3 = nem compilou
set -u
cd "$(dirname "$0")/.." || exit 3

TMP=$(mktemp -d)
cp _scripts/testes_treino_aovivo.swift "$TMP/main.swift"

echo "── COMPILANDO (produção + asserções) ──"
if ! xcrun swiftc -O \
      Shared/Corpo/Exercicio.swift \
      Shared/Corpo/DescansoDoTreino.swift \
      Shared/Corpo/RegistroDeSeries.swift \
      Shared/Corpo/PadraoDoExercicio.swift \
      Shared/Corpo/TreinoEmCurso.swift \
      Shared/Corpo/TreinoStore.swift \
      Shared/Corpo/TreinoAoVivo.swift \
      Shared/Corpo/ConclusaoDoTreino.swift \
      "$TMP/main.swift" -o "$TMP/t" 2>"$TMP/erros"; then
    echo "✗✗ NÃO COMPILOU — nenhuma asserção rodou. Isto NÃO é um teste"
    echo "   vermelho, é a AUSÊNCIA de teste. Erros:"
    sed 's/^/   /' "$TMP/erros" | grep 'error:' | head -30
    rm -rf "$TMP"
    exit 3
fi

"$TMP/t"
CODIGO=$?
rm -rf "$TMP"
exit $CODIGO
