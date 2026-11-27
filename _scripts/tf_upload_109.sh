#!/bin/bash
# 2.9 (109) — SO o upload. Roda depois do tf_archive_109.sh ter chegado a
# FIM_109_ARCHIVE (IPA validado em /tmp/alma109_ipa).
# Antes de subir, confere de novo: o IPA e o mesmo binario do archive (LC_UUID).
# TERMINA NO UPLOAD. Nao cria versao, nao envia para revisao.
set -u
KEY_ID="4Y98QV45J3"
ISSUER="a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"
ARCH="/tmp/alma109.xcarchive"
SAIDA="/tmp/alma109_ipa"
BIN="$ARCH/Products/Applications/Alma.App.Oficial.app/Alma.App.Oficial"
[ -f "$KEY" ]  || { echo "SEM CHAVE — parando"; exit 2; }
[ -f "$BIN" ]  || { echo "SEM ARCHIVE — parando"; exit 3; }
IPA=$(ls "$SAIDA"/*.ipa 2>/dev/null | head -1)
[ -n "$IPA" ] || { echo "SEM IPA — parando"; exit 3; }
grep -q "VERIFY SUCCEEDED" /tmp/alma109_validate.log || { echo "SEM VALIDACAO APROVADA — parando"; exit 4; }

echo "=== UUID archive x IPA ==="
rm -rf /tmp/alma109_conf && mkdir -p /tmp/alma109_conf && (cd /tmp/alma109_conf && unzip -q "$IPA" "Payload/Alma.App.Oficial.app/Alma.App.Oficial")
U_ARCH=$(dwarfdump --uuid "$BIN" 2>/dev/null | awk '{print $2}' | head -1)
U_IPA=$(dwarfdump --uuid /tmp/alma109_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial 2>/dev/null | awk '{print $2}' | head -1)
echo "  archive $U_ARCH"; echo "  ipa     $U_IPA"
[ -n "$U_ARCH" ] && [ "$U_ARCH" = "$U_IPA" ] || { echo "DIVERGENTE — PARANDO"; exit 7; }
shasum -a 256 "$IPA"

echo "=== UPLOAD ==="; date
xcrun altool --upload-app -f "$IPA" -t ios --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma109_upload.log 2>&1
echo "UPLOAD_EXIT:$? (informativo — quem decide e o ASC)"; date
grep -E 'No errors uploading|UPLOAD SUCCEEDED|UPLOAD FAILED|ERROR' /tmp/alma109_upload.log | tail -6
echo "FIM_109_UPLOAD — nenhuma versao criada, nada enviado para revisao."
