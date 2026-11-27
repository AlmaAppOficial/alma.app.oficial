import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import UserNotifications

// MARK: - ProfileView
struct ProfileView: View {

    /// [2026-08-05] Fonte única — ver o cabeçalho de AparenciaDoApp.swift.
    @ObservedObject private var aparencia = AparenciaDoApp.shared
    /// Usado só para o toggle refletir a verdade quando o modo é `.sistema`.
    @Environment(\.colorScheme) private var esquemaAtual
    // ── Preferências de notificação POR TIPO (feed + Áudio do dia) ──────────
    // [Áudio do dia 2026-08-31] Antes era `@AppStorage` com padrão local `true`
    // e escrita `try?` — os dois defeitos catalogados no desenho do Áudio do
    // dia: (1) a tela mostrava o padrão do APARELHO como se fosse a verdade,
    // sem nunca reler o servidor (aparelho novo exibia "ligado" com o servidor
    // em `false`); (2) o `try?` engolia a falha da escrita — a tela dizia
    // "desligado" e o servidor continuava enviando. Agora o estado vem do
    // SERVIDOR (fonte única, `.server` estrito) e falha de escrita REVERTE o
    // switch e explica. Espelho do NotificacoesSection.kt do Android.
    private enum EstadoDasPrefs { case carregando, erro, pronto }
    @State private var estadoDasPrefs: EstadoDasPrefs = .carregando
    @State private var tentativaDePrefs = 0
    @State private var avisoDeFeed = true
    @State private var avisoDoAudio = true
    @State private var gravandoAvisoDeFeed = false
    @State private var gravandoAvisoDoAudio = false
    @State private var erroAoGravarPref = false
    @State private var showLogoutAlert = false
    @State private var showDeleteAccountSheet = false
    @State private var showAboutSheet = false
    @State private var showPrivacySheet = false
    @State private var showPaywall = false
    @State private var showGestaoDoPlano = false
    @State private var notifStatus: UNAuthorizationStatus = .notDetermined
    @State private var showNotifDeniedAlert = false
    /// [Build 85 / 2.0] Espelho em memória do consentimento por categoria,
    /// para o Toggle atualizar na hora (a fonte da verdade é o UserDefaults).
    @State private var healthConsent: [String: Bool] = [:]

    @EnvironmentObject var access: AccessManager
    @EnvironmentObject var store: StoreKitManager

    var body: some View {
        ScrollView(showsIndicators: false) {
            VStack(spacing: 20) {

                // ── Alma brand header ────────────────
                almaHeader

                // ── User info ────────────────────────
                userSection

                // [2026-11-27] Fase 3: "Mensagens" e "Dias ativos" saíram
                // daqui e foram para a aba Insights (`numerosDaJornada`), a
                // pedido do Felipe. A conta é a mesma; só mudou de tela.

                // ── Assinatura ───────────────────────
                settingsSection(title: "Assinatura") {
                    premiumRow
                }

                // ── Preferências ─────────────────────
                settingsSection(title: "Preferências") {
                    notificationsRow
                    Divider().padding(.leading, 52)
                    // Botões SEPARADOS por tipo de aviso (decisão do Assis,
                    // Áudio do dia rev. 2): feed e Áudio do dia, cada um com o
                    // seu campo em `users/{uid}`. Só aparecem depois de o
                    // SERVIDOR confirmar o estado — nada de padrão local
                    // exibido como se fosse verdade.
                    switch estadoDasPrefs {
                    case .carregando:
                        prefsCarregandoRow
                    case .erro:
                        prefsErroRow
                    case .pronto:
                        feedNotificationsRow
                        Divider().padding(.leading, 52)
                        dailyAudioNotificationsRow
                        if erroAoGravarPref {
                            prefsErroDeGravacaoRow
                        }
                    }
                    Divider().padding(.leading, 52)
                    darkModeRow
                    Divider().padding(.leading, 52)
                    // [2026-11-27] Fase 5: mostra de novo o tour de boas-vindas.
                    settingsRow(icon: "sparkles", color: CalmTheme.primary,
                                title: "Rever o tour", showChevron: false) {
                        TourDeBoasVindas.shared.rever()
                    }
                }

                // ── O que a Alma considera ───────────
                // [Build 85 / 2.0] Consentimento por categoria (LGPD Art. 11 —
                // dado sensível exige consentimento específico por finalidade).
                settingsSection(title: "O que a Alma considera") {
                    healthContextSection
                }

                // ── Informação ───────────────────────
                settingsSection(title: "Informação") {
                    settingsRow(icon: "info.circle.fill", color: .blue, title: "Sobre a Alma", showChevron: true) {
                        showAboutSheet = true
                    }
                    Divider().padding(.leading, 52)
                    settingsRow(icon: "lock.shield.fill", color: .green, title: "Privacidade", showChevron: true) {
                        showPrivacySheet = true
                    }
                    Divider().padding(.leading, 52)
                    settingsRow(icon: "star.fill", color: CalmTheme.accent, title: "Avaliar o app", showChevron: true) {
                        // TODO: substitua pelo ID numérico do Alma na App Store (ex: 6736547123)
                        let almaAppStoreID = "6761478534"  // App Store ID do Alma
                        if let url = URL(string: "itms-apps://itunes.apple.com/app/id\(almaAppStoreID)") {
                            UIApplication.shared.open(url)
                        }
                    }
                }

                // ── Conta ────────────────────────────
                settingsSection(title: "Conta") {
                    settingsRow(icon: "rectangle.portrait.and.arrow.right", color: .red, title: "Sair da conta", showChevron: false) {
                        showLogoutAlert = true
                    }
                    Divider().padding(.leading, 52)
                    settingsRow(icon: "trash.fill", color: .red, title: "Excluir minha conta", showChevron: true) {
                        showDeleteAccountSheet = true
                    }
                }

                Text("Alma v\(AppInfo.version) · Feito com ♡ no Brasil")
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
                    .padding(.bottom, 32)
            }
            .adaptiveContentWidth()
        }
        .background(CalmTheme.backgroundGradient.ignoresSafeArea())
        .navigationBarHidden(true)
        .task { await checkNotificationStatus() }
        // Relê o SERVIDOR a cada abertura da tela (e a cada "Tentar de novo").
        // `id:` faz o SwiftUI recriar a task quando `tentativaDePrefs` muda.
        .task(id: tentativaDePrefs) { await carregarPrefsDoServidor() }
        .alert("Sair da conta?", isPresented: $showLogoutAlert) {
            Button("Cancelar", role: .cancel) {}
            Button("Sair", role: .destructive) {
                    let uid = Auth.auth().currentUser?.uid
                    // Limpa memória + UID do singleton ANTES do signOut — sem
                    // isto a próxima conta via os dados desta (vazamento).
                    UserMemoryManager.shared.logout()
                    LocalDataCleanupService.clearUserData(uid: uid)
                    try? Auth.auth().signOut()
                }
        }
        .alert("Notificações bloqueadas", isPresented: $showNotifDeniedAlert) {
            Button("Abrir Configurações") {
                if let url = URL(string: UIApplication.openSettingsURLString) {
                    UIApplication.shared.open(url)
                }
            }
            Button("Cancelar", role: .cancel) {}
        } message: {
            Text("Para ativar notificações, abra as Configurações do iPhone e permita notificações para a Alma.")
        }
        .sheet(isPresented: $showDeleteAccountSheet) { DeleteAccountView() }
        .sheet(isPresented: $showAboutSheet) { AboutView() }
        .sheet(isPresented: $showPrivacySheet) { PrivacyView() }
        .sheet(isPresented: $showPaywall) {
            PremiumWallView()
                .environmentObject(access)
                .environmentObject(store)
        }
        .sheet(isPresented: $showGestaoDoPlano) {
            GestaoDoPlanoView()
                .environmentObject(access)
                .environmentObject(store)
        }
    }

    // MARK: - Premium Row
    //
    // [2026-08-04] Esta linha mandava TODO MUNDO para o `PremiumWallView`,
    // inclusive quem já assina. O subtítulo dizia "Você é Premium" e o toque
    // abria a tela de venda com o botão "Assinar Alma Premium". Agora a porta
    // depende de quem bate nela: assinante vai para a gestão do plano, não
    // assinante vai para a oferta.
    private var premiumRow: some View {
        Button(action: {
            if access.isPremium { showGestaoDoPlano = true } else { showPaywall = true }
        }) {
            HStack(spacing: 12) {
                Image(systemName: "star.circle.fill")
                    .font(.body)
                    .foregroundColor(.yellow)
                    .frame(width: 32, height: 32)
                    .background(Color.yellow.opacity(0.12))
                    .cornerRadius(8)
                VStack(alignment: .leading, spacing: 1) {
                    Text(premiumRowTitle)
                        .font(.body)
                        .foregroundColor(CalmTheme.textPrimary)
                    Text(premiumRowSubtitle)
                        .font(.caption)
                        .foregroundColor(CalmTheme.textSecondary)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    // [Build 84 — 2026-07-29] Freemium: linhas de trial removidas.
    private var premiumRowTitle: String {
        "Alma Premium"
    }

    /// [2026-08-04] Para o assinante, a linha passa a anunciar o que ele vai
    /// encontrar do outro lado (gestão), não um elogio ("Você é Premium") que
    /// terminava numa tela de venda.
    private var premiumRowSubtitle: String {
        access.isPremium ? "Ativo · ver e gerenciar seu plano" : "Conheça os benefícios"
    }

    // MARK: - Alma Brand Header
    private var almaHeader: some View {
        HStack {
            Spacer()
            VStack(spacing: 6) {
                AlmaLogo(size: 56)
                Text("Alma")
                    .font(.title.bold())
                    .foregroundColor(CalmTheme.textPrimary)
                Text("Mentora de Bem-estar")
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
            }
            Spacer()
        }
        .padding(.top, 24)
    }

    // MARK: - Contexto de saúde para a IA [Build 85 / 2.0]
    // Tudo DESLIGADO por padrão. Sem nenhum toggle ligado, a Alma se comporta
    // exatamente como nas versões anteriores — nada de saúde é enviado.
    @ViewBuilder
    private var healthContextSection: some View {
        VStack(alignment: .leading, spacing: 0) {
            Text("A Alma pode considerar seus dados para te acolher melhor. Os dados brutos nunca saem do seu iPhone — só um resumo curto do dia acompanha a conversa.")
                .font(.caption)
                .foregroundColor(CalmTheme.textSecondary)
                .padding(.horizontal, 16)
                .padding(.top, 12)
                .padding(.bottom, 8)

            ForEach(HealthConsentCategory.allCases.filter { $0.isAvailableNow }) { category in
                healthConsentRow(category)
                if category != HealthConsentCategory.allCases.filter({ $0.isAvailableNow }).last {
                    Divider().padding(.leading, 16)
                }
            }

            Text("Nada disso é usado para publicidade nem para análise de uso, e a Alma não faz diagnóstico — se algo preocupar você, procure um profissional de saúde.")
                .font(.caption2)
                .foregroundColor(CalmTheme.textSecondary)
                .padding(.horizontal, 16)
                .padding(.top, 10)
                .padding(.bottom, 12)
        }
    }

    private func healthConsentRow(_ category: HealthConsentCategory) -> some View {
        Toggle(isOn: Binding(
            get: { healthConsent[category.rawValue] ?? HealthContextConsent.isGranted(category) },
            set: { newValue in
                HealthContextConsent.set(newValue, for: category)
                healthConsent[category.rawValue] = newValue
                if newValue {
                    // Garante a autorização do HealthKit ao ligar movimento/sono
                    Task { _ = await HealthKitManager().requestAuthorization() }
                }
            }
        )) {
            VStack(alignment: .leading, spacing: 2) {
                Text(category.title)
                    .font(.body)
                    .foregroundColor(CalmTheme.textPrimary)
                Text(category.explanation)
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
                    .fixedSize(horizontal: false, vertical: true)
            }
        }
        .tint(CalmTheme.primary)
        .padding(.horizontal, 16)
        .padding(.vertical, 10)
    }

    // MARK: - User Section
    private var userSection: some View {
        VStack(spacing: 6) {
            Text(displayName)
                .font(.headline.bold())
                .foregroundColor(CalmTheme.textPrimary)
            if let email = Auth.auth().currentUser?.email, !email.isEmpty {
                Text(email)
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
            } else {
                Text("Conta anônima")
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
            }
        }
    }

    // MARK: - Settings Section Container
    private func settingsSection<Content: View>(title: String, @ViewBuilder content: () -> Content) -> some View {
        VStack(alignment: .leading, spacing: 6) {
            Text(title.uppercased())
                .font(.caption.bold())
                .foregroundColor(CalmTheme.textSecondary)
                .padding(.horizontal, 20)
            VStack(spacing: 0) {
                content()
            }
            .background(CalmTheme.surface)
            .cornerRadius(CalmTheme.rMedium)
            .padding(.horizontal, 20)
        }
    }

    // MARK: - Notifications Row
    private var notificationsRow: some View {
        Button(action: handleNotificationsTap) {
            HStack(spacing: 12) {
                Image(systemName: "bell.fill")
                    .font(.body)
                    .foregroundColor(.red)
                    .frame(width: 32, height: 32)
                    .background(Color.red.opacity(0.12))
                    .cornerRadius(8)
                VStack(alignment: .leading, spacing: 1) {
                    Text("Notificações")
                        .font(.body)
                        .foregroundColor(CalmTheme.textPrimary)
                    Text(notifStatusLabel)
                        .font(.caption)
                        .foregroundColor(notifStatusColor)
                }
                Spacer()
                Image(systemName: "chevron.right")
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    private var notifStatusLabel: String {
        switch notifStatus {
        case .authorized: return "Ativadas"
        case .denied: return "Bloqueadas — toca para configurar"
        default: return "Toque para ativar"
        }
    }

    private var notifStatusColor: Color {
        switch notifStatus {
        case .authorized: return .green
        case .denied: return .red
        default: return CalmTheme.textSecondary
        }
    }

    private func handleNotificationsTap() {
        switch notifStatus {
        case .authorized:
            if let url = URL(string: UIApplication.openSettingsURLString) {
                UIApplication.shared.open(url)
            }
        case .denied:
            showNotifDeniedAlert = true
        default:
            UNUserNotificationCenter.current().requestAuthorization(options: [.alert, .sound, .badge]) { granted, _ in
                Task { @MainActor in
                    notifStatus = granted ? .authorized : .denied
                }
                // [2026-08-03 — A1] Pedir permissão e não agendar nada era o
                // estado anterior: o app de meditação nunca lembrava de meditar.
                if granted {
                    Task { await LembretesDaAlma.ligar() }
                }
            }
        }
    }

    private func checkNotificationStatus() async {
        let settings = await UNUserNotificationCenter.current().notificationSettings()
        notifStatus = settings.authorizationStatus
    }

    // MARK: - Notificações por tipo (feed + Áudio do dia)
    //
    // Build 77 criou o opt-out do feed (`notifyNewFeedPost` honra
    // `feedNotificationsEnabled !== false`). O Áudio do dia (2026-08-31) segue
    // a MESMA semântica com campo próprio: `dailyAudioNotificationsEnabled`,
    // lido pelo agendador `audioDoDiaNotificacao` (codebase `audio`) — campo
    // ausente = ligado; só `false` desliga. Botões independentes por decisão
    // do Assis. Estado lido do servidor e escrita que reverte ao falhar — ver
    // o comentário nos `@State` lá em cima.

    private var feedNotificationsRow: some View {
        notifPrefRow(
            icon: "sparkles",
            color: .purple,
            title: "Avisar sobre novas publicações",
            subtitle: "Receba uma notificação quando aparecer algo novo no Feed",
            ligado: avisoDeFeed,
            gravando: gravandoAvisoDeFeed,
            aoMudar: mudarAvisoDeFeed(para:)
        )
    }

    private var dailyAudioNotificationsRow: some View {
        notifPrefRow(
            icon: "sunrise.fill",
            color: .orange,
            title: "Avisar sobre o Áudio do dia",
            subtitle: "Um aviso às 6h da manhã, no seu horário, quando houver áudio novo",
            ligado: avisoDoAudio,
            gravando: gravandoAvisoDoAudio,
            aoMudar: mudarAvisoDoAudio(para:)
        )
    }

    private func notifPrefRow(
        icon: String,
        color: Color,
        title: String,
        subtitle: String,
        ligado: Bool,
        gravando: Bool,
        aoMudar: @escaping (Bool) -> Void
    ) -> some View {
        HStack(spacing: 12) {
            Image(systemName: icon)
                .font(.body)
                .foregroundColor(color)
                .frame(width: 32, height: 32)
                .background(color.opacity(0.12))
                .cornerRadius(8)
            VStack(alignment: .leading, spacing: 1) {
                Text(title)
                    .font(.body)
                    .foregroundColor(CalmTheme.textPrimary)
                Text(subtitle)
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
                    .lineLimit(2)
            }
            Spacer()
            // Binding explícito: o `set` só dispara por interação, nunca
            // quando a carga do servidor preenche o @State — o `.onChange`
            // antigo gravava de volta o próprio valor que acabava de ler.
            Toggle("", isOn: Binding(get: { ligado }, set: aoMudar))
                .labelsHidden()
                .tint(CalmTheme.primary)
                .disabled(gravando)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var prefsCarregandoRow: some View {
        HStack(spacing: 8) {
            ProgressView()
            Text("Confirmando com o servidor…")
                .font(.caption)
                .foregroundColor(CalmTheme.textSecondary)
            Spacer()
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var prefsErroRow: some View {
        VStack(alignment: .leading, spacing: 4) {
            Text("Não deu para confirmar suas preferências agora.")
                .font(.caption)
                .foregroundColor(.red)
            Button("Tentar de novo") { tentativaDePrefs += 1 }
                .font(.caption.bold())
                .foregroundColor(CalmTheme.primary)
        }
        .frame(maxWidth: .infinity, alignment: .leading)
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    private var prefsErroDeGravacaoRow: some View {
        Text("Não foi possível salvar — o botão voltou ao estado anterior.")
            .font(.caption)
            .foregroundColor(.red)
            .frame(maxWidth: .infinity, alignment: .leading)
            .padding(.horizontal, 16)
            .padding(.bottom, 10)
    }

    private func carregarPrefsDoServidor() async {
        estadoDasPrefs = .carregando
        do {
            let prefs = try await NotificationPrefs.carregarDoServidor()
            avisoDeFeed = prefs.avisoDeFeed
            avisoDoAudio = prefs.avisoDoAudioDoDia
            estadoDasPrefs = .pronto
        } catch {
            // Sem rede (ou sem sessão) a UI diz "não deu para confirmar" em
            // vez de exibir um estado que pode ser mentira.
            estadoDasPrefs = .erro
        }
    }

    private func mudarAvisoDeFeed(para novo: Bool) {
        let anterior = avisoDeFeed
        avisoDeFeed = novo
        gravandoAvisoDeFeed = true
        erroAoGravarPref = false
        Task {
            do {
                try await NotificationPrefs.gravarAvisoDeFeed(novo)
            } catch {
                avisoDeFeed = anterior // reverte: a tela não mente
                erroAoGravarPref = true
            }
            gravandoAvisoDeFeed = false
        }
    }

    private func mudarAvisoDoAudio(para novo: Bool) {
        let anterior = avisoDoAudio
        avisoDoAudio = novo
        gravandoAvisoDoAudio = true
        erroAoGravarPref = false
        Task {
            do {
                try await NotificationPrefs.gravarAvisoDoAudioDoDia(novo)
            } catch {
                avisoDoAudio = anterior // reverte: a tela não mente
                erroAoGravarPref = true
            }
            gravandoAvisoDoAudio = false
        }
    }

    // MARK: - Dark Mode Row
    private var darkModeRow: some View {
        HStack(spacing: 12) {
            Image(systemName: "moon.fill")
                .font(.body)
                .foregroundColor(.indigo)
                .frame(width: 32, height: 32)
                .background(Color.indigo.opacity(0.12))
                .cornerRadius(8)
            Text("Modo escuro")
                .font(.body)
                .foregroundColor(CalmTheme.textPrimary)
            Spacer()
            Toggle("", isOn: Binding(
                // Com o modo em `.sistema` o toggle mostra o que está na tela,
                // não um `false` que mentiria para quem está vendo escuro.
                get: { aparencia.modo == .escuro
                       || (aparencia.modo == .sistema && esquemaAtual == .dark) },
                set: { aparencia.modo = $0 ? .escuro : .claro }
            ))
                .labelsHidden()
                .tint(CalmTheme.primary)
        }
        .padding(.horizontal, 16)
        .padding(.vertical, 12)
    }

    // MARK: - Generic Settings Row
    private func settingsRow(icon: String, color: Color, title: String, showChevron: Bool, action: @escaping () -> Void) -> some View {
        Button(action: action) {
            HStack(spacing: 12) {
                Image(systemName: icon)
                    .font(.body)
                    .foregroundColor(color)
                    .frame(width: 32, height: 32)
                    .background(color.opacity(0.12))
                    .cornerRadius(8)
                Text(title)
                    .font(.body)
                    .foregroundColor(title == "Sair da conta" ? .red : CalmTheme.textPrimary)
                Spacer()
                if showChevron {
                    Image(systemName: "chevron.right")
                        .font(.caption)
                        .foregroundColor(CalmTheme.textSecondary)
                }
            }
            .padding(.horizontal, 16)
            .padding(.vertical, 12)
        }
    }

    // MARK: - Computed Properties
    private var displayName: String {
        Auth.auth().currentUser?.displayName ?? "Usuário"
    }

}

// MARK: - ProfileStat
struct ProfileStat: View {
    let value: String
    let label: String
    let icon: String
    let color: Color

    var body: some View {
        VStack(spacing: 8) {
            Image(systemName: icon)
                .font(.title2)
                .foregroundColor(color)
            Text(value)
                .font(.title2.bold())
                .foregroundColor(CalmTheme.textPrimary)
            Text(label)
                .font(.caption)
                .foregroundColor(CalmTheme.textSecondary)
        }
        .frame(maxWidth: .infinity)
        .padding(16)
        .background(CalmTheme.surface)
        .cornerRadius(CalmTheme.rMedium)
        .shadow(color: CalmTheme.primary.opacity(0.06), radius: 6, x: 0, y: 3)
    }
}

// MARK: - AboutView
struct AboutView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 24) {

                    VStack(spacing: 12) {
                        AlmaLogo(size: 80)
                        Text("Alma")
                            .font(.largeTitle.bold())
                            .foregroundColor(CalmTheme.textPrimary)
                        Text("Versão \(AppInfo.version)")
                            .font(.caption)
                            .foregroundColor(CalmTheme.textSecondary)
                    }
                    .padding(.top, 20)

                    aboutCard(icon: "heart.fill", color: .pink, title: "Nossa Missão",
                        body: "A Alma nasceu para ser sua companheira de bem-estar emocional. Acreditamos que cuidar da mente é tão importante quanto cuidar do corpo — e que todos merecem acesso a uma mentora empática, disponível a qualquer hora.\n\nNossa missão é democratizar o apoio emocional e tornar o mindfulness acessível a todos.")

                    aboutCard(icon: "brain.head.profile", color: CalmTheme.primary, title: "Como Funciona",
                        // [2026-08-04 — A15] Dizia "seus dados de saúde… nunca
                        // saem do seu dispositivo". Era falso desde que o
                        // contexto de saúde entrou no chat: o dado BRUTO fica,
                        // mas um resumo curto do dia acompanha a conversa. A
                        // frase certa é a que já estava em "O que a Alma pode
                        // ver" — agora as duas dizem a mesma coisa.
                        body: "A Alma usa inteligência artificial para ouvi-la sem julgamentos. As sessões de chat são processadas de forma segura.\n\nSeus dados de saúde são lidos diretamente do Apple Health e ficam no aparelho: o que pode acompanhar a conversa é um resumo curto do seu dia (por exemplo, \"6h30 de sono, 7.432 passos\") — e só das categorias que você autorizar em \"O que a Alma pode ver\". Nada é enviado com tudo desligado.\n\nAs meditações guiadas e os sons são criados para apoiar momentos de pausa e descanso.")

                    aboutCard(icon: "cpu", color: .orange, title: "Tecnologia",
                        body: "Construída com SwiftUI para uma experiência nativa no iOS e no Smartwatch. Integrada com HealthKit para dados de saúde em tempo real. A IA conversacional é alimentada por modelos de linguagem de última geração.\n\nTodos os dados sensíveis são criptografados e sua privacidade é nossa prioridade.")

                    aboutCard(icon: "person.2.fill", color: .green, title: "Feito com ♡",
                        body: "A Alma é desenvolvida com dedicação, por uma equipe que acredita que a tecnologia pode fazer o bem. Cada funcionalidade é pensada para genuinamente melhorar o seu bem-estar.")

                    Text("© 2026 Alma App. Todos os direitos reservados.")
                        .font(.caption)
                        .foregroundColor(CalmTheme.textSecondary)
                        .padding(.bottom, 32)
                }
                .padding(.horizontal, 20)
            }
            .background(CalmTheme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Sobre a Alma")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fechar") { dismiss() }.foregroundColor(CalmTheme.primary)
                }
            }
        }
    }

    private func aboutCard(icon: String, color: Color, title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.body).foregroundColor(color)
                    .frame(width: 30, height: 30).background(color.opacity(0.12)).cornerRadius(8)
                Text(title).font(.headline.bold()).foregroundColor(CalmTheme.textPrimary)
            }
            Text(body).font(.subheadline).foregroundColor(CalmTheme.textSecondary)
                .lineSpacing(5).fixedSize(horizontal: false, vertical: true)
        }
        .padding(16).background(CalmTheme.surface).cornerRadius(CalmTheme.rMedium)
    }
}

// MARK: - PrivacyView
struct PrivacyView: View {
    @Environment(\.dismiss) private var dismiss

    var body: some View {
        NavigationView {
            ScrollView(showsIndicators: false) {
                VStack(spacing: 20) {

                    VStack(spacing: 10) {
                        Image(systemName: "lock.shield.fill")
                            .font(.system(size: 52))
                            .foregroundColor(CalmTheme.primary)
                        Text("Sua privacidade\né sagrada para nós")
                            .font(.title2.bold())
                            .foregroundColor(CalmTheme.textPrimary)
                            .multilineTextAlignment(.center)
                    }
                    .padding(.top, 20)

                    privacyCard(icon: "lock.fill", color: .green, title: "Dados de Saúde",
                        body: "Seus dados do Apple Health (frequência cardíaca, sono, passos, variabilidade) são lidos diretamente no seu dispositivo e NUNCA saem do seu dispositivo. São usados exclusivamente para personalizar sua experiência dentro do app.")

                    privacyCard(icon: "bubble.left.and.bubble.right.fill", color: CalmTheme.primary, title: "Conversas com a Alma",
                        body: "As mensagens são processadas por sistemas de IA (OpenAI) sob acordo de confidencialidade. Não compartilhamos conteúdo com outros terceiros nem para publicidade. Você pode excluir o histórico a qualquer momento.")

                    privacyCard(icon: "eye.slash.fill", color: .orange, title: "Sem Publicidade",
                        body: "A Alma não contém publicidade. Não vendemos seus dados a anunciantes. Nosso modelo de negócio baseia-se apenas nas assinaturas — o que significa que nossos interesses estão sempre alinhados com os seus.")

                    privacyCard(icon: "icloud.and.arrow.down", color: .blue, title: "Armazenamento e Segurança",
                        // [2026-08-04 — A15] "Dados biométricos" era ambíguo:
                        // dava para ler como as medidas do corpo. Aqui sempre
                        // se falou de Face ID / Touch ID — agora está escrito.
                        body: "Os dados da conta são armazenados criptografados. Usamos Firebase Authentication com conexões seguras. Face ID e Touch ID são processados pelo próprio iOS e nunca chegam ao app nem a nós.")

                    privacyCard(icon: "hand.raised.fill", color: .red, title: "Seus Direitos (Proteção de Dados)",
                        body: "Você tem direito a acessar, corrigir ou excluir todos os dados pessoais que temos sobre você. Para exercer esses direitos, entre em contato em privacidade@almaapp.pt. Responderemos em até 30 dias úteis, conforme a LGPD e o RGPD.")

                    VStack(spacing: 4) {
                        Text("Política de Privacidade completa em")
                            .font(.caption).foregroundColor(CalmTheme.textSecondary)
                        // [2026-11-27] Era o texto "almaapp.pt/privacidade", sem
                        // link e num endereço diferente do que o resto do app
                        // abre. Agora é o mesmo link da assinatura e do tour.
                        Link("almaappoficial.com/privacy",
                             destination: TourDeBoasVindas.urlDaPrivacidade)
                            .font(.caption.bold()).foregroundColor(CalmTheme.primary)
                    }
                    .padding(.bottom, 32)
                }
                .padding(.horizontal, 20)
            }
            .background(CalmTheme.backgroundGradient.ignoresSafeArea())
            .navigationTitle("Privacidade")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .navigationBarTrailing) {
                    Button("Fechar") { dismiss() }.foregroundColor(CalmTheme.primary)
                }
            }
        }
    }

    private func privacyCard(icon: String, color: Color, title: String, body: String) -> some View {
        VStack(alignment: .leading, spacing: 10) {
            HStack(spacing: 10) {
                Image(systemName: icon).font(.body).foregroundColor(color)
                    .frame(width: 30, height: 30).background(color.opacity(0.12)).cornerRadius(8)
                Text(title).font(.subheadline.bold()).foregroundColor(CalmTheme.textPrimary)
            }
            Text(body).font(.caption).foregroundColor(CalmTheme.textSecondary)
                .lineSpacing(4).fixedSize(horizontal: false, vertical: true)
        }
        .padding(14).background(CalmTheme.surface).cornerRadius(CalmTheme.rMedium)
    }
}


// MARK: - NotificationPrefs (preferências de aviso em users/{uid})
//
// [Áudio do dia 2026-08-31] Espelho do NotificationPrefsRepository.kt do
// Android — mesmos campos, mesma semântica, mesmas duas lições:
//
//   1. Toda escrita LANÇA. Não existe `try?` de conveniência aqui, de
//      propósito: quem chama reverte o switch e mostra o motivo. O `try?`
//      antigo (ProfileView:398 histórico) deixava a tela dizer "desligado"
//      com o servidor ainda enviando.
//   2. A leitura é `.server` ESTRITA — sem fallback silencioso de cache.
//      Sem rede, a UI diz "não deu para confirmar" em vez de exibir um
//      padrão local que pode ser mentira.
//
// Semântica IGUAL à do servidor (`notifyNewFeedPost` e o agendador
// `audioDoDiaNotificacao` do codebase `audio`): campo AUSENTE = ligado; só
// `false` desliga. Ver `decidirLigado` — é a função pura que os testes
// exercitam por mutação.
enum NotificationPrefs {

    static let campoFeed = "feedNotificationsEnabled"
    static let campoAudioDoDia = "dailyAudioNotificationsEnabled"

    struct Prefs {
        let avisoDeFeed: Bool
        let avisoDoAudioDoDia: Bool
    }

    private enum Falha: Error { case semSessao }

    /// Lê o estado REAL no servidor. Falhou? Lança — a UI decide o que dizer.
    /// "Ausente = ligado" é a `PrefsDeNotificacaoRegras.ligado` — função PURA
    /// em `AudioDoDiaRegras.swift`, exercitada por mutação no harness.
    static func carregarDoServidor() async throws -> Prefs {
        guard let uid = Auth.auth().currentUser?.uid else { throw Falha.semSessao }
        let snap = try await Firestore.firestore()
            .collection("users").document(uid)
            .getDocument(source: .server)
        let dados = snap.data() ?? [:]
        return Prefs(
            avisoDeFeed: PrefsDeNotificacaoRegras.ligado(dados[campoFeed] as? Bool),
            avisoDoAudioDoDia: PrefsDeNotificacaoRegras.ligado(dados[campoAudioDoDia] as? Bool)
        )
    }

    static func gravarAvisoDeFeed(_ ligado: Bool) async throws {
        try await gravar(campo: campoFeed, ligado: ligado)
    }

    static func gravarAvisoDoAudioDoDia(_ ligado: Bool) async throws {
        try await gravar(campo: campoAudioDoDia, ligado: ligado)
    }

    private static func gravar(campo: String, ligado: Bool) async throws {
        guard let uid = Auth.auth().currentUser?.uid else { throw Falha.semSessao }
        try await Firestore.firestore()
            .collection("users").document(uid)
            .setData([campo: ligado], merge: true) // sem try?: o erro sobe até o switch
    }
}

// MARK: - App Version (dinâmico — corrige rodapé hardcoded "v1.0.0", 2026-07-14)
enum AppInfo {
    /// Ex.: "1.0.4 (81)" — lê do Info.plist do bundle; nunca mais desatualiza em release.
    static var version: String {
        let v = Bundle.main.object(forInfoDictionaryKey: "CFBundleShortVersionString") as? String ?? "?"
        let b = Bundle.main.object(forInfoDictionaryKey: "CFBundleVersion") as? String ?? "?"
        return "\(v) (\(b))"
    }
}
