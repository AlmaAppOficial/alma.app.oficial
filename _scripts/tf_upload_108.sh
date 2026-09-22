#!/bin/bash
# Retomada de tf_archive_108.sh a partir do passo 3.
# /tmp/alma108.xcarchive JA EXISTE, ARCHIVE SUCCEEDED, e ja passou na
# conferencia de versoes. Nao recompila.
#
# TERMINA NO UPLOAD. Nao envia para revisao, nao promove faixa, nao cria
# versao no ASC.
#
# ─────────────────────────────────────────────────────────────────────────
# POR QUE O PORTAO MUDOU DESDE tf_archive_108.sh
#
# O portao do 108 parou o envio com "o card de guias NAO esta no binario".
# Nao era o card faltando — era MARCADOR RUIM, pela setima vez neste projeto.
#
# Medido no binario do archive que SUCEDEU:
#
#   CatalogoGuias ....... 0   <- marcador morto, era o que reprovava
#   GuiaEscrito ......... 1
#   GrupoGuia ........... 1
#   GuiasSectionView .... 1
#   GuiaLeituraView ..... 1
#   GuiaCard ............ 1
#   guia_descer ......... 0   <- 11 bytes
#   guia_peito_aperta ... 1   <- 17 bytes
#
# Duas licoes, as duas ja documentadas no projeto e as duas confirmadas aqui:
#
# 1. `CatalogoGuias` e um `enum` SEM CASOS, usado so como espaco de nomes.
#    Nunca e instanciado, entao o Swift nao emite metadado de reflexao com o
#    nome dele. `GuiaEscrito` e `struct` instanciada e sobrevive. Namespace
#    nao serve como marcador de presenca.
#
# 2. `guia_descer` (11 bytes) da 0 e `guia_peito_aperta` (17 bytes) da 1.
#    E a small-string optimization: literal de ate 15 bytes vive DENTRO da
#    propria String e nao aparece no `strings`. O limite de 15 bytes que o
#    tf_archive_106.sh anotou esta confirmado de novo.
#
# O portao novo e MAIS FORTE que o antigo, nao mais fraco: sai 1 marcador
# cego e entram 5 medidos, cobrindo modelo, secao, TELA DE LEITURA e dois
# literais longos. Trocar marcador cego por marcador medido e conserto;
# apagar o que reprovou ate passar seria fraude.
#
#   presenca  GuiaEscrito       (tipo do modelo)             -> >=1
#   presenca  GuiasSectionView  (a secao na aba)             -> >=1
#   presenca  GuiaLeituraView   (a TELA DE LEITURA)          -> >=1
#   presenca  "Dez passos para ir mais fundo que o de costume" 45B -> >=1
#   presenca  "O quarto maior do que parecia"                 29B -> >=1
#   CONTROLE+ MeditationDay    (as 30, intocadas)            -> >=1
#   CONTROLE+ RegistroDeSeries (ja na 107)                   -> >=1
#   CONTROLE- TipoQueNaoExiste_XYZ                           -> 0
#   NEGATIVO  Hemi-Sync / HemiSync / Monroe                  -> 0
# ─────────────────────────────────────────────────────────────────────────

set -u
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1

KEY_ID="4Y98QV45J3"
ISSUER="a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"
ARCH="/tmp/alma108.xcarchive"
SAIDA="/tmp/alma108_ipa"
BIN="$ARCH/Products/Applications/Alma.App.Oficial.app/Alma.App.Oficial"

[ -f "$KEY" ]  || { echo "SEM CHAVE em $KEY — parando"; exit 2; }
[ -d "$ARCH" ] || { echo "SEM ARCHIVE — parando"; exit 3; }
[ -f "$BIN" ]  || { echo "SEM BINARIO — parando"; exit 3; }

echo "=== 2bis. RECONFERIR versoes ==="
bash _prova_20260826/conferir_versoes.sh "$ARCH" "2.8" "108" || { echo "NAO subo."; exit 5; }

echo ""
echo "=== 3. PORTAO DE CONTEUDO NO BINARIO ==="
c() { strings -a "$BIN" | grep -c "$1" || true; }

PRE1=$(c 'GuiaEscrito')
PRE2=$(c 'GuiasSectionView')
PRE3=$(c 'GuiaLeituraView')
PRE4=$(c 'Dez passos para ir mais fundo que o de costume')
PRE5=$(c 'O quarto maior do que parecia')
CTLP1=$(c 'MeditationDay')
CTLP2=$(c 'RegistroDeSeries')
CTLN=$(c 'TipoQueNaoExiste_XYZ')
MORTO=$(c 'CatalogoGuias')
SSO=$(c 'guia_descer')

echo "  presenca  tipo GuiaEscrito ................... $PRE1 (esperado >=1)"
echo "  presenca  tipo GuiasSectionView .............. $PRE2 (esperado >=1)"
echo "  presenca  tipo GuiaLeituraView ............... $PRE3 (esperado >=1)"
echo "  presenca  literal Dez-passos (45B) ........... $PRE4 (esperado >=1)"
echo "  presenca  literal O-quarto-maior (29B) ....... $PRE5 (esperado >=1)"
echo "  CONTROLE+ MeditationDay (as 30 intocadas) .... $CTLP1 (esperado >=1)"
echo "  CONTROLE+ RegistroDeSeries (ja na 107) ....... $CTLP2 (esperado >=1)"
echo "  CONTROLE- simbolo inexistente ................ $CTLN (esperado 0)"
echo "  (nota) CatalogoGuias — enum sem casos ........ $MORTO (esperado 0, nao e gate)"
echo "  (nota) guia_descer — 11B, abaixo do SSO ...... $SSO (esperado 0, nao e gate)"

if [ "$CTLP1" -lt 1 ] || [ "$CTLP2" -lt 1 ] || [ "$CTLN" -ne 0 ]; then
  echo ""; echo "PARANDO: portao CEGO — o controle falhou, entao a presenca nao prova nada."; exit 2
fi
if [ "$PRE1" -lt 1 ] || [ "$PRE2" -lt 1 ] || [ "$PRE3" -lt 1 ] || [ "$PRE4" -lt 1 ] || [ "$PRE5" -lt 1 ]; then
  echo ""; echo "PARANDO: o card de guias NAO esta no binario."; exit 6
fi
echo "    portao de presenca APROVOU (5 marcadores, 2 controles +, 1 controle -)."

echo ""
echo "=== 3b. PORTAO NEGATIVO — nenhuma marca de terceiro no binario ==="
M1=$(c 'Hemi-Sync'); M2=$(c 'HemiSync'); M3=$(c 'Monroe'); GW=$(c 'Gateway')
echo "  Hemi-Sync ...... $M1 (exigido 0)"
echo "  HemiSync ....... $M2 (exigido 0)"
echo "  Monroe ......... $M3 (exigido 0)"
echo "  Gateway ........ $GW (informativo — pode vir de SDK de rede)"
if [ "$M1" -ne 0 ] || [ "$M2" -ne 0 ] || [ "$M3" -ne 0 ]; then
  echo ""; echo "PARANDO: marca de terceiro no binario."; exit 8
fi
echo "    portao negativo APROVOU."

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
for m in GuiaEscrito GuiasSectionView GuiaLeituraView MeditationDay Hemi-Sync Monroe TipoQueNaoExiste_XYZ; do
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
echo "FIM" > /tmp/alma108_up.status
