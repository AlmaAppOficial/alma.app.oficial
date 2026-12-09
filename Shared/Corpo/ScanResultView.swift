//
//  ScanResultView.swift
//  Corpo & Alma
//
//  Resultado do scan corporal — análise da IA + plano de alimentação e treino.
//

import SwiftUI

struct ScanResultView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    let result: ScanResult

    @State private var applied = false

    private var analysis: BodyAnalysis { result.analysis }
    private var plan: GeneratedPlan { result.plan }

    var body: some View {
        ScrollView {
            VStack(alignment: .leading, spacing: 22) {
                if result.isAIGenerated == false {
                    estimateBanner
                }
                analysisCard
                macrosCard
                mealsSection
                weekSection
                applyButton
                rodapeDeHonestidade
            }
            .padding(20)
        }
        .background(Theme.backgroundGradient.ignoresSafeArea())
        .navigationTitle("Seu plano")
        .navigationBarTitleDisplayMode(.inline)
        // [2026-09-06] Era `model.planAppliedAt != nil` — a flag que continuava
        // dizendo "aplicado" com a Dieta vazia depois da virada do dia. Agora é
        // a PRESENÇA das coisas do plano (`AppModel.planoAplicado`), como no
        // Android. O rótulo não consegue mais mentir sobre o que a pessoa vê.
        .onAppear { applied = model.planoAplicado && model.scanResult != nil }
    }

    // [F1] Aviso visível no topo quando o resultado NÃO veio de IA.
    private var estimateBanner: some View {
        HStack(alignment: .top, spacing: 10) {
            Image(systemName: "ruler")
                .foregroundStyle(Theme.gold)
            VStack(alignment: .leading, spacing: 2) {
                Text("Estimativa por medidas — sem IA")
                    .font(.subheadline.weight(.bold))
                    .foregroundStyle(Theme.ink)
                // A lista de entradas sai de `BodyAnalysis.medidasUsadas` — a
                // MESMA função que escreve a lista dentro do resumo, logo
                // abaixo nesta tela. Hard-coded aqui, as duas frases divergiam
                // no dia em que uma fosse corrigida sozinha.
                Text("Este resultado foi calculado apenas com \(BodyAnalysis.medidasUsadas(gordura: analysis.estimatedBodyFat)). Nenhuma foto foi analisada.")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .padding(14)
        .frame(maxWidth: .infinity, alignment: .leading)
        .background(Theme.gold.opacity(0.12))
        .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
    }

    /// [2026-08-12] Duas linhas que só aparecem quando têm o que dizer.
    ///
    /// O somatotipo já sumia quando faltava — a IA devolve `null` no rótulo e a
    /// tela deixou de derrubar a análise inteira por causa disso. A gordura
    /// **não** sumia: no caminho sem foto, quem nunca informou o percentual
    /// carregava um `0` vindo do `AppModel`, e a tela imprimia "Gordura
    /// estimada: 0%". Ausência vestida de medição, num app de saúde.
    ///
    /// Agora as duas seguem a mesma regra, e o que some é a linha: sem
    /// travessão, sem "não informado", sem estimar por fora. Esconder já era o
    /// comportamento estabelecido aqui para dado que falta — a régua é a
    /// coerência com o que a tela já fazia.
    ///
    /// Faltando as duas, o cabeçalho inteiro sai. Ícone sozinho ao lado de um
    /// bloco vazio não informa nada. O resumo, as observações e os focos ficam:
    /// não dependem destes dois campos.
    @ViewBuilder
    private var cabecalhoDaAnalise: some View {
        let perfil = analysis.somatotype.map { "Perfil: \($0.rawValue)" }
        let gordura = analysis.estimatedBodyFat.map {
            String(format: "Gordura estimada: %.0f%%", $0)
        }

        if let principal = perfil ?? gordura {
            HStack(spacing: 14) {
                Image(systemName: "sparkles")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 48, height: 48)
                    .background(Theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text(principal)
                        .font(.headline)
                        .foregroundStyle(Theme.ink)
                    // A gordura só é segunda linha quando o perfil ocupou a
                    // primeira. Sozinha, ela É a primeira.
                    if perfil != nil, let gordura {
                        Text(gordura)
                            .font(.caption)
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
                Spacer()
            }
        }
    }

    // Análise
    private var analysisCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            cabecalhoDaAnalise
            Text(analysis.summary)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)

            if !analysis.observations.isEmpty {
                VStack(alignment: .leading, spacing: 8) {
                    ForEach(analysis.observations, id: \.self) { obs in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "checkmark.circle.fill").font(.caption).foregroundStyle(Theme.primaryInk)
                            Text(obs).font(.caption).foregroundStyle(Theme.inkSoft)
                        }
                    }
                }
            }

            if !analysis.focusAreas.isEmpty {
                HStack(spacing: 8) {
                    ForEach(analysis.focusAreas, id: \.self) { area in
                        Pill(text: area, tint: Theme.azure)
                    }
                }
            }
        }
        .cardStyle()
    }

    // Macros do plano
    private var macrosCard: some View {
        VStack(alignment: .leading, spacing: 14) {
            Text("Meta diária").font(.headline).foregroundStyle(Theme.ink)
            HStack {
                VStack(alignment: .leading, spacing: 2) {
                    Text("\(plan.dailyKcal)").font(.largeTitle.bold()).foregroundStyle(Theme.coral)
                    Text("kcal por dia").font(.caption).foregroundStyle(Theme.inkSoft)
                }
                Spacer()
            }
            HStack(spacing: 12) {
                macroBox("Proteína", plan.proteinG, Theme.primary)
                macroBox("Carbo", plan.carbsG, Theme.gold)
                macroBox("Gordura", plan.fatG, Theme.azure)
            }
        }
        .cardStyle()
    }

    private func macroBox(_ label: String, _ value: Int, _ tint: Color) -> some View {
        VStack(spacing: 4) {
            Text("\(value) g").font(.title3.bold()).foregroundStyle(tint)
            Text(label).font(.caption).foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .background(tint.opacity(0.10))
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .padding(.vertical, 2)
    }

    // Plano de refeições
    private var mealsSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Plano de alimentação")
            ForEach(plan.meals) { meal in
                VStack(alignment: .leading, spacing: 8) {
                    HStack {
                        Text(meal.type).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Text("\(meal.kcal) kcal").font(.caption.weight(.semibold)).foregroundStyle(Theme.coral)
                    }
                    Text(meal.title).font(.caption).foregroundStyle(Theme.inkSoft)
                    ForEach(meal.items, id: \.self) { item in
                        HStack(alignment: .top, spacing: 8) {
                            Image(systemName: "circle.fill").font(.system(size: 5)).foregroundStyle(Theme.primaryInk).padding(.top, 6)
                            Text(item).font(.caption).foregroundStyle(Theme.ink)
                        }
                    }
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle(padding: 14)
            }
        }
    }

    // Plano de treino semanal
    private var weekSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            SectionTitle(text: "Treino da semana")
            ForEach(plan.week) { day in
                VStack(alignment: .leading, spacing: 6) {
                    HStack {
                        Text(day.day).font(.subheadline.weight(.bold)).foregroundStyle(Theme.ink)
                        Spacer()
                        Pill(text: day.focus, tint: Theme.primary)
                    }
                    Text(day.exercises.joined(separator: " · "))
                        .font(.caption)
                        .foregroundStyle(Theme.inkSoft)
                }
                .frame(maxWidth: .infinity, alignment: .leading)
                .cardStyle(padding: 14)
            }
        }
    }

    // [F6] Aplicar de verdade: popula a Dieta (refeições do plano), o Treino
    // (treinos da semana) e alinha a meta calórica — com opção de desfazer.
    private var applyButton: some View {
        VStack(spacing: 8) {
            Button {
                model.applyPlan(result)
                applied = true
            } label: {
                Label(applied ? "Plano aplicado à Dieta e ao Treino ✓"
                              : "Aplicar: refeições na Dieta, treinos no Treino, meta \(plan.dailyKcal) kcal",
                      systemImage: applied ? "checkmark" : "square.and.arrow.down")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
                    .padding()
                    .background(applied ? Theme.primary.opacity(0.15) : Theme.primary)
                    .foregroundStyle(applied ? Theme.primary : .white)
                    .clipShape(RoundedRectangle(cornerRadius: Theme.radiusSmall, style: .continuous))
            }
            .disabled(applied)

            if applied {
                Text("As refeições estão na aba Dieta e voltam a cada novo dia, os treinos da semana na aba Treino e sua meta passou a ser \(plan.dailyKcal) kcal. O que você já marcou como comido hoje foi mantido.")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
                    .multilineTextAlignment(.center)
                    .frame(maxWidth: .infinity)

                Button(role: .destructive) {
                    model.undoAppliedPlan()
                    applied = false
                } label: {
                    Label("Desfazer aplicação", systemImage: "arrow.uturn.backward")
                        .font(.subheadline)
                }
                .tint(Theme.coral)
            }
        }
        .padding(.top, 4)
    }

    // [2026-08-26] A ressalva existia no DADO (AnaliseDeFotoService.swift:243)
    // e NUNCA era renderizada — `grep -rn '\.notes' Shared/` não devolvia
    // nenhuma view. O comentário do serviço afirmava "e a tela diz isso, no
    // `notes` logo abaixo"; a tela não dizia. Comentário descrevendo
    // comportamento inexistente, na única tela onde a pessoa vê o percentual de
    // gordura dela, o plano de refeições e a meta calórica.
    //
    // Cobre os dois caminhos, porque os dois passam por aqui: o scan recém-feito
    // (BodyScanView:47) e o "Ver meu plano atual" (SaudeView:174) — este último
    // nunca passa pela tela de captura, onde o disclaimer morava sozinho.
    //
    // Duas escolhas ditas de propósito:
    // - `.footnote`, não `.caption2`. caption2 é o tamanho de quem escreve
    //   ressalva para não ser lida. Se a frase importa, ela precisa ser legível.
    // - A segunda frase é FIXA, não vem de `notes`. `notes` chega vazio no
    //   caminho sem IA (AIBodyScan) e no resultado salvo de builds antigos. A
    //   ressalva não pode depender do que o serviço preencheu.
    @ViewBuilder
    private var rodapeDeHonestidade: some View {
        VStack(alignment: .leading, spacing: 8) {
            Divider().padding(.vertical, 4)

            if !plan.notes.isEmpty {
                Text(plan.notes)
            }

            Text("Esta avaliação é uma estimativa a partir de fotos e medidas, não uma medição. "
                 + "Ela não substitui um profissional de saúde.")
        }
        .font(.footnote)
        .foregroundStyle(Theme.inkSoft)
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.top, 8)
    }
}

#Preview {
    let mock = ScanResult(
        analysis: BodyAnalysis(somatotype: .mesomorfo, estimatedBodyFat: 18, summary: "Exemplo.", observations: ["IMC saudável"], focusAreas: ["Core"]),
        plan: GeneratedPlan(dailyKcal: 2200, proteinG: 150, carbsG: 220, fatG: 60, meals: [], week: [], notes: "")
    )
    return NavigationStack { ScanResultView(result: mock).environmentObject(AppModel()) }
}
