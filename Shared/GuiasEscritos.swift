// GuiasEscritos.swift
//
// Card "Guias" da aba Práticas — 10 guias ESCRITOS, para a pessoa LER.
//
// ⚠️ SÃO TEXTO, NÃO ÁUDIO.
//
// Esclarecimento do Assis em 22/09/2026: "Mas os guias sao escritos e nao
// falados." A pessoa LÊ o guia e pratica sozinha — antes, ou durante.
// Não há narração, não há .m4a, não há TTS, não há upload por gsutil.
// Consequência prática: ZERO gate humano. Isto entra no build sem depender
// de ninguém gravar nada.
//
// ⚠️ ESTE ARQUIVO NÃO ENCOSTA NAS 30 MEDITAÇÕES.
// Escopo definido por ele: "Não tem que mexer nada nas meditações, deixa elas
// como estão." Por isso: modelo próprio, view própria, zero import ou extensão
// de `MeditationDay`, `MeditationDay.all30Days` ou `GuidedMeditationEngine`.
// A trilha continua sendo 30 dias, e os guias não somam a esse número.
//
// ⚠️ POR QUE O REGISTRO É DIFERENTE DE UM ROTEIRO FALADO:
// Roteiro falado é imperativo contínuo com pausas e repetição — "agora
// respire... sinta o peso... e solte". Repetição é recurso quando se OUVE;
// na página vira encheção. Guia escrito explica e instrui: para que serve,
// como se faz, o que costuma acontecer, e o que ajustar quando não funciona.
// O texto também permite o que o áudio não permite: dizer POR QUE a técnica
// funciona, dar variações, e deixar a pessoa reler um trecho.
//
// ORIGEM DO CONTEÚDO (registro para auditoria futura):
// Obra original, escrita em 22/09/2026. Replica TÉCNICAS de domínio comum —
// relaxamento progressivo (Jacobson, anos 1920), contagem descendente
// (hipnose clínica, yoga nidra), vocalização sustentada na expiração
// (bhramari), deixar de lado antes de praticar, atenção aberta ao espaço.
// Técnica e método não têm direito autoral.
// NÃO há marca, nomenclatura, sequência distintiva nem paráfrase de material
// de terceiro. Nenhuma ocorrência de Hemi-Sync, Gateway, Focus + número ou
// Wave, nem de dispositivo nomeado por terceiro. Dossiê completo em
// `guias_meditacao_20260922/` na raiz do projeto.
//
// ⚠️ CONFORMIDADE — `CLAUDE.md` regra 3.1:
// Descrever o BENEFÍCIO é permitido (decisão do Assis, 22/09/2026).
// Proibido: cura, tratamento, diagnóstico, "comprovado/cientificamente/
// clinicamente" e afirmação de mudança fisiológica mensurável.
// ⚠️ Atenção especial no campo `porQueFunciona`: ele explica o mecanismo em
// termos de ATENÇÃO e COMPORTAMENTO — o que a pessoa faz e consegue conferir
// sozinha — nunca em termos de ondas cerebrais, hormônio, nervo ou órgão.
// Todos os textos deste arquivo estão na lista do checador A15 em
// `AuditoriaBloqueadores.swift`.

import Foundation

// MARK: - Grupo

/// Os dois eixos do card. A separação não é cosmética: quem procura ajuda no
/// meio de um aperto não pode topar primeiro com um guia de 14 minutos.
enum GrupoGuia: String, CaseIterable, Identifiable {
    case momento = "Para o momento"
    case fundo   = "Ir fundo"

    var id: String { rawValue }

    var legenda: String {
        switch self {
        case .momento: return "De 3 a 10 minutos, para o que está acontecendo agora"
        case .fundo:   return "De 9 a 14 minutos, para quando você tem tempo"
        }
    }

    var icone: String {
        switch self {
        case .momento: return "bolt.heart"
        case .fundo:   return "arrow.down.circle"
        }
    }
}

// MARK: - Modelo

struct GuiaEscrito: Identifiable, Equatable {

    /// ⚠️ Prefixo `guia_` de propósito: nunca colide com `meditation_NN`.
    let id: String
    let titulo: String
    let subtitulo: String

    /// Cartão de abertura — a situação concreta em que a pessoa recorre a ele.
    let paraQueServe: String

    let tempoMinutos: Int
    /// Postura, olhos, lugar. O que a pessoa precisa antes de começar.
    let preparo: String

    /// Passos numerados. Claros, sem enfeite, na ordem de execução.
    let passos: [String]

    /// O que o texto permite e o áudio não: explicar o mecanismo.
    /// ⚠️ Em termos de atenção e comportamento. Nunca de fisiologia.
    let porQueFunciona: String

    /// ⚠️ O campo que separa guia honesto de texto motivacional.
    /// Inclui o desconforto, a distração, o sono, o "não senti nada".
    let oQueCostumaAcontecer: String

    /// Ajustes concretos para quando não funciona.
    let quandoNaoFunciona: String

    /// Variações — outra coisa que só o texto permite.
    let variacoes: String?

    let grupo: GrupoGuia
    let gratuito: Bool

    static func == (l: GuiaEscrito, r: GuiaEscrito) -> Bool { l.id == r.id }
}

// MARK: - Catálogo

enum CatalogoGuias {

    /// Os 10 do build. Dois ficam em reserva (`A raiva chegou`,
    /// `Duro demais com você`) até o Assis ler o tom — são os mais delicados.
    static let todos: [GuiaEscrito] = [
        tresMinutos, peitoAperta, antesDoDia, naoDependeDeVoce, antesDeDormir,
        mesaDaEntrada, somQueVoceFaz, quartoMaior, descer, corpoPesa
    ]

    static func doGrupo(_ g: GrupoGuia) -> [GuiaEscrito] {
        todos.filter { $0.grupo == g }
    }

    /// Consumido pelo checador A15 em `AuditoriaBloqueadores.swift`.
    static var todosOsTextos: [String] {
        todos.flatMap { g -> [String] in
            var t = [g.titulo, g.subtitulo, g.paraQueServe, g.preparo,
                     g.porQueFunciona, g.oQueCostumaAcontecer, g.quandoNaoFunciona]
            t.append(contentsOf: g.passos)
            if let v = g.variacoes { t.append(v) }
            return t
        }
    }

    // MARK: 1. Três minutos e nada mais — GRÁTIS

    static let tresMinutos = GuiaEscrito(
        id: "guia_tres_minutos",
        titulo: "Três minutos e nada mais",
        subtitulo: "Quando você não tem tempo para mais nada",
        paraQueServe: "Para o intervalo que você consegue arrancar do dia e mais nada: entre duas reuniões, no carro antes de entrar em casa, na fila. É o guia mais curto daqui, e foi feito para ser usado em pé, de olhos abertos, num lugar qualquer.\n\nNão é uma versão reduzida de uma prática maior. É uma prática inteira que dura três minutos.",
        tempoMinutos: 3,
        preparo: "Em pé ou sentado, como você estiver. Olhos abertos ou fechados, tanto faz. Não precisa de lugar silencioso.",
        passos: [
            "Sinta os pés no chão. Não mude a postura — só repare que o chão está ali e que ele sustenta você sem que você faça nada.",
            "Repare nas mãos. Onde elas estão? Seguram alguma coisa? Estão fechadas? Solte um pouco, sem forçar.",
            "Respire três vezes, contando. Na primeira, puxe o ar sem pressa e solte mais devagar do que puxou.",
            "Na segunda, deixe os ombros descerem junto com o ar que sai.",
            "Na terceira, solte tudo e não puxe imediatamente — espere o corpo pedir.",
            "Antes de voltar, note uma coisa: o que estava esperando por você continua esperando. Nada se resolveu. E ainda assim você parou."
        ],
        porQueFunciona: "Três respirações contadas dão à atenção uma tarefa pequena e verificável. Isso importa mais do que parece: quando alguém manda você relaxar, não há nada para fazer com a instrução, e a mente continua onde estava. Quando há uma conta — três, com a saída mais longa que a entrada — existe algo concreto para acompanhar, e acompanhar é o que tira a atenção do ciclo em que ela estava presa.\n\nO limite de três também é proposital. É curto o bastante para você não negociar consigo mesmo se vale a pena começar.",
        oQueCostumaAcontecer: "Na maior parte das vezes, nada de especial. Você termina os três minutos parecido com quem começou, e isso não é falha — é o resultado normal.\n\nÀs vezes aparece irritação: uma vozinha dizendo que isso é perda de tempo e que você deveria estar resolvendo o que precisa resolver. Ela aparece com mais força justamente nos dias em que você mais precisa parar.\n\nE às vezes, ao soltar os ombros, você descobre o quanto eles estavam subidos. Essa descoberta é o mais útil que os três minutos costumam entregar.",
        quandoNaoFunciona: "Se três respirações parecem pouco e você termina com a sensação de que não começou, faça seis — mas conte. A conta é o exercício, não o número.\n\nSe você não consegue nem começar porque a cabeça está a mil, pule a respiração e fique só no passo 1: os pés no chão, por trinta segundos. É o único passo que não depende de a mente cooperar.",
        variacoes: "Sem fechar os olhos e sem ninguém perceber: faça tudo olhando para um ponto fixo à sua frente. Funciona em reunião, em sala de espera e no transporte.",
        grupo: .momento,
        gratuito: true
    )

    // MARK: 2. Quando o peito aperta — GRÁTIS

    // ⚠️ O parágrafo final de `quandoNaoFunciona` é acolhimento e
    // encaminhamento — `CLAUDE.md` 3.2. NÃO REMOVER numa futura edição.
    static let peitoAperta = GuiaEscrito(
        id: "guia_peito_aperta",
        titulo: "Quando o peito aperta",
        subtitulo: "Para os momentos em que tudo vem de uma vez",
        paraQueServe: "Para o momento em que tudo chega junto e o corpo reage antes de você entender por quê: o peito fecha, a respiração encurta, o pensamento acelera.\n\nEste guia não pede que você relaxe. Quando aperta, relaxe é a palavra mais inútil que existe — é um comando sem instrução. O que ele faz é te dar duas coisas concretas para fazer com o corpo enquanto passa.",
        tempoMinutos: 5,
        preparo: "Onde você estiver. Sentado é melhor, mas em pé serve. Olhos abertos — neste guia, fechar os olhos costuma piorar.",
        passos: [
            "Olhe em volta e encontre três coisas. Não precisa nomear em voz alta, não precisa que sejam especiais. Só encontre: uma, duas, três.",
            "Encoste a mão em alguma coisa com textura — a mesa, o tecido da calça, a parede. Passe o dedo nela e repare em como é.",
            "Agora a respiração, e aqui está o ponto: não tente puxar mais ar. Puxe como der.",
            "Alongue só a saída. Solte o ar mais devagar do que puxou, como se estivesse embaçando um vidro bem devagar.",
            "Repita quatro vezes. Na última, quando soltar, deixe o queixo amolecer.",
            "Não tente fazer o aperto ir embora. A tarefa aqui é atravessar, não resolver."
        ],
        porQueFunciona: "Os dois primeiros passos servem para uma coisa só: trazer a atenção para o que existe agora. O aperto quase sempre mora no que pode acontecer — a conversa que vem, a conta que vence, o exame que não saiu. A textura de um tecido não mora no futuro. Ela é chata, é concreta, e é exatamente por isso que funciona como âncora.\n\nO terceiro e o quarto passos existem porque quando a respiração está curta, a instrução respire fundo é difícil de cumprir e a tentativa costuma aumentar a sensação de sufoco. Alongar a saída é fácil de fazer mesmo com pouco ar — e é verificável: você sabe se a saída foi mais longa que a entrada. Ter algo verificável para fazer é o que dá à atenção um lugar para ir.",
        oQueCostumaAcontecer: "O aperto raramente some. O mais comum é ele continuar ali e você conseguir ficar do lado dele — o que já é diferente de estar dentro dele.\n\nÉ comum sentir irritação com o próprio guia no meio do caminho, ou vontade de fechar o app. Também é comum a respiração ficar ainda mais curta nas duas primeiras tentativas antes de começar a alongar.\n\nAlgumas pessoas sentem um tremor ou uma vontade de chorar quando o queixo afrouxa. É uma reação comum quando algo que estava sendo segurado deixa de ser segurado.",
        quandoNaoFunciona: "Se contar a respiração está deixando pior, pare de contar e fique só nos passos 1 e 2 — as três coisas e a textura — pelo tempo que precisar. Eles funcionam sozinhos.\n\nSe você não consegue ficar parado, ande. Ande e conte os passos. O princípio é o mesmo: dar à atenção uma tarefa simples e verificável.\n\nE uma coisa que este guia não pode fazer por você: se isso vem acontecendo com frequência, vale conversar com alguém de confiança. Um profissional de saúde consegue ajudar de um jeito que um texto não consegue.",
        variacoes: "Se estiver num lugar público e não puder olhar em volta sem parecer estranho: faça o passo 2 sozinho, com a mão no bolso, na costura da roupa. Ninguém vê.",
        grupo: .momento,
        gratuito: true
    )

    // MARK: 3. Antes do dia começar

    static let antesDoDia = GuiaEscrito(
        id: "guia_antes_do_dia",
        titulo: "Antes do dia começar",
        subtitulo: "Cinco minutos para escolher como entrar no dia",
        paraQueServe: "Para a primeira meia hora depois de acordar, antes de olhar o telefone. É uma prática de preparo: você imagina o que pode dar errado hoje, separa o que está na sua mão do que não está, e escolhe quem quer ser enquanto atravessa.\n\nÉ o guia com mais chance de virar hábito, porque tem hora marcada — acordar.",
        tempoMinutos: 6,
        preparo: "Sentado, de preferência fora da cama. Costas apoiadas, pés no chão. Cinco minutos antes do telefone.",
        passos: [
            "Repare no corpo recém-acordado. Algumas partes ainda estão moles, outras já estão tensas. Não conserte nada — só repare.",
            "Respire três vezes sem contar nada, só para chegar por inteiro.",
            "Pergunte: o que hoje pode dar errado? Deixe vir uma coisa só — a primeira que aparecer costuma ser a certa.",
            "Olhe para ela sem resolver. Ela já está aqui dentro, e você continua inteiro.",
            "Pergunte: dessa coisa, o que depende de mim? O que o outro vai decidir, não depende. O trânsito, não. O seu tom de voz, a hora de sair, a sua resposta — sim.",
            "Pergunte a última: quem eu estou escolhendo ser hoje? Não o que você vai fazer. Quem você vai ser enquanto faz.",
            "Escolha uma palavra: paciente, firme, presente, generoso. Uma que seja verdadeira hoje, não uma que soe bonita.",
            "Guarde a palavra. Ela é para a hora em que você mais precisar dela."
        ],
        porQueFunciona: "Imaginar o que pode dar errado parece pessimismo e é o contrário. Quem já imaginou a chuva sai com guarda-chuva e não passa o dia com raiva do céu. O efeito não é evitar o problema — é tirar dele o elemento surpresa, que é o que costuma transformar um contratempo em um dia estragado.\n\nMarco Aurélio começava as manhãs assim, listando o que provavelmente ia dar errado, para que nada disso o pegasse desprevenido.\n\nA última pergunta é a que sustenta o resto. Quase tudo que planejamos de manhã é uma lista de tarefas, e tarefas dependem do mundo cooperar. Quem você vai ser não depende — é a única parte do dia que continua sua mesmo quando tudo sai errado.",
        oQueCostumaAcontecer: "Na terceira pergunta, é comum a cabeça despejar cinco problemas de uma vez em vez de um. Escolha o primeiro e deixe os outros para depois — eles voltam sozinhos.\n\nNos primeiros dias, a palavra que você escolhe some até o café. Isso é esperado. O ganho não vem da palavra que você lembra, vem do hábito de escolher uma.\n\nE em alguns dias você vai perceber que a coisa que pode dar errado já deu — ela é sobre ontem, não sobre hoje. Vale reparar quando isso acontece.",
        quandoNaoFunciona: "Se você não consegue fazer fora da cama, faça na cama — mas sentado, não deitado. Deitado o guia vira cochilo.\n\nSe as três perguntas são demais para a sua manhã, faça só a última. Ela é a que carrega o dia.\n\nSe a palavra nunca volta durante o dia, escreva ela em algum lugar que você vai ver: o papel de parede, um bilhete no monitor. O guia não exige memória.",
        variacoes: "Versão de dois minutos: pule os passos 1 e 2, vá direto às três perguntas. Perde profundidade, mantém a estrutura.",
        grupo: .momento,
        gratuito: false
    )

    // MARK: 4. O que não depende de você

    static let naoDependeDeVoce = GuiaEscrito(
        id: "guia_nao_depende",
        titulo: "O que não depende de você",
        subtitulo: "Para soltar o que nunca foi seu para carregar",
        paraQueServe: "Para quando alguma coisa está pesando e você não consegue parar de girar em torno dela: uma decisão que não é sua, uma resposta que não chega, um resultado que você não controla.\n\nÉ o guia mais reutilizável daqui. Serve para trabalho, família, saúde de alguém, espera de notícia. Sempre que a fonte do cansaço for estar carregando peso do lado errado da linha.",
        tempoMinutos: 8,
        preparo: "Sentado, numa posição que você consiga sustentar por oito minutos. Papel e caneta ajudam, mas não são necessários.",
        passos: [
            "Traga uma coisa só — a que está mais pesada agora. Não a lista inteira.",
            "Repare onde ela mora no corpo quando você pensa nela. Peito, estômago, ombros, mandíbula.",
            "Agora separe, item por item. Comece pelo que NÃO depende de você.",
            "O que a outra pessoa vai decidir: não depende. O que já aconteceu: não depende, nem um segundo dele. O que os outros vão pensar: não depende. Se vai dar certo no fim: não depende — você pode fazer tudo bem feito e ainda assim não dar.",
            "Pare e confira o corpo. Alguma coisa afrouxou, ou apertou mais? As duas respostas são honestas.",
            "Agora o outro lado. O que você vai fazer amanhã de manhã: depende. O tom com que vai falar: depende. O que aceita e o que recusa: depende. Quem você vai ser enquanto isso não se resolve: depende inteiramente.",
            "Escolha UMA ação que dependa só de você. Pequena de verdade: uma mensagem, uma pergunta, uma hora de sono.",
            "Essa ação é a sua parte da linha. O resto continua lá, e continua não sendo seu."
        ],
        porQueFunciona: "O cansaço de carregar o que não é seu não vem do esforço — vem da repetição. Um problema que depende de você é pensado uma vez e vira plano. Um problema que não depende volta indefinidamente, porque não há nada para fazer com ele e a mente não tem como encerrar o assunto.\n\nSeparar em duas colunas não muda a situação. Muda o que a mente faz com ela: o que está de um lado vira ação, e o que está do outro para de pedir solução.\n\nEpicteto dizia que não é o que acontece com você, mas como você responde, que importa. Soa como frase de parede até o dia em que você precisa usar.",
        oQueCostumaAcontecer: "O passo 5 costuma surpreender: muita gente aperta mais, em vez de afrouxar. Soltar às vezes assusta mais do que segurar, porque segurar dá a sensação de estar fazendo alguma coisa.\n\nÉ comum descobrir, no passo 6, que a coluna do que depende de você é menor do que você gostaria — e maior do que você achava.\n\nE é muito comum querer colocar na coluna errada. Convencer alguém, por exemplo, parece depender de você. Não depende: o que depende é o que você diz, não o que o outro entende.",
        quandoNaoFunciona: "Se você não consegue separar mentalmente, escreva. Duas colunas no papel. A escrita força a decisão que a cabeça consegue adiar.\n\nSe tudo parece cair na coluna do que não depende de você, olhe menor: não a situação inteira, mas as próximas 24 horas dela. Sempre há algo.\n\nSe a coisa volta minutos depois de terminar o guia, isso não é falha — é o normal. A prática não é fazer o pensamento parar de vir; é ter para onde levá-lo quando vier.",
        variacoes: "Versão relâmpago, para usar no meio do dia: uma pergunta só, isso depende de mim? Se não, volte ao que estava fazendo. Se sim, qual é a próxima ação?",
        grupo: .momento,
        gratuito: false
    )

    // MARK: 5. Antes de dormir

    // ⚠️ Não promete sono, não fala em insônia, não sugere quantas horas
    // dormir e não menciona dado de saúde do aparelho. Fecha o dia.
    static let antesDeDormir = GuiaEscrito(
        id: "guia_antes_de_dormir",
        titulo: "Antes de dormir",
        subtitulo: "Para fechar o dia e soltar o corpo",
        paraQueServe: "Para as noites em que o corpo está na cama e a cabeça continua no dia. Solta o corpo de cima a baixo e depois fecha o dia com três perguntas curtas — o suficiente para a mente ter a sensação de que o assunto foi encerrado e pode ser deixado.\n\nLeia o guia uma vez antes de deitar. Depois você consegue fazer de memória, no escuro.",
        tempoMinutos: 10,
        preparo: "Deitado, já na posição em que você vai dormir. Travesseiro ajeitado antes de começar. Luz apagada.",
        passos: [
            "Sinta o colchão recebendo o peso. Não é você que se segura na cama — é ela que segura você.",
            "Solte a testa. Ela passou o dia franzida sem ninguém mandar.",
            "Solte a mandíbula. Afaste os dentes de leve; a boca pode ficar entreaberta.",
            "Deixe os ombros descerem na direção dos pés.",
            "Abra os dedos das mãos devagar e deixe caírem como caírem.",
            "Solte a barriga. Sem segurar — ninguém está olhando.",
            "Deixe as pernas pesadas e os pés longe.",
            "Agora as três perguntas. Primeira: o que foi bom hoje? Não precisa ser grande — um café, uma frase de alguém, cinco minutos em que você esqueceu do resto.",
            "Segunda: o que foi difícil? Deixe aparecer, mas não resolva agora. A noite é péssima conselheira e você sabe disso.",
            "Terceira: o que fica para amanhã? Nomeie e deixe do lado de fora. Amanhã tem você inteiro; hoje já não tem.",
            "A partir daqui não acompanhe mais nada. Se o pensamento voltar, deixe — ele vai e volta sozinho."
        ],
        porQueFunciona: "A ordem importa. O corpo vem primeiro porque é a parte que obedece: você consegue soltar a mandíbula por decisão, e não consegue parar de pensar por decisão. Começar pelo que obedece dá à noite uma pequena vitória antes da parte difícil.\n\nAs três perguntas existem porque a cabeça que não desliga costuma estar tentando fechar assuntos abertos. Nomear o que foi difícil e o que fica para amanhã dá a esses assuntos um lugar — e assunto com lugar para de pedir atenção com a mesma insistência.\n\nSêneca escrevia à noite revendo o próprio dia, não para se punir, mas para não carregar o dia seguinte com o peso do anterior.",
        oQueCostumaAcontecer: "Muita gente não chega ao fim acordada. Tudo bem — não há nada para completar.\n\nA segunda pergunta às vezes abre mais do que fecha, e você passa dez minutos remoendo o que foi difícil. Se acontecer, não force: volte ao corpo, solte a mandíbula de novo, e pule para a terceira pergunta.\n\nNas primeiras noites é comum sentir que soltar a barriga é constrangedor mesmo sozinho no escuro. Isso passa.",
        quandoNaoFunciona: "Se a cabeça está acelerada demais para as perguntas, faça só os passos 1 a 7 — o corpo — e pare ali. É um guia completo por si só.\n\nSe você está há muito tempo na cama sem dormir e o guia virou mais uma tentativa frustrada, levante. Ficar na cama tentando transforma a cama em lugar de tentativa. Leia outra coisa em luz baixa e volte quando o corpo pedir.\n\nSe a terceira pergunta te deixa mais ligado porque você começa a planejar, escreva a resposta num papel ao lado da cama em vez de pensar nela.",
        variacoes: "Se você dorme acompanhado e não quer luz: leia o guia antes de deitar e faça de memória. A ordem é fácil de guardar — de cima para baixo no corpo, depois as três perguntas.",
        grupo: .momento,
        gratuito: false
    )

    // MARK: 6. A mesa da entrada

    static let mesaDaEntrada = GuiaEscrito(
        id: "guia_mesa_da_entrada",
        titulo: "A mesa da entrada",
        subtitulo: "Largar o que está pesando antes de começar",
        paraQueServe: "Para quem diz que não consegue meditar porque a cabeça não para. Essa é a queixa mais comum que existe, e quase sempre a resposta que se dá é tente ignorar os pensamentos — que não funciona, porque ignorar é uma tarefa impossível de executar.\n\nAqui a proposta é outra: em vez de lutar contra a lista, você a esvazia de propósito, antes de começar. Funciona como preparo para qualquer outra prática — ou sozinho, quando a cabeça está cheia demais.",
        tempoMinutos: 9,
        preparo: "Sentado, olhos fechados. Serve em qualquer lugar razoavelmente calmo.",
        passos: [
            "Imagine a entrada da sua casa — a sua mesmo, com o que tem nela. Encontre o lugar onde você larga a chave quando chega.",
            "Traga a primeira coisa que está ocupando espaço. A que está mais alta agora.",
            "Dê a ela um nome curto. Três palavras bastam: a conversa com fulano, o dinheiro do mês, o exame de sexta.",
            "Largue na mesa. Sem resolver, sem decidir nada sobre ela. Só o nome, e na mesa.",
            "Traga a próxima. Nome curto, e na mesa.",
            "Continue até parar de vir. Não tenha pressa e não tenha vergonha do tamanho da pilha.",
            "Se aparecer uma que você não quer largar — que parece urgente demais — repare: ela vai continuar ali quando você voltar. Você não está abandonando nada, está pedindo trinta minutos.",
            "Olhe a pilha de longe. Tudo o que estava dentro da cabeça está do lado de fora dela.",
            "Repare no tamanho: a pilha é grande, mas é finita."
        ],
        porQueFunciona: "O último passo é o mais importante e o menos óbvio. Dentro da cabeça, uma lista de preocupações não tem tamanho — ela parece infinita porque cada item volta três, quatro, dez vezes, e cada volta conta como novo. Nomear e colocar do lado de fora faz a lista terminar. Ela pode ser longa, mas acaba, e saber que acaba muda como ela pesa.\n\nDar nome curto também faz trabalho: um problema sem nome ocupa espaço indefinido; nomeado em três palavras, ele fica do tamanho de três palavras.\n\nE a imagem é doméstica de propósito. A mesa da entrada é um gesto que você já faz sem pensar, todos os dias — usar um gesto que o corpo conhece economiza o esforço de aprender uma imagem nova.",
        oQueCostumaAcontecer: "É comum a mesma preocupação voltar duas ou três vezes durante o exercício. Largue de novo, com o mesmo nome. Voltar não significa que não funcionou.\n\nMuita gente se surpreende com o que aparece: a pilha raramente tem os itens que você esperava. O que está mais alto costuma ser algo pequeno e antigo, não o problema grande e óbvio.\n\nE alguns itens se recusam a ser largados. Normalmente são os que envolvem outra pessoa esperando uma resposta sua. Esses valem uma anotação depois do guia.",
        quandoNaoFunciona: "Se nada vem, não force — cabeça vazia também acontece, e não é fracasso. Fique dois minutos na imagem da entrada e encerre.\n\nSe vem demais e você sente que a pilha não vai terminar nunca, ponha um limite: sete itens, e encerre. O objetivo não é esvaziar tudo, é sair do modo em que cada item volta infinitas vezes.\n\nSe a imagem da casa não funciona para você, troque: um banco de praça, o porta-luvas do carro, uma gaveta. O que importa é ser um lugar real que você conhece.",
        variacoes: "Versão escrita: em vez de imaginar, escreva os nomes curtos numa folha e vire a folha para baixo no fim. Para algumas pessoas o gesto físico funciona melhor que a imagem.",
        grupo: .fundo,
        gratuito: false
    )

    // MARK: 7. O som que você faz

    // ⚠️ O aviso de que a pessoa vai emitir som está em `paraQueServe` E em
    // `preparo`, de propósito: sem ele, alguém abre no ônibus e desiste.
    // ⚠️ `porQueFunciona` fala do que a pessoa SENTE (vibração, atenção).
    // Nenhuma afirmação sobre nervo, órgão, hormônio ou cérebro.
    static let somQueVoceFaz = GuiaEscrito(
        id: "guia_som_que_voce_faz",
        titulo: "O som que você faz",
        subtitulo: "Usar a própria voz para soltar o corpo",
        paraQueServe: "Para a tensão que mora na garganta, no maxilar e nos ombros e que não sai só respirando. É a única prática daqui em que você não fica em silêncio: você produz som, com a boca fechada, e sente a vibração no peito.\n\nÉ também a mais portátil de todas — depois de aprender, você não precisa de aplicativo nenhum para fazer.",
        tempoMinutos: 10,
        preparo: "Sentado, costas de pé — não duras, de pé. Uma mão no peito. ⚠️ Você vai emitir som: escolha um lugar onde isso seja confortável.",
        passos: [
            "Coloque uma mão no peito e respire uma vez, sem esforço, só para chegar.",
            "Na próxima saída de ar, deixe sair um som de boca fechada — um mmm simples, do jeito que sair. Não é canto e não precisa ser afinado.",
            "Repita e repare nos lábios: eles coçam um pouco.",
            "Repita e repare na mão: o peito treme junto. O som não está só na garganta.",
            "Agora faça seis seguidas, sem parar para pensar. Solte cada uma até o ar acabar, puxe, e comece a próxima.",
            "Pare e fique em silêncio por meio minuto. Repare que este silêncio é diferente do de antes.",
            "Faça mais seis, desta vez mais graves, se a sua voz deixar. Deixe o som descer na direção da barriga.",
            "Encerre em silêncio e fique nele por um minuto. O silêncio é a segunda metade do exercício."
        ],
        porQueFunciona: "Duas coisas acontecem ao mesmo tempo, e as duas você consegue conferir sozinho.\n\nA primeira: emitir som alonga a expiração sem que você precise controlar a respiração. Enquanto há som, há ar saindo — a saída fica longa por consequência, não por esforço. É mais fácil do que contar.\n\nA segunda: a vibração dá à atenção um lugar físico para ficar, e um lugar que muda conforme você muda o tom. Mais agudo sobe para o rosto; mais grave desce para o peito. Isso torna a atenção mais fácil de manter do que numa respiração silenciosa, que é sempre igual.\n\nA técnica é antiga e existe em várias tradições, com nomes diferentes. Não é invenção de ninguém.",
        oQueCostumaAcontecer: "Vergonha, na primeira vez, mesmo sozinho em casa. É a reação mais comum e ela passa por volta da terceira ou quarta emissão.\n\nCoceira nos lábios e no nariz é normal e é sinal de que o som está no lugar certo.\n\nÀs vezes a voz falha ou o som sai trêmulo, especialmente se você estiver segurando choro. Não corrija — continue.\n\nE é comum terminar com a garganta mais solta e a sensação de ter feito algo físico, diferente das outras práticas.",
        quandoNaoFunciona: "Se você não pode fazer som onde está, dá para fazer quase mudo: boca fechada, som muito baixo, quase só a vibração. Perde intensidade, mantém o princípio.\n\nSe a garganta arranha, você está forçando. O som deve ser confortável — se dói ou raspa, baixe o volume e suba um pouco o tom.\n\nSe seis seguidas é muito e você fica tonto, faça três e descanse. Tontura leve acontece quando se solta mais ar do que se está acostumado; não force o ritmo.",
        variacoes: "No chuveiro funciona muito bem — o barulho da água cobre o som e o vapor deixa a garganta confortável. Muita gente adota essa versão e abandona as outras.",
        grupo: .fundo,
        gratuito: false
    )

    // MARK: 8. O quarto maior do que parecia

    static let quartoMaior = GuiaEscrito(
        id: "guia_quarto_maior",
        titulo: "O quarto maior do que parecia",
        subtitulo: "Abrir a atenção para tudo o que está em volta",
        paraQueServe: "Para quando a cabeça está estreita: você está girando em torno de um assunto só e tudo parece ter encolhido em volta dele.\n\nQuase toda prática de meditação estreita a atenção num ponto — a respiração, uma palavra, o corpo. Esta faz o contrário: abre. É a única daqui que termina com sensação de espaço em vez de sensação de calma.",
        tempoMinutos: 11,
        preparo: "Sentado ou deitado, olhos fechados. Um lugar com algum som ambiente — silêncio absoluto atrapalha este guia.",
        passos: [
            "Comece estreito, para depois abrir. Só a respiração, por um minuto.",
            "Agora o corpo inteiro de uma vez — não parte por parte, o contorno todo.",
            "Saia do corpo para o que encosta nele: a roupa, a cadeira, o ar na pele do rosto.",
            "Agora o som mais próximo de você, qualquer que seja.",
            "Agora o quarto inteiro. Quantos sons cabem nele? Não persiga nenhum — deixe chegarem.",
            "Agora além do quarto: a casa, o corredor, um cano, um motor de geladeira.",
            "Agora a rua. Um carro, uma voz longe, um cachorro, vento numa árvore que você não vê.",
            "Agora o som mais distante que o seu ouvido alcança.",
            "E agora tudo ao mesmo tempo. Não escolha, não separe: deixe perto e longe chegarem juntos, sem ordem.",
            "Para voltar, feche na ordem inversa: da rua para a casa, da casa para o quarto, do quarto para o corpo, do corpo para a respiração."
        ],
        porQueFunciona: "A audição é o único sentido que já está aberto de olhos fechados, e é o único que funciona em todas as direções ao mesmo tempo. Por isso ele serve para treinar atenção aberta: não há como olhar para trás, mas há como ouvir atrás.\n\nO efeito de espaço vem do passo 9. Sustentar vários sons simultâneos sem escolher nenhum é incompatível com ruminar — ruminar exige foco estreito, e a instrução de não escolher tira esse foco sem que você precise combater o pensamento diretamente.\n\nE há uma percepção que costuma ficar depois: a rua sempre esteve ali. O som distante estava acontecendo o tempo todo enquanto você pensava nas suas coisas. Nada apareceu — você é que abriu.",
        oQueCostumaAcontecer: "É comum a atenção grudar num som chato — uma obra, um vizinho, um alarme. Isso é o exercício, não a falha: o trabalho é deixar o som chato ser um entre vários, não expulsá-lo.\n\nAlgumas pessoas sentem um leve desconforto ao abrir, como se ficassem expostas. Se acontecer, volte um passo e fique no quarto.\n\nE é comum perceber sons que existem todo dia e que você nunca tinha ouvido. Essa é a parte que as pessoas mais comentam.",
        quandoNaoFunciona: "Se o ambiente é silencioso demais e não há o que ouvir, o guia não funciona bem. Abra uma janela, ou faça perto de uma rua.\n\nSe você fica tentando identificar cada som — o que é isso? de onde vem? — está fazendo o contrário do exercício. Identificar é estreitar. Deixe os sons serem não identificados.\n\nSe abrir para a rua te deixa agitado, faça a versão curta: pare no passo 5, no quarto, e volte.",
        variacoes: "Versão ao ar livre, sentado num banco de praça, olhos fechados: é mais fácil e mais rica. Se puder escolher, comece por ela.",
        grupo: .fundo,
        gratuito: false
    )

    // MARK: 9. Descer

    // ⚠️ Os números NÃO são estados de consciência, e isso é deliberado.
    // Numerar e nomear patamares de consciência é a marca registrada do
    // material de origem. Aqui o número é cadência — o mesmo papel que tem
    // quando alguém conta para você dormir. Cada degrau ancora numa sensação
    // física concreta, nunca num "nível". Não renomear para algo que soe a
    // patamar, e não acrescentar nome aos números.
    static let descer = GuiaEscrito(
        id: "guia_descer",
        titulo: "Descer",
        subtitulo: "Dez passos para ir mais fundo que o de costume",
        paraQueServe: "Para os dias em que sentar e respirar não está bastando — você faz a prática de sempre e termina do mesmo jeito que começou.\n\nA contagem descendente é uma das técnicas mais antigas para aprofundar relaxamento, e a razão de funcionar é simples: ela tira de você a decisão de quando ir mais fundo. Você só acompanha o número.",
        tempoMinutos: 13,
        preparo: "Deitado, acomodado de vez, em lugar onde ninguém vá te interromper por quinze minutos.",
        passos: [
            "Respire três vezes. Na terceira, deixe o corpo afundar um dedo no que estiver embaixo dele.",
            "Dez — sinta o peso do corpo todo apoiado. Nada a sustentar.",
            "Nove — o rosto. Solte a testa, solte o queixo.",
            "Oito — os ombros descem. Mais do que você acha que dá.",
            "Sete — os braços ficam distantes, como se estivessem um pouco mais longe do que estão.",
            "Seis — a respiração fica mais rasa sozinha. Deixe; ela sabe.",
            "Cinco — metade do caminho. Repare como você já está mais fundo do que no dez.",
            "Quatro — os sons do ambiente ficam mais distantes. Não some com eles; deixe ficarem longe.",
            "Três — as pernas ficam pesadas de um jeito bom.",
            "Dois — quase não é preciso fazer nada para se manter aqui.",
            "Um — chegou embaixo. Fique cinco minutos sem acompanhar nada.",
            "Para voltar, suba rápido: um, dois, três, o corpo volta a pesar normal; quatro, cinco, seis, os sons voltam para perto; sete, oito, mexa mãos e pés; nove, dez, abra os olhos."
        ],
        porQueFunciona: "Os números não são lugares. Não existe o número sete como estado, e ninguém chega a lugar nenhum — a descida é o exercício inteiro.\n\nO que a contagem faz é dar ritmo e tirar a negociação. Numa prática livre, a cada momento você decide se continua, se vai mais fundo, se já deu. Essa decisão, repetida, mantém a mente ativa. Com a contagem, a decisão já está tomada: vem o próximo número, e ele traz uma instrução física concreta.\n\nPor isso cada degrau aqui está ancorado numa parte do corpo ou numa sensação verificável, e não numa ideia. Você consegue conferir se os ombros desceram. Não consegue conferir se você está em algum nível.\n\nA subida rápida no fim não é detalhe: ela marca o encerramento e evita que você fique meia hora meio grogue.",
        oQueCostumaAcontecer: "Muita gente dorme entre o três e o um. Se o seu objetivo era dormir, ótimo. Se não era, faça sentado e não deitado.\n\nÉ comum perder a conta e não saber em que número estava. Retome no último que lembrar — o número exato não tem importância nenhuma.\n\nNo quatro, a mudança na percepção dos sons é a parte que mais surpreende: eles não ficam mais baixos, ficam mais distantes. É comum notar isso e se assustar um pouco.\n\nE é comum não sentir nada de diferente nas primeiras vezes. A técnica responde à repetição.",
        quandoNaoFunciona: "Se dez é longo demais e você se perde, faça de cinco a um. A estrutura funciona igual.\n\nSe você chega no um ligado, não force os cinco minutos — suba e encerre. Insistir treina frustração.\n\nSe a contagem descendente te incomoda por associação com outra coisa, conte para cima, de um a dez, com as mesmas instruções físicas. O sentido da contagem não é o que faz o trabalho.",
        variacoes: "Depois de algumas vezes, você consegue fazer sem o guia, só contando de memória. É o objetivo — a prática deve acabar dispensando o texto.",
        grupo: .fundo,
        gratuito: false
    )

    // MARK: 10. O corpo pesa, você fica

    static let corpoPesa = GuiaEscrito(
        id: "guia_corpo_pesa",
        titulo: "O corpo pesa, você fica",
        subtitulo: "Soltar o corpo inteiro sem cair no sono",
        paraQueServe: "É a prática mais longa daqui e a base das outras — as demais assumem que você já sabe soltar o corpo.\n\nServe para o fim de um dia em que o corpo não desliga, e serve como treino: depois de algumas vezes, você passa a perceber tensão que antes passava despercebida, e consegue soltá-la no meio do dia sem precisar deitar.",
        tempoMinutos: 14,
        preparo: "Deitado ou numa poltrona reclinada, numa posição que você não precise ajeitar depois. Quinze minutos sem interrupção.",
        passos: [
            "Respire três vezes para marcar que começou. Depois esqueça a respiração — ela se vira sozinha há muitos anos.",
            "Couro cabeludo: aquela tensão fina que fica ali em cima o dia todo. Fica pesado.",
            "Testa: desamasse.",
            "Em volta dos olhos: a região que mais trabalha e menos descansa. Deixe as pálpebras terem o peso delas.",
            "Maxilar: afaste os dentes de leve, língua solta no chão da boca.",
            "Pescoço: entregue o peso da cabeça para o que estiver embaixo dela.",
            "Ombros: insista aqui, porque eles quase nunca obedecem de primeira.",
            "Braços, de cima até o cotovelo, do cotovelo até o pulso. Mãos: dedos abrindo sozinhos.",
            "Peito e barriga: nada a segurar. As costas, uma faixa de cada vez, de cima para baixo.",
            "Quadril, coxas, joelhos, panturrilhas, pés — até a ponta dos dedos.",
            "Agora passe a atenção pelo corpo inteiro, como quem passa a mão. Achou alguma parte que ficou para trás? Volte nela.",
            "Fique cinco minutos. E repare: o corpo está pesado, quase não é seu, e ainda assim há alguém aqui, entendendo estas frases.",
            "Para voltar: mexa um dedo, depois outro, um ar mais fundo quando quiser."
        ],
        porQueFunciona: "A ordem de cima para baixo não é arbitrária. As regiões do rosto e dos ombros concentram a tensão que a gente mantém sem perceber, e começar por elas produz um resultado perceptível logo no início — o que sustenta a atenção pelos dez minutos restantes.\n\nA instrução é fica pesado, e não relaxa, de propósito. Relaxar é um estado, e não dá para executar um estado por decisão. Peso é uma sensação concreta: você consegue deixar o braço pesado, e consegue conferir se deixou.\n\nO passo 12 é o ponto do guia. Quando o corpo está solto a ponto de quase não ser sentido, fica evidente que há alguém ali que não é o corpo — alguém que continua ouvindo e entendendo. Não é uma ideia para acreditar; é uma observação que a prática torna disponível.\n\nA técnica é o relaxamento progressivo, descrito nos anos 1920 e usado desde então em contextos muito diferentes.",
        oQueCostumaAcontecer: "Dormir antes do fim é o desfecho mais comum, principalmente nas primeiras vezes e à noite.\n\nÉ comum alguma parte se recusar a soltar — quase sempre os ombros ou a mandíbula. Não insista mais que duas tentativas; siga e volte nela no passo 11.\n\nCoceira, vontade de engolir, pequenos espasmos nas pernas: todos normais e todos passam se você não reagir a eles.\n\nE é comum, no passo 11, descobrir uma tensão que estava ali o dia inteiro sem que você soubesse. Essa descoberta é o principal ganho da prática, mais do que o relaxamento em si.",
        quandoNaoFunciona: "Se você dorme sempre e queria ficar acordado, faça sentado numa cadeira com as costas apoiadas, não deitado. E faça de dia.\n\nSe catorze minutos é demais, faça só até o passo 9 — do couro cabeludo à barriga. É metade do corpo e funciona.\n\nSe a atenção foge constantemente, use as mãos: toque de leve a parte do corpo que você está soltando. O toque dá à atenção um lugar concreto e reduz a fuga.\n\nSe você termina tenso, provavelmente está tentando soltar com esforço — o que é contraditório. Não force nada: só retire o comando de segurar.",
        variacoes: "Versão de cinco minutos para o meio do dia, sentado: rosto, mandíbula, ombros, mãos. São as quatro regiões que mais acumulam tensão em quem trabalha sentado.",
        grupo: .fundo,
        gratuito: false
    )
}
