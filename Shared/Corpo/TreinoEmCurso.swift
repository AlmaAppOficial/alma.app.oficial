//
//  TreinoEmCurso.swift
//  Corpo & Alma
//
//  O treino que está acontecendo AGORA, como dado. Porte 1:1 de
//  `corpo/data/TreinoEmCurso.kt` (Android) — mesmos nomes, mesmas regras.
//
//  ═══════════════════════════════════════════════════════════════════════════
//  O DEFEITO QUE ISTO FECHA (2026-09-05)
//
//  Até aqui a sessão de treino vivia inteira em `@State` privado da
//  `WorkoutSessionView` (`currentIndex`, `currentSet`, `phase`, `restSeconds`,
//  `inicio`, `sessaoId`…). Nada disso era persistido: o app ia para segundo
//  plano numa ligação longa, o sistema o encerrava, e a pessoa voltava para a
//  lista de treinos como se nunca tivesse começado. Ficavam só as séries já
//  gravadas em `registroDeSeries`.
//
//  O jejum nunca teve esse problema porque nasceu como dado de processo
//  (`JejumStore`: singleton + `@Published` + `UserDefaults`). O treino passa a
//  ser igual. Este arquivo DECIDE (funções puras); `TreinoStore.swift` LEMBRA.
//
//  ═══════════════════════════════════════════════════════════════════════════
//  RELÓGIO DE PAREDE, COMO NO JEJUM
//
//  `comecouEm` e `descansoTerminaEm` são instantes. O descanso NÃO é guardado
//  como "faltam 37 s": um contador desses, restaurado dez minutos depois,
//  contaria 37 s de novo. Guarda-se QUANDO ele termina; o restante é derivado.
//
//  ═══════════════════════════════════════════════════════════════════════════
//  O QUE VIAJA COM A SESSÃO — E POR QUE É UMA CÓPIA
//
//  `exercicios` é a lista já vestida com o padrão da pessoa (`AppModel.comPadrao`),
//  congelada no início: mudar o padrão no meio do treino não mexe na sessão de
//  hoje; um treino da pessoa apagado enquanto a sessão dormia ainda restaura;
//  e é exatamente o payload que o relógio vai receber (slug, nome, séries, reps).
//
//  Identidade do exercício é o **slug** (`slugDeExercicio`), nunca `Exercise.id`
//  (UUID por instância) nem `Workout.id` (idem). É a mesma chave de
//  `SerieRegistrada` e `PadraoDoExercicio`.
//
//  ═══════════════════════════════════════════════════════════════════════════
//  ⚠️ O JSON ESTÁ NO DISCO DE QUEM USA O APP — E É O MESMO DO ANDROID
//
//  Chave `treinoEmCurso`, nomes de campo idênticos ao Kotlin, e datas em
//  **milissegundos de época** (`Int64`) nos dois lados — a divergência que o
//  jejum declarou (`JejumStore.kt:57-62`) não foi repetida aqui. Um `Date` no
//  modelo entraria pelo `JSONEncoder` padrão como segundos desde 2001 e quebraria
//  isso em silêncio; por isso os instantes são `Int64` no tipo.
//
//  Campo novo é **opcional com default** na decodificação (`decodeIfPresent`).
//  Um campo obrigatório novo faria `try? decode` devolver `nil` para o JSON da
//  versão anterior — e a sessão da pessoa sumiria sem erro (o modo de falha
//  documentado em `Models.swift` para `customWorkouts`). `_scripts/testes_treino_store.swift`
//  carrega o formato v1 e prova que ele abre.
//

import Foundation

/// Um exercício como a sessão o vê: identidade estável + o alvo do dia.
public struct ExercicioDaSessao: Codable, Equatable {
    public var slug: String
    public var nome: String
    /// Séries-alvo (do catálogo ou do padrão da pessoa), ≥ 1.
    public var series: Int
    /// Texto do catálogo/padrão: "12 reps", "30 s", "8-12".
    public var reps: String

    public init(slug: String, nome: String, series: Int, reps: String) {
        self.slug = slug
        self.nome = nome
        self.series = max(1, series)
        self.reps = reps
    }

    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let nome = try c.decode(String.self, forKey: .nome)
        let slug = try c.decodeIfPresent(String.self, forKey: .slug) ?? ""
        self.nome = nome
        self.slug = slug.isEmpty ? slugDeExercicio(nome) : slug
        self.series = max(1, try c.decodeIfPresent(Int.self, forKey: .series) ?? 1)
        self.reps = try c.decodeIfPresent(String.self, forKey: .reps) ?? ""
    }
}

extension ExercicioDaSessao {
    static func de(_ ex: Exercise) -> ExercicioDaSessao {
        ExercicioDaSessao(slug: slugDeExercicio(ex.name), nome: ex.name,
                          series: ex.sets, reps: ex.reps)
    }
}

/// As três fases da sessão. Espelha `FaseDaSessao` do Android e o antigo
/// `WorkoutSessionView.Phase`. Os `rawValue` vão para o disco.
public enum FaseDaSessao: String, Codable {
    case exercitando = "EXERCITANDO"
    case descansando = "DESCANSANDO"
    case concluida   = "CONCLUIDA"
}

/// O treino em curso num instante. Imutável; cada transição devolve uma cópia.
public struct TreinoEmCurso: Codable, Equatable {
    /// Agrupa as séries desta sessão em `SerieRegistrada.sessao`.
    public var sessaoId: String
    /// Identificador do treino para reencontrar o `Workout` ao restaurar. No
    /// iOS `Workout.id` é UUID por instância — então aqui vai o **nome** do
    /// treino como chave de busca (`treinoNome`), e `treinoId` é o `hashValue`
    /// estável do nome, só para o campo existir com o mesmo nome do Android.
    public var treinoId: Int
    public var treinoNome: String
    public var exercicios: [ExercicioDaSessao]
    /// ms de época.
    public var comecouEm: Int64
    public var indice: Int
    public var serie: Int
    public var fase: FaseDaSessao
    public var concluidos: Int
    /// ms de época em que o descanso acaba; `nil` fora do descanso.
    public var descansoTerminaEm: Int64?
    public var seriesAnotadas: Int
    /// O `workoutDays` da conclusão já foi gravado? Segura a gravação dupla.
    public var logRegistrado: Bool

    // ── [2026-09-07] A CAMADA DE DOIS ESCRITORES ──────────────────────────
    //
    // Os cinco campos abaixo nasceram com o botão da tela bloqueada. Até aqui
    // só o app escrevia nesta chave, e um contador de edição seria peso morto.
    // Com a Live Activity passam a existir DOIS processos capazes de gravar, e
    // sem eles o toque duplo avançaria duas séries.
    //
    // Todos são `decodeIfPresent` com padrão — uma sessão gravada ANTES desta
    // mudança continua abrindo. Ver a asserção V1.

    /// A versão do formato deste JSON. `1` = tudo que existia antes de 07/09.
    ///
    /// Não é enfeite: é o que torna o campo futuro barato. Sem ele, distinguir
    /// "campo ausente porque é sessão velha" de "campo ausente porque houve
    /// defeito na gravação" exigiria adivinhação.
    public var versaoDoFormato: Int
    /// Contador monotônico de mutações APLICADAS. É o coração da idempotência:
    /// todo botão carrega o valor que a pessoa viu, e um comando que não bate
    /// com o disco é recusado. Ver `aplicar(_:sobre:agora:)`.
    public var relogioDeEdicao: Int
    /// ms de época da última mutação aplicada. Só diagnóstico.
    public var ultimaEdicaoEm: Int64?
    /// `"app"` ou `"aovivo"`. Só diagnóstico — nenhuma regra lê este campo.
    /// Existe porque, no dia em que algo divergir, saber QUEM escreveu por
    /// último é a diferença entre uma hora e uma tarde de investigação.
    public var ultimoEditor: String?
    /// ms de época em que a pessoa tocou "Encerrar" a primeira vez.
    ///
    /// A EXPIRAÇÃO NÃO É GRAVADA. `nil` = ninguém pediu. Preenchido = há um
    /// pedido, e se ele ainda vale sai de `pedidoDeEncerrarAtivo(agora:)`,
    /// derivado do relógio. Mesmo truque do fim do descanso: o que expira
    /// sozinho não precisa de ninguém para escrever que expirou, e o que
    /// ninguém escreve não pode divergir entre dois processos.
    public var confirmandoEncerrarDesde: Int64?

    public static let segundosDeDescanso = 60

    /// A versão do formato que ESTE código escreve.
    public static let versaoAtualDoFormato = 1

    /// Quanto tempo o "Encerrar?" fica armado antes de voltar sozinho ao
    /// normal. Cinco segundos, decidido pelo Assis em 07/09: curto demais
    /// irrita, longo demais deixa "Encerrar?" na cara da pessoa.
    public static let segundosParaConfirmarEncerrar = 5

    /// Depois de quanto tempo SEM NENHUM TOQUE o card da tela bloqueada deixa
    /// de oferecer avanço e vira "Ainda treinando?".
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// DE ONDE VEM ESTE NÚMERO — e o que ele NÃO é
    ///
    /// ⚠️ NÃO é derivado de distribuição. Foi procurado dado histórico e não
    /// existe: `workoutDays` guarda só datas (`Set<String>`), não durações, e
    /// `registroDeSeries` — que teria o `quando` de cada série e daria o
    /// intervalo real entre toques — **nem existe no disco do Assis**, porque
    /// anotar reps/carga é opcional e ele nunca anotou (`seriesAnotadas = 0`
    /// na sessão medida em 08/09).
    ///
    /// O que se mediu, com n = 1 sessão, uma pessoa:
    ///   · sessão de 08/09: 11:17:44 → 11:29:12 = 11 min 28 s
    ///   · 19 mutações nesse intervalo → ~36 s entre toques, em média
    ///   · o descanso padrão do app é 60 s
    ///
    /// 60 minutos são ~100× o intervalo observado e ~60× o descanso padrão.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// O ARGUMENTO QUE DE FATO FIXA O NÚMERO É A ASSIMETRIA DO ERRO
    ///
    /// Degradar CEDO DEMAIS quebra a promessa da funcionalidade: quem parou 30
    /// minutos de verdade (ligação, esperar o aparelho vagar, conversa)
    /// voltaria e encontraria o card sem botão de avanço — e teria de
    /// destravar o telefone, que é exatamente o que esta frente existe para
    /// evitar.
    ///
    /// Degradar TARDE DEMAIS é cosmético: um card oferecendo avanço num treino
    /// que morreu. Ninguém perde nada.
    ///
    /// Erro assimétrico ⇒ errar para o lado longo. E 60 min ainda degrada
    /// muito antes do teto de 8 h em que o iOS encerra a atividade sozinho,
    /// então quem decide primeiro somos nós, e não o sistema.
    ///
    /// Se um dia houver histórico de duração de sessões, REFAZER a conta.
    public static let minutosSemToqueParaDegradar = 60

    /// O card ainda deve oferecer avanço?
    ///
    /// DERIVADO do relógio, nunca gravado — mesma escolha do fim do descanso e
    /// da expiração do "Encerrar?". Ninguém escreve, então os dois processos
    /// não têm como discordar, e **um toque depois do prazo volta ao normal
    /// sozinho**, porque o toque atualiza `ultimaEdicaoEm`.
    ///
    /// A referência é `ultimaEdicaoEm` e, na falta dele (sessão da forma
    /// anterior a 07/09), `comecouEm` — nunca "agora", que tornaria a conta
    /// sempre falsa.
    public func pareceAbandonado(agora: Int64) -> Bool {
        let referencia = ultimaEdicaoEm ?? comecouEm
        let decorrido = agora - referencia
        return decorrido >= Int64(Self.minutosSemToqueParaDegradar) * 60_000
    }

    public init(sessaoId: String, treinoId: Int, treinoNome: String,
                exercicios: [ExercicioDaSessao], comecouEm: Int64,
                indice: Int = 0, serie: Int = 1, fase: FaseDaSessao = .exercitando,
                concluidos: Int = 0, descansoTerminaEm: Int64? = nil,
                seriesAnotadas: Int = 0, logRegistrado: Bool = false,
                versaoDoFormato: Int = TreinoEmCurso.versaoAtualDoFormato,
                relogioDeEdicao: Int = 0, ultimaEdicaoEm: Int64? = nil,
                ultimoEditor: String? = nil, confirmandoEncerrarDesde: Int64? = nil) {
        self.versaoDoFormato = versaoDoFormato
        self.relogioDeEdicao = relogioDeEdicao
        self.ultimaEdicaoEm = ultimaEdicaoEm
        self.ultimoEditor = ultimoEditor
        self.confirmandoEncerrarDesde = confirmandoEncerrarDesde
        self.sessaoId = sessaoId
        self.treinoId = treinoId
        self.treinoNome = treinoNome
        self.exercicios = exercicios
        self.comecouEm = comecouEm
        self.indice = indice
        self.serie = serie
        self.fase = fase
        self.concluidos = concluidos
        self.descansoTerminaEm = descansoTerminaEm
        self.seriesAnotadas = seriesAnotadas
        self.logRegistrado = logRegistrado
    }

    /// Tolerante: só `sessaoId` e uma lista não vazia de exercícios são
    /// obrigatórios. Todo o resto tem default. Ver o aviso do cabeçalho.
    public init(from decoder: Decoder) throws {
        let c = try decoder.container(keyedBy: CodingKeys.self)
        let sessaoId = try c.decode(String.self, forKey: .sessaoId)
        guard !sessaoId.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .sessaoId, in: c,
                                                   debugDescription: "sessaoId vazio")
        }
        let exercicios = try c.decode([Tolerante<ExercicioDaSessao>].self, forKey: .exercicios)
            .compactMap(\.valor)
        guard !exercicios.isEmpty else {
            throw DecodingError.dataCorruptedError(forKey: .exercicios, in: c,
                                                   debugDescription: "sem exercícios")
        }
        self.sessaoId = sessaoId
        self.exercicios = exercicios
        self.treinoNome = try c.decodeIfPresent(String.self, forKey: .treinoNome) ?? ""
        self.treinoId = try c.decodeIfPresent(Int.self, forKey: .treinoId) ?? 0
        self.comecouEm = try c.decodeIfPresent(Int64.self, forKey: .comecouEm)
            ?? Int64(Date().timeIntervalSince1970 * 1000)
        self.indice = min(max(0, try c.decodeIfPresent(Int.self, forKey: .indice) ?? 0),
                          exercicios.count - 1)
        self.serie = max(1, try c.decodeIfPresent(Int.self, forKey: .serie) ?? 1)
        self.fase = FaseDaSessao(rawValue: try c.decodeIfPresent(String.self, forKey: .fase) ?? "")
            ?? .exercitando
        self.concluidos = try c.decodeIfPresent(Int.self, forKey: .concluidos) ?? 0
        self.descansoTerminaEm = try c.decodeIfPresent(Int64.self, forKey: .descansoTerminaEm)
        self.seriesAnotadas = try c.decodeIfPresent(Int.self, forKey: .seriesAnotadas) ?? 0
        self.logRegistrado = try c.decodeIfPresent(Bool.self, forKey: .logRegistrado) ?? false
        // [2026-09-07] Os cinco da camada de dois escritores. TODOS
        // `decodeIfPresent` com padrão: uma sessão gravada antes de 07/09 não
        // tem nenhum deles, e trocar qualquer um por `decode` faria a sessão
        // da pessoa sumir sem erro. É a mutação C.
        self.versaoDoFormato = try c.decodeIfPresent(Int.self, forKey: .versaoDoFormato) ?? 1
        self.relogioDeEdicao = max(0, try c.decodeIfPresent(Int.self, forKey: .relogioDeEdicao) ?? 0)
        self.ultimaEdicaoEm = try c.decodeIfPresent(Int64.self, forKey: .ultimaEdicaoEm)
        self.ultimoEditor = try c.decodeIfPresent(String.self, forKey: .ultimoEditor)
        self.confirmandoEncerrarDesde = try c.decodeIfPresent(Int64.self, forKey: .confirmandoEncerrarDesde)
    }

    // MARK: Derivados

    public var total: Int { exercicios.count }
    public var exercicioAtual: ExercicioDaSessao? {
        indice < exercicios.count ? exercicios[indice] : nil
    }
    public var concluido: Bool { fase == .concluida }

    /// Segundos de descanso que faltam, derivados do relógio — nunca de um
    /// contador guardado. Zero fora do descanso ou quando o instante já passou.
    public func segundosDeDescansoRestantes(agora: Int64) -> Int {
        guard fase == .descansando, let fim = descansoTerminaEm else { return 0 }
        return max(0, Int((fim - agora + 999) / 1000))
    }

    /// O estado como a tela deve desenhá-lo AGORA: um descanso que venceu
    /// enquanto o app dormia vira `.exercitando` na hora. Idempotente.
    public func sincronizado(agora: Int64) -> TreinoEmCurso {
        guard fase == .descansando else { return self }
        if segundosDeDescansoRestantes(agora: agora) <= 0 { return pulandoDescanso() }
        return self
    }

    // MARK: Transições (a mesma máquina de `SessaoDeTreino.kt` e do antigo
    // `completeSerie`/`advanceExercise` da View)

    /// Se ainda há série no mesmo exercício, avança a série e entra em descanso.
    /// Se era a última, zera a série e avança o exercício contando-o como feito.
    public func completandoSerie(agora: Int64) -> TreinoEmCurso {
        guard let ex = exercicioAtual else { return self }
        var n = self
        if serie < ex.series {
            n.serie = serie + 1
            n.fase = .descansando
            n.descansoTerminaEm = agora + Int64(Self.segundosDeDescanso) * 1000
            return n
        }
        n.serie = 1
        return n.avancando(concluiu: true)
    }

    /// Pular NÃO conta como concluído — senão o resumo diria "8 de 8" para
    /// quem pulou os oito.
    public func pulandoExercicio() -> TreinoEmCurso { avancando(concluiu: false) }

    public func pulandoDescanso() -> TreinoEmCurso {
        var n = self
        n.fase = .exercitando
        n.descansoTerminaEm = nil
        return n
    }

    /// Muda o total de séries do exercício ATUAL, só nesta sessão.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// TRÊS DECISÕES DO ASSIS, TODAS COM MOTIVO ESCRITO (09/09/2026)
    ///
    /// **1. Só o exercício ATUAL.** Mexer nos outros viraria um editor de
    /// treino dentro do treino, e não foi o que ele pediu. Quem quer mudar os
    /// outros usa o editor de padrão.
    ///
    /// **2. Vale só para ESTA sessão — não altera o padrão.** Não é economia
    /// de trabalho: é COERÊNCIA com o que já está escrito na tela. A
    /// `WorkoutSessionView` diz, sobre reps e carga: *"Fugir do padrão hoje
    /// NÃO altera o padrão — quem muda o padrão é o editor, de propósito."*
    /// Se séries mudasse o padrão daqui, ela se comportaria diferente dos
    /// outros dois campos na MESMA tela. Quem quiser fixar tem um botão que
    /// leva ao editor — explícito, e não por dedução.
    ///
    /// **3. ☠️ REDUZIR ABAIXO DO JÁ FEITO CONCLUI O EXERCÍCIO — NUNCA APAGA.**
    /// Quem fez 3 séries e diz "eram 2" não pode perder as 3 que fez. E não
    /// perde: as séries reais moram em `RegistroDeSeries`, coleção própria,
    /// já gravadas — este número é o DENOMINADOR, não o histórico. Então o
    /// exercício avança como se a última série tivesse sido concluída, e
    /// nenhum registro é tocado.
    ///
    /// O piso de 1 e o teto de `RegrasDePadrao.seriesMaximas` são os mesmos do
    /// editor: um número aqui e outro lá seria a mesma regra em dois lugares.
    public func ajustandoSeriesDoAtual(para novoTotal: Int) -> TreinoEmCurso {
        guard indice < exercicios.count else { return self }
        let alvo = max(1, min(novoTotal, Self.seriesMaximasNaSessao))
        var n = self
        n.exercicios[indice].series = alvo

        // A pessoa já fez MAIS séries do que o novo total pede: o exercício
        // acabou. `serie` é 1-based, então "já feitas" = `serie - 1`.
        if alvo < serie {
            n.serie = 1
            return n.avancandoPublico(concluiu: true)
        }
        return n
    }

    /// O teto de séries. **NÃO é um número novo: é o do editor de padrão.**
    ///
    /// ☠️ A primeira versão desta linha era `= 12`, com o comentário dizendo
    /// "o mesmo do editor". O editor usa **50** (`RegrasDePadrao.seriesMaximas`).
    /// Eu escrevi "o mesmo" e pus outro — e a asserção que deveria pegar isso
    /// comparava contra ESTA constante, não contra a do editor, então passava
    /// verde. É a lição 12k do `MOC Lições`, cometida por mim horas depois de
    /// eu a escrever: **valor de teste derivado da constante sob vigilância
    /// não vigia nada.**
    ///
    /// ── E POR QUE, MESMO ASSIM, É UMA CÓPIA ────────────────────────────────
    ///
    /// A primeira correção foi referenciar `RegrasDePadrao.seriesMaximas`
    /// direto — fonte única, divergência impossível. **Não compilou**, e o erro
    /// ensinou a restrição: este arquivo é compilado DENTRO DA EXTENSÃO do
    /// widget (o botão da tela bloqueada precisa do `aplicar`), e
    /// `PadraoDoExercicio.swift` não está lá. Referenciá-lo arrastaria o módulo
    /// de padrão inteiro — mais `RegistroDeSeries.swift`, de que ele depende —
    /// para dentro do `.appex`.
    ///
    /// É exatamente o que o cabeçalho de `JejumAtributosAoVivo.swift` proíbe:
    /// *"Tudo que entra aqui vira peso morto no `.appex`, e — pior — vira
    /// acoplamento."*
    ///
    /// Então fica CÓPIA, com o mesmo valor, **e vigiada de verdade**: a
    /// asserção `Y8` do arnês compara contra `RegrasDePadrao.seriesMaximas`,
    /// não contra esta constante. O arnês pode compilar os dois arquivos; a
    /// extensão não pode. Duplicata guardada é melhor que fonte única comprada
    /// com acoplamento — mas só porque a guarda existe.
    public static let seriesMaximasNaSessao = 50

    /// `avancando` é `private`; este é o mesmo caminho, alcançável por
    /// `ajustandoSeriesDoAtual`. Não é porta nova: chama exatamente a mesma
    /// função que "concluir a última série" chama.
    private func avancandoPublico(concluiu: Bool) -> TreinoEmCurso {
        avancando(concluiu: concluiu)
    }

    // MARK: - Reencontrar o exercício do catálogo (a identidade da navegação)

    /// Qual exercício do catálogo corresponde ao que a pessoa está fazendo.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// ☠️ POR QUE O ÍNDICE MANDA, E O SLUG SÓ CONFERE
    ///
    /// A busca óbvia é por slug: *"ache o exercício cujo slug bate"*. Ela erra
    /// num caso real e silencioso — **dois exercícios do mesmo treino podem
    /// colapsar no mesmo slug**. `slugDeExercicio` dobra acento e caixa de
    /// propósito (para renomear "Rosca Direta" → "Rosca Dirêta" não orfanar o
    /// histórico), então esses dois nomes são a MESMA chave. A busca devolve o
    /// primeiro, e a pessoa acaba editando o padrão de outro movimento — e só
    /// descobre semanas depois, quando o treino vier com o número errado.
    ///
    /// Aqui o **índice manda**: é onde a pessoa está de fato. O slug entra como
    /// CONFERÊNCIA — se o que está naquele índice não é o que a sessão diz
    /// (o treino da pessoa mudou enquanto a sessão dormia), aí sim cai na
    /// busca por slug, que é melhor que nada.
    ///
    /// Devolve `nil` quando não há correspondência: **não inventa exercício**.
    /// É a lição do `resolveExercise`, que fabricava um `Exercise` genérico e
    /// produziu os dois defeitos que o Assis fotografou.
    ///
    /// Pura e com a lista de slugs injetada — é o que permite ao arnês encenar
    /// a colisão sem catálogo nenhum. Ver a família Z.
    public static func indiceNoCatalogo(paraIndice indice: Int,
                                        slug: String,
                                        slugsDoCatalogo: [String]) -> Int? {
        // 1. O índice manda, se o slug confirmar.
        if indice >= 0, indice < slugsDoCatalogo.count, slugsDoCatalogo[indice] == slug {
            return indice
        }
        // 2. O treino mudou sob a sessão: procura pelo slug.
        if let achado = slugsDoCatalogo.firstIndex(of: slug) { return achado }
        // 3. Não existe mais. Não inventa.
        return nil
    }

    public func comSerieAnotada() -> TreinoEmCurso {
        var n = self; n.seriesAnotadas += 1; return n
    }

    public func comLogRegistrado() -> TreinoEmCurso {
        var n = self; n.logRegistrado = true; return n
    }

    private func avancando(concluiu: Bool) -> TreinoEmCurso {
        var n = self
        if concluiu { n.concluidos += 1 }
        n.descansoTerminaEm = nil
        n.serie = 1
        let proximo = indice + 1
        if proximo >= total {
            n.fase = .concluida
        } else {
            n.indice = proximo
            n.fase = .exercitando
        }
        return n
    }

    /// Duração MEDIDA, em minutos, piso 1 — o número que o iOS teve de
    /// consertar em 03/08 por mostrar a duração do template.
    /// O instante em que o treino ACABOU — ou `nil` se ainda está em curso.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// ☠️ O DEFEITO QUE ISTO FECHA — achado no aparelho do Assis em 14/09
    ///
    /// A tela bloqueada dizia **"1 min"** e a tela do app **"2 min"**, para o
    /// MESMO treino, no mesmo minuto. Medido, não deduzido:
    ///
    ///   comecouEm 13:46:37 · conclusão 13:48:31 → 114 s = 1 min 54 s
    ///   card:  `agora` = instante da PUBLICAÇÃO (13:48:31) → 1 min  ✅ certo
    ///   app:   `agora` = `Date()` no REDESENHO   (13:48:40) → 2 min  ❌ errado
    ///
    /// E o número do app **continuava crescendo**: às 13:49:57 daria 3 min.
    /// Cada segundo olhando a tela de conclusão aumentava o "tempo de treino".
    ///
    /// O card estava certo; a tela do app contava tempo DEPOIS de o treino ter
    /// acabado. Não era regressão desta frente — a tela sempre calculou ao
    /// vivo. O que mudou foi passar a existir uma segunda superfície com o
    /// valor congelado, e a divergência ficar visível.
    ///
    /// ⚠️ A peça já existia: `ultimaEdicaoEm` é, numa sessão concluída, o
    /// instante exato da última mutação — que é a que concluiu o treino.
    ///
    /// **Devolve `nil` enquanto a sessão está em curso, e isso é o ponto:** o
    /// cronômetro do treino ANDANDO tem de continuar andando. Congelar durante
    /// a sessão trocaria um defeito visível por um pior. Ver as asserções
    /// `T2-4` e `T2-5`.
    public var terminouEm: Int64? {
        guard fase == .concluida else { return nil }
        return ultimaEdicaoEm
    }

    /// A duração a MOSTRAR. Usa o fim quando ele existe; `agora` enquanto corre.
    ///
    /// É o ponto único que as duas superfícies chamam — card e tela do app.
    /// Duas contas para o mesmo número é como elas voltam a discordar.
    public func duracaoParaExibir(agora: Int64) -> String {
        duracaoRealTexto(agora: terminouEm ?? agora)
    }

    public func duracaoRealMin(agora: Int64) -> Int {
        max(1, Int((agora - comecouEm) / 60_000))
    }

    public func duracaoRealTexto(agora: Int64) -> String {
        let m = duracaoRealMin(agora: agora)
        return m == 1 ? "1 min" : "\(m) min"
    }

    // MARK: Fábrica

    /// Uma sessão nova para `workout`, com os exercícios já vestidos com o
    /// padrão da pessoa. `sessaoId` e `agora` entram como parâmetro para o
    /// harness poder fixá-los.
    static func comecando(nomeDoTreino: String, exerciciosVestidos: [Exercise],
                          agora: Int64, sessaoId: String) -> TreinoEmCurso {
        TreinoEmCurso(sessaoId: sessaoId,
                      treinoId: idEstavel(nomeDoTreino),
                      treinoNome: nomeDoTreino,
                      exercicios: exerciciosVestidos.map(ExercicioDaSessao.de),
                      comecouEm: agora)
    }

    // MARK: - A camada de dois escritores

    /// O que a pessoa estava vendo quando tocou o botão.
    ///
    /// Todo comando carrega um. É o que torna a operação idempotente **de
    /// graça**: o widget desenha sempre a partir do estado publicado, então o
    /// marcador afirma o que estava na tela, não o que o processo acha.
    public var marcador: Marcador { Marcador(sessaoId: sessaoId, relogio: relogioDeEdicao) }

    /// O pedido de encerrar ainda está armado?
    ///
    /// DERIVADO, nunca gravado — mesma escolha do fim do descanso e pelo mesmo
    /// motivo: a expiração não é um evento, é uma consequência do relógio.
    /// Ninguém escreve, então não há o que divergir entre os dois processos.
    /// O rótulo do botão ("Encerrar" ↔ "Encerrar?") sai daqui.
    ///
    /// `dt >= 0` também protege do relógio andando para trás: um `agora` menor
    /// que o instante do pedido devolve `false`, e a pessoa só perde o pedido —
    /// nunca encerra um treino sem ter confirmado.
    public func pedidoDeEncerrarAtivo(agora: Int64) -> Bool {
        guard let desde = confirmandoEncerrarDesde else { return false }
        let dt = agora - desde
        return dt >= 0 && dt <= Int64(Self.segundosParaConfirmarEncerrar) * 1000
    }

    // MARK: - A identidade da sessão como UUID

    /// O `sessaoId` como `UUID`, para agrupar as séries em `SerieRegistrada`.
    ///
    /// ═══════════════════════════════════════════════════════════════════════
    /// ☠️ O QUE ESTAVA AQUI ANTES, E POR QUE FOI EMBORA (2026-09-07)
    ///
    /// A `WorkoutSessionView` fazia:
    ///
    ///     UUID(uuidString: emCurso?.sessaoId ?? "") ?? UUID()
    ///
    /// O `?? UUID()` **fabrica uma identidade nova a cada acesso**. É uma
    /// propriedade computada: dois redesenhos da mesma tela devolviam dois
    /// UUIDs diferentes para a MESMA sessão. As séries de um treino iriam para
    /// grupos distintos e o "Última vez / Série anterior" compararia a sessão
    /// contra uma identidade que nunca mais se repete.
    ///
    /// Hoje isso não acontece porque `comecando(...)` grava `UUID().uuidString`
    /// — mas "hoje não acontece" depende de um invariante que ninguém protegia.
    /// É a mesma família do `resolveExercise` que inventava um `Exercise`
    /// genérico em vez de admitir ausência: **fallback que fabrica dado**.
    ///
    /// ── A TROCA ────────────────────────────────────────────────────────────
    /// Parse quando dá; quando não dá, um UUID **derivado do próprio texto**,
    /// portanto SEMPRE O MESMO para o mesmo `sessaoId`. Não se perde a série
    /// (recusar a gravação seria outra perda silenciosa, com a pessoa na
    /// academia) e não se inventa identidade nova a cada leitura.
    ///
    /// Mesmo raciocínio do `idEstavel` logo abaixo, e pelo mesmo motivo escrito
    /// lá: identidade que muda por processo não serve para nada que atravesse
    /// um redesenho, quanto mais um lançamento a frio.
    ///
    /// Por que não rejeitar `sessaoId` não-UUID na decodificação: o Android
    /// escreve neste mesmo JSON, e um dia pode escrever um id que não seja
    /// UUID. Rejeitar apagaria a sessão da pessoa por uma questão de formato.
    public var sessaoUUID: UUID { TreinoEmCurso.uuidEstavel(de: sessaoId) }

    /// UUID determinístico a partir de um texto. Mesma entrada, mesma saída,
    /// em qualquer processo e em qualquer lançamento.
    ///
    /// Quatro passadas de FNV-1a com sais diferentes preenchem os 16 bytes.
    /// Não é criptográfico e não precisa ser: o que se exige dele é
    /// ESTABILIDADE, não imprevisibilidade. `hashValue` do Swift tem o oposto
    /// exato dessas duas propriedades.
    public static func uuidEstavel(de texto: String) -> UUID {
        if let u = UUID(uuidString: texto) { return u }
        var bytes = [UInt8]()
        for sal in [UInt32(0), 0x9E37_79B9, 0x85EB_CA6B, 0xC2B2_AE35] {
            var h: UInt32 = 2_166_136_261 ^ sal
            for b in texto.utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }
            bytes.append(contentsOf: [UInt8(h >> 24 & 0xFF), UInt8(h >> 16 & 0xFF),
                                      UInt8(h >> 8 & 0xFF), UInt8(h & 0xFF)])
        }
        return UUID(uuid: (bytes[0], bytes[1], bytes[2], bytes[3],
                           bytes[4], bytes[5], bytes[6], bytes[7],
                           bytes[8], bytes[9], bytes[10], bytes[11],
                           bytes[12], bytes[13], bytes[14], bytes[15]))
    }

    /// `hashValue` do Swift é aleatório por processo — não serve para disco.
    /// FNV-1a de 32 bits sobre o UTF-8 do nome, sempre positivo.
    public static func idEstavel(_ nome: String) -> Int {
        var h: UInt32 = 2_166_136_261
        for b in nome.utf8 { h = (h ^ UInt32(b)) &* 16_777_619 }
        return Int(h & 0x7FFF_FFFF)
    }

    public static func agoraMs() -> Int64 { Int64(Date().timeIntervalSince1970 * 1000) }
}

// MARK: - Comandos vindos de fora do app

/// O que o botão viu: qual sessão, e em que ponto da história dela.
public struct Marcador: Codable, Equatable {
    public let sessaoId: String
    public let relogio: Int
    public init(sessaoId: String, relogio: Int) {
        self.sessaoId = sessaoId
        self.relogio = relogio
    }
}

/// As quatro coisas que um botão de tela bloqueada pode pedir.
///
/// São poucas de propósito. O fim do descanso NÃO está aqui — ele não é um
/// comando, é uma consequência do relógio (ver `sincronizado(agora:)`). Só
/// entram nesta lista as ações do DEDO DA PESSOA, que são serializadas por ela
/// e por isso não competem entre si.
public enum ComandoDeTreino: Equatable {
    case concluirSerie(Marcador)
    case pularDescanso(Marcador)
    case pedirEncerrar(Marcador)
    case confirmarEncerrar(Marcador)
    /// [09/09] Muda o TOTAL de séries do exercício ATUAL, só nesta sessão.
    ///
    /// Pedido do Assis: "temos opção de alterar reps e peso, mas é preciso
    /// poder alterar isso também". Entra como comando, e não como escrita
    /// direta na View, porque o total é o denominador que a tela bloqueada
    /// publica ("Série 2 de 4") — mudá-lo pela View deixaria o card mentindo.
    case ajustarSeries(Marcador, novoTotal: Int)

    public var marcador: Marcador {
        switch self {
        case .concluirSerie(let m), .pularDescanso(let m),
             .pedirEncerrar(let m), .confirmarEncerrar(let m): return m
        case .ajustarSeries(let m, _): return m
        }
    }

    /// Só diagnóstico, para `ultimoEditor`.
    public var nome: String {
        switch self {
        case .concluirSerie:     return "concluirSerie"
        case .pularDescanso:     return "pularDescanso"
        case .pedirEncerrar:     return "pedirEncerrar"
        case .confirmarEncerrar: return "confirmarEncerrar"
        case .ajustarSeries:     return "ajustarSeries"
        }
    }
}

public enum ResultadoDaAplicacao: Equatable {
    /// Mudou. Grave este valor.
    case aplicado(TreinoEmCurso)
    /// O treino acabou por pedido confirmado da pessoa. Apague a sessão.
    case encerrado
    /// Toque duplo, ou botão de um estado que já não existe. NÃO grave nada.
    case jaAplicado
    /// A janela de 5 s do "Encerrar?" venceu. NÃO encerre.
    case pedidoExpirado
    /// Atividade órfã de um treino anterior. NÃO grave nada.
    case sessaoErrada
    /// O treino já tinha acabado. NÃO invente sessão.
    case semSessao
}

/// Aplica um comando sobre o estado LIDO DO DISCO.
///
/// ═══════════════════════════════════════════════════════════════════════════
/// PURA DE PROPÓSITO. Foundation só, `agora` injetável, nenhum UserDefaults,
/// nenhum ActivityKit. É o que permite ao arnês encenar dois escritores em
/// memória e ao `mutacao_treino_aovivo.sh` reprovar cada garantia.
///
/// ═══════════════════════════════════════════════════════════════════════════
/// A ORDEM DAS GUARDAS, E POR QUE CADA UMA EXISTE
///
///   1. sem sessão            → `.semSessao`     a atividade sobreviveu ao
///                                               treino; não invente sessão
///   2. sessaoId diferente    → `.sessaoErrada`  botão de um treino de ontem
///   3. relógio ≠ o do disco  → `.jaAplicado`    ☠️ É AQUI QUE O TOQUE DUPLO
///                                               MORRE. Dois toques carregam o
///                                               MESMO marcador; o primeiro
///                                               aplica e incrementa, o segundo
///                                               já não bate. Uma série
///                                               avançada, não duas.
///
/// Repare que a guarda 3 é `≠` e não `<`: um comando com relógio MAIOR que o do
/// disco vem de um futuro que não existe (estado publicado que nunca foi
/// gravado). Recusar é a única resposta segura — aplicar seria confiar num
/// número que nenhuma escrita produziu.
///
/// ⚠️ ISTO NÃO É COMPARE-AND-SET ENTRE PROCESSOS. `UserDefaults` não tem.
/// Se os dois processos lessem e gravassem no mesmo instante, a segunda
/// gravação venceria. Aceito, e declarado, porque: as mutações são só do dedo
/// da pessoa; tela bloqueada e app não ficam visíveis ao mesmo tempo; e o
/// `.jaAplicado` troca o resultado ruim ("avançou duas séries") pelo inócuo
/// ("não avançou uma vez"). Se um dia não bastar, o caminho é arquivo com
/// escrita atômica e lock — não `UserDefaults`.
public func aplicar(_ comando: ComandoDeTreino,
                    sobre atual: TreinoEmCurso?,
                    agora: Int64,
                    editor: String = "app") -> ResultadoDaAplicacao {
    guard let atual else { return .semSessao }
    let m = comando.marcador
    guard m.sessaoId == atual.sessaoId else { return .sessaoErrada }
    guard m.relogio == atual.relogioDeEdicao else { return .jaAplicado }

    var novo: TreinoEmCurso
    switch comando {
    case .concluirSerie:
        novo = atual.completandoSerie(agora: agora)
    case .pularDescanso:
        novo = atual.pulandoDescanso()
    case .ajustarSeries(_, let novoTotal):
        novo = atual.ajustandoSeriesDoAtual(para: novoTotal)
    case .pedirEncerrar:
        novo = atual
        novo.confirmandoEncerrarDesde = agora
    case .confirmarEncerrar:
        // A janela é DERIVADA, então um widget parado pode mandar a confirmação
        // depois de o rótulo já ter voltado a "Encerrar" na tela. Sem esta
        // guarda o treino da pessoa acabaria por um toque que ela deu num
        // botão que já não dizia "Encerrar?".
        guard atual.pedidoDeEncerrarAtivo(agora: agora) else { return .pedidoExpirado }
        return .encerrado
    }

    // Qualquer ação que não seja pedir encerrar DESARMA o pedido pendente:
    // quem tocou "Encerrar" e mudou de ideia concluindo uma série não pode
    // ficar com o gatilho armado.
    if case .pedirEncerrar = comando {} else { novo.confirmandoEncerrarDesde = nil }

    novo.relogioDeEdicao = atual.relogioDeEdicao + 1
    novo.ultimaEdicaoEm = agora
    novo.ultimoEditor = editor
    return .aplicado(novo)
}

/// Decodifica item a item sem derrubar a lista — a mesma `Tolerante<T>` de
/// `RegistroDeSeries.swift`, repetida aqui porque é `private` lá.
private struct Tolerante<T: Decodable>: Decodable {
    let valor: T?
    init(from decoder: Decoder) throws { valor = try? T(from: decoder) }
}
