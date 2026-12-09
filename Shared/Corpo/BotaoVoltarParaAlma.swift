// BotaoVoltarParaAlma.swift
// Alma — Corpo · caminho de volta simétrico
//
// [2026-08-02] Dentro do Alma, o botão do Corpo fica no topo DIREITO, com a
// logo do Corpo. Dentro do Corpo, o botão da Alma ficava no MESMO lugar.
// [2026-12-09] 3.0: igual ao mockup V2 aprovado — "‹ Alma" na ESQUERDA, numa
// linha só (seta + logo + nome), e a barra sem fundo nem traço, para o degradê
// verde subir até o topo. Motivo: no iOS 26 o sistema juntava este botão com o
// do perfil numa cápsula só, e a logo com o texto empilhado passava da altura
// da barra (texto encostado na borda, perfil fora do centro).
//
// Vive em cada aba (e não num NavigationStack externo) porque o wrapper
// aninhado fazia o SwiftUI engolir as toolbars internas — foi assim que o
// botão de editar medidas sumiu da aba Saúde.

import SwiftUI

/// Ação de voltar, propagada pelo ambiente para todas as abas do módulo.
private struct VoltarParaAlmaKey: EnvironmentKey {
    static let defaultValue: () -> Void = {}
}

extension EnvironmentValues {
    var voltarParaAlma: () -> Void {
        get { self[VoltarParaAlmaKey.self] }
        set { self[VoltarParaAlmaKey.self] = newValue }
    }
}

struct BotaoVoltarParaAlma: View {
    var acao: () -> Void

    var body: some View {
        Button(action: acao) {
            HStack(spacing: 6) {
                Image(systemName: "chevron.left")
                    .font(.system(size: 15, weight: .semibold))
                AlmaLogo(size: 22)
                Text("Alma")
                    .font(.system(size: 15, weight: .semibold))
            }
            .foregroundStyle(Theme.ink)
            .padding(.horizontal, 4)
            .frame(height: 36)
        }
        .accessibilityLabel("Voltar para a Alma")
    }
}

extension View {
    /// Põe o botão "‹ Alma" no topo esquerdo desta tela e tira o fundo da barra.
    func almaBackButton() -> some View {
        modifier(AlmaBackButtonModifier())
    }
}

private struct AlmaBackButtonModifier: ViewModifier {
    @Environment(\.voltarParaAlma) private var voltar

    func body(content: Content) -> some View {
        content
            .toolbar {
                ToolbarItem(placement: .topBarLeading) {
                    BotaoVoltarParaAlma(acao: voltar)
                }
            }
            .toolbarBackground(.hidden, for: .navigationBar)
    }
}
