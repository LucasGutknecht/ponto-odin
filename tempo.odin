package main

import "core:c/libc"
import "core:fmt"
import "core:time"
import "core:time/datetime"

SEGUNDOS_POR_MINUTO :: 60
SEGUNDOS_POR_HORA :: 60 * SEGUNDOS_POR_MINUTO

CARGA_POR_DIA_DA_SEMANA :: [time.Weekday]int{
    .Sunday    = 0,
    .Monday    = 8 * SEGUNDOS_POR_HORA,
    .Tuesday   = 8 * SEGUNDOS_POR_HORA,
    .Wednesday = 8 * SEGUNDOS_POR_HORA,
    .Thursday  = 8 * SEGUNDOS_POR_HORA,
    .Friday    = 8 * SEGUNDOS_POR_HORA,
    .Saturday  = 0,
}

// Só os feriados nacionais de data fixa; os móveis (Sexta-feira Santa,
// Corpus Christi) mudam de dia a cada ano.
FERIADOS_FIXOS :: [?]Dia_Do_Ano{
    {1, 1}, {4, 21}, {5, 1}, {9, 7}, {10, 12}, {11, 2}, {11, 15}, {11, 20}, {12, 25},
}

Hora :: struct {
    hora, minuto, segundo: int
}

Data :: struct {
    ano, mes, dia: int
}

Dia_Do_Ano :: struct {
    mes, dia: int
}

get_tempo_local :: proc() -> ^libc.tm {

    agora: libc.time_t
    agora = libc.time(nil)

    return libc.localtime(&agora)
}

get_hora_atual :: proc() -> Hora {

    local: ^libc.tm
    local = get_tempo_local()

    return Hora{int(local.tm_hour), int(local.tm_min), int(local.tm_sec)}
}

get_data_atual :: proc() -> Data {

    local: ^libc.tm
    local = get_tempo_local()

    // O tm conta os anos a partir de 1900 e os meses a partir de 0.
    return Data{int(local.tm_year) + 1900, int(local.tm_mon) + 1, int(local.tm_mday)}
}

hora_texto :: proc(h: Hora) -> string {
    return fmt.tprintf("%02d:%02d:%02d",
                       h.hora,
                       h.minuto,
                       h.segundo)
}

em_segundos :: proc(h: Hora) -> int {
    return h.hora * SEGUNDOS_POR_HORA + h.minuto * SEGUNDOS_POR_MINUTO + h.segundo
}

hora_de_segundos :: proc(segundos: int) -> Hora {
    return Hora{segundos / SEGUNDOS_POR_HORA,
                segundos % SEGUNDOS_POR_HORA / SEGUNDOS_POR_MINUTO,
                segundos % SEGUNDOS_POR_MINUTO}
}

data_texto :: proc(d: Data) -> string {
    return fmt.tprintf("%02d/%02d/%04d",
                       d.dia,
                       d.mes,
                       d.ano)
}

dias_no_mes :: proc(ano, mes: int) -> int {

    ultimo, erro := datetime.last_day_of_month(ano, i8(mes))
    fmt.assertf(erro == nil, "mes invalido: %d/%d", mes, ano)

    return int(ultimo)
}

data_como_numero :: proc(d: Data) -> int {
    return d.ano * 10000 + d.mes * 100 + d.dia
}

eh_feriado :: proc(d: Data) -> bool {

    for feriado in FERIADOS_FIXOS {
        if feriado.mes == d.mes && feriado.dia == d.dia {
            return true
        }
    }

    return false
}

dia_da_semana :: proc(d: Data) -> time.Weekday {
    return time.weekday(time.datetime_to_time(d.ano, d.mes, d.dia, 0, 0, 0))
}

carga_do_dia :: proc(d: Data) -> int {

    if eh_feriado(d) {
        return 0
    }

    cargas := CARGA_POR_DIA_DA_SEMANA
    return cargas[dia_da_semana(d)]
}

saldo_texto :: proc(segundos: int) -> string {

    if segundos < 0 {
        return fmt.tprintf("-%s", hora_texto(hora_de_segundos(-segundos)))
    }

    return fmt.tprintf("+%s", hora_texto(hora_de_segundos(segundos)))
}
