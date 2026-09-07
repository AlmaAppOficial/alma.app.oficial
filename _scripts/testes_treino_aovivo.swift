// testes_treino_aovivo.swift
// Alma — o treino na TELA BLOQUEADA, exercitado fora do simulador.
//
// Este arnês nasceu em 07/09/2026 junto com o widget de treino com botões.
// Ele cobre o que os outros dois não cobriam, e cada família existe por causa
// de um defeito concreto — não por simetria de tabela.
//
//   A · O AVISO DE FIM DE DESCANSO. Família criada por causa de uma LACUNA DE
//       COBERTURA achada no merge com o `TreinoStore`: o agendamento do aviso
//       podia ser removido por um merge com TODOS os arnêses continuando
//       verdes, porque nenhum deles enxerga `UNUserNotificationCenter`. A
//       decisão saiu da View para `planoDeAviso` e passou a ser exercitável.
//
// Mutações em `_scripts/mutacao_treino_aovivo.sh`. Uma família sem mutação
// vermelha não conta como coberta.
//
// Rodar:  _scripts/rodar_testes_treino_aovivo.sh
// Saída:  0 = verde · 1 = vermelho

import Foundation

var passou = 0
var falhou: [String] = []

func confere(_ ok: Bool, _ nome: String, _ observado: @autoclosure () -> String = "") {
    if ok { passou += 1; print("  ✓ \(nome)") }
    else { falhou.append(nome); print("  ✗ \(nome) — OBSERVADO: \(observado())") }
}

// Uma data fixa. Nada aqui lê o relógio do Mac: teste que depende de `Date()`
// passa hoje e reprova quando a máquina estiver lenta.
let AGORA = Date(timeIntervalSince1970: 1_757_000_000)

// ═══════════════════════════════════════════════════════════════════════════
print("═══ A · O AVISO DE FIM DE DESCANSO ═══")

// A1 — sem descanso, cancela. Não existe "agendar por precaução".
confere(planoDeAviso(paraDescanso: nil, agora: AGORA) == .cancelar,
        "A1 sem descanso → cancelar",
        "\(planoDeAviso(paraDescanso: nil, agora: AGORA))")

// A2 — descanso recém-começado agenda a duração inteira.
let recem = DescansoEmCurso(comecouEm: AGORA, duracao: 60)
confere(planoDeAviso(paraDescanso: recem, agora: AGORA) == .agendar(daquiA: 60),
        "A2 descanso recém-começado → agendar 60 s",
        "\(planoDeAviso(paraDescanso: recem, agora: AGORA))")

// A3 — ⚠️ A ASSERÇÃO QUE CARREGA A REGRA. Sessão restaurada no meio do
// descanso reagenda o QUE SOBROU, não a constante.
//
// 43 s, e não 60, de propósito (CLAUDE.md, Regra 1.1): com um fixture de 60 s
// esta asserção passaria tanto com `restante` quanto com `duracaoPadrao`, e
// não protegeria nada. Foi assim que a L3 do `testes_brechas.mjs` ficou cega.
let comecouHa17s = DescansoEmCurso(comecouEm: AGORA.addingTimeInterval(-17), duracao: 60)
let planoA3 = planoDeAviso(paraDescanso: comecouHa17s, agora: AGORA)
confere(planoA3 == .agendar(daquiA: 43),
        "A3 restaurado no meio → agenda os 43 s que sobraram (≠ 60 da constante)",
        "\(planoA3)")

// A4 — descanso vencido cancela. NÃO agenda zero: um aviso de zero segundo
// dispara na hora, avisando do fim de um descanso que a pessoa já viu acabar.
let vencido = DescansoEmCurso(comecouEm: AGORA.addingTimeInterval(-120), duracao: 60)
confere(planoDeAviso(paraDescanso: vencido, agora: AGORA) == .cancelar,
        "A4 descanso vencido → cancelar (e não agendar 0 s)",
        "\(planoDeAviso(paraDescanso: vencido, agora: AGORA))")

// A5 — exatamente no instante do fim já é cancelar. A borda é fechada do lado
// do cancelamento, senão sobra um agendamento de 0 s no último quadro.
let naBorda = DescansoEmCurso(comecouEm: AGORA.addingTimeInterval(-60), duracao: 60)
confere(planoDeAviso(paraDescanso: naBorda, agora: AGORA) == .cancelar,
        "A5 na borda exata do fim → cancelar",
        "\(planoDeAviso(paraDescanso: naBorda, agora: AGORA))")

// A6 — CONTROLE POSITIVO DO MÉTODO. Se esta asserção aceitar um plano
// visivelmente errado, a família A inteira não está lendo nada.
// Ver a armadilha do `strings` no APK (CLAUDE.md).
let planoErrado = PlanoDoAviso.agendar(daquiA: 999)
confere(planoErrado != planoA3,
        "A6 controle positivo: a comparação ENXERGA um plano errado",
        "✗✗ ASSERÇÃO CEGA — .agendar(999) foi considerado igual a \(planoA3)")

// ═══════════════════════════════════════════════════════════════════════════
print("\n─────────────────────────────")
print("passou: \(passou) · falhou: \(falhou.count)")
print("""
O QUE ESTE ARNÊS **NÃO** COBRE, declarado:
  · que a View chame `planoDeAviso` nos ganchos certos — é auditoria de
    simulador, não isto;
  · que o `UNUserNotificationCenter` receba e cumpra o pedido, nem que o
    aviso chegue com o telefone travado (só existe no aparelho);
  · nenhuma View, nenhum ActivityKit, nenhum botão.
A lacuna DIMINUIU com a família A — não fechou.
""")
if !falhou.isEmpty { print("VERMELHO: \(falhou)"); exit(1) }
print("VERDE"); exit(0)
