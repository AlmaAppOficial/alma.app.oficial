import SwiftUI
import FirebaseAuth
import FirebaseFirestore

struct HomeView: View {

    @EnvironmentObject var hk: HealthKitManager
    @EnvironmentObject var access: AccessManager
    @EnvironmentObject var store: StoreKitManager
    // [2026-08-14] `authorized` foi removido junto com a `healthSection`. Era
    // lido só por ela; o resultado da autorização agora é consumido direto no
    // `.task`, que é onde ele sempre foi decidido.
    @State private var showMoodChat = false
    @State private var showInsightShare = false
    /// [2026-11-27] Atalho "Minhas meditações": o histórico do que a pessoa
    /// já concluiu, com data. (De manhã era um aviso "Em breve"; o Assis
    /// definiu à tarde que é o histórico.)
    @State private var mostrarMinhasMeditacoes = false
    /// [2026-11-27] Livre de vícios — as MESMAS chaves do `AddictionFreeView`,
    /// lidas aqui só para o card mostrar o cronômetro. Local, não sai do aparelho.
    @AppStorage("alma_addiction_type") private var vicioTipo: String = "cigarette"
    @AppStorage("alma_addiction_startTimestamp") private var vicioInicio: Double = 0
    @AppStorage("alma_addiction_isActive") private var vicioAtivo: Bool = false
    @State private var showHomePaywall = false
    @State private var showChat = false
    /// [Fusão 2026-08-02] Módulo "Corpo" — tela interna, nunca URL externa.
    /// Abre sozinho quando o app roda com `-abrirCorpo 1`, o que permite validar
    /// o módulo por linha de comando (`xcrun simctl launch … -abrirCorpo 1`)
    /// sem depender de automação de toque.
    /// [2026-08-03 — A13] A flag só existe em DEBUG. Compilada em Release, era
    /// um caminho de teste embarcado no app da loja.
    /// [2026-08-04] Começa SEMPRE `false`, inclusive em DEBUG. Nascer `true` era
    /// o bug: um `.fullScreenCover` que já começa apresentado não apresenta —
    /// SwiftUI só reage à MUDANÇA do binding. O comentário do `.task` já
    /// descrevia esse defeito, mas a correção parou no meio: o `.task` mandava
    /// `true` num estado que já era `true`, ou seja, não mandava nada.
    /// Resultado: `-abrirCorpo 1` continuava caindo na Home do Alma, e as
    /// conferências visuais de 03/08 e 04/08 fotografaram a tela errada duas
    /// vezes. Quem liga a flag agora é só o `.task`.
    @State private var showCorpoModule = false
    /// [2026-08-05] Empilhamento programático do Livre de Vícios. O card usa
    /// `NavigationLink`, que só responde a toque; o marco que chega por
    /// notificação precisa de um destino que se abra por estado.
    @State private var showLivreDeVicios = false
    @ObservedObject private var roteador = RoteadorDeNotificacao.shared

    /// [Áudio do dia 2026-08-31] Ponteiro `audio_do_dia/atual` observado ao
    /// vivo — quando o Assis publica, a caixa troca sozinha ("a caixa já
    /// mostra o novo áudio", desenho §4). Ver os tipos no fim deste arquivo.
    @StateObject private var audioDoDia = AudioDoDiaModel()

    @ObservedObject private var streakManager = StreakManager.shared
    @ObservedObject private var perfil = UserProfileStore.shared
    @State private var showOnboarding = false
    // [2026-08-03 — B4/MÉDIO] A Home construía um `AppModel()` novo a cada
    // render (2× por passagem) só para saber peso e altura: ~6 blobs JSON
    // decodificados, e o init carimbava `lastWaterDate` — um dos gatilhos da
    // água de ontem virando água de hoje. A correção daquele dia guardou UMA
    // instância num @StateObject.
    //
    // [2026-08-04 — BUG DO CARD] Guardar a instância trocou um bug por outro: a
    // tela que preenche o perfil tem o AppModel dela, gravava no disco, e esta
    // cópia continuava velha — o card nunca sumia. Agora a Home não constrói
    // AppModel nenhum: a completude do perfil é lida do disco pelo
    // UserProfileStore. Os dois problemas somem, e a Home fica mais leve.

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(alignment: .leading, spacing: 20) {

                // ── Header ─────────────────────────────
                headerSection

                // ── Complete seu perfil ────────────────
                // [2026-08-02] Só aparece quando falta algo de verdade, e some
                // sozinho quando o perfil fica completo.
                if !perfil.pendencias().isEmpty {
                    completeSeuPerfilCard
                }

                // ── Premium banner — [Build 84] freemium: só p/ não-assinante ─
                if !access.isPremium {
                    premiumBanner
                }

                // ── Áudio do dia ───────────────────────
                // [2026-08-31] A caixa do desenho de 14/08 (rev. 2): aparece
                // para QUALQUER logado ("vai para toda a base" — decisão do
                // Assis, pendente de confirmação final no §6.1 do LEIA-ME do
                // audio-do-dia). Só dois estados, por desenho: há áudio →
                // caixa com player; não há (doc ausente, regra ainda não
                // deployada, URL inválida ou dia editorial futuro) → a caixa
                // NÃO é desenhada. Nada de esqueleto vazio.
                if let audio = audioDoDia.atual,
                   AudioDoDiaRegras.elegivelHoje(publicarEmDia: audio.publicarEmDia,
                                                 hojeLocalISO: audioDoDia.hojeLocalISO) {
                    AudioDoDiaBox(audio: audio)
                        .quadroDoTour(.audioDoDia)   // [2026-11-27] alvo da caixa 2 do tour
                }

                // [2026-11-27] Pedido do Assis:
                //  • "Meditar Agora" e "Corrente de Paz" saíram da Início. Só a
                //    interface: o `StreakManager` continua contando a
                //    sequência e nada foi apagado.
                //  • "Fale com sua Alma" subiu para logo abaixo do Áudio do dia.
                //  • Abaixo dele, a fila de atalhos de meditação.

                // ── Fale com sua Alma ──────────────────
                heroButton
                    .quadroDoTour(.faleComAlma)   // [2026-11-27] alvo da caixa 3 do tour

                // ── Atalhos de meditação ───────────────
                atalhosDeMeditacao

                // ── Sound Suggestions (acesso mínimo gratuito) ──
                soundSection

                // [2026-08-14] A seção "Saúde hoje" saiu daqui a pedido do
                // Assis: os mesmos números já aparecem no Insights e no módulo
                // Corpo, e repetir na Início não acrescentava nada.
                //
                // O que NÃO saiu, de propósito: a autorização do HealthKit
                // (`.task`, abaixo), o `HealthKitManager` (a seção de Sons lê
                // `stressLevel` dele) e a flag `setHealthConnected`, que passou
                // para o `.task` — ver o comentário lá. Tirar da Início não é
                // desligar saúde.

                // ── Saúde Feminina (Premium + fisiologia feminina) ──
                //
                // [2026-08-14] Era `access.isPremium && UserMemoryManager.shared.isFemale`,
                // com `isFemale` sendo `gender == "Feminino"` — o portão lia o
                // campo de IDENTIDADE. Passou a ler a fisiologia, pela função
                // pura `RegrasDeSaude.mostrarSaudeFeminina`, que é a mesma
                // decisão exercitável num harness sem encostar no Keychain onde
                // ciclo e gravidez moram.
                //
                // **Ninguém perde acesso.** `sexoEfetivo` cai no gênero legado
                // quando não há resposta nova, então quem marcou "Feminino"
                // continua satisfazendo o portão sem refazer nada. E ninguém
                // ganha acesso indevido: quem marcou "Não binário" ou "Prefiro
                // não dizer" já não passava por `== "Feminino"` e continua não
                // passando por `== .feminino`.
                if RegrasDeSaude.mostrarSaudeFeminina(
                    ehPremium: access.isPremium,
                    sexoEfetivo: UserMemoryManager.sexoEfetivo(em: .standard)) {
                    feminineHealthCard
                }

                // ── Livre de Vícios (Premium) ──────────────────
                if access.isPremium {
                    addictionFreeCard
                }

                // ── Insight Card (Premium) ─────────────────────
                if access.isPremium {
                    insightCard
                }

                Spacer(minLength: 32)
            }
            .adaptiveContentWidth()
            .padding(.horizontal, 20)
            .padding(.top, 8)
        }
        .background(CalmTheme.backgroundGradient.ignoresSafeArea())
        .navigationBarHidden(true)
        // [2026-11-27] Fase 5 — botões da caixa final do tour.
        .onReceive(TourDeBoasVindas.shared.$destinoFinal) { destino in
            guard let destino else { return }
            TourDeBoasVindas.shared.destinoFinal = nil
            switch destino {
            case .conversar: showChat = true
            case .corpo:     showCorpoModule = true
            }
        }
        .task {
            // [Áudio do dia 2026-08-31] Liga o listener do ponteiro (idempotente).
            audioDoDia.iniciar()
            // [2026-08-04] `-abrirCorpo 1` não abria nada: o @State nascia
            // `true` e um `.fullScreenCover` que já começa apresentado não
            // apresenta — SwiftUI só reage à MUDANÇA do binding. Foi por isso
            // que a conferência visual de 03/08 gerou 5 capturas da Home do
            // Alma achando que eram as 5 abas do Corpo. Agora a flag vira o
            // estado depois da tela existir.
            #if DEBUG
            // [2026-08-04, 3ª tentativa] Só mudar o estado no `.task` também não
            // bastava: o `.task` dispara durante o primeiro layout, antes da
            // view estar na janela, e uma apresentação pedida nesse instante é
            // engolida. As duas conferências anteriores fotografaram a Home do
            // Alma por causa disso — e a segunda me enganou porque os md5
            // diferiam: era o RELÓGIO da barra de status mudando de minuto, não
            // a tela. Meio segundo de espera resolve, e é código de DEBUG.
            if UserDefaults.standard.bool(forKey: "abrirCorpo") {
                try? await Task.sleep(nanoseconds: 600_000_000)
                showCorpoModule = true
            }
            // [2026-09-06] Estes dois rodam ANTES do portão do HealthKit, de
            // propósito. A folha de autorização do HealthKit e o alerta de
            // notificações ficam por cima da tela e seguram este `.task` até
            // alguém TOCAR neles — e um harness que só roda com um humano ao
            // lado do simulador não é automatizável. A primeira tentativa de
            // capturar a Dieta em 06/09 não produziu uma linha de log por
            // exatamente isso. Os dois são no-op sem o argumento de lançamento.
            if !UserDefaults.standard.bool(forKey: "soVisual") {
                await MainActor.run { TestePersistencia.executar() }
            }
            await DebugContextDump.semearPlanoNaDietaComViradaDoDia()
            #endif
            // [2026-08-14] `setHealthConnected(true)` vinha de dentro da
            // `healthSection` (era a linha 552), e aquele era o ÚNICO lugar do
            // app inteiro a chamá-la. O `wellnessSummaryCard` do Insights usa a
            // flag como portão (`InsightsView.swift:223` e `:231`): sem ela, a
            // tela paga mostra "Ative o Apple Health" e quatro anéis vazios.
            //
            // Removida a seção sem mover a chamada, o Insights ficaria preso no
            // estado vazio para SEMPRE em instalação nova — mesmo com
            // autorização concedida e dado disponível. Tirar da Início teria
            // desligado saúde no Insights.
            //
            // Este é o lugar certo, não apenas o que sobrou: o comentário A11
            // do próprio Insights (`InsightsView.swift:247-250`) já afirmava que
            // o portão "vira true pela AUTORIZAÇÃO, não por existir dado" — e a
            // chamada morava no ramo do DADO, contradizendo a intenção escrita
            // ao lado dela.
            if await hk.requestAuthorization() {
                await hk.loadAll()
                UserMemoryManager.shared.setHealthConnected(true)
            }
            #if DEBUG
            // [2026-08-04] `-soVisual 1` pula os harnesses pesados. A conferência
            // visual capturava a Home do Alma no lugar das abas do Corpo porque
            // o auditor, o teste de áudio, o smoke de 43 telas e o de
            // persistência rodam AQUI, no MainActor, logo depois de ligar o
            // `fullScreenCover` — e seguravam a apresentação além do tempo da
            // captura. As sementes ficam: sem elas as telas apareceriam vazias.
            let soVisual = UserDefaults.standard.bool(forKey: "soVisual")
            await MainActor.run { SmokeTestTelas.conferenciaDeAparencia() }
            await MainActor.run { SmokeTestTelas.conferenciaDasSeries() }
            if !soVisual {
                await MainActor.run { AuditoriaBloqueadores.executar() }
                await TesteAudio.executar()
                await MainActor.run { SmokeTestTelas.executar() }
                // `TestePersistencia.executar()` subiu para antes do portão do
                // HealthKit em 06/09 — ver a nota lá em cima.
            }
            await MainActor.run { DebugContextDump.semearPerfil() }
            await MainActor.run { DebugContextDump.semearSaude() }
            // [28/08] Conferência visual do cronômetro do jejum na tela
            // bloqueada. Roda só com `-semearJejum <horas>`.
            await DebugContextDump.semearJejum()
            await DebugContextDump.encerrarJejumSemeado()
            if !soVisual { await DebugContextDump.executar(health: hk) }
            #endif
        }
        .fullScreenCover(isPresented: $showCorpoModule) {
            CorpoModuleView()
                .environmentObject(access)
                .environmentObject(store)
        }
        // [2026-08-05] Segunda etapa do encaminhamento por notificação. A
        // MainTabView já trouxe a pessoa para a aba Início e deixou o destino
        // pendente de propósito, porque chat, Corpo e Livre de Vícios não são
        // abas — são telas empilhadas ou apresentadas A PARTIR daqui.
        //
        // As duas chamadas cobrem os dois caminhos do iOS: `onAppear` é a
        // partida fria (a Início nasce e encontra o destino esperando) e
        // `onChange` é o app já vivo. Ver RotaDaNotificacao.swift.
        .onAppear { encaminharNotificacaoPendente() }
        .onChange(of: roteador.pendente) { _ in encaminharNotificacaoPendente() }
        .navigationDestination(isPresented: $showLivreDeVicios) {
            AddictionFreeView()
        }
        // [2026-08-02] O card "Complete seu perfil" reabre o MESMO onboarding
        // da primeira abertura (OnboardingBiometricsView), agora com nome,
        // medidas e consentimento. Um fluxo só — criar um segundo teria deixado
        // dois lugares para editar a mesma informação.
        .sheet(isPresented: $showOnboarding) {
            OnboardingBiometricsView()
        }
        .sheet(isPresented: $showHomePaywall) {
            PremiumWallView()
                .environmentObject(access)
                .environmentObject(store)
        }
    }

    // MARK: - Premium Banner
    private var premiumBanner: some View {
        Button(action: { showHomePaywall = true }) {
            HStack(spacing: 12) {
                Image(systemName: "sparkles")
                    .font(.title3)
                    .foregroundColor(.white)
                VStack(alignment: .leading, spacing: 2) {
                    Text("Conheça Alma Premium")
                        .font(.subheadline.bold())
                        .foregroundColor(.white)
                    Text(bannerSubtitle)
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.85))
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption.bold())
                    .foregroundColor(.white.opacity(0.9))
            }
            .padding(14)
            .background(
                LinearGradient(
                    colors: [CalmTheme.primary, CalmTheme.primary.opacity(0.75)],
                    startPoint: .leading,
                    endPoint: .trailing
                )
            )
            .cornerRadius(CalmTheme.rMedium)
        }
    }

    private var bannerSubtitle: String {
        // [Build 84 — 2026-07-29] Modelo freemium: nenhuma promessa de trial
        // em copy do app (decisão do Assis). A oferta introdutória do ASC, se
        // ativa, aparece na folha de pagamento da própria Apple.
        "Acesso completo · Toque para assinar"
    }

    // MARK: - Complete seu perfil
    //
    // [2026-08-02] O app operava no escuro: não sabia o nome, nem a idade, nem
    // as medidas de quem estava do outro lado — e mesmo assim calculava metas e
    // conversava. Este card cobra o que falta, sempre dizendo PARA QUÊ.
    private var completeSeuPerfilCard: some View {
        let pendencias = perfil.pendencias()

        return Button {
            showOnboarding = true
        } label: {
            VStack(alignment: .leading, spacing: 12) {
                HStack(spacing: 10) {
                    Image(systemName: "person.crop.circle.badge.exclamationmark")
                        .font(.title3)
                        .foregroundColor(CalmTheme.primary)
                    VStack(alignment: .leading, spacing: 2) {
                        Text("Complete seu perfil")
                            .font(.headline)
                            .foregroundColor(CalmTheme.textPrimary)
                        // [2026-08-04] Dizia "Faltam 2 informações" e deixava a
                        // pessoa caçar quais. Agora nomeia os campos: quem lê
                        // sabe na hora o que o app ainda não tem.
                        Text(PendenciaPerfil.textoDoQueFalta(pendencias))
                            .font(.caption)
                            .foregroundColor(CalmTheme.textSecondary)
                            .multilineTextAlignment(.leading)
                    }
                    Spacer(minLength: 0)
                    Image(systemName: "chevron.right")
                        .font(.caption.bold())
                        .foregroundColor(CalmTheme.textSecondary)
                }

                // Barra de progresso: quanto do perfil já existe.
                let total = PendenciaPerfil.allCases.count
                let feito = total - pendencias.count
                GeometryReader { geo in
                    ZStack(alignment: .leading) {
                        Capsule()
                            .fill(CalmTheme.textSecondary.opacity(0.15))
                        Capsule()
                            .fill(CalmTheme.primary)
                            .frame(width: geo.size.width * CGFloat(feito) / CGFloat(total))
                    }
                }
                .frame(height: 6)

                Text(pendencias.first?.porque ?? "")
                    .font(.caption2)
                    .foregroundColor(CalmTheme.textSecondary)
                    .multilineTextAlignment(.leading)
            }
            .padding(16)
            .vidroAlma(raio: 18)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Header
    private var headerSection: some View {
        HStack {
            VStack(alignment: .leading, spacing: 4) {
                Text(greeting)
                    .font(.title2.bold())
                    .foregroundColor(CalmTheme.textPrimary)
                Text(formattedDate)
                    .font(.subheadline)
                    .foregroundColor(CalmTheme.textSecondary)
            }
            Spacer()
            // Botão "Corpo" — módulo interno (fusão).
            // [2026-08-02] Antes abria `corpoealma://` e, sem o app instalado,
            // o iOS jogava no Safari com "endereço não é válido". Com o
            // Corpo & Alma sendo descontinuado, nunca mais URL externa: abre
            // uma tela DENTRO do Alma.
            Button {
                showCorpoModule = true
            } label: {
                // [2026-08-02] Logo real do Corpo (extraída do ícone do app
                // Corpo & Alma) em vez de símbolo genérico. Simétrico ao botão
                // da Alma dentro do Corpo.
                // [2026-11-27] Deixou de ser um ícone de 28pt com legenda de
                // 9pt. O Assis: "os botões lá em cima estão muito escondidos e
                // pequenos". Agora é uma pílula de 44pt com fundo e contorno —
                // lê-se como botão. Mesmo lugar, mesma logo, mesmo destino.
                HStack(spacing: 8) {
                    Image("CorpoLogo")
                        .resizable()
                        .scaledToFit()
                        .frame(width: 30, height: 30)
                        .clipShape(RoundedRectangle(cornerRadius: 8))
                    Text("Corpo")
                        .font(.subheadline.weight(.semibold))
                        .foregroundColor(CalmTheme.textPrimary)
                }
                .padding(.leading, 7)
                .padding(.trailing, 14)
                .frame(height: 44)
                .vidroAlma(raio: 999)
                .overlay(Capsule().stroke(CalmTheme.textSecondary.opacity(0.25), lineWidth: 1))
                .quadroDoTour(.corpo)   // [2026-11-27] alvo da caixa 6 do tour
            }
            .accessibilityLabel("Abrir Corpo — treino e alimentação")
            .padding(.trailing, 8)
            AlmaLogo(size: 44)
        }
    }

    // [2026-11-27] `streakSection` (Corrente de Paz) e `quickStartButton`
    // (Meditar Agora) removidos a pedido do Assis. O `StreakManager` segue
    // vivo e contando — só os dois cards deixaram de ser desenhados.

    // MARK: - Atalhos de meditação
    /// Fila de atalhos logo abaixo do "Fale com sua Alma". [2026-11-27]
    ///
    ///  • **Meditação** → as 30 meditações com a voz do Assis.
    ///  • **Meditação guiada** → os guias escritos.
    ///  • **Minhas meditações** → o histórico: as meditações que a pessoa já
    ///    concluiu, com a data. Decisão do Assis em 27/11.
    private var atalhosDeMeditacao: some View {
        HStack(spacing: 8) {
            atalho(emoji: "🧘", titulo: "Meditação", legenda: "30 dias") {
                PedidoDeSecaoDasPraticas.shared.secao = .meditacoes
            }
            atalho(emoji: "📖", titulo: "Meditação guiada", legenda: "Para ler") {
                PedidoDeSecaoDasPraticas.shared.secao = .guias
            }
            atalho(emoji: "✨", titulo: "Minhas meditações", legenda: "Histórico") {
                mostrarMinhasMeditacoes = true
            }
        }
        .sheet(isPresented: $mostrarMinhasMeditacoes) { MinhasMeditacoesView() }
    }

    private func atalho(emoji: String, titulo: String, legenda: String,
                        acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            VStack(alignment: .leading, spacing: 4) {
                Text(emoji).font(.title2)
                Text(titulo)
                    .font(.footnote.weight(.semibold))
                    .foregroundColor(CalmTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .fixedSize(horizontal: false, vertical: true)
                Text(legenda)
                    .font(.caption2)
                    .foregroundColor(CalmTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(maxWidth: .infinity, minHeight: 84, alignment: .topLeading)
            .padding(12)
            .vidroAlma(raio: CalmTheme.rMedium)
            .shadow(color: CalmTheme.primary.opacity(0.08), radius: 6, x: 0, y: 3)
        }
        .buttonStyle(.plain)
    }

    // MARK: - Encaminhamento por notificação

    /// Cumpre os destinos que nascem desta tela. Aba do Alma não é tratada aqui
    /// — quem trata é a `MainTabView`, e por isso o predicado do `consumir`
    /// exclui `.almaAba`: duas telas consumindo o mesmo pendente fariam uma
    /// roubar o destino da outra.
    private func encaminharNotificacaoPendente() {
        let destino = roteador.consumir { d in
            switch d {
            case .almaAba:                                     return false
            case .corpoAba, .conversarComAlma, .livreDeVicios:  return true
            }
        }
        guard let destino else { return }

        switch destino {
        case .corpoAba:
            // A aba fica guardada em `abaDoCorpoPendente`: o `RootTabView` só
            // existe depois deste `fullScreenCover` apresentar, e é ele quem
            // consome. Ver o comentário do roteador.
            showCorpoModule = true
        case .conversarComAlma:
            showChat = true
        case .livreDeVicios:
            showLivreDeVicios = true
        case .almaAba:
            break
        }
    }

    // MARK: - Hero Button
    // [Build 77 — 12/05/2026] moodCheckInButton removido (linhas 212-241):
    // botao redundante que tambem ia pra ChatView. Mood check-in real esta em InsightsView.
    // [Build 82 — 2026-07-15] Chat bloqueado para usuários gratuitos — exige Premium.
    // [Build 84 — 2026-07-29] FREEMIUM: chat abre para todos; não-assinante
    // tem N mensagens/dia (FreemiumLimits) e converte dentro do chat.
    private var heroButton: some View {
        Button(action: {
            showChat = true
        }) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 8) {
                    Text("Fale com sua Alma")
                        .font(.title3.bold())
                        .foregroundColor(.white)
                    Text(access.isPremium
                         // [2026-08-04] "esta" sem acento, no card mais visto do
                         // app — apareceu na captura real do modo escuro.
                         ? "Sua mentora de bem-estar está pronta para te ouvir"
                         : (FreemiumLimits.chatHasFreeQuota
                            ? "\(FreemiumLimits.chatMessagesPerDay) mensagens grátis por dia · Toque para conversar"
                            : "Recurso Premium · Toque para conhecer"))
                        .font(.caption)
                        .foregroundColor(.white.opacity(0.85))
                        .lineLimit(2)
                }
                Spacer()
                Image(systemName: "waveform")
                    .font(.system(size: 32))
                    .foregroundColor(.white.opacity(0.8))
            }
            .padding(20)
            .background(CalmTheme.heroGradient)
            .cornerRadius(CalmTheme.rLarge)
            .shadow(color: CalmTheme.primary.opacity(0.35), radius: 12, x: 0, y: 6)
        }
        .navigationDestination(isPresented: $showChat) { ChatView() }
    }


    // MARK: - Sound Suggestions
    private var soundSection: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack {
                Text("Sons recomendados")
                    .font(.headline)
                    .foregroundColor(CalmTheme.textPrimary)
                Spacer()
                Text("para você agora")
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
            }

            let tracks = recommendedTracks

            if tracks.isEmpty {
                Text("Abra o app de Saúde para ver recomendações personalizadas")
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
                    .padding(.vertical, 8)
            } else {
                ScrollView(.horizontal, showsIndicators: false) {
                    // [2026-11-27] `alignment: .top`: o padrão do HStack é o
                    // centro, e como os títulos têm 1 ou 2 linhas, cada caixa
                    // ficava numa altura (visto pelo Felipe no aparelho). Com
                    // o topo alinhado e o título reservando sempre 2 linhas,
                    // caixas e botões de play ficam na mesma linha.
                    HStack(alignment: .top, spacing: 12) {
                        // [2026-11-27] Fase 2: a palavra de afirmação de hoje
                        // abre o carrossel. Ela leva às Práticas em vez de
                        // tocar daqui: é lá que estão o "Em breve" (enquanto o
                        // áudio não existe) e o Premium — um lugar só.
                        AfirmacaoDeHojeTile()
                        ForEach(tracks) { track in
                            SoundTile(track: track)
                        }
                    }
                    .padding(.vertical, 4)
                    .padding(.trailing, 4)
                }
                .frame(height: 140)
            }
        }
    }

    // [Build 77 — 12/05/2026] Atualizado pra retornar [RecommendedSound] (MP3 bundle real,
    // nao mais BinauralTrack/sine wave). Converte StressLevel enum em Double 0-1 pro
    // SmartPlaylistEngine. Generate ja tem fallback interno (mix variado se sem dados).
    private var recommendedTracks: [RecommendedSound] {
        // [2026-08-13] `stressLevel` virou opcional. Sem HRV o parâmetro vai
        // `nil` — que é exatamente o que o `generate` já esperava receber
        // quando não há dado (a assinatura sempre foi `Double? = nil`). Antes,
        // "sem dado" chegava aqui como 0.2, isto é, "relaxado", e a playlist
        // era escolhida com base numa leitura que não existiu.
        let stressDouble: Double? = {
            switch hk.stressLevel {
            case .low:      return 0.2
            case .moderate: return 0.5
            case .high:     return 0.8
            case nil:       return nil
            }
        }()
        return SmartPlaylistEngine.generate(
            stressLevel: stressDouble,
            sleepHours: hk.sleepHours > 0 ? hk.sleepHours : nil,
            heartRate: hk.heartRate > 0 ? hk.heartRate : nil
        )
    }

    // MARK: - Feminine Health Card (apenas mulheres)
    private var feminineHealthCard: some View {
        NavigationLink(destination: FeminineHealthView()) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "figure.stand.dress")
                            .font(.caption)
                            .foregroundColor(Color(red: 0.90, green: 0.45, blue: 0.65))
                        Text("Saúde Feminina")
                            .font(.caption.bold())
                            .foregroundColor(Color(red: 0.90, green: 0.45, blue: 0.65))
                    }
                    Text("Ciclo menstrual\ne bem-estar")
                        .font(.subheadline.bold())
                        .foregroundColor(CalmTheme.textPrimary)
                    Text("Acompanhe seu ciclo\ne saúde reprodutiva")
                        .font(.caption)
                        .foregroundColor(CalmTheme.textSecondary)
                        .lineLimit(2)
                }
                Spacer()
                ZStack {
                    Circle()
                        .fill(Color(red: 0.90, green: 0.45, blue: 0.65).opacity(0.12))
                        .frame(width: 56, height: 56)
                    Image(systemName: "heart.circle.fill")
                        .font(.system(size: 28))
                        .foregroundColor(Color(red: 0.90, green: 0.45, blue: 0.65))
                }
            }
            .padding(16)
            .vidroAlma(raio: CalmTheme.rMedium)
            .shadow(color: Color(red: 0.90, green: 0.45, blue: 0.65).opacity(0.12), radius: 8, x: 0, y: 4)
        }
    }

    // MARK: - Addiction Free Card
    private var addictionFreeCard: some View {
        NavigationLink(destination: AddictionFreeView()) {
            HStack(spacing: 16) {
                VStack(alignment: .leading, spacing: 6) {
                    HStack(spacing: 6) {
                        Image(systemName: "flame.fill")
                            .font(.caption)
                            .foregroundColor(Color(red: 0.20, green: 0.70, blue: 0.50))
                        Text("Livre de Vícios")
                            .font(.caption.bold())
                            .foregroundColor(Color(red: 0.20, green: 0.70, blue: 0.50))
                    }
                    // [2026-11-27] Com contador ativo, o card mostra o
                    // cronômetro ("3 dias, 4 horas sem cigarro") em vez do
                    // convite. `TimelineView` reavalia uma vez por minuto.
                    if vicioAtivo && vicioInicio > 0 {
                        TimelineView(.periodic(from: .now, by: 60)) { contexto in
                            Text(HistoricoDeVicio.fraseDoCard(
                                    inicio: vicioInicio,
                                    agora: contexto.date.timeIntervalSince1970,
                                    tipo: vicioTipo))
                                .font(.subheadline.bold())
                                .foregroundColor(CalmTheme.textPrimary)
                                .lineLimit(2)
                                .fixedSize(horizontal: false, vertical: true)
                        }
                        Text("Toque para ver sua jornada")
                            .font(.caption)
                            .foregroundColor(CalmTheme.textSecondary)
                    } else {
                        Text("Cigarro, álcool\ne outros vícios")
                            .font(.subheadline.bold())
                            .foregroundColor(CalmTheme.textPrimary)
                        Text("Conte seus dias livres\ne celebre cada conquista")
                            .font(.caption)
                            .foregroundColor(CalmTheme.textSecondary)
                            .lineLimit(2)
                    }
                }
                Spacer()
                ZStack {
                    Circle()
                        .fill(Color(red: 0.20, green: 0.70, blue: 0.50).opacity(0.12))
                        .frame(width: 56, height: 56)
                    Image(systemName: "lungs.fill")
                        .font(.system(size: 28))
                        .foregroundColor(Color(red: 0.20, green: 0.70, blue: 0.50))
                }
            }
            .padding(16)
            .vidroAlma(raio: CalmTheme.rMedium)
            .shadow(color: Color(red: 0.20, green: 0.70, blue: 0.50).opacity(0.12), radius: 8, x: 0, y: 4)
        }
    }

    // MARK: - AI Insight
    private var insightCard: some View {
        let birthDate = UserMemoryManager.shared.birthDate
        let hasValidBirthDate = birthDate != nil

        return VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sparkles")
                    .foregroundColor(CalmTheme.accent)
                Text("Insights da Alma")
                    .font(.headline)
                    .foregroundColor(CalmTheme.textPrimary)
                Spacer()
                if hasValidBirthDate {
                    Button(action: { showInsightShare = true }) {
                        Image(systemName: "square.and.arrow.up")
                            .font(.subheadline)
                            .foregroundColor(CalmTheme.primary)
                    }
                }
            }

            if hasValidBirthDate, let date = birthDate {
                let insight = GuidanceEngine.dailyInsight(birthDate: date)

                VStack(alignment: .leading, spacing: 8) {
                    Rectangle()
                        .fill(CalmTheme.primary)
                        .frame(height: 3)
                        .cornerRadius(2)

                    Text(insight.message)
                        .font(.subheadline)
                        .foregroundColor(CalmTheme.textSecondary)
                        .fixedSize(horizontal: false, vertical: true)

                    Text("\"\(insight.quote)\"")
                        .font(.caption)
                        .foregroundColor(CalmTheme.textSecondary.opacity(0.85))
                        .italic()
                        .padding(.top, 2)
                }
            } else {
                NavigationLink(destination: ProfileView()) {
                    HStack(spacing: 6) {
                        Text("Defina sua data de nascimento no Perfil para receber Insights da Alma personalizados.")
                            .font(.subheadline)
                            .foregroundColor(CalmTheme.textSecondary)
                            .fixedSize(horizontal: false, vertical: true)
                        Spacer()
                        Image(systemName: "chevron.right")
                            .font(.caption)
                            .foregroundColor(CalmTheme.primary)
                    }
                }
                .buttonStyle(.plain)
            }
        }
        .calmCard()
        .sheet(isPresented: $showInsightShare) {
            if let date = UserMemoryManager.shared.birthDate {
                InsightShareSheet(
                    insight: GuidanceEngine.dailyInsight(birthDate: date),
                    isPresented: $showInsightShare
                )
            }
        }
    }

    // MARK: - Helpers
    /// [2026-08-02] Passa a chamar a pessoa pelo nome — quando ele existe.
    /// Sem nome informado, continua "Bom dia" puro: melhor uma saudação neutra
    /// do que um nome chutado.
    private var greeting: String {
        let hour = Calendar.current.component(.hour, from: Date())
        let base: String
        if hour < 12 { base = "Bom dia" }
        else if hour < 18 { base = "Boa tarde" }
        else { base = "Boa noite" }

        if let nome = perfil.primeiroNome {
            return "\(base), \(nome)"
        }
        return base
    }

    /// [2026-08-04 — achado na conferência visual] Saía "Terça-Feira, 4 De
    /// Agosto": `.capitalized` põe maiúscula em TODA palavra, e em português
    /// mês e a segunda parte do dia da semana são minúsculos. O certo é
    /// "Terça-feira, 4 de agosto" — só a primeira letra.
    private var formattedDate: String {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = "EEEE, d 'de' MMMM"
        return Self.primeiraMaiuscula(f.string(from: Date()))
    }

    static func primeiraMaiuscula(_ texto: String) -> String {
        guard let primeira = texto.first else { return texto }
        return String(primeira).uppercased() + texto.dropFirst()
    }
}


// MARK: - SoundTile
// [Build 77 — 12/05/2026] Migrado de BinauralTrack (frequencias <20 Hz inaudiveis)
// pra RecommendedSound (MP3 real do bundle). Layout visual preservado:
// gradient + play/pause overlay + titulo + subtitulo (antes era "X Hz").
/// [2026-11-27] Fase 2 — a afirmação do dia no carrossel da Início.
struct AfirmacaoDeHojeTile: View {
    @Environment(\.horizontalSizeClass) private var sizeClass
    private var tileWidth:  CGFloat { sizeClass == .regular ? 160 : 120 }
    private var tileHeight: CGFloat { sizeClass == .regular ? 90  : 70  }

    /// Mesmos temas de `PraticasView.afirmacoes`, na ordem do `Calendar`
    /// (índice 0 = domingo).
    private var tema: String {
        let temas = ["Propósito", "Prosperidade", "Merecimento", "Calma",
                     "Gratidão", "Coragem", "Amor-próprio"]
        return temas[Calendar.current.component(.weekday, from: Date()) - 1]
    }

    var body: some View {
        Button {
            PedidoDeSecaoDasPraticas.shared.secao = .afirmacoes
        } label: {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(LinearGradient(colors: [CalmTheme.accent, CalmTheme.primary],
                                         startPoint: .topLeading, endPoint: .bottomTrailing))
                    .frame(width: tileWidth, height: tileHeight)
                    .overlay {
                        Image(systemName: "quote.bubble.fill")
                            .font(.title2)
                            .foregroundColor(.white)
                    }
                Text(tema)
                    .font(.caption.bold())
                    .foregroundColor(CalmTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(width: tileWidth, height: 32, alignment: .topLeading)
                Text("Afirmação de hoje")
                    .font(.system(size: 10))
                    .foregroundColor(CalmTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(width: tileWidth)
        }
        .buttonStyle(.plain)
    }
}

struct SoundTile: View {
    let track: RecommendedSound
    @State private var isPlaying = false
    // [2026-11-27] Binaural: avisa dos fones antes de tocar.
    @State private var pedindoFones = false
    @Environment(\.horizontalSizeClass) private var sizeClass

    private var tileWidth:  CGFloat { sizeClass == .regular ? 160 : 120 }
    private var tileHeight: CGFloat { sizeClass == .regular ? 90  : 70  }

    var body: some View {
        Button(action: {
            if isPlaying {
                AudioManager.shared.stop()
                isPlaying = false
            } else if track.usaFones {
                pedindoFones = true
            } else {
                tocar()
            }
        }) {
            VStack(alignment: .leading, spacing: 8) {
                RoundedRectangle(cornerRadius: 12)
                    .fill(
                        LinearGradient(
                            colors: isPlaying
                                ? [CalmTheme.accent, CalmTheme.accent.opacity(0.7)]
                                : [CalmTheme.primary, CalmTheme.primaryLight],
                            startPoint: .topLeading,
                            endPoint: .bottomTrailing
                        )
                    )
                    .frame(width: tileWidth, height: tileHeight)
                    .overlay {
                        Image(systemName: isPlaying ? "pause.circle.fill" : "play.circle.fill")
                            .font(.title2)
                            .foregroundColor(.white)
                    }

                Text(track.title)
                    .font(.caption.bold())
                    .foregroundColor(CalmTheme.textPrimary)
                    .lineLimit(2)
                    .multilineTextAlignment(.leading)
                    .frame(width: tileWidth, height: 32, alignment: .topLeading)

                Text(track.subtitle)
                    .font(.system(size: 10))
                    .foregroundColor(CalmTheme.textSecondary)
                    .lineLimit(1)
            }
            .frame(width: tileWidth)
        }
        .buttonStyle(.plain)
        .alert("Use fones de ouvido", isPresented: $pedindoFones) {
            Button("Continuar") { tocar() }
            Button("Cancelar", role: .cancel) { }
        } message: {
            Text("Nas ondas binaurais cada ouvido recebe um tom diferente. Sem fones, o efeito não acontece.")
        }
    }

    private func tocar() {
        AudioManager.shared.playBundledSound(
            filename: track.bundleFilename,
            title: track.title,
            duration: Double(track.durationSeconds),
            // [2026-11-27] As frequências também tocam em loop.
            loops: track.category == .sleep || track.category == .frequencia
        )
        isPlaying = true
    }
}

// MARK: - ShareSheet (UIActivityViewController wrapper)
//
// [2026-08-04 — TELA PRESA DEPOIS DE COMPARTILHAR]
//
// Sintoma relatado: no "Compartilhar insight", depois de compartilhar, o botão
// Fechar não fazia mais nada e a pessoa ficava presa na tela.
//
// Causa: faltava o `completionWithItemsHandler`. O `UIActivityViewController`
// se fecha SOZINHO quando o compartilhamento termina ou é cancelado — e esse
// fechamento acontece pelo lado do UIKit, sem passar pelo SwiftUI. Resultado: o
// `@State showActivitySheet` que abriu o `.sheet` continuava `true` para sempre.
// Com o SwiftUI ainda acreditando que existe um sheet filho apresentado, o
// pedido de fechar o sheet PAI era engolido.
//
// O handler abaixo é a única via pela qual o UIKit avisa o SwiftUI de que
// terminou. Sem ele, o estado nunca volta.
//
// Nota de escopo: este é o único uso cru de `UIActivityViewController` no
// projeto — o Feed usa `ShareLink`, que gerencia o próprio estado e não sofre
// deste problema.
struct ShareSheet: UIViewControllerRepresentable {
    let items: [Any]

    /// Estado do `.sheet` que apresenta este share. O handler devolve ele a
    /// `false` quando o UIKit se fecha por conta própria.
    @Binding var isPresented: Bool

    /// Fábrica separada do `makeUIViewController` de propósito: `Context` não
    /// tem inicializador público, então o método do protocolo é impossível de
    /// chamar num teste. Assim o harness exercita o controller de verdade.
    func fazerController() -> UIActivityViewController {
        let controller = UIActivityViewController(activityItems: items,
                                                  applicationActivities: nil)
        controller.completionWithItemsHandler = { _, _, _, _ in
            isPresented = false
        }
        return controller
    }

    func makeUIViewController(context: Context) -> UIActivityViewController {
        fazerController()
    }

    func updateUIViewController(_ uiViewController: UIActivityViewController, context: Context) {}
}

// MARK: - Áudio do dia (2026-08-31)
//
// A caixa da Início do desenho de 14/08 (rev. 2 de 29/08): o Assis publica
// pela página de admin (codebase `audio`), a Function grava o ponteiro
// `audio_do_dia/atual`, e TODO cliente logado lê o mesmo documento e toca a
// mesma `downloadUrl` — que já vem resolvida COM token pelo servidor,
// exatamente para o iOS não precisar do SDK do Storage (desenho §2/§6).
// Tocar usa o `AudioManager.playStream` que existia ocioso desde sempre.
//
// Estados possíveis, por desenho (§4): há áudio → caixa com player; não há →
// caixa não desenhada. "Não há" inclui: doc ausente, regra de leitura ainda
// não deployada (o listener recebe erro e zera), URL inválida e dia editorial
// futuro (contrato da fase 2 — `publicarEmDia` é STRING de data).

// Os tipos puros (`AudioDoDia`, `AudioDoDiaRegras`, `PrefsDeNotificacaoRegras`)
// moram em `Shared/AudioDoDiaRegras.swift` — arquivo sem SDK, compilável pelo
// harness `_scripts/teste_audio_do_dia.swift` e exercitado por mutação.

/// Observa `audio_do_dia/atual` ao vivo e mantém o "hoje" local atualizado.
final class AudioDoDiaModel: ObservableObject {

    @Published private(set) var atual: AudioDoDia?
    /// Recalculado na virada de dia/fuso — ver `significantTimeChange` abaixo.
    @Published private(set) var hojeLocalISO = AudioDoDiaRegras.dataLocalISO()

    private var listener: ListenerRegistration?
    private var observadores: [NSObjectProtocol] = []
    private var aguardandoAuth: AuthStateDidChangeListenerHandle?

    /// Idempotente — a Início chama a cada `.task` e só o primeiro liga.
    func iniciar() {
        guard listener == nil else { return }
        // A Início normalmente só existe atrás do login, mas a sessão pode
        // chegar DEPOIS da tela (ex.: harness com `-semLogin`, restauração
        // lenta do Auth). Sem usuário: espera o estado mudar e tenta de novo —
        // listener de Firestore sem auth só produziria erro de permissão.
        guard Auth.auth().currentUser != nil else {
            if aguardandoAuth == nil {
                aguardandoAuth = Auth.auth().addStateDidChangeListener { [weak self] _, user in
                    guard let self, user != nil else { return }
                    if let h = self.aguardandoAuth {
                        Auth.auth().removeStateDidChangeListener(h)
                        self.aguardandoAuth = nil
                    }
                    self.iniciar()
                }
            }
            return
        }

        listener = Firestore.firestore()
            .collection("audio_do_dia").document("atual")
            .addSnapshotListener { [weak self] snap, _ in
                guard let self else { return }
                // Erro (ex.: regra ainda não deployada) chega com snap nil →
                // `decodificar(nil)` → nil → a caixa some. Exatamente o
                // comportamento desenhado para "não há áudio".
                self.atual = AudioDoDiaRegras.decodificar(snap?.data())
                self.hojeLocalISO = AudioDoDiaRegras.dataLocalISO()
            }

        // [Lição de 07/08 — "virada de dia sem gatilho"] O dia editorial de
        // amanhã (fase 2) precisa aparecer QUANDO o dia vira, não quando o
        // Firestore por acaso emitir. `significantTimeChange` dispara na
        // meia-noite, em mudança de fuso e de horário de verão; o foreground
        // cobre o app que passou a noite suspenso.
        let centro = NotificationCenter.default
        for nome in [UIApplication.significantTimeChangeNotification,
                     UIApplication.willEnterForegroundNotification] {
            observadores.append(centro.addObserver(forName: nome, object: nil, queue: .main) {
                [weak self] _ in
                self?.hojeLocalISO = AudioDoDiaRegras.dataLocalISO()
            })
        }
    }

    deinit {
        listener?.remove()
        if let h = aguardandoAuth { Auth.auth().removeStateDidChangeListener(h) }
        observadores.forEach { NotificationCenter.default.removeObserver($0) }
    }
}

/// A caixa em si. Player mínimo: tocar / pausar / retomar, com progresso
/// enquanto este áudio é a faixa atual do `AudioManager`.
struct AudioDoDiaBox: View {
    let audio: AudioDoDia
    @ObservedObject private var som = AudioManager.shared

    /// Este áudio é a faixa carregada no player (tocando OU pausada)?
    private var ehFaixaAtual: Bool { som.currentTrackTitle == audio.titulo }
    private var tocandoAgora: Bool { som.isPlaying && ehFaixaAtual }

    var body: some View {
        VStack(alignment: .leading, spacing: 12) {
            HStack(spacing: 8) {
                Image(systemName: "sunrise.fill")
                    .font(.subheadline)
                    .foregroundColor(CalmTheme.accent)
                // [2026-12-10] O subtítulo vem do servidor, por áudio. Vazio =
                // só "Áudio do dia", como antes.
                VStack(alignment: .leading, spacing: 2) {
                    Text("Áudio do dia")
                        .font(.headline)
                        .foregroundColor(CalmTheme.textPrimary)
                    if let subtitulo = audio.subtitulo {
                        Text(subtitulo)
                            .font(.caption)
                            .foregroundColor(CalmTheme.textSecondary)
                            .lineLimit(1)
                    }
                }
                Spacer()
                if audio.duracaoSeg > 0 {
                    Text(AudioDoDiaRegras.mmss(audio.duracaoSeg))
                        .font(.caption)
                        .foregroundColor(CalmTheme.textSecondary)
                }
            }

            HStack(spacing: 12) {
                Button(action: tocarOuPausar) {
                    Image(systemName: tocandoAgora ? "pause.circle.fill" : "play.circle.fill")
                        .font(.system(size: 44))
                        .foregroundColor(CalmTheme.primary)
                }
                .accessibilityLabel(tocandoAgora ? "Pausar o áudio do dia"
                                                 : "Ouvir o áudio do dia")

                VStack(alignment: .leading, spacing: 4) {
                    // O título editorial do envio; quando o Assis não põe um,
                    // o servidor grava o padrão e evitamos a linha dupla.
                    if audio.titulo != AudioDoDiaRegras.tituloPadrao {
                        Text(audio.titulo)
                            .font(.subheadline.weight(.medium))
                            .foregroundColor(CalmTheme.textPrimary)
                            .lineLimit(2)
                    } else {
                        Text("Uma mensagem nova para o seu dia")
                            .font(.subheadline)
                            .foregroundColor(CalmTheme.textSecondary)
                    }
                    if ehFaixaAtual, som.duration > 0 {
                        ProgressView(value: min(som.elapsed, som.duration),
                                     total: som.duration)
                            .tint(CalmTheme.primary)
                    }
                }
                Spacer(minLength: 0)
            }
        }
        .padding(16)
        .vidroAlma(raio: CalmTheme.rMedium)
    }

    private func tocarOuPausar() {
        if tocandoAgora {
            som.pause()
        } else if ehFaixaAtual {
            som.resume()
        } else {
            som.playStream(title: audio.titulo,
                           url: audio.downloadUrl,
                           duration: audio.duracaoSeg,
                           loops: false)
        }
    }
}

// MARK: - Minhas meditações (histórico) — 27/11/2026
//
// O que a pessoa já concluiu, com data. Tudo local, como o resto da prática.
//
// DUAS FONTES, e a diferença aparece na tela:
//  • `alma_meditation_log` (novo): cada conclusão, com título e duração. Só
//    existe a partir desta versão.
//  • `alma_meditation_history` (antigo, do `StreakManager`): só datas. O app
//    nunca guardou QUAL meditação foi feita, então essas entram como
//    "Meditação", sem título inventado.
enum HistoricoDeMeditacoes {
    struct Registro: Codable, Identifiable, Equatable {
        let data: Date
        let titulo: String?
        let minutos: Int?
        var id: Double { data.timeIntervalSince1970 }
    }

    static let chave = "alma_meditation_log"
    static let chaveAntiga = "alma_meditation_history"
    static let maximo = 500

    /// Chamado na conclusão real de uma meditação (`GuidedMeditationEngine`).
    static func registrar(titulo: String, minutos: Int, em data: Date = Date(),
                          store: UserDefaults = .standard) {
        var lista = lerNovos(store)
        lista.append(Registro(data: data, titulo: titulo, minutos: minutos))
        if lista.count > maximo { lista.removeFirst(lista.count - maximo) }
        if let dados = try? JSONEncoder().encode(lista) { store.set(dados, forKey: chave) }
    }

    private static func lerNovos(_ store: UserDefaults) -> [Registro] {
        guard let dados = store.data(forKey: chave),
              let lista = try? JSONDecoder().decode([Registro].self, from: dados) else { return [] }
        return lista
    }

    /// Mais recentes primeiro. Uma data antiga só entra se não houver registro
    /// novo no MESMO dia — senão a mesma meditação apareceria duas vezes.
    static func todos(store: UserDefaults = .standard, calendario: Calendar = .current) -> [Registro] {
        let novos = lerNovos(store)
        let formatador = ISO8601DateFormatter()
        let antigos = (store.stringArray(forKey: chaveAntiga) ?? [])
            .compactMap { formatador.date(from: $0) }
            .filter { data in !novos.contains { calendario.isDate($0.data, inSameDayAs: data) } }
            .map { Registro(data: $0, titulo: nil, minutos: nil) }
        return (novos + antigos).sorted { $0.data > $1.data }
    }
}

struct MinhasMeditacoesView: View {
    @Environment(\.dismiss) private var dismiss
    @State private var registros: [HistoricoDeMeditacoes.Registro] = []

    private static let formatoDaData: DateFormatter = {
        let f = DateFormatter()
        f.locale = Locale(identifier: "pt_BR")
        f.dateFormat = "d 'de' MMMM 'de' yyyy, HH:mm"
        return f
    }()

    var body: some View {
        NavigationStack {
            Group {
                if registros.isEmpty {
                    VStack(spacing: 10) {
                        Text("🌱").font(.largeTitle)
                        Text("Você ainda não concluiu nenhuma meditação.")
                            .font(.headline)
                            .multilineTextAlignment(.center)
                        Text("Quando concluir, ela aparece aqui com a data.")
                            .font(.subheadline)
                            .foregroundColor(.secondary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(32)
                    .frame(maxWidth: .infinity, maxHeight: .infinity)
                } else {
                    List(registros) { r in
                        VStack(alignment: .leading, spacing: 3) {
                            Text(r.titulo ?? "Meditação")
                                .font(.subheadline.weight(.semibold))
                            Text(r.minutos.map { "\(Self.formatoDaData.string(from: r.data)) · \($0) min" }
                                 ?? Self.formatoDaData.string(from: r.data))
                                .font(.caption)
                                .foregroundColor(.secondary)
                        }
                        .padding(.vertical, 2)
                    }
                }
            }
            .navigationTitle("Minhas meditações")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }
                }
            }
        }
        .onAppear { registros = HistoricoDeMeditacoes.todos() }
    }
}
