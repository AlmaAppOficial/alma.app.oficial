# Conferência visual do controle de séries — 10/09/2026

**worktree `alma-ios-descanso-wt` · branch `feat/descanso-relogio-parede`**
Simulador `C9FE7224` · instalação limpa · `drawHierarchy` num `UIWindow` real.

---

## As quatro capturas, e o que cada uma prova

| arquivo | bytes | o que a imagem MOSTRA |
|---|---|---|
| `claro__…serie_4_inicial.png` | 428 042 | `Série 1 de 4` · controle `− 4 séries +` · `Salvar como meu padrão` colado abaixo |
| `claro__…serie_5_na_tela.png` | 489 903 | `Série 1 de 5` · controle `− 5 séries +` · mesmo botão |
| `escuro__…serie_4_inicial.png` | 516 659 | idem, esquema escuro |
| `escuro__…serie_5_na_tela.png` | 517 577 | `Série 1 de 5` · controle `5`, texto legível sobre o fundo escuro |

Os quatro md5 são distintos. **Cada nome foi conferido contra a imagem** — a
que se chama `serie_5_na_tela` mostra o 5 na pílula E no controle.

## O que está PROVADO

1. **O controle existe e o botão está colado nele.** A ordem na tela é:
   pílula `Série 1 de 4` → controle `− 4 séries +` → `Salvar como meu padrão`.
   Era o argumento inteiro de por que "meu padrão" se explica sozinho: a ação
   que a pessoa acabou de fazer é a explicação do termo.
2. **O número muda NA TELA, não só no store.** A pílula e o controle andam
   juntos — `Série 1 de 4` virou `Série 1 de 5`. As asserções `Y1`/`Y11`
   provavam o dado e o que o widget publica; isto prova o pixel.
3. **Nos dois esquemas de cor**, com o texto legível no escuro.

## ⚠️ O QUE ISTO **NÃO** PROVA

**A captura não prova que o botão funciona — só que ele está lá.** O toque
nunca aconteceu: a mudança de 4 para 5 foi feita chamando o mesmo comando que o
botão chamaria (`TreinoStore.executar(.ajustarSeries…)`), não tocando no `+`.
Que o `+` esteja ligado a esse comando é leitura de código, não medição.

E mais, tudo declarado:

- **Nada sobre o `Salvar como meu padrão`.** Que ele abra o `EditorDePadraoView`,
  e que abra o exercício CERTO, está provado no arnês (família `Z`, com slugs
  que colidem) — mas ninguém viu a folha abrir.
- **Nada sobre a volta.** A família `V2` prova que a sessão sobrevive à
  ida-e-volta no disco; a captura não mostra a volta acontecendo.
- **Nada sobre blur, vibrancy ou o vidro do iOS 26.** `drawHierarchy` não os
  reproduz — o mesmo limite honesto declarado em `conferenciaDeAparencia`.
  Serve para julgar presença, posição e contraste de texto.
- **Nada sobre a barra de abas flutuante**, pelo mesmo motivo.
- **Nada sobre o aparelho.** É simulador.

### O canário de bytes é necessário, e NÃO é suficiente

Os quatro md5 diferem, o que descarta o modo de falha de 03/09 (duas capturas
com nomes diferentes e a mesma imagem). Mas **a diferença de bytes sozinha não
provaria que o número mudou**: a ilustração do exercício está em outro quadro
entre as duas capturas, e isso já bastaria para os bytes diferirem com o `4`
intacto. **O que prova é a leitura da imagem.** O canário mata a prova falsa;
não constrói a verdadeira.

---

## ☠️ O CARD DEGRADADO NÃO FOI CAPTURADO

Foi pedido e **não foi entregue**. O motivo, e por que eu não contornei:

`TreinoAoVivoWidget.swift` vive em `AlmaJejumWidget/` e é compilado **só na
extensão**. A `TelaBloqueadaDoTreino` é `private` e o arquivo não está no alvo
do app — este harness, que roda dentro do app, não a alcança.

**O contorno óbvio seria copiar a view para o app e renderizar a cópia. Não
fiz, e não vou fazer:** seria fotografar uma réplica e chamar de evidência da
tela que envia. É exatamente o que o `CLAUDE.md` recusa — *"montagem própria
serve para descartar, nunca para aprovar"* — e o mesmo erro das nove rodadas de
arte de 04/09.

**O caminho honesto**, para quando houver tempo: rodar o app no simulador com
uma sessão semeada com `ultimaEdicaoEm` de mais de 60 minutos atrás, deixar o
`didSet` publicar a Live Activity, bloquear o simulador (⌘L) e capturar a tela
bloqueada. É a atividade de verdade, desenhada pelo sistema. Não tentei porque
exige controle da janela do Simulator e a frente está parada esperando o
aparelho do Assis, onde a mesma prova sai melhor.

**Até lá, o estado degradado está provado por asserção e mutação
(família `D`, 9 asserções, 5 mutações vermelhas) e por ninguém a olho.**
