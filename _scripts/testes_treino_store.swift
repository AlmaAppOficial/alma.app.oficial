// testes_treino_store.swift
// Alma — o treino EM CURSO exercitado FORA do simulador.
//
// Compila o código de produção (`Exercicio.swift`, `TreinoEmCurso.swift`,
// `TreinoStore.swift`) com `swiftc` e prova, cada família com mutação em
// `mutacao_treino_store.sh`:
//
//   K · A SESSÃO SOBREVIVE AO KILL — lida de volta por OUTRA instância do
//       store sobre o mesmo `UserDefaults`, como o app reaberto depois de o
//       sistema matá-lo. Nunca pelo cache da instância que gravou.
//   R · o descanso conta pelo RELÓGIO DE PAREDE: reaberto 20 s depois faltam
//       40; reaberto 10 min depois já está exercitando.
//   M · a máquina de estados: pular não conta, concluída no fim, log uma vez.
//   L · MIGRAÇÃO — o JSON que a forma v1 gravaria (sem `seriesAnotadas`,
//       `logRegistrado`, `descansoTerminaEm`) abre com os padrões. Com controle
//       positivo: sem `sessaoId` ou sem exercícios NÃO abre — é o que dá
//       sentido ao teste.
//   P · PARIDADE com o Android: a chave e os nomes de campo do JSON são os
//       mesmos de `TreinoStore.kt`, e as datas são ms de época.
//   C · canário: a ida-e-volta enxerga um campo trocado.
//
// Rodar:  _scripts/rodar_testes_treino_store.sh
// Saída:  0 = verde · 1 = vermelho

import Foundation

var passou = 0
var falhou: [String] = []

func confere(_ ok: Bool, _ nome: String, _ observado: @autoclosure () -> String = "") {
    if ok { passou += 1; print("  ✓ \(nome)") }
    else { falhou.append(nome); print("  ✗ \(nome) — OBSERVADO: \(observado())") }
}

@MainActor
func rodar() {
// Domínio isolado: não encosta nos dados de ninguém.
let suite = "teste.treinostore.alma"
UserDefaults().removePersistentDomain(forName: suite)
guard let disco = UserDefaults(suiteName: suite) else {
    print("✗✗ não consegui criar a suíte de teste"); exit(1)
}

let T0: Int64 = 1_757_000_000_000
func ex(_ nome: String, _ sets: Int, _ reps: String) -> Exercise {
    Exercise(name: nome, sets: sets, reps: reps, equipment: .barra, muscle: "Peito",
             symbol: "dumbbell.fill", instructions: ["Passo 1"])
}
let treino = [ex("Supino com halteres", 3, "10 reps"), ex("Tríceps na polia", 2, "12 reps")]

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ K · SOBREVIVE AO KILL ═══")

let antes = TreinoStore(store: disco)
antes.iniciar(nomeDoTreino: "Peito e tríceps", exerciciosVestidos: treino, agora: T0, sessaoId: "S-1")
antes.completarSerie(agora: T0 + 30_000)      // série 1 feita → descanso
antes.anotouSerie()

// "Kill": memória nova, disco igual.
let depois = TreinoStore(store: disco)
if let v = depois.emCurso {
    confere(v.sessaoId == "S-1", "K1 sessaoId sobrevive")
    confere(v.treinoNome == "Peito e tríceps", "K2 nome do treino")
    confere(v.exercicios.count == 2 && v.exercicios[0].slug == "supino-com-halteres" && v.exercicios[0].series == 3,
            "K3 snapshot dos exercícios (slug, séries)", "\(v.exercicios)")
    confere(v.comecouEm == T0, "K4 comecouEm em ms", "\(v.comecouEm)")
    confere(v.indice == 0 && v.serie == 2 && v.fase == .descansando, "K5 índice/série/fase", "\(v.indice) \(v.serie) \(v.fase)")
    confere(v.seriesAnotadas == 1 && v.logRegistrado == false, "K6 seriesAnotadas/logRegistrado")
} else {
    confere(false, "K0 a sessão tem de estar no disco", "nil")
}

antes.encerrar()
confere(disco.data(forKey: "treinoEmCurso") == nil, "K7 encerrar apaga a chave")
confere(TreinoStore(store: disco).emCurso == nil, "K8 instância nova não vê sessão")

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ R · DESCANSO PELO RELÓGIO ═══")

TreinoStore(store: disco).iniciar(nomeDoTreino: "Peito e tríceps", exerciciosVestidos: treino, agora: T0, sessaoId: "S-3")
TreinoStore(store: disco).completarSerie(agora: T0)          // descanso até T0 + 60 s

let aos20 = TreinoStore(store: disco)
aos20.sincronizar(agora: T0 + 20_000)
confere(aos20.emCurso?.fase == .descansando, "R1 aos 20 s ainda descansa")
confere(aos20.emCurso?.segundosDeDescansoRestantes(agora: T0 + 20_000) == 40, "R2 faltam 40, não 60",
        "\(aos20.emCurso?.segundosDeDescansoRestantes(agora: T0 + 20_000) ?? -1)")

let aos600 = TreinoStore(store: disco)
aos600.sincronizar(agora: T0 + 600_000)
confere(aos600.emCurso?.fase == .exercitando, "R3 aos 10 min já exercita (descanso venceu com o app morto)",
        "\(String(describing: aos600.emCurso?.fase))")
confere(aos600.emCurso?.descansoTerminaEm == nil, "R4 instante do descanso limpo")
confere(aos600.emCurso?.serie == 2 && aos600.emCurso?.indice == 0, "R5 continua na série 2 do mesmo exercício")

aos600.completarSerie(agora: T0); aos600.pularDescanso()
confere(aos600.emCurso?.descansoTerminaEm == nil && aos600.emCurso?.fase == .exercitando, "R6 pular descanso limpa o instante")

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ M · MÁQUINA DE ESTADOS ═══")

let m = TreinoStore(store: disco)
m.iniciar(nomeDoTreino: "Peito e tríceps", exerciciosVestidos: treino, agora: T0, sessaoId: "S-5")
m.completarSerie(agora: T0); m.pularDescanso()
m.completarSerie(agora: T0); m.pularDescanso()
m.completarSerie(agora: T0)                    // supino feito → tríceps
confere(m.emCurso?.indice == 1 && m.emCurso?.concluidos == 1 && m.emCurso?.serie == 1, "M1 3 séries → próximo exercício, 1 concluído",
        "\(String(describing: m.emCurso))")
m.pularExercicio()                             // tríceps pulado → NÃO conta
confere(m.emCurso?.fase == .concluida, "M2 último exercício pulado → concluída")
confere(m.emCurso?.concluidos == 1, "M3 pular não conta como feito", "\(m.emCurso?.concluidos ?? -1)")
confere(m.marcarLogRegistrado() == true, "M4 log: primeira vez grava")
confere(m.marcarLogRegistrado() == false, "M5 log: segunda vez não")
confere(TreinoStore(store: disco).marcarLogRegistrado() == false, "M6 log: depois do kill continua marcado")
confere(m.emCurso?.duracaoRealMin(agora: T0 + 15 * 60_000 + 5_000) == 15, "M7 duração medida, 15 min")
confere(m.emCurso?.duracaoRealMin(agora: T0) == 1, "M8 duração com piso 1")

m.iniciar(nomeDoTreino: "Pernas", exerciciosVestidos: treino, agora: T0, sessaoId: "S-6")
confere(m.emCurso?.sessaoId == "S-6" && m.emCurso?.treinoNome == "Pernas", "M9 iniciar outro substitui")
m.encerrar()

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ L · MIGRAÇÃO ═══")

let jsonAntigo = """
{"sessaoId":"S-antiga","treinoId":3,"treinoNome":"Costas",
 "exercicios":[{"slug":"remada-curvada","nome":"Remada curvada","series":4,"reps":"8 reps"}],
 "comecouEm":\(T0),"indice":0,"serie":2,"fase":"EXERCITANDO","concluidos":0}
"""
disco.set(jsonAntigo.data(using: .utf8), forKey: "treinoEmCurso")
if let v = TreinoStore(store: disco).emCurso {
    confere(v.sessaoId == "S-antiga" && v.serie == 2, "L1 formato v1 abre")
    confere(v.seriesAnotadas == 0 && v.logRegistrado == false && v.descansoTerminaEm == nil,
            "L2 campos novos recebem o padrão")
} else {
    confere(false, "L1 formato v1 abre", "nil — campo novo virou obrigatório?")
}
// Controle positivo: sem o essencial NÃO abre.
let semSessao = jsonAntigo.replacingOccurrences(of: "\"sessaoId\":\"S-antiga\",", with: "")
confere(TreinoStore.decodificar(semSessao.data(using: .utf8)!) == nil, "L3 controle positivo: sem sessaoId não abre")
let semExercicios = jsonAntigo.replacingOccurrences(
    of: "[{\"slug\":\"remada-curvada\",\"nome\":\"Remada curvada\",\"series\":4,\"reps\":\"8 reps\"}]", with: "[]")
confere(TreinoStore.decodificar(semExercicios.data(using: .utf8)!) == nil, "L4 controle positivo: sem exercícios não abre")
let semSlug = jsonAntigo.replacingOccurrences(of: "\"slug\":\"remada-curvada\",", with: "")
confere(TreinoStore.decodificar(semSlug.data(using: .utf8)!)?.exercicios.first?.slug == "remada-curvada",
        "L5 exercício sem slug recebe o slug do nome")
disco.removeObject(forKey: "treinoEmCurso")

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ P · PARIDADE COM O ANDROID ═══")

let p = TreinoEmCurso.comecando(nomeDoTreino: "Peito e tríceps", exerciciosVestidos: treino, agora: T0, sessaoId: "S-9")
    .completandoSerie(agora: T0 + 5_000).comSerieAnotada()
if let d = TreinoStore.codificar(p),
   let obj = try? JSONSerialization.jsonObject(with: d) as? [String: Any] {
    let chavesAndroid: Set<String> = ["sessaoId", "treinoId", "treinoNome", "exercicios", "comecouEm",
                                      "indice", "serie", "fase", "concluidos", "descansoTerminaEm",
                                      "seriesAnotadas", "logRegistrado"]
    // [2026-09-07] O iOS ANDOU NA FRENTE, e isto é dívida declarada, não
    // acidente. Os cinco campos abaixo entraram com o botão da tela bloqueada
    // (a camada de dois escritores) e AINDA NÃO EXISTEM no `TreinoEmCurso.kt`.
    //
    // Esta asserção ficou VERMELHA quando eles entraram — foi ela que obrigou
    // esta anotação a ser escrita, que é exatamente o trabalho dela. Ela
    // continua estrita: uma SEXTA chave nova reprova de novo.
    //
    // Enquanto o Android não os adotar, um treino começado num aparelho e
    // continuado no outro perde o contador de edição e o pedido de encerrar —
    // não corrompe nada (todos são `decodeIfPresent` com padrão dos dois
    // lados), mas o Android não terá botões. Ver a dívida no cabeçalho de
    // `TreinoEmCurso.swift` e em DESENHO_ESTADO_TREINO_20260907.md §6.
    let chavesIOSAdiante: Set<String> = ["versaoDoFormato", "relogioDeEdicao", "ultimaEdicaoEm",
                                         "ultimoEditor", "confirmandoEncerrarDesde"]
    confere(chavesAndroid.isSubset(of: Set(obj.keys)),
            "P1a nenhuma chave do TreinoEmCurso.kt sumiu",
            "faltando: \(chavesAndroid.subtracting(Set(obj.keys)))")

    // ⚠️ Para a P1b o fixture precisa ter os CINCO campos preenchidos.
    // O encoder sintetizado usa `encodeIfPresent` em opcional: com
    // `ultimaEdicaoEm`, `ultimoEditor` e `confirmandoEncerrarDesde` em `nil`,
    // as chaves simplesmente não aparecem no JSON — e a asserção acusaria
    // ausência achando que era divergência. Foi o que aconteceu na primeira
    // versão desta asserção (07/09): vermelho por fixture pobre, não por
    // defeito. Por isso este segundo fixture passa por `aplicar`, que é o
    // único caminho que preenche os três de uma vez.
    var pCompleto = p
    pCompleto.confirmandoEncerrarDesde = nil
    let comando = ComandoDeTreino.pedirEncerrar(pCompleto.marcador)
    if case .aplicado(let armado) = aplicar(comando, sobre: pCompleto, agora: T0 + 9_000, editor: "aovivo"),
       let dCompleto = TreinoStore.codificar(armado),
       let objCompleto = try? JSONSerialization.jsonObject(with: dCompleto) as? [String: Any] {
        confere(Set(objCompleto.keys) == chavesAndroid.union(chavesIOSAdiante),
                "P1b com os 5 campos preenchidos, o JSON tem EXATAMENTE as chaves declaradas — nem uma sexta",
                "\(Set(objCompleto.keys).symmetricDifference(chavesAndroid.union(chavesIOSAdiante)))")
    } else {
        confere(false, "P1b não consegui armar o fixture completo", "aplicar não devolveu .aplicado")
    }
    confere((obj["comecouEm"] as? Int64) == T0, "P2 comecouEm em ms de época (não segundos desde 2001)", "\(String(describing: obj["comecouEm"]))")
    confere((obj["descansoTerminaEm"] as? Int64) == T0 + 65_000, "P3 descansoTerminaEm em ms")
    confere((obj["fase"] as? String) == "DESCANSANDO", "P4 fase com o rawValue do Kotlin")
    let e0 = (obj["exercicios"] as? [[String: Any]])?.first
    confere(Set(e0?.keys.map { $0 } ?? []) == ["slug", "nome", "series", "reps"], "P5 chaves do exercício", "\(String(describing: e0?.keys))")
} else {
    confere(false, "P0 codifica", "nil")
}

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ C · CANÁRIO ═══")

let original = TreinoEmCurso.comecando(nomeDoTreino: "X", exerciciosVestidos: treino, agora: T0, sessaoId: "S-10")
if let d = TreinoStore.codificar(original), let volta = TreinoStore.decodificar(d) {
    confere(volta == original, "C1 ida-e-volta preserva")
    let trocado = String(data: d, encoding: .utf8)!.replacingOccurrences(of: "\"serie\":1", with: "\"serie\":3")
    let voltaTrocada = TreinoStore.decodificar(trocado.data(using: .utf8)!)
    confere(voltaTrocada != nil && voltaTrocada != original && voltaTrocada?.serie == 3,
            "C2 canário: a ida-e-volta ENXERGA um campo trocado", "✗✗ CANÁRIO CEGO")
} else {
    confere(false, "C0 codifica/decodifica", "nil")
}

UserDefaults().removePersistentDomain(forName: suite)
}

MainActor.assumeIsolated { rodar() }


print("\n─────────────────────────────")
print("passou: \(passou) · falhou: \(falhou.count)")
if !falhou.isEmpty { print("VERMELHO: \(falhou)"); exit(1) }
print("VERDE"); exit(0)
