#!/bin/bash
# Retomada de tf_archive_106.sh a partir do passo 3 — /tmp/alma106.xcarchive JA EXISTE,
# ja compilou de raiz e ja passou na conferencia de versoes (4 bundles em 2.6/106).
#
# TERMINA NO UPLOAD. Nao envia para revisao, nao promove faixa, nao cria versao no ASC.
#
# POR QUE O PORTAO MUDOU DESDE tf_archive_106.sh
# O primeiro portao usava 'guardarDietaAntesDoPlano' como marcador de presenca e
# deu 0. Nao era o conserto faltando: o binario de Release esta STRIPPED
# (nm -a so devolve simbolos U, importados), e aquele metodo e `private` — o
# nome nao sobrevive. Marcador ruim, nao build ruim. Trocado por marcadores que
# SOBREVIVEM ao strip:
#   - literal ASCII de 25 bytes (acima dos 15 que a small-string optimization esconde);
#   - nomes de TIPO, que ficam nos metadados de reflexao do Swift mesmo stripped.
#
# Cada marcador foi medido tambem no binario da 105 (JA PUBLICADA, READY_FOR_SALE),
# que e o mesmo app SEM o conserto. 0 na 105 e 1 na 106 e a prova.
#
#   marcador                      105   106
#   PlanoNaDieta                    0     1
#   RefeicaoDoPlano                 0     1
#   NumerosDoPlano                  0     1
#   DietaAntesDoPlano               0     1
#   mealPlanModelAntesDoPlano       0     1
#   CONTROLE+ RegistroDeSeries      2     2   <- o metodo enxerga
#   CONTROLE+ padroesDeExercicio    1     1   <- o metodo enxerga
#   CONTROLE- TipoQueNaoExiste_XYZ  0     0   <- o metodo nao inventa

set -u
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1

KEY_ID="4Y98QV45J3"
ISSUER="a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"

ARCH="/tmp/alma106.xcarchive"
ARCH105="/tmp/alma105.xcarchive"
SAIDA="/tmp/alma106_ipa"
BIN="$ARCH/Products/Applications/Alma.App.Oficial.app/Alma.App.Oficial"
BIN105="$ARCH105/Products/Applications/Alma.App.Oficial.app/Alma.App.Oficial"

[ -f "$KEY" ] || { echo "SEM CHAVE em $KEY — parando"; exit 2; }
[ -d "$ARCH" ] || { echo "SEM ARCHIVE — parando"; exit 3; }
[ -f "$BIN" ]  || { echo "SEM BINARIO — parando"; exit 3; }

echo "=== 2bis. RECONFERIR versoes ==="
bash _prova_20260826/conferir_versoes.sh "$ARCH" "2.6" "106" || { echo "NAO subo."; exit 5; }

echo ""
echo "=== 3. PORTAO DE CONTEUDO NO BINARIO (com diferencial contra a 105) ==="
n6() { strings -a "$BIN" | grep -c "$1" || true; }
n5() { if [ -f "$BIN105" ]; then strings -a "$BIN105" | grep -c "$1" || true; else echo "-"; fi; }

FALHOU=0
printf '  %-30s %5s %5s  %s\n' MARCADOR 105 106 VEREDITO

# --- controles primeiro: se estes falharem, o metodo esta cego ---
CTLP1=$(n6 'RegistroDeSeries');   CTLP2=$(n6 'padroesDeExercicio')
CTLN=$(n6 'TipoQueNaoExiste_XYZ')
printf '  %-30s %5s %5s  %s\n' 'CONTROLE+ RegistroDeSeries'  "$(n5 RegistroDeSeries)"  "$CTLP1" "$([ "$CTLP1" -ge 1 ] && echo ok || echo CEGO)"
printf '  %-30s %5s %5s  %s\n' 'CONTROLE+ padroesDeExercicio' "$(n5 padroesDeExercicio)" "$CTLP2" "$([ "$CTLP2" -ge 1 ] && echo ok || echo CEGO)"
printf '  %-30s %5s %5s  %s\n' 'CONTROLE- inexistente'        "$(n5 TipoQueNaoExiste_XYZ)" "$CTLN" "$([ "$CTLN" -eq 0 ] && echo ok || echo RUIDO)"
if [ "$CTLP1" -lt 1 ] || [ "$CTLP2" -lt 1 ] || [ "$CTLN" -ne 0 ]; then
  echo ""; echo "PARANDO: portao CEGO — o controle falhou, entao a presenca nao prova nada."; exit 2
fi

# --- os marcadores do conserto ---
for m in PlanoNaDieta RefeicaoDoPlano NumerosDoPlano DietaAntesDoPlano mealPlanModelAntesDoPlano; do
  V6=$(n6 "$m"); V5=$(n5 "$m")
  VER=ok
  [ "$V6" -lt 1 ] && { VER="AUSENTE"; FALHOU=1; }
  if [ "$V5" != "-" ] && [ "$V5" != "0" ]; then VER="NAO E NOVO"; FALHOU=1; fi
  printf '  %-30s %5s %5s  %s\n' "$m" "$V5" "$V6" "$VER"
done

[ "$FALHOU" -eq 0 ] || { echo ""; echo "PARANDO: o conserto do plano alimentar NAO esta no binario."; exit 6; }
echo "    portao APROVOU (2 controles positivos, 1 negativo, 5 marcadores novos)."

echo ""
echo "=== 4. EXPORT ==="
rm -rf "$SAIDA"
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
BINIPA=/tmp/alma106_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial
U_ARCH=$(dwarfdump --uuid "$BIN" 2>/dev/null | awk '{print $2}' | head -1)
U_IPA=$(dwarfdump --uuid "$BINIPA" 2>/dev/null | awk '{print $2}' | head -1)
echo "  archive: $U_ARCH"
echo "  ipa    : $U_IPA"
[ -n "$U_ARCH" ] && [ "$U_ARCH" = "$U_IPA" ] \
  && echo "  MESMO BINARIO — o portao julgou o que vai subir." \
  || { echo "  DIVERGENTE ou ilegivel — PARANDO."; exit 7; }

echo ""
echo "=== 4c. O portao repetido DENTRO do IPA (e o IPA que sobe, nao o archive) ==="
for m in PlanoNaDieta RefeicaoDoPlano NumerosDoPlano DietaAntesDoPlano mealPlanModelAntesDoPlano RegistroDeSeries TipoQueNaoExiste_XYZ; do
  printf '  %5s  <- %s\n' "$(strings -a "$BINIPA" | grep -c "$m")" "$m"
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
echo "FIM" > /tmp/alma106_up.status
