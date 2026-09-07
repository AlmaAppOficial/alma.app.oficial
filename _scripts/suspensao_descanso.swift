// suspensao_descanso.swift
// Alma — o processo que é SUSPENSO DE VERDADE para provar o conserto.
//
// Este programa roda as DUAS implementações lado a lado, no mesmo processo, com
// a mesma duração e no mesmo instante de partida:
//
//   ANTIGO — um `Timer` de 1 s decrementando `contador`. É o código que estava
//            em `WorkoutSessionView.startRest()` até 07/09/2026, copiado linha
//            por linha. Ele existe aqui como CONTROLE POSITIVO: se ele NÃO
//            congelar, a suspensão não aconteceu e o experimento inteiro não
//            prova nada — e o script chamador aborta em vez de dar verde.
//
//   NOVO   — `DescansoEmCurso`, de `Shared/Corpo/DescansoDoTreino.swift`, o
//            código de produção. Nada é contado: `restante(agora:)` subtrai.
//
// O `_scripts/suspensao_descanso.sh` manda SIGSTOP neste processo (que é o que
// o iOS faz ao app quando a tela bloqueia: o RunLoop para e os timers deixam de
// disparar), espera MAIS que a duração do descanso, manda SIGCONT e lê a linha
// escrita depois da retomada.
//
// A cada tique o processo reescreve o arquivo passado em argv[1]:
//     <hora unix> contador=<n> restante=<s> acabou=<0|1>

import Foundation

let argumentos = CommandLine.arguments
guard argumentos.count >= 3,
      let duracao = Double(argumentos[2]) else {
    FileHandle.standardError.write(Data("uso: suspensao <arquivo> <duracao>\n".utf8))
    exit(3)
}
let arquivo = URL(fileURLWithPath: argumentos[1])

let comecouEm = Date()

// ── NOVO: o código de produção. Uma data, nenhuma contagem. ──────────────────
let descanso = DescansoEmCurso(comecouEm: comecouEm, duracao: duracao)

// ── ANTIGO: o código que tinha o defeito, preservado para ser o controle. ────
var contador = Int(duracao)

func anotar() {
    let agora = Date()
    let linha = String(format: "%.3f contador=%d restante=%.3f acabou=%d",
                       agora.timeIntervalSince1970,
                       contador,
                       descanso.restante(agora: agora),
                       descanso.acabou(agora: agora) ? 1 : 0)
    try? linha.write(to: arquivo, atomically: true, encoding: .utf8)
}

anotar()
print("PRONTO \(ProcessInfo.processInfo.processIdentifier)")
fflush(stdout)

// O tique do código ANTIGO, idêntico ao que estava na View.
Timer.scheduledTimer(withTimeInterval: 1, repeats: true) { _ in
    if contador > 0 { contador -= 1 }
    anotar()
}

// Teto de segurança: o processo não pode ficar vivo para sempre se o script
// chamador morrer no meio.
Timer.scheduledTimer(withTimeInterval: duracao * 10 + 60, repeats: false) { _ in
    exit(0)
}

RunLoop.main.run()
