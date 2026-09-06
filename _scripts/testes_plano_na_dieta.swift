// testes_plano_na_dieta.swift — a regra do plano do scan na Dieta, exercitada
// contra `Shared/Corpo/PlanoNaDieta.swift` (produção). Sem cópia, sem simulador.
//
// Rodar:  ./_scripts/mutacao_plano_na_dieta.sh
// Ou só:  xcrun swiftc -O Shared/Corpo/UnidadeDeMedida.swift \
//              Shared/Corpo/Refeicao.swift Shared/Corpo/PlanoNaDieta.swift \
//              _scripts/testes_plano_na_dieta.swift -o /tmp/testes_plano && /tmp/testes_plano
//
// Quatro famílias, e as quatro nasceram de defeitos reais:
//
//   P0..P2 · O FORMATO ANTIGO ATRAVESSA. `Meal` vive em `UserDefaults` e
//            `loadMealsForToday` decodifica com `try?`. Um campo novo
//            não-opcional apagaria o diário de todo mundo em silêncio — é a
//            restrição que este trabalho tinha de respeitar, e P2 prova que a
//            refeição do plano NÃO acrescentou campo nenhum ao disco.
//
//   P3..P6 · AS REFEIÇÕES DO PLANO. Prefixo, ids estáveis, a conta de macros do
//            iOS/Android, o rótulo que não casa.
//
//   P7..P11 · APLICAR NÃO APAGA FATO. `applyPlan` fazia `meals = plan.meals...`
//            e o que a pessoa tinha comido hoje sumia.
//
//   P12..P16 · DESFAZER DEVOLVE O ANTERIOR. `undoAppliedPlan` zerava tudo.
//
// CANÁRIOS: P0, P7c e P13c. O primeiro prova que a armadilha do decoder existe
// e que este arquivo a enxerga; o segundo, que o comparador de "o comido
// sobreviveu" sabe reprovar; o terceiro, o mesmo para o desfazer. Se qualquer
// um passar, o resultado inteiro é descartado (regra 2 do CLAUDE.md).

import Foundation

@main
enum TestesPlanoNaDieta {
    nonisolated(unsafe) static var ok = 0
    nonisolated(unsafe) static var falhas: [String] = []

    static func checa(_ id: String, _ desc: String, _ passou: Bool, _ detalhe: String = "") {
        if passou { ok += 1; print("  ✓ \(id) \(desc)\(detalhe.isEmpty ? "" : " — \(detalhe)")") }
        else { falhas.append("\(id) \(desc) — \(detalhe)"); print("  ✗ \(id) \(desc) — \(detalhe)") }
    }

    /// O diário como está gravado HOJE no aparelho de quem já usa o app — o
    /// formato que existia ANTES deste trabalho, com o `rawValue` de `MealType`
    /// que sempre esteve lá e sem `componentes`.
    static let jsonAntigo = """
    [{"id":"A1000000-0000-4000-8000-000000000001","type":"Café da manhã",
      "name":"Pão integral · 60 g","kcal":148,"protein":8,"carbs":25,"fat":2,"done":true},
     {"id":"A1000000-0000-4000-8000-000000000002","type":"Almoço",
      "name":"Frango · 250 g","kcal":413,"protein":78,"carbs":0,"fat":10,"done":false}]
    """.data(using: .utf8)!

    // O plano do scan, no vocabulário puro. Números do gerador local para
    // objetivo "ganhar", 80 kg — os mesmos quinhões 25/35/15/25 do Android.
    static let plano = NumerosDoPlano(kcalDiarias: 2800, proteinaG: 176,
                                      carboidratoG: 315, gorduraG: 78)
    static let refeicoes = [
        RefeicaoDoPlano(tipo: "Café da manhã", titulo: "Energia da manhã", kcal: 700,
                        itens: ["Ovos mexidos (3)", "Aveia com banana", "Pão integral", "Café"]),
        RefeicaoDoPlano(tipo: "Almoço", titulo: "Prato principal", kcal: 980,
                        itens: ["Arroz integral", "Feijão", "Frango grelhado", "Salada"]),
        RefeicaoDoPlano(tipo: "Lanche", titulo: "Lanche da tarde", kcal: 420,
                        itens: ["Iogurte natural", "Castanhas"]),
        RefeicaoDoPlano(tipo: "Jantar", titulo: "Jantar leve", kcal: 700,
                        itens: ["Omelete", "Legumes salteados"]),
    ]

    static func doPlano() -> [Meal] {
        PlanoNaDieta.refeicoesComoMeals(refeicoes: refeicoes, plano: plano)
    }

    /// Os quatro modelos vazios, cópia fiel de `AppModel.emptyMealTemplates()`.
    /// (Não dá para chamar a de lá: `Models.swift` arrasta o app inteiro.)
    static func modelosVazios() -> [Meal] {
        [MealType.cafe, .almoco, .lanche, .jantar].map {
            Meal(type: $0, name: "Adicione alimentos", kcal: 0, protein: 0,
                 carbs: 0, fat: 0, done: false)
        }
    }

    static func main() {
        print("═════ PLANO DO SCAN NA DIETA — contra o código de produção ═════")

        // ═══════════════════════════════════════════════════════════════════
        // P0 · CANÁRIO — a armadilha do campo novo existe, e este arquivo a vê.
        //
        // Se P0 PASSAR (o decoder ingênuo aceitar o JSON antigo), o método
        // deste bloco está cego e P1/P2 não medem nada.
        // ═══════════════════════════════════════════════════════════════════
        struct MealComCampoNovo: Codable {
            var id = UUID()
            let type: MealType
            let name: String
            let kcal: Int
            let protein: Int
            let carbs: Int
            let fat: Int
            var done: Bool
            var doPlano: Bool = false      // ← não-opcional: o que NÃO se fez
        }
        let ingenuo = try? JSONDecoder().decode([MealComCampoNovo].self, from: jsonAntigo)
        checa("P0", "CANÁRIO: campo novo não-opcional REPROVA o JSON antigo",
              ingenuo == nil,
              ingenuo == nil ? "keyNotFound como esperado"
                             : "decodificou \(ingenuo!.count) — CANÁRIO CEGO")

        // ═══════════════════════════════════════════════════════════════════
        // P1..P2 · O FORMATO ANTIGO ATRAVESSA, E O NOVO NÃO POLUI O DISCO.
        // ═══════════════════════════════════════════════════════════════════
        let velhas = try? JSONDecoder().decode([Meal].self, from: jsonAntigo)
        checa("P1", "o diário no formato ANTIGO continua decodificando",
              velhas?.count == 2, "veio \(velhas?.count ?? -1)")
        checa("P1b", "e nada se perde nele",
              velhas?.first?.kcal == 148 && velhas?.first?.done == true
                && velhas?.last?.name == "Frango · 250 g",
              "primeira: \(velhas?.first.map { "\($0.kcal) kcal done=\($0.done)" } ?? "—")")

        // A prova da restrição: a refeição do plano, gravada, tem EXATAMENTE
        // as chaves que um build antigo sabe ler. Se alguém acrescentar campo a
        // `Meal`, P2 fica vermelha antes de o dano chegar a um aparelho.
        let chavesAntigas: Set<String> = ["id", "type", "name", "kcal", "protein",
                                          "carbs", "fat", "done"]
        let gravada = try! JSONEncoder().encode([doPlano().first!])
        let chaves = Set((try! JSONSerialization.jsonObject(with: gravada)
                          as! [[String: Any]]).first!.keys)
        checa("P2", "a refeição do plano grava só as chaves do formato antigo",
              chaves == chavesAntigas, "gravou \(chaves.sorted())")

        // Ida e volta pelo disco, que é o caminho de `mealPlanModel`.
        let voltou = try? JSONDecoder().decode([Meal].self,
                                               from: try! JSONEncoder().encode(doPlano()))
        checa("P2b", "o modelo do dia sobrevive à ida e volta pelo disco",
              voltou == doPlano(), "voltou \(voltou?.count ?? -1)")

        // ═══════════════════════════════════════════════════════════════════
        // P3..P6 · AS REFEIÇÕES DO PLANO
        // ═══════════════════════════════════════════════════════════════════
        let meals = doPlano()
        checa("P3", "as quatro refeições viram Meal, uma por tipo",
              meals.count == 4
                && meals.map { $0.type } == [.cafe, .almoco, .lanche, .jantar],
              "\(meals.map { $0.type.rawValue })")
        checa("P3b", "todas com o prefixo, nenhuma marcada como comida",
              meals.allSatisfy(PlanoNaDieta.ehDoPlano) && !meals.contains { $0.done })
        checa("P3c", "ids distintos e estáveis entre duas montagens",
              Set(meals.map { $0.id }).count == 4
                && meals.map { $0.id } == doPlano().map { $0.id })

        checa("P4", "as kcal de cada refeição são as do plano",
              meals.map { $0.kcal } == refeicoes.map { $0.kcal })

        // A conta do iOS: `share = kcal da refeição / kcal do dia`, aplicada a
        // cada macro do dia. Arredondamento por refeição, então a soma fica a
        // até 2 g do total diário por macro — e o teste prende essa margem, não
        // uma folga genérica.
        let somaP = meals.reduce(0) { $0 + $1.protein }
        let somaC = meals.reduce(0) { $0 + $1.carbs }
        let somaG = meals.reduce(0) { $0 + $1.fat }
        checa("P5", "os macros somam os do dia, dentro da margem do arredondamento",
              abs(somaP - plano.proteinaG) <= 2 && abs(somaC - plano.carboidratoG) <= 2
                && abs(somaG - plano.gorduraG) <= 2,
              "P\(somaP)/\(plano.proteinaG) C\(somaC)/\(plano.carboidratoG) G\(somaG)/\(plano.gorduraG)")
        // E é QUINHÃO, não divisão igual: o café (700/2800 = 25%) tem de levar
        // 25% da proteína, não 25% por ser um de quatro. Com quatro refeições
        // de kcal diferentes, uma divisão igual daria outro número no almoço.
        checa("P5b", "o macro é o quinhão das kcal, não a divisão por quatro",
              meals[1].protein == Int((Double(plano.proteinaG) * 980.0 / 2800.0).rounded())
                && meals[1].protein != meals[0].protein,
              "almoço P\(meals[1].protein), café P\(meals[0].protein)")

        checa("P6", "o nome segue o formato do iOS, com o prefixo na frente",
              meals[0].name == "Plano · Energia da manhã — Ovos mexidos (3), Aveia com banana, Pão integral, Café",
              meals[0].name)
        checa("P6b", "rótulo que não casa cai em lanche",
              PlanoNaDieta.tipoDaRefeicao(
                RefeicaoDoPlano(tipo: "Ceia", titulo: "x", kcal: 1, itens: [])) == .lanche
              && PlanoNaDieta.tipoDaRefeicao(
                RefeicaoDoPlano(tipo: "Jantar", titulo: "x", kcal: 1, itens: [])) == .jantar)

        // ═══════════════════════════════════════════════════════════════════
        // P7..P11 · APLICAR NÃO APAGA FATO
        // ═══════════════════════════════════════════════════════════════════
        let comida = Meal(type: .cafe, name: "Aveia com frutas", kcal: 320,
                          protein: 12, carbs: 50, fat: 6, done: true)
        let sugestao = Meal(type: .almoco, name: "Frango grelhado + arroz", kcal: 600,
                            protein: 45, carbs: 60, fat: 15, done: false)
        let depois = PlanoNaDieta.aplicar(diario: [comida, sugestao], doPlano: meals)
        checa("P7", "o que a pessoa já comeu FICA ao aplicar o plano",
              depois.contains(comida), "\(depois.map { $0.name })")
        checa("P7b", "a sugestão que ela não comeu sai",
              !depois.contains(sugestao) && depois.count == 5)

        // CANÁRIO: se o comparador de "o comido sobreviveu" for cego, ele diria
        // que sobreviveu mesmo numa lista que não o contém.
        let semOComido = PlanoNaDieta.aplicar(diario: [sugestao], doPlano: meals)
        checa("P7c", "CANÁRIO: o comparador ACUSA quando o comido não está lá",
              !semOComido.contains(comida),
              semOComido.contains(comida) ? "COMPARADOR CEGO" : "acusou")

        checa("P8", "aplicar sobre os modelos vazios deixa só o plano",
              PlanoNaDieta.aplicar(diario: modelosVazios(), doPlano: meals) == meals)

        // ⚠️ De P9 em diante, cada aplicação chama `doPlano()` DE NOVO — que é
        // o que `applyPlan` faz a cada toque no botão. Reusar o mesmo array nos
        // dois lados esconde exatamente o que estas asserções existem para
        // pegar: se o id fosse recriado a cada montagem, um `meals` reusado
        // continuaria batendo consigo mesmo e a asserção passaria cega.
        // (Foi assim que a mutação M6 as pegou na primeira rodada.)
        checa("P9", "aplicar duas vezes NÃO duplica — e o id é o mesmo nas duas",
              PlanoNaDieta.aplicar(diario: PlanoNaDieta.aplicar(diario: modelosVazios(),
                                                                doPlano: doPlano()),
                                   doPlano: doPlano()) == doPlano())
        checa("P10", "reaplicar substitui as refeições não comidas do plano anterior",
              PlanoNaDieta.aplicar(diario: doPlano(), doPlano: doPlano()) == doPlano())

        // A exceção que impede dois ids iguais na `ForEach` da Dieta: se a
        // pessoa COMEU o café do plano, o café do plano novo não entra por cima.
        var cafeComido = doPlano()[0]; cafeComido.done = true
        let comCafeComido = PlanoNaDieta.aplicar(
            diario: [cafeComido] + doPlano().dropFirst(), doPlano: doPlano())
        checa("P11", "refeição do plano já comida ocupa o lugar da nova do mesmo tipo",
              comCafeComido.count == 4
                && Set(comCafeComido.map { $0.id }).count == 4
                && comCafeComido.contains(cafeComido),
              "\(comCafeComido.count) itens, \(Set(comCafeComido.map { $0.id }).count) ids")

        // ═══════════════════════════════════════════════════════════════════
        // P12..P16 · DESFAZER DEVOLVE O ANTERIOR
        // ═══════════════════════════════════════════════════════════════════
        let anterior = modelosVazios()
        let aplicado = PlanoNaDieta.aplicar(diario: anterior, doPlano: meals)
        let desfeito = PlanoNaDieta.desfazer(diario: aplicado, modeloAnterior: anterior)
        checa("P12", "desfazer tira o plano e devolve o modelo anterior",
              !desfeito.contains(where: PlanoNaDieta.ehDoPlano)
                && desfeito.map { $0.id } == anterior.map { $0.id },
              "\(desfeito.map { $0.name })")

        var almocoComido = meals[1]; almocoComido.done = true
        let comAlmoco = [meals[0], almocoComido, meals[2], meals[3]]
        let desfeito2 = PlanoNaDieta.desfazer(diario: comAlmoco, modeloAnterior: [])
        checa("P13", "refeição do plano que FOI comida vira registro comum",
              desfeito2.count == 1 && desfeito2[0].done
                && desfeito2[0].kcal == almocoComido.kcal
                && !PlanoNaDieta.ehDoPlano(desfeito2[0]),
              "\(desfeito2.map { $0.name })")
        checa("P13b", "e perde só o prefixo, não o resto do nome",
              desfeito2.first?.name == "Prato principal — Arroz integral, Feijão, Frango grelhado, Salada",
              desfeito2.first?.name ?? "—")

        // CANÁRIO do desfazer: a refeição do plano NÃO comida tem de sair. Se
        // este bloco disser que ela ficou, P13 mediu o nada.
        checa("P13c", "CANÁRIO: a do plano NÃO comida realmente sai",
              !desfeito2.contains(where: { $0.kcal == meals[0].kcal && $0.done == false }),
              desfeito2.count == 1 ? "só sobrou a comida" : "sobrou \(desfeito2.count)")

        var vazioComido = anterior[0]; vazioComido.done = true
        let desfeito3 = PlanoNaDieta.desfazer(
            diario: PlanoNaDieta.aplicar(diario: [vazioComido] + anterior.dropFirst(),
                                         doPlano: meals),
            modeloAnterior: anterior)
        checa("P14", "desfazer não duplica o que ela já tinha comido do modelo antigo",
              desfeito3.filter { $0.id == vazioComido.id }.count == 1
                && desfeito3.count == anterior.count,
              "\(desfeito3.count) itens")
        checa("P15", "sem modelo anterior, desfazer deixa a Dieta sem o plano e só",
              PlanoNaDieta.desfazer(diario: meals, modeloAnterior: []).isEmpty)

        // ═══════════════════════════════════════════════════════════════════
        // P16..P18 · "APLICADO" É PRESENÇA, NÃO FLAG · META
        // ═══════════════════════════════════════════════════════════════════
        checa("P16", "a Dieta sozinha basta para o plano contar como aplicado",
              PlanoNaDieta.aplicado(nomesDeTreinos: [], meals: meals))
        checa("P16b", "o Treino sozinho também",
              PlanoNaDieta.aplicado(nomesDeTreinos: ["Plano · Segunda — Peito"], meals: []))
        checa("P16c", "sem nenhum dos dois, NÃO conta como aplicado",
              !PlanoNaDieta.aplicado(nomesDeTreinos: ["Meu treino"], meals: modelosVazios()))
        checa("P16d", "depois de desfazer, não conta mais como aplicado",
              !PlanoNaDieta.aplicado(nomesDeTreinos: [], meals: desfeito))

        checa("P17", "a meta do plano é a kcal do plano quando está na faixa",
              PlanoNaDieta.metaDoPlano(plano, minKcal: 1200, maxKcal: 6000) == 2800)
        checa("P17b", "abaixo do piso, sobe para o piso",
              PlanoNaDieta.metaDoPlano(
                NumerosDoPlano(kcalDiarias: 100, proteinaG: 0, carboidratoG: 0, gorduraG: 0),
                minKcal: 1200, maxKcal: 6000) == 1200)
        // Regra 1.1 do CLAUDE.md: o valor de entrada NÃO pode ser igual ao
        // resultado que a regra produziria sem a proteção. 99_999 e 6000 são
        // distantes de propósito — com o teto apagado, esta asserção fica
        // vermelha, e é isso que a mutação M4 confere.
        checa("P17c", "acima do teto, desce para o teto (o `max` sozinho não tinha)",
              PlanoNaDieta.metaDoPlano(
                NumerosDoPlano(kcalDiarias: 99_999, proteinaG: 0, carboidratoG: 0, gorduraG: 0),
                minKcal: 1200, maxKcal: 6000) == 6000)

        print("─────────────────────────────────────────────────────────────")
        print("\(ok) passaram, \(falhas.count) falharam")
        falhas.forEach { print("  ✗ \($0)") }
        exit(falhas.isEmpty ? 0 : 1)
    }
}
