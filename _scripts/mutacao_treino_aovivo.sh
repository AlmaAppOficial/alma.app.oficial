#!/bin/bash
# Teste de mutação do treino na tela bloqueada — 07/09/2026.
#
# A regra deste projeto: uma asserção só vale se ficar VERMELHA quando a linha
# de produção que ela protege é apagada. Este script apaga, uma de cada vez, e
# exige vermelho. Mutação que NÃO COMPILA não prova nada — `roda()` separa.
#
# NÃO toca no repositório: cada mutação roda numa CÓPIA em /tmp.
set -u
cd "$(dirname "$0")/.." || exit 3

ORIG=$(mktemp -d)
cp Shared/Corpo/Exercicio.swift Shared/Corpo/DescansoDoTreino.swift \
   Shared/Corpo/TreinoEmCurso.swift Shared/Corpo/TreinoStore.swift \
   Shared/Corpo/TreinoAoVivo.swift "$ORIG/"
cp _scripts/testes_treino_aovivo.swift "$ORIG/main.swift"

vermelhas=0; furos=(); naocompilou=(); naoaplicou=()
MUTOK=0

roda() {          # $1 = descrição
  if [ "$MUTOK" != "1" ]; then
    echo "  ⚠ NÃO APLICADA (padrão sumiu do código) — $1"
    naoaplicou+=("$1"); return
  fi
  local T; T=$(mktemp -d)
  cp "$ORIG"/*.swift "$T/"
  cp "$MUT/"*.swift "$T/" 2>/dev/null
  if ! xcrun swiftc -O "$T/Exercicio.swift" "$T/DescansoDoTreino.swift" \
        "$T/TreinoEmCurso.swift" "$T/TreinoStore.swift" "$T/TreinoAoVivo.swift" "$T/main.swift" -o "$T/t" > "$T/erros" 2>&1; then
    echo "  ⚠ NÃO COMPILOU — $1"
    naocompilou+=("$1"); rm -rf "$T"; return
  fi
  if "$T/t" > "$T/saida.txt" 2>&1; then
    echo "  ✗ FURO (passou verde) — $1"
    furos+=("$1")
  else
    echo "  ✓ vermelha ($(grep -c '✗' "$T/saida.txt") asserções) — $1"
    vermelhas=$((vermelhas+1))
  fi
  rm -rf "$T"
}

mutar() {         # $1 = arquivo · $2 = de · $3 = para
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

echo "═══ MUTAÇÃO — TREINO NA TELA BLOQUEADA ═══"
echo
echo "── base (tem de estar verde) ──"
if xcrun swiftc -O "$ORIG"/Exercicio.swift "$ORIG"/DescansoDoTreino.swift \
     "$ORIG"/TreinoEmCurso.swift "$ORIG"/TreinoStore.swift "$ORIG"/TreinoAoVivo.swift "$ORIG"/main.swift -o /tmp/aovivo_base 2>/dev/null \
   && /tmp/aovivo_base > /dev/null 2>&1; then
  echo "  ✓ base verde"
else
  echo "  ✗✗ A BASE ESTÁ VERMELHA. Nenhuma mutação abaixo significa nada."
  exit 1
fi

echo
echo "── A-M1 · o aviso volta a agendar a CONSTANTE em vez do que sobrou ──"
#
# É o defeito que a A3 existe para pegar, e o mais plausível de alguém
# reintroduzir "simplificando": a sessão restaurada no meio do descanso passaria
# a ganhar 60 s novos, esticando o descanso além do que a tela mostra.
mutar DescansoDoTreino.swift \
  '    return .agendar(daquiA: restante)' \
  '    return .agendar(daquiA: RegrasDeDescanso.duracaoPadrao)'
roda "aviso agendado com a duração padrão, não com o restante"

echo
echo "── A-M2 · o descanso vencido volta a agendar (aviso de 0 s) ──"
mutar DescansoDoTreino.swift \
  '    guard restante > 0 else { return .cancelar }' \
  '    _ = restante'
roda "descanso vencido agenda em vez de cancelar"

echo
echo "── A-M3 · sem descanso deixa de cancelar (aviso órfão sobrevive) ──"
#
# Sem o cancelamento, quem pula o descanso recebe "Descanso terminado" no meio
# da série seguinte — o defeito que o `idDoAviso` com dono próprio já evitou
# uma vez pelo lado da GradeDeLembretes.
mutar DescansoDoTreino.swift \
  '    guard let descanso else { return .cancelar }' \
  '    guard let descanso else { return .agendar(daquiA: 60) }'
roda "ausência de descanso não cancela o aviso pendente"

echo
echo "── S-M1 · a identidade da sessão volta a ser FABRICADA por acesso ──"
#
# A linha exata que saiu da View em 07/09 (`UUID(uuidString:) ?? UUID()`),
# recolocada dentro do derivador. A S2 tem de acusar.
mutar TreinoEmCurso.swift \
  '        if let u = UUID(uuidString: texto) { return u }' \
  '        if let u = UUID(uuidString: texto) { return u }
        if true { return UUID() }'
roda "uuidEstavel devolve identidade nova a cada chamada"

echo
echo "── S-M2 · o derivador colapsa tudo numa constante ──"
#
# Estabilidade sozinha é satisfeita por "devolver sempre o mesmo UUID". Sem a
# S3, a S2 aceitaria essa implementação — e todas as sessões da pessoa
# passariam a compartilhar um grupo só.
#
# ⚠️ A PRIMEIRA VERSÃO DESTA MUTAÇÃO DEU FURO, E O FURO ERA DELA (07/09).
# Ela inseria `_ = texto` dentro do laço — uma linha que não faz nada, com o
# laço continuando a ler `texto` logo abaixo. Resultado: base intocada, verde,
# e a S3 acusada de cega sem ter culpa nenhuma. É o caso que o `naoaplicou` do
# `mutacao_jejum.sh` documenta por outro caminho: mutação que não ataca a
# garantia não prova nem desprova, e contá-la como furo é pior que inútil.
# A versão abaixo troca a FONTE dos bytes por uma constante — aí sim o texto
# deixa de importar.
mutar TreinoEmCurso.swift \
  '            for b in texto.utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }' \
  '            for b in "constante".utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }'
roda "identidade derivada ignora o texto (todas as sessões colidem)"

echo
echo "── R-M1 · ☠️ A GUARDA DO MARCADOR SOME (o toque duplo volta) ──"
#
# É A MUTAÇÃO MAIS IMPORTANTE DESTE ARQUIVO. Sem a guarda do relógio de edição,
# dois toques com o mesmo marcador aplicam duas vezes: a pessoa toca uma vez em
# "concluir série" e o treino avança duas. A R3 e a I2 têm de acusar.
#
# Se esta mutação passar VERDE, a família R é decorativa e o resultado inteiro
# desta sessão é descartado — foi a condição que o Assis pôs por escrito.
mutar TreinoEmCurso.swift \
  '    guard m.relogio == atual.relogioDeEdicao else { return .jaAplicado }' \
  '    _ = m.relogio'
roda "aplicar ignora o marcador e aplica sempre"

echo
echo "── R-M2 · o relógio de edição para de incrementar ──"
#
# Mais sutil que a R-M1 e com o mesmo efeito final: o contador nunca anda, então
# o marcador da tela bate para sempre e todo comando repetido é aceito.
mutar TreinoEmCurso.swift \
  '    novo.relogioDeEdicao = atual.relogioDeEdicao + 1' \
  '    novo.relogioDeEdicao = atual.relogioDeEdicao'
roda "relogioDeEdicao não incrementa"

echo
echo "── R-M3 · a sessão errada passa a ser aceita (atividade órfã) ──"
mutar TreinoEmCurso.swift \
  '    guard m.sessaoId == atual.sessaoId else { return .sessaoErrada }' \
  '    _ = m.sessaoId'
roda "botão de um treino de ontem aplica no treino de hoje"

echo
echo "── E-M1 · a janela de confirmação some (UM toque encerra) ──"
#
# O defeito que a confirmação existe para evitar: a pessoa encosta uma vez no
# botão e perde o treino. A E7 tem de acusar.
mutar TreinoEmCurso.swift \
  '        guard atual.pedidoDeEncerrarAtivo(agora: agora) else { return .pedidoExpirado }' \
  '        _ = atual.pedidoDeEncerrarAtivo(agora: agora)'
roda "confirmar encerrar não checa a janela de 5 s"

echo
echo "── E-M2 · a janela nunca expira ──"
#
# Ataca a mesma garantia por dentro: a guarda continua lá, mas responde sempre
# "armado". Um widget parado de meia hora encerraria o treino.
mutar TreinoEmCurso.swift \
  '        return dt >= 0 && dt <= Int64(Self.segundosParaConfirmarEncerrar) * 1000' \
  '        return dt >= 0'
roda "pedido de encerrar fica armado para sempre"

echo
echo "── E-M3 · concluir série deixa de desarmar o pedido ──"
mutar TreinoEmCurso.swift \
  '    if case .pedirEncerrar = comando {} else { novo.confirmandoEncerrarDesde = nil }' \
  '    if case .pedirEncerrar = comando {}'
roda "gatilho de encerrar continua armado depois de concluir série"

echo
echo "── V-M1 · um campo novo vira OBRIGATÓRIO na leitura ──"
#
# A mutação de compatibilidade do desenho (§4.1, \"mutação C\"). Trocar um
# `decodeIfPresent ?? padrão` por `decode` faz a sessão gravada ANTES de 07/09
# lançar na decodificação — e a sessão da pessoa some sem erro e sem log, que é
# o modo de falha documentado em Models.swift para customWorkouts.
mutar TreinoEmCurso.swift \
  '        self.relogioDeEdicao = max(0, try c.decodeIfPresent(Int.self, forKey: .relogioDeEdicao) ?? 0)' \
  '        self.relogioDeEdicao = max(0, try c.decode(Int.self, forKey: .relogioDeEdicao))'
roda "campo novo obrigatório apaga a sessão da versão anterior"

echo
echo "── V-M2 · o decodificador aceita sessão sem identidade ──"
#
# Ataca o CONTROLE POSITIVO (V7). Se ele não acusar, as asserções V1–V6 podem
# estar aprovando qualquer coisa.
mutar TreinoEmCurso.swift \
  '        guard !sessaoId.isEmpty else {' \
  '        guard false else {'
roda "controle positivo cego: sessão sem sessaoId passaria"

echo
echo "── G-M1 · ☠️ A MIGRAÇÃO APAGA A ORIGEM ANTES DE CONFERIR ──"
#
# É a mutação mais perigosa deste arquivo, porque o código mutado PARECE certo
# e funciona no caminho feliz: só quem lê com atenção nota que virou um MOVER
# em vez de um COPIAR-CONFERIR-APAGAR. Quando a escrita no grupo falha — que é
# exatamente o cenário do entitlement faltando — a sessão da pessoa some.
# A G6 tem de acusar.
mutar TreinoStore.swift \
  '        destino.set(bytes, forKey: Chave.emCurso)' \
  '        destino.set(bytes, forKey: Chave.emCurso)
        origem.removeObject(forKey: Chave.emCurso)'
roda "migração apaga a origem antes de verificar (perde a sessão)"

echo
echo "── G-M2 · a verificação compara a cópia consigo mesma ──"
#
# O teste que passa sempre. Em vez de RELER do destino, confere `bytes` contra
# `bytes` — verdadeiro por construção, mesmo com o destino sem gravar nada.
mutar TreinoStore.swift \
  '        guard let devolta = destino.data(forKey: Chave.emCurso),' \
  '        guard let devolta = Optional(bytes),'
roda "verificação relê a própria cópia em vez do destino"

echo
echo "── G-M3 · sem acesso ao grupo, a migração segue em frente ──"
#
# `.standard` viraria o destino e a origem seria apagada por cima de si mesma.
mutar TreinoStore.swift \
  '        guard let destino else { return .semAcessoAoGrupo }' \
  '        let destino = destino ?? origem'
roda "grupo inacessível não interrompe a migração"

echo
echo "── G-M4 · o grupo passa a ser sobrescrito pela sessão antiga ──"
#
# Uma sessão em curso no grupo seria substituída pela de `.standard`, que é
# mais velha por definição: a pessoa perderia o progresso do treino de agora.
mutar TreinoStore.swift \
  '        if let noGrupo = destino.data(forKey: Chave.emCurso), decodificar(noGrupo) != nil {' \
  '        if false {'
roda "sessão do grupo sobrescrita pela antiga de .standard"

echo
echo "── H-M1 · ☠️ `executar` grava mesmo quando o comando foi RECUSADO ──"
#
# Transformaria o `.jaAplicado` num caminho de escrita disfarçado: o toque
# duplo voltaria a mexer no disco. A H7 tem de acusar.
#
# ⚠️ A PRIMEIRA VERSÃO DESTA MUTAÇÃO DEU FURO, E O FURO ERA DELA (07/09).
# Ela regravava `noDisco` — o MESMO valor que já estava no disco. Bytes
# idênticos, H7 verde, e a asserção acusada de cega sem culpa. É a segunda vez
# nesta sessão (a outra foi a S-M2 com `_ = texto`), e a lição é a mesma:
# **mutação que não muda o resultado observável não prova nada**. A versão
# abaixo apaga a sessão no ramo recusado — um deslize plausível (escrever
# `removeObject` no `case` errado) e desta vez destrutivo.
mutar TreinoStore.swift \
  '        case .jaAplicado, .pedidoExpirado, .sessaoErrada, .semSessao:
            break   // NÃO grava nada. É o ponto inteiro.' \
  '        case .jaAplicado, .pedidoExpirado, .sessaoErrada, .semSessao:
            disco.removeObject(forKey: Chave.emCurso)'
roda "executar apaga a sessão quando o comando é recusado"

echo
echo "── H-M2 · ☠️ `executar` deixa de LER DO DISCO ──"
#
# É a mutação que prova por que a leitura existe. Sem ela o comando seria
# aplicado sobre o nada (ou, no app, sobre uma cópia em memória), o marcador
# perderia o sentido e o caso feio do §3.5 voltaria inteiro.
mutar TreinoStore.swift \
  '        let noDisco = ler(de: disco)' \
  '        let noDisco: TreinoEmCurso? = nil'
roda "executar aplica sem ler o disco"

echo
echo "── H-M3 · encerrar confirmado não apaga a sessão do disco ──"
#
# A sessão ficaria órfã no App Group e o app reabriria num treino que a pessoa
# encerrou de propósito, com dois toques.
mutar TreinoStore.swift \
  '            disco.removeObject(forKey: Chave.emCurso)' \
  '            break'
roda "encerrado não apaga a sessão do disco"

echo
echo "── H-M4 · a releitura do app volta a REGRAVAR o disco ──"
#
# Escrita gratuita competindo com o outro processo exatamente no ponto em que
# a corrida entre os dois é o que estamos evitando.
#
# ⚠️ Esta mutação já ficou "NÃO APLICADA" uma vez (07/09), quando o `didSet`
# ganhou o bloco `#if canImport(ActivityKit)` e deixou de ser de uma linha. O
# script acusou em vez de contar furo — que é o comportamento certo e a razão
# de o `naoaplicou` existir. Ao mexer no `didSet`, confira este padrão.
mutar TreinoStore.swift \
  '            if !recarregando { persistirEmCurso() }' \
  '            persistirEmCurso()'
roda "recarregarDoDisco regrava o que acabou de ler"

echo
echo "── W-M1 · ☠️ a tela bloqueada publica a fase CRUA ──"
#
# Sem `sincronizado`, um descanso que venceu com o telefone no bolso continua
# aparecendo como "descansando" na tela bloqueada — para sempre, porque
# ninguém escreve o fim do descanso (é derivado de propósito). A W3 acusa.
mutar TreinoAoVivo.swift \
  '    let efetiva = sessao.sincronizado(agora: agoraMs)' \
  '    let efetiva = sessao'
roda "publica a fase crua em vez da derivada do relógio"

echo
echo "── W-M2 · o pedido de encerrar VENCIDO passa a ser publicado ──"
#
# A tela bloqueada mostraria "Encerrar?" armado num pedido que o `aplicar`
# recusaria. A tela mentindo sobre o que o toque faz. A W11 acusa.
mutar TreinoAoVivo.swift \
  '    let confirmarAte: Date? = efetiva.pedidoDeEncerrarAtivo(agora: agoraMs)' \
  '    let confirmarAte: Date? = (efetiva.confirmandoEncerrarDesde != nil)'
roda "pedido de encerrar vencido publicado como armado"

echo
echo "── W-M3 · o treino concluído continua na tela ──"
#
# Atividade órfã na tela de alguém — o defeito que o `.immediate` do jejum
# existe para evitar, aparecendo por outro caminho.
mutar TreinoAoVivo.swift \
  '    guard efetiva.fase != .concluida, let exercicio = efetiva.exercicioAtual else { return nil }' \
  '    guard let exercicio = efetiva.exercicioAtual else { return nil }'
roda "treino concluído não sai da tela bloqueada"

echo
echo "── W-M4 · o marcador publicado congela ──"
#
# Com o relógio publicado sempre em 0, o botão passaria a afirmar um estado que
# a pessoa não viu, e a proteção contra toque duplo iria junto.
mutar TreinoAoVivo.swift \
  '        relogio: efetiva.relogioDeEdicao,' \
  '        relogio: 0,'
roda "marcador publicado com relógio fixo"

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
echo "    · nenhuma View — que a View CHAME planoDeAviso nos ganchos certos"
echo "      continua sem cobertura, e é auditoria de simulador;"
echo "    · UNUserNotificationCenter e ActivityKit não existem no Mac;"
echo "    · nenhum botão de tela bloqueada foi tocado."
echo "══════════════════════════════════════════════"
rm -rf "$ORIG"
[ ${#furos[@]} -eq 0 ] || exit 1
