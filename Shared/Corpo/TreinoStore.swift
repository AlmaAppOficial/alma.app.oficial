//
//  TreinoStore.swift
//  Corpo & Alma
//
//  Onde o treino EM CURSO é gravado. Cópia deliberada do desenho de
//  `JejumStore.swift` — inclusive nos nomes — e porte 1:1 de
//  `corpo/data/TreinoStore.kt` (Android). O Assis pediu que o treino não
//  inventasse um desenho novo: "o jejum é o modelo".
//
//  ═══════════════════════════════════════════════════════════════════════════
//  A DIVISÃO DE TRABALHO
//
//  `TreinoEmCurso.swift` decide (funções puras sobre estado e instante). Este
//  arquivo LEMBRA (`UserDefaults`) e publica (`@Published emCurso`). A
//  `WorkoutSessionView` desenha o que este arquivo diz e chama as transições
//  daqui — não guarda mais o estado da sessão em `@State`.
//
//  ═══════════════════════════════════════════════════════════════════════════
//  INSTÂNCIA ÚNICA, E POR QUÊ
//
//  O `AppModel` é construído "a torto e a direito" (duas vezes por render da
//  Home, uma por mensagem de chat — ver `Models.swift`). Um treino em curso
//  precisa de UM objeto: a View, o `WatchBridge` (amanhã) e a Live Activity
//  (depois) têm de ver a mesma sessão no mesmo instante.
//
//  ═══════════════════════════════════════════════════════════════════════════
//  ⚠️ A CHAVE ESTÁ NO DISCO DE QUEM USA O APP
//
//  `treinoEmCurso` — o mesmo nome do Android. O JSON é o mesmo também, campo a
//  campo, com datas em ms de época (ver `TreinoEmCurso.swift`).
//
//  ⚠️ [2026-09-07] A SUÍTE MUDOU: era `UserDefaults.standard`, agora é o App
//  Group `group.com.almaapp.shared`. Não é arrumação — é requisito. O botão da
//  tela bloqueada roda num processo que NÃO alcança o `.standard` do app; com
//  a sessão lá, o botão apareceria e não faria nada.
//
//  O que já estiver gravado em `.standard` é MIGRADO no primeiro lançamento,
//  por `migrar(de:para:)`: copia, RELÊ do destino, e só então apaga a origem.
//  Se a suíte do grupo não abrir (entitlement faltando) ou a releitura não
//  bater, **a origem não é tocada** e o app continua funcionando no
//  `.standard`. Ver as asserções G2 e G3, e as mutações G-M1 e G-M2.
//
//  O `AlmaWatch` continua NÃO lendo este disco — o que vai para o relógio
//  passa pelo `WatchBridge`, como o jejum passa.
//
//  **Zero rede.** Nada daqui sai do aparelho.
//

import Foundation
import Combine

@MainActor
final class TreinoStore: ObservableObject {

    static let shared = TreinoStore()

    private let store: UserDefaults

    // MARK: Chaves
    private enum Chave {
        static let emCurso = "treinoEmCurso"
    }

    // MARK: Estado

    /// O treino acontecendo agora. `nil` = nenhum.
    @Published private(set) var emCurso: TreinoEmCurso? {
        didSet { persistirEmCurso() }
    }

    // MARK: Init

    /// ⚠️ [2026-09-07] O PADRÃO MUDOU DE `.standard` PARA O APP GROUP.
    ///
    /// Motivo: o botão da tela bloqueada roda num processo que **não alcança**
    /// `UserDefaults.standard` do app. Se a sessão continuasse lá, o botão
    /// apareceria e não faria nada — que é o pior defeito possível aqui,
    /// porque falha em silêncio e a pessoa só descobre na academia.
    ///
    /// A queda para `.standard` quando a suíte não abre não é otimismo: é o
    /// comportamento que mantém o app inteiro funcionando se o entitlement
    /// faltar. Nesse caso a migração não apaga nada (ver `migrar`).
    init(store: UserDefaults? = nil) {
        let grupo = store ?? UserDefaults(suiteName: TreinoStore.appGroup)
        self.store = grupo ?? .standard
        if store == nil {
            _ = Self.migrar(de: .standard, para: grupo)
        }
        emCurso = Self.ler(de: self.store)
    }

    static let appGroup = "group.com.almaapp.shared"

    // MARK: - Migração de `.standard` para o App Group

    public enum ResultadoDaMigracao: Equatable {
        /// Não havia sessão antiga. Caso comum.
        case nadaAMigrar
        /// Copiado, RELIDO do destino e conferido; a origem foi apagada.
        case migrado
        /// O grupo já tinha uma sessão legível — ela manda. A origem, que está
        /// superada, foi apagada para não sobrar duas cópias divergindo.
        case jaEstavaNoGrupo
        /// ☠️ A suíte do grupo não abriu (entitlement faltando, tipicamente).
        /// **A ORIGEM NÃO FOI TOCADA.**
        case semAcessoAoGrupo
        /// ☠️ Copiou, releu do destino e **não bateu**. **A ORIGEM NÃO FOI
        /// TOCADA.** Perder a sessão de quem atualizou é o dano que esta
        /// função existe para não causar.
        case verificacaoFalhou
    }

    /// Copia a sessão em curso de `.standard` para o App Group.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// A ORDEM É: COPIAR → RELER DO DESTINO → SÓ ENTÃO APAGAR A ORIGEM
    ///
    /// Nunca mover. Apagar antes de conferir transformaria qualquer falha de
    /// escrita na perda do treino da pessoa — e uma escrita em `UserDefaults`
    /// pode falhar por motivo que este código não controla (suíte inacessível
    /// porque o entitlement não chegou ao binário, que é exatamente o modo de
    /// falha que estamos com medo hoje).
    ///
    /// A releitura é do DESTINO e passa pelo decodificador, não é comparação
    /// dos bytes que acabamos de escrever: o que precisa ser verdade é "a
    /// sessão pode ser LIDA do grupo", não "a variável que eu tinha na mão
    /// continua igual a ela mesma". Comparar a cópia consigo mesma é o teste
    /// que passa sempre.
    ///
    /// Estático e com as duas suítes injetáveis: é o que permite ao harness
    /// encenar o grupo inacessível (`para: nil`) sem entitlement nenhum.
    @discardableResult
    nonisolated static func migrar(de origem: UserDefaults, para destino: UserDefaults?) -> ResultadoDaMigracao {
        guard let destino else { return .semAcessoAoGrupo }
        if destino === origem { return .nadaAMigrar }

        // O grupo manda. Se já há sessão legível lá, a de `.standard` está
        // superada — some, para não existirem duas cópias.
        if let noGrupo = destino.data(forKey: Chave.emCurso), decodificar(noGrupo) != nil {
            origem.removeObject(forKey: Chave.emCurso)
            return .jaEstavaNoGrupo
        }

        guard let bytes = origem.data(forKey: Chave.emCurso) else { return .nadaAMigrar }

        destino.set(bytes, forKey: Chave.emCurso)

        // RELÊ DO DESTINO. Se não voltar, ou não decodificar, a origem fica.
        guard let devolta = destino.data(forKey: Chave.emCurso),
              let sessao = decodificar(devolta),
              let original = decodificar(bytes),
              sessao == original else {
            return .verificacaoFalhou
        }

        origem.removeObject(forKey: Chave.emCurso)
        return .migrado
    }

    /// A leitura, pública e pura, para o harness provar que o formato antigo
    /// abre — sem precisar de um `TreinoStore` inteiro.
    nonisolated static func ler(de store: UserDefaults) -> TreinoEmCurso? {
        guard let d = store.data(forKey: Chave.emCurso) else { return nil }
        return decodificar(d)
    }

    /// `nonisolated` porque a migração a usa fora do ator principal — e porque
    /// decodificar bytes não toca em estado publicado nenhum.
    nonisolated static func decodificar(_ d: Data) -> TreinoEmCurso? {
        try? JSONDecoder().decode(TreinoEmCurso.self, from: d)
    }

    nonisolated static func codificar(_ v: TreinoEmCurso) -> Data? {
        let enc = JSONEncoder()
        enc.outputFormatting = [.sortedKeys]
        return try? enc.encode(v)
    }

    // MARK: - Ciclo de vida

    /// Começa uma sessão. Se já havia uma em curso, ela é substituída — quem
    /// começa outro treino não quer o anterior de volta.
    @discardableResult
    func iniciar(nomeDoTreino: String, exerciciosVestidos: [Exercise],
                 agora: Int64 = TreinoEmCurso.agoraMs(),
                 sessaoId: String = UUID().uuidString) -> TreinoEmCurso {
        let novo = TreinoEmCurso.comecando(nomeDoTreino: nomeDoTreino,
                                           exerciciosVestidos: exerciciosVestidos,
                                           agora: agora, sessaoId: sessaoId)
        emCurso = novo
        return novo
    }

    func completarSerie(agora: Int64 = TreinoEmCurso.agoraMs()) {
        guard let atual = emCurso else { return }
        emCurso = atual.completandoSerie(agora: agora)
    }

    func pularExercicio() {
        guard let atual = emCurso else { return }
        emCurso = atual.pulandoExercicio()
    }

    func pularDescanso() {
        guard let atual = emCurso else { return }
        emCurso = atual.pulandoDescanso()
    }

    /// Um tique do relógio de descanso: recalcula pelo relógio de parede. É
    /// também o que a restauração chama — um descanso que venceu com o app
    /// morto vira `.exercitando` aqui. Só grava se algo mudou.
    func sincronizar(agora: Int64 = TreinoEmCurso.agoraMs()) {
        guard let atual = emCurso else { return }
        let novo = atual.sincronizado(agora: agora)
        if novo != atual { emCurso = novo }
    }

    func anotouSerie() {
        guard let atual = emCurso else { return }
        emCurso = atual.comSerieAnotada()
    }

    /// Marca que a conclusão foi gravada. `true` só na PRIMEIRA vez — é o que a
    /// View usa para chamar `registrarTreinoConcluido` uma única vez, mesmo que
    /// a fase concluída seja redesenhada depois de uma restauração.
    func marcarLogRegistrado() -> Bool {
        guard let atual = emCurso, !atual.logRegistrado else { return false }
        emCurso = atual.comLogRegistrado()
        return true
    }

    /// Encerra a sessão (concluída ou abandonada). Não há histórico aqui: o
    /// registro do treino é `workoutDays`/`registroDeSeries`, como sempre.
    func encerrar() { emCurso = nil }

    #if DEBUG
    /// Semeia estado para conferência visual e harness. **DEBUG e nada mais.**
    func semear(_ v: TreinoEmCurso?) { emCurso = v }
    #endif

    // MARK: - Persistência

    private func persistirEmCurso() {
        guard let v = emCurso, let d = Self.codificar(v) else {
            store.removeObject(forKey: Chave.emCurso)
            return
        }
        store.set(d, forKey: Chave.emCurso)
    }
}
