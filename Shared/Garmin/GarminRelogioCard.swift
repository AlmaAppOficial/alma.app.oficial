//
//  GarminRelogioCard.swift
//  Alma · Treino da semana no Garmin
//
//  Cartão da aba Treino (Corpo): conectar o Garmin e enviar os treinos.
//  Usa os mesmos tokens do Corpo (Theme, cardStyle) que o "Montar meu treino".
//

#if canImport(ConnectIQ)
import SwiftUI

struct GarminRelogioCard: View {
    @ObservedObject private var garmin = AlmaGarminService.shared

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 14) {
                Image(systemName: "applewatch.radiowaves.left.and.right")
                    .font(.title2)
                    .foregroundStyle(Theme.primaryInk)
                    .frame(width: 48, height: 48)
                    .background(Theme.primary.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Treinos no Garmin")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Text(subtitulo)
                        .font(.caption)
                        .foregroundStyle(corDoSubtitulo)
                }
                Spacer()
                if !garmin.relogios.isEmpty {
                    Menu {
                        Button("Trocar relógio") { garmin.escolherRelogio() }
                        Button("Instalar Alma no relógio") { garmin.abrirLojaNoRelogio() }
                    } label: {
                        Image(systemName: "ellipsis.circle")
                            .font(.title3)
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
            }

            if garmin.relogios.isEmpty {
                Button {
                    garmin.escolherRelogio()
                } label: {
                    Text("Conectar relógio Garmin")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.primary)
            } else {
                Button {
                    GarminIntegracao.enviarPlanoAtual()
                } label: {
                    Text("Enviar treinos da semana")
                        .font(.subheadline.weight(.semibold))
                        .frame(maxWidth: .infinity)
                }
                .buttonStyle(.borderedProminent)
                .tint(Theme.primary)
                .disabled(garmin.situacao == .enviando)
            }

            if let treino = garmin.ultimoTreino {
                Text("Último no relógio: \(treino.nome) · \(treino.duracaoSegundos / 60) min · \(treino.series) séries")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .cardStyle(padding: 14)
    }

    private var subtitulo: String {
        if garmin.relogios.isEmpty {
            return "Leve o treino da semana para o seu relógio"
        }
        let nome = garmin.relogios.first?.nome ?? "Garmin"
        return "\(nome) · \(garmin.situacao.texto)"
    }

    private var corDoSubtitulo: Color {
        switch garmin.situacao {
        case .erro, .appAusente: return .orange
        default: return Theme.inkSoft
        }
    }
}
#endif
