// TreinoAoVivo.swift
// Alma — Corpo · o treino na tela bloqueada: a decisão, e o encanamento.
//
// ═══════════════════════════════════════════════════════════════════════════
// A DIVISÃO, IGUAL À DO JEJUM
//
// `estadoAoVivoDoTreino(de:agora:)` é PURA (Foundation só) e vive FORA do
// bloco de ActivityKit. É ela que entra em `_scripts/rodar_testes_treino_aovivo.sh`
// e que pode ser REPROVADA POR MUTAÇÃO. O que fica dentro do `#if` é
// encanamento com a Apple, que nenhum harness alcança e que por isso não pode
// conter regra nenhuma.
//
// ═══════════════════════════════════════════════════════════════════════════
// A LINHA QUE IMPORTA: `sincronizado(agora:)` ANTES DE PUBLICAR
//
// Um descanso que venceu com o telefone no bolso tem de aparecer como
// "exercitando" na tela bloqueada, e isso acontece SEM NENHUMA ESCRITA — a
// fase efetiva é derivada do relógio (`TreinoEmCurso.sincronizado`). Publicar
// a fase crua mostraria "descansando" para sempre num descanso que acabou.
//
// Ver a asserção W3 e a mutação W-M1.
//
// ═══════════════════════════════════════════════════════════════════════════
// O TETO DE 8 HORAS DO iOS TAMBÉM VALE AQUI — E AQUI NÃO INCOMODA
//
// O sistema encerra a atividade sozinho depois de 8 h (documentado no
// cabeçalho de `JejumAoVivo.swift`, conferido em 28/08). Para o jejum isso é
// um problema real: um 16/8 dura o dobro. Para o treino, não: uma sessão de
// musculação passa longe de oito horas. O mesmo limite que mutila o jejum é
// inofensivo para o treino.

import Foundation

// MARK: - A decisão (pura, testável, sem ActivityKit)

/// O que a tela bloqueada precisa saber do treino. Só datas, números e um
/// nome — nada que envelheça entre uma atualização e outra.
public struct EstadoDoTreinoAoVivo: Equatable {
    public let sessaoId: String
    public let relogio: Int
    public let nomeDoExercicio: String
    public let serie: Int
    public let seriesTotais: Int
    public let indice: Int
    public let total: Int
    public let descansoComecouEm: Date?
    public let descansoTerminaEm: Date?
    public let confirmandoEncerrarAte: Date?
    /// [08/09] O treino acabou. O card vira o resumo final e some depois de
    /// alguns segundos — ver `AtividadeAoVivoDoTreino.sincronizar`.
    public let concluido: Bool
    /// "4 de 4 exercícios · 11 min". A MESMA linha da tela do app e do aviso.
    public let linhaFinal: String?
    /// [08/09] Muito tempo sem toque: o card vira "Ainda treinando?" e PERDE
    /// os botões de avanço — mas **mantém o de encerrar**. Ver o cabeçalho de
    /// `TreinoEmCurso.minutosSemToqueParaDegradar`.
    public let degradado: Bool

    public init(sessaoId: String, relogio: Int, nomeDoExercicio: String,
                serie: Int, seriesTotais: Int, indice: Int, total: Int,
                descansoComecouEm: Date?, descansoTerminaEm: Date?,
                confirmandoEncerrarAte: Date?,
                concluido: Bool = false, linhaFinal: String? = nil,
                degradado: Bool = false) {
        self.concluido = concluido
        self.linhaFinal = linhaFinal
        self.degradado = degradado
        self.sessaoId = sessaoId
        self.relogio = relogio
        self.nomeDoExercicio = nomeDoExercicio
        self.serie = serie
        self.seriesTotais = seriesTotais
        self.indice = indice
        self.total = total
        self.descansoComecouEm = descansoComecouEm
        self.descansoTerminaEm = descansoTerminaEm
        self.confirmandoEncerrarAte = confirmandoEncerrarAte
    }
}

/// Traduz a sessão em curso para o que a tela bloqueada desenha.
///
/// `nil` quando não há o que mostrar (sem sessão, ou treino já concluído): a
/// atividade tem de SAIR da tela, não ficar com um estado morto. Órfã na tela
/// de alguém é exatamente o que não pode acontecer — mesma régua do
/// `encerrarTudo()` do jejum.
public func estadoAoVivoDoTreino(de sessao: TreinoEmCurso?,
                                 agora: Date = Date()) -> EstadoDoTreinoAoVivo? {
    guard let sessao else { return nil }
    let agoraMs = Int64(agora.timeIntervalSince1970 * 1000)

    // A FASE EFETIVA, derivada do relógio. Ver o cabeçalho.
    let efetiva = sessao.sincronizado(agora: agoraMs)

    // [08/09] TREINO CONCLUÍDO NÃO SOME NA HORA — VIRA O RESUMO.
    //
    // Até aqui isto devolvia `nil` para `.concluida`, e a atividade saía da
    // tela imediatamente. O Assis achou o buraco testando no aparelho:
    // "terminei com ele bloqueado" e não veio nada. Quem encerra pela tela
    // bloqueada precisa saber que acabou SEM DESTRAVAR — senão o widget
    // entrega o "encerrar" e devolve silêncio.
    //
    // O card final fecha o ciclo na MESMA superfície onde ela tocou. Quem
    // some é a atividade, alguns segundos depois, por `dismissalPolicy`.
    // O aviso local cobre o caso do telefone no bolso; a regra que impede os
    // dois de virarem três (com a tela do app) está em `planoDeConclusao`.
    if efetiva.fase == .concluida {
        let resumo = ResumoDoTreino(nomeDoTreino: efetiva.treinoNome,
                                    concluidos: efetiva.concluidos,
                                    total: efetiva.total,
                                    // O mesmo ponto que a tela do app chama.
                                    // Aqui já era o valor certo — o card
                                    // congela na publicação —, mas passar pelo
                                    // `duracaoParaExibir` é o que garante que
                                    // os dois não voltem a divergir.
                                    duracaoTexto: efetiva.duracaoParaExibir(agora: agoraMs))
        return EstadoDoTreinoAoVivo(
            sessaoId: efetiva.sessaoId, relogio: efetiva.relogioDeEdicao,
            nomeDoExercicio: "", serie: 0, seriesTotais: 0,
            indice: efetiva.total, total: efetiva.total,
            descansoComecouEm: nil, descansoTerminaEm: nil,
            confirmandoEncerrarAte: nil,
            concluido: true, linhaFinal: resumo.linha)
    }

    guard let exercicio = efetiva.exercicioAtual else { return nil }

    let fim = efetiva.fase == .descansando
        ? efetiva.descansoTerminaEm.map { Date(timeIntervalSince1970: TimeInterval($0) / 1000) }
        : nil
    let inicio = fim?.addingTimeInterval(-TimeInterval(TreinoEmCurso.segundosDeDescanso))

    // O "Encerrar?" só viaja enquanto AINDA vale. Publicar um pedido já
    // vencido faria a tela bloqueada mostrar um botão armado que o servidor de
    // verdade (o `aplicar`) recusaria — a tela mentindo sobre o que o toque faz.
    let confirmarAte: Date? = efetiva.pedidoDeEncerrarAtivo(agora: agoraMs)
        ? efetiva.confirmandoEncerrarDesde.map {
            Date(timeIntervalSince1970: TimeInterval($0) / 1000)
                .addingTimeInterval(TimeInterval(TreinoEmCurso.segundosParaConfirmarEncerrar))
          }
        : nil

    return EstadoDoTreinoAoVivo(
        sessaoId: efetiva.sessaoId,
        relogio: efetiva.relogioDeEdicao,
        nomeDoExercicio: exercicio.nome,
        serie: efetiva.serie,
        seriesTotais: exercicio.series,
        indice: efetiva.indice,
        total: efetiva.total,
        descansoComecouEm: inicio,
        descansoTerminaEm: fim,
        confirmandoEncerrarAte: confirmarAte,
        degradado: efetiva.pareceAbandonado(agora: agoraMs))
}

// MARK: - O encanamento com o iOS

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

/// Liga, atualiza e desliga a atividade ao vivo do treino.
///
/// Engole falha de propósito, como o jejum: atividade ao vivo é um EXTRA. Se o
/// iOS recusar (pessoa desligou nos Ajustes, teto de atividades, app em
/// segundo plano na hora de começar), o treino tem de continuar funcionando
/// exatamente como funcionava antes — inclusive dentro do app.
@available(iOS 16.2, *)
public enum AtividadeAoVivoDoTreino {

    public static func sincronizar(com sessao: TreinoEmCurso?, agora: Date = Date()) async {
        guard let estado = estadoAoVivoDoTreino(de: sessao, agora: agora) else {
            await encerrarTudo()
            return
        }
        guard ActivityAuthorizationInfo().areActivitiesEnabled else { return }

        let conteudo = AtributosDoTreinoAoVivo.ContentState(
            sessaoId: estado.sessaoId,
            relogio: estado.relogio,
            nomeDoExercicio: estado.nomeDoExercicio,
            serie: estado.serie,
            seriesTotais: estado.seriesTotais,
            indice: estado.indice,
            total: estado.total,
            descansoComecouEm: estado.descansoComecouEm,
            descansoTerminaEm: estado.descansoTerminaEm,
            confirmandoEncerrarAte: estado.confirmandoEncerrarAte,
            concluido: estado.concluido,
            linhaFinal: estado.linhaFinal,
            degradado: estado.degradado)

        // Concluído: publica o resumo e MARCA PARA SUMIR sozinho.
        //
        // `.after` e não `.immediate`: com o imediato o card sumiria no mesmo
        // instante em que aparece, e quem tocou "concluir a última série" na
        // tela bloqueada não veria nada — que é exatamente o defeito relatado.
        // Com `.default` ficaria até 4 h, e o Assis passaria a tarde com um
        // treino morto na tela — o defeito que o `.immediate` do jejum existe
        // para evitar. Oito segundos é tempo de ler duas linhas e nada mais.
        if estado.concluido {
            let conteudoFinal = ActivityContent(state: conteudo, staleDate: nil)
            if let viva = ativa() {
                await viva.end(conteudoFinal, dismissalPolicy: .after(agora.addingTimeInterval(8)))
            }
            return
        }

        // `staleDate` no fim da janela do "Encerrar?": é o único aviso que o
        // sistema aceita de que aquele estado tem prazo. Não troca o rótulo
        // sozinho (ver o cabeçalho do widget), mas marca a atividade como
        // desatualizada em vez de deixá-la parecendo fresca.
        let prazo = estado.confirmandoEncerrarAte

        if let viva = ativa() {
            await viva.update(ActivityContent(state: conteudo, staleDate: prazo))
            return
        }
        do {
            _ = try Activity.request(
                attributes: AtributosDoTreinoAoVivo(nomeDoTreino: sessao?.treinoNome ?? ""),
                content: ActivityContent(state: conteudo, staleDate: prazo),
                pushType: nil)
        } catch {
            // Silêncio proposital. Ver o cabeçalho do enum.
        }
    }

    /// `.immediate`: com o padrão, a atividade fica até 4 h parada na tela
    /// depois de encerrada, e quem acabou o treino passaria a tarde vendo um
    /// treino morto na tela bloqueada.
    public static func encerrarTudo() async {
        for atividade in Activity<AtributosDoTreinoAoVivo>.activities {
            await atividade.end(nil, dismissalPolicy: .immediate)
        }
    }

    private static func ativa() -> Activity<AtributosDoTreinoAoVivo>? {
        Activity<AtributosDoTreinoAoVivo>.activities.first {
            $0.activityState == .active || $0.activityState == .stale
        }
    }
}
#endif
