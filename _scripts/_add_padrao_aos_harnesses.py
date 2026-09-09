#!/usr/bin/env python3
# Acrescenta PadraoDoExercicio.swift à lista de compilação dos harnesses.
#
# Necessário porque `TreinoEmCurso.seriesMaximasNaSessao` passou a referenciar
# `RegrasDePadrao.seriesMaximas` — fonte única em vez de cópia divergente.
#
# É o mesmo cuidado do cabeçalho de `rodar_testes_treino_store.sh`: dependência
# nova num arquivo de produção que já está num harness obriga a atualizar a
# lista de compilação de TODOS os que o incluem. Exit 3 é ausência de teste.
import pathlib

ALVOS = [
    "_scripts/rodar_testes_treino_aovivo.sh",
    "_scripts/mutacao_treino_aovivo.sh",
    "_scripts/rodar_testes_treino_store.sh",
]

NOVO = "Shared/Corpo/PadraoDoExercicio.swift"

for nome in ALVOS:
    p = pathlib.Path(nome)
    s = p.read_text(encoding="utf-8")
    if "PadraoDoExercicio.swift" in s:
        print(f"  = já tem: {nome}")
        continue
    antes = s
    # lista de fontes (uma por linha, com barra de continuação)
    s = s.replace("      Shared/Corpo/TreinoEmCurso.swift \\",
                  f"      {NOVO} \\\n      Shared/Corpo/TreinoEmCurso.swift \\", 1)
    # cópia para o /tmp do script de mutação
    s = s.replace("   Shared/Corpo/TreinoEmCurso.swift ",
                  f"   {NOVO} Shared/Corpo/TreinoEmCurso.swift ", 1)
    # invocações do swiftc dentro do script de mutação
    s = s.replace('"$T/TreinoEmCurso.swift"', '"$T/PadraoDoExercicio.swift" "$T/TreinoEmCurso.swift"')
    s = s.replace('"$ORIG"/TreinoEmCurso.swift', '"$ORIG"/PadraoDoExercicio.swift "$ORIG"/TreinoEmCurso.swift')
    if s == antes:
        print(f"  !! padrão não encontrado em {nome} — conferir à mão")
        continue
    p.write_text(s, encoding="utf-8")
    print(f"  + {NOVO} em {nome}")
