# Desenho do ESTADO do treino — para revisão do Assis

**07/09/2026 · worktree `alma-ios-descanso-wt` · branch `feat/descanso-relogio-parede`**
**Nada disto está implementado. Nenhuma linha de Live Activity foi escrita.**
**Continua fora da 2.6/build 106.**

Critério de aceite, nas suas palavras: *"Se no fim ele ainda precisar destravar o telefone entre séries, não entregamos."* Tudo abaixo é medido contra isso.

---

## 0. Quatro coisas que eu medi e que MUDAM o desenho

Fui montar o store e bati em quatro fatos. Três deles quebrariam o desenho óbvio.

### 0.1 ☠️ `Workout.id` NÃO é estável. Nem entre lançamentos, nem dentro do mesmo lançamento.

`Shared/Corpo/Models.swift:41`

```swift
struct Workout: Identifiable, Hashable {
    let id = UUID()        // ← sem parâmetro de init: UUID NOVO a cada construção
    ...
}
```

E os treinos do catálogo são um array literal dentro do `AppModel` (`Models.swift:829`), reconstruído a cada `AppModel()`. O próprio arquivo documenta que instâncias descartáveis nascem o tempo todo — *"duas por render da Home e uma por mensagem de chat"*.

**Consequência:** guardar `workoutId` na sessão persistida daria um ponteiro para lugar nenhum. Depois de um lançamento a frio — que é exatamente o cenário do botão na tela bloqueada — a sessão não conseguiria dizer de que treino ela é. E o defeito seria silencioso: o app abriria mostrando *outro* treino, ou nenhum.

**Decisão:** a sessão **não referencia** o treino. Ela carrega um **retrato próprio** do que precisa (nome do treino + a lista de exercícios já vestida com o padrão da pessoa). Autossuficiente. É mais bytes no disco e é a única versão que sobrevive a um lançamento a frio.

Efeito colateral bom: `CustomWorkout.id` é `var id = UUID()` e é persistido — esse é estável. Mas nem dele a sessão vai depender.

### 0.2 ✅ O `Models.swift:414` fica intocado — por construção, não por migração

Você avisou do `try?` que apaga `customWorkouts` em silêncio. O desenho **não encosta nesse modelo**: a sessão é um **tipo novo**, numa **chave nova** (`treinoEmCurso`), num arquivo novo. `Exercise` e `CustomWorkout` não ganham campo nenhum.

Não é sorte — é o motivo de a sessão carregar retrato em vez de referência (0.1). Os dois problemas têm a mesma solução.

Ainda assim vai ter prova: um `customWorkouts` gravado antes desta mudança continua decodificando depois de uma sessão inteira de treino. Regressão, não migração.

Mas o tipo NOVO precisa da mesma disciplina desde o primeiro dia, porque ele também vai crescer: **todo campo opcional com padrão**, `versaoDoFormato` gravado, decodificação campo a campo com `decodeIfPresent`. E a prova com controle positivo que você pediu — detalhada em §4.

### 0.3 ⚠️ A extensão do jejum NÃO tem entitlements. A do treino vai precisar.

Medido: `AlmaJejumWidget/` tem três arquivos (bundle, widget, Info.plist) e **nenhum `.entitlements`**. Os únicos `CODE_SIGN_ENTITLEMENTS` no `project.pbxproj` são `iOS`, `macOS`, `AlmaWatch` e `AlmaComplication`.

O jejum não precisa: o estado viaja dentro do `ContentState` do ActivityKit. O treino com botões precisa, porque o processo que roda o botão tem de alcançar o disco compartilhado.

**Custo declarado:** arquivo `.entitlements` novo no alvo novo com `group.com.almaapp.shared`, e o App Group tem de estar no perfil de provisionamento da extensão. **Isto pode exigir uma volta no portal da Apple** — é a única parte desta obra que não depende só de código. Boa notícia: o grupo já existe e já está no `iOS.entitlements`.

Boa notícia 2: o alvo do widget usa `PBXFileSystemSynchronizedRootGroup` — pasta sincronizada. Arquivo novo na pasta entra sozinho no alvo, sem edição de `project.pbxproj`. O custo de `MARKETING_VERSION`/`CURRENT_PROJECT_VERSION` que eu levantei no desenho anterior é menor do que eu temia: só as entradas do alvo novo.

### 0.4 ❓ Em qual processo o botão roda — e por que eu não vou apostar nisso

A documentação da Apple diz que um intent que adota `LiveActivityIntent` roda **no processo do app**. Mas a mesma leitura traz uma ressalva relevante: se o intent estiver nos **dois** alvos, o comportamento muda conforme o app esteja vivo ou suspenso.

**Isto é afirmação de terceiro, não medição minha.** Pelo padrão do projeto (Regra 5: relatório é pista, nunca prova), o desenho **não pode depender de qual processo ganha**. Então:

- o estado mora no **App Group**, alcançável pelos dois;
- toda escrita é **ler-do-disco → aplicar → gravar**, nunca "gravar o que eu tenho na memória";
- e fica uma **medição pendente** para a fase de implementação: `ProcessInfo.processInfo.processName` registrado no primeiro toque real, no aparelho. Se der o app, ótimo, é o caminho fácil. Se der a extensão, o desenho já aguenta — mas aí o entitlement de §0.3 deixa de ser precaução e vira obrigatório.

---

## 1. A ideia central: o disco é a verdade, e a View não é dona de nada

Hoje `WorkoutSessionView` **é** o estado:

```swift
@State private var currentIndex = 0
@State private var currentSet   = 1
@State private var phase: Phase = .exercising
```

Isso é memória de uma tela. Um botão de tela bloqueada roda fora do app — num processo que pode ser um lançamento a frio — e não enxerga `@State` nenhum.

**A inversão:** `TreinoStore` (`ObservableObject`, nos moldes do `JejumStore`) passa a ser dono. A View lê e manda comandos. Ela deixa de ter `@State` de sessão.

Isso, sozinho, já resolve o caso feio que você quer ver testado — porque não existe mais uma segunda cópia para divergir.

---

## 2. O que persiste, e onde

**Onde:** `UserDefaults(suiteName: "group.com.almaapp.shared")`, chave nova `treinoEmCurso`. Uma sessão por vez (não há treino paralelo), como o `jejumEmCurso`.

**Nunca sai do aparelho.** Sem Firestore, sem Analytics, sem `pushType`. Nome de exercício e série são dado de treino da pessoa, e o padrão do módulo é aparelho-local.

```
SessaoDeTreino (Codable, tipo NOVO, chave NOVA)

  identidade
    · id: UUID                     ← identifica ESTA sessão (não o treino)
    · versaoDoFormato: Int         ← 1 hoje; é o que torna o campo futuro barato
    · comecouEm: Date

  o retrato do treino (§0.1 — sem referência a Workout)
    · nomeDoTreino: String         "Peito e tríceps"
    · exercicios: [ExercicioDaSessao]
        · nome: String             "Supino inclinado com halteres"
        · series: Int              4      ← já vestido com o padrão da pessoa
        · reps: String             "10 reps"
        · slug: String             ← identidade estável (slugDeExercicio), para
                                     o registro de séries continuar batendo

  onde a pessoa está
    · indiceAtual: Int             0-based
    · serieAtual: Int              1-based
    · fase: .executando | .descansando
    · descansoComecouEm: Date?
    · descansoTerminaEm: Date?     ← a MESMA data do conserto do item 1

  confirmação de encerrar (§3.3)
    · confirmandoEncerrarDesde: Date?

  reconciliação (§3)
    · relogioDeEdicao: Int         ← contador monotônico de mutações aplicadas
    · ultimaEdicaoEm: Date
    · ultimoEditor: String         "app" | "aovivo"   (só para diagnóstico)
```

O que **não** está aí: nenhum `segundosRestantes`, nenhum "faltam 46 s", nenhum `workoutId`. Pelos motivos de §0.1 e do item 1.

---

## 3. Como os dois lados se reconciliam

### 3.1 A jogada que elimina metade do problema: o fim do descanso NÃO é uma mutação

Pergunta que derruba desenhos ingênuos: *quando o descanso vence com o telefone travado, quem grava a passagem de `.descansando` para `.executando`?*

Resposta ingênua: um timer. Que é exatamente o defeito que acabamos de consertar.

**Resposta certa: ninguém.** `fase` guardada é só o que a *pessoa* fez. A fase que vale é derivada:

```swift
func faseEfetiva(agora: Date) -> Fase {
    if fase == .descansando, let fim = descansoTerminaEm, agora >= fim { return .executando }
    return fase
}
```

O descanso vencer não é um evento — é uma consequência do relógio. **Nenhuma escrita acontece**, então não há o que divergir. O widget desenha com `Text(timerInterval:)` e chega ao zero sozinho, sem o app existir; o app, ao abrir, calcula a mesma coisa da mesma data.

Só sobram como mutações as ações **do dedo da pessoa**. São poucas e são serializadas por ela.

### 3.2 Todo comando carrega o que a pessoa estava vendo

```swift
struct Marcador: Codable, Equatable {   // o que o botão viu
    let sessaoId: UUID
    let relogio: Int
}

enum ComandoDeTreino {
    case concluirSerie(Marcador)
    case pularDescanso(Marcador)
    case pedirEncerrar(Marcador)
    case confirmarEncerrar(Marcador)
}

enum ResultadoDaAplicacao: Equatable {
    case aplicado(SessaoDeTreino)
    case jaAplicado        // toque duplo, ou botão de um estado velho
    case sessaoErrada      // atividade órfã de um treino anterior
    case semSessao         // o treino já acabou
}

// PURA. Foundation só. Entra no arnês, sai reprovada por mutação.
func aplicar(_ c: ComandoDeTreino, sobre atual: SessaoDeTreino?, agora: Date) -> ResultadoDaAplicacao
```

As regras, em ordem:

| Situação | Resultado | Por quê |
|---|---|---|
| não há sessão | `.semSessao` | atividade sobreviveu ao treino; não invente sessão |
| `marcador.sessaoId ≠ atual.id` | `.sessaoErrada` | botão de um treino de ontem |
| `marcador.relogio < atual.relogioDeEdicao` | `.jaAplicado` | **toque duplo e retry do sistema morrem aqui** |
| `marcador.relogio > atual.relogioDeEdicao` | `.jaAplicado` | comando de um futuro que não existe: recusa, nunca aplica |
| iguais | `.aplicado`, `relogioDeEdicao += 1` | o único caminho que muda alguma coisa |

O widget sempre desenha a partir do `ContentState`, que carrega o `Marcador` atual. **Então o botão sempre afirma o que a pessoa realmente viu.** É essa asserção que torna a operação idempotente de graça.

### 3.3 "Encerrar" com confirmação dentro da própria atividade

Como você pediu: dois toques, sem abrir o app.

- **1º toque** → `pedirEncerrar` grava `confirmandoEncerrarDesde = agora`. O botão vira **"Encerrar?"**.
- **2º toque em até 5 s** → `confirmarEncerrar` encerra.
- **Sem 2º toque** → volta ao normal sozinho. E — mesmo truque de §3.1 — **sem timer**: a expiração é derivada (`agora − confirmandoEncerrarDesde > 5 s`). O rótulo do botão sai de uma data, não de uma contagem.

**"Concluir série" age direto**, sem confirmação, como você definiu.

### 3.4 Disciplina de escrita

```
TreinoStore.executar(_ comando:)
   1. LÊ do disco  (nunca usa a cópia em memória)
   2. aplicar(comando, sobre: lido, agora: Date())
   3. se .aplicado → grava, republica o ContentState, reagenda/cancela o aviso
   4. se não → não grava nada
```

E o app, em `scenePhase == .active`, **relê do disco** e republica. É o passo que fecha o caso feio.

### 3.5 O caso feio, passo a passo

> pessoa toca "concluir série" na tela bloqueada e abre o app logo em seguida

| # | Onde | O que acontece | Disco |
|---|---|---|---|
| 1 | tela bloqueada | atividade mostra série 2, marcador `(S, 7)` | série 2, relógio 7 |
| 2 | toque | intent lê o disco (7), aplica, grava | **série 3, relógio 8** |
| 3 | atividade | republicada com marcador `(S, 8)` | série 3, relógio 8 |
| 4 | app abre | View **não tem `@State`** de sessão; store relê no `.active` | série 3, relógio 8 |
| 5 | tela | mostra **série 3** | — |

Não converge por sorte: converge porque no passo 4 **não existe segunda cópia**.

E o toque duplo: dois toques carregam ambos `(S, 7)`; o segundo cai em `relogio < relogioDeEdicao` → `.jaAplicado`. **Uma série avançada, não duas.**

### 3.6 O que este desenho NÃO garante — declarado

`UserDefaults` não tem compare-and-set entre processos. Se dois processos lessem e gravassem no **mesmo instante**, a segunda gravação sobrescreve.

Por que eu aceito isso, e não escondo:

- as mutações são **só do dedo da pessoa** (§3.1 tirou as automáticas do caminho);
- tela bloqueada e app **não são visíveis ao mesmo tempo** — não há como tocar nos dois;
- o `.jaAplicado` transforma o resultado ruim ("avançou duas séries") no resultado inócuo ("não avançou uma vez").

Se algum dia isso não bastar, o caminho é arquivo com escrita atômica e lock, não `UserDefaults`. Está anotado; não vou fazer agora.

---

## 4. As provas, antes dos botões

Ordem que você mandou: **store provado → botões → visual.**

### `_scripts/rodar_testes_treino_sessao.sh` — arnês puro (swiftc, sem simulador)

| Família | O que prova |
|---|---|
| **T** transições | concluir série avança; última série avança exercício; último exercício conclui; pular descanso volta a `.executando` |
| **F** fase derivada | descanso vencido devolve `.executando` **sem nenhuma escrita** (§3.1); a sessão gravada continua byte a byte a mesma |
| **I** idempotência | mesmo comando duas vezes = **um** avanço; marcador velho → `.jaAplicado`; sessão errada → `.sessaoErrada`; sem sessão → `.semSessao` |
| **R** reconciliação | disco falso em memória, dois escritores em ler-modificar-gravar, sequência do §3.5 encenada passo a passo; **convergência afirmada, não argumentada** |
| **E** encerrar | 1º toque arma; 2º dentro de 5 s encerra; 2º depois de 6 s **não** encerra (volta a armar); expiração derivada do relógio |
| **C** compatibilidade | §4.1 abaixo |
| **X** exclusão de conta | `treinoEmCurso` está na lista do `LocalDataCleanupService` (a regra B9e) |

### 4.1 A prova de compatibilidade, com o controle positivo que você exigiu

O jeito errado de escrever esse teste é codificar com o encoder de hoje e decodificar com o decoder de hoje. Isso prova que o formato conversa consigo mesmo, e nada sobre dado antigo.

O jeito certo:

1. **Fixture literal.** Um JSON escrito à mão no arquivo de teste, representando `versaoDoFormato: 1`, **sem** o campo futuro. Não passa pelo encoder.
2. **Sobrevive:** decodifica sem lançar, e os campos que existiam saem com os valores do fixture.
3. **Padrão certo:** o campo ausente sai com o padrão documentado.
4. ⚠️ **Regra 1.1 — o valor do fixture não pode ser igual ao padrão.** Se `serieAtual` tem padrão 1, o fixture tem `serieAtual: 3`. Senão a asserção passa nos dois mundos e não protege nada. Foi exatamente assim que a `L3` do `testes_brechas.mjs` ficou cega.
5. **Controle positivo do método:** um segundo fixture, **corrompido de propósito** (campo obrigatório ausente), que a asserção tem de **recusar**. Se ela aceitar os dois, ela não está lendo nada — mesma lição do `strings` no APK.

**Mutação C:** trocar um `decodeIfPresent(...) ?? padrão` por `decode(...)` → a sessão de v1 passa a lançar → **vermelho**.

### `_scripts/mutacao_treino_sessao.sh`

Cada garantia com sua mutação. As que importam:

- **M0** — `aplicar` ignora o marcador e sempre aplica → **I** vermelha (toque duplo avança duas séries).
- **M1** — `relogioDeEdicao` para de incrementar → **I** e **R** vermelhas.
- **M2** — `faseEfetiva` devolve `fase` crua → **F** vermelha (o descanso nunca vence com o app fechado).
- **M3** — a janela de confirmação some → **E** vermelha (um toque encerra o treino).
- **M4** — a sessão volta a guardar `workoutId` em vez do retrato → não compila / **T** vermelha (é o §0.1).
- **M5** — `executar` grava a cópia em memória em vez de reler → **R** vermelha (o caso feio de §3.5 volta).
- **M6** — a chave sai do `LocalDataCleanupService` → **X** vermelha.

### E a prova do critério de aceite

O arnês não prova "não precisou destravar o telefone" — isso é auditoria no aparelho, e vou fazer com captura de tela: **sessão inteira conduzida só pela tela bloqueada**, do primeiro "concluir série" ao "encerrar", com o telefone travado do começo ao fim. Screenshot de cada toque. É o que a Regra da Verdade Visual exige, e é o seu critério, então é ele que fecha a entrega.

---

## 5. O que eu registro no cabeçalho do alvo novo (rascunho)

Você pediu, e com razão — senão a próxima sessão lê "o jejum não tem botões de propósito" e desfaz isto achando que conserta:

> ### POR QUE ESTE ALVO TEM BOTÕES E O DO JEJUM NÃO
>
> `JejumAoVivoWidget.swift` recusa botões por escrito, e a recusa era boa para o
> jejum: manteve iOS e Android iguais e evitou um alvo de App Intents por causa
> de "pausar".
>
> **Para o treino, o Assis revogou essa recusa conscientemente em 07/09/2026:**
>
> > *"quero botões do widget na página bloqueada, não importa se isso vai tomar
> > o tempo e o custo que for. Precisa ser assim para o treino ser útil e não ter
> > que ficar com o telefone desbloqueado o tempo todo."*
>
> A diferença entre os dois casos é de frequência, não de gosto. Um jejum tem
> duas transições em dezesseis horas; um treino tem uma a cada trinta segundos.
> No jejum, abrir o app é aceitável. No treino, é o defeito.
>
> **Critério de aceite, dele:** se a pessoa ainda precisar destravar o telefone
> entre séries, isto aqui não está entregue.
>
> Portanto: a assimetria treino×jejum é DECISÃO REGISTRADA. Quem for "consertar"
> a inconsistência tirando os botões está desfazendo um pedido explícito do dono
> — leia este cabeçalho inteiro antes.

---

## 6. Dívidas que este caminho abre (anotadas, não feitas)

- **Android:** a distância aumenta. Lá seria notificação persistente com `setUsesChronometer(true)` + `addAction` para concluir série e encerrar — o Android faz isso bem e sem teto de 8 h. Fica devendo.
- **Relógio:** `WatchBridge.publicarContexto()` já é chamado no mesmo gancho do jejum. Com o estado no App Group, o treino no pulso fica quase de graça — mas é a frente de relógio.
- **Piso de iOS:** app mira 16.0; atividade exige 16.2; botões exigem **17**. Quem estiver entre 16.2 e 17 vê a atividade **sem** botões. Isso é decisão a tomar, não descoberta a fazer: precisa de um estado visual honesto para esse caso (a atividade continua útil, só não é interativa).
- **Deep link:** continua sem `onOpenURL`. Tocar na atividade abre o app na última tela.

---

## 7. O que eu preciso de você antes de escrever código

1. **O desenho do estado está aprovado?** Em especial §0.1 (a sessão carrega retrato, não referência) e §3.1 (o fim do descanso não é escrita).
2. **A janela de confirmação de encerrar: 5 s está bom?** Curta demais irrita, longa demais deixa "Encerrar?" na cara da pessoa.
3. **iOS 16.2–16.9 sem botões:** aceitável, ou você prefere que a atividade nem apareça para quem não pode ter botões? (Minha recomendação: aparecer. Cronômetro de descanso na tela bloqueada já vale sozinho.)
4. **Entitlement da extensão (§0.3):** se exigir mexer no portal da Apple, sigo em frente ou paro e te chamo? (Minha recomendação: eu preparo tudo e você aperta — é conta sua.)
