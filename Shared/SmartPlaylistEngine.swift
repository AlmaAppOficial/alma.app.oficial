import Foundation

// MARK: - RecommendedSound
// [Build 77 — 12/05/2026] Substitui o BinauralTrack antigo (que gerava tons sinteticos
// abaixo do limiar auditivo humano e na pratica nao tocava nada audivel).
// Agora cada track aponta pra um MP3 real no bundle do app.

struct RecommendedSound: Identifiable, Hashable {
    let id: String
    let title: String
    let subtitle: String
    let iconName: String
    let bundleFilename: String
    let category: SoundCategory
    let durationSeconds: Int
    /// [2026-11-27] Onda binaural: cada ouvido recebe um tom diferente. A
    /// Início avisa "Use fones de ouvido" antes de tocar.
    var usaFones: Bool = false

    enum SoundCategory: String {
        case music
        case sleep
        /// [2026-11-27] Fase 2: tons, binaurais e ruído marrom. Tocam em loop.
        case frequencia
    }
}

// MARK: - SmartPlaylistEngine
// Recomenda 4 sons baseado em sinais biologicos (stress, sono, batimentos).
// Sem dados, retorna mix variado como fallback.

enum SmartPlaylistEngine {

    // [2026-11-27] Fase 2 da reforma. A biblioteca era música clássica + sons
    // pra dormir; as duas seções saíram da tela e deram lugar às frequências.
    // Os mp3 antigos continuam no bundle (ClassicalMusic/, SleepSounds/) — o
    // que saiu foi a interface. Os arquivos novos estão em Frequencias/, e o
    // script que os gerou é Frequencias/gerar.sh.
    //
    // A linha discreta (subtitle) é só o que está tocando. O efeito está no
    // título, como o Felipe pediu; promessa nenhuma na linha de baixo.
    private static func frequencia(_ id: String, _ titulo: String, _ linha: String,
                                   icone: String, usaFones: Bool = false) -> RecommendedSound {
        RecommendedSound(id: id, title: titulo, subtitle: linha, iconName: icone,
                         bundleFilename: "\(id).m4a", category: .frequencia,
                         durationSeconds: 300, usaFones: usaFones)
    }

    static let library: [RecommendedSound] = [
        frequencia("freq_963_pineal",       "Ativação da glândula pineal", "Tom contínuo · 963 Hz", icone: "sparkles"),
        frequencia("freq_528_prosperidade", "Atração de prosperidade",     "Tom contínuo · 528 Hz", icone: "sun.max.fill"),
        frequencia("freq_432_harmonia",     "Frequência da harmonia",      "Tom contínuo · 432 Hz", icone: "waveform.path"),
        frequencia("binaural_beta_foco",        "Ondas binaurais: foco",               "Binaural · beta 18 Hz", icone: "headphones", usaFones: true),
        frequencia("binaural_alfa_relaxamento", "Ondas binaurais: relaxamento",        "Binaural · alfa 10 Hz", icone: "headphones", usaFones: true),
        frequencia("binaural_teta_meditacao",   "Ondas binaurais: meditação profunda", "Binaural · teta 6 Hz",  icone: "headphones", usaFones: true),
        frequencia("binaural_delta_sono",       "Ondas binaurais: sono profundo",      "Binaural · delta 2 Hz", icone: "headphones", usaFones: true),
        frequencia("ruido_marrom", "Ruído marrom", "Ruído contínuo · graves", icone: "waveform"),
    ]

    private static func faixa(_ id: String) -> [RecommendedSound] {
        library.filter { $0.id == id }
    }

    /// Gera ate 4 sons recomendados baseado em sinais bio.
    /// Aceita Double opcionais pra ficar compativel com HealthKitManager (que
    /// pode ainda nao ter carregado dados na primeira render).
    static func generate(stressLevel: Double? = nil,
                         sleepHours: Double? = nil,
                         heartRate: Double? = nil) -> [RecommendedSound] {
        var recommended: [RecommendedSound] = []

        // Estresse alto → relaxamento e harmonia
        if let stress = stressLevel, stress > 0.6 {
            recommended += faixa("binaural_alfa_relaxamento") + faixa("freq_432_harmonia")
        }

        // FC alta → ruído marrom (som contínuo e grave)
        if let hr = heartRate, hr > 80 {
            recommended += faixa("ruido_marrom")
        }

        // Sono ruim → binaural de sono
        if let sleep = sleepHours, sleep > 0, sleep < 6 {
            recommended += faixa("binaural_delta_sono")
        }

        // Completa (ou, sem dado nenhum, preenche) com um mix fixo.
        recommended += faixa("freq_432_harmonia") + faixa("freq_528_prosperidade")
            + faixa("binaural_alfa_relaxamento") + faixa("ruido_marrom")

        // Dedup mantendo ordem + limitar 4
        var seen = Set<String>()
        return recommended.filter { seen.insert($0.id).inserted }.prefix(4).map { $0 }
    }
}
