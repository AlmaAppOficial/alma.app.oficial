#!/usr/bin/env python3
# add_plano_na_dieta_ao_projeto.py — registra Shared/Corpo/PlanoNaDieta.swift
# no project.pbxproj, nos quatro lugares que o Xcode exige.
#
# Este projeto NÃO usa PBXFileSystemSynchronizedRootGroup para o Shared/: cada
# arquivo aparece à mão em PBXBuildFile, PBXFileReference, no grupo e no
# Sources da fase de compilação. Um arquivo criado no disco e não registrado
# aqui compila em nada — e o erro que aparece é "cannot find 'PlanoNaDieta' in
# scope", longe da causa.
#
# Idempotente: rodar duas vezes não duplica. As âncoras são as quatro linhas do
# PadraoDoExercicio.swift (arquivo irmão, mesmo grupo, mesmo target); o script
# ABORTA se qualquer uma não aparecer exatamente uma vez, porque inserir no
# lugar errado num pbxproj corrompe o projeto em silêncio.

import sys

CAMINHO = "Alma.App.Oficial.xcodeproj/project.pbxproj"
FR = "A1D0000000000000000N0001"   # PBXFileReference
BF = "A1D0000000000000000N0002"   # PBXBuildFile

s = open(CAMINHO).read()
if "PlanoNaDieta.swift" in s:
    print("já registrado — nada a fazer")
    sys.exit(0)

ancoras = [
    ('\t\tA1D0000000000000000P0002 /* Corpo/PadraoDoExercicio.swift in Sources */ = '
     '{isa = PBXBuildFile; fileRef = A1D0000000000000000P0001 /* Corpo/PadraoDoExercicio.swift */; };\n',
     '\t\t{BF} /* Corpo/PlanoNaDieta.swift in Sources */ = '
     '{{isa = PBXBuildFile; fileRef = {FR} /* Corpo/PlanoNaDieta.swift */; }};\n'),

    ('\t\tA1D0000000000000000P0001 /* Corpo/PadraoDoExercicio.swift */ = '
     '{isa = PBXFileReference; fileEncoding = 4; lastKnownFileType = sourcecode.swift; '
     'path = "Corpo/PadraoDoExercicio.swift"; sourceTree = "<group>"; };\n',
     '\t\t{FR} /* Corpo/PlanoNaDieta.swift */ = '
     '{{isa = PBXFileReference; fileEncoding = 4; lastKnownFileType = sourcecode.swift; '
     'path = "Corpo/PlanoNaDieta.swift"; sourceTree = "<group>"; }};\n'),

    ('\t\t\t\tA1D0000000000000000P0001 /* Corpo/PadraoDoExercicio.swift */,\n',
     '\t\t\t\t{FR} /* Corpo/PlanoNaDieta.swift */,\n'),

    ('\t\t\t\tA1D0000000000000000P0002 /* Corpo/PadraoDoExercicio.swift in Sources */,\n',
     '\t\t\t\t{BF} /* Corpo/PlanoNaDieta.swift in Sources */,\n'),
]

for ancora, _ in ancoras:
    n = s.count(ancora)
    if n != 1:
        print("ABORTADO: âncora aparece %d vezes (esperado 1):\n  %s" % (n, ancora[:80]))
        sys.exit(2)

for ancora, novo in ancoras:
    s = s.replace(ancora, ancora + novo.format(FR=FR, BF=BF))

open(CAMINHO, "w").write(s)
print("registrado — ocorrências de PlanoNaDieta.swift:", s.count("PlanoNaDieta.swift"))
