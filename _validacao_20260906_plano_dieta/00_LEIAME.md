# Plano do scan na Dieta (iOS) — validação de 2026-09-06

Correção espelhando o Android (`alma-android`, `claude/diet-meal-plan-missing-4frvcd`,
commit `01d7704`, regra `PlanoNaDieta`).

## O que está aqui

| arquivo | o que é |
|---|---|
| `10_base_plano.txt` | linha de base — 33 asserções verdes contra o código de produção |
| `11_..._m1_campo_novo.txt` | M1: `Meal` ganha campo NÃO-opcional → P1/P1b vermelhas |
| `12_..._m2_apaga_o_comido.txt` | M2: `aplicar` volta a sobrescrever o diário → P7/P7b/P11 vermelhas (canário P7c fica verde) |
| `13_..._m3_desfazer_apaga.txt` | M3: `desfazer` apaga o que foi comido → P13/P13b vermelhas |
| `14_..._m4_meta_sem_teto.txt` | M4: `metaDoPlano` sem teto → P17c vermelha |
| `15_..._m5_macro_sem_quinhao.txt` | M5: macro por divisão igual → P5b vermelha |
| `16_..._m6_id_instavel.txt` | M6: id da refeição deixa de ser estável → P3c/P9/P11 vermelhas |
| `17_fecho.txt` | verde de novo, arquivos idênticos aos originais |
| `31_persistencia.txt` | harness DENTRO do app (`-testePersistencia 1`), com dois canários |
| `33_semeadura.txt` | log do app com o plano aplicado e o dia virado |
| `34_dieta_apos_virada.png` | **a Dieta desenhada pelo app, depois da virada do dia** |

## Como reproduzir

```bash
./_scripts/mutacao_plano_na_dieta.sh          # regra pura + 6 mutações
./_scripts/build_plano_dieta_sim.sh           # build + install no simulador
./_scripts/provar_plano_dieta.sh              # harness no app + captura da Dieta
```

## Resultados medidos (não deduzidos)

- **Regra pura:** 33 asserções verdes; 6 mutações, todas vermelhas onde deviam;
  canário P7c permaneceu verde sob M2; nenhum resíduo de mutação.
  `RESUMO: 9 etapa(s) como esperado · 0 problema(s)`.
- **Dentro do app:** 36 verificações, `TUDO PASSOU`, com os dois canários vivos
  (*"refeição de HOJE sobreviveu ao reavaliar"* e *"SEM plano, a virada do dia
  continua zerando"*).
- **Tela:** `34_dieta_apos_virada.png` mostra as quatro refeições do plano com
  o prefixo `Plano · ` e a meta de 2.805 kcal, **depois** da virada do dia.
  Antes desta correção a mesma tela dizia *"Toque em + para adicionar
  alimentos"*.

## Nota de método — por que a captura não é `simctl io screenshot`

A folha do HealthKit e o alerta de notificações cobrem a tela do simulador na
primeira execução e só saem com um toque humano; a captura do simulador
fotografaria o alerta, não a Dieta (foi o que aconteceu na primeira tentativa).
A `DietaView` é desenhada de dentro do app pelo mesmo caminho do
`SmokeTestTelas.render` — `UIWindow` + `UIHostingController` + layout forçado —
que é o que faz o `body` realmente rodar. **Não** é `ImageRenderer`: foi ele
que, em 04/08, "aprovou" 43 telas produzindo 9 placeholders amarelos.

## Divergências conhecidas em relação ao Android

Ver a seção final da mensagem do commit.
