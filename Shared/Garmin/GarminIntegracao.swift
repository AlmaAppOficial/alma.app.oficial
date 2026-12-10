//
//  GarminIntegracao.swift
//  Alma · Treino da semana no Garmin
//
//  Liga o AlmaGarminService ao resto do app sem mexer no AppModel:
//  - inicia o SDK no lançamento;
//  - envia o plano quando os treinos ou os padrões mudam no disco;
//  - responde quando o relógio pede o plano;
//  - trata a volta do Garmin Connect (URL alma-garmin://).
//
//  Tudo só no iOS com o pacote ConnectIQ ligado ao target.
//

#if canImport(ConnectIQ)
import Foundation
import UIKit

@MainActor
enum GarminIntegracao {

    private static var observador: NSObjectProtocol?
    private static var envioAgendado: Task<Void, Never>?

    /// Chame uma vez, no didFinishLaunching.
    static func iniciar() {
        let servico = AlmaGarminService.shared
        servico.configurar()
        servico.aoPedirPlano = { enviarPlanoAtual() }

        // Treino novo, plano aplicado ou padrão editado mudam o UserDefaults.
        // Espera 2 s de calma antes de enviar (várias escritas seguidas = 1 envio).
        observador = NotificationCenter.default.addObserver(
            forName: UserDefaults.didChangeNotification, object: nil, queue: .main
        ) { _ in
            Task { @MainActor in agendarEnvio() }
        }
        agendarEnvio()
    }

    /// Chame em .onOpenURL. Retorna true se a URL era a volta do Garmin Connect.
    @discardableResult
    static func tratarURL(_ url: URL) -> Bool {
        let tratou = AlmaGarminService.shared.tratarURL(url)
        if tratou { enviarPlanoAtual() }
        return tratou
    }

    static func enviarPlanoAtual() {
        guard !AlmaGarminService.shared.relogios.isEmpty,
              let plano = GarminPlanoAdaptador.planoDaSemana() else { return }
        AlmaGarminService.shared.enviarPlano(plano)
    }

    private static func agendarEnvio() {
        envioAgendado?.cancel()
        envioAgendado = Task { @MainActor in
            try? await Task.sleep(nanoseconds: 2_000_000_000)
            guard !Task.isCancelled else { return }
            enviarPlanoAtual()
        }
    }
}
#endif
