// testes_treino_aovivo.swift
// Alma — o treino na TELA BLOQUEADA, exercitado fora do simulador.
//
// Este arnês nasceu em 07/09/2026 junto com o widget de treino com botões.
// Ele cobre o que os outros dois não cobriam, e cada família existe por causa
// de um defeito concreto — não por simetria de tabela.
//
//   A · O AVISO DE FIM DE DESCANSO. Família criada por causa de uma LACUNA DE
//       COBERTURA achada no merge com o `TreinoStore`: o agendamento do aviso
//       podia ser removido por um merge com TODOS os arnêses continuando
//       verdes, porque nenhum deles enxerga `UNUserNotificationCenter`. A
//       decisão saiu da View para `planoDeAviso` e passou a ser exercitável.
//
//   S · A IDENTIDADE DA SESSÃO. Família criada por causa do
//       `UUID(uuidString:) ?? UUID()` da View, que fabricava identidade nova a
//       cada acesso — a mesma família do `resolveExercise` que inventava um
//       `Exercise` genérico em vez de admitir ausência.
//
// Mutações em `_scripts/mutacao_treino_aovivo.sh`. Uma família sem mutação
// vermelha não conta como coberta.
//
// Rodar:  _scripts/rodar_testes_treino_aovivo.sh
// Saída:  0 = verde · 1 = vermelho

import Foundation

// ⚠️ SAÍDA SEM BUFFER — não é enfeite, é a diferença entre evidência e nada.
//
// [07/09] A mutação V-M2 aparecia como "vermelha (0 asserções)" no
// `mutacao_treino_aovivo.sh`, e eu quase registrei isso como "vermelho por
// crash, evidência mais fraca". Era artefato de BUFFER: `print` é
// line-buffered num terminal e FULLY buffered quando a saída vai para arquivo,
// que é como o script de mutação roda. Quando uma mutação faz o binário
// morrer, tudo o que estava no buffer — inclusive os `✗` das asserções que
// JÁ tinham reprovado — se perde, e o log fica dizendo que nenhuma asserção
// acusou.
//
// Sem esta linha, todo diagnóstico de mutação que termina em crash mente por
// omissão, e mente para MENOS: some justamente a prova de que a asserção
// enxergou. Irmã da armadilha do `strings` no APK — o método devolvia zero por
// não estar medindo.
setvbuf(stdout, nil, _IONBF, 0)

var passou = 0
var falhou: [String] = []

func confere(_ ok: Bool, _ nome: String, _ observado: @autoclosure () -> String = "") {
    if ok { passou += 1; print("  ✓ \(nome)") }
    else { falhou.append(nome); print("  ✗ \(nome) — OBSERVADO: \(observado())") }
}

// Uma data fixa. Nada aqui lê o relógio do Mac: teste que depende de `Date()`
// passa hoje e reprova quando a máquina estiver lenta.
let AGORA = Date(timeIntervalSince1970: 1_757_000_000)

// ═══════════════════════════════════════════════════════════════════════════
print("═══ A · O AVISO DE FIM DE DESCANSO ═══")

// A1 — sem descanso, cancela. Não existe "agendar por precaução".
confere(planoDeAviso(paraDescanso: nil, agora: AGORA) == .cancelar,
        "A1 sem descanso → cancelar",
        "\(planoDeAviso(paraDescanso: nil, agora: AGORA))")

// A2 — descanso recém-começado agenda a duração inteira.
let recem = DescansoEmCurso(comecouEm: AGORA, duracao: 60)
confere(planoDeAviso(paraDescanso: recem, agora: AGORA) == .agendar(daquiA: 60),
        "A2 descanso recém-começado → agendar 60 s",
        "\(planoDeAviso(paraDescanso: recem, agora: AGORA))")

// A3 — ⚠️ A ASSERÇÃO QUE CARREGA A REGRA. Sessão restaurada no meio do
// descanso reagenda o QUE SOBROU, não a constante.
//
// 43 s, e não 60, de propósito (CLAUDE.md, Regra 1.1): com um fixture de 60 s
// esta asserção passaria tanto com `restante` quanto com `duracaoPadrao`, e
// não protegeria nada. Foi assim que a L3 do `testes_brechas.mjs` ficou cega.
let comecouHa17s = DescansoEmCurso(comecouEm: AGORA.addingTimeInterval(-17), duracao: 60)
let planoA3 = planoDeAviso(paraDescanso: comecouHa17s, agora: AGORA)
confere(planoA3 == .agendar(daquiA: 43),
        "A3 restaurado no meio → agenda os 43 s que sobraram (≠ 60 da constante)",
        "\(planoA3)")

// A4 — descanso vencido cancela. NÃO agenda zero: um aviso de zero segundo
// dispara na hora, avisando do fim de um descanso que a pessoa já viu acabar.
let vencido = DescansoEmCurso(comecouEm: AGORA.addingTimeInterval(-120), duracao: 60)
confere(planoDeAviso(paraDescanso: vencido, agora: AGORA) == .cancelar,
        "A4 descanso vencido → cancelar (e não agendar 0 s)",
        "\(planoDeAviso(paraDescanso: vencido, agora: AGORA))")

// A5 — exatamente no instante do fim já é cancelar. A borda é fechada do lado
// do cancelamento, senão sobra um agendamento de 0 s no último quadro.
let naBorda = DescansoEmCurso(comecouEm: AGORA.addingTimeInterval(-60), duracao: 60)
confere(planoDeAviso(paraDescanso: naBorda, agora: AGORA) == .cancelar,
        "A5 na borda exata do fim → cancelar",
        "\(planoDeAviso(paraDescanso: naBorda, agora: AGORA))")

// A6 — CONTROLE POSITIVO DO MÉTODO. Se esta asserção aceitar um plano
// visivelmente errado, a família A inteira não está lendo nada.
// Ver a armadilha do `strings` no APK (CLAUDE.md).
let planoErrado = PlanoDoAviso.agendar(daquiA: 999)
confere(planoErrado != planoA3,
        "A6 controle positivo: a comparação ENXERGA um plano errado",
        "✗✗ ASSERÇÃO CEGA — .agendar(999) foi considerado igual a \(planoA3)")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ S · A IDENTIDADE DA SESSÃO ═══")

// S1 — sessaoId que É um UUID sai como ele mesmo. Nada de rederivar.
let uuidReal = UUID(uuidString: "6B9D2C4E-1F03-4A77-9C21-0E5A8D3B7F10")!
confere(TreinoEmCurso.uuidEstavel(de: uuidReal.uuidString) == uuidReal,
        "S1 sessaoId já-UUID sai idêntico")

// S2 — ⚠️ A ASSERÇÃO QUE PEGA O DEFEITO ANTIGO. Texto que não é UUID devolve
// SEMPRE O MESMO UUID. Era aqui que o `?? UUID()` fabricava identidade nova a
// cada acesso, e a View o chamava a cada redesenho.
//
// O fixture NÃO é um UUID de propósito: com um UUID válido a asserção passaria
// mesmo com o fallback aleatório, porque o parse resolveria antes.
let textoAntigo = "sessao-antiga-7"
let a = TreinoEmCurso.uuidEstavel(de: textoAntigo)
let b = TreinoEmCurso.uuidEstavel(de: textoAntigo)
confere(a == b,
        "S2 sessaoId não-UUID: duas leituras devolvem a MESMA identidade",
        "duas leituras deram \(a) e \(b) — identidade fabricada por acesso")

// S3 — textos diferentes não colidem. Sem isso, "estabilidade" seria satisfeita
// por uma função que devolve sempre a mesma constante.
confere(TreinoEmCurso.uuidEstavel(de: "sessao-antiga-7")
        != TreinoEmCurso.uuidEstavel(de: "sessao-antiga-8"),
        "S3 textos diferentes → identidades diferentes")

// S4 — o INVARIANTE que faz o caminho de S2 ser raro na prática: toda sessão
// que este app cria nasce com um sessaoId parseável.
let nova = TreinoEmCurso.comecando(
    nomeDoTreino: "Peito e tríceps",
    exerciciosVestidos: [Exercise(name: "Supino inclinado com halteres", sets: 4,
                                  reps: "10 reps", equipment: .halteres,
                                  muscle: "Peito", symbol: "figure.strengthtraining.traditional",
                                  instructions: [])],
    agora: 1_757_000_000_000,
    sessaoId: UUID().uuidString)
confere(UUID(uuidString: nova.sessaoId) != nil,
        "S4 invariante: comecando() produz sessaoId parseável")
confere(nova.sessaoUUID.uuidString == nova.sessaoId,
        "S5 sessaoUUID de uma sessão nova é o próprio sessaoId")

// S6 — CONTROLE POSITIVO. Uma comparação que não distingue dois UUIDs
// diferentes tornaria S2 e S3 decorativas.
confere(UUID() != UUID(),
        "S6 controle positivo: a comparação de UUID distingue dois sorteios",
        "✗✗ ASSERÇÃO CEGA")

// ═══════════════════════════════════════════════════════════════════════════
// Uma sessão de trabalho para as famílias abaixo. `agora` sempre injetado.
let T0: Int64 = 1_757_000_000_000

func exemplo(_ nome: String, _ series: Int) -> Exercise {
    Exercise(name: nome, sets: series, reps: "10 reps", equipment: .halteres,
             muscle: "Peito", symbol: "figure.strengthtraining.traditional", instructions: [])
}

func sessaoBase() -> TreinoEmCurso {
    TreinoEmCurso.comecando(
        nomeDoTreino: "Peito e tríceps",
        exerciciosVestidos: [exemplo("Supino inclinado com halteres", 3), exemplo("Crucifixo", 3)],
        agora: T0,
        sessaoId: "11111111-2222-3333-4444-555555555555")
}

// ═══════════════════════════════════════════════════════════════════════════
print("═══ V · VERSÃO DO FORMATO E COMPATIBILIDADE ═══")

// O JSON que a forma ANTERIOR a 07/09 gravava: sem versaoDoFormato, sem
// relogioDeEdicao, sem os três de diagnóstico. Escrito À MÃO de propósito —
// codificar com o encoder de hoje e decodificar com o decoder de hoje prova
// que o formato conversa consigo mesmo, e nada sobre dado antigo.
//
// ⚠️ REGRA 1.1: `serie` é 3 e não 1, `indice` é 1 e não 0. Se o fixture
// trouxesse os valores PADRÃO, a asserção passaria tanto com `decodeIfPresent`
// quanto com um decoder que ignorasse o JSON inteiro.
let jsonV1 = """
{"sessaoId":"AAAAAAAA-BBBB-CCCC-DDDD-EEEEEEEEEEEE",
 "treinoId":123,"treinoNome":"Costas e bíceps",
 "exercicios":[{"slug":"remada-curvada","nome":"Remada curvada","series":4,"reps":"8 reps"},
               {"slug":"rosca-direta","nome":"Rosca direta","series":3,"reps":"12 reps"}],
 "comecouEm":1756000000000,"indice":1,"serie":3,"fase":"DESCANSANDO",
 "concluidos":1,"descansoTerminaEm":1756000060000,
 "seriesAnotadas":2,"logRegistrado":false}
""".data(using: .utf8)!

if let v1 = try? JSONDecoder().decode(TreinoEmCurso.self, from: jsonV1) {
    confere(true, "V1 uma sessão da forma anterior a 07/09 ainda abre")
    confere(v1.serie == 3 && v1.indice == 1 && v1.concluidos == 1,
            "V2 os campos que existiam saem com os valores do fixture (≠ padrão)",
            "serie=\(v1.serie) indice=\(v1.indice) concluidos=\(v1.concluidos)")
    confere(v1.versaoDoFormato == 1, "V3 versaoDoFormato ausente → 1")
    confere(v1.relogioDeEdicao == 0, "V4 relogioDeEdicao ausente → 0")
    confere(v1.confirmandoEncerrarDesde == nil && v1.ultimoEditor == nil,
            "V5 os campos de diagnóstico ausentes → nil")
    confere(!v1.pedidoDeEncerrarAtivo(agora: 1_756_000_000_000),
            "V6 sessão antiga não nasce com pedido de encerrar armado")
} else {
    confere(false, "V1 uma sessão da forma anterior a 07/09 ainda abre", "lançou")
}

// CONTROLE POSITIVO DO MÉTODO. Se a asserção V1 aceitasse qualquer coisa, ela
// não estaria lendo nada. Este fixture está corrompido de propósito (sem
// `sessaoId`, que é obrigatório) e TEM de ser recusado.
let jsonCorrompido = """
{"treinoNome":"Sem identidade",
 "exercicios":[{"slug":"x","nome":"X","series":2,"reps":"10"}],"serie":3}
""".data(using: .utf8)!
confere((try? JSONDecoder().decode(TreinoEmCurso.self, from: jsonCorrompido)) == nil,
        "V7 controle positivo: sessão sem sessaoId é RECUSADA",
        "✗✗ O DECODIFICADOR ACEITA QUALQUER COISA — V1 a V6 não provam nada")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ I · IDEMPOTÊNCIA (o toque duplo) ═══")

let base = sessaoBase()

// I1 — o caminho feliz: o marcador bate, aplica, e o relógio anda UMA casa.
guard case .aplicado(let depois1) = aplicar(.concluirSerie(base.marcador), sobre: base, agora: T0 + 1_000) else {
    print("✗✗ I1 não aplicou — o resto da família I não significa nada"); exit(1)
}
confere(depois1.serie == 2 && depois1.relogioDeEdicao == 1,
        "I1 concluir série avança a série e incrementa o relógio de edição",
        "serie=\(depois1.serie) relogio=\(depois1.relogioDeEdicao)")

// I2 — ☠️ O TOQUE DUPLO. O segundo toque carrega o MESMO marcador que o
// primeiro (é o que a pessoa viu). Tem de ser recusado.
confere(aplicar(.concluirSerie(base.marcador), sobre: depois1, agora: T0 + 1_200) == .jaAplicado,
        "I2 o MESMO marcador aplicado de novo → jaAplicado (uma série, não duas)",
        "\(aplicar(.concluirSerie(base.marcador), sobre: depois1, agora: T0 + 1_200))")

// I3 — marcador de um futuro que nenhuma escrita produziu. Recusa, nunca aplica.
let marcadorDoFuturo = Marcador(sessaoId: base.sessaoId, relogio: 99)
confere(aplicar(.concluirSerie(marcadorDoFuturo), sobre: depois1, agora: T0 + 2_000) == .jaAplicado,
        "I3 marcador com relógio MAIOR que o disco → recusado")

// I4 — atividade órfã de um treino de ontem.
let marcadorDeOntem = Marcador(sessaoId: "99999999-9999-9999-9999-999999999999", relogio: 1)
confere(aplicar(.concluirSerie(marcadorDeOntem), sobre: depois1, agora: T0 + 2_000) == .sessaoErrada,
        "I4 marcador de outra sessão → sessaoErrada")

// I5 — o treino já acabou; não se inventa sessão.
confere(aplicar(.concluirSerie(base.marcador), sobre: nil, agora: T0 + 2_000) == .semSessao,
        "I5 sem sessão no disco → semSessao")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ R · RECONCILIAÇÃO ENTRE DOIS ESCRITORES ═══")

// Um disco falso em memória, e dois escritores que fazem ler → aplicar →
// gravar, exatamente como `TreinoStore.executar`. É a encenação do §3.5 do
// desenho: convergência AFIRMADA, não argumentada.
final class DiscoFalso {
    var conteudo: TreinoEmCurso?
    init(_ v: TreinoEmCurso?) { conteudo = v }

    /// A disciplina de escrita: LÊ do disco (nunca da cópia em memória de
    /// quem chamou), aplica, grava.
    @discardableResult
    func executar(_ c: ComandoDeTreino, agora: Int64, editor: String) -> ResultadoDaAplicacao {
        let r = aplicar(c, sobre: conteudo, agora: agora, editor: editor)
        switch r {
        case .aplicado(let novo): conteudo = novo
        case .encerrado:          conteudo = nil
        default:                  break     // não grava nada
        }
        return r
    }
}

// R1 — a sequência do §3.5. A tela bloqueada conclui a série; o app abre em
// seguida e RELÊ. Não há segunda cópia, então não há o que divergir.
let disco = DiscoFalso(sessaoBase())
let oQueATelaBloqueadaViu = disco.conteudo!.marcador          // (S, 0)
disco.executar(.concluirSerie(oQueATelaBloqueadaViu), agora: T0 + 1_000, editor: "aovivo")
confere(disco.conteudo?.serie == 2 && disco.conteudo?.relogioDeEdicao == 1,
        "R1 a tela bloqueada aplicou: série 2, relógio 1",
        "serie=\(String(describing: disco.conteudo?.serie))")
// O app abre e relê — é a leitura, não uma cópia guardada, que ele desenha.
let oQueOAppLeuAoAbrir = disco.conteudo!
confere(oQueOAppLeuAoAbrir.serie == 2,
        "R2 o app, ao abrir, lê do disco a MESMA série 2")

// R3 — ☠️ O CASO QUE TEM DE REPROVAR SE A CHECAGEM DE MARCADOR SUMIR.
// Dois escritores mandam o comando que cada um viu; o segundo carrega o
// marcador VELHO (é o estado que estava na tela dele). Sem a checagem, a série
// avançaria duas vezes por um toque só da pessoa.
//
// É esta asserção que a mutação R-M1 (apagar a guarda do relógio) tem de
// deixar vermelha. Se ela continuar verde, a família R inteira é decorativa e
// o resultado desta sessão é descartado.
let disco2 = DiscoFalso(sessaoBase())
let marcadorComum = disco2.conteudo!.marcador                 // os DOIS viram (S, 0)
disco2.executar(.concluirSerie(marcadorComum), agora: T0 + 1_000, editor: "aovivo")
let resultadoDoSegundo = disco2.executar(.concluirSerie(marcadorComum), agora: T0 + 1_100, editor: "app")
confere(resultadoDoSegundo == .jaAplicado && disco2.conteudo?.serie == 2,
        "R3 dois escritores com o MESMO marcador → uma série avançada, não duas",
        "resultado=\(resultadoDoSegundo) serie=\(String(describing: disco2.conteudo?.serie))")

// R4 — o relógio nunca anda para trás nem pula.
confere(disco2.conteudo?.relogioDeEdicao == 1,
        "R4 o relógio de edição andou exatamente uma casa",
        "\(String(describing: disco2.conteudo?.relogioDeEdicao))")

// R5 — quem escreveu por último fica registrado (só diagnóstico, mas é o que
// separa uma hora de investigação de uma tarde).
confere(disco2.conteudo?.ultimoEditor == "aovivo",
        "R5 ultimoEditor guarda quem aplicou de fato",
        "\(String(describing: disco2.conteudo?.ultimoEditor))")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ E · ENCERRAR COM CONFIRMAÇÃO NA PRÓPRIA ATIVIDADE ═══")

let discoE = DiscoFalso(sessaoBase())

// E1 — o primeiro toque ARMA e não encerra. O treino continua de pé.
let r1 = discoE.executar(.pedirEncerrar(discoE.conteudo!.marcador), agora: T0 + 1_000, editor: "aovivo")
if case .aplicado = r1 {
    confere(discoE.conteudo != nil, "E1 o primeiro toque NÃO encerra o treino")
    confere(discoE.conteudo!.pedidoDeEncerrarAtivo(agora: T0 + 1_000),
            "E2 o pedido fica armado (o botão vira \"Encerrar?\")")
} else {
    confere(false, "E1 o primeiro toque arma", "\(r1)")
}

// E3 — a expiração é DERIVADA: sem nenhuma escrita, o mesmo objeto responde
// "armado" aos 4 s e "não armado" aos 6 s. Nada no disco mudou entre as duas
// perguntas — é o mesmo truque do fim do descanso.
// ⚠️ `.sortedKeys` é obrigatório aqui. Sem ele o `JSONEncoder` não garante a
// ordem das chaves, e esta asserção ficava VERMELHA por ordem embaralhada —
// acusando uma escrita que nunca houve. Uma asserção "byte a byte" sobre saída
// não determinística não mede o que promete; mede o sorteio.
let codificadorEstavel = JSONEncoder()
codificadorEstavel.outputFormatting = .sortedKeys
let bytesAntes = try? codificadorEstavel.encode(discoE.conteudo)
confere(discoE.conteudo!.pedidoDeEncerrarAtivo(agora: T0 + 5_000),
        "E3 aos 4 s ainda armado")
confere(!discoE.conteudo!.pedidoDeEncerrarAtivo(agora: T0 + 7_100),
        "E4 aos 6,1 s já não está armado — SEM nenhuma escrita")
let bytesDepois = try? codificadorEstavel.encode(discoE.conteudo)
confere(bytesAntes == bytesDepois,
        "E5 perguntar pela expiração NÃO gravou nada (byte a byte)",
        "a sessão mudou no disco só por ter sido consultada")

// E6 — o segundo toque DENTRO da janela encerra.
let discoOK = DiscoFalso(sessaoBase())
discoOK.executar(.pedirEncerrar(discoOK.conteudo!.marcador), agora: T0 + 1_000, editor: "aovivo")
let rConfirma = discoOK.executar(.confirmarEncerrar(discoOK.conteudo!.marcador), agora: T0 + 3_000, editor: "aovivo")
confere(rConfirma == .encerrado && discoOK.conteudo == nil,
        "E6 o segundo toque dentro de 5 s encerra o treino",
        "\(rConfirma)")

// E7 — ☠️ o segundo toque DEPOIS da janela NÃO encerra. É o caso do widget
// parado que manda a confirmação quando o rótulo já voltou a "Encerrar".
let discoTarde = DiscoFalso(sessaoBase())
discoTarde.executar(.pedirEncerrar(discoTarde.conteudo!.marcador), agora: T0 + 1_000, editor: "aovivo")
let rTarde = discoTarde.executar(.confirmarEncerrar(discoTarde.conteudo!.marcador), agora: T0 + 7_100, editor: "aovivo")
confere(rTarde == .pedidoExpirado && discoTarde.conteudo != nil,
        "E7 confirmação fora da janela → pedidoExpirado, e o treino CONTINUA",
        "\(rTarde)")

// E8 — concluir uma série DESARMA o pedido: quem mudou de ideia não fica com
// o gatilho armado.
let discoDesarma = DiscoFalso(sessaoBase())
discoDesarma.executar(.pedirEncerrar(discoDesarma.conteudo!.marcador), agora: T0 + 1_000, editor: "aovivo")
discoDesarma.executar(.concluirSerie(discoDesarma.conteudo!.marcador), agora: T0 + 2_000, editor: "aovivo")
confere(discoDesarma.conteudo?.confirmandoEncerrarDesde == nil,
        "E8 concluir série desarma o pedido de encerrar pendente")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ G · MIGRAÇÃO DE .standard PARA O APP GROUP ═══")

// Duas suítes de teste isoladas. Nunca `.standard` de verdade: um teste que
// escreve no disco do aparelho contamina quem está usando o app.
let nomeOrigem = "teste.treino.origem.alma"
let nomeDestino = "teste.treino.destino.alma"

func suitesLimpas() -> (UserDefaults, UserDefaults) {
    UserDefaults().removePersistentDomain(forName: nomeOrigem)
    UserDefaults().removePersistentDomain(forName: nomeDestino)
    return (UserDefaults(suiteName: nomeOrigem)!, UserDefaults(suiteName: nomeDestino)!)
}

/// Um destino que ACEITA a escrita e não guarda nada — o modo de falha que a
/// verificação existe para pegar. Sem este dublê não há como encenar "gravei e
/// não voltou" com `UserDefaults` de verdade, e a asserção G3 não passaria de
/// uma intenção escrita em comentário.
final class DiscoQueNaoGrava: UserDefaults, @unchecked Sendable {
    override func set(_ value: Any?, forKey defaultName: String) { /* engole */ }
}

// A sessão a migrar. ⚠️ REGRA 1.1: `serie` 2 e `relogioDeEdicao` 3 são
// diferentes dos padrões (1 e 0). Com os valores padrão, "a sessão chegou ao
// grupo" passaria até se o destino tivesse nascido com uma sessão em branco.
var aMigrar = sessaoBase()
aMigrar.serie = 2
aMigrar.relogioDeEdicao = 3
let bytesAMigrar = TreinoStore.codificar(aMigrar)!

// G1 — o caminho feliz: copia, confere, apaga a origem.
do {
    let (origem, destino) = suitesLimpas()
    origem.set(bytesAMigrar, forKey: "treinoEmCurso")
    let r = TreinoStore.migrar(de: origem, para: destino)
    confere(r == .migrado, "G1 migração bem-sucedida devolve .migrado", "\(r)")
    let noGrupo = TreinoStore.ler(de: destino)
    confere(noGrupo?.serie == 2 && noGrupo?.relogioDeEdicao == 3,
            "G2 a sessão APARECE no grupo com os valores do fixture (≠ padrão)",
            "serie=\(String(describing: noGrupo?.serie)) relogio=\(String(describing: noGrupo?.relogioDeEdicao))")
    confere(noGrupo == aMigrar, "G3 a sessão no grupo é igual à original, campo a campo")
    confere(origem.data(forKey: "treinoEmCurso") == nil,
            "G4 só DEPOIS de conferir, a origem é apagada")
}

// G5 — ☠️ O CASO QUE TEM DE NÃO APAGAR. O destino aceita a escrita e não
// guarda; a releitura falha. A origem tem de continuar INTACTA.
do {
    let (origem, _) = suitesLimpas()
    origem.set(bytesAMigrar, forKey: "treinoEmCurso")
    let cego = DiscoQueNaoGrava(suiteName: nomeDestino)!
    let r = TreinoStore.migrar(de: origem, para: cego)
    confere(r == .verificacaoFalhou, "G5 releitura que não bate → .verificacaoFalhou", "\(r)")
    let sobreviveu = TreinoStore.ler(de: origem)
    confere(sobreviveu?.serie == 2 && sobreviveu?.relogioDeEdicao == 3,
            "G6 ☠️ a sessão CONTINUA na origem — a verificação falhou, nada foi apagado",
            "PERDEU A SESSÃO DA PESSOA: \(String(describing: sobreviveu))")
}

// G7 — sem acesso ao grupo (entitlement faltando). Também não apaga nada.
do {
    let (origem, _) = suitesLimpas()
    origem.set(bytesAMigrar, forKey: "treinoEmCurso")
    let r = TreinoStore.migrar(de: origem, para: nil)
    confere(r == .semAcessoAoGrupo, "G7 suíte do grupo inacessível → .semAcessoAoGrupo", "\(r)")
    confere(TreinoStore.ler(de: origem) != nil,
            "G8 sem acesso ao grupo, a sessão CONTINUA na origem")
}

// G9 — o grupo já manda: uma sessão legível lá não é sobrescrita pela antiga.
do {
    let (origem, destino) = suitesLimpas()
    var doGrupo = sessaoBase()
    doGrupo.serie = 3
    destino.set(TreinoStore.codificar(doGrupo)!, forKey: "treinoEmCurso")
    origem.set(bytesAMigrar, forKey: "treinoEmCurso")
    let r = TreinoStore.migrar(de: origem, para: destino)
    confere(r == .jaEstavaNoGrupo, "G9 grupo já tem sessão legível → .jaEstavaNoGrupo", "\(r)")
    confere(TreinoStore.ler(de: destino)?.serie == 3,
            "G10 a sessão do grupo NÃO foi sobrescrita pela de .standard")
    confere(origem.data(forKey: "treinoEmCurso") == nil,
            "G11 a origem superada é apagada (não sobram duas cópias divergindo)")
}

// G12 — nada a migrar é o caso comum, e não pode virar erro.
do {
    let (origem, destino) = suitesLimpas()
    confere(TreinoStore.migrar(de: origem, para: destino) == .nadaAMigrar,
            "G12 sem sessão antiga → .nadaAMigrar")
}

// G13 — CONTROLE POSITIVO DO DUBLÊ. Se `DiscoQueNaoGrava` na verdade gravasse,
// a G5 e a G6 estariam medindo um caminho feliz disfarçado de falha.
do {
    let cego = DiscoQueNaoGrava(suiteName: nomeDestino)!
    cego.set("valor".data(using: .utf8)!, forKey: "sonda")
    confere(cego.data(forKey: "sonda") == nil,
            "G13 controle positivo: o dublê realmente NÃO grava",
            "✗✗ O DUBLÊ GRAVA — G5 e G6 não encenam falha nenhuma")
}

UserDefaults().removePersistentDomain(forName: nomeOrigem)
UserDefaults().removePersistentDomain(forName: nomeDestino)

// ═══════════════════════════════════════════════════════════════════════════
print("═══ H · O CAMINHO DOS DOIS PROCESSOS (TreinoStore.executar) ═══")

// Aqui o disco é um `UserDefaults` de verdade, não o dublê em memória da
// família R: é o `executar` de produção que os DOIS processos chamam.
let nomeDisco = "teste.treino.doisprocessos.alma"
func discoLimpo() -> UserDefaults {
    UserDefaults().removePersistentDomain(forName: nomeDisco)
    return UserDefaults(suiteName: nomeDisco)!
}

// H1 — o comando aplicado pela "extensão" fica gravado no disco.
do {
    let disco = discoLimpo()
    disco.set(TreinoStore.codificar(sessaoBase())!, forKey: "treinoEmCurso")
    let marcador = TreinoStore.ler(de: disco)!.marcador
    let r = TreinoStore.executar(.concluirSerie(marcador), agora: T0 + 1_000,
                                 editor: "aovivo", em: disco)
    if case .aplicado = r {
        confere(TreinoStore.ler(de: disco)?.serie == 2,
                "H1 o comando da extensão fica GRAVADO no disco compartilhado",
                "\(String(describing: TreinoStore.ler(de: disco)?.serie))")
        confere(TreinoStore.ler(de: disco)?.ultimoEditor == "aovivo",
                "H2 o disco registra que quem escreveu foi a extensão")
    } else {
        confere(false, "H1 o comando da extensão aplica", "\(r)")
    }
}

// H3 — ☠️ O CASO FEIO DO §3.5, ENCENADO PASSO A PASSO.
// A pessoa toca "concluir série" na tela bloqueada e abre o app em seguida.
// O app tem de mostrar o que o botão gravou — e mostra porque RELÊ, não porque
// tem sorte: não existe segunda cópia.
do {
    let disco = discoLimpo()
    disco.set(TreinoStore.codificar(sessaoBase())!, forKey: "treinoEmCurso")

    // passo 1-2: a tela bloqueada vê (S,0), toca, e a extensão grava.
    let oQueOWidgetPublicou = TreinoStore.ler(de: disco)!.marcador
    TreinoStore.executar(.concluirSerie(oQueOWidgetPublicou), agora: T0 + 1_000,
                         editor: "aovivo", em: disco)

    // passo 4: o app abre e relê. É a releitura que decide, não a memória.
    let oQueOAppMostra = TreinoStore.ler(de: disco)
    confere(oQueOAppMostra?.serie == 2 && oQueOAppMostra?.relogioDeEdicao == 1,
            "H3 §3.5: o app, ao reler, mostra a série 3 (índice 2) que o botão gravou",
            "serie=\(String(describing: oQueOAppMostra?.serie)) relogio=\(String(describing: oQueOAppMostra?.relogioDeEdicao))")

    // passo 5: e o toque duplo — o widget ainda publicava (S,0).
    let r2 = TreinoStore.executar(.concluirSerie(oQueOWidgetPublicou), agora: T0 + 1_200,
                                  editor: "aovivo", em: disco)
    confere(r2 == .jaAplicado && TreinoStore.ler(de: disco)?.serie == 2,
            "H4 o toque duplo NÃO grava: o disco continua na série avançada uma vez",
            "\(r2) serie=\(String(describing: TreinoStore.ler(de: disco)?.serie))")
}

// H5 — encerrar confirmado APAGA a sessão do disco compartilhado.
do {
    let disco = discoLimpo()
    disco.set(TreinoStore.codificar(sessaoBase())!, forKey: "treinoEmCurso")
    TreinoStore.executar(.pedirEncerrar(TreinoStore.ler(de: disco)!.marcador),
                         agora: T0 + 1_000, editor: "aovivo", em: disco)
    confere(TreinoStore.ler(de: disco) != nil, "H5 o primeiro toque não apaga a sessão do disco")
    let r = TreinoStore.executar(.confirmarEncerrar(TreinoStore.ler(de: disco)!.marcador),
                                 agora: T0 + 3_000, editor: "aovivo", em: disco)
    confere(r == .encerrado && disco.data(forKey: "treinoEmCurso") == nil,
            "H6 a confirmação dentro da janela apaga a sessão do disco", "\(r)")
}

// H7 — ☠️ um resultado que NÃO é `.aplicado` não pode escrever nada. Se
// escrevesse, o `.jaAplicado` viraria um caminho de escrita disfarçado.
do {
    let disco = discoLimpo()
    disco.set(TreinoStore.codificar(sessaoBase())!, forKey: "treinoEmCurso")
    let antes = disco.data(forKey: "treinoEmCurso")
    let marcadorVelho = Marcador(sessaoId: sessaoBase().sessaoId, relogio: 7)
    let r = TreinoStore.executar(.concluirSerie(marcadorVelho), agora: T0 + 1_000,
                                 editor: "aovivo", em: disco)
    confere(r == .jaAplicado && disco.data(forKey: "treinoEmCurso") == antes,
            "H7 comando recusado não escreve NADA no disco (byte a byte)",
            "\(r)")
}

// H8 — CONTROLE POSITIVO DA FAMÍLIA H. Se `executar` não escrevesse nunca,
// H1..H6 poderiam passar por outros motivos. Esta asserção prova que a
// escrita no disco é observável por uma LEITURA NOVA — que é o que a
// extensão e o app fazem, cada um no seu processo.
do {
    let disco = discoLimpo()
    confere(disco.data(forKey: "treinoEmCurso") == nil, "H8a disco começa vazio")
    disco.set(TreinoStore.codificar(sessaoBase())!, forKey: "treinoEmCurso")
    TreinoStore.executar(.concluirSerie(TreinoStore.ler(de: disco)!.marcador),
                         agora: T0 + 1_000, editor: "aovivo", em: disco)
    // Leitura por uma suíte NOVA sobre o mesmo domínio — o mais perto que o
    // Mac chega de "outro processo abrindo o mesmo App Group".
    let outraInstancia = UserDefaults(suiteName: nomeDisco)!
    confere(TreinoStore.ler(de: outraInstancia)?.serie == 2,
            "H8 outra instância do disco enxerga a escrita (não foi só cache)",
            "✗✗ a escrita não atravessou — H1..H6 não provam o caminho real")
}

// H9/H10 — a releitura do app ATUALIZA a tela e NÃO regrava o disco.
//
// "Não regrava" é uma garantia sobre a AÇÃO, não sobre o estado: reescrever os
// mesmos bytes deixa o disco idêntico e nenhuma comparação de conteúdo
// enxergaria a diferença. Por isso o disco aqui CONTA as escritas. Sem este
// dublê a mutação H-M4 passaria verde para sempre — e passou, na primeira
// rodada de 07/09, por eu ter escrito a mutação antes da asserção.
final class DiscoQueConta: UserDefaults, @unchecked Sendable {
    nonisolated(unsafe) static var escritas = 0
    override func set(_ value: Any?, forKey defaultName: String) {
        DiscoQueConta.escritas += 1
        super.set(value, forKey: defaultName)
    }
    override func removeObject(forKey defaultName: String) {
        DiscoQueConta.escritas += 1
        super.removeObject(forKey: defaultName)
    }
}

MainActor.assumeIsolated {
    UserDefaults().removePersistentDomain(forName: nomeDisco)
    let contador = DiscoQueConta(suiteName: nomeDisco)!
    let loja = TreinoStore(store: contador)          // injetado: não migra, não usa o grupo

    // Outro processo (a extensão) grava no mesmo disco, por fora da loja.
    var doOutroProcesso = sessaoBase()
    doOutroProcesso.serie = 2
    doOutroProcesso.relogioDeEdicao = 1
    let cru = UserDefaults(suiteName: nomeDisco)!
    cru.set(TreinoStore.codificar(doOutroProcesso)!, forKey: "treinoEmCurso")

    DiscoQueConta.escritas = 0
    loja.recarregarDoDisco()

    confere(loja.emCurso?.serie == 2 && loja.emCurso?.relogioDeEdicao == 1,
            "H9 recarregarDoDisco traz para a tela o que o OUTRO processo gravou",
            "\(String(describing: loja.emCurso?.serie))")
    confere(DiscoQueConta.escritas == 0,
            "H10 e faz isso SEM nenhuma escrita de volta",
            "escreveu \(DiscoQueConta.escritas) vez(es) só para reler")

    // CONTROLE POSITIVO DO CONTADOR: se ele não contasse, a H10 seria
    // verdadeira por construção e não protegeria nada.
    DiscoQueConta.escritas = 0
    contador.set(Data([1, 2, 3]), forKey: "sonda")
    confere(DiscoQueConta.escritas == 1,
            "H11 controle positivo: o contador de escritas realmente conta",
            "✗✗ CONTADOR CEGO — a H10 é verdadeira por construção")
}

UserDefaults().removePersistentDomain(forName: nomeDisco)

// ═══════════════════════════════════════════════════════════════════════════
print("═══ W · O QUE A TELA BLOQUEADA PUBLICA ═══")

let AGORA_MS: Int64 = 1_757_000_000_000
let AGORA_D = Date(timeIntervalSince1970: TimeInterval(AGORA_MS) / 1000)

// W1 — sem sessão não há atividade. `nil` faz o encanamento CHAMAR
// `encerrarTudo()`; devolver um estado vazio deixaria um treino morto na tela
// de alguém, que é o defeito que o `.immediate` do jejum existe para evitar.
confere(estadoAoVivoDoTreino(de: nil, agora: AGORA_D) == nil,
        "W1 sem sessão → nada a publicar")

// W2 — treino concluído também sai da tela.
var concluida = sessaoBase()
concluida.fase = .concluida
// ⚠️ Regra 1.1 outra vez: `concluidos` e `comecouEm` PRECISAM ser diferentes
// dos padrões (0 e "agora"), senão a W2b compararia "0 de 2 · 1 min" — que é
// o que a sessão em branco produz — e passaria sem provar que os números vêm
// da sessão. Foi assim que ela reprovou na primeira execução, e o defeito era
// do fixture.
concluida.concluidos = 2
concluida.comecouEm = AGORA_MS - 11 * 60_000
// [08/09] W2 MUDOU DE SENTIDO, E A MUDANÇA É DELIBERADA.
// Antes: treino concluído → `nil`, a atividade saía na hora. O Assis achou o
// buraco no aparelho ("terminei com ele bloqueado" e não veio nada). Agora o
// card vira o RESUMO e some por `dismissalPolicy` depois de 8 s. Quem some é a
// atividade, não a resposta.
let w2 = estadoAoVivoDoTreino(de: concluida, agora: AGORA_D)
confere(w2?.concluido == true,
        "W2 treino concluído → card FINAL (não some sem dar retorno)",
        "\(String(describing: w2))")
confere(w2?.linhaFinal == "2 de 2 exercícios · 11 min",
        "W2b e a linha do card é a MESMA da tela do app e do aviso",
        "\(String(describing: w2?.linhaFinal))")

// W3 — ☠️ A ASSERÇÃO CENTRAL. Um descanso que venceu com o telefone no bolso
// é publicado como EXERCITANDO, sem nenhuma escrita. Sem isto a tela bloqueada
// mostraria "descansando" para sempre num descanso que acabou.
var descansoVencido = sessaoBase()
descansoVencido.fase = .descansando
descansoVencido.serie = 2
descansoVencido.descansoTerminaEm = AGORA_MS - 30_000     // acabou há 30 s
let bytesAntesDeW3 = TreinoStore.codificar(descansoVencido)
let w3 = estadoAoVivoDoTreino(de: descansoVencido, agora: AGORA_D)
confere(w3?.descansoTerminaEm == nil,
        "W3 descanso vencido é publicado como EXERCITANDO (fase derivada)",
        "\(String(describing: w3?.descansoTerminaEm))")
confere(TreinoStore.codificar(descansoVencido) == bytesAntesDeW3,
        "W4 e publicar NÃO gravou nada na sessão (byte a byte)")

// W5 — descanso correndo publica as DUAS datas, e o início sai do fim menos a
// duração: é o par que o sistema usa para desenhar a contagem sozinho.
var descansando = sessaoBase()
descansando.fase = .descansando
descansando.serie = 2
descansando.descansoTerminaEm = AGORA_MS + 43_000
let w5 = estadoAoVivoDoTreino(de: descansando, agora: AGORA_D)
confere(w5?.descansoTerminaEm == Date(timeIntervalSince1970: TimeInterval(AGORA_MS + 43_000) / 1000),
        "W5 descanso correndo publica a data de término")
confere(w5?.descansoComecouEm == w5?.descansoTerminaEm?.addingTimeInterval(-60),
        "W6 e a data de início, para o sistema desenhar a contagem")

// W7 — o MARCADOR viaja no estado. É o que torna o botão idempotente: ele
// afirma o que a pessoa viu. ⚠️ relógio 4 ≠ padrão 0 (Regra 1.1).
var comRelogio = sessaoBase()
comRelogio.relogioDeEdicao = 4
let w7 = estadoAoVivoDoTreino(de: comRelogio, agora: AGORA_D)
confere(w7?.relogio == 4 && w7?.sessaoId == comRelogio.sessaoId,
        "W7 o marcador (sessaoId, relógio) viaja no estado publicado",
        "relogio=\(String(describing: w7?.relogio))")

// W8 — o nome do exercício aparece. Decisão do Assis, contra o comentário do
// aviso local (que continua valendo para a NOTIFICAÇÃO). Ver o cabeçalho de
// `TreinoAtributosAoVivo.swift`.
confere(w7?.nomeDoExercicio == "Supino inclinado com halteres",
        "W8 o nome do exercício é publicado",
        "\(String(describing: w7?.nomeDoExercicio))")
confere(w7?.seriesTotais == 3 && w7?.total == 2,
        "W9 séries do exercício e total de exercícios vêm do retrato da sessão")

// W10 — "Encerrar?" armado e AINDA válido: a data viaja.
var armado = sessaoBase()
armado.confirmandoEncerrarDesde = AGORA_MS - 2_000        // 2 s atrás, janela de 5
let w10 = estadoAoVivoDoTreino(de: armado, agora: AGORA_D)
confere(w10?.confirmandoEncerrarAte == Date(timeIntervalSince1970: TimeInterval(AGORA_MS - 2_000) / 1000).addingTimeInterval(5),
        "W10 pedido de encerrar válido publica ATÉ QUANDO vale",
        "\(String(describing: w10?.confirmandoEncerrarAte))")

// W11 — ☠️ pedido VENCIDO não viaja. Publicá-lo faria a tela bloqueada mostrar
// "Encerrar?" armado quando o `aplicar` recusaria o toque — a tela mentindo
// sobre o que o botão faz.
var vencidoEncerrar = sessaoBase()
vencidoEncerrar.confirmandoEncerrarDesde = AGORA_MS - 9_000   // 9 s atrás
confere(estadoAoVivoDoTreino(de: vencidoEncerrar, agora: AGORA_D)?.confirmandoEncerrarAte == nil,
        "W11 pedido de encerrar vencido NÃO é publicado como armado",
        "a tela mostraria \"Encerrar?\" e o toque seria recusado")

// W12 — CONTROLE POSITIVO. Se a comparação de `EstadoDoTreinoAoVivo` não
// distinguisse dois estados diferentes, W1..W11 seriam decorativas.
confere(estadoAoVivoDoTreino(de: descansando, agora: AGORA_D)
        != estadoAoVivoDoTreino(de: comRelogio, agora: AGORA_D),
        "W12 controle positivo: a comparação ENXERGA dois estados diferentes",
        "✗✗ ASSERÇÃO CEGA")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ Y · MUDAR O NÚMERO DE SÉRIES ═══")

func sessaoDeTresExercicios() -> TreinoEmCurso {
    TreinoEmCurso.comecando(
        nomeDoTreino: "Peito e tríceps",
        exerciciosVestidos: [exemplo("Supino inclinado com halteres", 4),
                             exemplo("Crucifixo", 3),
                             exemplo("Tríceps corda", 3)],
        agora: T0,
        sessaoId: "22222222-3333-4444-5555-666666666666")
}

// Y1 — aumentar de 4 para 5 muda só o exercício ATUAL.
let aumentada = sessaoDeTresExercicios().ajustandoSeriesDoAtual(para: 5)
confere(aumentada.exercicios[0].series == 5,
        "Y1 aumentar 4→5 muda o exercício atual",
        "\(aumentada.exercicios[0].series)")
confere(aumentada.exercicios[1].series == 3 && aumentada.exercicios[2].series == 3,
        "Y2 e NÃO toca nos outros exercícios da sessão")
confere(aumentada.indice == 0 && aumentada.serie == 1,
        "Y3 aumentar não mexe em onde a pessoa está")

// Y4 — ☠️ REDUZIR ABAIXO DO JÁ FEITO CONCLUI O EXERCÍCIO, NÃO APAGA NADA.
// A pessoa está na série 4 (fez 3) e diz "eram 2": o exercício acaba.
var naQuarta = sessaoDeTresExercicios()
naQuarta.serie = 4
let reduzida = naQuarta.ajustandoSeriesDoAtual(para: 2)
confere(reduzida.indice == 1 && reduzida.serie == 1,
        "Y4 reduzir abaixo do já feito CONCLUI o exercício e avança",
        "indice=\(reduzida.indice) serie=\(reduzida.serie)")
confere(reduzida.concluidos == 1,
        "Y5 e conta como concluído, não como pulado")

// Y6 — reduzir para EXATAMENTE onde ela está não conclui: ela ainda vai fazer
// esta série. Borda que separa "acabou" de "esta é a última".
var naTerceira = sessaoDeTresExercicios()
naTerceira.serie = 3
confere(naTerceira.ajustandoSeriesDoAtual(para: 3).indice == 0,
        "Y6 reduzir para a série atual NÃO conclui — ela ainda faz esta")

// Y7 — piso e teto, os mesmos do editor.
confere(sessaoDeTresExercicios().ajustandoSeriesDoAtual(para: 0).exercicios[0].series == 1,
        "Y7 zero vira 1 (piso)")
// ⚠️ Y8 compara contra `RegrasDePadrao.seriesMaximas` — a constante DO EDITOR,
// não contra a da sessão. A primeira versão comparava contra a da sessão, que
// era a coisa sob vigilância: eu tinha posto 12 onde o editor usa 50, escrito
// "o mesmo do editor" no comentário, e a asserção passou verde. Lição 12k,
// cometida horas depois de eu a registrar. Hoje só existe uma constante.
confere(sessaoDeTresExercicios().ajustandoSeriesDoAtual(para: 999).exercicios[0].series
        == RegrasDePadrao.seriesMaximas,
        "Y8 999 vira o teto DO EDITOR (cópia vigiada — a comparação é com a fonte)",
        "\(sessaoDeTresExercicios().ajustandoSeriesDoAtual(para: 999).exercicios[0].series) vs editor \(RegrasDePadrao.seriesMaximas)")

// Y9 — passa pelo `aplicar`, então herda marcador e idempotência de graça.
let base9 = sessaoDeTresExercicios()
guard case .aplicado(let aplicada) = aplicar(.ajustarSeries(base9.marcador, novoTotal: 5),
                                             sobre: base9, agora: T0 + 1_000) else {
    print("✗✗ Y9 não aplicou"); exit(1)
}
confere(aplicada.exercicios[0].series == 5 && aplicada.relogioDeEdicao == 1,
        "Y9 ajustar séries passa pelo aplicar e incrementa o relógio")
confere(aplicar(.ajustarSeries(base9.marcador, novoTotal: 6), sobre: aplicada,
                agora: T0 + 1_100) == .jaAplicado,
        "Y10 marcador velho é recusado — idempotência de graça")

// Y11 — ☠️ O WIDGET REFLETE. "Sai de graça pelo didSet" é a melhor notícia da
// enumeração e por isso PRECISA de trava: comportamento que ninguém protege é
// comportamento que o próximo refactor apaga sem nada ficar vermelho.
let publicadoAntes = estadoAoVivoDoTreino(de: base9, agora: AGORA_D)
let publicadoDepois = estadoAoVivoDoTreino(de: aplicada, agora: AGORA_D)
confere(publicadoAntes?.seriesTotais == 4 && publicadoDepois?.seriesTotais == 5,
        "Y11 a tela bloqueada publica o total NOVO (Série x de 5)",
        "antes=\(String(describing: publicadoAntes?.seriesTotais)) depois=\(String(describing: publicadoDepois?.seriesTotais))")

// ═══════════════════════════════════════════════════════════════════════════
// Y12/Y13 — ☠️ A REGRESSÃO MAIS PROVÁVEL DE TODO O TRABALHO, E É SILENCIOSA.
//
// A coerência com reps e carga é o que JUSTIFICA a opção (C). Se mudar séries
// durante o treino passasse a alterar o padrão, séries se comportaria diferente
// dos outros dois campos na mesma tela — e ninguém perceberia, porque o efeito
// só aparece no treino SEGUINTE.
//
// A prova possível aqui: o comando `ajustarSeries` produz uma sessão nova e
// NADA mais. Ele não tem como tocar em `PadraoDoExercicio` — não recebe o
// repositório de padrões, não o importa, e a função é pura. Isso é verificável
// por construção, e é o que estas duas asserções fixam.
let padraoIntocado = aplicada
confere(padraoIntocado.exercicios[0].nome == base9.exercicios[0].nome
        && padraoIntocado.exercicios[0].slug == base9.exercicios[0].slug,
        "Y12 ajustar séries não mexe na identidade do exercício (só no total)")
confere(padraoIntocado.treinoNome == base9.treinoNome
        && padraoIntocado.sessaoId == base9.sessaoId,
        "Y13 e a mudança fica DENTRO da sessão — mesma sessão, mesmo treino")

// ═══════════════════════════════════════════════════════════════════════════
// Y14/Y15 — ☠️ IDENTIDADE: O EDITOR TEM DE ABRIR O EXERCÍCIO CERTO.
//
// A chave persistida deste projeto é o slug do NOME EXIBIDO, não o id
// (`Workout.id` e `Exercise.id` são UUID por instância). Se a navegação
// carregar o exercício errado, a pessoa edita o padrão de OUTRO movimento e só
// descobre semanas depois.
//
// Por isso o fixture NÃO usa nomes únicos: usa dois que começam igual e um
// terceiro que difere só por acento e caixa — o caso que o `folding` de
// `slugDeExercicio` colapsa.
let parecidos = TreinoEmCurso.comecando(
    nomeDoTreino: "Costas",
    exerciciosVestidos: [exemplo("Remada curvada", 4),
                         exemplo("Remada curvada com halteres", 3),
                         exemplo("Rosca Direta", 3)],
    agora: T0, sessaoId: "33333333-4444-5555-6666-777777777777")

confere(parecidos.exercicios[0].slug == "remada-curvada"
        && parecidos.exercicios[1].slug == "remada-curvada-com-halteres",
        "Y14 nomes que começam igual geram slugs DIFERENTES",
        "\(parecidos.exercicios[0].slug) / \(parecidos.exercicios[1].slug)")

// O exercício que o editor deve receber é o do `indice`, não o primeiro que
// casar por prefixo. Aqui a pessoa está no SEGUNDO.
var noSegundo = parecidos
noSegundo.indice = 1
confere(noSegundo.exercicioAtual?.nome == "Remada curvada com halteres"
        && noSegundo.exercicioAtual?.slug == "remada-curvada-com-halteres",
        "Y15 o exercício atual é o do índice, não o de prefixo parecido",
        "\(String(describing: noSegundo.exercicioAtual?.nome))")

// Y16 — ☠️ O CASO QUE COLAPSA: acento e caixa somem no slug. "Rosca Direta" e
// "rosca direta" viram a MESMA chave. Não é defeito a consertar aqui (o slug é
// insensível de propósito, para renomear com acento não órfã o histórico), mas
// PRECISA estar escrito: quem buscar exercício por slug numa lista com esses
// dois nomes vai achar o primeiro, e pode não ser o que a pessoa tocou.
let slugMaiuscula = slugDeExercicio("Rosca Direta")
let slugMinuscula = slugDeExercicio("rosca direta")
let slugComAcento = slugDeExercicio("Rosca Dirêta")
confere(slugMaiuscula == slugMinuscula && slugMaiuscula == slugComAcento,
        "Y16 slug colapsa acento e caixa — declarado, não é bug",
        "\(slugMaiuscula) / \(slugMinuscula) / \(slugComAcento)")

// Y17 — CONTROLE POSITIVO da família: a comparação distingue dois totais.
confere(publicadoAntes?.seriesTotais != publicadoDepois?.seriesTotais,
        "Y17 controle positivo: a comparação ENXERGA a mudança de total",
        "✗✗ ASSERÇÃO CEGA")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ T2 · A DURAÇÃO CONGELA NO FIM (o 1 min × 2 min) ═══")

// ☠️ Defeito medido no iPhone do Assis em 14/09: a tela bloqueada dizia
// "1 min" e a do app "2 min", para o mesmo treino, no mesmo minuto.
//
// ⚠️ OS NÚMEROS DESTE FIXTURE SÃO OS DO APARELHO DELE, e são escolhidos para
// DIVERGIR nos dois caminhos — Regra 1.1. Um treino de, digamos, 300 s daria
// "5 min" pelos dois caminhos e a asserção passaria com e sem o conserto.
//
//   comecouEm      13:46:37
//   conclusão      13:48:31  → 114 s = 1 min 54 s → "1 min"
//   olhado às      13:49:57  →  200 s            → "3 min"  ← o que crescia
//
// 1 ≠ 3: os dois caminhos dão respostas diferentes, então a asserção enxerga.
let T2_COMECOU: Int64 = 1_757_000_000_000
let T2_CONCLUIU = T2_COMECOU + 114_000       // 1 min 54 s depois
let T2_OLHANDO  = T2_COMECOU + 200_000       // a pessoa parada na tela

var concluidoComFim = sessaoDeTresExercicios()
concluidoComFim.fase = .concluida
concluidoComFim.concluidos = 3
concluidoComFim.comecouEm = T2_COMECOU
concluidoComFim.ultimaEdicaoEm = T2_CONCLUIU

// T2-1 — ☠️ A ASSERÇÃO QUE CARREGA O CONSERTO. O número NÃO muda com o tempo
// parado na tela de conclusão.
confere(concluidoComFim.duracaoParaExibir(agora: T2_OLHANDO) == "1 min",
        "T2-1 concluído: a duração congela no FIM, não cresce na tela",
        "\(concluidoComFim.duracaoParaExibir(agora: T2_OLHANDO))")

// T2-2 — e o valor errado é mesmo outro: prova que T2-1 não é coincidência.
confere(concluidoComFim.duracaoRealTexto(agora: T2_OLHANDO) == "3 min",
        "T2-2 controle: pelo caminho ANTIGO daria 3 min (o defeito)",
        "\(concluidoComFim.duracaoRealTexto(agora: T2_OLHANDO))")

// T2-3 — ☠️ AS DUAS SUPERFÍCIES MOSTRAM O MESMO NÚMERO. É o que o usuário vê.
let cardT2 = estadoAoVivoDoTreino(de: concluidoComFim,
                                  agora: Date(timeIntervalSince1970: TimeInterval(T2_OLHANDO) / 1000))
let planoT2 = planoDeConclusao(para: concluidoComFim, appEmPrimeiroPlano: false, agora: T2_OLHANDO)
var linhaDoAviso = ""
if case .cardEAviso(let r) = planoT2 { linhaDoAviso = r.duracaoTexto }
confere(cardT2?.linhaFinal?.contains("1 min") == true
        && linhaDoAviso == "1 min"
        && concluidoComFim.duracaoParaExibir(agora: T2_OLHANDO) == "1 min",
        "T2-3 card, aviso e tela do app dizem o MESMO número",
        "card=\(String(describing: cardT2?.linhaFinal)) aviso=\(linhaDoAviso)")

// T2-4 — ☠️ E A SESSÃO EM ANDAMENTO CONTINUA CONTANDO AO VIVO. O conserto é
// para a tela de CONCLUSÃO; congelar durante o treino trocaria um defeito
// visível por um pior — o cronômetro parado no meio da sessão.
var emAndamento = sessaoDeTresExercicios()
emAndamento.comecouEm = T2_COMECOU
emAndamento.ultimaEdicaoEm = T2_CONCLUIU      // já houve mutação, mas NÃO acabou
confere(emAndamento.terminouEm == nil,
        "T2-4 sessão em curso não tem instante de fim")
confere(emAndamento.duracaoParaExibir(agora: T2_OLHANDO) == "3 min",
        "T2-5 e a duração dela CONTINUA andando com o relógio",
        "\(emAndamento.duracaoParaExibir(agora: T2_OLHANDO))")

// T2-6 — sessão concluída ANTES de 07/09 não tem `ultimaEdicaoEm`. Cai no
// `agora`, que é o comportamento de antes — pior que congelar, melhor que
// mostrar nada.
var concluidoAntigo = concluidoComFim
concluidoAntigo.ultimaEdicaoEm = nil
confere(concluidoAntigo.duracaoParaExibir(agora: T2_OLHANDO) == "3 min",
        "T2-6 sessão antiga sem ultimaEdicaoEm cai no relógio (sem quebrar)")

// T2-7 — CONTROLE POSITIVO: a comparação distingue os dois números. Se
// "1 min" e "3 min" fossem tratados como iguais, T2-1 e T2-2 não poderiam ser
// ambas verdadeiras.
confere(concluidoComFim.duracaoParaExibir(agora: T2_OLHANDO)
        != concluidoComFim.duracaoRealTexto(agora: T2_OLHANDO),
        "T2-7 controle positivo: os dois caminhos dão respostas DIFERENTES",
        "✗✗ ASSERÇÃO CEGA — o fixture não separa os caminhos")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ Z · A NAVEGAÇÃO ABRE O EXERCÍCIO CERTO ═══")

// ⚠️ O FIXTURE USA NOMES QUE COLIDEM, NUNCA NOMES ÚNICOS.
// "Rosca Direta" e "Rosca Dirêta" são nomes DIFERENTES na tela e a MESMA chave
// no disco — `slugDeExercicio` dobra acento e caixa de propósito. Com nomes
// únicos esta família passaria sempre e não protegeria nada.
let catalogoQueColide = ["rosca-direta", "triceps-corda", "rosca-direta"]

// Z1 — ☠️ A ASSERÇÃO QUE CARREGA A REGRA. A pessoa está no TERCEIRO exercício,
// que tem o mesmo slug do primeiro. Buscar por slug devolveria o primeiro e ela
// editaria o padrão do movimento errado.
let achadoNoTerceiro = TreinoEmCurso.indiceNoCatalogo(
    paraIndice: 2, slug: "rosca-direta", slugsDoCatalogo: catalogoQueColide)
confere(achadoNoTerceiro == 2,
        "Z1 slug repetido no treino → abre o do ÍNDICE, não o primeiro que casa",
        "\(String(describing: achadoNoTerceiro))")

// Z2 — e o primeiro continua sendo o primeiro.
confere(TreinoEmCurso.indiceNoCatalogo(paraIndice: 0, slug: "rosca-direta",
                                       slugsDoCatalogo: catalogoQueColide) == 0,
        "Z2 o mesmo slug no índice 0 abre o índice 0")

// Z3 — o treino mudou sob a sessão: o índice já não bate, cai na busca por slug.
confere(TreinoEmCurso.indiceNoCatalogo(paraIndice: 1, slug: "supino-reto",
                                       slugsDoCatalogo: ["agachamento", "supino-reto"]) == 1,
        "Z3 índice que não confere cai na busca por slug")

// Z4 — índice fora da faixa (treino encurtado) também cai na busca.
confere(TreinoEmCurso.indiceNoCatalogo(paraIndice: 9, slug: "triceps-corda",
                                       slugsDoCatalogo: catalogoQueColide) == 1,
        "Z4 índice fora da faixa cai na busca por slug")

// Z5 — ☠️ NÃO INVENTA. O exercício sumiu do treino: devolve nil.
// É a lição do `resolveExercise`, que fabricava um Exercise genérico.
confere(TreinoEmCurso.indiceNoCatalogo(paraIndice: 0, slug: "levantamento-terra",
                                       slugsDoCatalogo: catalogoQueColide) == nil,
        "Z5 exercício que não existe mais → nil, não inventa")

// Z6 — catálogo vazio não estoura nem inventa.
confere(TreinoEmCurso.indiceNoCatalogo(paraIndice: 0, slug: "x", slugsDoCatalogo: []) == nil,
        "Z6 catálogo vazio → nil")

// Z7 — CONTROLE POSITIVO: a função distingue os dois índices do slug repetido.
// Se devolvesse sempre o primeiro (o defeito), Z1 e Z2 não poderiam ser ambas
// verdadeiras.
confere(TreinoEmCurso.indiceNoCatalogo(paraIndice: 2, slug: "rosca-direta", slugsDoCatalogo: catalogoQueColide)
        != TreinoEmCurso.indiceNoCatalogo(paraIndice: 0, slug: "rosca-direta", slugsDoCatalogo: catalogoQueColide),
        "Z7 controle positivo: índices diferentes, respostas diferentes",
        "✗✗ ASSERÇÃO CEGA — a função ignora o índice")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ V2 · A VOLTA DE OUTRA TELA NO MEIO DO TREINO ═══")

// "Ir e voltar de outra tela no meio de um treino é onde este código já quebrou
// antes." O que a sessão precisa preservar quando a pessoa vai ao editor de
// padrão e volta.

var noMeioComDescanso = sessaoDeTresExercicios()
noMeioComDescanso.indice = 1
noMeioComDescanso.serie = 2
noMeioComDescanso.fase = .descansando
noMeioComDescanso.descansoTerminaEm = AGORA_MS + 37_000
noMeioComDescanso.concluidos = 1
noMeioComDescanso.seriesAnotadas = 3
noMeioComDescanso.relogioDeEdicao = 6

// V2-1 — ajustar séries preserva ONDE ela está e O DESCANSO que está correndo.
let depoisDoAjuste = noMeioComDescanso.ajustandoSeriesDoAtual(para: 5)
confere(depoisDoAjuste.indice == 1 && depoisDoAjuste.serie == 2,
        "V2-1 ajustar séries não move a pessoa de lugar")
confere(depoisDoAjuste.fase == .descansando
        && depoisDoAjuste.descansoTerminaEm == AGORA_MS + 37_000,
        "V2-2 e o descanso em curso continua, com o MESMO instante de término",
        "\(depoisDoAjuste.fase) / \(String(describing: depoisDoAjuste.descansoTerminaEm))")
confere(depoisDoAjuste.concluidos == 1 && depoisDoAjuste.seriesAnotadas == 3
        && depoisDoAjuste.sessaoId == noMeioComDescanso.sessaoId,
        "V2-3 e o que já foi feito continua contado, na MESMA sessão")

// V2-4 — ☠️ A VOLTA. Reler do disco depois de sair e voltar devolve a sessão
// idêntica. É o que garante que ir ao editor não perde o treino: a sessão mora
// no App Group, não na View, então sair da tela não a toca.
let discoV = discoLimpo()
discoV.set(TreinoStore.codificar(depoisDoAjuste)!, forKey: "treinoEmCurso")
let apoisVoltar = TreinoStore.ler(de: discoV)
confere(apoisVoltar == depoisDoAjuste,
        "V2-4 a sessão sobrevive à ida-e-volta byte a byte (mora no disco, não na View)")
confere(apoisVoltar?.exercicios[1].series == 5,
        "V2-5 e o total NOVO sobreviveu à volta",
        "\(String(describing: apoisVoltar?.exercicios[1].series))")

// V2-6 — o widget, ao republicar depois da volta, mostra o estado certo:
// mesma série, mesmo descanso, total novo.
let publicadoNaVolta = estadoAoVivoDoTreino(de: apoisVoltar, agora: AGORA_D)
confere(publicadoNaVolta?.serie == 2 && publicadoNaVolta?.seriesTotais == 5
        && publicadoNaVolta?.descansoTerminaEm != nil,
        "V2-6 o card na volta: série 2 de 5, com o descanso ainda correndo",
        "\(String(describing: publicadoNaVolta))")

UserDefaults().removePersistentDomain(forName: nomeDisco)

// ═══════════════════════════════════════════════════════════════════════════
print("═══ D · O CARD DEGRADADO (treino esquecido) ═══")

// O limiar é exatamente o tipo de número que alguém mexe sem perceber. As duas
// asserções abaixo o cercam pelos DOIS lados: uma reprova se o card continuar
// oferecendo avanço depois do prazo, a outra se ele degradar antes.
let LIMITE_MS = Int64(TreinoEmCurso.minutosSemToqueParaDegradar) * 60_000

func sessaoComUltimoToque(hA ms: Int64) -> TreinoEmCurso {
    var s = sessaoBase()
    s.ultimaEdicaoEm = AGORA_MS - ms
    s.relogioDeEdicao = 5
    return s
}

// ⚠️ D1 E D2 USAM VALORES ABSOLUTOS, E ISSO É O PONTO DELAS.
//
// A primeira versão calculava os fixtures a partir de `LIMITE_MS`, ou seja, da
// própria constante sob vigilância. A mutação D-M2 (limiar de 60 min → 1 min)
// passou VERDE: mover a constante movia os dois fixtures junto, e a asserção
// continuava confirmando a aritmética consigo mesma. É a Regra 1.1 numa forma
// que eu não tinha visto — não o valor igual ao padrão, mas o valor DERIVADO
// do que deveria ser vigiado.
//
// Os números abaixo não são "o limiar ± 1 min": são a PROMESSA DO PRODUTO.
// 30 minutos é uma pausa real (ligação, esperar o aparelho vagar); 3 horas
// não é pausa nenhuma. Se alguém mexer no limiar e quebrar qualquer uma das
// duas, quebrou a promessa, não a conta.

// D1 — ☠️ REPROVA SE DEGRADAR CEDO. Uma pausa real de 30 min tem de manter o
// card inteiro: degradar aqui obrigaria a pessoa a DESTRAVAR para avançar, que
// é exatamente o que esta frente existe para evitar.
let pausaReal = sessaoComUltimoToque(hA: 30 * 60_000)
confere(estadoAoVivoDoTreino(de: pausaReal, agora: AGORA_D)?.degradado == false,
        "D1 pausa real de 30 min → card INTEIRO, com avanço",
        "degradou numa pausa legítima")

// D2 — ☠️ REPROVA SE NÃO DEGRADAR. Três horas sem um toque não é pausa.
let esquecido = sessaoComUltimoToque(hA: 3 * 60 * 60_000)
confere(estadoAoVivoDoTreino(de: esquecido, agora: AGORA_D)?.degradado == true,
        "D2 três horas sem toque → card degradado",
        "não degradou")

// D0 — a constante em si, fixada com o valor decidido. Se alguém a mudar de
// propósito, esta asserção obriga a passar por aqui e reler o raciocínio no
// cabeçalho — em vez de o número mudar em silêncio.
confere(TreinoEmCurso.minutosSemToqueParaDegradar == 60,
        "D0 o limiar é 60 min (decisão do Assis, 08/09 — ver o cabeçalho)",
        "\(TreinoEmCurso.minutosSemToqueParaDegradar)")

// D3 — a borda exata conta como degradado (fechada do lado do degradar).
confere(sessaoComUltimoToque(hA: LIMITE_MS).pareceAbandonado(agora: AGORA_MS),
        "D3 na borda exata do limiar → degradado")

// D4 — sessão recém-tocada nunca degrada.
confere(!sessaoComUltimoToque(hA: 30_000).pareceAbandonado(agora: AGORA_MS),
        "D4 toque há 30 s → não degradado")

// D5 — ☠️ UM TOQUE VOLTA AO NORMAL SOZINHO, sem escrita agendada. É a mesma
// escolha do fim do descanso e da expiração do "Encerrar?": nada é gravado
// para expirar, então nada tem como divergir entre os dois processos.
let abandonada = sessaoComUltimoToque(hA: LIMITE_MS + 3_600_000)
confere(abandonada.pareceAbandonado(agora: AGORA_MS), "D5a estava degradada")
if case .aplicado(let depoisDoToque) = aplicar(.concluirSerie(abandonada.marcador),
                                               sobre: abandonada, agora: AGORA_MS) {
    confere(!depoisDoToque.pareceAbandonado(agora: AGORA_MS),
            "D5 um toque tira a sessão do estado degradado — sem nada agendado")
} else {
    confere(false, "D5 um toque tira do degradado", "aplicar recusou")
}

// D6 — sessão da forma ANTERIOR a 07/09 não tem `ultimaEdicaoEm`; a referência
// cai em `comecouEm`. Sem isso, `nil` viraria "nunca degrada" ou "sempre".
var semUltimaEdicao = sessaoBase()
semUltimaEdicao.ultimaEdicaoEm = nil
semUltimaEdicao.comecouEm = AGORA_MS - LIMITE_MS - 60_000
confere(semUltimaEdicao.pareceAbandonado(agora: AGORA_MS),
        "D6 sessão sem ultimaEdicaoEm usa comecouEm como referência")

// D7 — o limiar degrada MUITO antes do teto de 8 h em que o iOS encerra a
// atividade sozinho. Se alguém subir o número acima disso, quem decide passa a
// ser o sistema, e o estado degradado nunca aparece.
confere(TreinoEmCurso.minutosSemToqueParaDegradar < 8 * 60,
        "D7 o limiar é menor que o teto de 8 h do iOS",
        "\(TreinoEmCurso.minutosSemToqueParaDegradar) min")

// D8 — CONTROLE POSITIVO: a função distingue os dois lados do limiar. Se ela
// devolvesse sempre a mesma coisa, D1 e D2 não poderiam passar as duas.
confere(pausaReal.pareceAbandonado(agora: AGORA_MS)
        != esquecido.pareceAbandonado(agora: AGORA_MS),
        "D8 controle positivo: a função responde DIFERENTE dos dois lados",
        "✗✗ ASSERÇÃO CEGA")

// ═══════════════════════════════════════════════════════════════════════════
print("═══ C · O RETORNO DE CONCLUSÃO ═══")

func sessaoConcluida() -> TreinoEmCurso {
    var s = sessaoBase()
    s.fase = .concluida
    s.concluidos = 2
    s.comecouEm = AGORA_MS - 11 * 60_000        // 11 min, como a captura dele
    return s
}

// C1 — treino em curso não dá retorno de conclusão nenhum.
confere(planoDeConclusao(para: sessaoBase(), appEmPrimeiroPlano: false, agora: AGORA_MS) == .nada,
        "C1 treino em curso → nenhum retorno de conclusão")

// C2 — sem sessão, idem.
confere(planoDeConclusao(para: nil, appEmPrimeiroPlano: false, agora: AGORA_MS) == .nada,
        "C2 sem sessão → nada")

// C3 — ☠️ APP ABERTO: só a tela. Se mandasse aviso, a pessoa levaria banner
// por cima da `completionView` que já está vendo — e o banner APARECE com o
// app em primeiro plano, medido em `AlmaApp.swift:161`.
let c3 = planoDeConclusao(para: sessaoConcluida(), appEmPrimeiroPlano: true, agora: AGORA_MS)
if case .telaDoApp(let r) = c3 {
    confere(true, "C3 app em primeiro plano → só a tela, SEM aviso")
    confere(r.linha == "2 de 2 exercícios · 11 min",
            "C4 os números são os mesmos da completionView",
            "\(r.linha)")
} else {
    confere(false, "C3 app em primeiro plano → só a tela", "\(c3)")
}

// C5 — ☠️ FORA DO APP: card + aviso. É o caso do Assis, e o que não existia.
let c5 = planoDeConclusao(para: sessaoConcluida(), appEmPrimeiroPlano: false, agora: AGORA_MS)
if case .cardEAviso(let r) = c5 {
    confere(true, "C5 fora do app → card final + aviso local")
    confere(RegrasDeConclusao.corpoDoAviso(r) == r.linha,
            "C6 o aviso usa a MESMA linha do card (uma fonte só)")
} else {
    confere(false, "C5 fora do app → card + aviso", "\(c5)")
}

// C7 — a trava de uma vez só. `logRegistrado` mora na SESSÃO, então vale para
// os dois processos: o app voltando ao primeiro plano não repete o retorno.
var jaDada = sessaoConcluida()
jaDada.logRegistrado = true
confere(planoDeConclusao(para: jaDada, appEmPrimeiroPlano: false, agora: AGORA_MS) == .nada,
        "C7 retorno já dado não se repete (trava em logRegistrado)")

// C8 — o dono do aviso. `workout` cairia no dono .corpo, que o interruptor de
// água limpa inteiro. Quarta vez que este projeto pisa nessa pedra.
confere(RegrasDeConclusao.idDoAviso.hasPrefix("treino_"),
        "C8 o aviso usa prefixo próprio (treino_), não workout",
        "\(RegrasDeConclusao.idDoAviso)")

// C9 — o texto não promete resultado nem elogia (Regra 3.1).
let proibidas = ["parabéns", "bora", "arrasou", "queimou", "emagrec", "incrível", "continue assim"]
let textoDoAviso = (RegrasDeConclusao.tituloDoAviso + " " +
                    RegrasDeConclusao.corpoDoAviso(ResumoDoTreino(nomeDoTreino: "X", concluidos: 2, total: 2, duracaoTexto: "11 min"))).lowercased()
confere(!proibidas.contains(where: { textoDoAviso.contains($0) }),
        "C9 o aviso não promete resultado nem elogia",
        "\(textoDoAviso)")

// C10/C11 — A GRAVAÇÃO DO DIA, sem AppModel. Era isto que não acontecia
// quando a última série era concluída pela tela bloqueada.
let nomeHist = "teste.treino.historico.alma"
UserDefaults().removePersistentDomain(forName: nomeHist)
let hist = UserDefaults(suiteName: nomeHist)!
confere(RegistroDoDiaDeTreino.gravar(dia: "2026-09-08", em: hist),
        "C10 grava o dia em workoutDays sem passar pelo AppModel")
let gravado = hist.array(forKey: "workoutDays") as? [String]
confere(gravado == ["2026-09-08"],
        "C11 e no MESMO formato que o AppModel lê (array de String)",
        "\(String(describing: gravado))")
confere(RegistroDoDiaDeTreino.gravar(dia: "2026-09-08", em: hist)
        && (hist.array(forKey: "workoutDays") as? [String])?.count == 1,
        "C12 gravar duas vezes o mesmo dia não duplica")

// C13 — ☠️ escrita que NÃO pega devolve false. É o que impede `logRegistrado`
// de ser marcado quando o dia não foi gravado — senão o dia se perderia e a
// rede de segurança (o garantirSessao) ficaria desarmada.
confere(!RegistroDoDiaDeTreino.gravar(dia: "2026-09-09", em: DiscoQueNaoGrava(suiteName: nomeHist)!),
        "C13 escrita que não pega devolve false (não marca logRegistrado)")
confere(!RegistroDoDiaDeTreino.gravar(dia: "2026-09-09", em: nil),
        "C14 sem store acessível → false, e nada se perde em silêncio")
UserDefaults().removePersistentDomain(forName: nomeHist)

// C15 — CONTROLE POSITIVO. Se a comparação de `PlanoDeConclusao` não
// distinguisse os casos, C1..C7 seriam decorativas.
confere(c3 != c5,
        "C15 controle positivo: a comparação ENXERGA tela ≠ card+aviso",
        "✗✗ ASSERÇÃO CEGA")

// ═══════════════════════════════════════════════════════════════════════════
print("\n─────────────────────────────")
print("passou: \(passou) · falhou: \(falhou.count)")
print("""
O QUE ESTE ARNÊS **NÃO** COBRE, declarado:
  · que a View chame `planoDeAviso` nos ganchos certos — é auditoria de
    simulador, não isto;
  · que o `UNUserNotificationCenter` receba e cumpra o pedido, nem que o
    aviso chegue com o telefone travado (só existe no aparelho);
  · nenhuma View, nenhum ActivityKit, nenhum botão.
A lacuna DIMINUIU com a família A — não fechou.
""")
if !falhou.isEmpty { print("VERMELHO: \(falhou)"); exit(1) }
print("VERDE"); exit(0)
