package main

import "core:fmt"
import "core:os"
import "core:time"
import rl "vendor:raylib"

COR_DIA_MARCADO :: rl.BLUE

CELULA :: 34
DIAS_DA_SEMANA :: 7
CALENDARIO_X :: WIDTH - MARGEM - DIAS_DA_SEMANA * CELULA
TAMANHO_FONTE_CALENDARIO :: 20
RESUMO_DO_MES_Y :: MARGEM + 8 * CELULA + 8
ESPACO_LINHA_CALENDARIO :: 26
LETRAS_DA_SEMANA :: [DIAS_DA_SEMANA]cstring{"D", "S", "T", "Q", "Q", "S", "S"}
NOMES_DOS_MESES :: [12]string{
    "Janeiro", "Fevereiro", "Março", "Abril", "Maio", "Junho",
    "Julho", "Agosto", "Setembro", "Outubro", "Novembro", "Dezembro",
}

Calendario :: struct {
    ano, mes: int,
    dias_com_registro: [32]bool,
    abonos: [32]Abono,

    // Só os dias anteriores a hoje: as horas de hoje mudam a cada segundo e
    // são somadas na hora de desenhar.
    trabalhadas_dias_anteriores: int,
    extras_dias_anteriores: int,
    saldo_dias_anteriores: int,
}

marcar_dias_com_registro :: proc(calendario: ^Calendario, pasta: string) {

    calendario.dias_com_registro = {}
    calendario.abonos = {}

    for dia in 1..=dias_no_mes(calendario.ano, calendario.mes) {
        caminho: string
        caminho = caminho_do_dia(pasta, Data{calendario.ano, calendario.mes, dia})

        calendario.dias_com_registro[dia] = os.exists(caminho)

        if !calendario.dias_com_registro[dia] {
            continue
        }

        jornada: Jornada
        if carregar_jornada(caminho, &jornada) {
            calendario.abonos[dia] = jornada.abono
        }
        limpar_jornada(&jornada)
    }
}

// Só conta falta em dia útil já passado e a partir do primeiro dia
// registrado: antes dele o usuário ainda não usava o app.
eh_falta :: proc(ponto: ^Ponto, d: Data) -> bool {

    if ponto.primeiro_dia == (Data{}) {
        return false
    }

    if data_como_numero(d) < data_como_numero(ponto.primeiro_dia) {
        return false
    }

    if data_como_numero(d) >= data_como_numero(ponto.hoje) {
        return false
    }

    return carga_do_dia(d, ponto.configuracao) > 0
}

somar_horas_do_mes :: proc(ponto: ^Ponto) {

    calendario: ^Calendario
    calendario = &ponto.calendario

    calendario.trabalhadas_dias_anteriores = 0
    calendario.extras_dias_anteriores = 0
    calendario.saldo_dias_anteriores = 0

    for dia in 1..=dias_no_mes(calendario.ano, calendario.mes) {
        data: Data
        data = Data{calendario.ano, calendario.mes, dia}

        // Dias futuros já marcados (férias, folga) só contam quando chegarem,
        // como no relatório.
        if data_como_numero(data) >= data_como_numero(ponto.hoje) {
            break
        }

        if !calendario.dias_com_registro[dia] {
            if eh_falta(ponto, data) {
                calendario.saldo_dias_anteriores -= carga_do_dia(data, ponto.configuracao)
            }
            continue
        }

        jornada: Jornada
        if !carregar_jornada(caminho_do_dia(ponto.pasta, data), &jornada) {
            continue
        }

        carga: int
        carga = carga_com_abono(data, jornada.abono, ponto.configuracao)

        trabalhados: int
        trabalhados = segundos_trabalhados(jornada, ultima_marcacao(jornada))

        calendario.trabalhadas_dias_anteriores += trabalhados
        calendario.extras_dias_anteriores += horas_extras(trabalhados, carga)
        calendario.saldo_dias_anteriores += trabalhados - carga
        limpar_jornada(&jornada)
    }
}

mudar_mes :: proc(ponto: ^Ponto, quantidade: int) {

    calendario: ^Calendario
    calendario = &ponto.calendario

    calendario.mes += quantidade

    if calendario.mes < 1 {
        calendario.mes = 12
        calendario.ano -= 1
    }

    if calendario.mes > 12 {
        calendario.mes = 1
        calendario.ano += 1
    }

    marcar_dias_com_registro(calendario, ponto.pasta)
    somar_horas_do_mes(ponto)
}

// O dia anterior já está no arquivo, porque cada batida e cada edição salvam.
// Se ficou aberto, continua aberto no histórico: a saída não é inventada, o
// usuário registra a hora certa com "Registrar saída". Um dia que acabou de
// começar ainda não tem arquivo, então a jornada nova começa vazia.
virar_o_dia :: proc(ponto: ^Ponto, novo_dia: Data) {

    ontem: Data
    ontem = ponto.hoje

    ponto.hoje = novo_dia
    limpar_jornada(&ponto.jornada_hoje)

    // O dia novo só tem arquivo se foi marcado antes (férias, folga).
    caminho: string
    caminho = caminho_do_dia(ponto.pasta, novo_dia)

    if os.exists(caminho) {
        carregar_jornada(caminho, &ponto.jornada_hoje)
    }

    if ponto.dia_visto == ontem {
        ponto.dia_visto = novo_dia
    }

    if ponto.calendario.ano == ontem.ano && ponto.calendario.mes == ontem.mes {
        ponto.calendario.ano = novo_dia.ano
        ponto.calendario.mes = novo_dia.mes
    }

    marcar_dias_com_registro(&ponto.calendario, ponto.pasta)
    somar_horas_do_mes(ponto)
}

abrir_dia :: proc(ponto: ^Ponto, dia: int) {

    ponto.dia_visto = Data{ponto.calendario.ano, ponto.calendario.mes, dia}

    if ponto.dia_visto == ponto.hoje {
        return
    }

    limpar_jornada(&ponto.jornada_vista)

    caminho: string
    caminho = caminho_do_dia(ponto.pasta, ponto.dia_visto)

    // Dia sem arquivo abre vazio, para poder ser marcado.
    if !os.exists(caminho) {
        return
    }

    if !carregar_jornada(caminho, &ponto.jornada_vista) {
        ponto.dia_visto = ponto.hoje
    }
}

jornada_em_tela :: proc(ponto: ^Ponto) -> ^Jornada {

    if ponto.dia_visto == ponto.hoje {
        return &ponto.jornada_hoje
    }

    return &ponto.jornada_vista
}

// Os dias com arquivo salvo viram botão. Os outros são texto, mas também
// abrem ao clicar, para poder marcar férias e atestados.
desenhar_calendario :: proc(ponto: ^Ponto) -> (dia_clicado: int) {

    calendario: ^Calendario
    calendario = &ponto.calendario

    if rl.GuiButton({CALENDARIO_X, MARGEM, CELULA, CELULA}, "<") {
        mudar_mes(ponto, -1)
    }

    if rl.GuiButton({CALENDARIO_X + 6 * CELULA, MARGEM, CELULA, CELULA}, ">") {
        mudar_mes(ponto, 1)
    }

    nomes_dos_meses := NOMES_DOS_MESES
    rl.DrawTextEx(fonte_pequena,
                  fmt.ctprintf("%s %d", nomes_dos_meses[calendario.mes - 1], calendario.ano),
                  {CALENDARIO_X + CELULA + 8, MARGEM + 8},
                  TAMANHO_FONTE_CALENDARIO,
                  ESPACAMENTO_FONTE,
                  rl.BLACK)

    letras := LETRAS_DA_SEMANA
    for letra, coluna in letras {
        rl.DrawTextEx(fonte_pequena,
                      letra,
                      {CALENDARIO_X + f32(coluna) * CELULA + 12, MARGEM + CELULA + 8},
                      TAMANHO_FONTE_CALENDARIO,
                      ESPACAMENTO_FONTE,
                      rl.DARKGRAY)
    }

    primeiro_dia: int
    primeiro_dia = int(time.weekday(time.datetime_to_time(calendario.ano, calendario.mes, 1, 0, 0, 0)))

    for dia in 1..=dias_no_mes(calendario.ano, calendario.mes) {
        posicao: int
        posicao = primeiro_dia + dia - 1

        celula: rl.Rectangle
        celula = rl.Rectangle{CALENDARIO_X + f32(posicao % DIAS_DA_SEMANA) * CELULA,
                              MARGEM + 2 * CELULA + f32(posicao / DIAS_DA_SEMANA) * CELULA,
                              CELULA,
                              CELULA}

        if calendario.dias_com_registro[dia] {
            if rl.GuiButton(celula, fmt.ctprintf("%d", dia)) {
                dia_clicado = dia
            }
        } else {
            cor: rl.Color
            cor = rl.GRAY

            if eh_falta(ponto, Data{calendario.ano, calendario.mes, dia}) {
                cor = rl.RED
            }

            rl.DrawTextEx(fonte_pequena,
                          fmt.ctprintf("%d", dia),
                          {celula.x + 6, celula.y + 8},
                          TAMANHO_FONTE_CALENDARIO,
                          ESPACAMENTO_FONTE,
                          cor)

            if rl.IsMouseButtonPressed(.LEFT) && rl.CheckCollisionPointRec(rl.GetMousePosition(), celula) {
                dia_clicado = dia
            }
        }

        if calendario.abonos[dia] != .Nenhum {
            rl.DrawRectangleLinesEx(celula, 2, COR_DIA_MARCADO)
        }

        if (Data{calendario.ano, calendario.mes, dia}) == ponto.hoje {
            rl.DrawRectangleLinesEx(celula, 2, rl.RED)
        }
    }

    return
}

// O nome do mês já está no topo do calendário; por isso as linhas não repetem
// "no mês" e cabem as três acima dos botões.
desenhar_resumo_do_mes :: proc(ponto: ^Ponto) {

    trabalhadas: int
    trabalhadas = ponto.calendario.trabalhadas_dias_anteriores

    extras: int
    extras = ponto.calendario.extras_dias_anteriores

    saldo: int
    saldo = ponto.calendario.saldo_dias_anteriores

    if ponto.calendario.ano == ponto.hoje.ano && ponto.calendario.mes == ponto.hoje.mes {
        agora: Hora
        agora = get_hora_atual()

        trabalhadas_hoje: int
        trabalhadas_hoje = segundos_trabalhados(ponto.jornada_hoje, agora)

        carga_de_hoje: int
        carga_de_hoje = carga_com_abono(ponto.hoje, ponto.jornada_hoje.abono, ponto.configuracao)

        trabalhadas += trabalhadas_hoje
        extras += horas_extras(trabalhadas_hoje, carga_de_hoje)
        saldo += saldo_de_hoje(ponto.jornada_hoje, agora, carga_de_hoje)
    }

    cor_do_saldo: rl.Color
    cor_do_saldo = rl.DARKGREEN

    if saldo < 0 {
        cor_do_saldo = rl.RED
    }

    y: i32
    y = RESUMO_DO_MES_Y

    rl.DrawTextEx(fonte_pequena,
                  fmt.ctprintf("Horas: %s", hora_texto(hora_de_segundos(trabalhadas))),
                  {CALENDARIO_X, f32(y)},
                  TAMANHO_FONTE_CALENDARIO,
                  ESPACAMENTO_FONTE,
                  rl.BLACK)
    y += ESPACO_LINHA_CALENDARIO

    rl.DrawTextEx(fonte_pequena,
                  fmt.ctprintf("Extras: %s", saldo_texto(extras)),
                  {CALENDARIO_X, f32(y)},
                  TAMANHO_FONTE_CALENDARIO,
                  ESPACAMENTO_FONTE,
                  rl.DARKGREEN)
    y += ESPACO_LINHA_CALENDARIO

    rl.DrawTextEx(fonte_pequena,
                  fmt.ctprintf("Banco: %s", saldo_texto(saldo)),
                  {CALENDARIO_X, f32(y)},
                  TAMANHO_FONTE_CALENDARIO,
                  ESPACAMENTO_FONTE,
                  cor_do_saldo)
}
