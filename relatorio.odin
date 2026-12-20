package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:time"
import rl "vendor:raylib"

BOTAO_RELATORIO :: rl.Rectangle{BOTAO_EDITAR.x - ESPACO_PEQUENO - LARGURA_BOTAO_RELATORIO, MARGEM, LARGURA_BOTAO_RELATORIO, 32}
LARGURA_BOTAO_RELATORIO :: 130
SEGUNDOS_DO_AVISO :: 3

// O Excel em português usa ";" para separar colunas, porque a vírgula é o
// separador decimal; e só lê os acentos de um CSV UTF-8 se ele começar com BOM.
SEPARADOR_CSV :: ";"
BOM_UTF8 :: "\uFEFF"
CABECALHO_CSV :: "Data;Dia;Entrada;Pausas;Saída;Trabalhadas;Carga;Extras;Saldo;Observação\n"

NOMES_DOS_DIAS :: [time.Weekday]string{
    .Sunday    = "Domingo",
    .Monday    = "Segunda",
    .Tuesday   = "Terça",
    .Wednesday = "Quarta",
    .Thursday  = "Quinta",
    .Friday    = "Sexta",
    .Saturday  = "Sábado",
}

Dia_Do_Relatorio :: struct {
    data: Data,
    jornada: Jornada,
    trabalhados, carga, saldo: int,
    eh_hoje: bool,
}

// Os dias com registro e as faltas do mês mostrado no calendário, até hoje.
// Hoje entra com as horas até agora, do mesmo jeito que no resumo da tela.
dias_do_relatorio :: proc(ponto: ^Ponto) -> [dynamic]Dia_Do_Relatorio {

    dias: [dynamic]Dia_Do_Relatorio

    for dia in 1..=dias_no_mes(ponto.calendario.ano, ponto.calendario.mes) {
        item: Dia_Do_Relatorio
        item = Dia_Do_Relatorio{data = Data{ponto.calendario.ano, ponto.calendario.mes, dia}}
        item.carga = carga_do_dia(item.data, ponto.configuracao)
        item.eh_hoje = item.data == ponto.hoje

        if data_como_numero(item.data) > data_como_numero(ponto.hoje) {
            break
        }

        if !os.exists(caminho_do_dia(ponto.pasta, item.data)) {
            if eh_falta(ponto, item.data) {
                item.saldo = -item.carga
                append(&dias, item)
            }
            continue
        }

        if !carregar_jornada(caminho_do_dia(ponto.pasta, item.data), &item.jornada) {
            continue
        }

        item.carga = carga_com_abono(item.data, item.jornada.abono, ponto.configuracao)

        if item.eh_hoje {
            agora: Hora
            agora = get_hora_atual()

            item.trabalhados = segundos_trabalhados(item.jornada, agora)
            item.saldo = saldo_de_hoje(item.jornada, agora, item.carga)
        } else {
            item.trabalhados = segundos_trabalhados(item.jornada, ultima_marcacao(item.jornada))
            item.saldo = item.trabalhados - item.carga
        }

        append(&dias, item)
    }

    return dias
}

liberar_dias_do_relatorio :: proc(dias: ^[dynamic]Dia_Do_Relatorio) {

    for &item in dias {
        limpar_jornada(&item.jornada)
    }

    delete(dias^)
}

pausas_texto :: proc(pausas: []Pausa) -> string {

    texto: strings.Builder
    texto = strings.builder_make(context.temp_allocator)

    nomes := NOMES_DAS_PAUSAS

    for pausa, i in pausas {
        if i > 0 {
            strings.write_string(&texto, ", ")
        }

        fim: string
        fim = "..."

        if pausa.terminada {
            fim = hora_texto(pausa.fim)
        }

        fmt.sbprintf(&texto, "%s %s-%s", nomes[pausa.tipo], hora_texto(pausa.inicio), fim)
    }

    return strings.to_string(texto)
}

observacao_do_dia :: proc(item: Dia_Do_Relatorio) -> string {

    if item.jornada.abono != .Nenhum {
        nomes := NOMES_DOS_ABONOS
        return nomes[item.jornada.abono]
    }

    switch item.jornada.estado {
    case .Nao_Iniciada:
        return "Falta"
    case .Encerrada:
        return ""
    case .Trabalhando, .Em_Pausa:
    }

    if item.eh_hoje {
        return "Em andamento"
    }

    return "Sem saída"
}

escrever_linha_csv :: proc(texto: ^strings.Builder, item: Dia_Do_Relatorio) {

    entrada, saida: string

    if item.jornada.estado != .Nao_Iniciada {
        entrada = hora_texto(item.jornada.entrada)
    }

    if item.jornada.estado == .Encerrada {
        saida = hora_texto(item.jornada.saida)
    }

    nomes := NOMES_DOS_DIAS

    fmt.sbprintf(texto, "%s;%s;%s;%s;%s;%s;%s;%s;%s;%s\n",
                 data_texto(item.data),
                 nomes[dia_da_semana(item.data)],
                 entrada,
                 pausas_texto(item.jornada.pausas[:]),
                 saida,
                 hora_texto(hora_de_segundos(item.trabalhados)),
                 hora_texto(hora_de_segundos(item.carga)),
                 hora_texto(hora_de_segundos(horas_extras(item.trabalhados, item.carga))),
                 saldo_texto(item.saldo),
                 observacao_do_dia(item))
}

gerar_csv :: proc(dias: []Dia_Do_Relatorio) -> string {

    texto: strings.Builder
    texto = strings.builder_make(context.temp_allocator)

    strings.write_string(&texto, BOM_UTF8)
    strings.write_string(&texto, CABECALHO_CSV)

    trabalhados, carga, extras, saldo: int

    for item in dias {
        escrever_linha_csv(&texto, item)

        trabalhados += item.trabalhados
        carga += item.carga
        extras += horas_extras(item.trabalhados, item.carga)
        saldo += item.saldo
    }

    fmt.sbprintf(&texto, "Total;;;;;%s;%s;%s;%s;\n",
                 hora_texto(hora_de_segundos(trabalhados)),
                 hora_texto(hora_de_segundos(carga)),
                 hora_texto(hora_de_segundos(extras)),
                 saldo_texto(saldo))

    return strings.to_string(texto)
}

salvar_relatorio :: proc(ponto: ^Ponto, pasta_destino: string) -> (caminho: string, ok: bool) {

    dias: [dynamic]Dia_Do_Relatorio
    dias = dias_do_relatorio(ponto)
    defer liberar_dias_do_relatorio(&dias)

    caminho = fmt.tprintf("%s/ponto-%04d-%02d.csv", pasta_destino, ponto.calendario.ano, ponto.calendario.mes)

    erro := os.write_entire_file(caminho, transmute([]byte)gerar_csv(dias[:]))
    if erro != nil {
        fmt.eprintln("Erro ao gravar o relatorio", caminho, "-", erro)
        return caminho, false
    }

    return caminho, true
}

exportar_relatorio :: proc(ponto: ^Ponto) {

    ponto.aviso_do_relatorio = "Falhou"
    ponto.aviso_ate = rl.GetTime() + SEGUNDOS_DO_AVISO

    downloads, erro := os.user_downloads_dir(context.temp_allocator)
    if erro != nil {
        fmt.eprintln("Erro ao achar a pasta Downloads -", erro)
        return
    }

    caminho, ok := salvar_relatorio(ponto, downloads)
    if !ok {
        return
    }

    fmt.println("Relatorio salvo em", caminho)
    ponto.aviso_do_relatorio = "Salvo!"
}

desenhar_botao_relatorio :: proc(ponto: ^Ponto) {

    texto: cstring
    texto = "CSV do mês"

    if rl.GetTime() < ponto.aviso_ate {
        texto = ponto.aviso_do_relatorio
    }

    if rl.GuiButton(BOTAO_RELATORIO, texto) {
        exportar_relatorio(ponto)
    }
}
