//
//  GarminPlanoAdaptador.swift
//  Alma · Treino da semana no Garmin
//
//  Monta o plano que vai para o relógio a partir dos treinos do Corpo:
//  - "Plano · Segunda — Full Body" (treinos do plano do scan) viram o dia da semana.
//  - Treinos montados pela pessoa, sem dia, vão como "Livre".
//  Séries, repetições e carga vêm do padrão do exercício (PadroesDeExercicio),
//  como na tela de treino. Descanso: o mesmo do treino no app (60 s).
//
//  Só lê o disco (mesmas chaves do AppModel). Não grava nada.
//

import Foundation

enum GarminPlanoAdaptador {

    /// Plano da semana para o relógio, ou nil quando não há treino nenhum.
    static func planoDaSemana(store: UserDefaults = .standard) -> GarminPlanoSemana? {
        guard let dados = store.data(forKey: "customWorkouts"),
              let treinos = try? JSONDecoder().decode([CustomWorkout].self, from: dados),
              !treinos.isEmpty else { return nil }

        let padroes = PadroesDeExercicio(store: store)
        var doPlano: [GarminDiaTreino] = []
        var livres: [GarminDiaTreino] = []

        for treino in treinos where !treino.exercises.isEmpty {
            let exercicios = treino.exercises.map { exercicio(de: $0, padroes: padroes) }
            if let dia = diaDoPlano(nome: treino.name) {
                doPlano.append(GarminDiaTreino(diaSemana: dia.numero, nome: dia.foco, exercicios: exercicios))
            } else {
                livres.append(GarminDiaTreino(diaSemana: 0, nome: treino.name, exercicios: exercicios))
            }
        }
        guard !doPlano.isEmpty || !livres.isEmpty else { return nil }

        // Segunda primeiro, domingo por último.
        doPlano.sort { ordem($0.diaSemana) < ordem($1.diaSemana) }
        return GarminPlanoSemana(semana: GarminPlanoSemana.chaveSemana(), dias: doPlano + livres)
    }

    // MARK: - Exercício

    static func exercicio(de ex: Exercise, padroes: PadroesDeExercicio) -> GarminExercicio {
        let padrao = padroes.padrao(paraExercicio: ex.name)
        let final = RegrasDePadrao.aplicar(padrao, em: ex)
        let duracao = segundos(de: final.reps)
        return GarminExercicio(
            nome: final.name,
            series: max(1, final.sets),
            repeticoes: duracao > 0 ? "" : final.reps,
            carga: padrao?.cargaKg.map(textoDaCarga),
            descansoSegundos: TreinoEmCurso.segundosDeDescanso,
            duracaoSegundos: duracao
        )
    }

    /// "30 s", "45s", "60 seg" → segundos. Outro texto → 0 (é repetição).
    static func segundos(de reps: String) -> Int {
        let texto = reps.lowercased().trimmingCharacters(in: .whitespaces)
        let partes = texto.split(whereSeparator: { $0 == " " })
        let numero: Substring
        let unidade: String
        if partes.count == 2 {
            numero = partes[0]
            unidade = String(partes[1])
        } else {
            let digitos = texto.prefix(while: \.isNumber)
            numero = digitos
            unidade = String(texto.dropFirst(digitos.count))
        }
        guard let valor = Int(numero), valor > 0, ["s", "seg", "segundos"].contains(unidade) else { return 0 }
        return valor
    }

    static func textoDaCarga(_ kg: Double) -> String {
        if kg.rounded() == kg { return "\(Int(kg)) kg" }
        return String(format: "%.1f kg", kg).replacingOccurrences(of: ".", with: ",")
    }

    // MARK: - Dia do plano

    /// "Plano · Segunda — Full Body" → (2, "Full Body"). Outro nome → nil.
    static func diaDoPlano(nome: String) -> (numero: Int, foco: String)? {
        guard PlanoNaDieta.ehTreinoDoPlano(nome: nome) else { return nil }
        let resto = String(nome.dropFirst(PlanoNaDieta.prefixo.count))
        let partes = resto.components(separatedBy: " — ")
        let diaTexto = partes.first ?? resto
        guard let dia = numeroDoDia(diaTexto) else { return nil }
        let foco = partes.count > 1 ? partes.dropFirst().joined(separator: " — ") : diaTexto
        return (numero: dia, foco: foco)
    }

    /// 1 = domingo ... 7 = sábado, como o Calendar e o relógio.
    static func numeroDoDia(_ texto: String) -> Int? {
        let base = texto
            .folding(options: [.diacriticInsensitive, .caseInsensitive], locale: Locale(identifier: "pt_BR"))
            .replacingOccurrences(of: "-feira", with: "")
            .trimmingCharacters(in: .whitespaces)
        let dias = ["domingo": 1, "segunda": 2, "terca": 3, "quarta": 4, "quinta": 5, "sexta": 6, "sabado": 7]
        return dias[base]
    }

    private static func ordem(_ dia: Int) -> Int { dia == 1 ? 8 : dia }
}
