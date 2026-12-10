//
//  GarminPlano.swift
//  Alma · Treino da semana no Garmin
//
//  Modelo do plano no formato que o relógio entende (protocolo v1).
//  Faça um adaptador do seu modelo de treino do Alma para GarminPlanoSemana
//  (veja o exemplo no README).
//

import Foundation

/// Plano de treino da semana enviado ao relógio.
struct GarminPlanoSemana: Codable, Equatable {
    /// Segunda-feira da semana, "yyyy-MM-dd". Serve para identificar o plano.
    var semana: String
    var dias: [GarminDiaTreino]

    /// Dicionário enviado ao relógio. Chaves curtas = menos memória no relógio.
    func mensagem() -> [String: Any] {
        [
            "t": "plano",
            "v": 1,
            "sem": semana,
            "dias": dias.map { $0.mensagem() }
        ]
    }

    /// Tamanho aproximado da mensagem em bytes (JSON). Mantenha abaixo de ~8 KB.
    var tamanhoAproximado: Int {
        (try? JSONSerialization.data(withJSONObject: mensagem()).count) ?? 0
    }

    /// "2026-12-07" para a segunda-feira da semana da data.
    static func chaveSemana(de data: Date = Date()) -> String {
        var calendario = Calendar(identifier: .iso8601)
        calendario.timeZone = .current
        let inicio = calendario.dateInterval(of: .weekOfYear, for: data)?.start ?? data
        let formato = DateFormatter()
        formato.calendar = calendario
        formato.locale = Locale(identifier: "en_US_POSIX")
        formato.timeZone = .current
        formato.dateFormat = "yyyy-MM-dd"
        return formato.string(from: inicio)
    }
}

struct GarminDiaTreino: Codable, Equatable {
    /// 1 = domingo, 2 = segunda ... 7 = sábado (mesmo padrão do relógio e do Calendar).
    /// 0 = treino sem dia fixo (aparece como "Livre" no relógio).
    var diaSemana: Int
    /// "Treino A - Peito e tríceps". Use "Descanso" em dia sem exercício.
    var nome: String
    var exercicios: [GarminExercicio]

    static let siglas = [1: "Dom", 2: "Seg", 3: "Ter", 4: "Qua", 5: "Qui", 6: "Sex", 7: "Sáb"]

    func mensagem() -> [String: Any] {
        [
            "w": diaSemana,
            "d": Self.siglas[diaSemana] ?? "Livre",
            "n": nome.cortado(28),
            "ex": exercicios.map { $0.mensagem() }
        ]
    }
}

struct GarminExercicio: Codable, Equatable {
    var nome: String
    var series: Int
    /// "8-10", "12", "máx". Vazio quando o exercício é por tempo.
    var repeticoes: String
    /// "40 kg", "16 kg cada". Opcional.
    var carga: String?
    var descansoSegundos: Int
    /// Maior que 0 para exercício por tempo (ex.: prancha 45 s).
    var duracaoSegundos: Int = 0

    func mensagem() -> [String: Any] {
        var m: [String: Any] = [
            "n": nome.cortado(32),
            "s": max(1, series),
            "r": repeticoes.cortado(10),
            "d": max(0, descansoSegundos)
        ]
        if let carga, !carga.isEmpty {
            m["c"] = carga.cortado(12)
        }
        if duracaoSegundos > 0 {
            m["t"] = duracaoSegundos
        }
        return m
    }
}

/// Resultado de um treino feito no relógio.
struct GarminTreinoConcluido: Codable, Equatable, Sendable {
    /// Início do treino em segundos (epoch). Use como id para não duplicar.
    var id: Int
    var semana: String?
    var diaSemana: Int?
    var nome: String
    var inicio: Date
    var duracaoSegundos: Int
    var series: Int
    var exerciciosFeitos: Int
    var exerciciosTotal: Int
    var frequenciaMedia: Int?

    init?(mensagem m: [String: Any]) {
        guard let id = (m["id"] as? NSNumber)?.intValue else { return nil }
        self.id = id
        semana = m["sem"] as? String
        diaSemana = (m["w"] as? NSNumber)?.intValue
        nome = m["n"] as? String ?? "Treino"
        inicio = Date(timeIntervalSince1970: TimeInterval((m["ini"] as? NSNumber)?.intValue ?? id))
        duracaoSegundos = (m["dur"] as? NSNumber)?.intValue ?? 0
        series = (m["series"] as? NSNumber)?.intValue ?? 0
        exerciciosFeitos = (m["ex"] as? NSNumber)?.intValue ?? 0
        exerciciosTotal = (m["total"] as? NSNumber)?.intValue ?? 0
        frequenciaMedia = (m["fc"] as? NSNumber)?.intValue
    }
}

extension String {
    /// Corta o texto com "..." para economizar memória no relógio.
    func cortado(_ limite: Int) -> String {
        guard count > limite, limite > 3 else { return self }
        return String(prefix(limite - 3)) + "..."
    }
}
