package main

import "core:fmt"
import "core:os"
import "core:time"

// O almoço que passa disso vira lembrete e fica em vermelho na tela.
LIMITE_ALMOCO :: 1 * SEGUNDOS_POR_HORA

// Se o osascript emperrar, a tela não pode ficar travada esperando por ele.
ESPERA_DO_LEMBRETE :: 2 * time.Second
SOM_DO_LEMBRETE :: "Glass"

// Os textos vão dentro de um script AppleScript entre aspas; por isso não
// podem ter aspas.
TEXTOS_DOS_LEMBRETES :: [Lembrete]string{
    .Almoco_Longo     = "O almoço já passou de 1 hora.",
    .Jornada_Completa = "Você completou as horas do dia.",
}

Lembrete :: enum {
    Almoco_Longo,
    Jornada_Completa,
}

almoco_passou_do_limite :: proc(jornada: Jornada, agora: Hora) -> bool {

    if jornada.estado != .Em_Pausa || len(jornada.pausas) == 0 {
        return false
    }

    pausa: Pausa
    pausa = jornada.pausas[len(jornada.pausas) - 1]

    if pausa.tipo != .Almoco {
        return false
    }

    return em_segundos(agora) - em_segundos(pausa.inicio) >= LIMITE_ALMOCO
}

// Continua valendo nas pausas depois de completar as horas, para não avisar de
// novo a cada volta do café.
completou_as_horas :: proc(jornada: Jornada, agora: Hora, carga: int) -> bool {

    if jornada.estado == .Encerrada || carga == 0 {
        return false
    }

    return segundos_trabalhados(jornada, agora) >= carga
}

lembretes_de_agora :: proc(jornada: Jornada, agora: Hora, carga: int) -> bit_set[Lembrete] {

    lembretes: bit_set[Lembrete]

    if almoco_passou_do_limite(jornada, agora) {
        lembretes += {.Almoco_Longo}
    }

    if completou_as_horas(jornada, agora, carga) {
        lembretes += {.Jornada_Completa}
    }

    return lembretes
}

// Notificação do macOS, que aparece mesmo com a janela atrás de outras.
mostrar_notificacao :: proc(texto: string) {

    when ODIN_OS != .Darwin {
        fmt.println("Lembrete:", texto)
        return
    }

    script: string
    script = fmt.tprintf(`display notification "%s" with title "%s" sound name "%s"`, texto, TITLE, SOM_DO_LEMBRETE)

    processo, erro := os.process_start({command = []string{"osascript", "-e", script}})
    if erro != nil {
        fmt.eprintln("Erro ao mostrar o lembrete -", erro)
        return
    }

    _, erro = os.process_wait(processo, ESPERA_DO_LEMBRETE)
    if erro == nil {
        return
    }

    fmt.eprintln("O lembrete nao respondeu e foi cancelado -", erro)
    _ = os.process_kill(processo)
    _, _ = os.process_wait(processo)
}

atualizar_lembretes :: proc(ponto: ^Ponto) {

    ativos: bit_set[Lembrete]
    ativos = lembretes_de_agora(ponto.jornada_hoje, get_hora_atual(), carga_com_abono(ponto.hoje, ponto.jornada_hoje.abono))

    textos := TEXTOS_DOS_LEMBRETES

    for lembrete in ativos - ponto.lembretes_ativos {
        mostrar_notificacao(textos[lembrete])
    }

    ponto.lembretes_ativos = ativos
}
