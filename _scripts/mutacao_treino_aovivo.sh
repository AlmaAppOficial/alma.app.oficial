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
   Shared/Corpo/RegistroDeSeries.swift Shared/Corpo/PadraoDoExercicio.swift Shared/Corpo/TreinoEmCurso.swift Shared/Corpo/TreinoStore.swift \
   Shared/Corpo/TreinoAoVivo.swift Shared/Corpo/ConclusaoDoTreino.swift "$ORIG/"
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
        "$T/RegistroDeSeries.swift" "$T/PadraoDoExercicio.swift" "$T/TreinoEmCurso.swift" "$T/TreinoStore.swift" "$T/TreinoAoVivo.swift" "$T/ConclusaoDoTreino.swift" "$T/main.swift" -o "$T/t" > "$T/erros" 2>&1; then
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
     "$ORIG"/RegistroDeSeries.swift "$ORIG"/PadraoDoExercicio.swift "$ORIG"/TreinoEmCurso.swift "$ORIG"/TreinoStore.swift "$ORIG"/TreinoAoVivo.swift "$ORIG"/ConclusaoDoTreino.swift "$ORIG"/main.swift -o /tmp/aovivo_base 2>/dev/null \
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
echo '── H-M1 · ☠️ `executar` grava mesmo quando o comando foi RECUSADO ──'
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
# ⚠️ ASPAS SIMPLES NOS DOIS RÓTULOS ACIMA E ABAIXO, DE PROPÓSITO.
# Crase dentro de `echo "..."` é SUBSTITUIÇÃO DE COMANDO: o shell executava
# `executar` e o log ficava com "executar: command not found" e o rótulo
# mutilado ("── H-M2 · ☠️  deixa de LER DO DISCO ──"). Achado em 08/09 lendo o
# próprio log. Não afetava nenhum resultado de mutação — mas um script de
# prova que imprime lixo é um script de prova em que se confia menos.
echo '── H-M2 · ☠️ `executar` deixa de LER DO DISCO ──'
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
echo "── W-M3 · APOSENTADA em 08/09 — a garantia que ela atacava foi revertida ──"
#
# Esta mutação apagava o `guard efetiva.fase != .concluida` e exigia que a W2
# acusasse "treino concluído continua na tela". Em 08/09 a decisão MUDOU: o
# Assis achou, testando no aparelho, que sumir na hora deixava quem concluía
# pela tela bloqueada sem retorno nenhum. Agora o card VIRA o resumo e some
# por `dismissalPolicy` depois de 8 s.
#
# A mutação ficou "NÃO APLICADA" na primeira execução depois da mudança — o
# padrão sumiu do código, e o script acusou em vez de contar furo, que é o
# comportamento certo.
#
# Ela não foi consertada: foi APOSENTADA, porque a garantia deixou de existir.
# Quem protege o comportamento novo é a C-M6 ("o card final volta a sumir sem
# dar retorno"), logo abaixo. Mutação órfã de garantia não vira mutação nova
# por inércia — some, com o motivo escrito.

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
echo "── C-M1 · ☠️ O CAMINHO DE CONCLUSÃO SOME ──"
#
# A mutação que o Assis pediu por escrito: apagar o caminho e confirmar
# vermelho. Sem plano, ninguém dá retorno e ninguém grava o dia — que é
# exatamente o estado em que o app estava até 08/09 para quem concluía pela
# tela bloqueada.
mutar ConclusaoDoTreino.swift \
  '    return appEmPrimeiroPlano ? .telaDoApp(resumo) : .cardEAviso(resumo)' \
  '    _ = resumo
    return .nada'
roda "planoDeConclusao nunca devolve retorno"

echo
echo "── C-M2 · o app aberto passa a receber AVISO também (retorno duplicado) ──"
#
# O defeito que a regra de exclusão existe para evitar: banner por cima da
# completionView que a pessoa já está vendo. Medido que o `willPresent` do
# AlmaApp responde [.banner, .badge, .sound], então o sistema NÃO filtra.
mutar ConclusaoDoTreino.swift \
  '    return appEmPrimeiroPlano ? .telaDoApp(resumo) : .cardEAviso(resumo)' \
  '    return .cardEAviso(resumo)'
roda "app em primeiro plano também recebe aviso"

echo
echo "── C-M3 · a trava de uma vez só some (retorno repetido) ──"
#
# Sem `!sessao.logRegistrado`, cada volta do app ao primeiro plano daria o
# retorno de novo — e gravaria o dia de novo, se a gravação não fosse
# idempotente (ela é, mas depender disso seria sorte).
mutar ConclusaoDoTreino.swift \
  '    guard let sessao, sessao.fase == .concluida, !sessao.logRegistrado else { return .nada }' \
  '    guard let sessao, sessao.fase == .concluida else { return .nada }'
roda "retorno de conclusão se repete a cada volta ao app"

echo
echo "── C-M4 · ☠️ A GRAVAÇÃO DO DIA DEIXA DE CONFERIR SE PEGOU ──"
#
# É a mutação mais sutil desta leva. `gravar` passa a devolver `true` sempre,
# então `logRegistrado` é marcado mesmo quando a escrita não aconteceu — e a
# rede de segurança do `garantirSessao` fica DESARMADA. O treino da pessoa se
# perde em silêncio, que é o defeito original com outra roupa.
mutar ConclusaoDoTreino.swift \
  '        let devolta = Set(store.array(forKey: chave) as? [String] ?? [])
        return devolta.contains(dia)' \
  '        return true'
roda "gravação do dia não confere se pegou"

echo
echo "── C-M5 · o aviso volta ao prefixo que o interruptor de água apaga ──"
mutar ConclusaoDoTreino.swift \
  '    public static let idDoAviso = "treino_concluido"' \
  '    public static let idDoAviso = "workout_concluido"'
roda "aviso de conclusão cai no dono .corpo"

echo
echo "── C-M6 · o card final volta a sumir sem dar retorno ──"
#
# O comportamento de antes de 08/09, que foi o defeito relatado pelo Assis:
# concluir pela tela bloqueada e não vir nada.
mutar TreinoAoVivo.swift \
  '    if efetiva.fase == .concluida {' \
  '    if false {'
roda "treino concluído some da tela sem resumo"

echo
echo "── D-M1 · ☠️ O CARD NUNCA DEGRADA (avanço para sempre) ──"
#
# O estado de antes de 08/09: um treino largado de manhã continua oferecendo
# "concluir série" no card à noite. A D2 tem de acusar.
mutar TreinoEmCurso.swift \
  '        return decorrido >= Int64(Self.minutosSemToqueParaDegradar) * 60_000' \
  '        _ = decorrido
        return false'
roda "card nunca degrada"

echo
echo "── D-M2 · ☠️ O CARD DEGRADA CEDO DEMAIS ──"
#
# O erro do lado CARO: quem parou 30 min de verdade volta e não tem botão de
# avanço — precisa DESTRAVAR o telefone, que é o que esta frente existe para
# evitar. Limiar de 1 minuto. A D1 tem de acusar.
mutar TreinoEmCurso.swift \
  '    public static let minutosSemToqueParaDegradar = 60' \
  '    public static let minutosSemToqueParaDegradar = 1'
roda "limiar cai para 1 minuto (degrada durante o descanso)"

echo
echo "── D-M3 · o limiar passa do teto de 8 h do iOS ──"
#
# Acima de 8 h quem decide é o sistema: a atividade é encerrada antes de o
# estado degradado chegar a existir, e a decisão do Assis vira letra morta.
mutar TreinoEmCurso.swift \
  '    public static let minutosSemToqueParaDegradar = 60' \
  '    public static let minutosSemToqueParaDegradar = 600'
roda "limiar maior que o teto de 8 h"

echo
echo "── D-M4 · a referência vira 'agora' (a conta nunca fecha) ──"
#
# Comparar `agora` com `agora` dá sempre zero: nunca degrada, e o defeito é
# invisível porque o código PARECE fazer a conta.
mutar TreinoEmCurso.swift \
  '        let referencia = ultimaEdicaoEm ?? comecouEm' \
  '        let referencia = agora'
roda "referência do abandono vira agora"

echo
echo "── D-M5 · sessão sem ultimaEdicaoEm deixa de ter referência ──"
#
# Sessão da forma anterior a 07/09 nunca degradaria. A D6 acusa.
mutar TreinoEmCurso.swift \
  '        let referencia = ultimaEdicaoEm ?? comecouEm' \
  '        let referencia = ultimaEdicaoEm ?? agora'
roda "sessão antiga sem ultimaEdicaoEm nunca degrada"

echo
echo "── Y-M1 · ☠️ REDUZIR AS SÉRIES APAGA TRABALHO FEITO ──"
#
# O defeito que a decisao do Assis existe para evitar: quem fez 3 series e diz
# "eram 2" volta para a serie 2 em vez de o exercicio concluir. O registro real
# nao se perde (mora em RegistroDeSeries), mas a tela passa a pedir de novo uma
# serie ja feita. A Y4 tem de acusar.
mutar TreinoEmCurso.swift \
  '        if alvo < serie {
            n.serie = 1
            return n.avancandoPublico(concluiu: true)
        }' \
  '        if alvo < serie { n.serie = alvo }'
roda "reduzir series faz a pessoa repetir serie ja feita"

echo
echo "── Y-M2 · o ajuste vaza para os OUTROS exercicios ──"
#
# Mudar 4 para 5 no supino mudaria o crucifixo junto. A Y2 acusa.
mutar TreinoEmCurso.swift \
  '        n.exercicios[indice].series = alvo' \
  '        for i in n.exercicios.indices { n.exercicios[i].series = alvo }'
roda "ajuste de series vaza para os outros exercicios"

echo
echo "── Y-M3 · o piso e o teto somem ──"
#
# Zero series deixaria o exercicio impossivel de concluir; 999 e numero que
# ninguem faz e que quebraria a barra de progresso.
mutar TreinoEmCurso.swift \
  '        let alvo = max(1, min(novoTotal, Self.seriesMaximasNaSessao))' \
  '        let alvo = novoTotal'
roda "series sem piso nem teto"

echo
echo "── Y-M4 · ☠️ O WIDGET DEIXA DE REFLETIR O TOTAL NOVO ──"
#
# O card continuaria dizendo "Serie 2 de 4" depois de a pessoa mudar para 5.
# E o caso que o Assis pediu explicitamente para travar, porque "sai de graca
# pelo didSet" e comportamento que ninguem protege. A Y11 acusa.
mutar TreinoAoVivo.swift \
  '        seriesTotais: exercicio.series,' \
  '        seriesTotais: 4,'
roda "tela bloqueada publica total fixo, nao o da sessao"

echo
echo "── Y-M5 · ☠️ O TETO DA SESSAO VOLTA A SER UMA COPIA ──"
#
# A primeira versao deste codigo TINHA a copia (`= 12`, com o editor em 50) e a
# assercao Y8 comparava contra a copia -- verde. Lição 12k cometida por mim
# horas depois de registra-la.
#
# O conserto foi APAGAR a segunda constante: hoje a sessao referencia
# `RegrasDePadrao.seriesMaximas`. Esta mutacao recoloca a copia divergente, e a
# Y8 -- que agora compara contra o EDITOR -- tem de acusar.
#
# O teto e uma COPIA do valor do editor (fonte unica nao deu: este arquivo e
# compilado dentro da extensao, e referenciar RegrasDePadrao arrastaria o
# modulo de padrao para o .appex -- ver o cabecalho da constante).
#
# Copia so vale se vigiada. A Y8 compara contra RegrasDePadrao.seriesMaximas,
# nao contra esta constante -- o arnes compila os dois arquivos, a extensao
# nao. Esta mutacao faz os dois numeros divergirem e a Y8 tem de acusar.
mutar TreinoEmCurso.swift \
  '    public static let seriesMaximasNaSessao = 50' \
  '    public static let seriesMaximasNaSessao = 12'
roda "teto de series diverge do editor (copia sem vigilancia)"

echo
echo "── Z-M1 · ☠️ A NAVEGACAO VOLTA A BUSCAR SO POR SLUG ──"
#
# O defeito real e silencioso: dois exercicios do mesmo treino podem colapsar
# no mesmo slug (slugDeExercicio dobra acento e caixa DE PROPOSITO, para
# renomear nao orfanar historico). Buscando so por slug, o botao "Salvar como
# meu padrao" abre o padrao do movimento ERRADO, e a pessoa descobre semanas
# depois. A Z1 tem de acusar.
mutar TreinoEmCurso.swift \
  '        if indice >= 0, indice < slugsDoCatalogo.count, slugsDoCatalogo[indice] == slug {
            return indice
        }' \
  '        _ = indice'
roda "navegacao ignora o indice e abre o primeiro slug que casa"

echo
echo "── Z-M2 · a navegacao INVENTA um exercicio que nao existe mais ──"
#
# A licao do resolveExercise, que fabricava Exercise(sets:3, reps:\"10-12\",
# muscle:\"Geral\") e produziu os dois defeitos que o Assis fotografou. A Z5
# acusa.
mutar TreinoEmCurso.swift \
  '        return nil
    }

    public func comSerieAnotada' \
  '        return 0
    }

    public func comSerieAnotada'
roda "exercicio inexistente devolve indice 0 em vez de nil"

echo
echo "── V2-M1 · ☠️ AJUSTAR SERIES DERRUBA O DESCANSO EM CURSO ──"
#
# A pessoa muda de 4 para 5 no meio do descanso e o cronometro reinicia ou some.
# E o tipo de regressao que so aparece em uso real. A V2-2 acusa.
mutar TreinoEmCurso.swift \
  '        n.exercicios[indice].series = alvo' \
  '        n.exercicios[indice].series = alvo
        n.descansoTerminaEm = nil'
roda "ajustar series apaga o descanso que estava correndo"

echo
echo "── T2-M1 · ☠️ A DURACAO VOLTA A CRESCER NA TELA DE CONCLUSAO ──"
#
# O defeito exato medido no iPhone do Assis em 14/09: "1 min" no card e "2 min"
# no app, para o mesmo treino, com o numero do app crescendo enquanto ele
# olhava. A T2-1 e a T2-3 tem de acusar.
mutar TreinoEmCurso.swift \
  '        duracaoRealTexto(agora: terminouEm ?? agora)' \
  '        duracaoRealTexto(agora: agora)'
roda "duracao de conclusao volta a contar ao vivo"

echo
echo "── T2-M2 · ☠️ O CRONOMETRO CONGELA DURANTE O TREINO (o defeito PIOR) ──"
#
# Troca um defeito visivel por um pior: a sessao EM CURSO passa a mostrar
# sempre o tempo da ultima mutacao, entao o cronometro para no meio do treino.
# A T2-5 tem de acusar.
mutar TreinoEmCurso.swift \
  '        guard fase == .concluida else { return nil }
        return ultimaEdicaoEm' \
  '        return ultimaEdicaoEm'
roda "duracao congela tambem durante o treino"

echo
echo "── T2-M3 · o fim vira o comeco (duracao sempre 1 min) ──"
mutar TreinoEmCurso.swift \
  '        guard fase == .concluida else { return nil }
        return ultimaEdicaoEm' \
  '        guard fase == .concluida else { return nil }
        return comecouEm'
roda "instante de fim vira o de inicio"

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
