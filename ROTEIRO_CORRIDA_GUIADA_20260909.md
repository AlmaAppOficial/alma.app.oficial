# Roteiro da corrida guiada — o critério de aceite do treino na tela bloqueada

**09/09/2026 · worktree `alma-ios-descanso-wt` · branch `feat/descanso-relogio-parede`**
**iPhone 14 Pro do Assis · UDID `34E59A81-D56B-53A3-A347-F14F26D7C078`**

---

## O que esta corrida prova, e o que ela NÃO prova

**Prova:** que uma sessão de treino inteira — do primeiro descanso ao encerrar —
pode ser conduzida **sem destravar o telefone uma única vez**.

Nas palavras do Assis: *"quero botões do widget na página bloqueada… para o
treino ser útil e não ter que ficar com o telefone desbloqueado o tempo todo."*
E o critério que ele deu: **se no fim ele ainda precisar destravar o telefone
entre séries, não entregamos.**

**NÃO prova** (e nada aqui deve ser lido como se provasse):
- que funciona para outros treinos, outros aparelhos ou outras versões de iOS;
- que funciona sem rede, com bateria baixa ou em Modo de Baixo Consumo;
- nada sobre o Android.

### ☠️ Por que a corrida tem de ser DELIBERADA

Em 08/09 o Assis percorreu um treino inteiro e, perguntado por onde tinha
tocado, respondeu **"não sei"**. A medição depois mostrou por quê: o disco
guarda só o **último** `ultimoEditor`, não o histórico. Não há como reconstruir
o caminho depois do fato.

**"Não sei" não vira "sim" por conveniência.** Por isso cada toque abaixo é
numerado, e eu leio o disco entre os passos — a evidência é construída durante,
não deduzida no fim.

---

## Antes de começar

### 0.1 — Reinstalar. O aparelho está com um build velho.

O que ele testou em 08/09 é o build das 11:16, **anterior** ao retorno de
conclusão (`b841922`) e ao card degradado (`1f06cf5`). Sem reinstalar, ele vai
testar um retorno de conclusão que ainda não existe lá.

```bash
cd ~/Desktop/alma/alma-ios-descanso-wt
UDID=34E59A81-D56B-53A3-A347-F14F26D7C078 bash _scripts/instalar_treino_no_iphone.sh
```

O script confere o entitlement do App Group **antes** de instalar e para se o
UDID não for passado — a trava existe para não instalar no aparelho errado.

### 0.2 — Fechar a sessão pendurada

Medido em 08/09: há uma sessão `CONCLUIDA` com `logRegistrado = false` no disco
(o "HIIT Queima" das 12:46). Pedir ao Assis para **abrir a aba Treino uma vez**
antes de começar — a rede de segurança grava o dia e limpa o estado. Sem isso,
a corrida começa com ruído de ontem.

### 0.3 — Autorização de Atividades ao Vivo

*Ajustes › Alma › Atividades ao Vivo* precisa estar **ligado**. Se estiver
desligado, o card não aparece e a corrida mede a autorização, não a
funcionalidade.

### 0.4 — Leitura de base (eu faço, antes do primeiro toque)

```bash
bash _scripts/ler_estado_no_iphone.sh > _validacao_20260909_aceite/00_base.txt
```

Confirmar: **sem sessão** no disco, ou sessão irrelevante. Se houver sessão de
outro treino, o passo 1 vai substituí-la — e isso precisa estar registrado.

---

## A corrida

> **Regra única, e ela é o teste inteiro:**
> **do passo 2 em diante, o telefone NÃO é destravado.**
> Se em qualquer ponto for preciso destravar, **PARE e me diga em qual passo** —
> esse ponto é o defeito, e a entrega não passa.

### Passo 1 — começar (com o telefone destravado, e é o único)

1. Abrir o **Alma** → **Corpo** → aba **Treino**
2. Escolher um treino com **pelo menos 3 exercícios** (o "Full Body — Força"
   serve; evitar o de 4 séries se quiser a corrida mais curta)
3. Tocar em **iniciar**
4. Tocar em **"Completar série"** UMA vez — isso entra em descanso
5. **Bloquear o telefone** (botão lateral)

**Eu leio:** `comecouEm`, `sessaoId`, `fase = DESCANSANDO`, `descansoTerminaEm`,
`relogioDeEdicao`, `ultimoEditor`. Guardo como `01_apos_iniciar.txt`.

A partir daqui, **`ultimoEditor` tem de ser `aovivo` em TODAS as leituras**. Um
`app` no meio significa que ele destravou e a corrida recomeça.

---

### Passo 2 — ☠️ O DESCANSO ATRAVESSANDO O BLOQUEIO

**É o par exato do `53 → 42` que ele mediu sozinho em produção**, e o defeito
original desta frente inteira.

1. Com o telefone **bloqueado**, olhar a tela bloqueada
2. **Anotar o número** que o contador mostra, e a hora do relógio do iPhone
3. **Guardar o telefone e esperar 45 segundos** — sem tocar, sem olhar
4. Olhar de novo (ainda **bloqueado**) e **anotar o segundo número**

**A conta que decide:**

| se ele anotou | e 45 s depois mostra | veredito |
|---|---|---|
| ~58 | **~13** | ✅ o contador acompanha o relógio — conserto provado |
| ~58 | ~47 | ❌ congelou — o defeito de 07/09 continua |
| ~58 | o card sumiu / "0" | ⚠️ me diga; pode ser o descanso ter vencido |

**Eu leio:** `descansoTerminaEm` e comparo com o instante da leitura. O número
que ele viu e o que o disco diz têm de bater.

**Manda os dois números.** Sem eles este passo não conta.

---

### Passo 3 — concluir séries pela tela bloqueada

Repetir, **sempre com o telefone bloqueado**:

1. Tocar em **"Pular descanso"** (durante o descanso) ou **"Concluir série"**
   (fora dele) — o botão que estiver no card
2. Esperar o card redesenhar
3. **Me avisar a cada 2 ou 3 toques**, para eu ler o disco

**Eu leio, a cada leitura:** `relogioDeEdicao` subindo de **um em um**,
`ultimoEditor = aovivo`, `serie` e `indice` avançando.

**O que eu estou caçando aqui:** relógio pulando de 2 (toque duplo aplicado
duas vezes), ou `ultimoEditor = app` (destravou).

---

### Passo 4 — ☠️ O TOQUE DUPLO

Uma vez, no meio da corrida:

1. Tocar em **"Concluir série" duas vezes seguidas, rápido**
2. Me avisar

**Eu leio:** `relogioDeEdicao` tem de subir **exatamente 1**, e `serie` avançar
**uma** casa. É a `R3` do arnês acontecendo no aparelho.

---

### Passo 5 — a confirmação de encerrar, sem abrir o app

1. Tocar em **"Encerrar"** — o botão vira **"Encerrar?"** com uma contagem ao lado
2. **NÃO tocar de novo.** Esperar a contagem chegar a zero
3. Me avisar

**Eu leio:** `confirmandoEncerrarDesde` gravado, e a sessão **ainda viva**.

4. Tocar em **"Encerrar"** de novo (vira "Encerrar?")
5. Tocar em **"Encerrar?"** dentro dos 5 segundos

**Eu leio:** a sessão sumiu do disco (`.encerrado`).

> ⚠️ **Se o objetivo for provar a CONCLUSÃO** (chegar ao fim dos exercícios em
> vez de encerrar), pular este passo e ir ao 6. Encerrar e concluir são coisas
> diferentes: encerrar abandona, concluir grava o dia. **Idealmente rodar a
> corrida duas vezes**, uma terminando em cada.

---

### Passo 6 — a conclusão, e o retorno que faltava

Continuar tocando **"Concluir série"** até o último exercício acabar.

**O que ele deve ver, sem destravar:**
- o card vira **"Treino concluído"** com **"N de N exercícios · X min"**
- o card some sozinho **8 segundos** depois
- chega um aviso **"Treino concluído"** com a mesma linha

**Eu leio:** `fase = CONCLUIDA`, **`logRegistrado = true`**, e `workoutDays`
com o dia de hoje — a gravação que **não acontecia** antes do `b841922`.

⚠️ **Se ele estiver com o app aberto neste momento, o aviso NÃO deve chegar** —
só a tela de conclusão. É a regra de exclusão do `planoDeConclusao`. Mas como
esta corrida é toda bloqueada, o esperado aqui é **card + aviso**.

---

### Passo 7 — o veredito

**A pergunta única:** *"você destravou o telefone em algum momento entre o
passo 2 e o passo 6?"*

- **Não** → critério de aceite **atendido**, com evidência de disco em cada passo.
- **Sim, no passo N** → **não atendido**. O passo N é o defeito, e é o que eu
  conserto em seguida.

Não há resposta parcial. "Acho que não" é **não** — foi essa a lição de 08/09.

---

## O que eu registro

Em `_validacao_20260909_aceite/`:

```
00_base.txt              antes do primeiro toque
01_apos_iniciar.txt      passo 1
02_descanso_bloqueio.txt passo 2 + os dois números que ele anotou
03_NN_toque.txt          uma por leitura do passo 3
04_toque_duplo.txt       passo 4
05_encerrar.txt          passo 5
06_conclusao.txt         passo 6 + workoutDays
07_veredito.md           a resposta dele, literal, e o veredito
```

Mais as capturas que ele mandar. **As capturas do "antes" de 08/09
(`53 → 42`, "1 de 4") vão junto** — mas com a ressalva escrita de que o
intervalo entre elas nunca foi medido, então valem como indício, não como
controle positivo. Isso ficou pendente e continua pendente.

---

## Cuidados

- **É o telefone principal dele.** Nada de apagar, nada de mexer em ajuste que
  não seja o de Atividades ao Vivo.
- **Push do servidor não chega** enquanto o build de desenvolvimento estiver
  instalado (`aps-environment` = `development`). Avisos locais — descanso e
  conclusão — continuam normais.
- **Para voltar ao app da loja:** App Store → procurar Alma → instalar. Os dados
  ficam (medido em 08/09: o contêiner sobreviveu à troca de assinatura, com
  `perfil_nome`, `alma_isPremium` e o histórico intactos).
- Se a instalação falhar com *"device disconnected immediately after
  connecting"*: o iPhone precisa estar **no cabo, destravado e com a tela
  acesa**. `system_profiler SPUSBDataType` **não** serve como sinal de cabo
  neste Mac.

### Os três estados do `devicectl list devices`, e o que cada um exige

Medidos entre 08/09 e 09/09 — a coluna `State` é o único indicador que vale:

| estado | o que dá para fazer | o que falta |
|---|---|---|
| `available (paired)` | nada de instalar nem ler | pôr no cabo |
| `connected (no DDI)` | nada de instalar nem ler | **destravar** — a imagem de desenvolvimento só monta com o aparelho aberto |
| `connected` | instalar e ler | — |

⚠️ **`connected (no DDI)` é o mais traiçoeiro**: a palavra "connected" sugere
que está tudo pronto, e não está. Foi o estado encontrado em 09/09, e o
`ler_estado_no_iphone.sh` falhou com a mensagem certa — *"iPhone conectado e
destravado?"*. Antes de qualquer passo desta corrida, conferir que a linha diz
**`connected`** e mais nada entre parênteses.
