import SwiftUI
import FirebaseAuth
import FirebaseFirestore
import UserNotifications
import AVFoundation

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
    // [2026-11-27] Áudio do dia pelo telefone (só administradores).
    @State private var ehAdministrador = false
    @State private var mostrarAdminDoAudio = false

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
                    // [2026-11-27] Ferramenta do Assis: gravar e agendar o
                    // Áudio do dia pelo telefone. Só aparece para conta
                    // administradora — e o servidor recusa qualquer outra,
                    // então esconder a linha é cortesia, não segurança.
                    if ehAdministrador {
                        Divider().padding(.leading, 52)
                        settingsRow(icon: "mic.fill", color: CalmTheme.primaryLight,
                                    title: "Áudio do dia (admin)", showChevron: true) {
                            mostrarAdminDoAudio = true
                        }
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
                    settingsRow(icon: "info.circle.fill", color: CalmTheme.primaryLight, title: "Sobre a Alma", showChevron: true) {
                        showAboutSheet = true
                    }
                    Divider().padding(.leading, 52)
                    settingsRow(icon: "lock.shield.fill", color: CalmTheme.primaryLight, title: "Privacidade", showChevron: true) {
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
        .task { ehAdministrador = await AudioDoDiaAdminAPI.contaEhAdministradora() }
        .sheet(isPresented: $mostrarAdminDoAudio) { AudioDoDiaAdminView() }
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
                    .foregroundColor(CalmTheme.accent)
                    .frame(width: 32, height: 32)
                    .background(CalmTheme.accent.opacity(0.12))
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
            .vidroAlma(raio: CalmTheme.rMedium)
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
            color: CalmTheme.primaryLight,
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
            color: CalmTheme.primaryLight,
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
                .foregroundColor(CalmTheme.primaryLight)
                .frame(width: 32, height: 32)
                .background(CalmTheme.primaryLight.opacity(0.12))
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
        .vidroAlma(raio: CalmTheme.rMedium)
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

                    aboutCard(icon: "heart.fill", color: CalmTheme.primaryLight, title: "Nossa Missão",
                        body: "A Alma nasceu para ser sua companheira de bem-estar emocional. Acreditamos que cuidar da mente é tão importante quanto cuidar do corpo — e que todos merecem acesso a uma mentora empática, disponível a qualquer hora.\n\nNossa missão é democratizar o apoio emocional e tornar o mindfulness acessível a todos.")

                    aboutCard(icon: "brain.head.profile", color: CalmTheme.primary, title: "Como Funciona",
                        // [2026-08-04 — A15] Dizia "seus dados de saúde… nunca
                        // saem do seu dispositivo". Era falso desde que o
                        // contexto de saúde entrou no chat: o dado BRUTO fica,
                        // mas um resumo curto do dia acompanha a conversa. A
                        // frase certa é a que já estava em "O que a Alma pode
                        // ver" — agora as duas dizem a mesma coisa.
                        body: "A Alma usa inteligência artificial para ouvi-la sem julgamentos. As sessões de chat são processadas de forma segura.\n\nSeus dados de saúde são lidos diretamente do Apple Health e ficam no aparelho: o que pode acompanhar a conversa é um resumo curto do seu dia (por exemplo, \"6h30 de sono, 7.432 passos\") — e só das categorias que você autorizar em \"O que a Alma pode ver\". Nada é enviado com tudo desligado.\n\nAs meditações guiadas e os sons são criados para apoiar momentos de pausa e descanso.")

                    aboutCard(icon: "cpu", color: CalmTheme.primaryLight, title: "Tecnologia",
                        body: "Construída com SwiftUI para uma experiência nativa no iOS e no Smartwatch. Integrada com HealthKit para dados de saúde em tempo real. A IA conversacional é alimentada por modelos de linguagem de última geração.\n\nTodos os dados sensíveis são criptografados e sua privacidade é nossa prioridade.")

                    aboutCard(icon: "person.2.fill", color: CalmTheme.primaryLight, title: "Feito com ♡",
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
        .padding(16).vidroAlma(raio: CalmTheme.rMedium)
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

                    privacyCard(icon: "lock.fill", color: CalmTheme.primaryLight, title: "Dados de Saúde",
                        body: "Seus dados do Apple Health (frequência cardíaca, sono, passos, variabilidade) são lidos diretamente no seu dispositivo e NUNCA saem do seu dispositivo. São usados exclusivamente para personalizar sua experiência dentro do app.")

                    privacyCard(icon: "bubble.left.and.bubble.right.fill", color: CalmTheme.primary, title: "Conversas com a Alma",
                        body: "As mensagens são processadas por sistemas de IA (OpenAI) sob acordo de confidencialidade. Não compartilhamos conteúdo com outros terceiros nem para publicidade. Você pode excluir o histórico a qualquer momento.")

                    privacyCard(icon: "eye.slash.fill", color: CalmTheme.primaryLight, title: "Sem Publicidade",
                        body: "A Alma não contém publicidade. Não vendemos seus dados a anunciantes. Nosso modelo de negócio baseia-se apenas nas assinaturas — o que significa que nossos interesses estão sempre alinhados com os seus.")

                    privacyCard(icon: "icloud.and.arrow.down", color: CalmTheme.primaryLight, title: "Armazenamento e Segurança",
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
        .padding(14).vidroAlma(raio: CalmTheme.rMedium)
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


// MARK: - Áudio do dia pelo telefone (admin) — 27/11/2026
//
// Pedido do Assis: gravar o Áudio do dia no próprio telefone, agendar se
// quiser e ver o que já está na fila. Só para administradores.
//
// Não há servidor novo aqui. Esta tela fala com a função `audioDoDiaAdmin`,
// que já está em produção e é a mesma que a página web de admin usa:
//   GET  /estado       — o áudio que está no ar
//   GET  /fila         — os agendados
//   POST /enfileirar   — agenda um áudio para um dia
//   POST /publicar     — troca o que está no ar agora
// Quem decide se a conta pode é o SERVIDOR (`users/{uid}.isAdmin`). O app só
// esconde a porta de quem não é.
//
// Mora neste arquivo porque arquivo Swift novo exige entrada manual no
// project.pbxproj.

enum AudioDoDiaAdminAPI {
    static let base = URL(string:
        "https://southamerica-east1-alma-app-7dae6.cloudfunctions.net/audioDoDiaAdmin")!

    struct ItemDaFila: Identifiable, Equatable {
        let dia: String
        let titulo: String
        let estado: String
        let duracaoSeg: Double?
        var id: String { dia }
    }

    struct Erro: LocalizedError {
        let status: Int
        let mensagem: String
        var errorDescription: String? { mensagem }
        /// 409 = já existe áudio naquele dia; dá para reenviar substituindo.
        var ehConflito: Bool { status == 409 }
    }

    static func contaEhAdministradora() async -> Bool {
        guard let uid = Auth.auth().currentUser?.uid else { return false }
        let snap = try? await Firestore.firestore().collection("users").document(uid).getDocument()
        return (snap?.data()?["isAdmin"] as? Bool) == true
    }

    private static func pedido(_ rota: String, metodo: String) async throws -> URLRequest {
        guard let user = Auth.auth().currentUser else {
            throw Erro(status: 401, mensagem: "Entre na sua conta para continuar.")
        }
        let token = try await user.getIDToken()
        var req = URLRequest(url: base.appendingPathComponent(rota))
        req.httpMethod = metodo
        req.setValue("Bearer \(token)", forHTTPHeaderField: "Authorization")
        req.timeoutInterval = 120
        return req
    }

    private static func executar(_ req: URLRequest) async throws -> [String: Any] {
        let (dados, resposta) = try await URLSession.shared.data(for: req)
        let status = (resposta as? HTTPURLResponse)?.statusCode ?? 0
        let json = (try? JSONSerialization.jsonObject(with: dados)) as? [String: Any] ?? [:]
        guard (200..<300).contains(status) else {
            throw Erro(status: status,
                       mensagem: (json["erro"] as? String) ?? "O servidor respondeu \(status).")
        }
        return json
    }

    /// Título e dia do áudio que está no ar (`nil` se não houver).
    static func noAr() async throws -> (titulo: String, dia: String?)? {
        let json = try await executar(try await pedido("estado", metodo: "GET"))
        guard let atual = json["atual"] as? [String: Any] else { return nil }
        return ((atual["titulo"] as? String) ?? "(sem título)", atual["publicarEmDia"] as? String)
    }

    static func fila() async throws -> [ItemDaFila] {
        let json = try await executar(try await pedido("fila", metodo: "GET"))
        let itens = json["fila"] as? [[String: Any]] ?? []
        return itens.compactMap { x in
            guard let dia = x["dia"] as? String else { return nil }
            return ItemDaFila(dia: dia,
                              titulo: (x["titulo"] as? String) ?? "(sem título)",
                              estado: (x["estado"] as? String) ?? "",
                              duracaoSeg: (x["duracaoSeg"] as? NSNumber)?.doubleValue)
        }
    }

    /// Envia a gravação. `agora == true` troca o que está no ar; senão agenda
    /// para `dia`. `substituir` só vale para a fila.
    static func enviar(arquivo: URL, titulo: String, subtitulo: String, dia: String,
                       duracaoSeg: Double, agora: Bool, substituir: Bool) async throws {
        var req = try await pedido(agora ? "publicar" : "enfileirar", metodo: "POST")
        let bytes = try Data(contentsOf: arquivo)
        req.setValue("audio/mp4", forHTTPHeaderField: "Content-Type")
        req.setValue("audio/mp4", forHTTPHeaderField: "x-alma-content-type")
        req.setValue(titulo.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "",
                     forHTTPHeaderField: "x-alma-titulo")
        // [2026-12-10] Linha embaixo de "Áudio do dia". Vazio = só "Áudio do dia".
        req.setValue(subtitulo.addingPercentEncoding(withAllowedCharacters: .alphanumerics) ?? "",
                     forHTTPHeaderField: "x-alma-subtitulo")
        req.setValue(dia, forHTTPHeaderField: "x-alma-publicar-em-dia")
        req.setValue(String(Int(duracaoSeg.rounded())), forHTTPHeaderField: "x-alma-duracao-seg")
        if substituir && !agora { req.setValue("1", forHTTPHeaderField: "x-alma-substituir") }
        req.httpBody = bytes
        _ = try await executar(req)
    }

    /// Primeiro dia livre depois do último agendado; sem fila, amanhã.
    static func primeiroDiaLivre(fila: [ItemDaFila], hoje: Date = Date()) -> Date {
        var cal = Calendar(identifier: .gregorian)
        cal.timeZone = .current
        let amanha = cal.date(byAdding: .day, value: 1, to: cal.startOfDay(for: hoje)) ?? hoje
        let f = DateFormatter()
        f.calendar = cal
        f.locale = Locale(identifier: "en_US_POSIX")
        f.timeZone = cal.timeZone
        f.dateFormat = "yyyy-MM-dd"
        guard let ultimo = fila.map(\.dia).max().flatMap({ f.date(from: $0) }),
              let depois = cal.date(byAdding: .day, value: 1, to: ultimo) else { return amanha }
        return max(depois, amanha)
    }
}

/// Grava em m4a (AAC), o formato que o servidor aceita, e deixa ouvir antes.
@MainActor
final class GravadorDoAudioDoDia: NSObject, ObservableObject, AVAudioPlayerDelegate {
    @Published var gravando = false
    @Published var tocando = false
    @Published var duracao: Double = 0
    @Published var arquivo: URL?
    @Published var erro: String?

    private var gravador: AVAudioRecorder?
    private var tocador: AVAudioPlayer?
    private var relogio: Timer?

    func comecar() async {
        erro = nil
        let permitido: Bool
        if #available(iOS 17.0, *) {
            permitido = await AVAudioApplication.requestRecordPermission()
        } else {
            permitido = await withCheckedContinuation { c in
                AVAudioSession.sharedInstance().requestRecordPermission { c.resume(returning: $0) }
            }
        }
        guard permitido else {
            erro = "O Alma precisa do microfone para gravar. Libere em Ajustes > Alma."
            return
        }
        // Nada tocando por baixo: o microfone gravaria o próprio app.
        AudioManager.shared.stop()
        pararPrevia()
        do {
            let sessao = AVAudioSession.sharedInstance()
            try sessao.setCategory(.playAndRecord, mode: .default, options: [.defaultToSpeaker])
            try sessao.setActive(true)
            let destino = FileManager.default.temporaryDirectory
                .appendingPathComponent("audio_do_dia_\(Int(Date().timeIntervalSince1970)).m4a")
            let g = try AVAudioRecorder(url: destino, settings: [
                AVFormatIDKey: kAudioFormatMPEG4AAC,
                AVSampleRateKey: 44_100,
                AVNumberOfChannelsKey: 1,
                AVEncoderBitRateKey: 96_000,
                AVEncoderAudioQualityKey: AVAudioQuality.high.rawValue,
            ])
            guard g.record() else { throw NSError(domain: "gravador", code: 1) }
            gravador = g
            arquivo = nil
            duracao = 0
            gravando = true
            relogio = Timer.scheduledTimer(withTimeInterval: 0.25, repeats: true) { [weak self] _ in
                Task { @MainActor in self?.duracao = self?.gravador?.currentTime ?? 0 }
            }
        } catch {
            erro = "Não consegui começar a gravar. Tente de novo."
            devolverSessao()
        }
    }

    func parar() {
        guard let g = gravador else { return }
        duracao = g.currentTime
        g.stop()
        arquivo = g.url
        gravador = nil
        gravando = false
        relogio?.invalidate()
        devolverSessao()
    }

    func alternarPrevia() {
        if tocando { pararPrevia(); return }
        guard let arquivo else { return }
        do {
            let t = try AVAudioPlayer(contentsOf: arquivo)
            t.delegate = self
            t.play()
            tocador = t
            tocando = true
        } catch {
            erro = "Não consegui tocar a prévia."
        }
    }

    func pararPrevia() {
        tocador?.stop()
        tocador = nil
        tocando = false
    }

    func descartar() {
        pararPrevia()
        if let arquivo { try? FileManager.default.removeItem(at: arquivo) }
        arquivo = nil
        duracao = 0
    }

    nonisolated func audioPlayerDidFinishPlaying(_ player: AVAudioPlayer, successfully flag: Bool) {
        Task { @MainActor in self.tocando = false }
    }

    /// Mesma lição do ditado (build 89): quem gravou devolve a sessão de áudio
    /// à reprodução, senão o app fica mudo até ser reaberto.
    private func devolverSessao() {
        AudioManager.shared.restaurarSessaoDeReproducao()
    }
}

struct AudioDoDiaAdminView: View {
    @Environment(\.dismiss) private var dismiss
    @StateObject private var gravador = GravadorDoAudioDoDia()

    @State private var fila: [AudioDoDiaAdminAPI.ItemDaFila] = []
    @State private var noAr: (titulo: String, dia: String?)?
    @State private var carregando = true
    @State private var erroDeCarga: String?

    @State private var titulo = ""
    @State private var subtitulo = ""
    @State private var publicarAgora = false
    @State private var dia = Date()
    @State private var enviando = false
    @State private var confirmando = false
    @State private var conflito: String?
    @State private var aviso: String?

    private var diaISO: String {
        publicarAgora ? AudioDoDiaRegras.dataLocalISO() : AudioDoDiaRegras.dataLocalISO(dia)
    }

    private var podeEnviar: Bool {
        gravador.arquivo != nil && !gravador.gravando && !enviando
            && !titulo.trimmingCharacters(in: .whitespacesAndNewlines).isEmpty
    }

    var body: some View {
        NavigationStack {
            Form {
                Section("No ar") {
                    if let noAr {
                        linha(dia: noAr.dia ?? "—", titulo: noAr.titulo, extra: nil)
                    } else {
                        Text(carregando ? "Carregando…" : "Nenhum áudio no ar.")
                            .foregroundColor(.secondary)
                    }
                }

                Section("Fila (\(fila.count))") {
                    if let erroDeCarga {
                        Text(erroDeCarga).foregroundColor(.red).font(.footnote)
                    } else if fila.isEmpty {
                        Text(carregando ? "Carregando…" : "Nenhum áudio agendado.")
                            .foregroundColor(.secondary)
                    }
                    ForEach(fila) { item in
                        linha(dia: item.dia, titulo: item.titulo,
                              extra: item.estado == "na_fila" ? nil : item.estado)
                    }
                }

                Section("Gravar") {
                    HStack {
                        Text(Self.relogio(gravador.duracao))
                            .font(.title2.monospacedDigit())
                        Spacer()
                        if gravador.gravando {
                            Button("Parar") { gravador.parar() }
                                .buttonStyle(.borderedProminent).tint(.red)
                        } else {
                            Button(gravador.arquivo == nil ? "Gravar" : "Regravar") {
                                Task { await gravador.comecar() }
                            }
                            .buttonStyle(.borderedProminent)
                        }
                    }
                    if gravador.arquivo != nil && !gravador.gravando {
                        Button(gravador.tocando ? "Parar prévia" : "Ouvir a gravação") {
                            gravador.alternarPrevia()
                        }
                        Button("Descartar", role: .destructive) { gravador.descartar() }
                    }
                    if let erro = gravador.erro {
                        Text(erro).foregroundColor(.red).font(.footnote)
                    }
                }

                if gravador.arquivo != nil && !gravador.gravando {
                    Section("Enviar") {
                        TextField("Título do áudio", text: $titulo)
                        TextField("Subtítulo (embaixo de “Áudio do dia”)", text: $subtitulo)
                        Toggle("Publicar agora (troca o que está no ar)", isOn: $publicarAgora)
                        if !publicarAgora {
                            DatePicker("Agendar para", selection: $dia, in: Date()...,
                                       displayedComponents: .date)
                                .environment(\.locale, Locale(identifier: "pt_BR"))
                        }
                        Button(enviando ? "Enviando…" : (publicarAgora ? "Publicar agora" : "Agendar")) {
                            confirmando = true
                        }
                        .disabled(!podeEnviar)
                    }
                }

                if let aviso {
                    Section { Text(aviso).font(.footnote) }
                }
            }
            .navigationTitle("Áudio do dia")
            .navigationBarTitleDisplayMode(.inline)
            .toolbar {
                ToolbarItem(placement: .cancellationAction) {
                    Button("Fechar") { dismiss() }
                }
                ToolbarItem(placement: .primaryAction) {
                    Button { Task { await carregar() } } label: {
                        Image(systemName: "arrow.clockwise")
                    }
                }
            }
            .task { await carregar() }
            .onDisappear {
                if gravador.gravando { gravador.parar() }
                gravador.pararPrevia()
            }
            // Publicar chega a todos os usuários. A confirmação mostra
            // exatamente o que vai acontecer antes de qualquer envio.
            .confirmationDialog(
                publicarAgora ? "Publicar agora para todos?" : "Agendar para \(diaISO)?",
                isPresented: $confirmando, titleVisibility: .visible) {
                Button(publicarAgora ? "Publicar agora" : "Agendar") {
                    Task { await enviar(substituir: false) }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text(publicarAgora
                     ? "“\(titulo)” entra no ar agora, no lugar do áudio atual, para todos os usuários."
                     : "“\(titulo)” entra na fila do dia \(diaISO).")
            }
            .alert("Já existe áudio nesse dia",
                   isPresented: Binding(get: { conflito != nil },
                                        set: { if !$0 { conflito = nil } })) {
                Button("Substituir", role: .destructive) {
                    Task { await enviar(substituir: true) }
                }
                Button("Cancelar", role: .cancel) {}
            } message: {
                Text(conflito ?? "")
            }
        }
    }

    private func linha(dia: String, titulo: String, extra: String?) -> some View {
        VStack(alignment: .leading, spacing: 2) {
            Text(titulo).font(.subheadline.weight(.semibold))
            Text(extra.map { "\(dia) · \($0)" } ?? dia)
                .font(.caption).foregroundColor(.secondary)
        }
    }

    private static func relogio(_ segundos: Double) -> String {
        let s = Int(segundos.rounded(.down))
        return String(format: "%02d:%02d", s / 60, s % 60)
    }

    private func carregar() async {
        carregando = true
        erroDeCarga = nil
        do {
            async let a = AudioDoDiaAdminAPI.noAr()
            async let f = AudioDoDiaAdminAPI.fila()
            noAr = try await a
            fila = try await f
            dia = AudioDoDiaAdminAPI.primeiroDiaLivre(fila: fila)
        } catch {
            erroDeCarga = error.localizedDescription
        }
        carregando = false
    }

    private func enviar(substituir: Bool) async {
        guard let arquivo = gravador.arquivo else { return }
        enviando = true
        aviso = nil
        defer { enviando = false }
        let limpo = titulo.trimmingCharacters(in: .whitespacesAndNewlines)
        do {
            try await AudioDoDiaAdminAPI.enviar(arquivo: arquivo, titulo: limpo,
                                                subtitulo: subtitulo.trimmingCharacters(in: .whitespacesAndNewlines),
                                                dia: diaISO,
                                                duracaoSeg: gravador.duracao,
                                                agora: publicarAgora, substituir: substituir)
            aviso = publicarAgora ? "Publicado: “\(limpo)” está no ar."
                                  : "Agendado: “\(limpo)” para \(diaISO)."
            gravador.descartar()
            titulo = ""
            subtitulo = ""
            await carregar()
        } catch let e as AudioDoDiaAdminAPI.Erro where e.ehConflito && !publicarAgora && !substituir {
            conflito = e.mensagem
        } catch {
            aviso = "Não foi enviado: \(error.localizedDescription)"
        }
    }
}
