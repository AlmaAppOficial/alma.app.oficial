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
#if canImport(UserNotifications) && os(iOS)
import UserNotifications
#endif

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
    ///
    /// [07/09] O `didSet` também republica a atividade ao vivo. Ficar num
    /// ponto só é de propósito: toda transição do treino passa por aqui
    /// (`iniciar`, `completarSerie`, `pularExercicio`, `pularDescanso`,
    /// `sincronizar`, `encerrar`), e pendurar a republicação em cada método
    /// seria seis lugares para alguém esquecer um.
    @Published private(set) var emCurso: TreinoEmCurso? {
        didSet {
            if !recarregando { persistirEmCurso() }
            // ⚠️ O `#if` não é cosmético: este arquivo é COMPILADO NO MAC pelo
            // `_scripts/rodar_testes_treino_aovivo.sh`, onde `ActivityKit` não
            // existe. Sem a guarda, o harness inteiro para de compilar — e um
            // harness que não compila não é teste vermelho, é a AUSÊNCIA de
            // teste. Mesma razão de `estadoAoVivoDoTreino` viver fora do `#if`.
            #if canImport(ActivityKit) && os(iOS)
            let atual = emCurso
            Task { @MainActor in
                guard #available(iOS 16.2, *) else { return }
                await AtividadeAoVivoDoTreino.sincronizar(com: atual)
            }
            #endif
        }
    }

    /// Ligado só durante `recarregarDoDisco()`.
    ///
    /// Sem ele, reler do disco dispararia uma gravação de volta — uma escrita
    /// a mais, com o outro processo possivelmente escrevendo ao mesmo tempo,
    /// para regravar exatamente os bytes que acabaram de ser lidos. Não
    /// corromperia nada hoje, mas é escrita gratuita num ponto onde a corrida
    /// entre dois processos é justamente o que estamos evitando.
    private var recarregando = false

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

    // MARK: - O caminho dos DOIS processos (app e extensão)

    /// A disciplina de escrita do §3.4 do desenho: **LÊ DO DISCO** → aplica →
    /// grava. Nunca "grava o que eu tenho na memória".
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// POR QUE É `nonisolated static` E NÃO UM MÉTODO DO SINGLETON
    ///
    /// Este é o único caminho de escrita que a EXTENSÃO pode usar. Um botão de
    /// tela bloqueada roda fora do app, possivelmente num lançamento a frio,
    /// onde `TreinoStore.shared` ou não existe ou acabou de nascer com uma
    /// leitura que pode já estar velha. Um `@Published` publicado num processo
    /// não chega ao outro.
    ///
    /// Ler do disco a cada comando parece desperdício e não é: é justamente o
    /// que faz o `relogioDeEdicao` significar alguma coisa. Se o comando fosse
    /// aplicado sobre a cópia em memória de quem chamou, o marcador seria
    /// comparado contra um estado que talvez ninguém tenha gravado — e o
    /// §3.5 (o caso feio) voltaria inteiro. É o que a família H prova, contra
    /// um `UserDefaults` de verdade, e o que a mutação H-M2 derruba.
    ///
    /// `editor` é só diagnóstico: "app" ou "aovivo".
    @discardableResult
    nonisolated static func executar(_ comando: ComandoDeTreino,
                                     agora: Int64 = TreinoEmCurso.agoraMs(),
                                     editor: String,
                                     em suite: UserDefaults? = nil) -> ResultadoDaAplicacao {
        guard let disco = suite ?? UserDefaults(suiteName: appGroup) else { return .semSessao }
        let noDisco = ler(de: disco)
        let resultado = aplicar(comando, sobre: noDisco, agora: agora, editor: editor)
        switch resultado {
        case .aplicado(let novo):
            if let d = codificar(novo) { disco.set(d, forKey: Chave.emCurso) }
        case .encerrado:
            disco.removeObject(forKey: Chave.emCurso)
        case .jaAplicado, .pedidoExpirado, .sessaoErrada, .semSessao:
            break   // NÃO grava nada. É o ponto inteiro.
        }
        return resultado
    }

    /// A porta do APP para o mesmo caminho. Passa pelo disco como a extensão
    /// passa — de propósito: dois caminhos de escrita seriam duas verdades, e
    /// o app perderia a proteção do marcador que a extensão tem.
    @discardableResult
    func executar(_ comando: ComandoDeTreino,
                  agora: Int64 = TreinoEmCurso.agoraMs()) -> ResultadoDaAplicacao {
        let r = Self.executar(comando, agora: agora, editor: "app", em: store)
        // Republica o que ficou NO DISCO, não o que eu achava que ia ficar.
        recarregarDoDisco()
        return r
    }

    /// Relê do disco e republica. É o passo que fecha o caso feio de §3.5:
    /// chamado quando o app volta ao primeiro plano, ele faz a tela mostrar o
    /// que o botão da tela bloqueada gravou.
    ///
    /// Atribui direto ao armazenamento publicado para NÃO reescrever o disco —
    /// `emCurso` tem `didSet { persistirEmCurso() }`, e uma releitura que
    /// regrava é uma escrita a mais competindo com o outro processo por nada.
    func recarregarDoDisco() {
        let doDisco = Self.ler(de: store)
        guard doDisco != emCurso else { return }
        recarregando = true
        emCurso = doDisco
        recarregando = false
    }

    // MARK: - O retorno de conclusão (um caminho, os dois lados)

    /// Dá o retorno de fim de treino e GRAVA O DIA no histórico.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// ESTE É O ÚNICO CAMINHO. Chamado pela View (app em primeiro plano) e
    /// pelo intent do botão da tela bloqueada (fora do app). A DECISÃO de o
    /// que mostrar não está aqui — está em `planoDeConclusao`, que é pura e
    /// entra no arnês. Aqui só se executa o plano.
    ///
    /// Antes de 08/09 a gravação do dia morava na `WorkoutSessionView`, e
    /// quem concluísse pela tela bloqueada perdia o registro em silêncio.
    /// Ver o cabeçalho de `ConclusaoDoTreino.swift`.
    ///
    /// ⚠️ `logRegistrado` só é marcado se a gravação DEVOLVEU `true`. Escrita
    /// que não pegou deixa a trava desarmada de propósito: o `garantirSessao`
    /// da View recolhe o dia depois. Marcar sem gravar perderia o treino.
    @discardableResult
    nonisolated static func concluir(sessao: TreinoEmCurso?,
                                     appEmPrimeiroPlano: Bool,
                                     agora: Int64 = TreinoEmCurso.agoraMs(),
                                     em suite: UserDefaults? = nil,
                                     historico: UserDefaults? = .standard) -> PlanoDeConclusao {
        let plano = planoDeConclusao(para: sessao, appEmPrimeiroPlano: appEmPrimeiroPlano, agora: agora)
        guard plano != .nada, let sessao else { return .nada }

        let dia = RegistroDoDiaDeTreino.chaveDoDia(Date(timeIntervalSince1970: TimeInterval(agora) / 1000))
        let gravou = RegistroDoDiaDeTreino.gravar(dia: dia, em: historico)

        if gravou, let disco = suite ?? UserDefaults(suiteName: appGroup) {
            var marcada = sessao
            marcada.logRegistrado = true
            if let d = codificar(marcada) { disco.set(d, forKey: Chave.emCurso) }
        }

        #if canImport(UserNotifications) && os(iOS)
        if case .cardEAviso(let resumo) = plano { avisarConclusao(resumo) }
        #endif
        return plano
    }

    #if canImport(UserNotifications) && os(iOS)
    /// Disparo único, dono `.conclusao`, prefixo `treino_`. Ver o comentário
    /// do dono em `GradeDeLembretes` — é a quarta vez que este projeto explica
    /// por que o prefixo não pode ser `workout`.
    nonisolated private static func avisarConclusao(_ resumo: ResumoDoTreino) {
        let c = UNMutableNotificationContent()
        c.title = RegrasDeConclusao.tituloDoAviso
        c.body  = RegrasDeConclusao.corpoDoAviso(resumo)
        c.sound = .default
        c.categoryIdentifier = "ALMA_LEMBRETE"
        // 1 s e não 0: `UNTimeIntervalNotificationTrigger` recusa 0.
        let g = UNTimeIntervalNotificationTrigger(timeInterval: 1, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: RegrasDeConclusao.idDoAviso, content: c, trigger: g))
    }
    #endif

    /// A porta do app. Passa pelo mesmo caminho estático.
    @discardableResult
    func concluir(appEmPrimeiroPlano: Bool, agora: Int64 = TreinoEmCurso.agoraMs()) -> PlanoDeConclusao {
        let plano = Self.concluir(sessao: emCurso, appEmPrimeiroPlano: appEmPrimeiroPlano,
                                  agora: agora, em: store)
        recarregarDoDisco()
        return plano
    }

    // MARK: - O cronômetro na tela bloqueada

    /// Põe a atividade ao vivo de acordo com o estado atual do treino.
    ///
    /// Chamada em toda transição e na volta ao primeiro plano — os mesmos
    /// gatilhos do `sincronizarCronometroDaTelaBloqueada()` do jejum, e pelos
    /// mesmos dois motivos que nenhuma transição sozinha cobre: recriar a
    /// atividade depois do teto de 8 h do iOS, e limpar uma atividade órfã de
    /// um treino já encerrado.
    ///
    /// ⚠️ NÃO passa por interruptor de notificação nenhum. A atividade ao vivo
    /// tem autorização PRÓPRIA no iOS (Ajustes › Alma › Atividades ao Vivo);
    /// filtrá-la por outro interruptor esconderia o treino de quem só desligou
    /// os avisos. Mesma decisão, com a mesma justificativa, do jejum.
    func sincronizarAtividadeAoVivo() async {
        #if canImport(ActivityKit) && os(iOS)
        guard #available(iOS 16.2, *) else { return }
        await AtividadeAoVivoDoTreino.sincronizar(com: emCurso)
        #endif
    }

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
