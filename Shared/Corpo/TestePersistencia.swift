// TestePersistencia.swift
// Alma — Corpo · prova de que o dado sobrevive ao fechamento do app
//
// [2026-08-03] A revisão independente marcou como NÃO VERIFICADO a persistência
// com o app reaberto, e observou algo mais grave: o teste, do jeito que estava,
// teria sido enganoso. As séries (peso, calorias, treinos) só existiam porque o
// seed de DEBUG as criava — nenhum caminho de produção escrevia nelas (B3).
//
// Agora que os produtores existem, este harness exercita o ciclo completo:
//
//   1. cria um AppModel novo num domínio isolado;
//   2. mexe SÓ no que a interface mexe (peso, refeição, água, treino) —
//      nunca escreve direto nas coleções derivadas;
//   3. DESTRÓI o model, simulando o app sendo fechado;
//   4. cria outro do zero e confere se o dado voltou.
//
// Se um produtor for desligado, ou se alguém repetir o erro de gravar sem ler,
// este teste falha em voz alta. Roda com `-testePersistencia 1`, só em DEBUG.

#if DEBUG
import Foundation

enum TestePersistencia {

    private static let suite = "teste.persistencia.alma"

    static var ligado: Bool {
        UserDefaults.standard.bool(forKey: "testePersistencia")
    }

    @MainActor
    static func executar() {
        guard ligado else { return }

        func log(_ t: String) { NSLog("%@", "[PERSIST] " + t) }

        // Domínio isolado: não encosta nos dados de quem estiver usando o app.
        UserDefaults().removePersistentDomain(forName: suite)
        guard let store = UserDefaults(suiteName: suite) else {
            log("não consegui criar a suite de teste")
            return
        }

        var falhas = 0
        func confere(_ ok: Bool, _ nome: String, _ detalhe: String = "") {
            if ok { log("ok    \(nome)") }
            else { falhas += 1; log("FALHA \(nome) \(detalhe)") }
        }

        log("───── ciclo 1: gravando pelos caminhos de produção ─────")

        // Escopo fechado: ao sair, o model é liberado — o app "fechou".
        do {
            let m = AppModel(store: store)

            // Peso: só mexe na propriedade que a tela de medidas mexe.
            m.weightKg = 80.0
            m.heightCm = 178
            m.ageYears = 38

            // Refeição: acrescenta e marca como feita, exatamente como o fluxo
            // "Adicionar alimento" + toque no check da Dieta.
            m.meals.append(Meal(type: .cafe, name: "Teste", kcal: 500,
                                protein: 30, carbs: 40, fat: 15, done: true))

            // Água: pelo mesmo método que o botão "250 ml" chama.
            m.addWater(250)
            m.addWater(500)

            // Treino: pelo mesmo caminho que a conclusão da sessão usa.
            m.workoutDays.insert(CorpoInsightsEngine.chaveDia(Date()))

            // Restrições: o campo novo da tela de avaliação.
            m.dietaryRestrictions = "alergia a amendoim"

            log("gravado: peso 80, 1 refeição de 500 kcal, 750 ml, 1 treino, 1 restrição")
        }

        log("───── ciclo 2: app reaberto, model novo do zero ─────")

        let m2 = AppModel(store: store)

        confere(m2.weightKg == 80.0, "peso sobreviveu", "veio \(m2.weightKg)")
        confere(m2.kcalConsumed == 500, "refeição sobreviveu", "veio \(m2.kcalConsumed) kcal")
        confere(m2.waterMl == 750, "água sobreviveu", "veio \(m2.waterMl) ml")
        confere(m2.workoutDays.contains(CorpoInsightsEngine.chaveDia(Date())),
                "treino sobreviveu", "dias: \(m2.workoutDays)")
        confere(m2.dietaryRestrictions == "alergia a amendoim",
                "restrição alimentar sobreviveu", "veio '\(m2.dietaryRestrictions)'")

        // As séries derivadas — o coração do bug B3. Elas não foram escritas
        // diretamente em momento nenhum: têm de existir porque os PRODUTORES as
        // alimentaram quando peso e refeição mudaram.
        confere(!m2.weightLog.isEmpty,
                "série de peso foi PRODUZIDA (não escrita à mão)",
                "\(m2.weightLog.count) ponto(s)")
        confere(m2.kcalByDay[CorpoInsightsEngine.chaveDia(Date())] == 500,
                "calorias do dia foram PRODUZIDAS ao marcar a refeição",
                "mapa: \(m2.kcalByDay)")

        log("───── o que a IA recebe depois de reabrir ─────")
        let snap = CorpoContextSnapshot.atual(model: m2)
        for (nome, linha) in [("alimentação", snap.linhaAlimentacao),
                              ("água", snap.linhaAgua),
                              ("treino", snap.linhaTreino),
                              ("peso", snap.linhaPeso),
                              ("perfil", snap.linhaPerfil)] {
            log("\(nome): \(linha ?? "— sem registro")")
        }
        confere(snap.linhaTreino != nil, "linha de treino chega à IA (era inatingível)")
        confere(snap.linhaPerfil?.contains("amendoim") == true, "alergia chega à IA")

        log("───── água: o reset do dia novo (bug B4) ─────")
        // Carimba ontem e força o ramo de "novo dia".
        store.set(Calendar.current.date(byAdding: .day, value: -1, to: Date()), forKey: "lastWaterDate")
        let m3 = AppModel(store: store)
        confere(m3.waterMl == 0, "água zerou no dia novo", "veio \(m3.waterMl) ml")
        // A instância seguinte NO MESMO DIA não pode ressuscitar o valor.
        let m4 = AppModel(store: store)
        confere(m4.waterMl == 0,
                "água NÃO ressuscita numa segunda instância do mesmo dia",
                "veio \(m4.waterMl) ml")

        log("───── dieta: a virada do dia (defeito 07/08) ─────")
        //
        // O DEFEITO: "entrei hoje no Corpo e fui em Dieta, e os dados de ontem
        // ainda continuam lá."
        //
        // `loadMealsForToday` SEMPRE esteve correta — a comparação de data nunca
        // teve defeito. O problema era o GATILHO: o único lugar que a chamava era
        // o `init`, e o `AppModel` do Corpo é `@StateObject` de `CorpoModuleView`.
        // Quem deixa o app em segundo plano a noite toda nunca constrói um
        // `AppModel` novo — e nunca via o dia virar.
        //
        // Nada disto é sobre fuso horário. O Assis está em Lisboa e o fuso das
        // máquinas dele está CORRETO (ver a regra 🇵🇹 no CLAUDE.md).

        // Ontem à noite a pessoa registrou o jantar.
        let ontemANoite = Calendar.current.date(byAdding: .day, value: -1, to: Date())!
        let jantar = [Meal(type: .jantar, name: "Jantar de ontem", kcal: 700,
                           protein: 40, carbs: 60, fat: 20, done: true)]
        store.set(try! JSONEncoder().encode(jantar), forKey: AppModel.mealsKey)
        store.set(ontemANoite, forKey: AppModel.mealsDateKey)

        // O app NÃO foi reaberto — a instância de ontem continua viva.
        let mDia = AppModel(store: store)
        mDia.reavaliarDiaAtual()

        confere(mDia.meals.allSatisfy { $0.kcal == 0 && !$0.done },
                "dieta zera na virada do dia SEM reabrir o app",
                "veio \(mDia.meals.map(\.kcal))")

        // ANTI-LAVAGEM: `persistMeals` carimba `mealsDate = Date()` a cada
        // mudança. Sem o reset acima, tocar numa refeição de ontem regravaria o
        // dado velho COM A DATA DE HOJE — legitimado no disco, sobrevivendo até
        // a reinstalação. Depois do reset, não há o que lavar.
        if let primeira = mDia.meals.first { mDia.toggleMeal(primeira) }
        let mDepois = AppModel(store: store)
        confere(mDepois.meals.allSatisfy { $0.kcal == 0 },
                "refeição de ontem NÃO ressuscita com carimbo de hoje",
                "veio \(mDepois.meals.map(\.kcal))")

        // Idempotência: chamar de novo no MESMO dia não pode apagar o que a
        // pessoa acabou de registrar. Usa o mesmo caminho da interface
        // (`meals.append`, como em AddFoodView.swift:488).
        let mHoje = AppModel(store: store)
        mHoje.meals.append(Meal(type: .cafe, name: "Ovos · 100 g", kcal: 200,
                                protein: 14, carbs: 2, fat: 15, done: true))
        let kcalAntes = mHoje.meals.reduce(0) { $0 + $1.kcal }
        mHoje.reavaliarDiaAtual()
        confere(mHoje.meals.reduce(0) { $0 + $1.kcal } == kcalAntes,
                "reavaliar no MESMO dia não apaga o que foi registrado hoje",
                "antes \(kcalAntes), depois \(mHoje.meals.reduce(0) { $0 + $1.kcal })")

        // CANÁRIO (regra 2 do CLAUDE.md): um caso que TEM de reprovar se o
        // detector estiver cego. Refeição carimbada com HOJE deve SOBREVIVER —
        // se este zerar junto, o reset está zerando tudo indiscriminadamente e
        // as asserções acima não significam nada.
        store.set(try! JSONEncoder().encode(jantar), forKey: AppModel.mealsKey)
        store.set(Date(), forKey: AppModel.mealsDateKey)
        let mCanario = AppModel(store: store)
        mCanario.reavaliarDiaAtual()
        let canarioSobreviveu = mCanario.meals.contains { $0.kcal == 700 }
        if canarioSobreviveu {
            log("✓ detector vivo — refeição de HOJE sobreviveu ao reavaliar")
        } else {
            falhas += 1
            log("✗✗ DETECTOR CEGO — o reset zerou até o dado de HOJE.")
            log("   O resultado inteiro deste bloco está descartado.")
        }

        // ═══════════════════════════════════════════════════════════════════
        // PLANO DO SCAN NA DIETA — a virada do dia com plano aplicado
        //
        // [2026-09-06 — DEFEITO fotografado pelo Assis às 8:01]
        // "Plano aplicado à Dieta e ao Treino ✓" na Saúde, e "Toque em + para
        // adicionar alimentos" na Dieta.
        //
        // A REGRA (prefixo, ids, macros, aplicar, desfazer) é exercitada em
        // `_scripts/testes_plano_na_dieta.swift`, com seis mutações. O que ESTE
        // bloco prova é o outro lado, que só existe dentro do app: que o
        // `AppModel` grava o MODELO do dia e que `reavaliarDiaAtual` semeia a
        // partir dele. Sem isto, a regra estaria certa e a tela continuaria
        // vazia — que é exatamente o que aconteceu.
        //
        // `MockAIPlanService` para não depender de rede; é o mesmo caminho que
        // o `SmokeTestTelas` usa (serviço → `applyPlan`), nada montado à mão.
        log("───── dieta: o plano do scan sobrevive à virada do dia ─────")

        var plano: ScanResult?
        let esperaPlano = DispatchSemaphore(value: 0)
        Task.detached {
            plano = try? await MockAIPlanService().analyze(
                ScanInput(weightKg: 78, heightCm: 178, ageYears: 34, bodyFat: 18,
                          goal: Goal.ganhar.rawValue, frontPhoto: nil, sidePhoto: nil))
            esperaPlano.signal()
        }
        _ = esperaPlano.wait(timeout: .now() + 10)

        if let plano {
            // Estado inicial: um dia comum, com a pessoa já tendo comido algo.
            UserDefaults().removePersistentDomain(forName: suite)
            let mP = AppModel(store: store)
            mP.customKcalGoal = 2100          // a meta que ELA digitou, antes do plano
            let comidoAntes = Meal(type: .lanche, name: "Banana · 120 g", kcal: 105,
                                   protein: 1, carbs: 27, fat: 0, done: true)
            mP.meals.append(comidoAntes)

            mP.applyPlan(plano)

            // (a) APLICAR NÃO APAGA FATO — o defeito nº 2, o mais caro.
            confere(mP.meals.contains(where: { $0.id == comidoAntes.id && $0.done }),
                    "o que ela já tinha comido SOBREVIVE ao aplicar o plano",
                    "veio \(mP.meals.map(\.name))")
            confere(mP.meals.contains(where: { PlanoNaDieta.ehDoPlano($0) }),
                    "as refeições do plano entraram no diário de hoje")
            confere(mP.planoAplicado, "planoAplicado é verdadeiro pela PRESENÇA")

            // (b) A VIRADA DO DIA — o defeito nº 1, o que ele fotografou.
            store.set(Calendar.current.date(byAdding: .day, value: -1, to: Date()),
                      forKey: AppModel.mealsDateKey)
            let mAmanha = AppModel(store: store)
            mAmanha.reavaliarDiaAtual()
            let doPlanoAmanha = mAmanha.meals.filter { PlanoNaDieta.ehDoPlano($0) }
            confere(doPlanoAmanha.count == 4,
                    "no dia seguinte a Dieta NASCE com o plano (era aqui que ele morria)",
                    "veio \(mAmanha.meals.map { "\($0.name) \($0.kcal)kcal" })")
            confere(doPlanoAmanha.allSatisfy { !$0.done },
                    "e nasce como sugestão, não como comida de ontem")
            confere(mAmanha.meals.allSatisfy { $0.kcal > 0 },
                    "nenhum modelo vazio sobrou junto",
                    "veio \(mAmanha.meals.map(\.kcal))")

            // (b2) CANÁRIO da virada (regra 2 do CLAUDE.md): SEM plano
            // aplicado, a virada do dia tem de continuar zerando. Se este
            // passar como "ficou cheio", o reset foi desligado e (b) só está
            // medindo que nada mais zera nada.
            let mSemPlano = AppModel(store: store)
            mSemPlano.undoAppliedPlan()                     // tira o plano
            mSemPlano.meals.append(Meal(type: .jantar, name: "Sopa", kcal: 300,
                                        protein: 10, carbs: 30, fat: 8, done: false))
            store.set(Calendar.current.date(byAdding: .day, value: -1, to: Date()),
                      forKey: AppModel.mealsDateKey)
            let mCanarioPlano = AppModel(store: store)
            mCanarioPlano.reavaliarDiaAtual()
            if mCanarioPlano.meals.allSatisfy({ $0.kcal == 0 }) {
                log("✓ detector vivo — SEM plano, a virada do dia continua zerando")
            } else {
                falhas += 1
                log("✗✗ DETECTOR CEGO — a virada não zera mais nem sem plano.")
                log("   O resultado do bloco do plano está descartado.")
            }

            // (c) DESFAZER devolve o estado anterior — o defeito nº 3.
            UserDefaults().removePersistentDomain(forName: suite)
            let mU = AppModel(store: store)
            mU.customKcalGoal = 2100
            mU.applyPlan(plano)
            confere(mU.customKcalGoal == plano.plan.dailyKcal,
                    "a meta passou a ser a do plano",
                    "veio \(mU.customKcalGoal ?? -1)")
            // ela come o almoço do plano antes de desfazer
            if let almoco = mU.meals.first(where: { $0.type == .almoco }) { mU.toggleMeal(almoco) }
            let kcalDoAlmoco = mU.meals.first { $0.type == .almoco }?.kcal ?? 0
            mU.undoAppliedPlan()

            confere(mU.customKcalGoal == 2100,
                    "desfazer devolve a meta MANUAL de antes (era `= nil`)",
                    "veio \(mU.customKcalGoal ?? -1)")
            confere(!mU.meals.contains(where: { PlanoNaDieta.ehDoPlano($0) }),
                    "desfazer tira as refeições do plano")
            confere(mU.meals.contains(where: { $0.done && $0.kcal == kcalDoAlmoco }),
                    "mas o almoço que ela COMEU fica, como registro comum",
                    "veio \(mU.meals.map { "\($0.name) done=\($0.done)" })")
            confere(!mU.planoAplicado, "e o plano não conta mais como aplicado")

            // (d) Depois de desfazer, a virada do dia volta ao comportamento
            // de sempre — o modelo do plano foi mesmo esquecido.
            store.set(Calendar.current.date(byAdding: .day, value: -1, to: Date()),
                      forKey: AppModel.mealsDateKey)
            let mDepoisDoUndo = AppModel(store: store)
            mDepoisDoUndo.reavaliarDiaAtual()
            confere(mDepoisDoUndo.meals.allSatisfy { $0.kcal == 0 },
                    "depois de desfazer, o dia novo volta a nascer vazio",
                    "veio \(mDepoisDoUndo.meals.map(\.kcal))")
        } else {
            falhas += 1
            log("FALHA plano do scan: MockAIPlanService não devolveu resultado")
        }

        UserDefaults().removePersistentDomain(forName: suite)
        log(falhas == 0 ? "───── TUDO PASSOU ─────" : "───── \(falhas) FALHA(S) ─────")
    }
}
#endif
