#!/bin/bash
# 3.0 (110) — UI de vidro (Alma violeta, Corpo verde) + 30 meditações novas.
# Mesmo roteiro do tf_archive_109.sh:
# ARCHIVE + versões + portão de conteúdo + export + conferência do IPA + VALIDATE.
# NÃO sobe: o upload é o tf_upload_110.sh, um passo à parte.
set -u
cd "$(cd "$(dirname "${BASH_SOURCE[0]}")/.." && pwd)" || exit 1
KEY_ID="4Y98QV45J3"
ISSUER="a052dbae-b7ee-4e05-a3f1-4d618d17fcf4"
KEY="$HOME/.appstoreconnect/private_keys/AuthKey_${KEY_ID}.p8"
ESPERADO_BUILD="110"
ESPERADO_VERSAO="3.0"
ARCH="${ALMA_ARCH:-/tmp/alma110.xcarchive}"
SAIDA="${ALMA_SAIDA:-/tmp/alma110_ipa}"
[ -f "$KEY" ] || { echo "SEM CHAVE em $KEY — parando"; exit 2; }
# [27/11] O primeiro archive parou em "Could not resolve package dependencies":
# faltava ~/Library/Caches/org.swift.swiftpm/manifests/ManifestLoading. A pasta
# foi criada, e os pacotes passam a vir de uma copia ja resolvida.
PACOTES="${ALMA_PACOTES:-$HOME/Library/Developer/Xcode/DerivedData/alma110_pacotes}"
# [09/12] ALMA_DD opcional: DerivedData fora do disco interno (ex.: HD externo,
# numa pasta terminada em .noindex para o Spotlight não travar o disco USB).
mkdir -p "$HOME/Library/Caches/org.swift.swiftpm/manifests/ManifestLoading"
rm -rf "$SAIDA" "$ARCH"
echo "=== DISCO ANTES ==="; df -H /System/Volumes/Data | tail -1
LIVRE=$(df -g /System/Volumes/Data | tail -1 | awk '{print $4}')
[ "$LIVRE" -lt 5 ] && { echo "MENOS DE 5 GiB LIVRES ($LIVRE) — parando."; exit 9; }

echo ""; echo "=== 0. PBXPROJ (14/14, zero restos) ==="
P="Alma.App.Oficial.xcodeproj/project.pbxproj"
C1=$(grep -c "MARKETING_VERSION = ${ESPERADO_VERSAO};" "$P")
C2=$(grep -c "CURRENT_PROJECT_VERSION = ${ESPERADO_BUILD};" "$P")
R1=$(grep -c "MARKETING_VERSION = 2\.9;" "$P"); R2=$(grep -c "CURRENT_PROJECT_VERSION = 109;" "$P")
echo "  versao $C1/14 · build $C2/14 · restos $R1/$R2"
[ "$C1" = "14" ] && [ "$C2" = "14" ] && [ "$R1" = "0" ] && [ "$R2" = "0" ] || { echo "PBXPROJ fora do esperado — parando."; exit 5; }

echo ""; echo "=== 0b. ARVORE LIMPA? (o envio sai de codigo commitado) ==="
git rev-parse HEAD
SUJO=$(git status --porcelain | grep -v '^?? _scripts/' | wc -l | tr -d ' ')
echo "  arquivos fora de commit: $SUJO (esperado 0)"
[ "$SUJO" = "0" ] || { git status --short; echo "PARANDO: ha mudanca sem commit."; exit 5; }

echo ""; echo "=== 1. ARCHIVE (Release, generic/platform=iOS) ==="
date
xcodebuild -project Alma.App.Oficial.xcodeproj -scheme "Alma.App.Oficial (iOS)" \
  -configuration Release -destination "generic/platform=iOS" \
  -archivePath "$ARCH" -allowProvisioningUpdates ${ALMA_DD:+-derivedDataPath "$ALMA_DD"} \
  -clonedSourcePackagesDirPath "$PACOTES" archive > /tmp/alma110_archive.log 2>&1
echo "ARCHIVE_EXIT:$?"; date
grep -m1 "ARCHIVE SUCCEEDED\|ARCHIVE FAILED" /tmp/alma110_archive.log
grep -m8 "error:" /tmp/alma110_archive.log
[ -d "$ARCH" ] || { echo "SEM ARCHIVE — parando"; tail -40 /tmp/alma110_archive.log; exit 3; }

echo ""; echo "=== 2. VERSOES DE CADA BUNDLE ==="
# App, extensões do iPhone, app do relógio e extensões do relógio: todos na mesma versão.
APPDIR="$ARCH/Products/Applications/Alma.App.Oficial.app"
NB=0; RUIM=0
while IFS= read -r -d '' B; do
  V=$(/usr/libexec/PlistBuddy -c "Print :CFBundleShortVersionString" "$B/Info.plist" 2>/dev/null)
  N=$(/usr/libexec/PlistBuddy -c "Print :CFBundleVersion" "$B/Info.plist" 2>/dev/null)
  NB=$((NB+1)); echo "  ${B#$ARCH/Products/Applications/}: $V ($N)"
  [ "$V" = "$ESPERADO_VERSAO" ] && [ "$N" = "$ESPERADO_BUILD" ] || RUIM=$((RUIM+1))
done < <(find "$APPDIR" \( -name "*.app" -o -name "*.appex" \) -maxdepth 4 -print0)
echo "  bundles conferidos: $NB · fora da versao: $RUIM"
[ "$RUIM" = "0" ] || { echo "PARANDO: bundle com versao errada. NAO vou subir."; exit 5; }
[ "$NB" = "4" ] || { echo "PARANDO: esperava 4 bundles."; exit 5; }

echo ""; echo "=== 3. PORTAO DE CONTEUDO NO BINARIO (tipos e literais, nunca funcao) ==="
APP="$ARCH/Products/Applications/Alma.App.Oficial.app"
BIN="$APP/Alma.App.Oficial"
[ -f "$BIN" ] || { echo "SEM BINARIO — parando"; exit 6; }
c() { strings -a "$BIN" | grep -c "$1" || true; }
PRE1=$(c 'TourDeBoasVindas'); PRE2=$(c 'CaixaDeDitado'); PRE3=$(c 'AudioDoDiaAdminView')
PRE4=$(c 'HistoricoDeMeditacoes'); PRE5=$(c 'alma_meditation_log'); PRE6=$(c 'Use fones de ouvido')
CTLP1=$(c 'MeditationDay'); CTLP2=$(c 'RegistroDeSeries'); CTLN=$(c 'TipoQueNaoExiste_XYZ')
echo "  tipo TourDeBoasVindas ............ $PRE1 (>=1)"
echo "  tipo CaixaDeDitado ............... $PRE2 (>=1)"
echo "  tipo AudioDoDiaAdminView ......... $PRE3 (>=1)"
echo "  tipo HistoricoDeMeditacoes ....... $PRE4 (>=1)"
echo "  literal alma_meditation_log ...... $PRE5 (>=1)"
echo "  literal Use fones de ouvido ...... $PRE6 (>=1)"
echo "  CONTROLE+ MeditationDay .......... $CTLP1 (>=1)"
echo "  CONTROLE+ RegistroDeSeries ....... $CTLP2 (>=1)"
echo "  CONTROLE- inexistente ............ $CTLN (0)"
if [ "$CTLP1" -lt 1 ] || [ "$CTLP2" -lt 1 ] || [ "$CTLN" -ne 0 ]; then echo "PARANDO: portao CEGO."; exit 2; fi
for v in "$PRE1" "$PRE2" "$PRE3" "$PRE4" "$PRE5" "$PRE6"; do
  [ "$v" -ge 1 ] || { echo "PARANDO: conteudo da reforma NAO esta no binario."; exit 6; }
done
A1=$(ls "$APP" | grep -c '^afirmacao_.*\.m4a$'); A2=$(ls "$APP" | grep -cE '^(freq_|binaural_|ruido_marrom).*\.m4a$')
echo "  audios de afirmacao no app ....... $A1 (7)"
echo "  audios de frequencia no app ...... $A2 (8)"
[ "$A1" = "7" ] && [ "$A2" = "8" ] || { echo "PARANDO: faltam audios no pacote."; exit 6; }
# [3.0] UI de vidro e meditações novas. As antigas tinham 5:32 cada; as novas vão de 5 a 20 min.
UI1=$(c 'VidroModifier')
echo "  tipo VidroModifier ............... $UI1 (>=1)"
[ "$UI1" -ge 1 ] || { echo "PARANDO: a UI de vidro NAO esta no binario."; exit 6; }
M30=$(ls "$APP" | grep -cE '^meditation_[0-9][0-9]\.m4a$')
dur() { afinfo "$APP/$1" 2>/dev/null | awk '/estimated duration/ {printf "%d", $3 + 0.5}'; }
D01=$(dur meditation_01.m4a); D15=$(dur meditation_15.m4a); D30=$(dur meditation_30.m4a)
echo "  meditacoes no app ................ $M30 (30)"
echo "  duracao 01 / 15 / 30 (s) ......... $D01 / $D15 / $D30 (300 / 720 / 1200)"
[ "$M30" = "30" ] && [ "$D01" = "300" ] && [ "$D15" = "720" ] && [ "$D30" = "1200" ] || { echo "PARANDO: as meditacoes no pacote NAO sao as novas."; exit 6; }
echo "    portao de presenca APROVOU."

echo ""; echo "=== 3b. PORTAO NEGATIVO — marca de terceiro ==="
M1=$(c 'Hemi-Sync'); M2=$(c 'HemiSync'); M3=$(c 'Monroe')
echo "  Hemi-Sync $M1 · HemiSync $M2 · Monroe $M3 (exigido 0)"
[ "$M1" -eq 0 ] && [ "$M2" -eq 0 ] && [ "$M3" -eq 0 ] || { echo "PARANDO: marca de terceiro no binario."; exit 8; }

echo ""; echo "=== 4. EXPORT ==="
xcodebuild -exportArchive -archivePath "$ARCH" -exportPath "$SAIDA" \
  -exportOptionsPlist _scripts/ExportOptions-AppStore.plist -allowProvisioningUpdates \
  -authenticationKeyPath "$KEY" -authenticationKeyID "$KEY_ID" -authenticationKeyIssuerID "$ISSUER" > /tmp/alma110_export.log 2>&1
echo "EXPORT_EXIT:$?"
grep -m1 "EXPORT SUCCEEDED" /tmp/alma110_export.log; grep -m5 "error:" /tmp/alma110_export.log
IPA=$(ls "$SAIDA"/*.ipa 2>/dev/null | head -1)
[ -z "$IPA" ] && { echo "SEM IPA — parando"; tail -30 /tmp/alma110_export.log; exit 3; }
ls -lh "$IPA"

echo ""; echo "=== 4b. O IPA E ESTE ARCHIVE? (LC_UUID) ==="
rm -rf /tmp/alma110_conf && mkdir -p /tmp/alma110_conf && (cd /tmp/alma110_conf && unzip -q "$IPA" "Payload/Alma.App.Oficial.app/Alma.App.Oficial")
BINIPA=/tmp/alma110_conf/Payload/Alma.App.Oficial.app/Alma.App.Oficial
U_ARCH=$(dwarfdump --uuid "$BIN" 2>/dev/null | awk '{print $2}' | head -1)
U_IPA=$(dwarfdump --uuid "$BINIPA" 2>/dev/null | awk '{print $2}' | head -1)
echo "  archive: $U_ARCH"; echo "  ipa    : $U_IPA"
[ -n "$U_ARCH" ] && [ "$U_ARCH" = "$U_IPA" ] && echo "  MESMO BINARIO." || { echo "  DIVERGENTE — PARANDO."; exit 7; }

echo ""; echo "=== 4d. Extensoes e Watch no IPA ==="
unzip -l "$IPA" | grep -oE 'Payload/Alma\.App\.Oficial\.app/(PlugIns/[^/]+|Watch/[^/]+)' | sort -u

echo ""; echo "=== 5. VALIDATE ==="
xcrun altool --validate-app -f "$IPA" -t ios --apiKey "$KEY_ID" --apiIssuer "$ISSUER" > /tmp/alma110_validate.log 2>&1
VEXIT=$?; echo "VALIDATE_EXIT:$VEXIT"; tail -12 /tmp/alma110_validate.log
[ "$VEXIT" -eq 0 ] || { echo "VALIDACAO REPROVOU."; exit 4; }
echo ""; echo "=== DISCO DEPOIS ==="; df -H /System/Volumes/Data | tail -1
echo "FIM_110_ARCHIVE — IPA validado em $IPA. NADA foi enviado."
