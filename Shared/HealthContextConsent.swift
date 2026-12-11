// HealthContextConsent.swift
// Alma App — consentimento por categoria para o contexto de saúde da IA
//
// [Build 85 / 2.0 — 2026-07-31]
//
// Dado de saúde é dado pessoal sensível (LGPD Art. 5º, II) e exige consentimento
// ESPECÍFICO por finalidade (Art. 11) — um único "permitir tudo" seria frágil
// juridicamente e assustador na prática. Por isso: um interruptor por categoria,
// TODOS desligados por padrão, cada um com data de aceite (auditável, revogável).
//
// Regra de ouro do projeto (CLAUDE.md / corregedoria):
//   • dado bruto NUNCA sai do aparelho
//   • o que viaja é um resumo curto, montado localmente pelo HealthContextBuilder
//   • nada disso encosta em analytics, Meta ou Crashlytics — proibido pelos
//     próprios termos do HealthKit (dado de saúde não pode virar publicidade)
//
// Pensado para a FUSÃO com o Corpo & Alma: categorias novas (treino, dieta,
// ciclo) entram como mais um `case` — nenhuma outra parte do código muda.

import Foundation

enum HealthConsentCategory: String, CaseIterable, Identifiable {
    /// Passos, minutos de exercício e sono (HealthKit).
    case movementAndSleep = "movimento_sono"
    /// Meditação do dia e sequência (dados do próprio Alma).
    case meditation = "meditacao"
    /// Treino, alimentação, água, peso e suplementos — módulo Corpo.
    case fitnessAndDiet = "treino_dieta"
    /// Humor / check-in — vai como SINAL traduzido, nunca o registro em si.
    case mood = "humor"
    /// Ciclo menstrual e gestação.
    ///
    /// [2026-11-27] ENTROU, por decisão do Felipe ("inclua tudo"): ele quer
    /// que a Alma saiba de tudo o que a pessoa registra, para comentar,
    /// parabenizar e lembrar com leveza. Até esta data o gancho existia e era
    /// `false` fixo.
    ///
    /// ⚠️ PENDÊNCIA DE PUBLICAÇÃO, herdada do comentário que estava aqui: a
    /// política de privacidade precisa citar este uso ANTES de a versão ir à
    /// loja. Código pronto não é autorização para publicar.
    case cycle = "ciclo"
    /// [2026-11-27] Livre de vícios: tipo, tempo livre, recorde, recaídas e o
    /// motivo que a pessoa escreveu. Mesma decisão do Felipe.
    case addiction = "vicios"

    var id: String { rawValue }

    var title: String {
        switch self {
        case .movementAndSleep: return "Movimento e sono"
        case .meditation:       return "Meditação e sequência"
        case .fitnessAndDiet:   return "Corpo: treino, comida e peso"
        case .mood:             return "Como você tem se sentido"
        case .cycle:            return "Ciclo menstrual"
        case .addiction:        return "Livre de vícios"
        }
    }

    /// O que a Alma passa a perceber — escrito na voz do usuário, sem jargão.
    var explanation: String {
        switch self {
        case .movementAndSleep:
            return "A Alma percebe quando você dormiu pouco ou passou o dia parado, e pode te acolher a partir disso."
        case .meditation:
            return "A Alma sabe se você já meditou hoje e há quantos dias você mantém sua prática."
        case .fitnessAndDiet:
            return "A Alma considera seus treinos, refeições, água, peso e suplementos registrados no Corpo."
        case .mood:
            return "A Alma percebe a tendência do seu humor — nunca o que você escreveu, só o padrão."
        case .cycle:
            return "A Alma considera o dia e a fase do seu ciclo, ou a gestação — nunca a lista de datas."
        case .addiction:
            return "A Alma sabe há quanto tempo você está livre, seu recorde, suas recaídas e o motivo que você escreveu."
        }
    }

    /// Categorias disponíveis nesta versão do app.
    /// `fitnessAndDiet` entra na fusão; `cycle` exige decisão de privacidade.
    var isAvailableNow: Bool {
        switch self {
        // [2026-08-02] fitnessAndDiet e mood liberados: o módulo Corpo está
        // dentro do app e o humor passa a viajar como sinal traduzido.
        case .movementAndSleep, .meditation, .fitnessAndDiet: return true
        // [11/12/2026, 3.0] O registro de humor saiu do app: a opção some da tela
        // e nenhum sinal de humor vai mais para a Alma.
        case .mood: return false
        // [2026-11-27] Ciclo e vícios liberados — ver os `case` acima.
        case .cycle, .addiction: return true
        }
    }

    fileprivate var storageKey: String { "alma_health_consent_\(rawValue)" }
    fileprivate var dateKey: String { "alma_health_consent_\(rawValue)_at" }
}

enum HealthContextConsent {

    private static let store = UserDefaults.standard

    /// Consentimento ativo para a categoria. Padrão: FALSE (opt-in explícito).
    static func isGranted(_ category: HealthConsentCategory) -> Bool {
        guard category.isAvailableNow else { return false }
        return store.bool(forKey: category.storageKey)
    }

    /// Registra (ou revoga) o consentimento, guardando a data para auditoria.
    static func set(_ granted: Bool, for category: HealthConsentCategory) {
        store.set(granted, forKey: category.storageKey)
        if granted {
            store.set(Date(), forKey: category.dateKey)
        } else {
            store.removeObject(forKey: category.dateKey)
        }
    }

    static func grantedDate(for category: HealthConsentCategory) -> Date? {
        store.object(forKey: category.dateKey) as? Date
    }

    /// Alguma categoria ativa? Se não, nenhum contexto é montado nem enviado —
    /// a Alma se comporta exatamente como antes desta versão.
    static var hasAnyConsent: Bool {
        HealthConsentCategory.allCases.contains { isGranted($0) }
    }

    // MARK: - Autorização geral (Fase 5 da reforma, 27/11/2026)
    //
    // Pedido do Felipe: UMA caixa, simples, pedindo autorização para a Alma
    // olhar para o que a pessoa registra — sem lista de detalhes, com um
    // "Saiba mais" que leva à política de privacidade.
    //
    // A caixa liga todas as categorias de uma vez. O controle fino continua
    // existindo em Perfil > "O que a Alma pode ver": quem autorizou tudo pode
    // desligar uma por uma, e a data de cada aceite fica guardada como antes.

    private static let chaveDeDecisaoGeral = "alma_health_consent_decisao_geral"

    /// A pessoa já respondeu à caixa (autorizando ou não)? Serve para não
    /// perguntar duas vezes.
    static var jaDecidiuSobreTudo: Bool {
        store.bool(forKey: chaveDeDecisaoGeral)
    }

    /// Todas as categorias disponíveis estão ligadas.
    static var tudoAutorizado: Bool {
        HealthConsentCategory.allCases.filter(\.isAvailableNow).allSatisfy { isGranted($0) }
    }

    /// Resposta à caixa de autorização. "Agora não" NÃO desliga o que a pessoa
    /// já tinha ligado no Perfil — recusar a caixa não é revogar.
    static func registrarDecisaoGeral(autorizou: Bool) {
        store.set(true, forKey: chaveDeDecisaoGeral)
        guard autorizou else { return }
        for category in HealthConsentCategory.allCases where category.isAvailableNow {
            if !isGranted(category) { set(true, for: category) }
        }
    }

    /// Revoga tudo (usado no logout e na deleção de conta).
    static func revokeAll() {
        store.removeObject(forKey: chaveDeDecisaoGeral)
        for category in HealthConsentCategory.allCases {
            store.removeObject(forKey: category.storageKey)
            store.removeObject(forKey: category.dateKey)
        }
    }
}
