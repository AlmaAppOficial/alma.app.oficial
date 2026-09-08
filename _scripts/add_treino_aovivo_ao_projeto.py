#!/usr/bin/env python3
# Registra os arquivos do TREINO AO VIVO no project.pbxproj — 07/09/2026.
#
# Por que um script e não a mão: são seis arquivos em dois alvos, e o
# project.pbxproj é o arquivo onde um erro de digitação vira "o Xcode não abre
# o projeto". Script é reprodutível, revisável em diff e IDEMPOTENTE (rodar
# duas vezes não duplica nada — ver `ja_tem`).
#
# O QUE ENTRA NA EXTENSÃO, E POR QUÊ CADA UM:
#   Corpo/TreinoAtributosAoVivo.swift  o contrato (ActivityAttributes)
#   Corpo/TreinoAoVivo.swift           a decisão pura + o encanamento
#   Corpo/TreinoIntents.swift          os botões
#   Corpo/TreinoEmCurso.swift          o estado e o `aplicar`
#   Corpo/TreinoStore.swift            o `executar` (ler → aplicar → gravar)
#   Corpo/Exercicio.swift              `Exercise` e `slugDeExercicio`
#
# O jejum precisava de UM arquivo na fronteira (`JejumAtributosAoVivo.swift`),
# porque a extensão dele só desenha datas que o app já mandou. A do treino
# ESCREVE, e por isso precisa da regra inteira do lado de lá. É o custo do
# botão, e está declarado aqui em vez de descoberto depois.
#
# Uso: python3 _scripts/add_treino_aovivo_ao_projeto.py

import re
import sys

CAMINHO = "Alma.App.Oficial.xcodeproj/project.pbxproj"

ALVO_APP = "9ECED0A52F588F21009412A7"      # Sources do app iOS (descoberto abaixo)
FASE_WIDGET = "DA5A0005DA5A0005DA5A0005"   # Sources da AlmaJejumWidgetExtension

# nome do arquivo -> (fileRef, buildFile no app, buildFile na extensão)
NOVOS = {
    "Corpo/TreinoAtributosAoVivo.swift": ("A1D0AV0000000000000001",
                                          "A1D0AV0000000000000002",
                                          "A1D0AV0000000000000003"),
    "Corpo/TreinoAoVivo.swift":          ("A1D0AV0000000000000011",
                                          "A1D0AV0000000000000012",
                                          "A1D0AV0000000000000013"),
    "Corpo/TreinoIntents.swift":         ("A1D0AV0000000000000021",
                                          "A1D0AV0000000000000022",
                                          "A1D0AV0000000000000023"),
    # [08/09] O retorno de conclusão. Entra nos DOIS alvos porque o caminho é
    # um só: a View chama de dentro do app, o intent chama de fora.
    "Corpo/ConclusaoDoTreino.swift":     ("A1D0AV0000000000000041",
                                          "A1D0AV0000000000000042",
                                          "A1D0AV0000000000000043"),
}

# arquivos que JÁ existem no projeto e só precisam entrar na extensão
JA_EXISTEM = {
    "Corpo/TreinoEmCurso.swift": ("A1D0000000000000000T0001", "A1D0AV0000000000000031"),
    "Corpo/TreinoStore.swift":   ("A1D0000000000000000T0003", "A1D0AV0000000000000032"),
    "Corpo/Exercicio.swift":     ("B7838CDD2B4560BA11E3B9FB", "A1D0AV0000000000000033"),
}


def ja_tem(s, ident):
    return ident in s


def main():
    s = open(CAMINHO, encoding="utf-8").read()
    original = s
    mudancas = []

    # 1. Descobrir a fase Sources do app iOS pelo arquivo que sabemos que está lá.
    m = re.search(r"(\w+) /\* Corpo/JejumAtributosAoVivo\.swift in Sources \*/,",
                  s)
    if not m:
        print("!! não achei a fase Sources do app pelo JejumAtributosAoVivo")
        sys.exit(2)

    # 2. PBXFileReference + PBXBuildFile para os arquivos novos.
    for nome, (ref, bf_app, bf_ext) in NOVOS.items():
        if ja_tem(s, ref):
            print(f"   = já registrado: {nome}")
            continue
        s = s.replace(
            '\t\tDA5A0010DA5A0010DA5A0010 /* Corpo/JejumAtributosAoVivo.swift */ = {isa = PBXFileReference;',
            f'\t\t{ref} /* {nome} */ = {{isa = PBXFileReference; fileEncoding = 4; '
            f'lastKnownFileType = sourcecode.swift; path = "{nome}"; sourceTree = "<group>"; }};\n'
            '\t\tDA5A0010DA5A0010DA5A0010 /* Corpo/JejumAtributosAoVivo.swift */ = {isa = PBXFileReference;',
            1)
        s = s.replace(
            '\t\tDA5A0011DA5A0011DA5A0011 /* Corpo/JejumAtributosAoVivo.swift in Sources */',
            f'\t\t{bf_app} /* {nome} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {nome} */; }};\n'
            f'\t\t{bf_ext} /* {nome} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {nome} */; }};\n'
            '\t\tDA5A0011DA5A0011DA5A0011 /* Corpo/JejumAtributosAoVivo.swift in Sources */',
            1)
        # no grupo do Shared (ao lado do TreinoEmCurso)
        s = s.replace(
            '\t\t\t\tA1D0000000000000000T0001 /* Corpo/TreinoEmCurso.swift */,',
            f'\t\t\t\t{ref} /* {nome} */,\n'
            '\t\t\t\tA1D0000000000000000T0001 /* Corpo/TreinoEmCurso.swift */,',
            1)
        # na fase Sources do APP
        s = s.replace(
            '\t\t\t\tDA5A0011DA5A0011DA5A0011 /* Corpo/JejumAtributosAoVivo.swift in Sources */,',
            f'\t\t\t\t{bf_app} /* {nome} in Sources */,\n'
            '\t\t\t\tDA5A0011DA5A0011DA5A0011 /* Corpo/JejumAtributosAoVivo.swift in Sources */,',
            1)
        # na fase Sources da EXTENSÃO
        s = s.replace(
            '\t\t\t\tDA5A000FDA5A000FDA5A000F /* Corpo/JejumAtributosAoVivo.swift in Sources */,',
            f'\t\t\t\t{bf_ext} /* {nome} in Sources */,\n'
            '\t\t\t\tDA5A000FDA5A000FDA5A000F /* Corpo/JejumAtributosAoVivo.swift in Sources */,',
            1)
        mudancas.append(nome)

    # 3. Arquivos que já existem: só o PBXBuildFile da extensão + a fase.
    for nome, (ref, bf_ext) in JA_EXISTEM.items():
        if ja_tem(s, bf_ext):
            print(f"   = já na extensão: {nome}")
            continue
        s = s.replace(
            '\t\tDA5A0011DA5A0011DA5A0011 /* Corpo/JejumAtributosAoVivo.swift in Sources */',
            f'\t\t{bf_ext} /* {nome} in Sources */ = {{isa = PBXBuildFile; fileRef = {ref} /* {nome} */; }};\n'
            '\t\tDA5A0011DA5A0011DA5A0011 /* Corpo/JejumAtributosAoVivo.swift in Sources */',
            1)
        s = s.replace(
            '\t\t\t\tDA5A000FDA5A000FDA5A000F /* Corpo/JejumAtributosAoVivo.swift in Sources */,',
            f'\t\t\t\t{bf_ext} /* {nome} in Sources */,\n'
            '\t\t\t\tDA5A000FDA5A000FDA5A000F /* Corpo/JejumAtributosAoVivo.swift in Sources */,',
            1)
        mudancas.append(f"{nome} (na extensão)")

    if s == original:
        print("nada a fazer — tudo já registrado")
        return

    open(CAMINHO, "w", encoding="utf-8").write(s)
    print("REGISTRADO:")
    for c in mudancas:
        print(f"   + {c}")


if __name__ == "__main__":
    main()
