// PlanoNaDieta.swift
// Alma — Corpo · as refeições do plano do scan corporal, na aba Dieta.
//
// ═══════════════════════════════════════════════════════════════════════════
// POR QUE ESTE ARQUIVO EXISTE
//
// Até 06/09 o iOS aplicava o plano assim (`AppModel.applyPlan`,
// `Models.swift:1034-1070`):
//
//     meals = plan.meals.map { … }
//
// `meals` é o **diário de HOJE**, não o modelo do dia. `reavaliarDiaAtual` e
// `loadMealsForToday` o zeram para os quatro modelos vazios na virada do dia,
// e a flag `planAppliedAt` continuava `true`. Resultado fotografado pelo Assis
// em 06/09 às 8:01: "Plano aplicado à Dieta e ao Treino ✓" na Saúde, e
// "Toque em + para adicionar alimentos" na Dieta. O plano durava um dia; o
// rótulo, não.
//
// Escondidos junto, dois defeitos piores:
//   · `applyPlan` sobrescrevia `meals` inteiro — **apagava o que a pessoa já
//     tinha registrado como comido hoje**;
//   · `undoAppliedPlan` zerava tudo para os modelos vazios, apagando também o
//     que existia ANTES do plano.
//
// ── O QUE ESTE ARQUIVO FAZ, E POR QUE ASSIM ─────────────────────────────────
//
// 1. **As refeições do plano viram o MODELO do dia** (chave `mealPlanModel`,
//    de onde `AppModel.sementeDoDia` semeia cada dia novo), e não só o diário
//    de hoje. Amanhã a Dieta nasce com elas — que é o que "plano" quer dizer.
//
// 2. **O que a pessoa já marcou como comido fica.** `done == true` é registro
//    do que aconteceu; o plano é sugestão do que fazer. Sugestão não apaga
//    fato. O que sai são as sugestões anteriores (`done == false`).
//
// 3. **Desfazer devolve o modelo que existia antes**, não uma lista vazia — o
//    modelo e a meta manual são fotografados na PRIMEIRA aplicação
//    (`AppModel.guardarDietaAntesDoPlano`) e repostos ao desfazer. Refeição do
//    plano que foi comida vira registro comum em vez de sumir.
//
// 4. **Refeição do plano se reconhece pelo PREFIXO** `"Plano · "` no nome —
//    exatamente a regra que os treinos do plano já usavam aqui
//    (`applyPlan`: `customWorkouts.removeAll { $0.name.hasPrefix("Plano · ") }`)
//    e que o Android usa nos dois. **Não há campo novo em `Meal`, de
//    propósito.** Ler o cabeçalho de `Refeicao.swift`: `Meal` é `Codable` em
//    `UserDefaults` e `loadMealsForToday` decodifica com `try?` — um campo novo
//    não-opcional faria `keyNotFound` em todo diário já gravado e a pessoa
//    encontraria o dia em branco, sem mensagem. Mesma armadilha vale para
//    `Exercise` dentro de `customWorkouts` (`Models.swift`, decode com `try?`).
//    O prefixo viaja dentro do `name`, que todo build já sabe ler.
//
// 5. **Os ids são fixos, um por tipo de refeição.** Id estável faz reaplicar o
//    plano SUBSTITUIR as refeições em vez de multiplicá-las — a mesma razão do
//    `"Plano · <dia>"` dos treinos. No Android o id é `Long` e usa-se
//    `-(1000 + ordinal)`, negativo para nunca colidir com o carimbo de
//    `addMeal`; aqui `Meal.id` é `UUID`, então a estabilidade vem de UUIDs
//    fixos escritos à mão (o `1000 + ordinal` aparece no último campo, para as
//    duas plataformas se lerem).
//
// 6. **"Aplicado" é a PRESENÇA das coisas do plano — treinos ou refeições — e
//    não uma flag.** Foi a flag (`planAppliedAt`) que continuou dizendo
//    "aplicado" com a Dieta vazia.
//
// ── SÓ FOUNDATION, DE PROPÓSITO ─────────────────────────────────────────────
//
// Regra 4 do CLAUDE.md e o mesmo motivo de `Refeicao.swift` e
// `UnidadeDeMedida.swift`: `_scripts/testes_plano_na_dieta.swift` compila ESTE
// arquivo — o código de produção, sem cópia — com `swiftc`, sem simulador e
// sem tocar em dado de ninguém. Por isso `RefeicaoDoPlano` e `NumerosDoPlano`
// existem aqui em vez de a regra receber `ScanResult`: `AIBodyScan.swift`
// arrasta o resto do app. `AppModel.applyPlan` faz a conversão, e ela é curta
// de propósito — toda decisão mora aqui.
//
// Nomes iguais aos do Android (`PlanoNaDieta`, `RefeicaoDoPlano`,
// `NumerosDoPlano`, `DietaAntesDoPlano`, `aplicar`, `desfazer`, `aplicado`)
// para que a comparação lado a lado dos dois telefones tenha um vocabulário só.
// ═══════════════════════════════════════════════════════════════════════════

import Foundation

/// Uma refeição do plano, como o scan a devolve. Espelho de `PlannedMeal`
/// (`AIBodyScan.swift`) sem as dependências dele.
public struct RefeicaoDoPlano {
    public let tipo: String       // o RÓTULO — "Café da manhã" — = `MealType.rawValue`
    public let titulo: String
    public let kcal: Int
    public let itens: [String]

    public init(tipo: String, titulo: String, kcal: Int, itens: [String]) {
        self.tipo = tipo
        self.titulo = titulo
        self.kcal = kcal
        self.itens = itens
    }
}

/// Os números diários do plano. Espelho da parte de macros de `GeneratedPlan`.
public struct NumerosDoPlano {
    public let kcalDiarias: Int
    public let proteinaG: Int
    public let carboidratoG: Int
    public let gorduraG: Int

    public init(kcalDiarias: Int, proteinaG: Int, carboidratoG: Int, gorduraG: Int) {
        self.kcalDiarias = kcalDiarias
        self.proteinaG = proteinaG
        self.carboidratoG = carboidratoG
        self.gorduraG = gorduraG
    }
}

/// O que a Dieta era antes de o plano ser aplicado — para desfazer devolver
/// isso, e não uma lista vazia. `metaManual` é a meta digitada pela pessoa, ou
/// `nil` se ela usava a sugerida.
public struct DietaAntesDoPlano: Equatable {
    public let modelo: [Meal]
    public let metaManual: Int?

    public init(modelo: [Meal], metaManual: Int?) {
        self.modelo = modelo
        self.metaManual = metaManual
    }
}

public enum PlanoNaDieta {

    /// O mesmo prefixo dos treinos do plano. Uma regra, dois lugares que a leem.
    ///
    /// ⚠️ Está GRAVADO NO DISCO, dentro do `name` de cada `Meal` e de cada
    /// `CustomWorkout` do plano. Mudar o texto faz o app perder de vista tudo
    /// que já foi aplicado: `ehDoPlano` passa a devolver `false`, desfazer não
    /// acha o que remover e reaplicar duplica. Mesma classe de dano do
    /// `rawValue` de `MealType` — ver `Refeicao.swift`.
    public static let prefixo = "Plano · "

    /// Id fixo da refeição do plano de cada tipo.
    ///
    /// Escrito à mão em vez de derivado: o valor precisa ser o MESMO entre
    /// aplicações, entre versões do app e depois de reinstalar. O último campo
    /// é `1000 + ordinal` — os mesmos números do `-(1000L + tipo.ordinal)` do
    /// Android, para as duas implementações se lerem.
    public static func idDaRefeicao(_ tipo: MealType) -> UUID {
        switch tipo {
        case .cafe:   return UUID(uuidString: "9147A000-0000-4000-8000-000000001000")!
        case .almoco: return UUID(uuidString: "9147A000-0000-4000-8000-000000001001")!
        case .lanche: return UUID(uuidString: "9147A000-0000-4000-8000-000000001002")!
        case .jantar: return UUID(uuidString: "9147A000-0000-4000-8000-000000001003")!
        }
    }

    /// `RefeicaoDoPlano.tipo` é o RÓTULO ("Café da manhã"), que é o
    /// `MealType.rawValue`. Rótulo que não casa cai em `.lanche` — o mesmo
    /// `?? .lanche` que o `applyPlan` já fazia, e o mesmo do Android.
    public static func tipoDaRefeicao(_ refeicao: RefeicaoDoPlano) -> MealType {
        MealType(rawValue: refeicao.tipo) ?? .lanche
    }

    /// Uma refeição pertence ao plano? É só o prefixo — mesma regra dos treinos.
    public static func ehDoPlano(_ meal: Meal) -> Bool {
        meal.name.hasPrefix(prefixo)
    }

    /// Um treino pertence ao plano? Mesmo prefixo, mesma regra.
    /// (Recebe o nome e não o `CustomWorkout` para este arquivo continuar
    /// compilável sozinho — ver o cabeçalho.)
    public static func ehTreinoDoPlano(nome: String) -> Bool {
        nome.hasPrefix(prefixo)
    }

    /// As refeições do plano como `Meal`, prontas para o diário e para o modelo.
    ///
    /// Os macros de cada refeição são o **quinhão das kcal dela sobre as kcal
    /// do dia**, aplicado aos macros diários do plano — a conta que o
    /// `applyPlan` já fazia e que o Android copiou. Arredondamento por
    /// refeição, então a soma pode diferir do total diário em alguns gramas por
    /// macro; o teste prende essa tolerância em vez de fingir que ela não
    /// existe.
    ///
    /// O nome é `"Plano · " + título + " — item, item"`. `done = false`: é
    /// sugestão, não registro.
    public static func refeicoesComoMeals(refeicoes: [RefeicaoDoPlano],
                                          plano: NumerosDoPlano) -> [Meal] {
        refeicoes.map { r in
            let quinhao = plano.kcalDiarias > 0
                ? Double(r.kcal) / Double(plano.kcalDiarias)
                : 0
            let tipo = tipoDaRefeicao(r)
            return Meal(
                id: idDaRefeicao(tipo),
                type: tipo,
                name: prefixo + r.titulo
                    + (r.itens.isEmpty ? "" : " — " + r.itens.joined(separator: ", ")),
                kcal: r.kcal,
                protein: Int((Double(plano.proteinaG) * quinhao).rounded()),
                carbs:   Int((Double(plano.carboidratoG) * quinhao).rounded()),
                fat:     Int((Double(plano.gorduraG) * quinhao).rounded()),
                done: false
            )
        }
    }

    /// O diário de hoje depois de aplicar.
    ///
    /// **Fica tudo que foi marcado como comido** (`done == true`), venha de
    /// onde vier — é fato, e o plano é sugestão. **Sai o que era sugestão**
    /// (`done == false`): os modelos vazios, o que a pessoa planejou e não
    /// comeu, as refeições de um plano anterior. **Entram as do plano** — menos
    /// a de um tipo cujo id já está na lista, porque isso significa que a
    /// pessoa COMEU a refeição do plano daquele tipo hoje, e o fato ocupa o
    /// lugar. Sem essa exceção, duas refeições com o mesmo id chegariam à
    /// `ForEach` da Dieta, que usa o id como chave.
    ///
    /// Idempotente: aplicar duas vezes dá a mesma lista.
    public static func aplicar(diario: [Meal], doPlano: [Meal]) -> [Meal] {
        let fatos = diario.filter { $0.done }
        let idsOcupados = Set(fatos.map { $0.id })
        return fatos + doPlano.filter { !idsOcupados.contains($0.id) }
    }

    /// O diário de hoje depois de desfazer.
    ///
    /// Refeição do plano que **não** foi comida sai. Refeição do plano que
    /// **foi** comida fica como registro comum — perde o prefixo, mantém kcal,
    /// macros e `done`: desfazer o plano não desfaz o almoço.
    ///
    /// Volta o modelo de antes (como sugestão, `done = false`), sem duplicar o
    /// que já está na lista.
    public static func desfazer(diario: [Meal], modeloAnterior: [Meal]) -> [Meal] {
        let semPlano: [Meal] = diario.compactMap { m in
            if !ehDoPlano(m) { return m }
            guard m.done else { return nil }
            return Meal(id: m.id, type: m.type,
                        name: String(m.name.dropFirst(prefixo.count)),
                        kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat,
                        done: m.done, componentes: m.componentes)
        }
        let idsPresentes = Set(semPlano.map { $0.id })
        let volta: [Meal] = modeloAnterior
            .filter { !idsPresentes.contains($0.id) }
            .map { m in
                Meal(id: m.id, type: m.type, name: m.name,
                     kcal: m.kcal, protein: m.protein, carbs: m.carbs, fat: m.fat,
                     done: false, componentes: m.componentes)
            }
        return semPlano + volta
    }

    /// A meta que o plano impõe: as kcal do plano, dentro da mesma faixa de
    /// segurança que `NutritionEngine` já impõe a quem digita à mão.
    ///
    /// A faixa entra por parâmetro (e não por `NutritionEngine.minKcal`
    /// direto) porque `NutritionEngine.swift` tem `View` dentro e não compila
    /// fora do app — ver o cabeçalho. `AppModel.applyPlan` passa as constantes
    /// de lá; o teste passa as mesmas.
    ///
    /// Diferença deliberada em relação ao que havia aqui antes: o
    /// `max(dailyKcal, minKcal)` não tinha teto. Um plano com número absurdo
    /// virava meta absurda por um caminho que a tela de meta manual recusa.
    public static func metaDoPlano(_ plano: NumerosDoPlano,
                                   minKcal: Int, maxKcal: Int) -> Int {
        min(max(plano.kcalDiarias, minKcal), maxKcal)
    }

    /// O plano está aplicado? É a presença das coisas dele — treinos OU
    /// refeições — e não uma flag.
    public static func aplicado(nomesDeTreinos: [String], meals: [Meal]) -> Bool {
        nomesDeTreinos.contains(where: { ehTreinoDoPlano(nome: $0) })
            || meals.contains(where: ehDoPlano)
    }
}
