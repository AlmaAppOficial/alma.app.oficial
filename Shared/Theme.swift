import SwiftUI

// MARK: - Legacy Theme (kept for backward compatibility)
struct AlmaTheme {
    static let background = Color(red: 0.059, green: 0.039, blue: 0.118)  // #0f0a1e
    static let card       = Color(red: 0.102, green: 0.063, blue: 0.251)  // #1a1040
    static let accent     = Color(red: 0.486, green: 0.227, blue: 0.929)  // #7c3aed
}

// MARK: - CalmTheme (Violeta Profundo — tonalidade das artes sociais 2026)
enum CalmTheme {
    // Core palette — adaptive colors respond to system dark/light mode
    // Dark mode: violeta profundo (#0f0a1e / #1a1040) — mesma paleta das artes
    static let background    = Color(UIColor { t in t.userInterfaceStyle == .dark
                                    ? UIColor(red: 0.059, green: 0.039, blue: 0.118, alpha: 1)  // #0f0a1e
                                    : UIColor(red: 0.96,  green: 0.95,  blue: 0.99,  alpha: 1) })

    static let surface       = Color(UIColor { t in t.userInterfaceStyle == .dark
                                    ? UIColor(red: 0.102, green: 0.063, blue: 0.251, alpha: 1)  // #1a1040
                                    : UIColor.white })

    static let primary       = Color(red: 0.486, green: 0.227, blue: 0.929)  // #7c3aed — violeta vivo
    static let primaryLight  = Color(red: 0.624, green: 0.478, blue: 0.918)  // #9F7AEA — violeta médio
    // [2026-12-09] O laranja (#F6AD55) saiu. O acento agora é da família do violeta:
    // lilás claro no escuro (#D8CCFF) e violeta no claro (#6D28D9).
    static let accent        = Color(UIColor { t in t.userInterfaceStyle == .dark
                                    ? UIColor(red: 0.847, green: 0.800, blue: 1.000, alpha: 1)  // #D8CCFF
                                    : UIColor(red: 0.427, green: 0.157, blue: 0.851, alpha: 1) })  // #6D28D9

    static let textPrimary   = Color(UIColor { t in t.userInterfaceStyle == .dark
                                    ? UIColor(red: 0.914, green: 0.835, blue: 1.000, alpha: 1)  // #e9d5ff
                                    : UIColor(red: 0.15,  green: 0.10,  blue: 0.25,  alpha: 1) })

    static let textSecondary = Color(UIColor { t in t.userInterfaceStyle == .dark
                                    ? UIColor(red: 0.655, green: 0.545, blue: 0.980, alpha: 1)  // #a78bfa
                                    // [2026-12-09] era (0.48, 0.42, 0.60). Mais escuro para manter o
                                    // contraste sobre o vidro, que deixa o degradê aparecer por baixo.
                                    : UIColor(red: 0.36,  green: 0.30,  blue: 0.50,  alpha: 1) })

    static let shareCardBackground = Color(red: 0.102, green: 0.059, blue: 0.180)  // #1a0f2e

    // Gradients — espelham o visual das artes
    static let heroGradient = LinearGradient(
        colors: [
            Color(red: 0.102, green: 0.020, blue: 0.200),  // #1a0533 — roxo escuro
            primary,                                          // #7c3aed — violeta vivo
            primaryLight                                      // #9F7AEA — violeta médio
        ],
        startPoint: .topLeading, endPoint: .bottomTrailing
    )
    static let backgroundGradient = LinearGradient(
        colors: [background, Color(red: 0.102, green: 0.063, blue: 0.251)],  // #0f0a1e → #1a1040
        startPoint: .top, endPoint: .bottom
    )

    // Spacing
    static let s8:  CGFloat = 8
    static let s12: CGFloat = 12
    static let s16: CGFloat = 16
    static let s20: CGFloat = 20
    static let s24: CGFloat = 24

    // Radius
    static let rSmall:  CGFloat = 12
    static let rMedium: CGFloat = 16
    static let rLarge:  CGFloat = 24
}

// MARK: - CalmCard Modifier
struct CalmCardModifier: ViewModifier {
    func body(content: Content) -> some View {
        content
            .padding(CalmTheme.s16)
            .vidroAlma(raio: CalmTheme.rMedium)
            .shadow(color: CalmTheme.primary.opacity(0.15), radius: 12, x: 0, y: 4)
    }
}

extension View {
    func calmCard() -> some View {
        modifier(CalmCardModifier())
    }

    func adaptiveContentWidth() -> some View {
        self.frame(maxWidth: 720, alignment: .center)
    }
}

// MARK: - Vidro (Liquid Glass) — [2026-12-09]
//
// O Felipe pediu vidro com transparência de verdade nos cartões, mantendo o
// degradê de fundo do Alma no modo claro e no modo escuro.
//
// iOS 26+: o vidro do próprio sistema (`glassEffect`), com uma tinta leve.
// iOS 16–25: não existe Liquid Glass; fica o material translúcido do sistema
// com a mesma tinta e um contorno claro. É o mesmo padrão do `VidroDoTour`
// (MainTabView.swift), que já estava em produção.
//
// POR QUE A TINTA DO MODO CLARO É MAIS FORTE: no modo claro o fundo vai do
// lilás claro (topo) ao violeta escuro (base), e as cores de texto do app são
// fixas (escuras). Um vidro muito transparente na parte de baixo da tela
// deixaria texto escuro sobre fundo escuro. Para afinar, mude só `vidroTinta`.
extension CalmTheme {
    /// Tinta do vidro dos cartões da Alma.
    static let vidroTinta = Color(UIColor { t in t.userInterfaceStyle == .dark
        ? UIColor(red: 0.102, green: 0.063, blue: 0.251, alpha: 0.32)   // #1a1040 a 32%
        : UIColor(white: 1.0, alpha: 0.72) })
    /// Contorno do vidro no caminho sem Liquid Glass (iOS 16–25).
    static let vidroContorno = Color(UIColor { t in t.userInterfaceStyle == .dark
        ? UIColor(white: 1.0, alpha: 0.20)
        : UIColor(white: 1.0, alpha: 0.85) })
}

/// Cartão de vidro. Usado pela Alma (`vidroAlma`) e pelo Corpo (`cardStyle`, `vidroCorpo`).
struct VidroModifier: ViewModifier {
    var raio: CGFloat
    var tinta: Color
    var contorno: Color

    func body(content: Content) -> some View {
        let forma = RoundedRectangle(cornerRadius: raio, style: .continuous)
        if #available(iOS 26.0, macOS 26.0, *) {
            content
                .clipShape(forma)
                .glassEffect(.regular.tint(tinta), in: forma)
        } else {
            content
                .background(tinta, in: forma)
                .background(.ultraThinMaterial, in: forma)
                .clipShape(forma)
                .overlay(forma.stroke(contorno, lineWidth: 1))
        }
    }
}

extension View {
    /// Cartão de vidro da Alma. Substitui o par
    /// `.background(CalmTheme.surface)` + `.cornerRadius(...)`.
    func vidroAlma(raio: CGFloat = CalmTheme.rMedium) -> some View {
        modifier(VidroModifier(raio: raio, tinta: CalmTheme.vidroTinta, contorno: CalmTheme.vidroContorno))
    }
}

// MARK: - Color from Hex
extension Color {
    init?(hex: String) {
        let hex = hex.trimmingCharacters(in: CharacterSet.alphanumerics.inverted)
        var int: UInt64 = 0
        Scanner(string: hex).scanHexInt64(&int)
        let a, r, g, b: UInt64
        switch hex.count {
        case 3:  (a, r, g, b) = (255, (int >> 8) * 17, (int >> 4 & 0xF) * 17, (int & 0xF) * 17)
        case 6:  (a, r, g, b) = (255, int >> 16, int >> 8 & 0xFF, int & 0xFF)
        case 8:  (a, r, g, b) = (int >> 24, int >> 16 & 0xFF, int >> 8 & 0xFF, int & 0xFF)
        default: return nil
        }
        self.init(.sRGB,
                  red: Double(r) / 255,
                  green: Double(g) / 255,
                  blue: Double(b) / 255,
                  opacity: Double(a) / 255)
    }
}
