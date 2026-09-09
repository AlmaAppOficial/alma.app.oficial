#!/bin/bash
# Compila o treino em curso (produção) com swiftc e roda as asserções — sem simulador.
#
# ⚠️ ARQUIVO NOVO EM `TreinoStore.swift` = ARQUIVO NOVO AQUI TAMBÉM.
# [08/09] Este harness ficou em exit 3 (NÃO COMPILOU) quando `TreinoStore`
# passou a usar `planoDeConclusao`, porque `ConclusaoDoTreino.swift` não estava
# nesta lista. Exit 3 é AUSÊNCIA de teste, não teste vermelho — e passou
# despercebido num commit porque eu li o placar do outro harness e não o deste.
# A lição, e vale para os três harnesses desta frente: ao acrescentar
# dependência a um arquivo de produção que já está num harness, a lista de
# compilação de TODOS os harnesses que o incluem precisa acompanhar.
# Uso: _scripts/rodar_testes_treino_store.sh   (de dentro da raiz do repo/worktree)
set -u
cd "$(dirname "$0")/.." || exit 3
TMP=$(mktemp -d)
cp _scripts/testes_treino_store.swift "$TMP/main.swift"
echo "── COMPILANDO (produção + asserções) ──"
if ! xcrun swiftc -O \
      Shared/Corpo/Exercicio.swift \
      Shared/Corpo/RegistroDeSeries.swift \
      Shared/Corpo/PadraoDoExercicio.swift \
      Shared/Corpo/TreinoEmCurso.swift \
      Shared/Corpo/ConclusaoDoTreino.swift \
      Shared/Corpo/TreinoStore.swift \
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
