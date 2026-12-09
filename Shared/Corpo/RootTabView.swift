//
//  RootTabView.swift
//  Corpo & Alma
//
//  Navegação principal — 5 abas.
//

import SwiftUI

struct RootTabView: View {
    /// [Fusão] Aba inicial. Normalmente 0 (Início); a flag `-corpoAba N`
    /// permite abrir direto numa aba pela linha de comando, o que torna cada
    /// aba verificável sem automação de toque (`xcrun simctl launch … -corpoAba 3`).
    /// [2026-08-03 — A13] Só em DEBUG. Em Release a flag ficava lida do
    /// UserDefaults: um valor fora de 0–4 deixava o TabView sem aba selecionada
    /// — tela em branco, sem nenhuma forma de recuperar pela interface.
    #if DEBUG
    @State private var selection = min(max(UserDefaults.standard.integer(forKey: "corpoAba"), 0), 4)
    #else
    @State private var selection = 0
    #endif

    /// [2026-08-05] Terceira e última etapa do encaminhamento por notificação.
    /// A Início do Alma apresentou este módulo; a aba pedida ficou guardada no
    /// roteador porque esta view ainda não existia no momento do toque.
    @ObservedObject private var roteador = RoteadorDeNotificacao.shared

    var body: some View {
        TabView(selection: $selection) {
            CorpoHomeView()
                .tabItem { Label("Início", systemImage: "house.fill") }
                .tag(0)

            SaudeView()
                .tabItem { Label("Saúde", systemImage: "heart.fill") }
                .tag(1)

            DietaView()
                .tabItem { Label("Dieta", systemImage: "fork.knife") }
                .tag(2)

            TreinoView()
                .tabItem { Label("Treino", systemImage: "dumbbell.fill") }
                .tag(3)

            CorpoInsightsView()
                .tabItem { Label("Insights", systemImage: "sparkles") }
                .tag(4)
        }
        .tint(Theme.primary)   // [2026-12-09] acento verde nas abas e nos controles do Corpo
        // `onAppear` é o caso que importa aqui: quando a notificação de almoço
        // apresenta o módulo, esta view NASCE já com a aba pendente esperando.
        // `onChange` cobre o módulo já aberto (a pessoa está no Corpo, chega a
        // notificação de treino, toca — a aba troca sem fechar nada).
        .onAppear { aplicarAbaPendente(); retomarTreinoSeHouver() }
        .onChange(of: roteador.abaDoCorpoPendente) { _ in aplicarAbaPendente() }
    }

    private func aplicarAbaPendente() {
        guard let aba = roteador.consumirAbaDoCorpo() else { return }
        selection = aba.rawValue
    }

    /// [2026-09-05] Quem parou no meio do treino não deve ter que lembrar por
    /// qual porta entrar: se o `TreinoStore` tem sessão em curso, o módulo já
    /// abre na aba Treino — e a `TreinoView` faz o resto (`retomarSeHouver`).
    /// Só age quando não há aba pedida por notificação, que tem prioridade.
    private func retomarTreinoSeHouver() {
        guard TreinoStore.shared.emCurso != nil,
              roteador.abaDoCorpoPendente == nil else { return }
        selection = 3
    }
}

#Preview {
    RootTabView().environmentObject(AppModel())
}
