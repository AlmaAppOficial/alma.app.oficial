# Desenho — o treino na tela bloqueada (para revisão do Assis)

**07/09/2026 · worktree `alma-ios-descanso-wt` · branch `feat/descanso-relogio-parede`**
**Nada disto está implementado. É desenho para você aprovar, recusar ou corrigir antes de virar código.**
**Nada disto entra na 2.6/build 106.**

---

## 1. O que foi MEDIDO do jejum (não suposto)

Li o alvo inteiro antes de desenhar. O que ele é, de fato:

| Pergunta | Resposta medida | Onde |
|---|---|---|
| É Live Activity com ActivityKit? | **Sim** | `AlmaJejumWidget/JejumAoVivoWidget.swift` — `ActivityConfiguration` |
| É widget de tela de início? | **Não. E é recusa escrita, não esquecimento** | `AlmaJejumWidgetBundle.swift`, cabeçalho: *"O BUNDLE SÓ TEM A ATIVIDADE — NÃO HÁ WIDGET DE TELA DE INÍCIO… De propósito."* |
| Tem botão interativo (App Intent)? | **Não. Também recusa escrita** | `JejumAoVivoWidget.swift`: *"POR QUE NÃO HÁ BOTÕES, E POR QUE NÃO HÁ DEEP LINK"* — exigiria `AppIntents` + alvo compartilhado, e o Android também não tem |
| Tem deep link (`widgetURL`)? | **Não** — o app não tem `onOpenURL`; apontar para `alma://jejum` seria deep link morto | idem |
| Como o estado chega lá? | `JejumStore` (UserDefaults) → `estadoAoVivo(de:agora:)` → `ContentState` → `.appex`. **`pushType: nil`**, nada sai do aparelho | `JejumAoVivo.swift` |
| Quem faz o cronômetro andar? | **O sistema.** `Text(timerInterval:)` e `ProgressView(timerInterval:)` a partir de DATAS. Zero timer, zero push | `JejumAoVivoWidget.swift` |
| Quando sincroniza? | 4 transições + ao abrir o módulo + a cada volta do segundo plano (é o que recria a atividade depois do teto de 8 h do iOS) | `JejumStore.sincronizarCronometroDaTelaBloqueada()` |

**A regra que governa tudo:** o `.appex` só é redesenhado quando o app manda estado novo, e o app está fechado. Então **nada que envelheça pode virar texto**. O que muda com o tempo é DATA e quem desenha é o sistema; o que é texto é fixo e continua verdadeiro sem atualização.

---

## 2. A tensão que eu não posso resolver sozinho

Seu pedido tem quatro itens. Três casam com o jejum. Um bate de frente com ele:

> "para poder **soltar os treinos**, **concluir os treinos** e ver o relógio do descanso"

Concluir série e encerrar treino **pela tela bloqueada** exigem **App Intents interativos** (`LiveActivityIntent`, iOS 17+) e um alvo compartilhado entre app e extensão. O jejum **recusou isso por escrito**, e a recusa tem um motivo declarado: manter iOS e Android iguais.

Sua preferência registrada é *"o mais parecido possível"*. Aqui as duas coisas não cabem juntas:

- **Copiar o jejum ao pé da letra** = sem botões. Você vê o descanso e o que vem a seguir, e toca para abrir o app.
- **Ter os botões que você pediu** = o treino passa a ser mais capaz que o jejum na tela bloqueada, e abre uma dívida de paridade nova (iOS×Android e treino×jejum).

**Não vou escolher por você.** As opções estão no fim.

Um segundo ponto de linguagem: você escreveu *"na tela inicial"*. O que você vê no jejum hoje é **tela bloqueada + Ilha Dinâmica** — widget de tela de início o jejum não tem. Preciso saber se "tela inicial" era jeito de falar, ou se você quer também um quadrado na home.

---

## 3. O desenho proposto (opção conservadora, espelhando o jejum)

### 3.1 O contrato — `TreinoAtributosAoVivo.swift`

Um arquivo só, compilado nos dois lados, sem importar `Models.swift`. Datas e strings já prontas, como o do jejum.

```
AtributosDoTreinoAoVivo (fixo durante a sessão)
  · nomeDoTreino: String        "Peito e tríceps"
  · totalDeExercicios: Int      4

  ContentState (o que muda)
  · fase: .executando | .descansando   ← enum simples, Codable
  · descansoTerminaEm: Date?     ← A MESMA data do conserto do item 1
  · descansoComecouEm: Date?     ← só para a barra ter as duas pontas
  · exercicioAtual: String       "Supino inclinado com halteres"
  · serieAtual: Int              2
  · totalDeSeries: Int           4
  · exercicioNumero: Int         1        (o "1 de 4" do topo da sua tela)
```

**Repare no que NÃO está aí:** nenhum "faltam 46 s". O 46 é desenhado pelo sistema a partir de `descansoTerminaEm`. É o mesmo princípio do item 1 — entrega-se o instante final, não a contagem — e é por isso que os dois pedidos são, no fundo, o mesmo conserto aplicado em duas telas.

### 3.2 A decisão — `TreinoAoVivo.swift`

Função pura fora do `#if`, igual a `estadoAoVivo(de:agora:)`:

```swift
public func estadoDoTreinoAoVivo(sessao:, agora:) -> EstadoDoTreinoAoVivo
```

Entra no arnês `swiftc`, sai reprovada por mutação. O que fica dentro do `#if ActivityKit` é só encanamento e não contém regra nenhuma — mesma divisão do jejum.

### 3.3 A tela bloqueada

```
┌────────────────────────────────────────────┐
│ 🏋 Peito e tríceps · exercício 1 de 4      │
│                                            │
│   00:46          Supino inclinado          │
│   descanso       Série 2 de 4 · 10 reps    │
│                                            │
│   ▓▓▓▓▓▓▓▓▓▓▓░░░░░░░░░░░░░░░░░░░░░         │
└────────────────────────────────────────────┘
```

- `00:46` = `Text(timerInterval: agora...descansoTerminaEm, countsDown: true)`. **Regressivo**, ao contrário do jejum — porque descanso é espera até um fim, e o número dentro do app também é regressivo. Dois números para a mesma coisa é o defeito que o módulo de jejum passou agosto fechando.
- Barra = `ProgressView(timerInterval: descansoComecouEm...descansoTerminaEm)`.
- **Fora do descanso** (`.executando`): sem cronômetro, sem barra. Só "Série 2 de 4 · Supino inclinado" e o progresso do treino. Nenhum número que envelheça.

### 3.4 A Ilha Dinâmica

| Região | Descansando | Executando |
|---|---|---|
| compactLeading | ⏱ | 🏋 |
| compactTrailing | `0:46` (largura fixa, a lição do jejum quando o dígito muda) | `2/4` |
| minimal | ⏱ | 🏋 |
| expandida · leading | "Descanso" + nome do treino | "Em série" + nome do treino |
| expandida · trailing | `0:46` | `Série 2 de 4` |
| expandida · bottom | barra + "A seguir: Supino inclinado" | nome do exercício + reps |

### 3.5 Ciclo de vida

- **Começa** quando `WorkoutSessionView` aparece; **encerra** (`.immediate`) ao concluir, ao sair e no `onDisappear`. Órfã na tela de alguém é o que não pode acontecer — a mesma razão do `.immediate` do jejum.
- Sincroniza nas transições reais: completar série, avançar exercício, começar descanso, pular descanso, encerrar.
- **O teto de 8 h do iOS não morde aqui**: nenhum treino dura 8 h. É a única folga que o treino tem sobre o jejum.
- `pushType: nil`. Nome de exercício e número de série não saem do aparelho.

### 3.6 O que fica no aparelho e o que aparece para quem está do lado

Nome de exercício na tela bloqueada é legível por quem está ao lado. O jejum já mostra "16/8", então há precedente — mas treino é mais específico. **Se você preferir, o padrão vira "Descanso · Série 2 de 4" e o nome do exercício só aparece na Ilha Dinâmica expandida** (que exige gesto). Diga qual.

---

## 4. Se os botões entrarem (opção 2)

O que muda, para você medir o custo antes de dizer sim:

- **Alvo novo** no `project.pbxproj` para os App Intents compartilhados, ou os Intents entram no alvo do app e a extensão passa a depender dele. Custo real: mais ocorrências de `MARKETING_VERSION` e `CURRENT_PROJECT_VERSION` para manter em sincronia (hoje são 14 cada).
- **Piso de iOS 17** para os botões (`LiveActivityIntent`). O app hoje mira iOS 16.0 e a atividade exige 16.2. Botões seriam um terceiro piso — quem estiver entre 16.2 e 17 vê a atividade sem botões. Isso é aceitável, mas tem de ser decidido, não descoberto.
- **O estado do treino sai da View.** Hoje `WorkoutSessionView` guarda `currentIndex`, `currentSet`, `phase` em `@State` — memória da tela. Um botão na tela bloqueada roda **fora do app**, num processo que não enxerga esse `@State`. Para o botão funcionar, o estado da sessão precisa migrar para um store persistido (nos moldes do `JejumStore`).
  **Isto é o grosso do trabalho** — a interface é a parte pequena.
  ⚠️ E encosta perto do `Models.swift:414`: qualquer campo novo no modelo tem de ser **opcional com padrão**, e a migração provada com controle positivo. Um campo não-opcional ali apaga o treino personalizado da pessoa em silêncio.
- **"Encerrar treino" pela tela bloqueada é irreversível** e não tem confirmação possível ali. Sugiro que o botão de encerrar **abra o app** na tela de conclusão em vez de encerrar direto — perder um treino por toque no bolso é pior que um toque a mais.

---

## 5. Dívida anotada (não vou fazer agora)

- **Android:** não tem equivalente de Live Activity. A paridade seria notificação persistente com `setUsesChronometer(true)` + `addAction` para as ações. Enquanto não existir, iOS fica na frente — o inverso do que aconteceu no jejum, onde o Android é que ficou na frente por não ter teto de 8 h.
- **Relógio (Apple Watch / Wear OS):** `WatchBridge.publicarContexto()` já é chamado no mesmo gancho do jejum. O treino publicando o descanso no pulso é o encaixe natural e barato — mas é a frente de relógio, não esta.
- **Deep link:** continua não existindo `onOpenURL` no app. Tocar na atividade abre o app na última tela, não no treino. Vale para o jejum e valeria para o treino; o roteador de URL é trabalho de outro dia.

---

## 6. O que eu preciso que você decida

1. **Botões**: copiar o jejum (sem botões) ou os quatro botões que você pediu?
2. **"Tela inicial"**: era a tela bloqueada / Ilha Dinâmica (o que o jejum tem), ou você quer também um widget quadrado na home?
3. **Nome do exercício na tela bloqueada**: aparece, ou só "Série 2 de 4" e o nome fica na Ilha expandida?
4. **"Encerrar treino"** (se houver botões): encerra direto ou abre o app na conclusão?
