// TreinoIntents.swift
// Alma — Corpo · os botões da tela bloqueada.
//
// ═══════════════════════════════════════════════════════════════════════════
// ⚠️ EM QUAL PROCESSO ISTO RODA — MEDIDO, NÃO SUPOSTO
//
// A documentação da Apple diz que um intent que adota `LiveActivityIntent`
// roda NO PROCESSO DO APP. O desenho de 07/09 (§0.4) recusou apostar nisso,
// por causa da Regra 5 do projeto (relatório de terceiro é pista, nunca prova),
// e mandou medir no aparelho.
//
//   ✅ MEDIÇÃO FEITA — não é mais pendente, e não é mais afirmação de terceiro.
//
//   PROCESSO MEDIDO: Alma.App.Oficial
//   AÇÃO:            pularDescanso (toque real na tela bloqueada)
//   DATA:            2026-09-08T10:22:24Z
//   APARELHO:        iPhone 14 Pro do Assis (iOS 27.0, iPhone15,2)
//   COMO:            `carimbarProcesso()` grava
//                    `ProcessInfo.processInfo.processName` na chave
//                    `treinoAoVivo_processo` do App Group a cada toque; lido
//                    de volta com
//                    `xcrun devicectl device copy from --domain-type
//                     appGroupDataContainer --domain-identifier
//                     group.com.almaapp.shared`.
//
//   RESULTADO: **o intent roda no processo do APP**, confirmando a
//   documentação da Apple. Registrado mesmo confirmando, porque afirmação
//   verificada com carimbo vale e herdada não — e porque isto é estado de
//   PLATAFORMA, que pode mudar com uma versão do iOS sem ninguém tocar no
//   repositório. Se alguém rodar de novo e der outra coisa, o desenho aguenta
//   (ver o parágrafo seguinte), mas ESTE CARIMBO precisa ser atualizado.
//
//   ⚠️ NÃO CONFUNDIR `processName` COM `ultimoEditor`. Na mesma medição, o
//   disco registrou `ultimoEditor = "aovivo"` enquanto o processo era o do
//   app. Não é contradição: `ultimoEditor` diz de qual INTERFACE veio o
//   comando (tela bloqueada × tela do app), e é passado à mão por quem chama;
//   `processName` diz em qual PROCESSO ele executou. São perguntas diferentes,
//   e foi por medir as duas que ficou claro que a de cima não responde a de
//   baixo.
//
// **E o desenho não depende da resposta**, o que é o ponto: o estado mora no
// App Group, alcançável pelos dois processos, e toda escrita passa por
// `TreinoStore.executar` (ler-do-disco → aplicar → gravar). Se der o app,
// ótimo. Se der a extensão, funciona igual — e aí o entitlement de
// `AlmaJejumWidget.entitlements` deixa de ser precaução e vira obrigação.
// (Ele já está lá e já foi provado no binário; ver o commit do App Group.)
//
// ═══════════════════════════════════════════════════════════════════════════
// POR QUE `LiveActivityIntent` E NÃO `AppIntent` PURO
//
// `AppIntent` comum num botão de Live Activity abre o app. É exatamente o que
// o Assis NÃO quer: "não ter que ficar com o telefone desbloqueado o tempo
// todo". `LiveActivityIntent` executa sem trazer o app para a frente — é o
// único tipo que serve ao pedido.
//
// `openAppWhenRun` fica `false` em todos. Se alguém puser `true` em qualquer
// um destes intents, o critério de aceite quebra inteiro e em silêncio: o
// botão continua funcionando, mas o telefone passa a desbloquear a cada série.
//
// ═══════════════════════════════════════════════════════════════════════════
// iOS 17 É O PISO DOS BOTÕES
//
// `Button(intent:)` em Live Activity exige iOS 17. Quem está entre 16.2 e 16.9
// vê a atividade SEM botões — e a interface diz isso, em vez de mostrar botões
// mortos. Ver `TreinoAoVivoWidget.swift`. A ausência é LIMITAÇÃO DE SISTEMA,
// não escolha de produto.

import Foundation

#if canImport(AppIntents)
import AppIntents

/// Carimba, uma vez por toque, em qual processo o intent rodou.
///
/// Não é telemetria: nada sai do aparelho, e a chave vive no App Group junto
/// com o resto. Existe só para transformar a suposição de §0.4 em medição, e
/// para que a auditoria de aparelho consiga LER o resultado sem depurador.
@available(iOS 17.0, *)
func carimbarProcesso(_ acao: String) {
    guard let grupo = UserDefaults(suiteName: TreinoStore.appGroup) else { return }
    let carimbo = "\(ProcessInfo.processInfo.processName) · \(acao) · \(ISO8601DateFormatter().string(from: Date()))"
    grupo.set(carimbo, forKey: "treinoAoVivo_processo")
}

/// "Concluir série". AGE DIRETO, sem confirmação — decisão do Assis: é
/// frequente e reversível (a série seguinte é só mais um toque).
@available(iOS 17.0, *)
public struct ConcluirSerieIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Concluir série"
    public static var openAppWhenRun: Bool = false      // ⚠️ ver o cabeçalho

    @Parameter(title: "sessão") public var sessaoId: String
    @Parameter(title: "relógio") public var relogio: Int

    public init() {}
    public init(sessaoId: String, relogio: Int) {
        self.sessaoId = sessaoId
        self.relogio = relogio
    }

    public func perform() async throws -> some IntentResult {
        carimbarProcesso("concluirSerie")
        await AcoesDoTreinoAoVivo.executar(
            .concluirSerie(Marcador(sessaoId: sessaoId, relogio: relogio)))
        return .result()
    }
}

/// "Pular descanso".
@available(iOS 17.0, *)
public struct PularDescansoIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Pular descanso"
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "sessão") public var sessaoId: String
    @Parameter(title: "relógio") public var relogio: Int

    public init() {}
    public init(sessaoId: String, relogio: Int) {
        self.sessaoId = sessaoId
        self.relogio = relogio
    }

    public func perform() async throws -> some IntentResult {
        carimbarProcesso("pularDescanso")
        await AcoesDoTreinoAoVivo.executar(
            .pularDescanso(Marcador(sessaoId: sessaoId, relogio: relogio)))
        return .result()
    }
}

/// Primeiro toque em "Encerrar": ARMA e vira "Encerrar?". Não encerra nada.
@available(iOS 17.0, *)
public struct PedirEncerrarIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Encerrar treino"
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "sessão") public var sessaoId: String
    @Parameter(title: "relógio") public var relogio: Int

    public init() {}
    public init(sessaoId: String, relogio: Int) {
        self.sessaoId = sessaoId
        self.relogio = relogio
    }

    public func perform() async throws -> some IntentResult {
        carimbarProcesso("pedirEncerrar")
        await AcoesDoTreinoAoVivo.executar(
            .pedirEncerrar(Marcador(sessaoId: sessaoId, relogio: relogio)))
        return .result()
    }
}

/// Segundo toque, dentro da janela: encerra de verdade.
///
/// A confirmação acontece DENTRO da atividade, sem abrir o app — abrir o app
/// derrubaria o motivo de existir do pedido do Assis.
@available(iOS 17.0, *)
public struct ConfirmarEncerrarIntent: LiveActivityIntent {
    public static var title: LocalizedStringResource = "Confirmar encerrar"
    public static var openAppWhenRun: Bool = false

    @Parameter(title: "sessão") public var sessaoId: String
    @Parameter(title: "relógio") public var relogio: Int

    public init() {}
    public init(sessaoId: String, relogio: Int) {
        self.sessaoId = sessaoId
        self.relogio = relogio
    }

    public func perform() async throws -> some IntentResult {
        carimbarProcesso("confirmarEncerrar")
        await AcoesDoTreinoAoVivo.executar(
            .confirmarEncerrar(Marcador(sessaoId: sessaoId, relogio: relogio)))
        return .result()
    }
}

// MARK: - O que todo botão faz

/// Ponto único: aplica o comando no disco compartilhado e republica a
/// atividade a partir do que FICOU GRAVADO.
///
/// Republicar a partir do disco, e não do que o comando pretendia, é o que faz
/// um comando recusado (`.jaAplicado`, `.pedidoExpirado`) corrigir a tela em
/// vez de deixá-la mentindo: o widget volta a desenhar o estado real, com o
/// marcador real, e o próximo toque já carrega o valor certo.
@available(iOS 17.0, *)
enum AcoesDoTreinoAoVivo {
    static func executar(_ comando: ComandoDeTreino) async {
        _ = TreinoStore.executar(comando, editor: "aovivo")
        guard let grupo = UserDefaults(suiteName: TreinoStore.appGroup) else { return }
        let depois = TreinoStore.ler(de: grupo)

        // [08/09] A OUTRA PONTA DO CAMINHO ÚNICO. Se este comando fechou o
        // treino, é AQUI que o dia é gravado e o retorno é dado — porque a
        // View não está viva para fazer isso.
        //
        // `appEmPrimeiroPlano: false` porque este caminho só roda quando a
        // pessoa tocou na TELA BLOQUEADA. Se ela estivesse com o app aberto,
        // teria tocado no botão da tela, e o `onChange` da View responderia
        // com a `completionView` — sem aviso. É essa distinção que impede o
        // retorno duplicado, e ela é decidida em `planoDeConclusao`.
        TreinoStore.concluir(sessao: depois, appEmPrimeiroPlano: false, em: grupo)

        // Republica DEPOIS de concluir: `concluir` marca `logRegistrado`, e o
        // card final tem de sair do estado já marcado. Na ordem inversa, o
        // resumo seria publicado a partir de uma sessão que ainda pediria
        // retorno de novo.
        await AtividadeAoVivoDoTreino.sincronizar(com: TreinoStore.ler(de: grupo))
    }
}

#endif
