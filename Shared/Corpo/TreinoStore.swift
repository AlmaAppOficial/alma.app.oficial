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
//  campo, com datas em ms de época (ver `TreinoEmCurso.swift`). E, como no
//  jejum, `UserDefaults.standard`: o `AlmaWatch` NÃO lê este disco — o que vai
//  para o relógio passa pelo `WatchBridge`, como o jejum passa.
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

    init(store: UserDefaults = .standard) {
        self.store = store
        emCurso = Self.ler(de: store)
    }

    /// A leitura, pública e pura, para o harness provar que o formato antigo
    /// abre — sem precisar de um `TreinoStore` inteiro.
    static func ler(de store: UserDefaults) -> TreinoEmCurso? {
        guard let d = store.data(forKey: Chave.emCurso) else { return nil }
        return decodificar(d)
    }

    static func decodificar(_ d: Data) -> TreinoEmCurso? {
        try? JSONDecoder().decode(TreinoEmCurso.self, from: d)
    }

    static func codificar(_ v: TreinoEmCurso) -> Data? {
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
