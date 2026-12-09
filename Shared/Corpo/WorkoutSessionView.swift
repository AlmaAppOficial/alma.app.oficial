//
//  WorkoutSessionView.swift
//  Corpo & Alma
//
//  Sessão de treino ativa — exibe exercícios um a um com timer de descanso.
//
//  [2026-09-02] Ganhou o registro de repetições e carga por série (o card
//  `registroDaSerie`). Regras de produto, todas decididas pelo Assis:
//    · opcional — em branco, "Completar série" faz o que sempre fez;
//    · sempre kg; teclado numérico; alvo de toque grande (a pessoa está no
//      meio da série, com pressa);
//    · peso corporal nasce sem o campo de carga, com "+ peso extra";
//    · exercício por tempo ("30 s") troca "reps" por "segundos";
//    · o que foi digitado FICA no campo para a série seguinte do mesmo
//      exercício — visível e editável. Nunca se grava o que a pessoa não viu;
//    · "Última vez: …" é registro. Nenhuma sugestão do que levantar, nunca.
//  A decisão "há algo a gravar?" e a escrita moram no `AppModel`
//  (`registrarSerie`) e em `RegistroDeSeries.swift` — a View só digita.
//
//  [2026-09-05] A SESSÃO NÃO MORA MAIS AQUI. Até 03/09 `currentIndex`,
//  `currentSet`, `phase`, `restSeconds`, `inicio`, `sessaoId` e `concluidos`
//  eram `@State` privados desta View — e morriam com ela. Uma ligação longa,
//  o sistema encerrando o app em segundo plano, e a pessoa voltava para a lista
//  como se nunca tivesse começado. Agora a sessão é dado de processo, no
//  `TreinoStore` (singleton + `@Published` + `UserDefaults`), no molde do
//  `JejumStore`. Esta View DESENHA o que o store diz e chama as transições
//  dele. O que continua em `@State` é só o que está nos campos de texto.
//
//  [2026-09-07] O descanso deixou de ser CONTADO e passou a ser LIDO do
//  relógio. O defeito relatado — "travei o telefone e o contador ficou parado"
//  — era um `Timer` decrementando `restSeconds`, que o iOS suspende junto com
//  o app. A decisão inteira mudou para `DescansoDoTreino.swift`, onde ela é
//  pura, testável e reprovável por mutação; o que sobrou aqui é encanamento.
//  Leia aquele cabeçalho antes de mexer em qualquer coisa abaixo.
//
//  ═══════════════════════════════════════════════════════════════════════════
//  COMO AS DUAS MUDANÇAS ACIMA FORAM CASADAS (2026-09-07, resolução de merge)
//
//  Elas nasceram em branches paralelos e reescreveram esta View ao mesmo tempo.
//  A resolução foi decidida pelo Assis e é DIRECIONAL, não um meio-termo:
//
//    · a SESSÃO vem do `TreinoStore` (05/09). Não há `@State` de sessão aqui,
//      e por isso não existe segunda cópia para divergir do disco — que é a
//      pré-condição de qualquer botão fora do app;
//    · o DESCANSO continua sendo o de 07/09: `DescansoEmCurso` para o
//      mostrador (o `ceil`, o teto contra relógio atrasado, a fração do anel),
//      o gancho de `scenePhase`, e o AVISO LOCAL de fim de descanso.
//
//  O que foi DESCARTADO do lado de 05/09, de propósito: o `Timer` de 1 s com
//  `agoraMs` próprio. Ele não contava (lia o relógio, como deve ser), mas não
//  tinha o gancho de `scenePhase` nem agendava aviso — e o aviso é o que faz o
//  descanso valer com o telefone no bolso. O conserto de 07/09 tem prova por
//  SIGSTOP com controle positivo (o código antigo congelou em 5 de 8 no mesmo
//  processo); perdê-lo num merge seria desfazer a prova junto com o código.
//
//  O `DescansoEmCurso` desta tela é RECONSTRUÍDO do `descansoTerminaEm` do
//  store — não é um segundo estado. Ver `descanso` abaixo.
//
import SwiftUI
import UserNotifications

struct WorkoutSessionView: View {
    @EnvironmentObject var model: AppModel
    @Environment(\.dismiss) private var dismiss
    /// [2026-09-07] A volta do segundo plano é o momento em que o descanso
    /// precisa ser reconferido contra o relógio. Antes não havia este gancho —
    /// e por isso o app voltava exibindo o número congelado da suspensão.
    @Environment(\.scenePhase) private var scenePhase

    @ObservedObject private var sessao = TreinoStore.shared

    let workout: Workout

    /// A hora que a tela está desenhando. Só existe para forçar o redesenho —
    /// nenhum número sai dela, todos saem do `descansoTerminaEm` do store mais
    /// esta data. Se este campo parar de ser atualizado (app suspenso), a tela
    /// para de se redesenhar e nada mais acontece: ao voltar, uma leitura do
    /// relógio põe tudo no lugar. É a diferença entre um mostrador parado e um
    /// tempo perdido.
    @State private var agora = Date()

    /// Meio segundo, não um segundo: com um segundo cheio o mostrador e o
    /// relógio ficam em fase diferente e o número chega a pular um valor.
    /// Este publisher NÃO conta nada — ele só diz "olhe o relógio de novo".
    private let batida = Timer.publish(every: 0.5, on: .main, in: .common).autoconnect()

    // ── Registro de séries ────────────────────────────────────────────────
    /// O que está nos campos. Sobrevivem entre séries do MESMO exercício
    /// (pré-preenchimento visível) e zeram ao trocar de exercício.
    @State private var textoReps  = ""
    @State private var textoCarga = ""
    /// Peso corporal: o campo de carga só aparece depois de "+ peso extra".
    @State private var mostrarCarga = false
    /// Abre o `EditorDePadraoView` — o caminho explícito para mudar o padrão.
    @State private var editandoPadrao = false
    @FocusState private var campoFocado: CampoDaSerie?

    enum CampoDaSerie: Hashable { case reps, carga }

    // MARK: - Leituras do store

    /// A sessão DESTE treino. `nil` no quadro entre a entrada e o `iniciar`.
    private var emCurso: TreinoEmCurso? {
        guard let s = sessao.emCurso, s.treinoNome == workout.name else { return nil }
        return s
    }
    private var currentIndex: Int { emCurso?.indice ?? 0 }
    private var currentSet: Int { emCurso?.serie ?? 1 }
    private var concluidos: Int { emCurso?.concluidos ?? 0 }
    private var seriesAnotadas: Int { emCurso?.seriesAnotadas ?? 0 }
    /// A identidade da sessão. Ver o cabeçalho de `TreinoEmCurso.sessaoUUID`:
    /// a versão antiga (`?? UUID()`) fabricava identidade nova a cada acesso.
    /// Sem sessão, o `UUID()` daqui é inofensivo — não há série para agrupar,
    /// porque `anotarSerie` só roda com `currentExercise`, que vem do store.
    private var sessaoId: UUID { emCurso?.sessaoUUID ?? UUID() }

    /// O "agora" da tela em ms de época — a MESMA data de `agora`, convertida.
    /// Duas fontes de tempo na mesma View seria o começo de duas verdades.
    private var agoraMs: Int64 { Int64(agora.timeIntervalSince1970 * 1000) }

    /// O descanso como `DescansoDoTreino.swift` o representa, RECONSTRUÍDO do
    /// store. Não é estado: é uma leitura do `descansoTerminaEm` persistido.
    ///
    /// Existe para que o mostrador continue usando as decisões provadas de
    /// 07/09 — `ceil` no número, teto contra relógio atrasado, fração do anel —
    /// em vez de uma segunda conta escrita à mão aqui. A duração vem de
    /// `TreinoEmCurso.segundosDeDescanso`, que é a mesma constante que o store
    /// usou para calcular o instante de término, então a reconstrução é exata.
    private var descanso: DescansoEmCurso? {
        guard let s = emCurso, s.fase == .descansando, let fimMs = s.descansoTerminaEm else { return nil }
        let duracao = TimeInterval(TreinoEmCurso.segundosDeDescanso)
        let fim = Date(timeIntervalSince1970: TimeInterval(fimMs) / 1000)
        return DescansoEmCurso(comecouEm: fim.addingTimeInterval(-duracao), duracao: duracao)
    }

    /// [2026-09-03] Vestido com o PADRÃO da pessoa (`PadraoDoExercicio.swift`).
    /// [2026-09-05] O ALVO (séries/reps) vem do snapshot congelado no store —
    /// mudar o padrão no meio do treino não mexe na sessão de hoje. O `Exercise`
    /// completo (instruções, músculo, símbolo) é reencontrado pelo SLUG, só
    /// para decorar. Sem ele (treino da pessoa apagado enquanto a sessão dormia),
    /// desenha-se o mínimo.
    private var currentExercise: Exercise? {
        guard let alvo = emCurso?.exercicioAtual else { return nil }
        return exercicioCompleto(para: alvo)
    }
    /// [09/09] ☠️ O ÍNDICE MANDA, O SLUG CONFERE.
    ///
    /// Isto era `workout.exercises.first(where: { slug == alvo.slug })`, e
    /// errava num caso real: dois exercícios do mesmo treino podem colapsar no
    /// mesmo slug, porque `slugDeExercicio` dobra acento e caixa de propósito
    /// ("Rosca Direta" e "Rosca Dirêta" são a MESMA chave). A busca devolvia o
    /// primeiro — e o botão "Salvar como meu padrão" abriria o padrão do
    /// movimento errado, com a pessoa descobrindo semanas depois.
    ///
    /// A decisão mora em `TreinoEmCurso.indiceNoCatalogo`, pura e provada pela
    /// família Z do arnês (com fixture de slugs que colidem, nunca com nomes
    /// únicos).
    private func indiceDoExercicioNoTreino() -> Int? {
        guard let alvo = emCurso?.exercicioAtual else { return nil }
        return TreinoEmCurso.indiceNoCatalogo(
            paraIndice: currentIndex,
            slug: alvo.slug,
            slugsDoCatalogo: workout.exercises.map { slugDeExercicio($0.name) })
    }

    private func exercicioCompleto(para alvo: ExercicioDaSessao) -> Exercise {
        if let i = indiceDoExercicioNoTreino() {
            let ex = workout.exercises[i]
            return Exercise(name: ex.name, sets: alvo.series, reps: alvo.reps,
                            equipment: ex.equipment, muscle: ex.muscle,
                            symbol: ex.symbol, instructions: ex.instructions)
        }
        if let ex = workout.exercises.first(where: { slugDeExercicio($0.name) == alvo.slug }) {
            return Exercise(name: ex.name, sets: alvo.series, reps: alvo.reps,
                            equipment: ex.equipment, muscle: ex.muscle,
                            symbol: ex.symbol, instructions: ex.instructions)
        }
        return Exercise(name: alvo.nome, sets: alvo.series, reps: alvo.reps,
                        equipment: .corporal, muscle: "", symbol: "figure.strengthtraining.traditional",
                        instructions: [])
    }

    // MARK: - Body

    var body: some View {
        ZStack {
            Theme.backgroundGradient.ignoresSafeArea()
            switch emCurso?.fase {
            case .descansando: restView
            case .concluida:   completionView
            case .exercitando, .none: exerciseView
            }
        }
        .navigationBarBackButtonHidden(true)
        .toolbar {
            ToolbarItem(placement: .topBarLeading) {
                // Sair no meio: a sessão acaba. Não há "retomar" um treino
                // abandonado de propósito — quem saiu, saiu.
                Button("Sair") { encerrarESair() }
                    .foregroundStyle(Theme.alerta)
            }
            // Teclado numérico não tem "return": este OK é a saída.
            ToolbarItemGroup(placement: .keyboard) {
                Spacer()
                Button("OK") { campoFocado = nil }
                    .font(.headline)
            }
        }
        .onAppear { garantirSessao(); prePreencherDoPadrao(); sincronizarAvisoComAFase() }
        // Sair da tela cancela o aviso: um "Descanso terminado" chegando meia
        // hora depois, para quem já fechou o treino, é aviso órfão — o mesmo
        // defeito que os `addiction_*` tinham (ver `GradeDeLembretes`).
        //
        // ⚠️ Cancela o AVISO, não a sessão: a sessão sobrevive de propósito
        // (é o conserto de 05/09). Quem quis mesmo parar aperta "Sair".
        .onDisappear { cancelarAvisoDeFimDeDescanso() }
        // Só redesenha; não conta. Ver o comentário de `batida`.
        .onReceive(batida) { instante in
            guard emCurso?.fase == .descansando else { return }
            agora = instante
            conferirDescansoContraORelogio()
        }
        // [2026-09-07] O gancho que faltava. Voltar do segundo plano (ou de uma
        // chamada, ou da tela bloqueada) refaz a leitura do relógio. Um descanso
        // que venceu com o telefone no bolso já encontra a tela do exercício.
        .onChange(of: scenePhase) { fase in
            guard fase == .active else { return }
            agora = Date()
            // ☠️ ESTA LINHA FECHA O CASO FEIO DO §3.5, E A ORDEM IMPORTA.
            //
            // Enquanto o app esteve fora, a pessoa pode ter tocado "concluir
            // série" NA TELA BLOQUEADA — e quem gravou foi o outro processo.
            // Sem reler o disco aqui, o app voltaria mostrando o estado que
            // tinha na memória e desfaria, na tela, o que o botão fez.
            //
            // Relê ANTES de conferir o descanso: conferir primeiro julgaria um
            // descanso que talvez já não exista.
            sessao.recarregarDoDisco()
            conferirDescansoContraORelogio()
            sincronizarAvisoComAFase()
        }
        // ☠️ A VOLTA. Ir a outra tela no meio de um treino é onde este código
        // já quebrou antes. A sessão mora no App Group, não nesta View, então
        // sair não a toca — mas a View volta com a cópia em memória, e é ela
        // que precisa ser refeita. Provado no arnês pela família V2.
        //
        // `recarregarDoDisco` e NÃO `garantirSessao`: a segunda chamaria
        // `iniciar` se o nome não batesse, e começar um treino do zero porque
        // a pessoa foi ver o padrão seria o pior desfecho possível aqui.
        .sheet(isPresented: $editandoPadrao, onDismiss: {
            sessao.recarregarDoDisco()
            conferirDescansoContraORelogio()
            sincronizarAvisoComAFase()
        }) {
            if let i = indiceDoExercicioNoTreino() {
                EditorDePadraoView(exercicioDoCatalogo: workout.exercises[i], tint: workout.tint)
                    .environmentObject(model)
            }
        }
        .onChange(of: emCurso?.fase) { fase in
            sincronizarAvisoComAFase()
            // [08/09] UM CAMINHO SÓ, e é o mesmo que o botão da tela
            // bloqueada usa. `appEmPrimeiroPlano: true` porque, se esta View
            // está reagindo a `onChange`, o app está na frente — e nesse caso
            // a `completionView` responde e o aviso NÃO é enviado.
            //
            // Era aqui que o defeito morava: `registrarTreinoConcluido()`
            // chamado só daqui, então concluir pela tela bloqueada não
            // gravava o dia. Ver `ConclusaoDoTreino.swift`.
            if fase == .concluida { sessao.concluir(appEmPrimeiroPlano: true) }
        }
    }

    // MARK: - O relógio manda

    /// Pergunta ao relógio se o descanso acabou e age. Chamada na batida de
    /// desenho e na volta do segundo plano — os dois caminhos passam pela mesma
    /// decisão, que mora em `DescansoEmCurso.acabou(agora:)`.
    ///
    /// Quem MUDA a fase é o store (`sincronizar`), não esta View: a tela não
    /// tem estado de sessão para mudar. Aqui só se pergunta e se repassa.
    private func conferirDescansoContraORelogio() {
        guard let d = descanso, d.acabou(agora: agora) else { return }
        sessao.sincronizar(agora: agoraMs)
    }

    /// Garante que há sessão para ESTE treino. Se o store já tem uma
    /// (restauração depois de o processo morrer, ou só o reaparecimento da
    /// View), sincroniza o descanso pelo relógio. Se não tem, ou é de outro
    /// treino, começa uma — com os exercícios já vestidos com o padrão.
    private func garantirSessao() {
        // Relê primeiro: a tela pode estar aparecendo depois de a extensão ter
        // mexido na sessão, e `sessao.emCurso` em memória pode estar velho.
        sessao.recarregarDoDisco()
        if let s = sessao.emCurso, s.treinoNome == workout.name {
            sessao.sincronizar()
            // A REDE DE SEGURANÇA: se a conclusão veio da tela bloqueada e a
            // gravação do dia não pegou naquele momento, `logRegistrado`
            // continua `false` e o dia é recolhido aqui. É por isso que
            // `concluir` só marca a trava quando a escrita devolve `true`.
            if s.fase == .concluida { sessao.concluir(appEmPrimeiroPlano: true) }
        } else {
            sessao.iniciar(nomeDoTreino: workout.name,
                           exerciciosVestidos: workout.exercises.map { model.comPadrao($0) })
        }
    }

    private func encerrarESair() {
        cancelarAvisoDeFimDeDescanso()
        sessao.encerrar()
        dismiss()
    }

    /// [2026-09-03] O padrão da pessoa já vem NOS CAMPOS — era o pedido: "na
    /// próxima vez já vir preenchido". Só o que ela mesma definiu, e sempre à
    /// vista e editável: continua valendo que nunca se grava valor que ela não
    /// viu. Sem padrão, os campos nascem vazios como sempre nasceram.
    ///
    /// Fugir do padrão hoje NÃO altera o padrão — o que for digitado aqui vai
    /// para o registro do dia, e só. Quem muda o padrão é o editor, de propósito.
    private func prePreencherDoPadrao() {
        guard let alvo = sessao.emCurso?.exercicioAtual else { return }
        let padrao = model.padroes.padrao(slug: alvo.slug)
        textoReps  = RegrasDePadrao.repsPrePreenchidas(padrao)
        textoCarga = RegrasDePadrao.cargaPrePreenchida(padrao)
        // Peso corporal com carga-alvo definida: o campo já nasce aberto, senão
        // o número pré-preenchido ficaria escondido atrás de "+ peso extra".
        mostrarCarga = !textoCarga.isEmpty
    }

    // MARK: - Exercício

    private var exerciseView: some View {
        ScrollView {
            VStack(spacing: 24) {
                progressHeader.padding(.bottom, 4)

                if let ex = currentExercise {
                    FiguraDeExercicioLegado(exercise: ex, tint: workout.tint,
                                            tamanhoDoSimbolo: 64)
                        .padding(8)
                        .frame(width: 120, height: 120)
                        .background(workout.tint.opacity(0.12))
                        .clipShape(RoundedRectangle(cornerRadius: 32, style: .continuous))

                    VStack(spacing: 8) {
                        Text(ex.name)
                            .font(.title2.bold())
                            .foregroundStyle(Theme.ink)
                            .multilineTextAlignment(.center)
                        HStack(spacing: 12) {
                            Pill(text: "Série \(currentSet) de \(ex.sets)", tint: workout.tint)
                            Pill(text: ex.reps, tint: Theme.azure)
                        }
                        controleDeSeries(ex)
                        Text(ex.muscle)
                            .font(.caption)
                            .foregroundStyle(Theme.inkSoft)
                    }

                    VStack(alignment: .leading, spacing: 10) {
                        Text("Execução")
                            .font(.subheadline.weight(.semibold))
                            .foregroundStyle(Theme.inkSoft)
                        ForEach(Array(ex.instructions.enumerated()), id: \.offset) { i, step in
                            HStack(alignment: .top, spacing: 10) {
                                Text("\(i + 1)")
                                    .font(.caption.weight(.bold))
                                    .foregroundStyle(.white)
                                    .frame(width: 22, height: 22)
                                    .background(workout.tint)
                                    .clipShape(Circle())
                                Text(step)
                                    .font(.subheadline)
                                    .foregroundStyle(Theme.ink)
                                    .fixedSize(horizontal: false, vertical: true)
                            }
                        }
                    }
                    .cardStyle()

                    RegistroDaSerieCard(
                        numero: currentSet,
                        medida: RegrasDeSeries.medida(paraReps: ex.reps),
                        pesoCorporal: RegrasDeSeries.ehPesoCorporal(ex.equipment),
                        textoReps: $textoReps,
                        textoCarga: $textoCarga,
                        mostrarCarga: $mostrarCarga,
                        foco: $campoFocado,
                        tint: workout.tint,
                        ultimaVez: model.series.ultima(exercicioSlug: slugDeExercicio(ex.name))
                            .map { RegrasDeSeries.linhaDeUltimaVez($0, sessaoAtual: sessaoId) }
                    )

                    Button { completeSerie() } label: {
                        Label("Completar série", systemImage: "checkmark")
                            .font(.headline)
                            .frame(maxWidth: .infinity)
                    }
                    .buttonStyle(.borderedProminent)
                    .tint(workout.tint)
                    .controlSize(.large)

                    // Pular NÃO conta como exercício feito — senão o resumo
                    // diria "8 de 8" para quem pulou os oito.
                    Button { pularExercicio() } label: {
                        Text(currentIndex + 1 < workout.exercises.count ? "Pular exercício" : "Finalizar treino")
                            .font(.subheadline)
                            .foregroundStyle(Theme.inkSoft)
                    }
                }
            }
            .padding(20)
        }
        .scrollDismissesKeyboard(.interactively)
    }

    // MARK: - Mudar o número de séries

    /// O controle que faltava. Pedido do Assis (09/09): *"temos opção de
    /// alterar reps e peso, mas é preciso poder alterar isso também"*.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// O QUE A ENUMERAÇÃO ACHOU, E QUE MUDA O QUE ISTO É
    ///
    /// O campo de séries **já existia e já funcionava** — no
    /// `EditorDePadraoView`, com rótulo "séries" e persistência em
    /// `PadraoDoExercicio.series`. O que não existia era o CAMINHO: o editor só
    /// é alcançável pelo `ExerciseDetailView`, no catálogo, e ele estava no
    /// meio do treino, vendo dois campos editáveis e o "de 4" fixo ao lado.
    ///
    /// **O pedido dele era, no fundo, um problema de acesso.**
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// DUAS AÇÕES, E A DIFERENÇA ENTRE ELAS É A REGRA DA TELA
    ///
    /// − / + mudam **só esta sessão**. É a mesma regra que já vale para reps e
    /// carga, três parágrafos acima: *"fugir do padrão hoje NÃO altera o
    /// padrão"*. Se séries fizesse diferente, o mesmo gesto teria dois
    /// significados na mesma tela.
    ///
    /// "Salvar como meu padrão" é o caminho EXPLÍCITO para mudar o padrão —
    /// leva ao editor, que é quem sempre fez isso. Nada é deduzido do gesto.
    ///
    /// O texto é o do Assis, e ele escolheu por coerência de vocabulário com a
    /// tela "Meu padrão". A objeção que ficou registrada: quem nunca abriu
    /// aquela tela não sabe o que "meu padrão" quer dizer. A resposta é o
    /// POSICIONAMENTO — o botão vem colado no controle, logo depois de a pessoa
    /// mudar o número, e a ação que acabou de acontecer explica o termo.
    @ViewBuilder
    private func controleDeSeries(_ ex: Exercise) -> some View {
        VStack(spacing: 8) {
            HStack(spacing: 14) {
                botaoDeSerie("minus", habilitado: ex.sets > 1) {
                    ajustarSeries(para: ex.sets - 1)
                }
                VStack(spacing: 0) {
                    Text("\(ex.sets)")
                        .font(.title3.bold().monospacedDigit())
                        .foregroundStyle(Theme.ink)
                    Text(ex.sets == 1 ? "série" : "séries")
                        .font(.caption2)
                        .foregroundStyle(Theme.inkSoft)
                }
                .frame(minWidth: 54)
                botaoDeSerie("plus", habilitado: ex.sets < RegrasDePadrao.seriesMaximas) {
                    ajustarSeries(para: ex.sets + 1)
                }
            }
            .accessibilityElement(children: .contain)
            .accessibilityLabel("Número de séries deste exercício")

            Button { editandoPadrao = true } label: {
                Text("Salvar como meu padrão")
                    .font(.caption.weight(.semibold))
            }
            .buttonStyle(.plain)
            .foregroundStyle(workout.tint)
            .accessibilityHint("Abre o editor para valer nos próximos treinos")
        }
    }

    private func botaoDeSerie(_ simbolo: String, habilitado: Bool,
                              _ acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Image(systemName: simbolo)
                .font(.headline)
                // 44 pt é o mínimo humano, e aqui a pessoa está entre séries,
                // com a mão suada — mesma razão dos campos de 48 pt do card.
                .frame(width: 44, height: 44)
                .background(Theme.surfaceAlt)
                .clipShape(Circle())
        }
        .buttonStyle(.plain)
        .foregroundStyle(habilitado ? workout.tint : Theme.inkSoft.opacity(0.4))
        .disabled(!habilitado)
    }

    /// Passa pelo comando, não escreve direto. O total é o denominador que a
    /// tela bloqueada publica ("Série 2 de 4"): mudá-lo por fora do `aplicar`
    /// deixaria o card mentindo e perderia a proteção do marcador.
    private func ajustarSeries(para novoTotal: Int) {
        guard let m = emCurso?.marcador else { return }
        sessao.executar(.ajustarSeries(m, novoTotal: novoTotal))
    }

    // MARK: - Descanso

    private var restView: some View {
        VStack(spacing: 32) {
            progressHeader.padding(.horizontal, 20)
            Spacer()

            ZStack {
                Circle()
                    .stroke(Theme.azure.opacity(0.2), lineWidth: 12)
                    .frame(width: 180, height: 180)
                Circle()
                    // Fração do relógio, não de `restSeconds / 60` fixo: a
                    // conta antiga desenhava errado qualquer descanso que não
                    // fosse de 60 s.
                    .trim(from: 0, to: CGFloat(descanso?.fracao(agora: agora) ?? 0))
                    .stroke(Theme.azure, style: StrokeStyle(lineWidth: 12, lineCap: .round))
                    .frame(width: 180, height: 180)
                    .rotationEffect(.degrees(-90))
                    .animation(.linear(duration: 0.5), value: agora)
                VStack(spacing: 4) {
                    Text("\(descanso?.segundosNoMostrador(agora: agora) ?? 0)")
                        .font(.system(size: 52, weight: .bold, design: .rounded))
                        .foregroundStyle(Theme.ink)
                    Text("descanso")
                        .font(.caption)
                        .foregroundStyle(Theme.inkSoft)
                }
            }

            // [2026-09-05] Era `nextPreview` com o rótulo "A seguir:" — mostrava
            // o nome do exercício SEGUINTE e casava o contador de série do atual
            // com o total do seguinte ("Série 2 de 3" com 4 e 3 séries). O
            // descanso só existe ENTRE SÉRIES DO MESMO EXERCÍCIO, então o que
            // vem a seguir é mais uma série dele. O Android já desenhava certo
            // (`SessaoDeTreinoScreen.kt`, "POR QUE É indice E NÃO indice + 1").
            if let atual = currentExercise {
                VStack(spacing: 4) {
                    Text("Próxima série: \(atual.name)")
                        .font(.subheadline.weight(.semibold))
                        .foregroundStyle(Theme.ink)
                    Text("Série \(currentSet) de \(atual.sets) · \(atual.reps)")
                        .font(.caption)
                        .foregroundStyle(Theme.inkSoft)
                }
            }

            Spacer()

            Button { skipRest() } label: {
                Label("Pular descanso", systemImage: "forward.fill")
                    .font(.subheadline.weight(.semibold))
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.bordered)
            .tint(Theme.azure)
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
    }

    // MARK: - Conclusão

    private var completionView: some View {
        VStack(spacing: 28) {
            Spacer()
            Image(systemName: "checkmark.seal.fill")
                .font(.system(size: 80))
                .foregroundStyle(workout.tint)
            VStack(spacing: 8) {
                Text("Treino concluído!")
                    .font(.title.bold())
                    .foregroundStyle(Theme.ink)
                Text("Ótimo trabalho, continue assim!")
                    .font(.subheadline)
                    .foregroundStyle(Theme.inkSoft)
            }
            // [2026-08-03] Só número medido. As calorias saíram: o template
            // trazia um valor fixo (e o treino personalizado inventava
            // "exercícios × 45"), exibido como se fosse gasto real. Estimar
            // caloria de treino exigiria peso, intensidade e frequência
            // cardíaca — nada disso é medido aqui, então o app não afirma.
            HStack(spacing: 16) {
                summaryBox("\(concluidos) de \(workout.exercises.count)", "exercícios", "list.bullet", workout.tint)
                summaryBox(duracaoRealTexto, "de treino", "clock.fill", Theme.azure)
            }
            .padding(.horizontal, 20)
            // Só aparece se houve o que gravar. É a confirmação visível de que o
            // que a pessoa digitou ficou guardado.
            if seriesAnotadas > 0 {
                Text(seriesAnotadas == 1
                     ? "1 série anotada neste treino."
                     : "\(seriesAnotadas) séries anotadas neste treino.")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
            Spacer()
            Button { encerrarESair() } label: {
                Text("Fechar")
                    .font(.headline)
                    .frame(maxWidth: .infinity)
            }
            .buttonStyle(.borderedProminent)
            .tint(workout.tint)
            .controlSize(.large)
            .padding(.horizontal, 20)
            .padding(.bottom, 32)
        }
    }

    // MARK: - Helpers

    private var progressHeader: some View {
        VStack(spacing: 8) {
            Text("\(currentIndex + 1) de \(workout.exercises.count)")
                .font(.caption.weight(.semibold))
                .foregroundStyle(Theme.inkSoft)
            ProgressView(value: Double(currentIndex), total: Double(workout.exercises.count))
                .tint(workout.tint)
        }
    }

    private func completeSerie() {
        guard let ex = currentExercise else { return }
        campoFocado = nil
        anotarSerie(ex)
        let antes = currentIndex
        sessao.completarSerie()
        // Exercício novo, campos novos. O que valia para o supino não vale
        // para a remada — mas o PADRÃO da remada vale, e é ele que entra.
        if currentIndex != antes { prePreencherDoPadrao() }
    }

    /// Grava o que está nos campos — se houver algo. Em branco, nada acontece.
    /// Os textos NÃO são limpos aqui: ficam para a série seguinte do mesmo
    /// exercício, à vista, e a pessoa muda se quiser.
    private func anotarSerie(_ ex: Exercise) {
        let medida = RegrasDeSeries.medida(paraReps: ex.reps)
        let n = RegrasDeSeries.inteiro(
            de: textoReps,
            teto: medida == .segundos ? RegrasDeSeries.segundosMaximos : RegrasDeSeries.repeticoesMaximas)
        let gravada = model.registrarSerie(
            sessao: sessaoId,
            treino: workout.name,
            exercicio: ex,
            numero: currentSet,
            repeticoes: medida == .repeticoes ? n : nil,
            segundos: medida == .segundos ? n : nil,
            cargaKg: RegrasDeSeries.carga(de: textoCarga))
        if gravada != nil { sessao.anotouSerie() }
    }

    /// "Pular exercício" / "Finalizar treino". Pular NÃO conta como feito — a
    /// regra vive em `TreinoEmCurso.pulandoExercicio`, testada no harness.
    private func pularExercicio() {
        campoFocado = nil
        sessao.pularExercicio()
        prePreencherDoPadrao()
    }

    /// [2026-08-03 — BUG B3 da revisão independente]
    /// Este registro NÃO EXISTIA. `workoutDays` só era escrito pelo seed de
    /// DEBUG: em produção, ninguém nunca gravou um treino. Consequências em
    /// cadeia: a aba Insights ficava eternamente em "registre por mais N dias"
    /// (o contador jamais andava) e a linha "Treino:" que a Alma deveria
    /// receber era inatingível — o app prometia enxergar seus treinos e não
    /// tinha como saber de nenhum.
    ///
    /// Ontem eu "corrigi a persistência" desta coleção: consertei a LEITURA de
    /// algo que ninguém ESCREVIA.
    /// [2026-08-04] Era `private` e vivia AQUI, dentro da View. Consequência:
    /// a asserção B3a do harness não conseguia chamá-la e acabava inserindo o
    /// dia ela mesma — ou seja, provava que `workoutDays` PERSISTE, nunca que
    /// concluir o treino GRAVA. Se alguém apagasse esta linha, o B3a continuaria
    /// verde e o bug B3 voltaria inteiro, calado.
    ///
    /// A lógica mudou para o `AppModel` (o produtor). A View chama, o harness
    /// chama, os dois exercitam o mesmo caminho.
    private func registrarTreinoConcluido() {
        model.registrarTreinoConcluido()
    }

    /// Duração medida do relógio, não a do template — agora lida do store, que
    /// guarda QUANDO a sessão começou e sobrevive ao app morrer.
    private var duracaoRealTexto: String {
        // [14/09] `duracaoParaExibir` e NÃO `duracaoRealTexto(agora:)`.
        //
        // Com o segundo, esta tela contava tempo DEPOIS de o treino acabar: o
        // Assis viu "2 min" aqui e "1 min" no card da tela bloqueada, no mesmo
        // minuto, e o número daqui crescia enquanto ele olhava. O card estava
        // certo — o treino acabou às 13:48:31; esta tela usava `Date()`.
        //
        // Agora as duas superfícies chamam o MESMO ponto, que congela no fim
        // quando há fim e continua ao vivo enquanto não há.
        emCurso?.duracaoParaExibir(agora: TreinoEmCurso.agoraMs()) ?? "1 min"
    }

    /// Põe o AVISO de acordo com a fase que o store está publicando.
    ///
    /// [2026-09-07, resolução de merge] Este método substitui o `ajustarTimer`
    /// de 05/09 e o `startRest` de 07/09 ao mesmo tempo, e a troca não é
    /// cosmética:
    ///
    ///   · não há mais `startRest`, porque quem entra em descanso é o STORE
    ///     (`TreinoEmCurso.completandoSerie`), que grava `descansoTerminaEm`.
    ///     Uma View que também decidisse isso seria a segunda cópia de novo;
    ///   · não há mais `Timer` de 1 s próprio: a `batida` de 0,5 s já redesenha,
    ///     e nenhuma das duas conta nada;
    ///   · o aviso VOLTOU, e é o que faz o descanso valer com o telefone no
    ///     bolso. O lado de 05/09 não o tinha.
    ///
    /// `daquiA` sai do RELÓGIO, não da constante: uma sessão restaurada depois
    /// de o app morrer no meio do descanso reagenda para o tempo que sobrou, e
    /// não para 60 s novos. Agendar a constante daria à pessoa um descanso mais
    /// longo do que o que a tela está mostrando.
    ///
    /// ⚠️ ESTE MÉTODO NÃO DECIDE NADA — ele EXECUTA o que `planoDeAviso`
    /// decidiu. A separação é proposital e tem motivo escrito no cabeçalho
    /// daquela função: enquanto a regra morava aqui dentro, nenhum arnês a
    /// alcançava (o `swiftc` não vê SwiftUI, e o `UNUserNotificationCenter` só
    /// existe no aparelho), e um merge podia apagá-la sem nada ficar vermelho.
    /// Foi o que quase aconteceu na integração com o `TreinoStore`.
    ///
    /// Se você precisar mudar QUANDO o aviso é agendado, mude lá, não aqui.
    private func sincronizarAvisoComAFase() {
        agora = Date()
        switch planoDeAviso(paraDescanso: descanso, agora: agora) {
        case .cancelar:
            cancelarAvisoDeFimDeDescanso()
        case .agendar(let daquiA):
            // Cancelar antes de agendar: sem isso, duas entradas em descanso na
            // mesma sessão deixariam dois pedidos com o mesmo identificador
            // disputando — o mesmo cuidado do `reagendar()` do JejumStore.
            cancelarAvisoDeFimDeDescanso()
            agendarAvisoDeFimDeDescanso(daquiA: daquiA)
        }
    }

    /// "Pular descanso". Cancelar o aviso agendado é OBRIGATÓRIO aqui: sem
    /// isso, quem pula o descanso recebe "Descanso terminado" no meio da série
    /// seguinte, avisando do fim de um descanso que não existe mais.
    ///
    /// O cancelamento vem de graça pelo `onChange(of: emCurso?.fase)`, que
    /// chama `sincronizarAvisoComAFase`. Chamar aqui também é redundância
    /// barata: a fase pode ir e voltar dentro do mesmo quadro sem o `onChange`
    /// disparar, e um aviso órfão é pior que uma chamada repetida.
    private func skipRest() {
        sessao.pularDescanso()
        cancelarAvisoDeFimDeDescanso()
    }

    /// Apaga o aviso agendado. Ponto único de saída — todos os caminhos (pular,
    /// avançar, sair, fechar a tela, vencer) passam por aqui, que é o que
    /// garante que não fica aviso órfão por nenhum deles.
    private func cancelarAvisoDeFimDeDescanso() {
        UNUserNotificationCenter.current()
            .removePendingNotificationRequests(withIdentifiers: [RegrasDeDescanso.idDoAviso])
    }

    /// O aviso que faz o descanso valer com o telefone no bolso.
    ///
    /// Sem ele, o conserto do relógio resolve metade do problema: o número volta
    /// certo, mas só quando a pessoa olha. Quem guardou o telefone não fica
    /// sabendo que pode voltar para a barra.
    ///
    /// Disparo único (`repeats: false`), como os dois do jejum — não é lembrete
    /// diário e não entra no `tetoDiario` da `GradeDeLembretes`.
    ///
    /// Sem pedido de autorização aqui: quem chegou a iniciar um treino já passou
    /// pelo pedido do `AlmaApp`. Se a pessoa recusou, o `add` falha calado e o
    /// descanso continua funcionando na tela — igual à atividade ao vivo do
    /// jejum, que também engole a recusa em vez de derrubar a funcionalidade.
    private func agendarAvisoDeFimDeDescanso(daquiA: TimeInterval) {
        guard daquiA > 0 else { return }
        let conteudo = UNMutableNotificationContent()
        conteudo.title = RegrasDeDescanso.tituloDoAviso
        conteudo.body  = RegrasDeDescanso.corpoDoAviso
        conteudo.sound = .default
        conteudo.categoryIdentifier = "ALMA_LEMBRETE"

        let gatilho = UNTimeIntervalNotificationTrigger(timeInterval: daquiA, repeats: false)
        UNUserNotificationCenter.current().add(
            UNNotificationRequest(identifier: RegrasDeDescanso.idDoAviso,
                                  content: conteudo,
                                  trigger: gatilho)
        )
    }

    private func summaryBox(_ value: String, _ label: String, _ icon: String, _ tint: Color) -> some View {
        VStack(spacing: 6) {
            Image(systemName: icon).foregroundStyle(tint)
            Text(value).font(.title3.bold()).foregroundStyle(Theme.ink)
            Text(label).font(.caption2).foregroundStyle(Theme.inkSoft)
        }
        .frame(maxWidth: .infinity)
        .cardStyle(padding: 14)
    }
}

// MARK: - O card de anotar a série

/// Dois campos grandes, teclado numérico, nada obrigatório. É uma peça
/// separada para que o smoke (`SmokeTestTelas`) a renderize em cada estado —
/// força, peso corporal, por tempo — sem precisar percorrer a sessão a toques,
/// que nenhum harness deste projeto consegue dar.
struct RegistroDaSerieCard: View {
    let numero: Int
    let medida: MedidaDaSerie
    let pesoCorporal: Bool
    @Binding var textoReps: String
    @Binding var textoCarga: String
    @Binding var mostrarCarga: Bool
    var foco: FocusState<WorkoutSessionView.CampoDaSerie?>.Binding
    let tint: Color
    /// "Série anterior: …" ou "Última vez (dd/MM): …". `nil` na primeira vez.
    let ultimaVez: String?

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Anotar série \(numero)")
                    .font(.subheadline.weight(.semibold))
                    .foregroundStyle(Theme.ink)
                Spacer()
                Text("opcional")
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }

            HStack(spacing: 12) {
                campo(texto: $textoReps,
                      rotulo: medida == .segundos ? "segundos" : "reps",
                      teclado: .numberPad,
                      alvo: .reps)
                    .accessibilityLabel(medida == .segundos ? "Segundos" : "Repetições")

                if pesoCorporal && !mostrarCarga {
                    // Recolhido, não sumido: colete, anilha e halter existem.
                    Button {
                        mostrarCarga = true
                        foco.wrappedValue = .carga
                    } label: {
                        Label("peso extra", systemImage: "plus")
                            .font(.subheadline.weight(.semibold))
                            .frame(maxWidth: .infinity, minHeight: 48)
                    }
                    .buttonStyle(.bordered)
                    .tint(tint)
                } else {
                    campo(texto: $textoCarga, rotulo: "kg", teclado: .decimalPad, alvo: .carga)
                        .accessibilityLabel("Carga em quilos")
                }
            }

            if let ultimaVez {
                Text(ultimaVez)
                    .font(.caption)
                    .foregroundStyle(Theme.inkSoft)
            }
        }
        .cardStyle()
    }

    /// Campo de 48 pt de altura (o mínimo humano é 44): a pessoa está entre
    /// uma série e outra, com a mão suada.
    private func campo(texto: Binding<String>, rotulo: String,
                       teclado: UIKeyboardType,
                       alvo: WorkoutSessionView.CampoDaSerie) -> some View {
        HStack(spacing: 6) {
            TextField("–", text: texto)
                .keyboardType(teclado)
                .multilineTextAlignment(.trailing)
                .font(.title3.weight(.semibold))
                .foregroundStyle(Theme.ink)
                .focused(foco, equals: alvo)
            // `fixedSize`: "segundos" quebrava em "segun-/dos" dentro do campo
            // (visto na captura do smoke). O rótulo fica inteiro; o número cede.
            Text(rotulo)
                .font(.subheadline)
                .foregroundStyle(Theme.inkSoft)
                .lineLimit(1)
                .fixedSize(horizontal: true, vertical: false)
        }
        .padding(.horizontal, 12)
        .frame(maxWidth: .infinity, minHeight: 48)
        .background(Theme.surfaceAlt)
        .clipShape(RoundedRectangle(cornerRadius: 12, style: .continuous))
        .overlay(
            RoundedRectangle(cornerRadius: 12, style: .continuous)
                .stroke(foco.wrappedValue == alvo ? tint : Theme.inkSoft.opacity(0.25), lineWidth: 1)
        )
        .contentShape(Rectangle())
        .onTapGesture { foco.wrappedValue = alvo }
    }
}

#Preview {
    NavigationStack {
        WorkoutSessionView(workout: AppModel().workouts[0])
            .environmentObject(AppModel())
    }
}
