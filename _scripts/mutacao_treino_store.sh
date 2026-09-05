#!/bin/bash
# Mutação do TreinoStore iOS (Regra 1 do CLAUDE.md): apaga a linha de produção
# que cada família de asserção protege, roda, exige VERMELHO, restaura.
# Uso: _scripts/mutacao_treino_store.sh [pasta_de_saida]
set -u
cd "$(dirname "$0")/.." || exit 3
OUT="${1:-_validacao_20260905_treino}"; mkdir -p "$OUT"
STORE="Shared/Corpo/TreinoStore.swift"
DOM="Shared/Corpo/TreinoEmCurso.swift"
cp "$STORE" /tmp/TreinoStore.swift.orig; cp "$DOM" /tmp/TreinoEmCurso.swift.orig
RESUMO="$OUT/20_resumo_mutacao_ios.txt"; : > "$RESUMO"

roda() { # $1 rótulo, $2 arquivo
  _scripts/rodar_testes_treino_store.sh > "$OUT/$2" 2>&1
  local cod=$?
  local linha; linha=$(grep -E '^passou:' "$OUT/$2" || echo "NÃO COMPILOU (exit $cod)")
  echo "$1 → exit $cod · $linha" | tee -a "$RESUMO"
}

roda "LINHA DE BASE (tem de ser exit 0)" "21_mutacao_ios_linha_de_base.txt"

# M1 — não grava no disco
sed -i '' 's|        store.set(d, forKey: Chave.emCurso)|        /* M1 */|' "$STORE"
roda "M1 persistirEmCurso sem store.set (tem de REPROVAR)" "22_mutacao_ios_M1_sem_gravar.txt"
cp /tmp/TreinoStore.swift.orig "$STORE"

# M2 — campo novo vira obrigatório na leitura
sed -i '' 's|self.seriesAnotadas = try c.decodeIfPresent(Int.self, forKey: .seriesAnotadas) ?? 0|self.seriesAnotadas = try c.decode(Int.self, forKey: .seriesAnotadas)|' "$DOM"
roda "M2 seriesAnotadas obrigatório na leitura (tem de REPROVAR)" "23_mutacao_ios_M2_campo_obrigatorio.txt"
cp /tmp/TreinoEmCurso.swift.orig "$DOM"

# M3 — descanso vencido não volta a exercitar
sed -i '' 's|        if segundosDeDescansoRestantes(agora: agora) <= 0 { return pulandoDescanso() }|        /* M3 */|' "$DOM"
roda "M3 descanso vencido não vira exercitando (tem de REPROVAR)" "24_mutacao_ios_M3_descanso_eterno.txt"
cp /tmp/TreinoEmCurso.swift.orig "$DOM"

# M4 — pular passa a contar como feito
sed -i '' 's|    public func pulandoExercicio() -> TreinoEmCurso { avancando(concluiu: false) }|    public func pulandoExercicio() -> TreinoEmCurso { avancando(concluiu: true) }|' "$DOM"
roda "M4 pular conta como feito (tem de REPROVAR)" "25_mutacao_ios_M4_pular_conta.txt"
cp /tmp/TreinoEmCurso.swift.orig "$DOM"

# M5 — datas voltam ao padrão do JSONEncoder (segundos desde 2001) → paridade quebra
sed -i '' 's|    public var comecouEm: Int64$|    public var comecouEm: Int64 { get { _c } set { _c = newValue } }; private var _c: Int64 = 0|' "$DOM"
roda "M5 (sanidade) comecouEm deixa de ser campo codificado (tem de REPROVAR ou não compilar)" "26_mutacao_ios_M5_sem_comecouEm.txt"
cp /tmp/TreinoEmCurso.swift.orig "$DOM"

roda "RESTAURADO (tem de ser exit 0)" "27_mutacao_ios_restaurado.txt"
diff -q /tmp/TreinoStore.swift.orig "$STORE" && diff -q /tmp/TreinoEmCurso.swift.orig "$DOM" && echo "fontes restaurados: iguais ao original" | tee -a "$RESUMO"
