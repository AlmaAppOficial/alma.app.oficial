#!/usr/bin/env python3
# Troca os marcadores do portão de conteúdo do 106 pelos do 107.
#
# ⚠️ OS MARCADORES SÃO TIPOS E LITERAIS ASCII, NUNCA NOMES DE FUNÇÃO.
# Medido em 14/09 no binário de device: `strings` deu 0 para `slugDeExercicio`,
# que existe desde 02/09 — o método é CEGO para nomes de função neste binário.
# Enxerga nomes de TIPO (metadados de reflexão) e literais ASCII. Um portão com
# marcador de função daria 0 e pararia o envio de uma entrega correta.
#
# E vale a armadilha do 106: `strings` é ASCII (nada de acento) e o Swift
# esconde literal de até 15 bytes dentro da própria String. Por isso o literal
# escolhido é "Salvar como meu padr" — 20 bytes, o pedaço ASCII de "Salvar como
# meu padrão" antes do "ã".
import pathlib

p = pathlib.Path('_scripts/tf_archive_107.sh')
s = p.read_text(encoding='utf-8')
antes = s

s = s.replace(
    '[ -f Shared/Corpo/PlanoNaDieta.swift ] || { echo "SEM PlanoNaDieta.swift — parando."; exit 5; }\n'
    'grep -q "PlanoNaDieta.swift" "$P" || { echo "PlanoNaDieta.swift NAO esta no pbxproj — parando."; exit 5; }\n'
    'echo "  PlanoNaDieta.swift presente na arvore e registrado no projeto."',
    'for f in TreinoAtributosAoVivo TreinoAoVivo TreinoIntents ConclusaoDoTreino; do\n'
    '  [ -f "Shared/Corpo/$f.swift" ] || { echo "SEM $f.swift — parando."; exit 5; }\n'
    '  grep -q "$f.swift" "$P" || { echo "$f.swift NAO esta no pbxproj — parando."; exit 5; }\n'
    'done\n'
    '[ -f AlmaJejumWidget/TreinoAoVivoWidget.swift ] || { echo "SEM o widget do treino — parando."; exit 5; }\n'
    '[ -f AlmaJejumWidget/AlmaJejumWidget.entitlements ] || { echo "SEM o entitlements da extensao — parando."; exit 5; }\n'
    'grep -q "CODE_SIGN_ENTITLEMENTS = AlmaJejumWidget" "$P" || { echo "entitlements NAO registrado no pbxproj — parando."; exit 5; }\n'
    'echo "  os 4 arquivos do treino ao vivo, o widget e o entitlements: presentes e registrados."')

s = s.replace("PRE1=$(c 'mealPlanModelAntesDoPlano')", "PRE1=$(c 'AtributosDoTreinoAoVivo')")
s = s.replace("PRE2=$(c 'PlanoNaDieta')", "PRE2=$(c 'RegistroDoDiaDeTreino')")
s = s.replace("PRE3=$(c 'guardarDietaAntesDoPlano')", "PRE3=$(c 'Salvar como meu padr')")

s = s.replace('presenca  chave mealPlanModelAntesDoPlano ... $PRE1',
              'presenca  tipo AtributosDoTreinoAoVivo ....... $PRE1')
s = s.replace('presenca  tipo PlanoNaDieta ................. $PRE2',
              'presenca  tipo RegistroDoDiaDeTreino ........ $PRE2')
s = s.replace('presenca  metodo guardarDietaAntesDoPlano ... $PRE3',
              'presenca  literal Salvar-como-meu-padr ...... $PRE3')
s = s.replace('CONTROLE+ RegistroDeSeries (ja na 105)', 'CONTROLE+ RegistroDeSeries (ja na 106)')
s = s.replace('PARANDO: o conserto do plano alimentar NAO esta no binario.',
              'PARANDO: o treino na tela bloqueada NAO esta no binario.')

for velho, novo in [
    ('for m in mealPlanModelAntesDoPlano PlanoNaDieta guardarDietaAntesDoPlano RegistroDeSeries TipoQueNaoExiste_XYZ; do',
     'for m in AtributosDoTreinoAoVivo RegistroDoDiaDeTreino RegistroDeSeries TipoQueNaoExiste_XYZ; do'),
    ('for m in mealPlanModelAntesDoPlano PlanoNaDieta guardarDietaAntesDoPlano RegistroDeSeries; do',
     'for m in AtributosDoTreinoAoVivo RegistroDoDiaDeTreino RegistroDeSeries; do'),
]:
    s = s.replace(velho, novo)

if s == antes:
    print('!! nada trocado — conferir os padrões')
    raise SystemExit(1)

p.write_text(s, encoding='utf-8')
print('portão do 107 ajustado')
