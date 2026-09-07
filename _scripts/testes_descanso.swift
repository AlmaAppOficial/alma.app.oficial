// testes_descanso.swift
// Alma — o descanso entre séries exercitado FORA do simulador.
//
// Compila `DescansoDoTreino.swift` com `swiftc` e prova as regras com datas
// fabricadas. Cada asserção tem mutação correspondente em
// `_scripts/mutacao_descanso.sh`.
//
// ⚠️ O QUE ESTE ARQUIVO NÃO PROVA, e por isso ele não vem sozinho:
//    datas fabricadas não são um app suspenso. Um `Timer` decrementando uma
//    variável passaria em TODAS as asserções abaixo se alguém as escrevesse
//    para ele — porque no Mac, num processo vivo, o timer decrementa direito.
//    A prova de que a SUSPENSÃO deixou de matar o descanso é o
//    `_scripts/suspensao_descanso.sh`, que suspende um processo de verdade.
//
// Rodar:  _scripts/rodar_testes_descanso.sh
// Saída:  0 = verde · 1 = vermelho

import Foundation

var passou = 0
var falhou: [String] = []

func confere(_ ok: Bool, _ nome: String, _ observado: @autoclosure () -> String = "") {
    if ok {
        passou += 1
        print("  ✓ \(nome)")
    } else {
        falhou.append(nome)
        print("  ✗ \(nome) — OBSERVADO: \(observado())")
    }
}

let t0 = Date(timeIntervalSince1970: 1_757_240_000)   // 2025-09-07 (UTC)
let d  = DescansoEmCurso(comecouEm: t0, duracao: 60)

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ D · O DESCANSO É LIDO DO RELÓGIO ═══")

// D1 · o descanso é o INSTANTE do fim, não uma contagem
confere(d.terminaEm == t0.addingTimeInterval(60),
        "D1 o descanso guarda o instante em que acaba",
        "\(d.terminaEm) vs \(t0.addingTimeInterval(60))")

// D2 · O CORAÇÃO DO CONSERTO.
// Ninguém tiquetaqueou nada entre t0 e t0+45: o número certo sai da subtração.
// É esta asserção que um `Timer` suspenso NÃO consegue satisfazer no aparelho.
confere(d.restante(agora: t0.addingTimeInterval(45)) == 15,
        "D2 45 s depois faltam 15 s, sem ninguém ter contado",
        "\(d.restante(agora: t0.addingTimeInterval(45)))")

// D3 · o descanso vence sozinho, mesmo que a leitura só aconteça muito depois.
// Este é o cenário do relato: telefone bloqueado por dez minutos num descanso
// de um minuto. Ao voltar, o descanso está VENCIDO — não faltando 47 s.
confere(d.acabou(agora: t0.addingTimeInterval(600)),
        "D3 dez minutos de bolso vencem um descanso de um minuto")
confere(d.restante(agora: t0.addingTimeInterval(600)) == 0,
        "D3b e o que falta é zero, não um resto congelado",
        "\(d.restante(agora: t0.addingTimeInterval(600)))")

// D4 · piso em zero — relógio adiantado pela pessoa não produz negativo
confere(d.restante(agora: t0.addingTimeInterval(10_000)) == 0,
        "D4 descanso muito vencido devolve 0, nunca negativo",
        "\(d.restante(agora: t0.addingTimeInterval(10_000)))")

// D5 · teto na duração — relógio ATRASADO pela pessoa no meio do descanso não
// transforma um descanso de 60 s num de uma hora
confere(d.restante(agora: t0.addingTimeInterval(-3600)) == 60,
        "D5 relógio atrasado no meio do descanso recomeça, não estica",
        "\(d.restante(agora: t0.addingTimeInterval(-3600)))")

// D6 · o mostrador. 60 no primeiro quadro, 1 durante o último segundo inteiro,
// 0 só no fim. Truncar em vez de arredondar para cima pula valores.
confere(d.segundosNoMostrador(agora: t0) == 60,
        "D6a mostrador começa em 60", "\(d.segundosNoMostrador(agora: t0))")
confere(d.segundosNoMostrador(agora: t0.addingTimeInterval(0.1)) == 60,
        "D6b ainda 60 um décimo depois",
        "\(d.segundosNoMostrador(agora: t0.addingTimeInterval(0.1)))")
confere(d.segundosNoMostrador(agora: t0.addingTimeInterval(59.5)) == 1,
        "D6c mostra 1 durante o último segundo",
        "\(d.segundosNoMostrador(agora: t0.addingTimeInterval(59.5)))")
confere(d.segundosNoMostrador(agora: t0.addingTimeInterval(60)) == 0,
        "D6d zera no fim", "\(d.segundosNoMostrador(agora: t0.addingTimeInterval(60)))")

// D7 · FUSO HORÁRIO. `Date` é instante absoluto: mudar o fuso do processo (voo,
// horário de verão) não move nenhuma das duas pontas da subtração. A asserção
// existe porque a alternativa óbvia — guardar hora de parede — quebraria aqui.
let fusoOriginal = TimeZone.current
let antes = d.restante(agora: t0.addingTimeInterval(30))
setenv("TZ", "Pacific/Kiritimati", 1)   // UTC+14
tzset()
let depois = d.restante(agora: t0.addingTimeInterval(30))
setenv("TZ", fusoOriginal.identifier, 1)
tzset()
confere(antes == depois && depois == 30,
        "D7 trocar de fuso não mexe no que falta de descanso",
        "antes \(antes) · depois \(depois)")

// D8 · a fração do anel sai do relógio e da duração REAL, não de /60 fixo
confere(abs(d.fracao(agora: t0.addingTimeInterval(30)) - 0.5) < 0.001,
        "D8a metade do descanso = meio anel",
        "\(d.fracao(agora: t0.addingTimeInterval(30)))")
let curto = DescansoEmCurso(comecouEm: t0, duracao: 30)
confere(abs(curto.fracao(agora: t0.addingTimeInterval(15)) - 0.5) < 0.001,
        "D8b um descanso de 30 s também desenha meio anel na metade",
        "\(curto.fracao(agora: t0.addingTimeInterval(15)))")
confere(d.fracao(agora: t0.addingTimeInterval(600)) == 0,
        "D8c anel vazio no descanso vencido")

// ═══════════════════════════════════════════════════════════════════════════
print("\n═══ A · O AVISO ═══")

// A1 · o identificador NÃO pode começar com `workout` — esse prefixo pertence
// ao dono `.corpo`, que é limpo inteiro sempre que alguém mexe no interruptor
// de água. Ver o cabeçalho da `GradeDeLembretes`.
confere(RegrasDeDescanso.idDoAviso.hasPrefix("descanso_"),
        "A1 o aviso tem prefixo próprio (`descanso_`)", RegrasDeDescanso.idDoAviso)
confere(!RegrasDeDescanso.idDoAviso.hasPrefix("workout"),
        "A1b e NÃO cai no dono `.corpo`", RegrasDeDescanso.idDoAviso)

// A2 · o texto não promete resultado e não empurra.
let textoDoAviso = RegrasDeDescanso.tituloDoAviso + " " + RegrasDeDescanso.corpoDoAviso
let proibidas = ["emagre", "queima", "resulta", "garant", "bora", "vamos lá",
                 "você consegue", "não desista", "grátis", "gratuito", "teste grátis"]
let achadas = proibidas.filter { textoDoAviso.lowercased().contains($0) }
confere(achadas.isEmpty, "A2 aviso sem promessa de resultado e sem empurrão",
        "achou: \(achadas)")

// A3 · PT-BR, não PT-PT.
let ptpt = ["ecrã", "telemóvel", "ginásio", "a começar", "autocarro", "casa de banho"]
confere(ptpt.filter { textoDoAviso.lowercased().contains($0) }.isEmpty,
        "A3 aviso em PT-BR")

// ═══════════════════════════════════════════════════════════════════════════
print("\n══════════════════════════════════════════════")
print("  \(passou) verdes · \(falhou.count) vermelhas")
if !falhou.isEmpty {
    print("  VERMELHAS:")
    falhou.forEach { print("    · \($0)") }
}
print("  O QUE ESTE HARNESS NÃO EXECUTA, declarado:")
print("    · a SUSPENSÃO de verdade — é `_scripts/suspensao_descanso.sh`, que")
print("      manda SIGSTOP num processo real e traz o controle positivo junto;")
print("    · nenhuma View — que `startRest` grave a data e que `skipRest`")
print("      cancele o aviso é auditoria de simulador, não isto;")
print("    · `UNUserNotificationCenter` (só existe no aparelho) — agendar e")
print("      cancelar de fato não são exercitados aqui;")
print("    · o toque na notificação (exige XCUITest, que este projeto não tem).")
print("══════════════════════════════════════════════")
exit(falhou.isEmpty ? 0 : 1)
