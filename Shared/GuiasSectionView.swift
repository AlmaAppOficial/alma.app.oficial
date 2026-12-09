// GuiasSectionView.swift
//
// A seção "Guias" da aba Práticas, e a tela de leitura de cada guia.
//
// ⚠️ SÃO GUIAS ESCRITOS. Esta tela NÃO toca áudio, não instancia player,
// não chama AudioManager e não interrompe o que estiver tocando. Se o
// usuário estiver ouvindo uma meditação ou um som, ele continua ouvindo
// enquanto lê. Isso é intencional.
//
// ⚠️ ESTE ARQUIVO NÃO ENCOSTA NAS 30 MEDITAÇÕES.
// Não importa, estende ou referencia `MeditationDay`, `all30Days`,
// `MeditationDayCard` ou `GuidedMeditationEngine`.
//
// PADRÃO VISUAL: os cards seguem a métrica de `MeditationDayCard`
// (170x200, canto 20, gradiente, `.calmCard()`), e a tela de leitura segue
// o padrão de `AboutView` em `ProfileView.swift` (NavigationView + ScrollView
// + blocos com `CalmTheme.surface` e `CalmTheme.rMedium`). Nada inventado.

import SwiftUI

// MARK: - Seção da aba Práticas

struct GuiasSectionView: View {

    @EnvironmentObject var access: AccessManager
    @EnvironmentObject var store: StoreKitManager

    @State private var guiaAberto: GuiaEscrito? = nil
    @State private var mostrarPaywall = false

    var body: some View {
        VStack(alignment: .leading, spacing: 16) {
            ForEach(GrupoGuia.allCases) { grupo in
                let guias = CatalogoGuias.doGrupo(grupo)
                if !guias.isEmpty {

                    // Cabeçalho do subgrupo — mesma métrica do "Semana N"
                    // usado pela trilha de 30 dias.
                    HStack(spacing: 6) {
                        Text(grupo.rawValue)
                            .font(.subheadline.bold())
                            .foregroundColor(CalmTheme.primary)
                        Text("•")
                            .font(.caption)
                            .foregroundColor(CalmTheme.textSecondary)
                        Text(grupo.legenda)
                            .font(.caption)
                            .foregroundColor(CalmTheme.textSecondary)
                            .lineLimit(1)
                    }
                    .padding(.horizontal, 20)

                    ScrollView(.horizontal, showsIndicators: false) {
                        HStack(spacing: 12) {
                            ForEach(guias) { guia in
                                GuiaCard(guia: guia,
                                         bloqueado: !guia.gratuito && !access.isPremium)
                                    .onTapGesture {
                                        if !guia.gratuito && !access.isPremium {
                                            mostrarPaywall = true
                                        } else {
                                            guiaAberto = guia
                                        }
                                    }
                            }
                        }
                        .padding(.horizontal, 20)
                    }
                }
            }
        }
        .sheet(item: $guiaAberto) { guia in
            GuiaLeituraView(guia: guia)
        }
        .sheet(isPresented: $mostrarPaywall) {
            PremiumWallView()
                .environmentObject(access)
                .environmentObject(store)
        }
    }
}

// MARK: - Card do guia

struct GuiaCard: View {

    let guia: GuiaEscrito
    var bloqueado: Bool = false

    var body: some View {
        VStack(alignment: .leading, spacing: 10) {

            HStack {
                // Onde a trilha mostra "Dia N", aqui vai o ícone do grupo.
                // Guia avulso não tem número — e não deve parecer que tem.
                Image(systemName: guia.grupo.icone)
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.9))
                    .padding(.horizontal, 10)
                    .padding(.vertical, 5)
                    .background(.white.opacity(0.2))
                    .cornerRadius(8)

                Spacer()

                if bloqueado {
                    Image(systemName: "lock.fill")
                        .font(.title3)
                        .foregroundColor(.white.opacity(0.8))
                } else {
                    // ⚠️ Texto, não áudio: ícone de leitura, nunca de play.
                    Image(systemName: "text.alignleft")
                        .font(.title3)
                        .foregroundColor(.white)
                }
            }

            Spacer()

            Text(guia.titulo)
                .font(.headline.bold())
                .foregroundColor(.white)
                .lineLimit(3)
                .fixedSize(horizontal: false, vertical: true)

            Text(guia.subtitulo)
                .font(.caption)
                .foregroundColor(.white.opacity(0.75))
                .lineLimit(2)

            HStack(spacing: 4) {
                Image(systemName: "book")
                    .font(.caption2)
                Text("\(guia.tempoMinutos) min de prática")
                    .font(.caption2)
            }
            .foregroundColor(.white.opacity(0.7))
        }
        .padding(16)
        .frame(width: 170, height: 200)
        .background(
            LinearGradient(colors: cores,
                           startPoint: .topLeading,
                           endPoint: .bottomTrailing)
        )
        .cornerRadius(20)
        .shadow(color: (cores.first ?? CalmTheme.primary).opacity(0.35),
                radius: 12, x: 0, y: 6)
        .opacity(bloqueado ? 0.55 : 1.0)
        .calmCard()
    }

    /// Paleta própria, verde-sálvia e areia — distingue dos gradientes da
    /// trilha (violeta/azul/rosa) sem brigar com o `CalmTheme`.
    private var cores: [Color] {
        let paletas: [[Color]] = [
            [Color(red: 0.31, green: 0.51, blue: 0.43), Color(red: 0.51, green: 0.70, blue: 0.56)],
            [Color(red: 0.36, green: 0.47, blue: 0.51), Color(red: 0.56, green: 0.71, blue: 0.71)],
            [Color(red: 0.47, green: 0.50, blue: 0.36), Color(red: 0.69, green: 0.72, blue: 0.51)],
            [Color(red: 0.29, green: 0.44, blue: 0.50), Color(red: 0.47, green: 0.64, blue: 0.66)],
            [Color(red: 0.42, green: 0.43, blue: 0.55), Color(red: 0.62, green: 0.63, blue: 0.75)]
        ]
        // Determinístico por id: o mesmo guia tem sempre a mesma cor.
        let indice = abs(guia.id.hashValue) % paletas.count
        return paletas[indice]
    }
}

// MARK: - Tela de leitura

/// Segue o padrão de `AboutView` (`ProfileView.swift`): NavigationView +
/// ScrollView + blocos em `CalmTheme.surface`.
struct GuiaLeituraView: View {

    let guia: GuiaEscrito
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(alignment: .leading, spacing: 20) {

                    cabecalho

                    bloco(icone: "target",
                          cor: CalmTheme.primary,
                          titulo: "Para que serve",
                          corpo: guia.paraQueServe)

                    bloco(icone: "figure.seated.side",
                          cor: CalmTheme.primaryLight,
                          titulo: "Antes de começar",
                          corpo: guia.preparo)

                    blocoPassos

                    bloco(icone: "lightbulb",
                          cor: CalmTheme.primaryLight,
                          titulo: "Por que funciona",
                          corpo: guia.porQueFunciona)

                    bloco(icone: "eye",
                          cor: CalmTheme.primaryLight,
                          titulo: "O que costuma acontecer",
                          corpo: guia.oQueCostumaAcontecer)

                    bloco(icone: "wrench.adjustable",
                          cor: CalmTheme.primaryLight,
                          titulo: "Quando não funciona",
                          corpo: guia.quandoNaoFunciona)

                    if let v = guia.variacoes {
                        bloco(icone: "arrow.triangle.branch",
                              cor: CalmTheme.primaryLight,
                              titulo: "Variações",
                              corpo: v)
                    }

                    Spacer(minLength: 32)
                }
                .padding(.horizontal, 20)
                .padding(.top, 8)
            }
            .background(CalmTheme.backgroundGradient.ignoresSafeArea())
            .navigationTitle(guia.titulo)
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fechar") { dismiss() }
                        .foregroundColor(CalmTheme.primary)
                }
            }
        }
    }

    private var cabecalho: some View {
        VStack(alignment: .leading, spacing: 8) {
            Text(guia.titulo)
                .font(.largeTitle.bold())
                .foregroundColor(CalmTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)

            Text(guia.subtitulo)
                .font(.subheadline)
                .foregroundColor(CalmTheme.textSecondary)
                .fixedSize(horizontal: false, vertical: true)

            HStack(spacing: 12) {
                Label("\(guia.tempoMinutos) min", systemImage: "clock")
                Label(guia.grupo.rawValue, systemImage: guia.grupo.icone)
            }
            .font(.caption)
            .foregroundColor(CalmTheme.primary)
            .padding(.top, 2)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }

    private var blocoPassos: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 10) {
                Image(systemName: "list.number")
                    .font(.body)
                    .foregroundColor(.green)
                    .frame(width: 30, height: 30)
                    .background(Color.green.opacity(0.12))
                    .cornerRadius(8)
                Text("Como fazer")
                    .font(.headline.bold())
                    .foregroundColor(CalmTheme.textPrimary)
            }

            ForEach(Array(guia.passos.enumerated()), id: \.offset) { indice, passo in
                HStack(alignment: .top, spacing: 12) {
                    Text("\(indice + 1)")
                        .font(.caption.bold())
                        .foregroundColor(.white)
                        .frame(width: 22, height: 22)
                        .background(CalmTheme.primary)
                        .clipShape(Circle())

                    Text(passo)
                        .font(.subheadline)
                        .foregroundColor(CalmTheme.textSecondary)
                        .lineSpacing(5)
                        .fixedSize(horizontal: false, vertical: true)
                }
            }
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .vidroAlma(raio: CalmTheme.rMedium)
    }

    private func bloco(icone: String, cor: Color, titulo: String, corpo: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icone)
                    .font(.body)
                    .foregroundColor(cor)
                    .frame(width: 30, height: 30)
                    .background(cor.opacity(0.12))
                    .cornerRadius(8)
                Text(titulo)
                    .font(.headline.bold())
                    .foregroundColor(CalmTheme.textPrimary)
            }
            Text(corpo)
                .font(.subheadline)
                .foregroundColor(CalmTheme.textSecondary)
                .lineSpacing(5)
                .fixedSize(horizontal: false, vertical: true)
        }
        .padding(16)
        .frame(maxWidth: .infinity, alignment: .leading)
        .vidroAlma(raio: CalmTheme.rMedium)
    }
}
