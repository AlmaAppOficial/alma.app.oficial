#!/bin/bash
# A PROVA — 07/09/2026
#
# O relato foi "travei o telefone e o contador ficou parado". Nenhuma asserção
# com data fabricada prova que isso deixou de acontecer: no Mac, num processo
# vivo, o código com defeito funciona. O que prova é SUSPENDER um processo de
# verdade e olhar os dois lados depois.
#
# SIGSTOP é o que o iOS faz ao app quando a tela bloqueia: o processo para de
# ser escalonado, o RunLoop para, os timers deixam de disparar. Não é uma
# simulação do sintoma — é o mecanismo.
#
# O experimento traz o CONTROLE POSITIVO junto: o mesmo processo roda o código
# ANTIGO (`Timer` decrementando) e o NOVO (`DescansoEmCurso`). Se o antigo NÃO
# congelar, a suspensão não pegou e este script aborta com código 3 em vez de
# dar verde — porque um verde nessas condições seria compatível com "o teste não
# testou nada", que é a armadilha documentada no CLAUDE.md.
#
# Saída: 0 = verde · 1 = VERMELHO (o conserto não segurou) · 3 = experimento inválido
set -u
cd "$HOME/Desktop/alma/alma-ios-descanso-wt" || exit 3

DURACAO=8          # descanso curto para o teste ser rápido
BOLSO=15           # tempo com o "telefone no bolso" — MAIOR que a duração

TMP=$(mktemp -d)
EST="$TMP/estado.txt"

echo "═══ PROVA DE SUSPENSÃO — DESCANSO ENTRE SÉRIES ═══"
echo
echo "── compilando produção + o experimento ──"
# `main.swift` e não o nome original: código de topo só é permitido nesse nome.
cp _scripts/suspensao_descanso.swift "$TMP/main.swift"
if ! xcrun swiftc -O \
      Shared/Corpo/DescansoDoTreino.swift \
      "$TMP/main.swift" -o "$TMP/exp" 2>"$TMP/erros"; then
  echo "✗✗ NÃO COMPILOU — o experimento não rodou. Isto NÃO é vermelho,"
  echo "   é a AUSÊNCIA de experimento."
  grep 'error:' "$TMP/erros" | sed 's/^/   /' | head -20
  rm -rf "$TMP"; exit 3
fi
echo "  ✓ compilou"

echo
echo "── iniciando o descanso de ${DURACAO}s ──"
"$TMP/exp" "$EST" "$DURACAO" > "$TMP/saida.txt" 2>&1 &
PID=$!
trap 'kill -CONT $PID 2>/dev/null; kill -9 $PID 2>/dev/null; rm -rf "$TMP"' EXIT

# Espera o processo ficar de pé.
for _ in $(seq 1 50); do
  grep -q PRONTO "$TMP/saida.txt" 2>/dev/null && break
  sleep 0.1
done
if ! grep -q PRONTO "$TMP/saida.txt" 2>/dev/null; then
  echo "✗✗ o experimento não subiu"; exit 3
fi
sleep 1.2
ANTES=$(cat "$EST")
T_INICIO=$(date +%s)
echo "  antes de suspender: $ANTES"

echo
echo "── SIGSTOP (equivale a travar o telefone) ──"
kill -STOP "$PID" || { echo "✗✗ não consegui suspender"; exit 3; }
echo "  suspenso; esperando ${BOLSO}s (mais que os ${DURACAO}s do descanso)…"
sleep "$BOLSO"

echo "── SIGCONT (equivale a desbloquear) ──"
kill -CONT "$PID" || { echo "✗✗ não consegui retomar"; exit 3; }
sleep 1.5
DEPOIS=$(cat "$EST")
T_FIM=$(date +%s)
DECORRIDO=$((T_FIM - T_INICIO))
echo "  depois de retomar: $DEPOIS"
kill -9 "$PID" 2>/dev/null

CONTADOR=$(sed -n 's/.*contador=\([0-9-]*\).*/\1/p' <<<"$DEPOIS")
RESTANTE=$(sed -n 's/.*restante=\([0-9.]*\).*/\1/p' <<<"$DEPOIS")
ACABOU=$(sed -n 's/.*acabou=\([01]\).*/\1/p'   <<<"$DEPOIS")

echo
echo "── leitura ──"
echo "  tempo real decorrido desde o início do descanso: ${DECORRIDO}s (descanso: ${DURACAO}s)"
echo "  ANTIGO (Timer contando)  → contador = ${CONTADOR}"
echo "  NOVO   (relógio de parede) → restante = ${RESTANTE}s · acabou = ${ACABOU}"

FALHOU=0

echo
echo "── controle positivo: a suspensão PRECISA ter acontecido ──"
if [ "$DECORRIDO" -le "$DURACAO" ]; then
  echo "  ✗✗ o experimento não esperou mais que a duração. INVÁLIDO."
  exit 3
fi
if [ -z "$CONTADOR" ] || [ "$CONTADOR" -le 0 ]; then
  echo "  ✗✗ o código ANTIGO chegou a zero — ou seja, ele NÃO congelou e a"
  echo "     suspensão não pegou. Sem o defeito reproduzido, o verde do lado"
  echo "     novo não significaria nada. EXPERIMENTO INVÁLIDO."
  exit 3
fi
echo "  ✓ o código antigo congelou em ${CONTADOR} (o defeito relatado, reproduzido)"

echo
echo "── o conserto ──"
if [ "$ACABOU" = "1" ]; then
  echo "  ✓ o descanso novo está VENCIDO — o tempo passou com o processo parado"
else
  echo "  ✗ VERMELHO: o descanso novo não venceu (acabou=${ACABOU})"
  FALHOU=1
fi
if [ "$RESTANTE" = "0.000" ]; then
  echo "  ✓ e o que falta é 0.000 — não um resto congelado"
else
  echo "  ✗ VERMELHO: restante=${RESTANTE}, esperado 0.000"
  FALHOU=1
fi

echo
echo "══════════════════════════════════════════════"
if [ "$FALHOU" = "0" ]; then
  echo "  VERDE — o descanso reflete o tempo real decorrido depois de uma"
  echo "  suspensão de verdade, e o código antigo, no mesmo processo e na"
  echo "  mesma suspensão, não refletiu."
else
  echo "  VERMELHO — o conserto não segurou a suspensão."
fi
echo
echo "  O QUE ESTE EXPERIMENTO NÃO PROVA, declarado:"
echo "    · não é o iPhone: SIGSTOP é o mecanismo da suspensão, não o iOS"
echo "      inteiro (não há aqui Modo de Baixo Consumo, nem encerramento do"
echo "      app pelo sistema, nem a notificação chegando);"
echo "    · não passa por nenhuma View: que \`startRest\` grave a data e que"
echo "      \`skipRest\` cancele o aviso é auditoria de simulador;"
echo "    · a notificação local não é agendada aqui — \`UNUserNotificationCenter\`"
echo "      só existe no aparelho."
echo "══════════════════════════════════════════════"
exit $FALHOU
