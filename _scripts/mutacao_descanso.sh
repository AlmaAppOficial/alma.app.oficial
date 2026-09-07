#!/bin/bash
# Teste de mutação do descanso entre séries — 07/09/2026
#
# A regra deste projeto: uma asserção só vale se ficar VERMELHA quando a linha
# de produção que ela protege é apagada.
#
# A mutação M0 é a que importa: ela DESFAZ O CONSERTO — devolve a contagem por
# tique no lugar da leitura do relógio. Se a verificação não ficar vermelha nela,
# o conserto não está provado e todo o resto é decoração.
#
# Mutação que NÃO COMPILA não testa nada. `roda()` distingue os dois casos.
# NÃO toca no repositório: cada mutação é aplicada numa CÓPIA em /tmp.
set -u
cd "$HOME/Desktop/alma/alma-ios-descanso-wt" || exit 3

ORIG=$(mktemp -d)
cp Shared/Corpo/DescansoDoTreino.swift "$ORIG/"
cp _scripts/testes_descanso.swift "$ORIG/main.swift"

verdes=0; vermelhas=0; furos=(); naocompilou=(); naoaplicou=()
MUTOK=0

roda() {
  if [ "$MUTOK" != "1" ]; then
    echo "  ⚠ NÃO APLICADA (padrão sumiu do código) — $1"
    naoaplicou+=("$1"); return
  fi
  local T; T=$(mktemp -d)
  cp "$ORIG"/*.swift "$T/"
  cp "$MUT/"*.swift "$T/" 2>/dev/null
  if ! xcrun swiftc -O "$T/DescansoDoTreino.swift" "$T/main.swift" -o "$T/t" 2>/dev/null; then
    echo "  ⚠ NÃO COMPILOU — $1"
    naocompilou+=("$1"); rm -rf "$T"; return
  fi
  if "$T/t" > "$T/saida.txt" 2>&1; then
    echo "  ✗ FURO (passou verde) — $1"
    furos+=("$1"); verdes=$((verdes+1))
  else
    local quais; quais=$(grep -c '✗' "$T/saida.txt")
    echo "  ✓ vermelha ($quais asserções) — $1"
    vermelhas=$((vermelhas+1))
  fi
  rm -rf "$T"
}

mutar() {
  MUT=$(mktemp -d)
  cp "$ORIG/$1" "$MUT/$1"
  if python3 - "$MUT/$1" "$2" "$3" <<'PY'
import sys
p, de, para = sys.argv[1], sys.argv[2], sys.argv[3]
s = open(p, encoding='utf-8').read()
if de not in s:
    print(f'   !! padrão não encontrado em {p}: {de[:60]}')
    sys.exit(9)
open(p, 'w', encoding='utf-8').write(s.replace(de, para, 1))
PY
  then MUTOK=1; else MUTOK=0; fi
}

echo "═══ MUTAÇÃO — DESCANSO ENTRE SÉRIES ═══"
echo
echo "── base (tem de estar verde) ──"
if xcrun swiftc -O "$ORIG/DescansoDoTreino.swift" "$ORIG/main.swift" -o /tmp/desc_base 2>/dev/null \
   && /tmp/desc_base > /dev/null 2>&1; then
  echo "  ✓ base verde"
else
  echo "  ✗✗ A BASE ESTÁ VERMELHA. Nenhuma mutação abaixo significa nada."
  rm -rf "$ORIG"; exit 1
fi

echo
echo "── M0 · O CONSERTO É DESFEITO: o descanso volta a ser CONTADO ──"
#
# `restante` deixa de olhar o relógio e passa a devolver a duração inteira,
# como faz uma variável que ninguém decrementou porque o app estava suspenso.
# Esta é a mutação que reproduz o defeito relatado.
mutar DescansoDoTreino.swift \
  '        let cru = terminaEm.timeIntervalSince(agora)
        return min(duracao, max(0, cru))' \
  '        return duracao'
roda "descanso congelado (o defeito de 07/09, de volta)"

echo
echo "── M0b · o descanso nunca vence ──"
mutar DescansoDoTreino.swift \
  '        restante(agora: agora) <= 0' \
  '        false'
roda "acabou() sempre falso — a volta do bolso não encontra o exercício"

echo
echo "── M1 · a âncora vira o INÍCIO em vez do fim ──"
mutar DescansoDoTreino.swift \
  '        self.terminaEm = comecouEm.addingTimeInterval(max(0, duracao))' \
  '        self.terminaEm = comecouEm'
roda "descanso nasce vencido"

echo
echo "── M2 · o piso em zero cai (relógio adiantado produz negativo) ──"
mutar DescansoDoTreino.swift \
  '        return min(duracao, max(0, cru))' \
  '        return min(duracao, cru)'
roda "restante negativo"

echo
echo "── M3 · o teto na duração cai (relógio atrasado estica o descanso) ──"
mutar DescansoDoTreino.swift \
  '        return min(duracao, max(0, cru))' \
  '        return max(0, cru)'
roda "descanso de 60 s vira descanso de uma hora"

echo
echo "── M4 · o mostrador trunca em vez de arredondar para cima ──"
mutar DescansoDoTreino.swift \
  '        Int(ceil(restante(agora: agora)))' \
  '        Int(restante(agora: agora))'
roda "mostrador pula valores (59 no primeiro quadro, some o 1)"

echo
echo "── M5 · o anel volta a dividir por 60 fixo ──"
mutar DescansoDoTreino.swift \
  '        return restante(agora: agora) / duracao' \
  '        return restante(agora: agora) / 60'
roda "anel desenha errado qualquer descanso que não seja de 60 s"

echo
echo "── M6 · o aviso volta ao prefixo que o interruptor de água apaga ──"
mutar DescansoDoTreino.swift \
  '    public static let idDoAviso = "descanso_fim"' \
  '    public static let idDoAviso = "workout_descanso_fim"'
roda "aviso do descanso cai no dono .corpo e some com o interruptor de água"

echo
echo "── M7 · uma promessa de resultado entra no aviso ──"
mutar DescansoDoTreino.swift \
  '    public static let corpoDoAviso = "Sua próxima série já pode começar."' \
  '    public static let corpoDoAviso = "Bora! Mais uma série e você queima ainda mais."'
roda "promessa de resultado e empurrão no aviso"

echo
echo "══════════════════════════════════════════════"
echo "  $vermelhas vermelhas · ${#furos[@]} furos · ${#naocompilou[@]} não compilaram · ${#naoaplicou[@]} não aplicadas"
if [ ${#furos[@]} -gt 0 ]; then
  echo "  FUROS (asserção cega — a garantia não é garantida):"
  printf '    · %s\n' "${furos[@]}"
fi
if [ ${#naocompilou[@]} -gt 0 ]; then
  echo "  NÃO COMPILARAM (mutação inválida, não prova nem desprova):"
  printf '    · %s\n' "${naocompilou[@]}"
fi
if [ ${#naoaplicou[@]} -gt 0 ]; then
  echo "  NÃO APLICADAS (o padrão sumiu — conserte a mutação, não a asserção):"
  printf '    · %s\n' "${naoaplicou[@]}"
fi
echo
echo "  O QUE ESTE SCRIPT NÃO EXECUTA, declarado:"
echo "    · a suspensão de verdade — é o \`suspensao_descanso.sh\`;"
echo "    · nenhuma View, nenhum UNUserNotificationCenter."
echo "══════════════════════════════════════════════"
rm -rf "$ORIG"
[ ${#furos[@]} -eq 0 ] || exit 1
