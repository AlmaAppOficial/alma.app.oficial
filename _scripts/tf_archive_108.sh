#!/bin/bash
# Archive + portao de conteudo + export + validate + upload — build 108 / 2.8.
#
# O QUE ESTE BUILD LEVA: o card "Guias" na aba Praticas — 10 guias ESCRITOS,
# para ler. Sem audio, sem TTS, sem .m4a. Aditivo: nada das 30 meditacoes foi
# tocado.
#
# AUTORIZACAO (22/09): compilar, arquivar e SUBIR ao TestFlight — SIM.
# ENVIAR PARA REVISAO: NAO. Promover faixa: NAO. Android: NAO.
# Este script TERMINA no upload, de proposito, igual ao 107.
#
# Herdado de tf_archive_107.sh. O que muda e o portao de conteudo.
#
# ⚠️ MARCADORES: TIPOS E LITERAL ASCII, NUNCA NOME DE FUNCAO.
# Medido em 14/09: `strings` e CEGO para nome de funcao no binario stripped.
# Enxerga nome de TIPO (metadados de reflexao do Swift) e literal de string.
# E `strings` e ASCII: literal com acento nao aparece. Por isso os dois
# literais escolhidos sao 100% sem acento e tem mais de 15 bytes (acima da
# small-string optimization, que esconde literal curto dentro da String).
#
#   presenca  "CatalogoGuias"  (tipo novo)                        -> >=1
#   presenca  "GuiaEscrito"    (tipo novo)                        -> >=1
#   presenca  "Dez passos para ir mais fundo que o de costume" 45B -> >=1
#   presenca  "O quarto maior do que parecia"                 29B -> >=1
#   CONTROLE+ "MeditationDay"    (as 30, que NAO foram tocadas)   -> >=1
#   CONTROLE+ "RegistroDeSeries" (ja estava na 107)               -> >=1
#   CONTROLE- "TipoQueNaoExiste_XYZ"                              -> 0
#
# ⚠️ PORTAO NEGATIVO — proprio deste build:
# Os guias replicam TECNICA, que e livre. Marca de terceiro, nao. Se
# "Hemi-Sync" ou "Monroe" aparecerem no binario, alguem repescou a string
# legada de revisao_stash/ e o script PARA sem subir nada.
#
# O CONTROLE+ MeditationDay tem funcao dupla: prova que o metodo enxerga E
# prova, no binario que vai subir, que as 30 continuam la.

set -u
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1

KEY_ID="4Y98QV45J3"
ISSUER="a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"
ESPERADO_BUILD="108"
ESPERADO_VERSAO="2.8"
ARCH="/tmp/alma108.xcarchive"
SAIDA="/tmp/alma108_ipa"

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
R1=$(grep -c "MARKETING_VERSION = 2\.7;" "$P")
R2=$(grep -c "CURRENT_PROJECT_VERSION = 107;" "$P")
echo "  MARKETING_VERSION = ${ESPERADO_VERSAO}; ....... $C1 (esperado 14)"
echo "  CURRENT_PROJECT_VERSION = ${ESPERADO_BUILD}; . $C2 (esperado 14)"
echo "  restos de 2.7 / 107 ....... $R1 / $R2 (esperado 0 / 0)"
[ "$C1" = "14" ] && [ "$C2" = "14" ] && [ "$R1" = "0" ] && [ "$R2" = "0" ] \
  || { echo "PBXPROJ NAO ESTA COMO ESPERADO — parando antes de compilar."; exit 5; }

echo ""
echo "=== 0b. OS ARQUIVOS NOVOS ESTAO NA ARVORE E NO PROJETO? ==="
git rev-parse HEAD
for f in GuiasEscritos GuiasSectionView; do
  [ -f "Shared/$f.swift" ] || { echo "SEM $f.swift — parando."; exit 5; }
  grep -q "$f.swift" "$P" || { echo "$f.swift NAO esta no pbxproj — parando."; exit 5; }
done
grep -q "GuiasSectionView()" Shared/PraticasView.swift \
  || { echo "PraticasView NAO chama GuiasSectionView — parando."; exit 5; }
echo "  os 2 arquivos novos e a chamada na PraticasView: presentes e registrados."

echo ""
echo "=== 0c. ESCOPO — as 30 meditacoes continuam intocadas? ==="
SUJOS=$(git diff --name-only | grep -icE 'GuidedMeditationEngine|meditation_[0-9]|WatchBridge|StreakManager|SmartPlaylist' || true)
echo "  arquivos das 30 no diff: $SUJOS (esperado 0)"
[ "$SUJOS" = "0" ] || { echo "PARANDO: algo das 30 meditacoes foi tocado."; git diff --name-only; exit 5; }
git diff --stat

echo ""
echo "=== 1. ARCHIVE (Release, generic/platform=iOS) ==="
echo "  ⚠️ sem -authenticationKey* aqui: no archive ele quebra os targets do Watch."
date
xcodebuild -project Alma.App.Oficial.xcodeproj \
  -scheme "Alma.App.Oficial (iOS)" \
  -configuration Release \
  -destination "generic/platform=iOS" \
  -archivePath "$ARCH" \
  -allowProvisioningUpdates \
  archive > /tmp/alma108_archive.log 2>&1
echo "ARCHIVE_EXIT:$?"
date
echo "  arquivos Swift compilados: $(grep -c '^ *SwiftCompile ' /tmp/alma108_archive.log)"
grep -m1 "ARCHIVE SUCCEEDED\|ARCHIVE FAILED" /tmp/alma108_archive.log
grep -m8 "error:" /tmp/alma108_archive.log
[ -d "$ARCH" ] || { echo "SEM ARCHIVE — parando"; tail -40 /tmp/alma108_archive.log; exit 3; }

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
c() { strings -a "$BIN" | grep -c "$1" || true; }

PRE1=$(c 'CatalogoGuias')
PRE2=$(c 'GuiaEscrito')
PRE3=$(c 'Dez passos para ir mais fundo que o de costume')
PRE4=$(c 'O quarto maior do que parecia')
CTLP1=$(c 'MeditationDay')
CTLP2=$(c 'RegistroDeSeries')
CTLN=$(c 'TipoQueNaoExiste_XYZ')

echo "  presenca  tipo CatalogoGuias ................... $PRE1 (esperado >=1)"
echo "  presenca  tipo GuiaEscrito ..................... $PRE2 (esperado >=1)"
echo "  presenca  literal Dez-passos (45B) ............. $PRE3 (esperado >=1)"
echo "  presenca  literal O-quarto-maior (29B) ......... $PRE4 (esperado >=1)"
echo "  CONTROLE+ MeditationDay (as 30 intocadas) ...... $CTLP1 (esperado >=1)"
echo "  CONTROLE+ RegistroDeSeries (ja na 107) ......... $CTLP2 (esperado >=1)"
echo "  CONTROLE- simbolo inexistente .................. $CTLN (esperado 0)"

if [ "$CTLP1" -lt 1 ] || [ "$CTLP2" -lt 1 ] || [ "$CTLN" -ne 0 ]; then
  echo ""; echo "PARANDO: portao CEGO — o controle falhou, entao a presenca nao prova nada."; exit 2
fi
if [ "$PRE1" -lt 1 ] || [ "$PRE2" -lt 1 ] || [ "$PRE3" -lt 1 ] || [ "$PRE4" -lt 1 ]; then
  echo ""; echo "PARANDO: o card de guias NAO esta no binario."; exit 6
fi
echo "    portao de presenca APROVOU (com controle positivo e negativo)."

echo ""
echo "=== 3b. PORTAO NEGATIVO — nenhuma marca de terceiro no binario ==="
M1=$(c 'Hemi-Sync'); M2=$(c 'HemiSync'); M3=$(c 'Monroe')
GW=$(c 'Gateway')
echo "  Hemi-Sync ...... $M1 (exigido 0)"
echo "  HemiSync ....... $M2 (exigido 0)"
echo "  Monroe ......... $M3 (exigido 0)"
echo "  Gateway ........ $GW (informativo — pode vir de SDK de rede)"
if [ "$M1" -ne 0 ] || [ "$M2" -ne 0 ] || [ "$M3" -ne 0 ]; then
  echo ""; echo "PARANDO: marca de terceiro no binario. Alguem repescou a string"
  echo "legada de revisao_stash/grupo2/extraido/Scripts/TRANSFORMACAO_ALMA.command."
  exit 8
fi
echo "    portao negativo APROVOU."

echo ""
echo "=== 4. EXPORT ==="
xcodebuild -exportArchive \
  -archivePath "$ARCH" \
  -exportPath "$SAIDA" \
  -exportOptionsPlist _scripts/ExportOptions-AppStore.plist \
  -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY" \
  -authenticationKeyID "$KEY_ID" \
  -authenticationKeyIssuerID "$ISSUER" > /tmp/alma108_export.log 2>&1
echo "EXPORT_EXIT:$?"
grep -m1 "EXPORT SUCCEEDED" /tmp/alma108_export.log
grep -m5 "error:" /tmp/alma108_export.log
IPA=$(ls "$SAIDA"/*.ipa 2>/dev/null | head -1)
echo "IPA: $IPA"
[ -z "$IPA" ] && { echo "SEM IPA — parando"; tail -30 /tmp/alma108_export.log; exit 3; }
ls -lh "$IPA"

echo ""
echo "=== 4b. O IPA E ESTE ARCHIVE? (LC_UUID) ==="
rm -rf /tmp/alma108_conf && mkdir -p /tmp/alma108_conf && \
  (cd /tmp/alma108_conf && unzip -q "$IPA" "Payload/Alma.App.Oficial.app/Alma.App.Oficial")
BINIPA=/tmp/alma108_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial
U_ARCH=$(dwarfdump --uuid "$BIN" 2>/dev/null | awk '{print $2}' | head -1)
U_IPA=$(dwarfdump --uuid "$BINIPA" 2>/dev/null | awk '{print $2}' | head -1)
echo "  archive: $U_ARCH"
echo "  ipa    : $U_IPA"
[ -n "$U_ARCH" ] && [ "$U_ARCH" = "$U_IPA" ] \
  && echo "  MESMO BINARIO — o portao julgou o que vai subir." \
  || { echo "  DIVERGENTE ou ilegivel — PARANDO."; exit 7; }

echo ""
echo "=== 4c. O portao repetido DENTRO do IPA ==="
for m in CatalogoGuias GuiaEscrito MeditationDay Hemi-Sync Monroe TipoQueNaoExiste_XYZ; do
  printf '  %5s  <- %s\n' "$(strings -a "$BINIPA" | grep -c "$m" || true)" "$m"
done

echo ""
echo "=== 4d. Extensoes e Watch no IPA ==="
unzip -l "$IPA" | grep -oE 'Payload/Alma\.App\.Oficial\.app/(PlugIns/[^/]+|Watch/[^/]+)' | sort -u

echo ""
echo "=== 5. VALIDATE ==="
xcrun altool --validate-app -f "$IPA" -t ios \
  --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma108_validate.log 2>&1
VEXIT=$?
echo "VALIDATE_EXIT:$VEXIT"
tail -20 /tmp/alma108_validate.log
[ "$VEXIT" -eq 0 ] || { echo "VALIDACAO REPROVOU — NAO vou subir."; exit 4; }

echo ""
echo "=== 6. UPLOAD ==="
xcrun altool --upload-app -f "$IPA" -t ios \
  --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma108_upload.log 2>&1
echo "UPLOAD_EXIT:$? (informativo — quem decide e o ASC)"
grep -E 'No errors uploading|UPLOAD FAILED|ERROR' /tmp/alma108_upload.log | tail -4

echo ""
echo "=== DISCO DEPOIS ==="; df -H /System/Volumes/Data | tail -1
echo "FIM_108 — NADA enviado para revisao, NADA promovido, nenhuma versao criada no ASC."
echo "FIM" > /tmp/alma108.status
