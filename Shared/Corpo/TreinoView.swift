//
//  TreinoView.swift
//  Corpo & Alma
//
//  Aba "Treino" — planos de exercício e treino do dia.
//

import SwiftUI

struct TreinoView: View {
    @EnvironmentObject var model: AppModel
    @State private var showBuilder = false
    @State private var showSession = false
    @State private var showPaywall = false
    @State private var goToScan = false   // [2026-11-27] scan corporal veio da Saúde

    // Navegação programática — só chegam aqui usuários premium
    @State private var selectedWorkout: Workout? = nil
    @State private var selectedCustomWorkout: CustomWorkout? = nil
    @State private var selectedExercise: Exercise? = nil
    @State private var showMuscleMap = false

    /// [2026-09-05] RETOMADA. Se o processo morreu no meio de um treino, o
    /// `TreinoStore` ainda tem a sessão: ao abrir a aba, a sessão reabre onde a
    /// pessoa parou. O `Workout` é reencontrado pelo NOME (o `id` do iOS é UUID
    /// por instância, não serve); se não for (treino da pessoa apagado nesse
    /// meio-tempo), o snapshot da sessão basta para desenhar.
    @ObservedObject private var treinoStore = TreinoStore.shared
    @State private var sessaoARetomar: Workout? = nil

    /// [08/09] ⚠️ SESSÃO CONCLUÍDA E JÁ REGISTRADA NÃO SE RETOMA.
    ///
    /// Medido no aparelho do Assis: depois de ele concluir o treino das 11:17,
    /// a sessão ficava no disco com `fase = CONCLUIDA` e `logRegistrado = true`
    /// — e este método, que só perguntava "existe sessão?", reabria a tela de
    /// conclusão em tela cheia a cada visita à aba Treino. O `4 de 4 · 11 min`
    /// de hoje reapareceria amanhã como se fosse novidade, até ele começar
    /// outro treino.
    ///
    /// Não era destrutivo (a trava do `logRegistrado` impede regravar o dia),
    /// mas é ruído — e ruído que só existe porque a sessão passou a
    /// sobreviver ao app, que foi o conserto de 05/09.
    ///
    /// A condição é `logRegistrado`, e NÃO só `fase == .concluida`: uma sessão
    /// concluída com o dia AINDA NÃO gravado precisa ser retomada, porque é
    /// assim que o `garantirSessao` recolhe o registro que a tela bloqueada
    /// não conseguiu gravar. Tirar a rede de segurança junto com o ruído seria
    /// trocar um incômodo por uma perda.
    private func retomarSeHouver() {
        guard sessaoARetomar == nil, !showSession, let s = treinoStore.emCurso else { return }
        if s.fase == .concluida && s.logRegistrado { return }
        if let w = model.workouts.first(where: { $0.name == s.treinoNome }) {
            sessaoARetomar = w
        } else if let cw = model.customWorkouts.first(where: { $0.name == s.treinoNome }) {
            sessaoARetomar = Self.comoWorkout(cw)
        } else {
            sessaoARetomar = Workout(
                name: s.treinoNome, focus: "", durationMin: s.total * 8, kcal: 0,
                systemImage: "figure.strengthtraining.traditional", tint: Theme.primary,
                exercises: s.exercicios.map {
                    Exercise(name: $0.nome, sets: $0.series, reps: $0.reps, equipment: .corporal,
                             muscle: "", symbol: "figure.strengthtraining.traditional", instructions: [])
                })
        }
    }

    /// Um treino da pessoa visto como `Workout` — a mesma conversão que o
    /// `navigationDestination` de `selectedCustomWorkout` faz inline.
    static func comoWorkout(_ cw: CustomWorkout) -> Workout {
        Workout(name: cw.name,
                focus: "Personalizado · \(cw.exercises.count) exercícios",
                durationMin: cw.exercises.count * 8,
                kcal: cw.exercises.count * 45,
                systemImage: "figure.strengthtraining.traditional",
                tint: Theme.primary,
                exercises: cw.exercises)
    }

    // Card de entrada do Scan corporal + "Ver meu plano atual".
    // [2026-11-27] Fase 4: veio da tela Saúde, sem mudar o comportamento. O
    // título continua em `SaudeView.tituloDoScan`, que o harness asserta.
    private var scanCard: some View {
        VStack(spacing: 12) {
            Button {
                if CorpoAcesso.podeUsarIA(model) { goToScan = true } else { showPaywall = true }
            } label: {
                HStack(spacing: 14) {
                    Image(systemName: "sparkles")
                        .font(.title2)
                        .foregroundStyle(.white)
                        .frame(width: 48, height: 48)
                        .background(.white.opacity(0.2))
                        .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                    VStack(alignment: .leading, spacing: 2) {
                        // [2026-08-04 — B8 REABERTO] O banner vendia "Scan
                        // corporal com IA" numa build sem IA nenhuma. Era a
                        // porta de entrada do fluxo: a promessa começava aqui.
                        Text(SaudeView.tituloDoScan)
                            .font(.subheadline.weight(.bold))
                            .foregroundStyle(.white)
                        Text(AIService.isRealAI
                             ? "Gere seu plano de dieta e treino sob medida"
                             : "Plano de dieta e treino a partir das suas medidas")
                            .font(.caption)
                            .foregroundStyle(.white.opacity(0.9))
                    }
                    Spacer()
                    Image(systemName: model.hasPremiumAccess ? "chevron.right" : "lock.fill")
                        .foregroundStyle(.white.opacity(0.9))
                }
                .padding(16)
                .background(LinearGradient(colors: [Theme.primary, Theme.primaryDeep], startPoint: .leading, endPoint: .trailing))
                .clipShape(RoundedRectangle(cornerRadius: Theme.radius, style: .continuous))
            }
            .buttonStyle(.plain)



            if let saved = model.scanResult {
                NavigationLink {
                    ScanResultView(result: saved)
                } label: {
                    HStack(spacing: 12) {
                        Image(systemName: "doc.text.fill").foregroundStyle(Theme.primaryInk)
                        Text("Ver meu plano atual")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        Image(systemName: "chevron.right").font(.caption).foregroundStyle(Theme.inkSoft)
                    }
                    .cardStyle(padding: 14)
                }
                .buttonStyle(.plain)
            }
        }
    }

    var body: some View {
        NavigationStack {
            ScrollView {
                VStack(alignment: .leading, spacing: 22) {
                    // [2026-08-04] Era "Movimento é remédio" — metáfora
                    // simpática, mas "remédio" é palavra de alegação médica
                    // num app de saúde. Trocado por algo que não promete nada.
                    ScreenHeader(title: "Treino", subtitle: "Um dia de cada vez")

                    scanCard

                    todayWorkoutCard

                    muscleMapEntryCard

                    buildOwnCard

                    #if canImport(ConnectIQ)
                    GarminRelogioCard()
                    #endif

                    if !model.customWorkouts.isEmpty {
                        SectionTitle(text: "Meus treinos")
                        VStack(spacing: 12) {
                            ForEach(model.customWorkouts) { cw in
                                customWorkoutRow(cw)
                            }
                        }
                    }

                    SectionTitle(text: "Planos para você")
                    VStack(spacing: 12) {
                        ForEach(model.workouts) { workout in
                            Button {
                                selectedWorkout = workout
                            } label: {
                                workoutRow(workout)
                            }
                            .buttonStyle(.plain)
                        }
                    }
                }
                .padding(20)
            }
            .background(Theme.backgroundGradient.ignoresSafeArea())
            .navigationBarTitleDisplayMode(.inline)
            .almaBackButton()
            .toolbar {
                ToolbarItem(placement: .topBarTrailing) {
                    Button {
                        // [2026-08-06] Era `if hasPremiumAccess { showBuilder = true }`
                        // sem `else`: para quem não assina, o botão não fazia nada.
                        // Ver `CorpoAcesso.AcaoAoTocar`.
                        switch CorpoAcesso.acaoAoTocarRecursoPago(temPremium: model.hasPremiumAccess) {
                        case .abrir:          showBuilder = true
                        case .oferecerPremium: showPaywall = true
                        }
                    } label: { Image(systemName: "plus") }
                }
            }
            .sheet(isPresented: $showBuilder) { TreinoBuilderView() }
            .navigationDestination(isPresented: $goToScan) { BodyScanView() }
            .sheet(isPresented: $showPaywall) { PaywallDoCorpo() }
            .fullScreenCover(isPresented: $showSession) {
                if let w = model.workouts.first {
                    NavigationStack {
                        WorkoutSessionView(workout: w)
                            .environmentObject(model)
                    }
                }
            }
            // [2026-09-05] A sessão retomada depois de o app morrer.
            .fullScreenCover(item: $sessaoARetomar) { w in
                NavigationStack {
                    WorkoutSessionView(workout: w)
                        .environmentObject(model)
                }
            }
            .onAppear { retomarSeHouver() }
            // Destinos de navegação — só alcançáveis com premium.
            // [Fusão 2026-08-02] `navigationDestination(item:)` é iOS 17+; o Alma
            // suporta iOS 16. Trocado pela variante `isPresented:` com binding
            // derivado — mesmo comportamento, sem cortar quem está no iOS 16.
            .navigationDestination(isPresented: Binding(
                get: { selectedWorkout != nil },
                set: { if !$0 { selectedWorkout = nil } }
            )) {
                if let workout = selectedWorkout {
                    WorkoutDetailView(workout: workout)
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { selectedCustomWorkout != nil },
                set: { if !$0 { selectedCustomWorkout = nil } }
            )) {
                if let cw = selectedCustomWorkout {
                    WorkoutDetailView(workout: Workout(
                        name: cw.name,
                        focus: "Personalizado · \(cw.exercises.count) exercícios",
                        durationMin: cw.exercises.count * 8,
                        kcal: cw.exercises.count * 45,
                        systemImage: "figure.strengthtraining.traditional",
                        tint: Theme.primary,
                        exercises: cw.exercises
                    ))
                }
            }
            .navigationDestination(isPresented: Binding(
                get: { selectedExercise != nil },
                set: { if !$0 { selectedExercise = nil } }
            )) {
                if let exercise = selectedExercise {
                    ExerciseDetailView(exercise: exercise, tint: Theme.primary)
                        .environmentObject(model)
                }
            }
            .navigationDestination(isPresented: $showMuscleMap) {
                MuscleMapView()
            }
        }
    }

    // Entrada da Biblioteca 2.0 — mapa muscular (gate premium igual ao builder)
    private var muscleMapEntryCard: some View {
        Button {
            switch CorpoAcesso.acaoAoTocarRecursoPago(temPremium: model.hasPremiumAccess) {
            case .abrir:          showMuscleMap = true
            case .oferecerPremium: showPaywall = true
            }
        } label: {
            MuscleMapCard()
        }
        .buttonStyle(.plain)
    }

    // Botão de montar treino próprio
    private var buildOwnCard: some View {
        Button {
            switch CorpoAcesso.acaoAoTocarRecursoPago(temPremium: model.hasPremiumAccess) {
            case .abrir:          showBuilder = true
            case .oferecerPremium: showPaywall = true
            }
        } label: {
            HStack(spacing: 14) {
                Image(systemName: "slider.horizontal.2.square")
                    .font(.title2)
                    .foregroundStyle(Theme.primaryInk)
                    .frame(width: 48, height: 48)
                    .background(Theme.primary.opacity(0.14))
                    .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
                VStack(alignment: .leading, spacing: 2) {
                    Text("Montar meu treino")
                        .font(.subheadline.weight(.bold))
                        .foregroundStyle(Theme.ink)
                    Text("Escolha exercícios e equipamentos do seu jeito")
                        .font(.caption)
                        .foregroundStyle(Theme.inkSoft)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
            .cardStyle(padding: 14)
        }
        .buttonStyle(.plain)
    }

    // Linha de treino personalizado — navegação via estado premium
    private func customWorkoutRow(_ cw: CustomWorkout) -> some View {
        HStack(spacing: 14) {
            Image(systemName: "figure.strengthtraining.traditional")
                .font(.title3)
                .foregroundStyle(Theme.primaryInk)
                .frame(width: 46, height: 46)
                .background(Theme.primary.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(cw.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(cw.exercises.count) exercícios")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Button {
                model.removeCustomWorkout(cw)
            } label: {
                Image(systemName: "trash").font(.caption).foregroundStyle(Theme.alerta)
            }
            .buttonStyle(.plain)
            Image(systemName: "chevron.right")
                .font(.caption)
                .foregroundStyle(Theme.inkSoft)
        }
        .cardStyle(padding: 14)
        .contentShape(Rectangle())
        .onTapGesture {
            selectedCustomWorkout = cw
        }
    }

    // Treino do dia com lista de exercícios
    private var todayWorkoutCard: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(spacing: 14) {
                Image(systemName: "dumbbell.fill")
                    .font(.title2)
                    .foregroundStyle(.white)
                    .frame(width: 52, height: 52)
                    .background(Theme.primary)
                    .clipShape(RoundedRectangle(cornerRadius: 16, style: .continuous))
                VStack(alignment: .leading, spacing: 3) {
                    Text("Treino de hoje")
                        .font(.caption.weight(.semibold))
                        .foregroundStyle(Theme.inkSoft)
                    Text("Full Body — Força")
                        .font(.title3.bold())
                        .foregroundStyle(Theme.ink)
                    HStack(spacing: 8) {
                        Pill(text: "45 min", tint: Theme.primary)
                        Pill(text: "380 kcal", tint: Theme.coral)
                    }
                }
                Spacer()
            }

            Divider()

            ForEach(model.todayExercises) { ex in
                Button {
                    selectedExercise = ex
                } label: {
                    HStack(spacing: 12) {
                        // [2026-09-02] Foto do exercício quando o catálogo tem
                        // uma para este nome; o SF Symbol de sempre quando não.
                        FiguraDeExercicioLegado(exercise: ex, tint: Theme.primary,
                                                tamanhoDoSimbolo: 17)
                            .frame(width: 24, height: 24)
                        Text(ex.name)
                            .font(.subheadline)
                            .foregroundStyle(Theme.ink)
                        Spacer()
                        // [2026-09-03] O padrão da pessoa vence o do catálogo,
                        // resolvido no desenho (ver `PadraoDoExercicio.swift`).
                        Text("\(model.comPadrao(ex).sets)× \(model.comPadrao(ex).reps)")
                            .font(.caption.weight(.semibold))
                            .foregroundStyle(Theme.inkSoft)
                        Image(systemName: "chevron.right")
                            .font(.caption2)
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
                .buttonStyle(.plain)
            }

            Button {
                showSession = true
            } label: {
                Label(
                    "Iniciar treino",
                    systemImage: "play.fill"
                )
                .font(.subheadline.weight(.semibold))
                .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(Theme.primary)
            .padding(.top, 4)
        }
        .cardStyle()
    }

    private func workoutRow(_ workout: Workout) -> some View {
        HStack(spacing: 14) {
            Image(systemName: workout.systemImage)
                .font(.title3)
                .foregroundStyle(workout.tint)
                .frame(width: 46, height: 46)
                .background(workout.tint.opacity(0.14))
                .clipShape(RoundedRectangle(cornerRadius: 14, style: .continuous))
            VStack(alignment: .leading, spacing: 3) {
                Text(workout.name)
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text(workout.focus)
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            VStack(alignment: .trailing, spacing: 2) {
                Text("\(workout.durationMin) min")
                    .font(.caption.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Text("\(workout.kcal) kcal")
                    .font(.caption2)
                    .foregroundStyle(Theme.inkSoft)
            }
            Image(systemName: "chevron.right")
                .font(.caption2)
                .foregroundStyle(Theme.inkSoft)
        }
        .cardStyle(padding: 14)
    }
}

#Preview {
    TreinoView().environmentObject(AppModel())
}
