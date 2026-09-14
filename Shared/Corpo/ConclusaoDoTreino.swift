// ConclusaoDoTreino.swift
// Alma — Corpo · o que acontece quando o treino acaba, decidido fora da tela.
//
// ═══════════════════════════════════════════════════════════════════════════
// O DEFEITO QUE ESTE ARQUIVO EXISTE PARA FECHAR (2026-09-08)
//
// Relato do Assis, testando o widget no aparelho dele: "quando terminei o
// treino com ele bloqueado deveria aparecer uma notificação de treino
// concluído, como acontece dentro do app".
//
// Medido antes de consertar, e o que se achou foi PIOR que a falta de retorno:
//
//   1. Não existe, e nunca existiu, notificação de treino concluído. O que ele
//      lembra é a `completionView` — uma TELA dentro do app
//      (`WorkoutSessionView.swift`, "Treino concluído!"). Ele associou tela a
//      notificação, e não havia como saber sem medir.
//
//   2. ☠️ `registrarTreinoConcluido()` — A GRAVAÇÃO DO DIA NO HISTÓRICO — era
//      chamada SÓ DE DENTRO DA VIEW (`WorkoutSessionView:220` e `:248`). Quem
//      concluísse a última série pela TELA BLOQUEADA não tinha o dia gravado
//      em `workoutDays`. A sessão ficava no disco com `fase = CONCLUIDA` e
//      `logRegistrado = false`, esperando a pessoa reabrir AQUELE MESMO treino.
//      Abrir OUTRO treino chama `iniciar`, substitui a sessão, e o dia some —
//      sem erro e sem log.
//
// O item 2 é a família do bug B3 de 03/08 voltando por porta nova: aquele em
// que `workoutDays` nunca era escrito em produção e a aba Insights ficava
// eternamente em "registre por mais N dias". E é, pela terceira vez no mesmo
// dia, o mesmo padrão de arquitetura: DECISÃO PRESA NA INTERFACE NÃO É
// ALCANÇÁVEL POR QUEM AGE DE FORA. A saída é a mesma das outras duas
// (`planoDeAviso`, `aplicar`): tirar a decisão da View.
//
// ═══════════════════════════════════════════════════════════════════════════
// UM CAMINHO SÓ, CHAMADO DOS DOIS LADOS — E SEM RETORNO DUPLICADO
//
// A regra de exclusão, decidida com o Assis:
//
//   app em primeiro plano ........ só a `completionView` (a tela rica)
//   fora do app .................. card final da atividade + aviso local
//
// ⚠️ A supressão do aviso com o app aberto NÃO vem de graça. Medido em 08/09:
// `AlmaApp.swift:161` responde `[.banner, .badge, .sound]` no `willPresent`,
// ou seja, o banner APARECE mesmo com o app em primeiro plano. Quem concluísse
// com o app aberto veria a tela E levaria o banner. Por isso a exclusão é
// decidida AQUI, por quem agenda, e não delegada ao sistema.
//
// ═══════════════════════════════════════════════════════════════════════════
// OS NÚMEROS SÃO OS MESMOS DA TELA — UMA FONTE SÓ
//
// "4 de 4 exercícios" e "11 min" já eram calculados para a `completionView`, e
// não na View: saem de `TreinoEmCurso.concluidos`, `.total` e
// `.duracaoRealTexto(agora:)`. O card e o aviso usam ESSES, não uma conta
// própria. Duas contas para o mesmo número é como as duas passam a discordar.

import Foundation

// MARK: - O resumo

/// Os números do fim do treino. Os mesmos nos três lugares: tela do app, card
/// da tela bloqueada e aviso local.
public struct ResumoDoTreino: Equatable {
    public let nomeDoTreino: String
    public let concluidos: Int
    public let total: Int
    public let duracaoTexto: String

    public init(nomeDoTreino: String, concluidos: Int, total: Int, duracaoTexto: String) {
        self.nomeDoTreino = nomeDoTreino
        self.concluidos = concluidos
        self.total = total
        self.duracaoTexto = duracaoTexto
    }

    /// "4 de 4 exercícios · 11 min". Uma linha, sem promessa e sem elogio —
    /// mesma régua dos avisos do jejum e do descanso (CLAUDE.md, Regra 3.1).
    public var linha: String { "\(concluidos) de \(total) exercícios · \(duracaoTexto)" }
}

// MARK: - A decisão

public enum PlanoDeConclusao: Equatable {
    /// Não há o que fazer: sem sessão, treino ainda em curso, ou o retorno
    /// desta conclusão JÁ foi dado.
    case nada
    /// App aberto: a `completionView` responde. **Sem aviso**, senão a pessoa
    /// recebe banner por cima da tela que já está vendo.
    case telaDoApp(ResumoDoTreino)
    /// Fora do app: o card final da atividade fecha o ciclo onde a pessoa
    /// tocou, e o aviso alcança quem está com o telefone no bolso.
    case cardEAviso(ResumoDoTreino)
}

/// O que fazer agora que o treino chegou ao fim.
///
/// PURA: Foundation só, `agora` e `appEmPrimeiroPlano` injetados. É o que
/// permite ao arnês exercitar as quatro situações sem simulador, e à mutação
/// reprovar cada uma.
///
/// `logRegistrado` é a trava de uma vez só, e ela mora na SESSÃO (App Group),
/// não em memória de processo — por isso vale para os dois lados. Sem ela, o
/// app voltando ao primeiro plano daria o retorno de novo a cada redesenho.
public func planoDeConclusao(para sessao: TreinoEmCurso?,
                             appEmPrimeiroPlano: Bool,
                             agora: Int64) -> PlanoDeConclusao {
    guard let sessao, sessao.fase == .concluida, !sessao.logRegistrado else { return .nada }
    let resumo = ResumoDoTreino(nomeDoTreino: sessao.treinoNome,
                                concluidos: sessao.concluidos,
                                total: sessao.total,
                                duracaoTexto: sessao.duracaoParaExibir(agora: agora))
    return appEmPrimeiroPlano ? .telaDoApp(resumo) : .cardEAviso(resumo)
}

// MARK: - A gravação do dia no histórico

/// Grava o dia em `workoutDays` sem depender do `AppModel`.
///
/// ═══════════════════════════════════════════════════════════════════════════
/// POR QUE NÃO PASSAR PELO `AppModel`
///
/// O `AppModel` é `@StateObject` de uma View: quando o botão da tela bloqueada
/// conclui o treino, pode não haver `AppModel` nenhum vivo. Era exatamente
/// isso que fazia o dia se perder.
///
/// A chave e o formato são os MESMOS que o `AppModel` lê e escreve
/// (`Models.swift:452` e `:953`): array de `String` em `"workoutDays"`. Não é
/// uma segunda coleção — é a mesma, escrita por outra porta.
///
/// ⚠️ DEVOLVE `false` SE A ESCRITA NÃO PEGOU, e isso importa: quem chama só
/// marca `logRegistrado` quando esta função devolve `true`. Se um dia o intent
/// passar a rodar na extensão (medido em 08/09 como rodando no APP, mas isso é
/// estado de plataforma), `.standard` não estará alcançável, a escrita falha,
/// `logRegistrado` fica `false` — e o `garantirSessao` da View recolhe o dia
/// quando a pessoa reabrir. Perder o treino da pessoa é o que não pode.
public enum RegistroDoDiaDeTreino {

    public static let chave = "workoutDays"

    /// `dia` no formato `yyyy-MM-dd`, o mesmo do `CorpoInsightsEngine.chaveDia`.
    @discardableResult
    public static func gravar(dia: String, em store: UserDefaults? = .standard) -> Bool {
        guard let store else { return false }
        var dias = Set(store.array(forKey: chave) as? [String] ?? [])
        if dias.contains(dia) { return true }       // já lá: idempotente
        dias.insert(dia)
        store.set(Array(dias), forKey: chave)
        // RELÊ e confere, como a migração para o App Group. Escrita que não
        // volta é escrita que não aconteceu.
        let devolta = Set(store.array(forKey: chave) as? [String] ?? [])
        return devolta.contains(dia)
    }

    /// `yyyy-MM-dd` em fuso local, igual ao `CorpoInsightsEngine.chaveDia`.
    /// Repetido aqui, e não importado, para este arquivo continuar
    /// compilável só com Foundation — é o que o mantém no arnês.
    public static func chaveDoDia(_ data: Date = Date()) -> String {
        let f = DateFormatter()
        f.dateFormat = "yyyy-MM-dd"
        f.locale = Locale(identifier: "en_US_POSIX")
        return f.string(from: data)
    }
}

// MARK: - O texto do aviso

public enum RegrasDeConclusao {

    /// ⚠️ PREFIXO PRÓPRIO, DONO PRÓPRIO — pela QUARTA vez neste projeto.
    ///
    /// O prefixo óbvio seria `workout`, e ele pertence ao dono `.corpo`
    /// (`GradeDeLembretes.swift:51`), que `NotificationManager.sync` limpa
    /// INTEIRO toda vez que alguém mexe no interruptor de água. O aviso de
    /// treino concluído sumiria em silêncio para quem abrisse os Ajustes. É o
    /// bug da fusão, o mesmo em que o jejum quase caiu em 26/08 e o descanso
    /// em 07/09.
    public static let idDoAviso = "treino_concluido"

    public static let tituloDoAviso = "Treino concluído"

    /// Diz o que aconteceu e nada mais. Sem promessa de resultado, sem elogio,
    /// sem empurrão — mesma régua dos avisos do jejum e do descanso.
    /// O corpo é o `resumo.linha`: "4 de 4 exercícios · 11 min".
    public static func corpoDoAviso(_ resumo: ResumoDoTreino) -> String { resumo.linha }
}
