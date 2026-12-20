package main

import "core:fmt"
import "core:os"
import "core:time"

// Se o osascript emperrar, a tela não pode ficar travada esperando por ele.
ESPERA_DO_LEMBRETE :: 2 * time.Second
SOM_DO_LEMBRETE :: "Glass"

Lembrete :: enum {
    Almoco_Longo,
    Jornada_Completa,
}

Regras_Dos_Lembretes :: struct {
    ligados: bit_set[Lembrete],
    carga: int,
    limite_almoco: int,
}

// O almoço que passa do limite vira lembrete e fica em vermelho na tela.
almoco_passou_do_limite :: proc(jornada: Jornada, agora: Hora, limite: int) -> bool {

    if jornada.estado != .Em_Pausa || len(jornada.pausas) == 0 {
        return false
    }

    pausa: Pausa
    pausa = jornada.pausas[len(jornada.pausas) - 1]

    if pausa.tipo != .Almoco {
        return false
    }

    return em_segundos(agora) - em_segundos(pausa.inicio) >= limite
}

// Continua valendo nas pausas depois de completar as horas, para não avisar de
// novo a cada volta do café.
completou_as_horas :: proc(jornada: Jornada, agora: Hora, carga: int) -> bool {

    if jornada.estado == .Encerrada || carga == 0 {
        return false
    }

    return segundos_trabalhados(jornada, agora) >= carga
}

lembretes_de_agora :: proc(jornada: Jornada, agora: Hora, regras: Regras_Dos_Lembretes) -> bit_set[Lembrete] {

    lembretes: bit_set[Lembrete]

    if almoco_passou_do_limite(jornada, agora, regras.limite_almoco) {
        lembretes += {.Almoco_Longo}
    }

    if completou_as_horas(jornada, agora, regras.carga) {
        lembretes += {.Jornada_Completa}
    }

    return lembretes & regras.ligados
}

regras_de_hoje :: proc(ponto: ^Ponto) -> Regras_Dos_Lembretes {

    config: Configuracao
    config = ponto.configuracao

    regras: Regras_Dos_Lembretes
    regras = Regras_Dos_Lembretes{
        carga = carga_com_abono(ponto.hoje, ponto.jornada_hoje.abono, config),
        limite_almoco = config.limite_almoco_em_minutos * SEGUNDOS_POR_MINUTO,
    }

    if config.lembrar_almoco_longo {
        regras.ligados += {.Almoco_Longo}
    }

    if config.lembrar_horas_completas {
        regras.ligados += {.Jornada_Completa}
    }

    return regras
}

// Os textos vão dentro de um script AppleScript entre aspas; por isso não
// podem ter aspas.
texto_do_lembrete :: proc(lembrete: Lembrete, config: Configuracao) -> string {

    switch lembrete {
    case .Almoco_Longo:
        return fmt.tprintf("O almoço já passou de %d minutos.", config.limite_almoco_em_minutos)
    case .Jornada_Completa:
        return "Você completou as horas do dia."
    }

    return ""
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
    ativos = lembretes_de_agora(ponto.jornada_hoje, get_hora_atual(), regras_de_hoje(ponto))

    for lembrete in ativos - ponto.lembretes_ativos {
        mostrar_notificacao(texto_do_lembrete(lembrete, ponto.configuracao))
    }

    ponto.lembretes_ativos = ativos
}
