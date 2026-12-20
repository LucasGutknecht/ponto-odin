package main

import "core:c/libc"
import "core:fmt"
import "core:time"
import "core:time/datetime"

SEGUNDOS_POR_MINUTO :: 60
MINUTOS_POR_HORA :: 60
SEGUNDOS_POR_HORA :: MINUTOS_POR_HORA * SEGUNDOS_POR_MINUTO

// Feriados nacionais de data fixa.
FERIADOS_FIXOS :: [?]Dia_Do_Ano{
    {1, 1}, {4, 21}, {5, 1}, {9, 7}, {10, 12}, {11, 2}, {11, 15}, {11, 20}, {12, 25},
}

// Os móveis, em dias contados a partir da Páscoa. Carnaval e Corpus Christi
// são ponto facultativo; por isso todos juntos podem ser desligados na
// configuração.
FERIADOS_MOVEIS :: [?]int{
    -48, // Carnaval, segunda
    -47, // Carnaval, terça
    -2,  // Sexta-feira Santa
    60,  // Corpus Christi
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

eh_feriado_fixo :: proc(d: Data) -> bool {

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

// Algoritmo anônimo gregoriano (Meeus/Jones/Butcher); as letras seguem a
// notação dele, por isso não têm nomes.
pascoa :: proc(ano: int) -> Data {

    a := ano % 19
    b := ano / 100
    c := ano % 100
    d := b / 4
    e := b % 4
    f := (b + 8) / 25
    g := (b - f + 1) / 3
    h := (19 * a + b - d - g + 15) % 30
    i := c / 4
    k := c % 4
    l := (32 + 2 * e + 2 * i - h - k) % 7
    m := (a + 11 * h + 22 * l) / 451

    return Data{ano, (h + l - 7 * m + 114) / 31, (h + l - 7 * m + 114) % 31 + 1}
}

somar_dias :: proc(d: Data, dias: int) -> Data {

    resultado, erro := datetime.add_days_to_date(datetime.Date{i64(d.ano), i8(d.mes), i8(d.dia)}, i64(dias))
    fmt.assertf(erro == nil, "data invalida: %v + %d dias", d, dias)

    return Data{int(resultado.year), int(resultado.month), int(resultado.day)}
}

eh_feriado_movel :: proc(d: Data) -> bool {

    domingo_de_pascoa: Data
    domingo_de_pascoa = pascoa(d.ano)

    for dias in FERIADOS_MOVEIS {
        if somar_dias(domingo_de_pascoa, dias) == d {
            return true
        }
    }

    return false
}

carga_do_dia :: proc(d: Data, config: Configuracao) -> int {

    if eh_feriado_fixo(d) {
        return 0
    }

    if config.feriados_moveis && eh_feriado_movel(d) {
        return 0
    }

    return config.carga_em_minutos[int(dia_da_semana(d))] * SEGUNDOS_POR_MINUTO
}

saldo_texto :: proc(segundos: int) -> string {

    if segundos < 0 {
        return fmt.tprintf("-%s", hora_texto(hora_de_segundos(-segundos)))
    }

    return fmt.tprintf("+%s", hora_texto(hora_de_segundos(segundos)))
}
