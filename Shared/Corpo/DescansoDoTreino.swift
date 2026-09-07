// DescansoDoTreino.swift
// Alma — Corpo · o descanso entre séries, medido do relógio e não contado.
//
// ═══════════════════════════════════════════════════════════════════════════
// O DEFEITO QUE ESTE ARQUIVO EXISTE PARA FECHAR
//
// Relato do Assis, 07/09/2026: "Iniciei um treino agora dentro do Alma, travei
// o telefone e o contador do descanso ficou parado, não rodou em background."
//
// Estava certo, e a causa estava em `WorkoutSessionView.startRest()`:
//
//     restSeconds = 60
//     restTimer = Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
//         if restSeconds > 0 { restSeconds -= 1 } else { ... }
//     }
//
// Isso é CONTAGEM POR TIQUE: o número na tela era uma variável que alguém
// precisava decrementar sessenta vezes. Quando o iOS suspende o app — tela
// bloqueada, troca de app, chamada — ele suspende também o `RunLoop`, e o
// `Timer` deixa de disparar. O contador não "atrasa": ele CONGELA no valor em
// que estava e recomeça dali quando o app volta. Sessenta segundos de bolso
// viram zero segundo de descanso.
//
// Não havia `scenePhase`, nem `beginBackgroundTask`, nem data guardada: nada no
// arquivo tinha como saber que o tempo passou.
//
// ═══════════════════════════════════════════════════════════════════════════
// O CONSERTO NÃO É MANTER O APP VIVO — É PARAR DE CONTAR
//
// A tentação é pedir tempo de execução em segundo plano. Seria errado por dois
// motivos: o iOS concede esse tempo por alguns minutos e por vontade dele (um
// descanso longo, ou o aparelho em Modo de Baixo Consumo, continuaria parando),
// e um app de treino gastando bateria para decrementar um inteiro é justamente
// o tipo de coisa que a revisão da Apple recusa.
//
// A mesma escolha que o jejum já fez em `JejumAoVivo.swift`: guarda-se o
// INSTANTE EM QUE O DESCANSO ACABA, e o que falta é derivado de `Date()` toda
// vez que alguém pergunta. Aí o tempo passa com o app suspenso porque ninguém
// está contando — está lendo o relógio. O app pode dormir uma hora; ao acordar,
// a subtração dá o número certo sem nenhuma recuperação.
//
// `Date` é um instante absoluto (segundos desde 2001 UTC), não uma hora de
// parede. Trocar de fuso, entrar no horário de verão ou atravessar a meia-noite
// não move nenhuma das duas pontas da subtração — ver a asserção D7.
//
// ═══════════════════════════════════════════════════════════════════════════
// POR QUE ISTO É UMA FUNÇÃO PURA, FORA DA VIEW
//
// Mesma razão de `estadoAoVivo(de:agora:)`: só Foundation, `agora` injetável,
// nenhuma tela. É o que permite `_scripts/rodar_testes_descanso.sh` exercitar as
// regras com datas fabricadas — e, principalmente, permite REPROVAR POR MUTAÇÃO
// (CLAUDE.md, Regra 1). O que sobra na View é encanamento: desenhar o número e
// pedir para o sistema redesenhar. Regra nenhuma mora lá.

import Foundation

// MARK: - O descanso

/// Um descanso entre séries, representado pelo instante em que ele ACABA.
///
/// Repare no que este tipo NÃO tem: um contador. Não há campo que precise ser
/// decrementado, logo não há nada que possa parar quando o app é suspenso.
/// Guardar `terminaEm` em vez de `segundosRestantes` é o conserto inteiro; o
/// resto deste arquivo é consequência.
public struct DescansoEmCurso: Codable, Equatable {

    /// O instante em que o descanso termina. A única verdade.
    public let terminaEm: Date
    /// Quanto o descanso dura no total. Só serve para a fração do anel e para
    /// o teto de `restante` — nunca para contar.
    public let duracao: TimeInterval

    public init(comecouEm: Date, duracao: TimeInterval) {
        self.duracao = max(0, duracao)
        self.terminaEm = comecouEm.addingTimeInterval(max(0, duracao))
    }

    /// Quanto falta, lido do relógio.
    ///
    /// Piso em zero: um descanso vencido devolve 0, não um número negativo —
    /// mesma guarda do `decorrido` do jejum, e pelo mesmo motivo (o relógio do
    /// aparelho pode andar para trás quando a pessoa mexe na data).
    ///
    /// Teto na duração: se a pessoa ATRASA o relógio no meio do descanso,
    /// `terminaEm − agora` fica maior que o descanso inteiro e a tela mostraria
    /// "3600" num descanso de 60 s. O teto faz o descanso, no pior caso,
    /// recomeçar — nunca virar outro número.
    public func restante(agora: Date = Date()) -> TimeInterval {
        let cru = terminaEm.timeIntervalSince(agora)
        return min(duracao, max(0, cru))
    }

    /// O número grande da tela.
    ///
    /// `ceil` e não `Int(...)`: no instante zero o mostrador tem de dizer 60, e
    /// tem de dizer 1 durante o último segundo inteiro. Truncar mostraria 59 já
    /// no primeiro quadro e pularia o 1 — o número piscaria de 2 para 0.
    public func segundosNoMostrador(agora: Date = Date()) -> Int {
        Int(ceil(restante(agora: agora)))
    }

    /// A fração que o anel desenha. 1 = cheio (acabou de começar), 0 = vazio.
    ///
    /// Derivada do relógio, igual ao número. O anel antigo dividia `restSeconds`
    /// por 60 fixo — um descanso de outra duração desenharia errado.
    public func fracao(agora: Date = Date()) -> Double {
        guard duracao > 0 else { return 0 }
        return restante(agora: agora) / duracao
    }

    /// Acabou? A pergunta que a volta do segundo plano faz.
    public func acabou(agora: Date = Date()) -> Bool {
        restante(agora: agora) <= 0
    }
}

// MARK: - O aviso: a DECISÃO, separada do agendamento

/// O que fazer com o aviso de fim de descanso, dado o estado do descanso.
///
/// ═══════════════════════════════════════════════════════════════════════════
/// POR QUE ESTE TIPO EXISTE (2026-09-07, segunda passada)
///
/// Ele nasceu de uma LACUNA DE COBERTURA descoberta durante o merge com o
/// `TreinoStore`: o lado de 05/09 não agendava aviso nenhum, e um merge
/// ingênuo teria apagado o agendamento **com os dois arnêses continuando
/// verdes** — porque nenhum deles enxerga `UNUserNotificationCenter`, que só
/// existe no aparelho. Ou seja: existia uma parte do conserto do descanso que
/// nada protegia, e qualquer merge futuro podia removê-la em silêncio.
///
/// A saída não é simular o `UNUserNotificationCenter` (isso seria cobertura de
/// fachada: provaria que o dublê funciona). A saída é tirar a DECISÃO de dentro
/// da View e pô-la aqui, onde o `swiftc` alcança e a mutação reprova. O que
/// sobra na View é uma execução de duas linhas, sem regra nenhuma.
///
/// ⚠️ O QUE ISTO **NÃO** COBRE, declarado — a lacuna diminuiu, não fechou:
///   · que a View CHAME `planoDeAviso` nos ganchos certos;
///   · que o `UNUserNotificationCenter` receba e cumpra o pedido;
///   · que o aviso chegue com o telefone travado.
/// Esses três continuam sendo auditoria de aparelho, por captura de tela.
public enum PlanoDoAviso: Equatable {
    /// Agendar para daqui a tantos segundos. Sempre > 0.
    case agendar(daquiA: TimeInterval)
    /// Não há descanso correndo: cancelar o que estiver pendente.
    case cancelar
}

/// Decide o que fazer com o aviso, a partir do descanso e do relógio.
///
/// ── A LINHA QUE IMPORTA ─────────────────────────────────────────────────────
/// `daquiA` sai de `restante(agora:)`, **não** de `RegrasDeDescanso.duracaoPadrao`.
///
/// Uma sessão restaurada no meio do descanso (o app morreu, a pessoa reabriu)
/// tem de reagendar para o tempo QUE SOBROU. Agendar a constante daria à pessoa
/// um descanso mais longo do que o que a tela está mostrando — defeito novo,
/// introduzido pelo próprio conserto. A asserção `A3` usa 43 s de propósito:
/// um fixture de 60 s passaria nos dois mundos e não protegeria nada
/// (CLAUDE.md, Regra 1.1).
///
/// Descanso vencido devolve `.cancelar`, e não `.agendar(daquiA: 0)`: um aviso
/// de zero segundo dispararia na hora, avisando do fim de um descanso que a
/// pessoa já viu acabar.
public func planoDeAviso(paraDescanso descanso: DescansoEmCurso?,
                         agora: Date = Date()) -> PlanoDoAviso {
    guard let descanso else { return .cancelar }
    let restante = descanso.restante(agora: agora)
    guard restante > 0 else { return .cancelar }
    return .agendar(daquiA: restante)
}

// MARK: - Regras do descanso

public enum RegrasDeDescanso {

    /// A duração de sempre. Estava escrita como `60` solto dentro da View, em
    /// dois lugares (o `restSeconds = 60` e o `/ 60.0` do anel), que é como uma
    /// mudança de duração nasce com o anel desenhando errado.
    public static let duracaoPadrao: TimeInterval = 60

    /// Identificador do aviso agendado. O prefixo `descanso_` é o que amarra
    /// este aviso ao dono `.descanso` da `GradeDeLembretes`.
    ///
    /// ⚠️ NÃO pode começar com `workout`. Esse prefixo pertence ao dono
    /// `.corpo`, e `NotificationManager.sync` limpa o dono `.corpo` INTEIRO toda
    /// vez que alguém mexe no interruptor de água — o aviso de fim de descanso
    /// sumiria em silêncio no meio do treino de quem abriu os Ajustes. É o bug
    /// da fusão descrito no cabeçalho da `GradeDeLembretes`, e é exatamente a
    /// armadilha em que o jejum quase caiu em 26/08.
    public static let idDoAviso = "descanso_fim"

    /// Título do aviso. Genérico de propósito: aparece na tela bloqueada, onde
    /// pode ser lido por quem está do lado. Nome de exercício e número de série
    /// ficam DENTRO do app.
    public static let tituloDoAviso = "Descanso terminado"

    /// Corpo do aviso. Diz o que aconteceu e nada mais.
    ///
    /// Não promete resultado, não elogia, não empurra ("Bora! Você está quase
    /// lá!"). O relógio chegou ao fim; quem decide se volta para a barra é a
    /// pessoa. Mesma régua dos dois avisos do jejum.
    public static let corpoDoAviso = "Sua próxima série já pode começar."
}
