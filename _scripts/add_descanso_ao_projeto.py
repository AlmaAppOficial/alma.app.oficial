#!/usr/bin/env python3
# Registra `Shared/Corpo/DescansoDoTreino.swift` no alvo do app iOS.
#
# Espelha, linha por linha, as QUATRO entradas que `Corpo/JejumAoVivo.swift`
# tem no `project.pbxproj` — PBXBuildFile, PBXFileReference, o grupo e a fase
# de Sources. Um arquivo Swift que não está na fase de Sources não é compilado,
# e o sintoma é "Cannot find 'DescansoEmCurso' in scope" na View.
#
# Idempotente: aborta se os identificadores já existirem.
# Não mexe em MARKETING_VERSION nem em CURRENT_PROJECT_VERSION — este script
# acrescenta um ARQUIVO, não um alvo.
import sys

P = 'Alma.App.Oficial.xcodeproj/project.pbxproj'
FID = 'DE5C0012DE5C0012DE5C0012'
BID = 'DE5C0013DE5C0013DE5C0013'

s = open(P, encoding='utf-8').read()
if FID in s or BID in s:
    print('já registrado — nada a fazer')
    sys.exit(0)

PARES = [
    ('\t\tDA5A0013DA5A0013DA5A0013 /* Corpo/JejumAoVivo.swift in Sources */ = {isa = PBXBuildFile; fileRef = DA5A0012DA5A0012DA5A0012 /* Corpo/JejumAoVivo.swift */; };',
     '\t\t%s /* Corpo/DescansoDoTreino.swift in Sources */ = {isa = PBXBuildFile; fileRef = %s /* Corpo/DescansoDoTreino.swift */; };' % (BID, FID)),
    ('\t\tDA5A0012DA5A0012DA5A0012 /* Corpo/JejumAoVivo.swift */ = {isa = PBXFileReference; fileEncoding = 4; lastKnownFileType = sourcecode.swift; path = "Corpo/JejumAoVivo.swift"; sourceTree = "<group>"; };',
     '\t\t%s /* Corpo/DescansoDoTreino.swift */ = {isa = PBXFileReference; fileEncoding = 4; lastKnownFileType = sourcecode.swift; path = "Corpo/DescansoDoTreino.swift"; sourceTree = "<group>"; };' % FID),
    ('\t\t\t\tDA5A0012DA5A0012DA5A0012 /* Corpo/JejumAoVivo.swift */,',
     '\t\t\t\t%s /* Corpo/DescansoDoTreino.swift */,' % FID),
    ('\t\t\t\tDA5A0013DA5A0013DA5A0013 /* Corpo/JejumAoVivo.swift in Sources */,',
     '\t\t\t\t%s /* Corpo/DescansoDoTreino.swift in Sources */,' % BID),
]

for velho, novo in PARES:
    n = s.count(velho)
    if n != 1:
        print('âncora ambígua ou ausente (%d ocorrências): %s' % (n, velho[:70]))
        sys.exit(1)
    s = s.replace(velho, velho + '\n' + novo, 1)

open(P, 'w', encoding='utf-8').write(s)
print('OK — 4 entradas acrescentadas para DescansoDoTreino.swift')
