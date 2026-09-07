#!/bin/bash
# Compila o descanso entre séries com swiftc e roda as asserções — sem simulador.
#
# Só entra aqui arquivo que importa apenas Foundation. Se alguém acrescentar
# `import SwiftUI` a `DescansoDoTreino.swift`, este script para de compilar — e é
# essa a intenção: é o que mantém a decisão do descanso fora da View.
#
# Saída: 0 = verde · 1 = vermelho · 3 = nem compilou
set -u
cd "$HOME/Desktop/alma/alma-ios-descanso-wt" || exit 3

TMP=$(mktemp -d)
cp _scripts/testes_descanso.swift "$TMP/main.swift"

echo "── COMPILANDO (produção + asserções) ──"
if ! xcrun swiftc -O \
      Shared/Corpo/DescansoDoTreino.swift \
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
