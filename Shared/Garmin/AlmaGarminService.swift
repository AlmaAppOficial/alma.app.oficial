//
//  AlmaGarminService.swift
//  Alma · Treino da semana no Garmin
//
//  Envia o plano da semana para o app Alma no relógio (Connect IQ) e recebe
//  os treinos concluídos. Usa o Connect IQ Mobile SDK para iOS
//  (pacote https://github.com/garmin/connectiq-companion-app-sdk-ios).
//
//  O serviço é um singleton que vive o tempo todo do app, por isso os
//  blocos guardam `self` com referência forte. Os blocos do SDK são
//  @Sendable porque o SDK os chama fora da main thread (no Swift 6, um
//  bloco isolado na MainActor chamado em outra thread fecha o app).
//
//  Uso:
//    1. No início do app:           AlmaGarminService.shared.configurar()
//    2. Em .onOpenURL:              AlmaGarminService.shared.tratarURL(url)
//    3. Para escolher o relógio:    AlmaGarminService.shared.escolherRelogio()
//    4. Quando o plano mudar:       AlmaGarminService.shared.enviarPlano(plano)
//    5. Para receber treinos:       AlmaGarminService.shared.aoConcluirTreino = { ... }
//

#if canImport(ConnectIQ)
import Combine
import ConnectIQ
import Foundation

@MainActor
final class AlmaGarminService: NSObject, ObservableObject {

    static let shared = AlmaGarminService()

    // MARK: - Configuração (preencha)

    /// id do app Alma no relógio: campo `id` do manifest.xml, com hífens (8-4-4-4-12).
    /// Ex.: manifest "0d1b7c2e4a5f4e6b9c8d7e6f5a4b3c2d" → "0d1b7c2e-4a5f-4e6b-9c8d-7e6f5a4b3c2d".
    static let idAppRelogio = UUID(uuidString: "b471bf6e-c4a8-461c-91e5-9fc8931b96cc")!

    /// id do app na loja Connect IQ (para abrir a página de instalação).
    /// Se ainda não tiver, deixe igual ao idAppRelogio.
    static let idLoja = UUID(uuidString: "c3ed0c32-35a6-44f0-b7c2-dc0b0b4b5192")!

    /// "Alma Beta": versão de teste na Connect IQ Store, só da conta do Felipe.
    /// Tem outro id (a Garmin exige). O serviço procura primeiro o app da loja e,
    /// se ele não estiver no relógio, o Beta. Os dois recebem o mesmo plano.
    static let idAppRelogioBeta = UUID(uuidString: "93c69d37-0f52-4d98-b823-fc69dc3161f0")!
    static let idLojaBeta = UUID(uuidString: "cf277d63-0e6a-4b54-8d38-74fdf6245de1")!

    /// Apps do relógio que o iPhone procura, na ordem.
    private static let candidatos: [(app: UUID, loja: UUID)] = [
        (idAppRelogio, idLoja),
        (idAppRelogioBeta, idLojaBeta),
    ]

    /// Igual ao URL Type do target (Info > URL Types > URL Schemes).
    static let esquemaURL = "alma-garmin"

    /// O SDK 1.8.0 às vezes não chama a conclusão do envio depois de uma queda
    /// do Bluetooth. Depois deste tempo, o envio conta como falha e pode ser repetido.
    static let tempoLimiteEnvio: TimeInterval = 60

    // MARK: - Estado público

    enum Situacao: Equatable {
        case semRelogio
        case desconectado
        case verificando
        case appAusente
        case conectado
        case enviando
        case enviado(Date)
        case erro(String)

        var texto: String {
            switch self {
            case .semRelogio: return "Nenhum relógio escolhido"
            case .desconectado: return "Relógio fora de alcance"
            case .verificando: return "Verificando o relógio..."
            case .appAusente: return "Instale o app Alma no relógio"
            case .conectado: return "Relógio conectado"
            case .enviando: return "Enviando treinos..."
            case .enviado(let data):
                return "Treinos enviados às " + data.formatted(date: .omitted, time: .shortened)
            case .erro(let motivo): return motivo
            }
        }
    }

    struct RelogioSalvo: Codable, Equatable, Identifiable {
        var uuid: UUID
        var modelo: String
        var nome: String
        var id: UUID { uuid }
    }

    @Published private(set) var relogios: [RelogioSalvo] = []
    @Published private(set) var situacao: Situacao = .semRelogio
    @Published private(set) var ultimoTreino: GarminTreinoConcluido?

    /// Chamado quando o relógio termina um treino (sem duplicar).
    var aoConcluirTreino: ((GarminTreinoConcluido) -> Void)?

    /// Chamado quando o relógio pede o plano. Monte o plano atual e chame enviarPlano(_:).
    /// O serviço já reenvia o último plano salvo antes de chamar este bloco.
    var aoPedirPlano: (() -> Void)?

    // MARK: - Estado interno

    private var dispositivos: [UUID: IQDevice] = [:]
    private var apps: [UUID: IQApp] = [:]
    private var candidatoAtual: [UUID: Int] = [:]
    private var conectados: Set<UUID> = []
    private var appInstalado: Set<UUID> = []
    private var appRegistrado: Set<UUID> = []
    private var pendentes: Set<UUID> = []
    private var envios: [UUID: (token: UUID, versao: Int)] = [:]
    private var versaoPlano = 0
    private var iniciado = false

    private enum Chave {
        static let relogios = "almaGarmin.relogios"
        static let plano = "almaGarmin.plano"
        static let idsRecebidos = "almaGarmin.idsRecebidos"
        static let ultimoTreino = "almaGarmin.ultimoTreino"
    }

    private var planoEmCache: GarminPlanoSemana? {
        get {
            guard let dados = UserDefaults.standard.data(forKey: Chave.plano) else { return nil }
            return try? JSONDecoder().decode(GarminPlanoSemana.self, from: dados)
        }
        set {
            UserDefaults.standard.set(try? JSONEncoder().encode(newValue), forKey: Chave.plano)
        }
    }

    // MARK: - Início

    /// Chame uma vez no início do app (init do App ou didFinishLaunching).
    func configurar() {
        guard !iniciado else { return }
        iniciado = true
        ConnectIQ.sharedInstance().initialize(withUrlScheme: Self.esquemaURL, uiOverrideDelegate: nil)
        relogios = carregarRelogios()
        if let dados = UserDefaults.standard.data(forKey: Chave.ultimoTreino) {
            ultimoTreino = try? JSONDecoder().decode(GarminTreinoConcluido.self, from: dados)
        }
        for relogio in relogios {
            registrar(IQDevice(id: relogio.uuid, modelName: relogio.modelo, friendlyName: relogio.nome))
        }
        atualizarSituacao()
    }

    /// Abre o Garmin Connect para a pessoa escolher o relógio.
    /// O Garmin Connect volta para o Alma pelo esquema de URL.
    func escolherRelogio() {
        configurar()
        ConnectIQ.sharedInstance().showDeviceSelection()
    }

    /// Chame em .onOpenURL. Retorna true se a URL era do Garmin Connect.
    @discardableResult
    func tratarURL(_ url: URL) -> Bool {
        guard url.scheme?.lowercased() == Self.esquemaURL.lowercased() else { return false }
        configurar()
        guard let lista = ConnectIQ.sharedInstance().parseDeviceSelectionResponse(from: url) as? [IQDevice] else {
            return false
        }
        // A Garmin pede para usar só a lista mais nova.
        ConnectIQ.sharedInstance().unregister(forAllDeviceEvents: self)
        ConnectIQ.sharedInstance().unregister(forAllAppMessages: self)
        dispositivos = [:]
        apps = [:]
        conectados = []
        appInstalado = []
        appRegistrado = []
        envios = [:]

        relogios = lista.map {
            RelogioSalvo(uuid: $0.uuid, modelo: $0.modelName ?? "", nome: $0.friendlyName ?? "Garmin")
        }
        salvarRelogios()
        if planoEmCache != nil {
            pendentes = Set(relogios.map(\.uuid))
        }
        lista.forEach(registrar)
        atualizarSituacao()
        return true
    }

    /// Abre a página do app Alma na loja Connect IQ (instalar ou atualizar).
    func abrirLojaNoRelogio() {
        guard let app = apps.values.first else { return }
        ConnectIQ.sharedInstance().showStore(for: app)
    }

    // MARK: - Envio do plano

    /// Envia o plano para todos os relógios. Relógio fora de alcance recebe
    /// quando conectar de novo.
    func enviarPlano(_ plano: GarminPlanoSemana) {
        configurar()
        if plano != planoEmCache {
            planoEmCache = plano
            versaoPlano += 1
            pendentes = Set(dispositivos.keys)
        }
        guard !dispositivos.isEmpty else {
            atualizarSituacao()
            return
        }
        for uuid in pendentes {
            enviarPlanoEmCache(para: uuid)
        }
    }

    private func enviarPlanoEmCache(para uuid: UUID) {
        guard let plano = planoEmCache, let app = apps[uuid] else { return }
        guard conectados.contains(uuid) else { return }
        guard appInstalado.contains(uuid) else {
            verificarApp(uuid)
            return
        }
        guard envios[uuid] == nil else { return } // um envio por vez (evita mensagens cruzadas)

        let token = UUID()
        let versao = versaoPlano
        envios[uuid] = (token, versao)
        situacao = .enviando

        let mensagem = plano.mensagem() as NSDictionary
        ConnectIQ.sharedInstance().sendMessage(mensagem, to: app, progress: { @Sendable _, _ in }, completion: { @Sendable resultado in
            let ok = resultado == .success
            let detalhe = NSStringFromSendMessageResult(resultado) ?? "erro \(resultado.rawValue)"
            Task { @MainActor in
                self.fimEnvio(uuid, token: token, ok: ok, detalhe: detalhe)
            }
        })

        Task { @MainActor in
            try? await Task.sleep(nanoseconds: UInt64(Self.tempoLimiteEnvio * 1_000_000_000))
            self.fimEnvio(uuid, token: token, ok: false, detalhe: "tempo esgotado")
        }
    }

    private func fimEnvio(_ uuid: UUID, token: UUID, ok: Bool, detalhe: String) {
        guard let envio = envios[uuid], envio.token == token else { return }
        envios[uuid] = nil
        if ok {
            if envio.versao == versaoPlano {
                pendentes.remove(uuid)
                situacao = .enviado(Date())
            } else {
                // O plano mudou durante o envio. Envia a versão nova.
                enviarPlanoEmCache(para: uuid)
            }
        } else {
            situacao = .erro("Treinos não enviados (\(detalhe)). Tente de novo.")
        }
    }

    // MARK: - Relógios

    private func registrar(_ device: IQDevice) {
        let uuid: UUID = device.uuid
        dispositivos[uuid] = device
        usarCandidato(0, para: device)
        ConnectIQ.sharedInstance().register(forDeviceEvents: device, delegate: self)
        if ConnectIQ.sharedInstance().getDeviceStatus(device) == .connected {
            aoMudarConexao(uuid, conectado: true)
        }
    }

    private func usarCandidato(_ indice: Int, para device: IQDevice) {
        let uuid: UUID = device.uuid
        let c = Self.candidatos[indice]
        candidatoAtual[uuid] = indice
        apps[uuid] = IQApp(uuid: c.app, store: c.loja, device: device)
    }

    private func verificarApp(_ uuid: UUID) {
        guard let app = apps[uuid] else { return }
        if situacao == .semRelogio || situacao == .desconectado {
            situacao = .verificando
        }
        ConnectIQ.sharedInstance().getAppStatus(app) { @Sendable status in
            let instalado = status?.isInstalled ?? false
            let respondeu = status != nil
            Task { @MainActor in
                self.aoStatusDoApp(uuid, instalado: instalado, respondeu: respondeu)
            }
        }
    }

    private func aoStatusDoApp(_ uuid: UUID, instalado: Bool, respondeu: Bool) {
        guard respondeu else {
            // Sem resposta: relógio longe ou ocupado. Tenta na próxima conexão.
            atualizarSituacao()
            return
        }
        if instalado {
            appInstalado.insert(uuid)
            if !appRegistrado.contains(uuid), let app = apps[uuid] {
                ConnectIQ.sharedInstance().register(forAppMessages: app, delegate: self)
                appRegistrado.insert(uuid)
            }
            atualizarSituacao()
            if pendentes.contains(uuid) {
                enviarPlanoEmCache(para: uuid)
            }
        } else {
            appInstalado.remove(uuid)
            // O app da loja não está no relógio: tenta o próximo (o Beta).
            let proximo = (candidatoAtual[uuid] ?? 0) + 1
            if proximo < Self.candidatos.count, let device = dispositivos[uuid] {
                usarCandidato(proximo, para: device)
                verificarApp(uuid)
                return
            }
            if let device = dispositivos[uuid] {
                usarCandidato(0, para: device)
            }
            situacao = .appAusente
        }
    }

    private func aoMudarConexao(_ uuid: UUID, conectado: Bool) {
        if conectado {
            conectados.insert(uuid)
            verificarApp(uuid)
        } else {
            conectados.remove(uuid)
            envios[uuid] = nil
        }
        atualizarSituacao()
    }

    private func atualizarSituacao() {
        if case .enviando = situacao, !envios.isEmpty { return }
        if dispositivos.isEmpty {
            situacao = .semRelogio
        } else if conectados.isEmpty {
            situacao = .desconectado
        } else if conectados.contains(where: { appInstalado.contains($0) }) {
            if case .enviado = situacao { return }
            situacao = .conectado
        } else if case .appAusente = situacao {
            return
        } else {
            situacao = .verificando
        }
    }

    // MARK: - Mensagens do relógio

    private func aoPedido(do uuid: UUID?) {
        if let uuid, planoEmCache != nil {
            pendentes.insert(uuid)
            enviarPlanoEmCache(para: uuid)
        }
        aoPedirPlano?()
    }

    private func aoConfirmacao(do uuid: UUID?) {
        if let uuid, envios[uuid] == nil {
            pendentes.remove(uuid)
        }
    }

    private func aoTreinoConcluido(_ treino: GarminTreinoConcluido) {
        var ids = UserDefaults.standard.array(forKey: Chave.idsRecebidos) as? [Int] ?? []
        guard !ids.contains(treino.id) else { return }
        ids.append(treino.id)
        UserDefaults.standard.set(Array(ids.suffix(100)), forKey: Chave.idsRecebidos)
        ultimoTreino = treino
        UserDefaults.standard.set(try? JSONEncoder().encode(treino), forKey: Chave.ultimoTreino)
        aoConcluirTreino?(treino)
    }

    // MARK: - Persistência

    private func carregarRelogios() -> [RelogioSalvo] {
        guard let dados = UserDefaults.standard.data(forKey: Chave.relogios) else { return [] }
        return (try? JSONDecoder().decode([RelogioSalvo].self, from: dados)) ?? []
    }

    private func salvarRelogios() {
        UserDefaults.standard.set(try? JSONEncoder().encode(relogios), forKey: Chave.relogios)
    }
}

// MARK: - Delegates do SDK (chegam fora da main thread)

extension AlmaGarminService: IQDeviceEventDelegate {
    nonisolated func deviceStatusChanged(_ device: IQDevice!, status: IQDeviceStatus) {
        guard let uuid: UUID = device?.uuid else { return }
        let conectado = status == .connected
        Task { @MainActor in
            self.aoMudarConexao(uuid, conectado: conectado)
        }
    }
}

extension AlmaGarminService: IQAppMessageDelegate {
    nonisolated func receivedMessage(_ message: Any!, from app: IQApp!) {
        // O relógio envia um dicionário. Alguns SDKs entregam dentro de uma lista.
        let bruto: Any? = (message as? [Any])?.first ?? message
        guard let dados = bruto as? [String: Any], let tipo = dados["t"] as? String else { return }
        let uuid: UUID? = app?.device?.uuid

        switch tipo {
        case "pedir":
            Task { @MainActor in self.aoPedido(do: uuid) }
        case "ok":
            Task { @MainActor in self.aoConfirmacao(do: uuid) }
        case "feito":
            guard let treino = GarminTreinoConcluido(mensagem: dados) else { return }
            Task { @MainActor in self.aoTreinoConcluido(treino) }
        case "erro":
            let motivo = dados["motivo"] as? String ?? "desconhecido"
            Task { @MainActor in
                self.situacao = .erro("O relógio não salvou os treinos (\(motivo)).")
            }
        default:
            break
        }
    }
}
#endif
