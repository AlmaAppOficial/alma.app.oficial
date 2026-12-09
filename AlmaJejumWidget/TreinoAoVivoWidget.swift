// TreinoAoVivoWidget.swift
// Alma — o treino na tela bloqueada e na Ilha Dinâmica, COM BOTÕES.
//
// ═══════════════════════════════════════════════════════════════════════════
// LEIA `TreinoAtributosAoVivo.swift` ANTES DE MEXER AQUI
//
// Lá está registrado, por extenso, POR QUE este alvo tem botões e o do jejum
// não — e que a assimetria é decisão do Assis de 07/09/2026, não inconsistência
// a corrigir. Quem "uniformizar" tirando os botões desfaz o pedido do dono.
//
// ═══════════════════════════════════════════════════════════════════════════
// iOS 16.2–16.9 VÊ A ATIVIDADE SEM BOTÕES — E A TELA DIZ ISSO
//
// `Button(intent:)` em Live Activity exige iOS 17. Abaixo disso o sistema
// simplesmente não desenha botão nenhum, e a alternativa seria uma tela que
// parece quebrada (um cronômetro e nada para tocar).
//
// A decisão, do Assis: a atividade APARECE mesmo assim — o cronômetro de
// descanso na tela bloqueada já vale sozinho — e a interface EXPLICA a
// ausência. O texto diz que é preciso iOS 17, e não some no silêncio.
//
// ⚠️ A AUSÊNCIA É LIMITAÇÃO DE SISTEMA, NÃO ESCOLHA DE PRODUTO. Quem ler este
// arquivo daqui a um ano e achar que "faltou implementar os botões no ramo do
// 16" está lendo errado: não há o que implementar, a API não existe lá.
//
// ═══════════════════════════════════════════════════════════════════════════
// A VOLTA DO "Encerrar?" AO NORMAL — O QUE É VISÍVEL E O QUE NÃO É
//
// A expiração dos 5 s é DERIVADA e ninguém a grava (é o que impede os dois
// processos de divergirem). Consequência honesta: a extensão não é redesenhada
// no instante em que a janela vence, porque nenhuma escrita acontece ali.
//
// O que a pessoa VÊ, então:
//   · uma contagem regressiva ao lado de "Encerrar?", desenhada pelo SISTEMA a
//     partir da data — ela esvazia sozinha, sem app, e é o sinal visível;
//   · `staleDate` na atividade, que marca o estado como desatualizado;
//   · e no toque seguinte, seja qual for, o rótulo volta ao normal — porque
//     `AcoesDoTreinoAoVivo` republica a partir do DISCO, e um
//     `.pedidoExpirado` corrige a tela em vez de encerrar o treino.
//
// O que NÃO acontece: o rótulo virar "Encerrar" sozinho no segundo 5,001 sem
// nenhum toque. Isso exigiria uma escrita agendada — que traria de volta
// exatamente a divergência entre processos que o desenho evita.
//
// ⚠️ ISTO NÃO É VENDIDO COMO COMPLETO. A volta ao normal é PARCIAL, e está
// escrito aqui de propósito para ninguém descobrir sozinho e achar que é bug.
// A troca foi decidida pelo Assis em 07/09 com esta régua, que vale para o
// projeto inteiro:
//
//     INCÔMODO VISÍVEL PERDE PARA DEFEITO INVISÍVEL, SEMPRE.
//
// O rótulo teimoso é um incômodo que a pessoa vê e entende. Uma escrita
// agendada para "consertá-lo" seria um segundo escritor mexendo no estado sem
// ninguém tocar em nada — defeito de dado, que aparece semanas depois como
// série avançada a mais ou treino encerrado sozinho.
//
// E o pior caso do toque atrasado é BENIGNO por construção: `aplicar` devolve
// `.pedidoExpirado`, o intent republica a partir do disco, e a tela se corrige.
// A pessoa não perde o treino — no máximo o toque não faz nada. Essa
// assimetria (o erro cai para o lado seguro) é o que torna a troca aceitável.

import ActivityKit
import WidgetKit
import SwiftUI
#if canImport(AppIntents)
import AppIntents
#endif

@available(iOS 16.2, *)
struct TreinoAoVivoWidget: Widget {
    var body: some WidgetConfiguration {
        ActivityConfiguration(for: AtributosDoTreinoAoVivo.self) { contexto in
            TelaBloqueadaDoTreino(atributos: contexto.attributes, estado: contexto.state)
                .activityBackgroundTint(CoresDoTreinoAoVivo.fundo)
                .activitySystemActionForegroundColor(CoresDoTreinoAoVivo.verdeClaro)

        } dynamicIsland: { contexto in
            DynamicIsland {
                DynamicIslandExpandedRegion(.leading) {
                    VStack(alignment: .leading, spacing: 2) {
                        Text(contexto.attributes.nomeDoTreino)
                            .font(.caption2)
                            .foregroundStyle(.secondary)
                            .lineLimit(1)
                        Text(contexto.state.nomeDoExercicio)
                            .font(.headline)
                            .foregroundStyle(CoresDoTreinoAoVivo.verdeClaro)
                            .lineLimit(1)
                    }
                }
                DynamicIslandExpandedRegion(.trailing) {
                    CronometroDoDescanso(estado: contexto.state, fonte: .title2)
                }
                DynamicIslandExpandedRegion(.bottom) {
                    VStack(spacing: 8) {
                        LinhaDeProgressoDoTreino(estado: contexto.state)
                        BotoesDoTreino(estado: contexto.state)
                    }
                }
            } compactLeading: {
                Image(systemName: contexto.state.estaDescansando ? "timer" : "figure.strengthtraining.traditional")
                    .foregroundStyle(CoresDoTreinoAoVivo.verdeClaro)
                    .accessibilityLabel(contexto.state.estaDescansando ? "Descanso" : "Treino em curso")
            } compactTrailing: {
                CronometroDoDescanso(estado: contexto.state, fonte: .caption2)
                    .frame(maxWidth: 44)
            } minimal: {
                Image(systemName: "figure.strengthtraining.traditional")
                    .foregroundStyle(CoresDoTreinoAoVivo.verdeClaro)
                    .accessibilityLabel("Treino")
            }
        }
    }
}

// MARK: - Tela bloqueada

@available(iOS 16.2, *)
private struct TelaBloqueadaDoTreino: View {
    let atributos: AtributosDoTreinoAoVivo
    let estado: AtributosDoTreinoAoVivo.ContentState

    var body: some View {
        if estado.concluido {
            // O fechamento do ciclo na MESMA superfície onde a pessoa tocou.
            // Sem botões: não há mais nada a fazer, e um botão morto aqui seria
            // pior que nenhum.
            HStack(spacing: 12) {
                Image(systemName: "checkmark.seal.fill")
                    .font(.system(size: 34))
                    .foregroundStyle(CoresDoTreinoAoVivo.verdeClaro)
                VStack(alignment: .leading, spacing: 3) {
                    Text("Treino concluído")
                        .font(.headline)
                        .foregroundStyle(.white)
                    if let linha = estado.linhaFinal {
                        Text(linha)
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.7))
                            .lineLimit(1)
                            .minimumScaleFactor(0.8)
                    }
                    Text(atributos.nomeDoTreino)
                        .font(.caption2)
                        .foregroundStyle(.white.opacity(0.5))
                        .lineLimit(1)
                }
                Spacer(minLength: 0)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 14)
        } else {
            emCurso
        }
    }

    private var emCurso: some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 6) {
                Image(systemName: estado.estaDescansando ? "timer" : "figure.strengthtraining.traditional")
                    .font(.footnote)
                    .foregroundStyle(CoresDoTreinoAoVivo.verdeClaro)
                Text(atributos.nomeDoTreino)
                    .font(.footnote.weight(.semibold))
                    .foregroundStyle(.white.opacity(0.85))
                    .lineLimit(1)
                Spacer(minLength: 0)
                Text("\(estado.indice + 1) de \(estado.total)")
                    .font(.caption2)
                    .foregroundStyle(.white.opacity(0.55))
            }

            HStack(alignment: .firstTextBaseline, spacing: 10) {
                VStack(alignment: .leading, spacing: 2) {
                    // O nome do exercício APARECE — decisão registrada em
                    // `TreinoAtributosAoVivo.swift`. Sem ele a atividade não
                    // conduz o treino, que é o pedido inteiro.
                    Text(estado.nomeDoExercicio)
                        .font(.headline)
                        .foregroundStyle(.white)
                        .lineLimit(2)
                    Text("Série \(estado.serie) de \(estado.seriesTotais)")
                        .font(.caption)
                        .foregroundStyle(.white.opacity(0.7))
                }
                Spacer(minLength: 0)
                CronometroDoDescanso(estado: estado, fonte: .system(size: 30, weight: .bold, design: .rounded))
            }

            LinhaDeProgressoDoTreino(estado: estado)
            BotoesDoTreino(estado: estado)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }
}

// MARK: - Peças

/// O contador do descanso. Desenhado pelo SISTEMA a partir de duas datas —
/// anda sozinho, com o app fechado e o telefone travado. É o mesmo mecanismo
/// do jejum, e o motivo de o descanso não precisar de nenhum timer nosso.
///
/// Fora do descanso não há contador: mostrar "0" ou um traço piscando seria
/// ruído. O espaço fica para o nome do exercício.
@available(iOS 16.2, *)
private struct CronometroDoDescanso: View {
    let estado: AtributosDoTreinoAoVivo.ContentState
    let fonte: Font

    var body: some View {
        if let fim = estado.descansoTerminaEm, let inicio = estado.descansoComecouEm {
            Text(timerInterval: inicio...fim, countsDown: true)
                .font(fonte.monospacedDigit())
                .foregroundStyle(CoresDoTreinoAoVivo.verdeClaro)
                .lineLimit(1)
                .minimumScaleFactor(0.5)
                .frame(minWidth: 44)
        } else {
            EmptyView()
        }
    }
}

@available(iOS 16.2, *)
private struct LinhaDeProgressoDoTreino: View {
    let estado: AtributosDoTreinoAoVivo.ContentState

    var body: some View {
        if let fim = estado.descansoTerminaEm, let inicio = estado.descansoComecouEm {
            ProgressView(timerInterval: inicio...fim, countsDown: true)
                .labelsHidden()
                .progressViewStyle(.linear)
                .tint(CoresDoTreinoAoVivo.verdeClaro)
        } else {
            ProgressView(value: Double(estado.indice), total: Double(max(1, estado.total)))
                .progressViewStyle(.linear)
                .tint(CoresDoTreinoAoVivo.verdeClaro)
        }
    }
}

// MARK: - Os botões

/// A parte que só existe no iOS 17.
///
/// No 16.2–16.9 o `else` NÃO é um espaço vazio: é uma frase que explica a
/// ausência. Uma atividade com um buraco no lugar dos botões pareceria
/// defeito; dizendo "precisa do iOS 17", a pessoa entende o que está vendo.
@available(iOS 16.2, *)
private struct BotoesDoTreino: View {
    let estado: AtributosDoTreinoAoVivo.ContentState

    var body: some View {
        if #available(iOS 17.0, *) {
            HStack(spacing: 8) {
                // ☠️ DEGRADADO: sem botão de AVANÇO, com o de ENCERRAR.
                //
                // Muito tempo sem toque — o treino provavelmente morreu no
                // esquecimento, e oferecer "concluir série" num card assim é
                // oferecer avanço para uma sessão que já não descreve nada.
                //
                // Mas o "Encerrar" FICA, e isso é decisão explícita do Assis:
                // tirá-lo seria tirar da pessoa a única forma de fechar aquilo
                // SEM DESTRAVAR o telefone — que é o motivo desta frente
                // existir. Ele continua com a confirmação de dois toques.
                //
                // Nada é encerrado sozinho. O card degrada; o treino não.
                if estado.degradado {
                    Text("Ainda treinando?")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(.white.opacity(0.75))
                        .frame(maxWidth: .infinity, alignment: .leading)
                } else if estado.estaDescansando {
                    Button(intent: PularDescansoIntent(sessaoId: estado.sessaoId,
                                                       relogio: estado.relogio)) {
                        Label("Pular descanso", systemImage: "forward.fill")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.bordered)
                    .tint(CoresDoTreinoAoVivo.verdeClaro)
                } else {
                    // Age DIRETO, sem confirmação: é frequente e reversível.
                    Button(intent: ConcluirSerieIntent(sessaoId: estado.sessaoId,
                                                       relogio: estado.relogio)) {
                        Label("Concluir série", systemImage: "checkmark")
                            .font(.caption.weight(.semibold))
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(CoresDoTreinoAoVivo.verdeBotao)
                }

                BotaoDeEncerrar(estado: estado)
            }
        } else {
            Text("Botões na tela bloqueada precisam do iOS 17. Abra o Alma para conduzir o treino.")
                .font(.caption2)
                .foregroundStyle(.white.opacity(0.6))
                .lineLimit(2)
                .minimumScaleFactor(0.85)
        }
    }
}

/// Dois estados, dois intents diferentes. O rótulo "Encerrar?" e a contagem
/// regressiva vêm de `confirmandoEncerrarAte`, que só viaja enquanto o pedido
/// AINDA vale (ver `estadoAoVivoDoTreino`). Um pedido vencido nunca chega aqui
/// como armado — a tela não mente sobre o que o toque vai fazer.
@available(iOS 17.0, *)
private struct BotaoDeEncerrar: View {
    let estado: AtributosDoTreinoAoVivo.ContentState

    var body: some View {
        if let ate = estado.confirmandoEncerrarAte {
            Button(intent: ConfirmarEncerrarIntent(sessaoId: estado.sessaoId,
                                                   relogio: estado.relogio)) {
                HStack(spacing: 4) {
                    Text("Encerrar?")
                        .font(.caption.weight(.bold))
                    // A contagem que esvazia sozinha. É o sinal visível de que
                    // a janela está indo embora — ver o cabeçalho do arquivo.
                    Text(timerInterval: Date()...ate, countsDown: true)
                        .font(.caption2.monospacedDigit())
                        .frame(maxWidth: 28)
                }
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(CoresDoTreinoAoVivo.encerrar)
        } else {
            Button(intent: PedirEncerrarIntent(sessaoId: estado.sessaoId,
                                               relogio: estado.relogio)) {
                Label("Encerrar", systemImage: "xmark")
                    .font(.caption.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(CoresDoTreinoAoVivo.encerrar)
        }
    }
}

// MARK: - Cores
//
// Repetidas aqui pelo mesmo motivo do jejum: `CorpoTheme` mora no alvo do app,
// e trazê-lo arrastaria SwiftUI de tela e o módulo inteiro para dentro do
// `.appex`. Se a marca mudar, muda nos dois lugares.
//   [09/12/2026] paleta nova, só verde. Texto e ícone usam o verde claro.
//   O botão cheio usa o verde escuro, para o rótulo branco ter contraste.
//   "Encerrar" usa o vermelho do sistema: a cor ali avisa, não enfeita.

private enum CoresDoTreinoAoVivo {
    static let verdeClaro = Color(red: 0x8F / 255, green: 0xE3 / 255, blue: 0xD0 / 255) // 8FE3D0
    static let verdeBotao = Color(red: 0x0F / 255, green: 0x76 / 255, blue: 0x6E / 255) // 0F766E
    static let encerrar = Color.red
    static let fundo = Color(red: 0x08 / 255, green: 0x13 / 255, blue: 0x0F / 255).opacity(0.9)
}
