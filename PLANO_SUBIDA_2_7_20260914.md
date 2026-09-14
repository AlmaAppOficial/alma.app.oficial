# O caminho até a loja — treino na tela bloqueada

**14/09/2026 · branch `feat/descanso-relogio-parede` · PLANO, nada executado**

⚠️ **Nada aqui foi feito.** Sem `git push`, sem merge, sem arquivar, sem
submeter. Cada gate é do Assis, explícito, na conversa.

---

## A boa notícia que muda o custo de tudo

```
git merge-base --is-ancestor feat/build84-chat-e-ciclos feat/descanso-relogio-parede
  → SIM
git log feat/build84-chat-e-ciclos ^feat/descanso-relogio-parede
  → VAZIO
```

**A linha de release não andou desde a base comum (`0bb04a4`).** Esta branch é
descendente direta dela.

**Consequência: o merge é `fast-forward`. ZERO conflito.** O medo do
`WorkoutSessionView.swift` não se aplica — não há duas versões a casar, há uma
só, que é esta. O arquivo foi reescrito aqui, mas ninguém mais o tocou.

⚠️ **Isto vale enquanto ninguém commitar na release.** Se alguém commitar, a
conta muda e eu refaço a medição antes de qualquer merge.

---

## 1. O que exatamente vai subir — 17 commits

Do mais antigo para o mais novo. Os dois primeiros já eram conhecidos dele.

| # | commit | o que faz |
|---|---|---|
| 1 | `2b5f373` | **O cronômetro de descanso passa a ser LIDO do relógio.** O defeito que ele relatou: travar o telefone congelava o contador. Guarda-se o instante em que o descanso acaba; o resto é derivado. Prova por SIGSTOP real. |
| 2 | `927cec7` | O desenho do estado, para revisão. Só documento. |
| 3 | `6aea09c` | **A sessão de treino vira dado de processo** (`TreinoStore`) e sobrevive ao app morrer. Antes, uma ligação longa fazia a pessoa voltar para a lista como se nunca tivesse começado. |
| 4 | `1472874` | Abrir o módulo Corpo com sessão em curso já cai na aba Treino. |
| 5 | `1208b1e` | A decisão do aviso de fim de descanso sai da View e vira reprovável por mutação. Fechou uma lacuna em que o aviso podia ser apagado sem nada ficar vermelho. |
| 6 | `97a7368` | **A identidade da sessão para de ser fabricada a cada acesso.** `?? UUID()` numa propriedade computada devolvia identidade nova a cada redesenho. |
| 7 | `f6085cf` | **A camada de dois escritores** — `Marcador`, `relogioDeEdicao`, `aplicar()`. É o que impede o toque duplo de avançar duas séries. Mais o entitlement da extensão. |
| 8 | `8950d11` | **A sessão muda de `UserDefaults.standard` para o App Group**, com migração que copia, relê, confere e só então apaga a origem. |
| 9 | `596f008` | O caminho de escrita que os **dois processos** usam: lê do disco → aplica → grava. |
| 10 | `c1435a8` | ☠️ **OS BOTÕES na tela bloqueada.** Live Activity com `LiveActivityIntent`. É a funcionalidade que ele pediu. |
| 11 | `b841922` | ☠️ **O retorno de conclusão sai da View, e o dia para de se perder.** Concluir pela tela bloqueada não gravava `workoutDays`. **Este é o conserto que ele nunca viu rodar.** |
| 12 | `81c0fd0` | Conserto de um arnês que eu deixei em exit 3 (não compilou) no commit anterior. |
| 13 | `1f06cf5` | O card do treino esquecido degrada para "Ainda treinando?" depois de 60 min, e a sessão concluída para de reabrir sozinha. |
| 14 | `454bdd2` | O roteiro da corrida guiada. Só documento e script de leitura. |
| 15 | `32c50f9` | **Mudar o número de séries** durante a sessão — o domínio. |
| 16 | `a440610` | A interface das séries: o controle `− N +` e o caminho até o editor de padrão. |
| 17 | `624bb2e` | A conferência visual do controle, com o canário de bytes. |

**Placar acumulado:** 130 asserções verdes, 43 mutações vermelhas, 0 furos,
build de simulador e de device assinado verdes.

**O que NUNCA rodou no aparelho dele:** tudo do `b841922` em diante — commits
11 a 17. Ele testou o build de 08/09, que continha até o `c1435a8`.

---

## 2. A estrutura do app — o que é novo de verdade

Esta é a parte que quebra no arquivamento, não na compilação.

### ✅ O que JÁ EXISTE na release (medido)

- **O alvo da extensão** — `AlmaJejumWidgetExtension` aparece 14 vezes no
  `project.pbxproj` da release. **Não é alvo novo.** Eu reaproveitei em vez de
  criar, e é por isso que não há App ID novo, nem perfil novo, nem passo novo
  no portal.
- **O App Group** `group.com.almaapp.shared` — já no `iOS.entitlements`, no
  `AlmaWatch` e no `AlmaComplication`.
- **O App Group no App ID da extensão** — o Assis ligou em 07/09, e eu **provei
  no binário** com os dois mundos (com a chave o `.appex` tem o grupo; sem ela
  não tem; e o `.app` continua tendo nos dois — o controle positivo que dá
  sentido ao zero).

### ⚠️ O que é NOVO (a mudança estrutural, e é pequena)

1. **`AlmaJejumWidget/AlmaJejumWidget.entitlements`** — arquivo novo.
2. **`CODE_SIGN_ENTITLEMENTS`** nas duas configurações do alvo da extensão —
   **0 ocorrências na release hoje**, 2 nesta branch.
3. **Seis arquivos do `Shared/` entraram no alvo da extensão** — o contrato, a
   decisão, os intents, o estado, o store e `Exercicio.swift`. O jejum precisava
   de um só; a do treino ESCREVE, e por isso precisa da regra do lado de lá.
4. **`INFOPLIST_KEY_CFBundleDisplayName`** de `Jejum` para `Alma` — é o nome que
   ele vê em *Ajustes › Alma › Atividades ao Vivo*, e ele mentia.

**O que NÃO muda:** bundle id (`com.almaapp.app.JejumAoVivo`, literal),
Team ID, número de alvos.

⚠️ **O risco real do arquivamento** é o perfil de provisionamento da extensão
precisar do App Group na hora de assinar em Release. No Debug de device já
funcionou e está provado. Em Release o `CODE_SIGN_STYLE = Automatic` deve
resolver, **mas isso eu não medi** — só se mede arquivando. É o primeiro ponto
a falhar, e o script para ali sem subir nada.

---

## 3. Versão e build

| | agora | proposto |
|---|---|---|
| `MARKETING_VERSION` | 2.6 | **2.7** |
| `CURRENT_PROJECT_VERSION` | 106 | **107** |

**2.7 e não 2.6.1:** é funcionalidade nova e visível, não correção.

⚠️ São **14 ocorrências de cada** no `project.pbxproj`. Têm de mudar todas —
alvo com número diferente é rejeição no upload, e é o tipo de coisa que passa
no build e falha na validação.

---

## 4. O que a Apple vai olhar

**Live Activity com botões é superfície nova**, mas não aciona declaração nova:

- **Sem permissão nova.** Atividades ao Vivo têm autorização própria do iOS,
  concedida pela pessoa; não há chave de privacidade a declarar.
- **Sem dado novo saindo do aparelho.** `pushType: nil` — a atividade é local, o
  estado vai do App Group para o `.appex` no mesmo telefone. **Zero rede.** Isso
  importa para a corregedoria: nome de exercício e número de série **não saem**.
- **Sem alegação de saúde.** Os textos são "Treino concluído", "N de N
  exercícios · X min", "Ainda treinando?", "Descanso terminado". Nenhuma
  promessa de resultado, nenhum elogio, nenhum empurrão — Regra 3.1.
- **PT-BR** em tudo.

**Nota ao revisor, a acrescentar** (uma frase): *"Esta versão traz o cronômetro
de descanso e os controles do treino na tela bloqueada (Live Activity). Para
ver: Corpo › Treino › iniciar um treino › concluir uma série › bloquear o
telefone. Requer iOS 17 para os botões; no iOS 16.2–16.9 a atividade aparece
sem botões, e a própria tela explica."*

⚠️ **Declarar de mais, nunca de menos** — a régua do `CLAUDE.md` para lojas.

---

## 5. ⚠️ O gate do `CLAUDE.md` que não pode ser esquecido

**Reconferir o custom claim `isPremium` da conta de demonstração**
(`ByPa2jlPLiNGTUzX3hKS3IfCuvp1`, `contact@almaappoficial.com`) **antes de
submeter.**

É estado de DADOS, não de código: pode ter mudado sem ninguém tocar no
repositório. Se der `false` ou ausente, o revisor bate no paywall nas
funcionalidades que foi testar, e a falha só aparece como rejeição.

**Não achei script pronto para isto** — o `testar_regra_entitlements.mjs` testa
outra coisa. É uma chamada REST ao Identity Toolkit, de segundos. **Preciso de
credencial para rodar, e não vou pedir nem manusear:** ou o Assis roda, ou ele
me diz como a sessão anterior fez. **Item aberto, e bloqueante para submeter.**

---

## 6. A sequência, com os gates

```
 0. [EU]     reconferir que a release não andou (refazer a medição do topo)
 1. [ASSIS]  "sim, faz o merge"
 2. [EU]     merge fast-forward → feat/build84-chat-e-ciclos
 3. [EU]     bump 2.7 / 107 nas 14+14 ocorrências
 4. [EU]     build de simulador + os 3 arnêses + mutação  (~8 min)
 5. [ASSIS]  "sim, faz o push"                    ← GATE
 6. [EU]     git push
 7. [EU]     tf_archive_107.sh — archive + portão de conteúdo + export
             + validate  (~15 min, e é aqui que a assinatura da extensão
             em Release é testada de verdade)
 8. [ASSIS]  conferir o claim isPremium           ← GATE, bloqueante
 9. [ASSIS]  "sim, faz o upload"                  ← GATE
10. [EU]     upload ao ASC — e PARO AQUI
11. [ASSIS]  criar a versão 2.7 no ASC, escolher o build, nota ao revisor,
             "Enviar para revisão"                ← só ele
```

**O `tf_archive_107.sh` terminará no upload, de propósito**, como o 106. O botão
final é dele.

### O portão de conteúdo do build 107

Clonado do `tf_archive_106.sh`, com marcadores contra as duas armadilhas
conhecidas (nada de acento, nada de literal com menos de 16 bytes):

```
presença  "AtributosDoTreinoAoVivo"   (tipo novo)        → ≥1
presença  "ConcluirSerieIntent"       (tipo novo)        → ≥1
presença  "planoDeConclusao"          (método novo)      → ≥1
CONTROLE+ "RegistroDeSeries"          (já estava na 106) → ≥1
CONTROLE− "TipoQueNaoExiste_XYZ"                         → 0
```

**Sem o controle positivo o portão está cego e o script para.**

---

## 7. Quanto tempo do "sim" dele até a fila da Apple

**Cerca de 40 minutos de trabalho meu, mais o tempo dele nos três gates.** O
grosso é o archive (~15 min) e a validação. A revisão da Apple depois disso é
dela — normalmente de horas a um dia.

⚠️ **Isso é se nada falhar.** O ponto de falha mais provável é o passo 7, a
assinatura da extensão em Release com o App Group — nunca foi exercitada, e só
se exercita arquivando. Se falhar ali, **não sobe nada** e eu volto com o erro.

---

## 8. O custo da opção 2, nomeado

Subir sem a corrida guiada leva à loja, **para todos os usuários**:

- o conserto do `logRegistrado` (commit 11) **sem nunca ter rodado num
  aparelho** — e se ele falhar, falha em silêncio: o treino concluído pela tela
  bloqueada não grava o dia, e a pessoa só descobre na aba Insights, semanas
  depois, sem nada no log;
- o card degradado (13), que **ninguém viu a olho** — está provado por asserção
  e mutação, e por mais nada;
- o controle de séries (16), cujo **toque nunca aconteceu** — as capturas provam
  que o botão está lá, não que ele funciona.

**O que está sólido em qualquer cenário:** o cronômetro pelo relógio (provado
por SIGSTOP), a sobrevivência da sessão, a idempotência do toque duplo, a
migração para o App Group, e os botões em si — **estes ele testou no aparelho em
08/09 e aprovou**.

**A corrida guiada custa ~15 minutos dele e cobre os três buracos de uma vez.**
