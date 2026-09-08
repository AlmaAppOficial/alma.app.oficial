#!/bin/bash
# Instala o build do TREINO AO VIVO no iPhone do Assis — 07/09/2026.
#
# ⚠️ ESTE SCRIPT É PARA O ASSIS RODAR. Ele instala um app no aparelho pessoal
# dele, por cima do Alma que ele usa. Nenhum agente roda isto sem o "pode
# instalar" explícito na conversa.
#
# ═══════════════════════════════════════════════════════════════════════════
# O QUE ACONTECE COM OS DADOS — leia antes de apertar
#
# MEDIDO (build de device de 07/09, `codesign -d --entitlements`):
#     application-identifier = J9U729KYR7.com.almaapp.app        (o app)
#     application-identifier = J9U729KYR7.com.almaapp.app.JejumAoVivo (o appex)
#     team-identifier        = J9U729KYR7
#
# O bundle id e o Team ID são os MESMOS da versão da App Store. O contêiner de
# dados do iOS é chaveado pelo bundle id, e a checagem que o sistema faz na
# instalação é de PREFIXO entre a assinatura e o perfil embutido — o caso
# documentado de recusa é Team ID DIFERENTE, que não é o nosso.
#
# Conclusão: **os dados devem ser preservados.** Isto é FUNDAMENTADO, não
# medido no aparelho — não achei declaração da Apple dizendo isso com todas as
# letras, e a única medição de verdade seria instalar. Diferente do Android,
# onde a troca de assinatura OBRIGA a desinstalar: aqui a assinatura muda
# (App Store → Apple Development) mas o par bundle id + Team ID não.
#
# ⚠️ O QUE MUDA DE VERDADE, e isto É medido:
#
#   aps-environment passa de "production" para "development".
#   → As notificações push REAIS (FCM) param de chegar enquanto este build
#     estiver instalado. Os avisos LOCAIS (descanso, jejum) continuam normais,
#     porque não passam por servidor.
#   → Volta ao normal quando ele reinstalar pela App Store.
#
#   O app da App Store é SUBSTITUÍDO. Para voltar: App Store → reinstalar.
#
# ═══════════════════════════════════════════════════════════════════════════
# A SALVAGUARDA, se ele quiser garantia em vez de fundamentação
#
# `devicectl` só copia o contêiner de apps assinados para DESENVOLVIMENTO —
# não dá para tirar cópia do app da App Store antes. Então a rede de segurança
# de verdade é um BACKUP DO APARELHO no Finder (criptografado, para levar
# também o Chaveiro) antes de instalar. É ele quem decide se quer.
#
# DEPOIS de instalado este build, aí sim dá para copiar os dados do treino:
#   xcrun devicectl device copy from --device <UDID> \
#     --domain-type appGroupDataContainer \
#     --domain-identifier group.com.almaapp.shared \
#     --source . --destination ~/Desktop/alma_backup_appgroup
#
set -u
RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
cd "$RAIZ" || exit 1

DERIVED="${DERIVED:-/tmp/alma_device_dd}"

echo "═══ 1. Qual iPhone? ═══"
xcrun devicectl list devices 2>/dev/null || {
  echo "✗ devicectl não respondeu. O iPhone está ligado, destravado e confiando neste Mac?"
  exit 1
}
echo
echo "Copie o UDID da linha do iPhone e rode de novo assim:"
echo "    UDID=<o-udid> bash _scripts/instalar_treino_no_iphone.sh"
echo

if [ -z "${UDID:-}" ]; then
  echo "(sem UDID definido — parei aqui de propósito, para não instalar no aparelho errado)"
  exit 0
fi

echo "═══ 2. Build assinado para device ═══"
/usr/bin/xcodebuild -project Alma.App.Oficial.xcodeproj \
  -scheme "Alma.App.Oficial (iOS)" \
  -destination "generic/platform=iOS" \
  -derivedDataPath "$DERIVED" \
  -allowProvisioningUpdates build || { echo "✗ build falhou"; exit 1; }

APP="$DERIVED/Build/Products/Debug-iphoneos/Alma.App.Oficial.app"
[ -d "$APP" ] || { echo "✗ não achei $APP"; exit 1; }

echo
echo "═══ 3. Conferindo o que vai ser instalado (antes de instalar) ═══"
echo -n "App Group na extensão: "
codesign -d --entitlements - --xml "$APP/PlugIns/AlmaJejumWidgetExtension.appex" 2>/dev/null \
  | plutil -p - | grep -c 'group.com.almaapp.shared'
echo -n "application-identifier: "
codesign -d --entitlements - --xml "$APP" 2>/dev/null | plutil -p - \
  | grep 'application-identifier' | head -1

echo
echo "═══ 4. Instalando ═══"
xcrun devicectl device install app --device "$UDID" "$APP" || { echo "✗ instalação falhou"; exit 1; }

echo
echo "✓ Instalado."
echo
echo "═══ 5. Depois do primeiro toque num botão da tela bloqueada ═══"
echo "Para ler EM QUAL PROCESSO o botão rodou (a medição pendente do §0.4):"
echo
echo "  xcrun devicectl device copy from --device $UDID \\"
echo "    --domain-type appGroupDataContainer \\"
echo "    --domain-identifier group.com.almaapp.shared \\"
echo "    --source Library/Preferences/group.com.almaapp.shared.plist \\"
echo "    --destination /tmp/grupo.plist"
echo "  plutil -p /tmp/grupo.plist | grep treinoAoVivo_processo"
echo
echo "O valor sai como '<processo> · <ação> · <data ISO>'. Copie para o"
echo "cabeçalho de Shared/Corpo/TreinoIntents.swift, no espaço reservado —"
echo "MESMO SE confirmar a documentação da Apple. Afirmação verificada com"
echo "carimbo vale; herdada, não."
