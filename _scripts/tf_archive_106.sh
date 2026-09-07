#!/bin/bash
# Archive + portao de conteudo + export + validate + upload — build 106 / 2.6.
#
# AUTORIZACAO (06/09): arquivar e SUBIR ao ASC, SIM.
# ENVIAR PARA REVISAO: NAO. Criar versao no ASC: NAO. Promover faixa: NAO.
# Este script TERMINA no upload de proposito. O botao final e do Assis.
#
# Herdado de tf_archive_105.sh. O que muda: o portao de conteudo julga o que
# ESTE build existe para levar — o conserto do plano alimentar (9d5891a).
#
# Marcadores escolhidos contra as duas armadilhas conhecidas:
#   - 'strings' e ASCII: nada de acento. Por isso NAO uso o prefixo "Plano · ".
#   - o Swift esconde literal de String de ate 15 bytes dentro da propria
#     String (small-string optimization). Por isso NAO uso "mealPlanModel"
#     (13 bytes) nem "sementeDoDia" (12 bytes) como literais.
#   Uso: um literal ASCII de 25 bytes, e dois NOMES (tipo e metodo), que
#   viajam nos simbolos mangled e nao sofrem SSO.
#
#   presenca  "mealPlanModelAntesDoPlano" (literal, 25B) -> esperado >=1
#   presenca  "PlanoNaDieta"      (tipo novo)            -> esperado >=1
#   presenca  "guardarDietaAntesDoPlano" (metodo novo)   -> esperado >=1
#   CONTROLE+ "RegistroDeSeries"  (ja estava na 105)     -> esperado >=1
#   CONTROLE- "TipoQueNaoExiste_XYZ"                     -> esperado 0
# Sem o controle+ o portao esta CEGO (nao mediu nada) e o script para.

set -u
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1

KEY_ID="4Y98QV45J3"
ISSUER="a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"

ESPERADO_BUILD="106"
ESPERADO_VERSAO="2.6"
ARCH="/tmp/alma106.xcarchive"
SAIDA="/tmp/alma106_ipa"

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
R1=$(grep -c "MARKETING_VERSION = 2\.5;" "$P")
R2=$(grep -c "CURRENT_PROJECT_VERSION = 105;" "$P")
echo "  MARKETING_VERSION = ${ESPERADO_VERSAO}; ....... $C1 (esperado 14)"
echo "  CURRENT_PROJECT_VERSION = ${ESPERADO_BUILD}; . $C2 (esperado 14)"
echo "  restos de 2.5 / 105 ....... $R1 / $R2 (esperado 0 / 0)"
[ "$C1" = "14" ] && [ "$C2" = "14" ] && [ "$R1" = "0" ] && [ "$R2" = "0" ] \
  || { echo "PBXPROJ NAO ESTA COMO ESPERADO — parando antes de compilar."; exit 5; }

echo ""
echo "=== 0b. O CONSERTO ESTA NA ARVORE QUE VOU COMPILAR? ==="
git rev-parse HEAD
[ -f Shared/Corpo/PlanoNaDieta.swift ] || { echo "SEM PlanoNaDieta.swift — parando."; exit 5; }
grep -q "PlanoNaDieta.swift" "$P" || { echo "PlanoNaDieta.swift NAO esta no pbxproj — parando."; exit 5; }
echo "  PlanoNaDieta.swift presente na arvore e registrado no projeto."

echo ""
echo "=== 1. ARCHIVE (Release, generic/platform=iOS) — DerivedData apagado hoje, e de raiz ==="
date
xcodebuild -project Alma.App.Oficial.xcodeproj \
  -scheme "Alma.App.Oficial (iOS)" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCH" \
  -allowProvisioningUpdates \
  archive > /tmp/alma106_archive.log 2>&1
echo "ARCHIVE_EXIT:$?"
date
echo "  arquivos Swift compilados: $(grep -c '^ *SwiftCompile ' /tmp/alma106_archive.log)"
grep -m1 "ARCHIVE SUCCEEDED\|ARCHIVE FAILED" /tmp/alma106_archive.log
grep -m8 "error:" /tmp/alma106_archive.log
[ -d "$ARCH" ] || { echo "SEM ARCHIVE — parando"; tail -40 /tmp/alma106_archive.log; exit 3; }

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
PRE1=$(c 'mealPlanModelAntesDoPlano')
PRE2=$(c 'PlanoNaDieta')
PRE3=$(c 'guardarDietaAntesDoPlano')
CTLP=$(c 'RegistroDeSeries')
CTLN=$(c 'TipoQueNaoExiste_XYZ')
echo "  presenca  chave mealPlanModelAntesDoPlano ... $PRE1 (esperado >=1)"
echo "  presenca  tipo PlanoNaDieta ................. $PRE2 (esperado >=1)"
echo "  presenca  metodo guardarDietaAntesDoPlano ... $PRE3 (esperado >=1)"
echo "  CONTROLE+ RegistroDeSeries (ja na 105) ...... $CTLP (esperado >=1)"
echo "  CONTROLE- simbolo inexistente ............... $CTLN (esperado 0)"

if [ "$CTLP" -lt 1 ] || [ "$CTLN" -ne 0 ]; then
  echo ""; echo "PARANDO: portao CEGO — o controle falhou, entao a presenca nao prova nada."; exit 2
fi
if [ "$PRE1" -lt 1 ] || [ "$PRE2" -lt 1 ] || [ "$PRE3" -lt 1 ]; then
  echo ""; echo "PARANDO: o conserto do plano alimentar NAO esta no binario."; exit 6
fi
echo "    portao APROVOU (com controle positivo e negativo)."

echo ""
echo "=== 3b. DIFERENCIAL CONTRA A 105 (se o archive dela ainda existir) ==="
BIN105="/tmp/alma105.xcarchive/Products/Applications/Alma.App.Oficial.app/Alma.App.Oficial"
if [ -f "$BIN105" ]; then
  for m in mealPlanModelAntesDoPlano PlanoNaDieta guardarDietaAntesDoPlano RegistroDeSeries; do
    echo "  105: $(strings -a "$BIN105" | grep -c "$m")  106: $(strings -a "$BIN" | grep -c "$m")   <- $m"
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
  -authenticationKeyIssuerID "$ISSUER" > /tmp/alma106_export.log 2>&1
echo "EXPORT_EXIT:$?"
grep -m1 "EXPORT SUCCEEDED" /tmp/alma106_export.log
grep -m5 "error:" /tmp/alma106_export.log
IPA=$(ls "$SAIDA"/*.ipa 2>/dev/null | head -1)
echo "IPA: $IPA"
[ -z "$IPA" ] && { echo "SEM IPA — parando"; tail -30 /tmp/alma106_export.log; exit 3; }
ls -lh "$IPA"

echo ""
echo "=== 4b. O IPA E ESTE ARCHIVE? (LC_UUID) ==="
rm -rf /tmp/alma106_conf && mkdir -p /tmp/alma106_conf && \
  (cd /tmp/alma106_conf && unzip -q "$IPA" "Payload/Alma.App.Oficial.app/Alma.App.Oficial")
U_ARCH=$(dwarfdump --uuid "$BIN" 2>/dev/null | awk '{print $2}' | head -1)
U_IPA=$(dwarfdump --uuid /tmp/alma106_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial 2>/dev/null | awk '{print $2}' | head -1)
echo "  archive: $U_ARCH"
echo "  ipa    : $U_IPA"
[ -n "$U_ARCH" ] && [ "$U_ARCH" = "$U_IPA" ] \
  && echo "  MESMO BINARIO — o portao julgou o que vai subir." \
  || { echo "  DIVERGENTE ou ilegivel — PARANDO."; exit 7; }

echo ""
echo "=== 4c. O portao tambem vale para o binario DENTRO do IPA ==="
BINIPA=/tmp/alma106_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial
for m in mealPlanModelAntesDoPlano PlanoNaDieta guardarDietaAntesDoPlano RegistroDeSeries TipoQueNaoExiste_XYZ; do
  echo "  $(strings -a "$BINIPA" | grep -c "$m")  <- $m"
done

echo ""
echo "=== 4d. Extensoes e Watch no IPA ==="
unzip -l "$IPA" | grep -oE 'Payload/Alma\.App\.Oficial\.app/(PlugIns/[^/]+|Watch/[^/]+)' | sort -u

echo ""
echo "=== 5. VALIDATE ==="
xcrun altool --validate-app -f "$IPA" -t ios \
  --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma106_validate.log 2>&1
VEXIT=$?
echo "VALIDATE_EXIT:$VEXIT"
tail -20 /tmp/alma106_validate.log
[ "$VEXIT" -eq 0 ] || { echo "VALIDACAO REPROVOU — NAO vou subir."; exit 4; }

echo ""
echo "=== 6. UPLOAD ==="
xcrun altool --upload-app -f "$IPA" -t ios \
  --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma106_upload.log 2>&1
echo "UPLOAD_EXIT:$? (informativo — quem decide e o ASC)"
grep -E 'No errors uploading|UPLOAD FAILED|ERROR' /tmp/alma106_upload.log | tail -4

echo ""
echo "=== DISCO DEPOIS ==="; df -H /System/Volumes/Data | tail -1
echo "FIM_106 — NADA enviado para revisao, NADA promovido, nenhuma versao criada no ASC."
echo "FIM" > /tmp/alma106.status
