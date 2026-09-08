// TreinoAtributosAoVivo.swift
// Alma — Corpo · o contrato entre o app e a extensão, para o TREINO.
//
// ═══════════════════════════════════════════════════════════════════════════
// POR QUE ESTE ALVO TEM BOTÕES E O DO JEJUM NÃO
//
// `JejumAoVivoWidget.swift` recusa botões POR ESCRITO, e a recusa era boa para
// o jejum: manteve iOS e Android iguais e evitou um alvo de App Intents por
// causa de "pausar". A frase está lá até hoje:
//
//     "Botões (pausar/encerrar pela tela bloqueada) exigem `AppIntents` e um
//      alvo compartilhado com o app — é uma segunda funcionalidade, não um
//      detalhe desta. O Android também não tem (…). Manter os dois iguais é
//      escolha, não omissão."
//
// **Para o TREINO, o Assis revogou essa recusa conscientemente em 07/09/2026:**
//
//     "quero botões do widget na página bloqueada, não importa se isso vai
//      tomar o tempo e o custo que for. Precisa ser assim para o treino ser
//      útil e não ter que ficar com o telefone desbloqueado o tempo todo."
//
// A diferença entre os dois casos é de FREQUÊNCIA, não de gosto. Um jejum tem
// duas transições em dezesseis horas; um treino tem uma a cada trinta segundos.
// No jejum, abrir o app é aceitável. No treino, abrir o app É o defeito.
//
// **Critério de aceite, dele:** se a pessoa ainda precisar destravar o telefone
// entre séries, isto aqui não está entregue.
//
// Portanto: a assimetria treino×jejum é DECISÃO REGISTRADA. Quem for
// "consertar" a inconsistência tirando os botões do treino está desfazendo um
// pedido explícito do dono — leia este cabeçalho inteiro antes.
//
// ═══════════════════════════════════════════════════════════════════════════
// O NOME DO EXERCÍCIO APARECE NA TELA BLOQUEADA — E ISSO CONTRARIA UM COMENTÁRIO
//
// `DescansoDoTreino.swift` diz, sobre o AVISO local:
//
//     "Título do aviso. Genérico de propósito: aparece na tela bloqueada, onde
//      pode ser lido por quem está do lado. Nome de exercício e número de série
//      ficam DENTRO do app."
//
// Aquilo continua valendo **para a notificação**. Para a ATIVIDADE AO VIVO, o
// Assis decidiu o contrário em 07/09: o nome do exercício aparece. Motivo: uma
// atividade que não diz qual exercício é não serve para conduzir o treino, que
// é o pedido inteiro. E nome de exercício não é dado sensível pela régua deste
// projeto — a regra dura é sobre humor, ciclo, gravidez, vícios e saúde
// (CLAUDE.md, corregedoria).
//
// Se alguém "uniformizar" isso escondendo o nome, quebra a funcionalidade.
//
// ═══════════════════════════════════════════════════════════════════════════
// O `Marcador` VIAJA NO ESTADO, E É O QUE TORNA O BOTÃO SEGURO
//
// A extensão desenha SEMPRE a partir do `ContentState`. Pondo o marcador aqui,
// o botão afirma o que a pessoa REALMENTE VIU — não o que o processo acha. É
// isso que faz a idempotência sair de graça: dois toques carregam o mesmo
// marcador, e o segundo é recusado por `aplicar` (ver `TreinoEmCurso.swift`).
//
// ═══════════════════════════════════════════════════════════════════════════
// NADA AQUI PODE ENVELHECER
//
// Mesma regra do jejum: o que muda com o tempo é desenhado pelo SISTEMA a
// partir de DATAS (`descansoTerminaEm`, `confirmandoEncerrarAte`); o que é
// texto é fixo e continua verdadeiro sem atualização nenhuma. "Faltam 12 s"
// como texto viraria mentira em treze segundos, com o app fechado.
//
// PRIVACIDADE: `pushType: nil`, como no jejum. O estado sai do App Group e vai
// para o `.appex` no mesmo aparelho. Nenhum byte sai daqui.

import Foundation

#if canImport(ActivityKit) && os(iOS)
import ActivityKit

@available(iOS 16.2, *)
public struct AtributosDoTreinoAoVivo: ActivityAttributes {

    public struct ContentState: Codable, Hashable {
        // ── o marcador (ver o cabeçalho) ──────────────────────────────────
        /// Qual sessão este estado descreve.
        public var sessaoId: String
        /// Em que ponto da história dela. Todo botão carrega este par.
        public var relogio: Int

        // ── onde a pessoa está ────────────────────────────────────────────
        public var nomeDoExercicio: String
        public var serie: Int
        public var seriesTotais: Int
        public var indice: Int
        public var total: Int

        // ── o descanso, como DATAS ────────────────────────────────────────
        /// `nil` fora do descanso. O sistema desenha a contagem sozinho.
        public var descansoComecouEm: Date?
        public var descansoTerminaEm: Date?

        /// Até quando o botão mostra "Encerrar?". `nil` = botão normal.
        ///
        /// É uma DATA, não um booleano, porque a expiração é derivada e
        /// ninguém a grava: com um booleano a extensão não teria como mostrar
        /// que a janela está acabando. Com a data, o sistema desenha a
        /// contagem regressiva e a pessoa VÊ o pedido esvaziar.
        public var confirmandoEncerrarAte: Date?

        /// O treino acabou: o card vira o resumo final e some em segundos.
        public var concluido: Bool
        /// "4 de 4 exercícios · 11 min" — a MESMA linha da tela do app e do
        /// aviso local. Uma fonte só; ver `ResumoDoTreino.linha`.
        public var linhaFinal: String?

        /// Muito tempo sem toque: "Ainda treinando?", sem botões de avanço,
        /// **com** o de encerrar. Decisão do Assis em 08/09; ver
        /// `TreinoEmCurso.minutosSemToqueParaDegradar`.
        public var degradado: Bool

        public init(sessaoId: String, relogio: Int, nomeDoExercicio: String,
                    serie: Int, seriesTotais: Int, indice: Int, total: Int,
                    descansoComecouEm: Date? = nil, descansoTerminaEm: Date? = nil,
                    confirmandoEncerrarAte: Date? = nil,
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

        public var estaDescansando: Bool { descansoTerminaEm != nil }
    }

    /// "Peito e tríceps". Fixo pela sessão inteira.
    public var nomeDoTreino: String

    public init(nomeDoTreino: String) {
        self.nomeDoTreino = nomeDoTreino
    }
}

#endif
