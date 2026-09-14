#!/bin/bash
# Archive + portao de conteudo + export + validate + upload — build 107 / 2.7.
#
# AUTORIZACAO (14/09): arquivar, SUBIR ao ASC, criar a versao 2.7 e preencher
# as notas — SIM.
# ENVIAR PARA REVISAO: NAO. Palavras dele: "que envio para revisao", na
# primeira pessoa. Este script TERMINA no upload, de proposito.
#
# Herdado de tf_archive_106.sh. O que muda: o portao julga o que ESTE build
# existe para levar — o treino na tela bloqueada, com botoes.
#
# ⚠️ MARCADORES: TIPOS E LITERAL ASCII, NUNCA NOME DE FUNCAO.
#
# Medido em 14/09 no binario de device: `strings` deu 0 para `slugDeExercicio`,
# uma funcao livre que existe desde 02/09 e esta no binario com certeza. Ou
# seja, o metodo e CEGO para nomes de funcao aqui — enxerga nomes de TIPO
# (metadados de reflexao) e literais. Um portao com marcador de funcao daria 0
# e PARARIA o envio de uma entrega correta. Foi assim que o marcador do 106
# quase deu falso negativo, e e a sexta vez que um controle positivo salva uma
# conclusao errada neste projeto.
#
# E continuam valendo as duas armadilhas do 106:
#   - `strings` e ASCII: nada de acento. Por isso o literal escolhido e o
#     pedaco ASCII de "Salvar como meu padrao" ANTES do "a" com til.
#   - o Swift esconde literal de ate 15 bytes dentro da propria String (SSO).
#     "Salvar como meu padr" tem 20 bytes.
#
#   presenca  "AtributosDoTreinoAoVivo" (tipo novo)      -> esperado >=1
#   presenca  "RegistroDoDiaDeTreino"   (tipo novo)      -> esperado >=1
#   presenca  "Salvar como meu padr"    (literal, 20B)   -> esperado >=1
#   CONTROLE+ "RegistroDeSeries"  (ja estava na 106)     -> esperado >=1
#   CONTROLE- "TipoQueNaoExiste_XYZ"                     -> esperado 0
# Sem o controle+ o portao esta CEGO (nao mediu nada) e o script para.
#
# ⚠️ PONTO NUNCA EXERCITADO: a assinatura da EXTENSAO em Release com o App
# Group. Em Debug de device esta provado no binario; em Release, so se mede
# arquivando. Se falhar, e no passo 1 ou no 4, e o script para sem subir nada.

set -u
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1

KEY_ID="4Y98QV45J3"
ISSUER="a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"

ESPERADO_BUILD="107"
ESPERADO_VERSAO="2.7"
ARCH="/tmp/alma107.xcarchive"
SAIDA="/tmp/alma107_ipa"

[ -f "$KEY" ] || { echo "SEM CHAVE em $KEY — parando"; exit 2; }

rm -rf "$SAIDA" "$ARCH"

echo "=== DISCO ANTES ==="; df -H /System/Volumes/Data | tail -1
LIVRE=$(df -g /System/Volumes/Data | tail -1 | awk '{print $4}')
[ "$LIVRE" -lt 5 ] && { echo "MENOS DE 5 GiB LIVRES ($LIVRE) — parando."; exit 9; }

echo ""
echo "=== 0. O PBXPROJ DIZ O QUE EU ESPERO? (14/14, zero restos) ==="
P="Alma.App.Oficial.xcodeproj/project.pbxproj"
C1=$(grep -c "MARKETING_VERSION = ${ESPERADO_VERSAO};" "$P")
C2=$(grep -c "CURRENT_PROJECT_VERSION = ${ESPERADO_BUILD};" "$P")
R1=$(grep -c "MARKETING_VERSION = 2\.6;" "$P")
R2=$(grep -c "CURRENT_PROJECT_VERSION = 106;" "$P")
echo "  MARKETING_VERSION = ${ESPERADO_VERSAO}; ....... $C1 (esperado 14)"
echo "  CURRENT_PROJECT_VERSION = ${ESPERADO_BUILD}; . $C2 (esperado 14)"
echo "  restos de 2.6 / 106 ....... $R1 / $R2 (esperado 0 / 0)"
[ "$C1" = "14" ] && [ "$C2" = "14" ] && [ "$R1" = "0" ] && [ "$R2" = "0" ] \
  || { echo "PBXPROJ NAO ESTA COMO ESPERADO — parando antes de compilar."; exit 5; }

echo ""
echo "=== 0b. O CONSERTO ESTA NA ARVORE QUE VOU COMPILAR? ==="
git rev-parse HEAD
for f in TreinoAtributosAoVivo TreinoAoVivo TreinoIntents ConclusaoDoTreino; do
  [ -f "Shared/Corpo/$f.swift" ] || { echo "SEM $f.swift — parando."; exit 5; }
  grep -q "$f.swift" "$P" || { echo "$f.swift NAO esta no pbxproj — parando."; exit 5; }
done
[ -f AlmaJejumWidget/TreinoAoVivoWidget.swift ] || { echo "SEM o widget do treino — parando."; exit 5; }
[ -f AlmaJejumWidget/AlmaJejumWidget.entitlements ] || { echo "SEM o entitlements da extensao — parando."; exit 5; }
grep -q "CODE_SIGN_ENTITLEMENTS = AlmaJejumWidget" "$P" || { echo "entitlements NAO registrado no pbxproj — parando."; exit 5; }
echo "  os 4 arquivos do treino ao vivo, o widget e o entitlements: presentes e registrados."

echo ""
echo "=== 1. ARCHIVE (Release, generic/platform=iOS) — DerivedData apagado hoje, e de raiz ==="
date
xcodebuild -project Alma.App.Oficial.xcodeproj \
  -scheme "Alma.App.Oficial (iOS)" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCH" \
  -allowProvisioningUpdates \
  archive > /tmp/alma107_archive.log 2>&1
echo "ARCHIVE_EXIT:$?"
date
echo "  arquivos Swift compilados: $(grep -c '^ *SwiftCompile ' /tmp/alma107_archive.log)"
grep -m1 "ARCHIVE SUCCEEDED\|ARCHIVE FAILED" /tmp/alma107_archive.log
grep -m8 "error:" /tmp/alma107_archive.log
[ -d "$ARCH" ] || { echo "SEM ARCHIVE — parando"; tail -40 /tmp/alma107_archive.log; exit 3; }

echo ""
echo "=== 2. VERSOES DE CADA BUNDLE ==="
CONF=$(bash _prova_20260826/conferir_versoes.sh "$ARCH" "$ESPERADO_VERSAO" "$ESPERADO_BUILD") \
  || { echo "$CONF"; echo "NAO vou subir."; exit 5; }
echo "$CONF"
echo "$CONF" | grep -q "bundles conferidos: 4" \
  || { echo "PARANDO: esperava 4 bundles."; exit 5; }

echo ""
echo "=== 3. PORTAO DE CONTEUDO NO BINARIO ==="
BIN="$ARCH/Products/Applications/Alma.App.Oficial.app/Alma.App.Oficial"
[ -f "$BIN" ] || { echo "SEM BINARIO — parando"; exit 6; }
c() { strings -a "$BIN" | grep -c "$1"; }
PRE1=$(c 'AtributosDoTreinoAoVivo')
PRE2=$(c 'RegistroDoDiaDeTreino')
PRE3=$(c 'Salvar como meu padr')
CTLP=$(c 'RegistroDeSeries')
CTLN=$(c 'TipoQueNaoExiste_XYZ')
echo "  presenca  tipo AtributosDoTreinoAoVivo ....... $PRE1 (esperado >=1)"
echo "  presenca  tipo RegistroDoDiaDeTreino ........ $PRE2 (esperado >=1)"
echo "  presenca  literal Salvar-como-meu-padr ...... $PRE3 (esperado >=1)"
echo "  CONTROLE+ RegistroDeSeries (ja na 106) ...... $CTLP (esperado >=1)"
echo "  CONTROLE- simbolo inexistente ............... $CTLN (esperado 0)"

if [ "$CTLP" -lt 1 ] || [ "$CTLN" -ne 0 ]; then
  echo ""; echo "PARANDO: portao CEGO — o controle falhou, entao a presenca nao prova nada."; exit 2
fi
if [ "$PRE1" -lt 1 ] || [ "$PRE2" -lt 1 ] || [ "$PRE3" -lt 1 ]; then
  echo ""; echo "PARANDO: o treino na tela bloqueada NAO esta no binario."; exit 6
fi
echo "    portao APROVOU (com controle positivo e negativo)."

echo ""
echo "=== 3b. DIFERENCIAL CONTRA A 105 (se o archive dela ainda existir) ==="
BIN105="/tmp/alma106.xcarchive/Products/Applications/Alma.App.Oficial.app/Alma.App.Oficial"
if [ -f "$BIN105" ]; then
  for m in AtributosDoTreinoAoVivo RegistroDoDiaDeTreino RegistroDeSeries; do
    echo "  107: $(strings -a "$BIN105" | grep -c "$m")  107: $(strings -a "$BIN" | grep -c "$m")   <- $m"
  done
else
  echo "  archive da 105 nao esta mais em /tmp — diferencial pulado (nao e erro)."
fi

echo ""
echo "=== 4. EXPORT ==="
xcodebuild -exportArchive \
  -archivePath "$ARCH" \
  -exportPath "$SAIDA" \
  -exportOptionsPlist _scripts/ExportOptions-AppStore.plist \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY" \
  -authenticationKeyID "$KEY_ID" \
  -authenticationKeyIssuerID "$ISSUER" > /tmp/alma107_export.log 2>&1
echo "EXPORT_EXIT:$?"
grep -m1 "EXPORT SUCCEEDED" /tmp/alma107_export.log
grep -m5 "error:" /tmp/alma107_export.log
IPA=$(ls "$SAIDA"/*.ipa 2>/dev/null | head -1)
echo "IPA: $IPA"
[ -z "$IPA" ] && { echo "SEM IPA — parando"; tail -30 /tmp/alma107_export.log; exit 3; }
ls -lh "$IPA"

echo ""
echo "=== 4b. O IPA E ESTE ARCHIVE? (LC_UUID) ==="
rm -rf /tmp/alma107_conf && mkdir -p /tmp/alma107_conf && \
  (cd /tmp/alma107_conf && unzip -q "$IPA" "Payload/Alma.App.Oficial.app/Alma.App.Oficial")
U_ARCH=$(dwarfdump --uuid "$BIN" 2>/dev/null | awk '{print $2}' | head -1)
U_IPA=$(dwarfdump --uuid /tmp/alma107_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial 2>/dev/null | awk '{print $2}' | head -1)
echo "  archive: $U_ARCH"
echo "  ipa    : $U_IPA"
[ -n "$U_ARCH" ] && [ "$U_ARCH" = "$U_IPA" ] \
  && echo "  MESMO BINARIO — o portao julgou o que vai subir." \
  || { echo "  DIVERGENTE ou ilegivel — PARANDO."; exit 7; }

echo ""
echo "=== 4c. O portao tambem vale para o binario DENTRO do IPA ==="
BINIPA=/tmp/alma107_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial
for m in AtributosDoTreinoAoVivo RegistroDoDiaDeTreino RegistroDeSeries TipoQueNaoExiste_XYZ; do
  echo "  $(strings -a "$BINIPA" | grep -c "$m")  <- $m"
done

echo ""
echo "=== 4d. Extensoes e Watch no IPA ==="
unzip -l "$IPA" | grep -oE 'Payload/Alma\.App\.Oficial\.app/(PlugIns/[^/]+|Watch/[^/]+)' | sort -u

echo ""
echo "=== 5. VALIDATE ==="
xcrun altool --validate-app -f "$IPA" -t ios \
  --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma107_validate.log 2>&1
VEXIT=$?
echo "VALIDATE_EXIT:$VEXIT"
tail -20 /tmp/alma107_validate.log
[ "$VEXIT" -eq 0 ] || { echo "VALIDACAO REPROVOU — NAO vou subir."; exit 4; }

echo ""
echo "=== 6. UPLOAD ==="
xcrun altool --upload-app -f "$IPA" -t ios \
  --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma107_upload.log 2>&1
echo "UPLOAD_EXIT:$? (informativo — quem decide e o ASC)"
grep -E 'No errors uploading|UPLOAD FAILED|ERROR' /tmp/alma107_upload.log | tail -4

echo ""
echo "=== DISCO DEPOIS ==="; df -H /System/Volumes/Data | tail -1
echo "FIM_107 — NADA enviado para revisao, NADA promovido, nenhuma versao criada no ASC."
echo "FIM" > /tmp/alma107.status
