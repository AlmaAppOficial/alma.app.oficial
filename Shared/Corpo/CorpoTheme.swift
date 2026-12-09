//
//  Theme.swift
//  Corpo & Alma
//
//  Tokens de design — paleta, tipografia e espaçamento.
//  Paleta calma e premium, alinhada à identidade do Alma.
//

import SwiftUI
import UIKit

enum Theme {
    // [2026-12-09] O Corpo passa a ser verde, com o mesmo efeito de degradê do
    // Alma. Saíram o oliva, o coral, o azul, o dourado e o violeta: todas as
    // cores de domínio agora são tons da mesma família (mudam na luminosidade).

    // MARK: - Cores base (adaptáveis a claro/escuro)
    static let background   = Color(light: "F1F8F5", dark: "08130F")  // topo do degradê
    static let backgroundBase = Color.corpoHex("0C362D")              // base do degradê (verde profundo)
    /// Fundo das telas do Corpo — espelha `CalmTheme.backgroundGradient`.
    static let backgroundGradient = LinearGradient(
        colors: [background, backgroundBase],
        startPoint: .top, endPoint: .bottom
    )
    static let surface      = Color(light: "FFFFFF", dark: "10261F")  // blocos opacos
    static let surfaceAlt   = Color(light: "E6F1EE", dark: "17332B")  // realces

    static let ink          = Color(light: "12302A", dark: "ECF5F2")  // texto principal
    static let inkSoft      = Color(light: "55706A", dark: "9DB5AE")  // texto secundário

    // MARK: - Cores de marca / domínios (uma família só: verde)
    static let primary      = Color(light: "0F766E", dark: "128C7A")  // marca do Corpo (botões, anéis)
    static let primaryInk   = Color(light: "0F766E", dark: "8FE3D0")  // texto e ícones de destaque
    static let primaryDeep  = Color.corpoHex("0B5A4D")   // verde escuro (gradientes)
    static let coral        = Color.corpoHex("1F8A7A")   // Dieta
    static let violet       = Color.corpoHex("2E9C8A")   // Mente / equilíbrio
    static let azure        = Color.corpoHex("45AE9A")   // Atividade / sono
    static let gold         = Color.corpoHex("6CC3B2")   // Insights
    /// Alerta: erro, aviso e ação que apaga. Não é cor de marca — a cor aqui avisa.
    static let alerta       = Color(light: "C0392B", dark: "FF8A7A")

    /// Cartão de destaque do Corpo — espelha `CalmTheme.heroGradient`. Texto branco por cima.
    static let heroGradient = LinearGradient(
        colors: [Color.corpoHex("052E26"), primary, coral],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )

    // MARK: - Vidro (ver `VidroModifier` em Shared/Theme.swift)
    static let vidroTinta   = Color(UIColor { t in t.userInterfaceStyle == .dark
        ? UIColor(red: 0.063, green: 0.149, blue: 0.122, alpha: 0.34)   // #10261F a 34%
        : UIColor(white: 1.0, alpha: 0.50) })   // [09/12] igual ao mockup V2 (ver VidroModifier)
    static let vidroContorno = Color(UIColor { t in t.userInterfaceStyle == .dark
        ? UIColor(white: 1.0, alpha: 0.20)
        : UIColor(white: 1.0, alpha: 0.85) })

    // MARK: - Espaçamento
    static let radius: CGFloat = 22
    static let radiusSmall: CGFloat = 14
    static let spacing: CGFloat = 16
}

// MARK: - Color por hex

// [Fusão 2026-08-02] O Alma declara `Color.init?(hex:)` (failable) em
// Shared/Theme.swift. Manter outra `init(hex:)` aqui dava "invalid
// redeclaration"; usar a do Alma exigiria desembrulhar opcional em ~60 lugares.
// O módulo Corpo passa a ter o próprio helper, com nome distinto.
extension Color {
    /// Cor adaptável a claro/escuro a partir de dois hex (uso interno do Corpo).
    init(light: String, dark: String) {
        self = Color(UIColor { trait in
            UIColor(Color.corpoHex(trait.userInterfaceStyle == .dark ? dark : light))
        })
    }

    /// Hex -> Color, não-failable (equivalente ao init original do Corpo & Alma).
    static func corpoHex(_ hex: String) -> Color {
        let s = Scanner(string: hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted))
        var rgb: UInt64 = 0
        s.scanHexInt64(&rgb)
        let r = Double((rgb & 0xFF0000) >> 16) / 255
        let g = Double((rgb & 0x00FF00) >> 8) / 255
        let b = Double(rgb & 0x0000FF) / 255
        return Color(.sRGB, red: r, green: g, blue: b, opacity: 1)
    }
}

// MARK: - Estilos reutilizáveis

extension View {
    /// Aparência padrão de "card" do app.
    /// [2026-12-09] Agora é vidro: o degradê verde aparece através do cartão.
    func cardStyle(padding: CGFloat = 18) -> some View {
        self
            .padding(padding)
            .vidroCorpo(raio: Theme.radius)
            .shadow(color: Color.black.opacity(0.10), radius: 14, x: 0, y: 6)
    }

    /// Bloco de vidro do Corpo sem padding. Substitui o par
    /// `.background(Theme.surface)` + `.clipShape(RoundedRectangle(...))`.
    func vidroCorpo(raio: CGFloat = Theme.radiusSmall) -> some View {
        modifier(VidroModifier(raio: raio, tinta: Theme.vidroTinta, contorno: Theme.vidroContorno))
    }

    /// Cartão de destaque do Corpo: degradê verde, texto branco por cima.
    func heroCorpoStyle(padding: CGFloat = 20) -> some View {
        let forma = RoundedRectangle(cornerRadius: Theme.radius, style: .continuous)
        return self
            .padding(padding)
            .background(Theme.heroGradient, in: forma)
            .overlay(forma.stroke(Color.white.opacity(0.28), lineWidth: 1))
            .shadow(color: Theme.primaryDeep.opacity(0.35), radius: 12, x: 0, y: 6)
    }
}
