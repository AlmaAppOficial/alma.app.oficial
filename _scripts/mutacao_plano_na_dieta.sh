#!/bin/bash
# mutacao_plano_na_dieta.sh — Regra 1 do CLAUDE.md aplicada ao plano na Dieta.
#
# Seis mutações, cada uma apagando uma linha de produção que uma asserção diz
# proteger. Uma asserção que continuar verde sem a linha é cega e não conta.
#
#   M1 · `Meal` ganha um campo NÃO-OPCIONAL (o decoder passa a exigi-lo).
#        É o código que se escreveria sem conhecer a armadilha do
#        `Models.swift` (`try?`), e o que apagaria o diário de todo mundo em
#        silêncio. É a restrição central deste trabalho. P1/P1b têm de cair.
#
#   M2 · `aplicar` deixa de preservar o que foi comido e passa a devolver só o
#        plano — que é exatamente o que o `applyPlan` fazia antes de 06/09.
#        P7/P7b/P11 têm de cair; P7c (canário) tem de continuar VERDE, porque
#        ele mede o comparador, não a regra.
#
#   M3 · `desfazer` apaga também a refeição do plano que a pessoa COMEU.
#        É o `undoAppliedPlan` antigo. P13/P13b têm de cair.
#
#   M4 · `metaDoPlano` volta a ser só `max(kcal, min)`, sem teto — o código que
#        estava no `applyPlan`. P17c tem de cair. (Regra 1.1: o valor de teste
#        é 99_999 contra teto 6000, distantes de propósito.)
#
#   M5 · os macros deixam de ser quinhão das kcal e viram divisão por quatro.
#        P5b tem de cair.
#
#   M6 · `idDaRefeicao` devolve um UUID novo a cada chamada. Reaplicar passaria
#        a MULTIPLICAR as refeições em vez de substituí-las, e a Dieta teria
#        dois itens com o mesmo conteúdo. P3c/P9/P11 têm de cair.
#
# Uso: ./_scripts/mutacao_plano_na_dieta.sh

set -uo pipefail
cd "$(dirname "$0")/.." || exit 1

ALVO="Shared/Corpo/PlanoNaDieta.swift"
ALVO_MEAL="Shared/Corpo/Refeicao.swift"
EVID="_validacao_20260906_plano_dieta"
mkdir -p "$EVID"

BKP="/tmp/PlanoNaDieta.original.$$"
BKP_MEAL="/tmp/Refeicao.original.$$"
cp "$ALVO" "$BKP"
cp "$ALVO_MEAL" "$BKP_MEAL"
restaurar() { cp "$BKP" "$ALVO"; cp "$BKP_MEAL" "$ALVO_MEAL"; }
trap restaurar EXIT

verde=0; vermelho=0

roda() {
  local saida
  saida="$(/usr/bin/xcrun swiftc -O Shared/Corpo/UnidadeDeMedida.swift \
            "$ALVO_MEAL" "$ALVO" _scripts/testes_plano_na_dieta.swift \
            -o /tmp/testes_plano_mut 2>&1)"
  # Mutação que não compila não testa nada — lição do `mutacao_texto.sh`, onde
  # um build silenciosamente quebrado fez o script acusar de cegas asserções
  # que estavam perfeitas.
  if [ -n "$saida" ] && echo "$saida" | grep -q 'error:'; then
    echo "BUILD_SWIFT_FALHOU"
    echo "$saida" | grep 'error:' | head -3
    return 3
  fi
  /tmp/testes_plano_mut 2>&1
}

echo "═════ 0 · LINHA DE BASE ═════"
BASE="$(roda)"; RC=$?
echo "$BASE" | tee "$EVID/10_base_plano.txt" | tail -2
if [ $RC -eq 0 ]; then echo "  → BASE VERDE"; verde=$((verde+1))
else echo "  → ✗✗ BASE JÁ VERMELHA — nada a mutar"; exit 2; fi

# espera_vermelho <arquivo> <descrição> [--verde ID]... <IDs que têm de cair>
espera_vermelho() {
  local ev="$1"; shift
  local desc="$1"; shift
  local devem_ficar_verdes=()
  while [ "${1:-}" = "--verde" ]; do shift; devem_ficar_verdes+=("$1"); shift; done
  local saida rc
  saida="$(roda)"; rc=$?
  echo "$saida" > "$EVID/${ev}"
  if echo "$saida" | grep -q 'BUILD_SWIFT_FALHOU'; then
    echo "  → ✗✗ MUTAÇÃO INVÁLIDA — não compila, então não testou nada:"
    echo "$saida" | grep 'error:' | head -3 | sed 's/^/      /'
    vermelho=$((vermelho+1)); restaurar; return
  fi
  local faltou=""
  for a in "$@"; do echo "$saida" | grep -q "✗ $a " || faltou="$faltou $a"; done
  local canario_cego=""
  for a in "${devem_ficar_verdes[@]:-}"; do
    [ -z "$a" ] && continue
    echo "$saida" | grep -q "✓ $a " || canario_cego="$canario_cego $a"
  done
  if [ -z "$faltou" ] && [ -z "$canario_cego" ]; then
    echo "  → ✓ VERMELHO como exigido ($desc)"
    for a in "$@"; do echo "$saida" | grep -m1 "✗ $a " | sed 's/^/      /'; done
    verde=$((verde+1))
  else
    [ -n "$faltou" ] && echo "  → ✗✗ NÃO REPROVOU — asserção cega. Faltou:$faltou"
    [ -n "$canario_cego" ] && echo "  → ✗✗ CANÁRIO CAIU JUNTO (devia ficar verde):$canario_cego"
    vermelho=$((vermelho+1))
  fi
  restaurar
}

echo
echo '═════ M1 · Meal ganha campo NÃO-OPCIONAL (a armadilha do disco) ═════'
/usr/bin/python3 - "$ALVO_MEAL" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
alvo = '    public var componentes: [ComponenteDaRefeicao]?\n'
assert alvo in t, 'M1 nao achou a propriedade componentes'
# Campo novo obrigatório + decoder que o exige: o estrago inteiro, num caminho
# que compila (o tipo de `componentes` fica como estava, para o harness seguir
# compilando — ver a nota de método em `mutacao_refeicao.sh`).
injecao = alvo + '''    // [MUTAÇÃO M1] campo novo obrigatório — o que NÃO se fez.
    public var doPlano: Bool = false
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        id = try c.decodeIfPresent(UUID.self, forKey: .id) ?? UUID()
        type = try c.decode(MealType.self, forKey: .type)
        name = try c.decode(String.self, forKey: .name)
        kcal = try c.decode(Int.self, forKey: .kcal)
        protein = try c.decode(Int.self, forKey: .protein)
        carbs = try c.decode(Int.self, forKey: .carbs)
        fat = try c.decode(Int.self, forKey: .fat)
        done = try c.decode(Bool.self, forKey: .done)
        componentes = try c.decodeIfPresent([ComponenteDaRefeicao].self, forKey: .componentes)
        doPlano = try c.decode(Bool.self, forKey: .doPlano)
    }
    private enum CodingKeys: String, CodingKey {
        case id, type, name, kcal, protein, carbs, fat, done, componentes, doPlano
    }
'''
open(p, 'w', encoding='utf-8').write(t.replace(alvo, injecao, 1))
print('  mutação M1 aplicada')
PY
espera_vermelho "11_mutacao_m1_campo_novo.txt" "o diário antigo some" "P1" "P1b"

echo
echo '═════ M2 · aplicar deixa de preservar o que foi comido ═════'
/usr/bin/python3 - "$ALVO" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
alvo = """        let fatos = diario.filter { $0.done }
        let idsOcupados = Set(fatos.map { $0.id })
        return fatos + doPlano.filter { !idsOcupados.contains($0.id) }"""
assert alvo in t, 'M2 nao achou o corpo de aplicar'
novo = """        // [MUTAÇÃO M2] o applyPlan de antes de 06/09: o plano vira o diário.
        _ = diario
        return doPlano"""
open(p, 'w', encoding='utf-8').write(t.replace(alvo, novo, 1))
print('  mutação M2 aplicada')
PY
espera_vermelho "12_mutacao_m2_apaga_o_comido.txt" "o comido de hoje é apagado" \
  --verde "P7c" "P7" "P7b" "P11"

echo
echo '═════ M3 · desfazer apaga também o que foi comido do plano ═════'
/usr/bin/python3 - "$ALVO" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
alvo = """            if !ehDoPlano(m) { return m }
            guard m.done else { return nil }"""
assert alvo in t, 'M3 nao achou o guard do desfazer'
novo = """            if !ehDoPlano(m) { return m }
            // [MUTAÇÃO M3] o undoAppliedPlan de antes: some com tudo do plano.
            return nil"""
open(p, 'w', encoding='utf-8').write(t.replace(alvo, novo, 1))
print('  mutação M3 aplicada')
PY
espera_vermelho "13_mutacao_m3_desfazer_apaga.txt" "desfazer apaga o almoço" "P13" "P13b"

echo
echo '═════ M4 · metaDoPlano perde o teto (volta ao max sozinho) ═════'
/usr/bin/python3 - "$ALVO" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
alvo = "        min(max(plano.kcalDiarias, minKcal), maxKcal)"
assert alvo in t, 'M4 nao achou o clamp'
novo = "        max(plano.kcalDiarias, minKcal)   // [MUTAÇÃO M4] sem teto"
open(p, 'w', encoding='utf-8').write(t.replace(alvo, novo, 1))
print('  mutação M4 aplicada')
PY
espera_vermelho "14_mutacao_m4_meta_sem_teto.txt" "meta absurda passa" "P17c"

echo
echo '═════ M5 · macro deixa de ser quinhão e vira divisão por quatro ═════'
/usr/bin/python3 - "$ALVO" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
alvo = """            let quinhao = plano.kcalDiarias > 0
                ? Double(r.kcal) / Double(plano.kcalDiarias)
                : 0"""
assert alvo in t, 'M5 nao achou o quinhao'
novo = """            // [MUTAÇÃO M5] divisão igual, ignorando as kcal da refeição.
            let quinhao = refeicoes.isEmpty ? 0 : 1.0 / Double(refeicoes.count)"""
open(p, 'w', encoding='utf-8').write(t.replace(alvo, novo, 1))
print('  mutação M5 aplicada')
PY
espera_vermelho "15_mutacao_m5_macro_sem_quinhao.txt" "macro errado por refeição" "P5b"

echo
echo '═════ M6 · idDaRefeicao deixa de ser estável ═════'
/usr/bin/python3 - "$ALVO" <<'PY'
import sys
p = sys.argv[1]
t = open(p, encoding='utf-8').read()
i = t.index('    public static func idDaRefeicao(')
j = t.index('\n    }\n', i) + len('\n    }\n')
novo = """    public static func idDaRefeicao(_ tipo: MealType) -> UUID {
        // [MUTAÇÃO M6] id novo a cada chamada — reaplicar multiplicaria.
        _ = tipo
        return UUID()
    }
"""
open(p, 'w', encoding='utf-8').write(t[:i] + novo + t[j:])
print('  mutação M6 aplicada')
PY
espera_vermelho "16_mutacao_m6_id_instavel.txt" "reaplicar duplica em vez de substituir" \
  "P3c" "P9" "P11"

echo
echo "═════ FECHO ═════"
restaurar
FIM="$(roda)"; RC=$?
echo "$FIM" | tee "$EVID/17_fecho.txt" | tail -2
if [ $RC -eq 0 ]; then echo "  → ✓ verde de novo"; verde=$((verde+1))
else echo "  → ✗✗ vermelho após restaurar"; vermelho=$((vermelho+1)); fi
if diff -q "$BKP" "$ALVO" >/dev/null && diff -q "$BKP_MEAL" "$ALVO_MEAL" >/dev/null; then
  echo "  → ✓ arquivos idênticos aos originais"; verde=$((verde+1))
else
  echo "  → ✗✗ RESÍDUO DE MUTAÇÃO"; vermelho=$((vermelho+1))
fi

echo
echo "═════ RESUMO: $verde etapa(s) como esperado · $vermelho problema(s) ═════"
[ $vermelho -eq 0 ] || exit 1
