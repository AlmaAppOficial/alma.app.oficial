import SwiftUI
import FirebaseAuth
import HealthKit

// MARK: - TabVisibilityState
// Singleton para sinalizar visibilidade do mini player a partir de qualquer view.
// Usado para esconder o mini player enquanto ChatView está em tela (não há
// solução robusta via UIResponder.keyboardWillShow dentro de TabView+NavigationStack).
final class TabVisibilityState: ObservableObject {
    static let shared = TabVisibilityState()
    @Published var hideMiniPlayer = false
    private init() {}
}

// StressLevel + HealthKitManager foram movidos para Shared/HealthKitManager.swift

// [2026-08-14] `HealthMetric` removido junto com a `healthSection` da
// Início (pedido do Assis: os números já aparecem no Insights e no Corpo).
// Os quatro usos que existiam viviam todos lá dentro.
//
// Não confundir com `CorpoHealthMetric` (Shared/Corpo/Models.swift:13), que
// é outro tipo, do módulo Corpo, e continua vivo.


// MARK: - MainTabView
struct MainTabView: View {
    @StateObject private var hk = HealthKitManager()
    // [2026-08-31] Decisão do Assis: *"toda vez que abrir o app acho melhor
    // reler tudo, assim como calorias, etc"* — os dados de saúde são relidos
    // sempre que o app VOLTA ao primeiro plano, não só na primeira abertura.
    // A flag distingue "voltou do segundo plano" de "acabou de nascer":
    // na partida fria quem carrega é a `.task` da HomeView, e recarregar aqui
    // também seria a mesma leitura duas vezes na mesma abertura.
    @Environment(\.scenePhase) private var scenePhase
    @State private var passouPeloSegundoPlano = false
    @ObservedObject private var audio = AudioManager.shared
    @ObservedObject private var tabVisibility = TabVisibilityState.shared
    @ObservedObject private var paywallManager = PaywallTriggerManager.shared
    @ObservedObject private var aparencia = AparenciaDoApp.shared
    @ObservedObject private var roteador = RoteadorDeNotificacao.shared
    @ObservedObject private var tour = TourDeBoasVindas.shared   // [2026-11-27] Fase 5

    // Tab tag values — Feed = 1, used as the deep-link target for FCM push
    // notifications carrying action=openFeed (see AppDelegate, Build 77).
    //
    // [2026-08-05] Estes números são espelhados por `AbaDaAlma` em
    // RotaDaNotificacao.swift. A asserção R6 compara os dois: se alguém
    // reordenar as abas aqui e esquecer de lá, a notificação passa a levar para
    // a aba errada — que é pior do que não levar a lugar nenhum.
    private enum Tab: Int {
        case home = 0, feed = 1, praticas = 2, insights = 3, profile = 4
    }

    @State private var selectedTab: Tab = .home

    var body: some View {
        ZStack(alignment: .bottom) {
            TabView(selection: $selectedTab) {
                NavigationStack {
                    HomeView()
                        .environmentObject(hk)
                }
                .tabItem { Label("Início", systemImage: "house.fill") }
                .tag(Tab.home)

                NavigationStack {
                    FeedView()
                }
                .tabItem { Label("Feed", systemImage: "newspaper.fill") }
                .tag(Tab.feed)

                NavigationStack {
                    PraticasView()
                }
                .tabItem { Label("Práticas", systemImage: "sparkles") }
                .tag(Tab.praticas)

                NavigationStack {
                    InsightsView()
                        .environmentObject(hk)
                }
                .tabItem { Label("Insights", systemImage: "chart.bar.fill") }
                .tag(Tab.insights)

                NavigationStack {
                    ProfileView()
                }
                .tabItem { Label("Perfil", systemImage: "person.fill") }
                .tag(Tab.profile)
            }
            .tint(CalmTheme.primary)

            // Persistent mini player — visível em TODAS as abas enquanto há áudio.
            // Excecao: views que escondem o mini player explicitamente via
            // TabVisibilityState (ex: ChatView, para evitar sobreposicao com
            // o TextField). Áudio segue tocando; controles permanecem via
            // Control Center / Lock Screen / Apple Watch.
            if (audio.isPlaying || audio.currentTrackTitle != nil) && !tabVisibility.hideMiniPlayer {
                MiniPlayerBar()
                    .transition(.move(edge: .bottom).combined(with: .opacity))
                    .padding(.bottom, 49) // height of tab bar
            }
        }
        // [2026-11-27] Fase 5 — camada do tour de boas-vindas, por cima de
        // tudo (inclusive da barra de abas, que duas caixas destacam).
        .overlay {
            if let passo = tour.passo {
                CamadaDoTour(passo: passo)
            }
        }
        .animation(.easeInOut(duration: 0.2), value: tour.passo)
        // O tour acontece na Início: é lá que estão quatro dos seis alvos.
        .onChange(of: tour.passo) { passo in
            if passo != nil { selectedTab = .home }
        }
        .task {
            // Espera o pedido da Meta ("Ajude o Alma a crescer") ser
            // respondido — dois avisos sobrepostos na primeira abertura
            // seriam o pior começo. Desiste depois de dois minutos; o tour
            // fica para a próxima abertura.
            for _ in 0..<240 {
                if MetaEventsManager.shared.hasAskedConsent { break }
                try? await Task.sleep(nanoseconds: 500_000_000)
            }
            guard MetaEventsManager.shared.hasAskedConsent else { return }
            try? await Task.sleep(nanoseconds: 800_000_000)
            tour.iniciarSeNuncaViu()
        }
        .animation(.easeInOut(duration: 0.25), value: audio.isPlaying)
        .animation(.easeInOut(duration: 0.25), value: tabVisibility.hideMiniPlayer)
        .preferredColorScheme(aparencia.colorScheme)
        .onReceive(NotificationCenter.default.publisher(for: .openFeedTab)) { _ in
            selectedTab = .feed
        }
        // [2026-08-05] Encaminhamento por toque em notificação.
        //
        // AS DUAS CHAMADAS SÃO OBRIGATÓRIAS E COBREM CASOS DIFERENTES:
        //   • `onAppear`  → APP FECHADO. O delegate já roteou durante o launch,
        //     antes desta view existir. Ela nasce e encontra o destino esperando.
        //   • `onChange`  → APP VIVO (primeiro/segundo plano). Esta view já
        //     existe e o destino chega depois.
        // Apagar qualquer uma das duas quebra metade dos caminhos — e é sempre
        // a metade fria que passa despercebida.
        .onAppear { encaminharNotificacaoPendente() }
        .onChange(of: roteador.pendente) { _ in encaminharNotificacaoPendente() }
        // [2026-08-04 — Watch] Handoff do relógio: o áudio já foi disparado
        // pelo WatchBridge (toca até com o app em background); aqui só levamos
        // a pessoa para a aba de Práticas quando o app está aberto.
        .onReceive(NotificationCenter.default.publisher(for: .playMeditationFromWatch)) { _ in
            selectedTab = .praticas
        }
        // [2026-11-27] Atalhos de meditação da Início: trocam para a aba
        // Práticas; a seção é rolada pela própria PraticasView.
        .onReceive(PedidoDeSecaoDasPraticas.shared.$secao) { secao in
            if secao != nil { selectedTab = .praticas }
        }
        .sheet(isPresented: $paywallManager.shouldShowPaywall, onDismiss: {
            Task { await PaywallTriggerManager.shared.dismissPaywall() }
        }) {
            PremiumWallView()
        }
        // [2026-08-31] RELEITURA DA SAÚDE AO VOLTAR AO PRIMEIRO PLANO.
        //
        // O defeito (prints do Assis, 10:36 do mesmo minuto): Insights com
        // "Sono (ontem) —" e "Sem dados de variabilidade", enquanto o Corpo
        // mostrava 7,0h e HRV 26 ms. Não era permissão — era o `hk` carregado
        // UMA vez na `.task` da HomeView; sono e HRV chegaram do relógio
        // depois, e ninguém relia. Este é o gatilho que faltava; os observers
        // do `iniciarObservadores()` cobrem o dado que muda com o app aberto.
        //
        // Fica AQUI, e não na HomeView/InsightsView, porque a instância é
        // desta view: um gatilho só atualiza TODAS as telas que a leem.
        //
        // • Sem piscar: `loadAll()` não limpa nada antes de buscar — cada
        //   @Published só é reatribuído quando a leitura nova responde.
        // • Sem travar: `Task` assíncrona; a UI não espera.
        // • Sem dupla leitura: o guard exige passagem REAL pelo segundo plano
        //   (`.background`). Partida fria e voltas de folha de permissão /
        //   central de controle (inactive → active) não recarregam.
        //   Forma de UM parâmetro no onChange: alvo de implantação < iOS 17,
        //   mesmo motivo de CorpoModuleView.swift:108.
        .onChange(of: scenePhase) { nova in
            if nova == .background { passouPeloSegundoPlano = true }
            guard nova == .active, passouPeloSegundoPlano else { return }
            passouPeloSegundoPlano = false
            Task { await hk.loadAll() }
        }
    }

    /// Cumpre o que esta tela sabe cumprir e deixa o resto pendente.
    ///
    /// Aba do Alma → resolve aqui e limpa. Chat, Corpo e Livre de Vícios vivem
    /// empilhados na Início: esta view só troca para a aba Início e NÃO limpa o
    /// pendente — a `HomeView` termina o trabalho quando aparecer. É por isso
    /// que o `consumir` recebe um predicado em vez de esvaziar sempre.
    private func encaminharNotificacaoPendente() {
        guard let pendente = roteador.pendente else { return }

        switch pendente {
        case .almaAba(let aba):
            _ = roteador.consumir { if case .almaAba = $0 { return true } else { return false } }
            selectedTab = Tab(rawValue: aba.rawValue) ?? .home
        case .corpoAba, .conversarComAlma, .livreDeVicios:
            selectedTab = .home
        }
    }
}


// MARK: - Tour de boas-vindas (Fase 5 da reforma, 27/11/2026)
//
// Um tour único, na primeira vez que a pessoa chega à Início. Uma caixa por
// vez, o elemento em destaque, o resto escurecido. Quem fala é a Alma, em
// primeira pessoa — os textos são os do Felipe, sem alteração.
//
// Mora neste arquivo (e não num novo) porque arquivo Swift novo exige entrada
// manual no project.pbxproj, e porque é a `MainTabView` quem desenha a camada.

enum PassoDoTour: Int, CaseIterable {
    case boasVindas, audioDoDia, faleComAlma, praticas, insights, corpo
    /// Caixa de autorização — pedido do Felipe: simples, sem lista de
    /// detalhes, com "Saiba mais". Só aparece para quem ainda não autorizou tudo.
    case autorizacao
    case final
}

@MainActor
final class TourDeBoasVindas: ObservableObject {
    static let shared = TourDeBoasVindas()

    static let urlDaPrivacidade = URL(string: "https://almaappoficial.com/privacy")!

    enum DestinoFinal { case conversar, corpo }

    @Published var passo: PassoDoTour?
    /// Onde cada elemento destacado está na tela (coordenadas globais).
    @Published var quadros: [PassoDoTour: CGRect] = [:]
    /// Botão escolhido na caixa final; a Início observa e abre a tela.
    @Published var destinoFinal: DestinoFinal?

    /// "Tour visto" por usuário: a chave leva o uid. Trocar de conta no mesmo
    /// aparelho mostra o tour para a conta nova.
    private var chave: String {
        "alma_tour_visto_\(Auth.auth().currentUser?.uid ?? "sem_conta")"
    }

    var visto: Bool { UserDefaults.standard.bool(forKey: chave) }

    func iniciarSeNuncaViu() {
        #if DEBUG
        // Conferência visual: `-passoDoTour 4` abre o tour já na caixa 4
        // (mesma convenção de `-semLogin`, `-soVisual` etc.). Não marca visto.
        // (`integer(forKey:)` porque argumento de lançamento chega como texto.)
        if UserDefaults.standard.object(forKey: "passoDoTour") != nil,
           let direto = PassoDoTour(rawValue: UserDefaults.standard.integer(forKey: "passoDoTour")) {
            passo = direto
            return
        }
        #endif
        guard !visto, passo == nil else { return }
        passo = .boasVindas
    }

    /// "Rever o tour", nas preferências do Perfil.
    func rever() { passo = .boasVindas }

    func avancar() {
        guard let atual = passo else { return }
        var proximo = PassoDoTour(rawValue: atual.rawValue + 1)
        // Quem já autorizou tudo não é perguntado de novo.
        if proximo == .autorizacao && HealthContextConsent.tudoAutorizado {
            proximo = .final
        }
        if let proximo { passo = proximo } else { encerrar() }
    }

    /// "Agora não" e o fim do tour: os dois contam como visto.
    func encerrar() {
        UserDefaults.standard.set(true, forKey: chave)
        passo = nil
    }

    func responderAutorizacao(_ autorizou: Bool) {
        HealthContextConsent.registrarDecisaoGeral(autorizou: autorizou)
        passo = .final
    }

    func escolher(_ destino: DestinoFinal?) {
        encerrar()
        destinoFinal = destino
    }
}

/// Marca um elemento da Início como alvo de uma caixa do tour.
private struct QuadroDoTourKey: PreferenceKey {
    static var defaultValue: CGRect = .zero
    static func reduce(value: inout CGRect, nextValue: () -> CGRect) { value = nextValue() }
}

extension View {
    func quadroDoTour(_ passo: PassoDoTour) -> some View {
        background(GeometryReader { g in
            Color.clear.preference(key: QuadroDoTourKey.self, value: g.frame(in: .global))
        })
        .onPreferenceChange(QuadroDoTourKey.self) { quadro in
            Task { @MainActor in TourDeBoasVindas.shared.quadros[passo] = quadro }
        }
    }
}

/// [2026-11-27] O Felipe achou as caixas "bem modestas" e pediu algo mais
/// moderno, com transparência "como o liquid glass do iPhone, uns 50%".
///
/// iOS 26: o vidro do próprio sistema (`glassEffect`), tingido com a cor de
/// superfície a 50% para o texto continuar legível sobre o fundo escurecido.
/// Antes do iOS 26 não existe Liquid Glass: fica o material translúcido do
/// sistema, com a mesma tinta a 50% e um contorno claro.
private struct VidroDoTour: ViewModifier {
    func body(content: Content) -> some View {
        let forma = RoundedRectangle(cornerRadius: 28, style: .continuous)
        if #available(iOS 26.0, *) {
            content
                .glassEffect(.regular.tint(CalmTheme.surface.opacity(0.5)), in: forma)
                .shadow(color: .black.opacity(0.28), radius: 24, x: 0, y: 10)
        } else {
            content
                .background(CalmTheme.surface.opacity(0.5), in: forma)
                .background(.ultraThinMaterial, in: forma)
                .overlay(forma.stroke(Color.white.opacity(0.45), lineWidth: 1))
                .shadow(color: .black.opacity(0.28), radius: 24, x: 0, y: 10)
        }
    }
}

struct CamadaDoTour: View {
    @ObservedObject var tour = TourDeBoasVindas.shared
    let passo: PassoDoTour
    @Environment(\.horizontalSizeClass) private var classeHorizontal
    @Environment(\.openURL) private var abrirURL

    var body: some View {
        GeometryReader { geo in
            let tela = geo.frame(in: .global)
            // A margem inferior vem da janela: dentro de um `ignoresSafeArea`
            // o `geo.safeAreaInsets` é zero, e o destaque das abas caía abaixo
            // da barra (visto na captura do simulador).
            let alvo = quadro(na: tela, fundoSeguro: Self.margemInferiorDaJanela)
            ZStack {
                // Escurece tudo, menos o alvo. Também segura os toques: durante
                // o tour só os botões da caixa respondem.
                Path { p in
                    p.addRect(CGRect(origin: .zero, size: tela.size))
                    if let alvo {
                        p.addRoundedRect(in: alvo.insetBy(dx: -6, dy: -6),
                                         cornerSize: CGSize(width: 16, height: 16))
                    }
                }
                .fill(Color.black.opacity(0.62), style: FillStyle(eoFill: true))
                .contentShape(Rectangle())
                .onTapGesture { }

                if let alvo {
                    RoundedRectangle(cornerRadius: 16)
                        .stroke(Color.white.opacity(0.9), lineWidth: 2)
                        .frame(width: alvo.width + 12, height: alvo.height + 12)
                        .position(x: alvo.midX, y: alvo.midY)
                        .allowsHitTesting(false)
                }

                caixa
                    .frame(maxWidth: 420)
                    .padding(.horizontal, 20)
                    .frame(maxWidth: .infinity, maxHeight: .infinity,
                           alignment: alinhamento(alvo, altura: tela.height))
                    .padding(.top, margemDeCima(alvo, altura: tela.height))
                    .padding(.bottom, margemDeBaixo(alvo, altura: tela.height))
            }
        }
        .ignoresSafeArea()
        .transition(.opacity)
    }

    // MARK: Onde está o alvo

    private static var margemInferiorDaJanela: CGFloat {
        UIApplication.shared.connectedScenes
            .compactMap { $0 as? UIWindowScene }
            .flatMap(\.windows)
            .first(where: \.isKeyWindow)?
            .safeAreaInsets.bottom ?? 0
    }

    /// `nil` = caixa no centro, sem destaque (boas-vindas, final, ou alvo que
    /// não está na tela — por exemplo, dia sem áudio publicado).
    private func quadro(na tela: CGRect, fundoSeguro: CGFloat) -> CGRect? {
        switch passo {
        case .boasVindas, .autorizacao, .final:
            return nil
        case .praticas, .insights:
            // A barra de abas é do sistema e não aceita marcador. No iPhone
            // ela tem 5 itens iguais e 49pt acima da área segura; no iPad o
            // formato muda, então lá a caixa vai sem destaque.
            guard classeHorizontal == .compact else { return nil }
            let indice: CGFloat = passo == .praticas ? 2 : 3
            // No iOS 26 a barra virou uma pílula flutuante, recuada das bordas
            // e mais alta (medido na captura do simulador de 27/11: recuo de
            // ~28pt, 59pt de altura, 45pt acima da área segura). Antes disso é
            // a barra clássica: largura inteira, 49pt.
            if #available(iOS 26.0, *) {
                let recuo: CGFloat = 28
                let largura = (tela.width - recuo * 2) / 5
                return CGRect(x: recuo + largura * indice + 2, y: tela.height - fundoSeguro - 45,
                              width: largura - 4, height: 50)
            }
            let largura = tela.width / 5
            return CGRect(x: largura * indice + 4, y: tela.height - fundoSeguro - 49 + 2,
                          width: largura - 8, height: 46)
        case .audioDoDia, .faleComAlma, .corpo:
            guard let q = tour.quadros[passo], q.width > 1, q.height > 1,
                  q.minY >= 0, q.maxY <= tela.height else { return nil }
            return q
        }
    }

    private func alinhamento(_ alvo: CGRect?, altura: CGFloat) -> Alignment {
        guard let alvo else { return .center }
        return alvo.midY > altura / 2 ? .bottom : .top
    }
    private func margemDeCima(_ alvo: CGRect?, altura: CGFloat) -> CGFloat {
        guard let alvo, alvo.midY <= altura / 2 else { return 0 }
        return alvo.maxY + 18
    }
    private func margemDeBaixo(_ alvo: CGRect?, altura: CGFloat) -> CGFloat {
        guard let alvo, alvo.midY > altura / 2 else { return 0 }
        return altura - alvo.minY + 18
    }

    // MARK: A caixa

    private var texto: String {
        switch passo {
        case .boasVindas:
            return "Olá, eu sou a Alma. Vou te mostrar a nossa casa em poucos passos."
        case .audioDoDia:
            return "Aqui começa o seu dia. Todo dia eu deixo um áudio novo para você."
        case .faleComAlma:
            return "Este é o nosso espaço de conversa. Me conta o que você sente, sem filtro. Eu escuto sem julgar."
        case .praticas:
            return "Aqui ficam as meditações, os sons e as afirmações. Escolha o que o seu momento pede."
        case .insights:
            return "Aqui eu te mostro o que o seu corpo e as suas emoções contam. Com um smartwatch conectado, eu vejo mais longe."
        case .corpo:
            return "Aqui você cuida do corpo: saúde, alimentação e treino. Corpo e alma caminham juntos."
        case .autorizacao:
            return "Posso olhar para o que você registra aqui? Assim eu consigo comentar, comemorar com você e te lembrar, com carinho, do que é importante."
        case .final:
            return ""   // montado em `textoFinal`, por causa do link
        }
    }

    /// A frase "Eu olho com cuidado para tudo o que você registra aqui" só
    /// aparece para quem autorizou — é a condição que o Felipe pôs: ela tem
    /// de ser verdade no código. Sem autorização nenhuma, a frase sai.
    private var textoFinal: AttributedString {
        var partes = "Agora você já conhece a casa. Cada coisa que você compartilha comigo me mostra um pedaço do seu caminho. Quanto mais você me contar, melhor eu consigo te ajudar a se encontrar. "
        if HealthContextConsent.hasAnyConsent {
            partes += "Eu olho com cuidado para tudo o que você registra aqui. "
        }
        partes += "[Seus dados são só seus.](\(TourDeBoasVindas.urlDaPrivacidade.absoluteString)) Por onde você quer começar hoje?"
        return (try? AttributedString(markdown: partes)) ?? AttributedString(partes)
    }

    private var caixa: some View {
        VStack(alignment: .leading, spacing: 16) {
            HStack(alignment: .top, spacing: 12) {
                AlmaLogo(size: 36)
                Group {
                    if passo == .final {
                        Text(textoFinal).tint(CalmTheme.primary)
                    } else {
                        Text(texto)
                    }
                }
                .font(.body)
                .foregroundColor(CalmTheme.textPrimary)
                .fixedSize(horizontal: false, vertical: true)
            }

            switch passo {
            case .final:
                VStack(spacing: 10) {
                    botaoCheio("Conversar com a Alma") { tour.escolher(.conversar) }
                    botaoCheio("Meditar") {
                        tour.escolher(nil)
                        PedidoDeSecaoDasPraticas.shared.secao = .meditacoes
                    }
                    botaoCheio("Cuidar do corpo") { tour.escolher(.corpo) }
                }
            case .autorizacao:
                HStack(spacing: 12) {
                    botaoVazado("Agora não") { tour.responderAutorizacao(false) }
                    botaoCheio("Autorizar") { tour.responderAutorizacao(true) }
                }
                Button("Saiba mais") { abrirURL(TourDeBoasVindas.urlDaPrivacidade) }
                    .font(.caption)
                    .foregroundColor(CalmTheme.textSecondary)
                    .frame(maxWidth: .infinity)
            default:
                HStack(spacing: 12) {
                    botaoVazado("Agora não") { tour.encerrar() }
                    botaoCheio("Continuar") { tour.avancar() }
                }
            }
        }
        .padding(20)
        .modifier(VidroDoTour())
    }

    private func botaoCheio(_ titulo: String, acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Text(titulo)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(.white)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(CalmTheme.primary)
                .clipShape(Capsule())
        }
        .buttonStyle(.plain)
    }

    private func botaoVazado(_ titulo: String, acao: @escaping () -> Void) -> some View {
        Button(action: acao) {
            Text(titulo)
                .font(.subheadline.weight(.semibold))
                .foregroundColor(CalmTheme.textPrimary)
                .frame(maxWidth: .infinity, minHeight: 46)
                .background(Color.white.opacity(0.35), in: Capsule())
                .overlay(Capsule().stroke(Color.white.opacity(0.6), lineWidth: 1))
        }
        .buttonStyle(.plain)
    }
}
