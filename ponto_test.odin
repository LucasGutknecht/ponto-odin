#+test
package main

import "core:fmt"
import "core:os"
import "core:strings"
import "core:testing"
import "core:time"

HOJE_DE_TESTE :: Data{2026, 12, 19}

criar_pasta_de_teste :: proc(t: ^testing.T) -> string {

    pasta, erro := os.make_directory_temp("", "ponto-teste-*", context.allocator)
    testing.expectf(t, erro == nil, "erro ao criar a pasta temporaria: %v", erro)

    return pasta
}

apagar_pasta_de_teste :: proc(t: ^testing.T, pasta: string) {

    erro := os.remove_all(pasta)
    testing.expectf(t, erro == nil, "erro ao apagar %s: %v", pasta, erro)

    delete(pasta)
}

// O Ponto de teste não é dono da pasta: ela é apagada por apagar_pasta_de_teste.
ponto_de_teste :: proc(pasta: string, dia_visto: Data) -> Ponto {
    return Ponto{
        pasta = pasta,
        hoje = HOJE_DE_TESTE,
        dia_visto = dia_visto,
        calendario = Calendario{ano = 2026, mes = 12},
        configuracao = CONFIGURACAO_PADRAO,
    }
}

liberar_ponto_de_teste :: proc(ponto: ^Ponto) {
    limpar_jornada(&ponto.jornada_hoje)
    limpar_jornada(&ponto.jornada_vista)
    limpar_jornada(&ponto.edicao.copia)
}

// Entrada 08:00, almoço 12:00-13:00, parada 15:00-15:10 e saída 17:00.
jornada_de_exemplo :: proc() -> Jornada {

    jornada: Jornada
    jornada = Jornada{estado = .Encerrada, entrada = Hora{8, 0, 0}, saida = Hora{17, 0, 0}}

    append(&jornada.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}, fim = Hora{13, 0, 0}, terminada = true})
    append(&jornada.pausas, Pausa{tipo = .Parada, inicio = Hora{15, 0, 0}, fim = Hora{15, 10, 0}, terminada = true})

    return jornada
}

// Entrada 08:00 e almoço de uma hora; as horas trabalhadas dependem da saída.
salvar_dia_encerrado :: proc(pasta: string, data: Data, saida: Hora) {

    jornada: Jornada
    jornada = Jornada{estado = .Encerrada, entrada = Hora{8, 0, 0}, saida = saida}
    defer limpar_jornada(&jornada)

    append(&jornada.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}, fim = Hora{13, 0, 0}, terminada = true})

    salvar_jornada(jornada, caminho_do_dia(pasta, data))
}

// Dezembro: 9h15, 7h e 9h30 nos dias passados, mais o dia de hoje; novembro: 10h.
salvar_mes_de_exemplo :: proc(pasta: string) {
    salvar_dia_encerrado(pasta, Data{2026, 12, 10}, Hora{18, 15, 0})
    salvar_dia_encerrado(pasta, Data{2026, 12, 15}, Hora{16, 0, 0})
    salvar_dia_encerrado(pasta, Data{2026, 12, 18}, Hora{18, 30, 0})
    salvar_dia_encerrado(pasta, HOJE_DE_TESTE, Hora{20, 0, 0})
    salvar_dia_encerrado(pasta, Data{2026, 11, 30}, Hora{19, 0, 0})
}

@(test)
salva_e_carrega_a_jornada :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    original := jornada_de_exemplo()
    defer limpar_jornada(&original)

    original.estado = .Em_Pausa
    original.pausas[1].terminada = false

    caminho := caminho_do_dia(pasta, Data{2026, 12, 18})
    salvar_jornada(original, caminho)

    lida: Jornada
    defer limpar_jornada(&lida)

    testing.expect(t, carregar_jornada(caminho, &lida))
    testing.expect_value(t, lida.estado, Estado.Em_Pausa)
    testing.expect_value(t, lida.entrada, original.entrada)
    testing.expect_value(t, len(lida.pausas), 2)
    testing.expect_value(t, lida.pausas[0].tipo, Tipo_Pausa.Almoco)
    testing.expect_value(t, lida.pausas[0].terminada, true)
    testing.expect_value(t, lida.pausas[1].tipo, Tipo_Pausa.Parada)
    testing.expect_value(t, lida.pausas[1].terminada, false)
    testing.expect(t, !os.exists(fmt.tprintf("%s.tmp", caminho)))
}

@(test)
calendario_sabe_os_dias_do_mes :: proc(t: ^testing.T) {

    testing.expect_value(t, dias_no_mes(2026, 2), 28)
    testing.expect_value(t, dias_no_mes(2028, 2), 29)
    testing.expect_value(t, dias_no_mes(2026, 12), 31)

    // 1º de dezembro de 2026 cai numa terça.
    testing.expect_value(t, time.weekday(time.datetime_to_time(2026, 12, 1, 0, 0, 0)), time.Weekday.Tuesday)
}

@(test)
muda_de_mes_virando_o_ano :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)

    mudar_mes(&ponto, 1)
    testing.expect_value(t, ponto.calendario.mes, 1)
    testing.expect_value(t, ponto.calendario.ano, 2027)

    mudar_mes(&ponto, -1)
    mudar_mes(&ponto, -1)
    testing.expect_value(t, ponto.calendario.mes, 11)
    testing.expect_value(t, ponto.calendario.ano, 2026)
}

@(test)
marca_os_dias_com_arquivo :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_mes_de_exemplo(pasta)

    calendario := Calendario{ano = 2026, mes = 12}
    marcar_dias_com_registro(&calendario, pasta)

    testing.expect_value(t, calendario.dias_com_registro[18], true)
    testing.expect_value(t, calendario.dias_com_registro[17], false)
}

@(test)
conta_as_horas_trabalhadas :: proc(t: ^testing.T) {

    jornada: Jornada
    defer limpar_jornada(&jornada)

    jornada.estado = .Trabalhando
    jornada.entrada = Hora{8, 0, 0}
    testing.expect_value(t, segundos_trabalhados(jornada, Hora{10, 30, 0}), 2 * SEGUNDOS_POR_HORA + 30 * SEGUNDOS_POR_MINUTO)

    append(&jornada.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}, fim = Hora{13, 0, 0}, terminada = true})
    testing.expect_value(t, segundos_trabalhados(jornada, Hora{17, 0, 0}), 8 * SEGUNDOS_POR_HORA)

    // Pausa aberta conta até agora.
    append(&jornada.pausas, Pausa{tipo = .Parada, inicio = Hora{15, 0, 0}})
    jornada.estado = .Em_Pausa
    testing.expect_value(t, segundos_trabalhados(jornada, Hora{15, 20, 0}), 6 * SEGUNDOS_POR_HORA)

    // Num dia passado sem saída, conta até a última batida.
    testing.expect_value(t, segundos_trabalhados(jornada, ultima_marcacao(jornada)), 6 * SEGUNDOS_POR_HORA)

    // Encerrada, o "agora" não importa.
    jornada.pausas[1].fim = Hora{15, 20, 0}
    jornada.pausas[1].terminada = true
    jornada.estado = .Encerrada
    jornada.saida = Hora{17, 30, 0}
    testing.expect_value(t, segundos_trabalhados(jornada, Hora{23, 0, 0}), 8 * SEGUNDOS_POR_HORA + 10 * SEGUNDOS_POR_MINUTO)
}

@(test)
reabre_a_jornada :: proc(t: ^testing.T) {

    jornada := jornada_de_exemplo()
    defer limpar_jornada(&jornada)

    reabrir_jornada(&jornada)

    testing.expect_value(t, jornada.estado, Estado.Trabalhando)
    testing.expect_value(t, jornada.saida, Hora{})
    testing.expect_value(t, len(jornada.pausas), 2)

    // O tempo depois da saída apagada volta a contar.
    testing.expect_value(t, segundos_trabalhados(jornada, Hora{17, 10, 0}), 8 * SEGUNDOS_POR_HORA)
}

@(test)
soma_as_horas_do_mes :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_mes_de_exemplo(pasta)

    // Sem primeiro dia definido não há faltas; aqui só contam os dias salvos.
    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    marcar_dias_com_registro(&ponto.calendario, pasta)
    somar_horas_do_mes(&ponto)

    // Hoje fica de fora: é somado ao vivo na tela.
    testing.expect_value(t, ponto.calendario.trabalhadas_dias_anteriores, 25 * SEGUNDOS_POR_HORA + 45 * SEGUNDOS_POR_MINUTO)
    testing.expect_value(t, ponto.calendario.extras_dias_anteriores, 2 * SEGUNDOS_POR_HORA + 45 * SEGUNDOS_POR_MINUTO)
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, 1 * SEGUNDOS_POR_HORA + 45 * SEGUNDOS_POR_MINUTO)

    ponto.calendario = Calendario{ano = 2026, mes = 11}
    marcar_dias_com_registro(&ponto.calendario, pasta)
    somar_horas_do_mes(&ponto)

    testing.expect_value(t, ponto.calendario.extras_dias_anteriores, 2 * SEGUNDOS_POR_HORA)
}

@(test)
carga_depende_do_dia_da_semana_e_dos_feriados :: proc(t: ^testing.T) {
    testing.expect_value(t, carga_do_dia(Data{2026, 12, 21}, CONFIGURACAO_PADRAO), 8 * SEGUNDOS_POR_HORA)  // segunda
    testing.expect_value(t, carga_do_dia(Data{2026, 12, 19}, CONFIGURACAO_PADRAO), 0)                      // sábado
    testing.expect_value(t, carga_do_dia(Data{2026, 12, 20}, CONFIGURACAO_PADRAO), 0)                      // domingo
    testing.expect_value(t, carga_do_dia(Data{2026, 12, 25}, CONFIGURACAO_PADRAO), 0)                      // Natal, sexta
    testing.expect_value(t, carga_do_dia(Data{2027, 4, 21}, CONFIGURACAO_PADRAO), 0)                       // Tiradentes, quarta
}

@(test)
dia_util_sem_registro_conta_como_falta :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_encerrado(pasta, Data{2026, 12, 15}, Hora{16, 0, 0})  // terça, 7h
    salvar_dia_encerrado(pasta, Data{2026, 12, 17}, Hora{17, 0, 0})  // quinta, 8h

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    ponto.primeiro_dia = Data{2026, 12, 14}
    marcar_dias_com_registro(&ponto.calendario, pasta)
    somar_horas_do_mes(&ponto)

    // Faltas: segunda 14, quarta 16 e sexta 18 (3 x -8h), mais -1h da terça.
    // Antes do dia 14 nada conta, e o sábado 19 (hoje) também não.
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, -25 * SEGUNDOS_POR_HORA)

    testing.expect(t, eh_falta(&ponto, Data{2026, 12, 16}))
    testing.expect(t, !eh_falta(&ponto, Data{2026, 12, 11}))  // antes do primeiro dia
    testing.expect(t, !eh_falta(&ponto, Data{2026, 12, 13}))  // domingo
    testing.expect(t, !eh_falta(&ponto, Data{2026, 12, 21}))  // futuro
}

@(test)
trabalho_na_folga_e_todo_extra :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_encerrado(pasta, Data{2026, 12, 12}, Hora{13, 0, 0})  // sábado, 4h

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    marcar_dias_com_registro(&ponto.calendario, pasta)
    somar_horas_do_mes(&ponto)

    testing.expect_value(t, ponto.calendario.extras_dias_anteriores, 4 * SEGUNDOS_POR_HORA)
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, 4 * SEGUNDOS_POR_HORA)
}

@(test)
acha_o_primeiro_dia_registrado :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    testing.expect_value(t, primeiro_dia_registrado(pasta), Data{})

    salvar_dia_encerrado(pasta, Data{2026, 12, 10}, Hora{17, 0, 0})
    salvar_dia_encerrado(pasta, Data{2026, 11, 30}, Hora{17, 0, 0})

    // Arquivos que não são de um dia são ignorados.
    testing.expect_value(t, os.write_entire_file(fmt.tprintf("%s/notas.txt", pasta), []byte{}), nil)
    testing.expect_value(t, os.write_entire_file(fmt.tprintf("%s/2026-01-01.json.tmp", pasta), []byte{}), nil)

    testing.expect_value(t, primeiro_dia_registrado(pasta), Data{2026, 11, 30})
}

@(test)
saldo_de_hoje_so_cobra_o_que_falta_no_fim_do_dia :: proc(t: ^testing.T) {

    jornada: Jornada
    defer limpar_jornada(&jornada)

    jornada.estado = .Trabalhando
    jornada.entrada = Hora{8, 0, 0}

    oito_horas :: 8 * SEGUNDOS_POR_HORA

    testing.expect_value(t, saldo_de_hoje(jornada, Hora{11, 0, 0}, oito_horas), 0)
    testing.expect_value(t, saldo_de_hoje(jornada, Hora{17, 0, 0}, oito_horas), SEGUNDOS_POR_HORA)

    // Na folga, as horas feitas já são todas extra.
    testing.expect_value(t, saldo_de_hoje(jornada, Hora{10, 0, 0}, 0), 2 * SEGUNDOS_POR_HORA)

    jornada.estado = .Encerrada
    jornada.saida = Hora{15, 0, 0}
    testing.expect_value(t, saldo_de_hoje(jornada, Hora{23, 0, 0}, oito_horas), -SEGUNDOS_POR_HORA)
}

@(test)
formata_horas_e_saldos :: proc(t: ^testing.T) {
    testing.expect_value(t, hora_de_segundos(4 * SEGUNDOS_POR_HORA + 47 * SEGUNDOS_POR_MINUTO + 15), Hora{4, 47, 15})
    testing.expect_value(t, em_segundos(Hora{4, 47, 15}), 4 * SEGUNDOS_POR_HORA + 47 * SEGUNDOS_POR_MINUTO + 15)
    testing.expect_value(t, hora_texto(hora_de_segundos(125 * SEGUNDOS_POR_HORA)), "125:00:00")
    testing.expect_value(t, saldo_texto(-(SEGUNDOS_POR_HORA + 30 * SEGUNDOS_POR_MINUTO)), "-01:30:00")
    testing.expect_value(t, saldo_texto(45 * SEGUNDOS_POR_MINUTO), "+00:45:00")
}

@(test)
confere_a_ordem_dos_horarios :: proc(t: ^testing.T) {

    jornada := jornada_de_exemplo()
    defer limpar_jornada(&jornada)

    marcas := marcacoes(&jornada)
    testing.expect_value(t, len(marcas), 6)
    testing.expect_value(t, marcas[0]^, Hora{8, 0, 0})
    testing.expect_value(t, marcas[2]^, Hora{13, 0, 0})
    testing.expect_value(t, marcas[5]^, Hora{17, 0, 0})
    testing.expect(t, horarios_em_ordem(&jornada, ULTIMO_HORARIO_DO_DIA))

    // Almoço terminando antes de começar.
    marcas[2]^ = Hora{11, 0, 0}
    testing.expect(t, !horarios_em_ordem(&jornada, ULTIMO_HORARIO_DO_DIA))
    marcas[2]^ = Hora{13, 0, 0}

    // Hoje, a saída não pode passar de agora.
    testing.expect(t, !horarios_em_ordem(&jornada, Hora{16, 0, 0}))

    // Pausa em andamento tem só a marca de início.
    jornada.pausas[1].terminada = false
    jornada.estado = .Em_Pausa
    testing.expect_value(t, len(marcacoes(&jornada)), 4)
}

@(test)
cancelar_a_edicao_restaura_tudo :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, Data{2026, 12, 18})
    defer liberar_ponto_de_teste(&ponto)

    ponto.jornada_vista = jornada_de_exemplo()

    iniciar_edicao(&ponto)
    testing.expect_value(t, ponto.edicao.indice, 5)

    ponto.jornada_vista.pausas[0].inicio = Hora{12, 30, 0}
    ponto.jornada_vista.saida = Hora{18, 0, 0}
    cancelar_edicao(&ponto)

    testing.expect_value(t, ponto.jornada_vista.pausas[0].inicio, Hora{12, 0, 0})
    testing.expect_value(t, ponto.jornada_vista.saida, Hora{17, 0, 0})
    testing.expect_value(t, ponto.edicao.ativa, false)
}

@(test)
confirmar_a_edicao_salva_e_recalcula :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    dia := Data{2026, 12, 18}
    ponto := ponto_de_teste(pasta, dia)
    defer liberar_ponto_de_teste(&ponto)

    ponto.jornada_vista = jornada_de_exemplo()

    iniciar_edicao(&ponto)
    ponto.jornada_vista.saida = Hora{18, 0, 0}
    confirmar_edicao(&ponto)

    lida: Jornada
    defer limpar_jornada(&lida)

    testing.expect(t, carregar_jornada(caminho_do_dia(pasta, dia), &lida))
    testing.expect_value(t, lida.saida, Hora{18, 0, 0})
    testing.expect_value(t, ponto.calendario.dias_com_registro[18], true)

    // 08:00-18:00 menos 1h10 de pausas.
    testing.expect_value(t, ponto.calendario.trabalhadas_dias_anteriores, 8 * SEGUNDOS_POR_HORA + 50 * SEGUNDOS_POR_MINUTO)
}

@(test)
registra_a_saida_esquecida :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    dia := Data{2026, 12, 17}
    ponto := ponto_de_teste(pasta, dia)
    defer liberar_ponto_de_teste(&ponto)

    ponto.jornada_vista = Jornada{estado = .Trabalhando, entrada = Hora{8, 0, 0}}
    append(&ponto.jornada_vista.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}, fim = Hora{13, 0, 0}, terminada = true})

    registrar_saida(&ponto)
    testing.expect_value(t, ponto.jornada_vista.estado, Estado.Encerrada)
    testing.expect_value(t, ponto.jornada_vista.saida, Hora{13, 0, 0})
    testing.expect_value(t, ponto.edicao.indice, 3)
    testing.expect(t, horarios_em_ordem(&ponto.jornada_vista, ULTIMO_HORARIO_DO_DIA))

    cancelar_edicao(&ponto)
    testing.expect_value(t, ponto.jornada_vista.estado, Estado.Trabalhando)

    registrar_saida(&ponto)
    marcacoes(&ponto.jornada_vista)[ponto.edicao.indice]^ = Hora{17, 0, 0}
    confirmar_edicao(&ponto)

    lida: Jornada
    defer limpar_jornada(&lida)

    testing.expect(t, carregar_jornada(caminho_do_dia(pasta, dia), &lida))
    testing.expect_value(t, lida.estado, Estado.Encerrada)
    testing.expect_value(t, lida.saida, Hora{17, 0, 0})
}

@(test)
vira_o_dia_sem_inventar_a_saida :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    defer liberar_ponto_de_teste(&ponto)

    // Esqueceu o app aberto trabalhando: o arquivo de hoje já está salvo.
    ponto.jornada_hoje = Jornada{estado = .Trabalhando, entrada = Hora{8, 0, 0}}
    append(&ponto.jornada_hoje.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}, fim = Hora{13, 0, 0}, terminada = true})
    salvar_jornada(ponto.jornada_hoje, caminho_do_dia(pasta, HOJE_DE_TESTE))

    amanha := Data{2026, 12, 20}
    virar_o_dia(&ponto, amanha)

    testing.expect_value(t, ponto.hoje, amanha)
    testing.expect_value(t, ponto.dia_visto, amanha)
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Nao_Iniciada)
    testing.expect_value(t, len(ponto.jornada_hoje.pausas), 0)

    ontem: Jornada
    defer limpar_jornada(&ontem)

    testing.expect(t, carregar_jornada(caminho_do_dia(pasta, HOJE_DE_TESTE), &ontem))
    testing.expect_value(t, ontem.estado, Estado.Trabalhando)

    // Ontem passa a contar no mês até a última batida (13:00): 4h.
    testing.expect_value(t, ponto.calendario.dias_com_registro[19], true)
    testing.expect_value(t, ponto.calendario.trabalhadas_dias_anteriores, 4 * SEGUNDOS_POR_HORA)
}

@(test)
vira_o_mes_e_o_ano :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, Data{2026, 12, 31})
    defer liberar_ponto_de_teste(&ponto)

    ponto.hoje = Data{2026, 12, 31}
    virar_o_dia(&ponto, Data{2027, 1, 1})

    testing.expect_value(t, ponto.calendario.ano, 2027)
    testing.expect_value(t, ponto.calendario.mes, 1)
    testing.expect_value(t, ponto.dia_visto, Data{2027, 1, 1})
}

@(test)
virar_o_dia_mantem_o_dia_passado_aberto :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    dia_passado := Data{2026, 12, 15}
    ponto := ponto_de_teste(pasta, dia_passado)
    defer liberar_ponto_de_teste(&ponto)

    ponto.jornada_vista = jornada_de_exemplo()
    ponto.calendario = Calendario{ano = 2026, mes = 11}

    virar_o_dia(&ponto, Data{2026, 12, 20})

    testing.expect_value(t, ponto.dia_visto, dia_passado)
    testing.expect_value(t, ponto.jornada_vista.saida, Hora{17, 0, 0})
    testing.expect_value(t, ponto.calendario.mes, 11)
}

@(test)
registra_a_saida_com_pausa_aberta :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, Data{2026, 12, 16})
    defer liberar_ponto_de_teste(&ponto)

    ponto.jornada_vista = Jornada{estado = .Em_Pausa, entrada = Hora{8, 0, 0}}
    append(&ponto.jornada_vista.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}})

    registrar_saida(&ponto)
    testing.expect_value(t, ponto.jornada_vista.pausas[0].terminada, true)
    testing.expect_value(t, ponto.jornada_vista.pausas[0].fim, Hora{12, 0, 0})
    testing.expect_value(t, ponto.edicao.indice, 2)
    testing.expect_value(t, len(marcacoes(&ponto.jornada_vista)), 4)

    cancelar_edicao(&ponto)
    testing.expect_value(t, ponto.jornada_vista.estado, Estado.Em_Pausa)
    testing.expect_value(t, ponto.jornada_vista.pausas[0].terminada, false)
}

@(test)
gera_o_csv_do_mes :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_encerrado(pasta, Data{2026, 12, 12}, Hora{13, 0, 0})  // sábado: dia com registro sempre entra
    salvar_dia_encerrado(pasta, Data{2026, 12, 15}, Hora{16, 0, 0})  // terça, 7h
    salvar_dia_encerrado(pasta, Data{2026, 12, 18}, Hora{18, 30, 0}) // sexta, 9h30

    // Quarta 16 ficou sem saída: conta até a última batida (13:00), 4h.
    sem_saida := Jornada{estado = .Trabalhando, entrada = Hora{8, 0, 0}}
    defer limpar_jornada(&sem_saida)
    append(&sem_saida.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}, fim = Hora{13, 0, 0}, terminada = true})
    salvar_jornada(sem_saida, caminho_do_dia(pasta, Data{2026, 12, 16}))

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    ponto.primeiro_dia = Data{2026, 12, 14}

    dias := dias_do_relatorio(&ponto)
    defer liberar_dias_do_relatorio(&dias)

    esperado :=
        BOM_UTF8 + CABECALHO_CSV +
        "12/12/2026;Sábado;08:00:00;Almoço 12:00:00-13:00:00;13:00:00;04:00:00;00:00:00;04:00:00;+04:00:00;\n" +
        "14/12/2026;Segunda;;;;00:00:00;08:00:00;00:00:00;-08:00:00;Falta\n" +
        "15/12/2026;Terça;08:00:00;Almoço 12:00:00-13:00:00;16:00:00;07:00:00;08:00:00;00:00:00;-01:00:00;\n" +
        "16/12/2026;Quarta;08:00:00;Almoço 12:00:00-13:00:00;;04:00:00;08:00:00;00:00:00;-04:00:00;Sem saída\n" +
        "17/12/2026;Quinta;;;;00:00:00;08:00:00;00:00:00;-08:00:00;Falta\n" +
        "18/12/2026;Sexta;08:00:00;Almoço 12:00:00-13:00:00;18:30:00;09:30:00;08:00:00;01:30:00;+01:30:00;\n" +
        "Total;;;;;24:30:00;40:00:00;05:30:00;-15:30:00;\n"

    testing.expect_value(t, gerar_csv(dias[:]), esperado)
}

@(test)
salva_o_relatorio_na_pasta_escolhida :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_encerrado(pasta, Data{2026, 12, 18}, Hora{17, 0, 0})

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)

    caminho, ok := salvar_relatorio(&ponto, pasta)
    testing.expect(t, ok)
    testing.expect_value(t, caminho, fmt.tprintf("%s/ponto-2026-12.csv", pasta))

    conteudo, erro := os.read_entire_file(caminho, context.temp_allocator)
    testing.expect_value(t, erro, nil)
    testing.expect(t, strings.has_prefix(string(conteudo), BOM_UTF8 + "Data;Dia;"))
    testing.expect(t, strings.contains(string(conteudo), "18/12/2026;Sexta;08:00:00"))
}

regras_de_teste :: proc(carga: int) -> Regras_Dos_Lembretes {
    return Regras_Dos_Lembretes{
        ligados = {.Almoco_Longo, .Jornada_Completa},
        carga = carga,
        limite_almoco = SEGUNDOS_POR_HORA,
    }
}

@(test)
lembra_do_almoco_longo :: proc(t: ^testing.T) {

    jornada := Jornada{estado = .Em_Pausa, entrada = Hora{8, 0, 0}}
    defer limpar_jornada(&jornada)
    append(&jornada.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}})

    oito_horas :: 8 * SEGUNDOS_POR_HORA

    testing.expect_value(t, lembretes_de_agora(jornada, Hora{12, 59, 59}, regras_de_teste(oito_horas)), bit_set[Lembrete]{})
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{13, 0, 0}, regras_de_teste(oito_horas)), bit_set[Lembrete]{.Almoco_Longo})

    // Parada longa não é almoço.
    jornada.pausas[0].tipo = .Parada
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{14, 0, 0}, regras_de_teste(oito_horas)), bit_set[Lembrete]{})

    // Almoço que já acabou também não lembra mais.
    jornada.pausas[0] = Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}, fim = Hora{13, 30, 0}, terminada = true}
    jornada.estado = .Trabalhando
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{14, 0, 0}, regras_de_teste(oito_horas)), bit_set[Lembrete]{})
}

@(test)
lembra_quando_completa_as_horas :: proc(t: ^testing.T) {

    jornada := Jornada{estado = .Trabalhando, entrada = Hora{8, 0, 0}}
    defer limpar_jornada(&jornada)

    oito_horas :: 8 * SEGUNDOS_POR_HORA

    testing.expect_value(t, lembretes_de_agora(jornada, Hora{15, 59, 59}, regras_de_teste(oito_horas)), bit_set[Lembrete]{})
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{16, 0, 0}, regras_de_teste(oito_horas)), bit_set[Lembrete]{.Jornada_Completa})

    // Na folga não há horas a completar.
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{16, 0, 0}, regras_de_teste(0)), bit_set[Lembrete]{})

    // Uma parada depois das 8h não tira o lembrete, senão ele avisaria de novo
    // na volta.
    append(&jornada.pausas, Pausa{tipo = .Parada, inicio = Hora{16, 30, 0}})
    jornada.estado = .Em_Pausa
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{16, 40, 0}, regras_de_teste(oito_horas)), bit_set[Lembrete]{.Jornada_Completa})

    jornada.pausas[0] = Pausa{tipo = .Parada, inicio = Hora{16, 30, 0}, fim = Hora{16, 40, 0}, terminada = true}
    jornada.estado = .Encerrada
    jornada.saida = Hora{17, 0, 0}
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{17, 0, 0}, regras_de_teste(oito_horas)), bit_set[Lembrete]{})
}

salvar_dia_marcado :: proc(pasta: string, data: Data, abono: Abono) {
    salvar_jornada(Jornada{abono = abono}, caminho_do_dia(pasta, data))
}

@(test)
abono_muda_a_carga_do_dia :: proc(t: ^testing.T) {
    segunda :: Data{2026, 12, 14}

    testing.expect_value(t, carga_com_abono(segunda, .Nenhum, CONFIGURACAO_PADRAO), 8 * SEGUNDOS_POR_HORA)
    testing.expect_value(t, carga_com_abono(segunda, .Ferias, CONFIGURACAO_PADRAO), 0)
    testing.expect_value(t, carga_com_abono(segunda, .Atestado, CONFIGURACAO_PADRAO), 0)
    testing.expect_value(t, carga_com_abono(segunda, .Folga_Compensada, CONFIGURACAO_PADRAO), 8 * SEGUNDOS_POR_HORA)
}

@(test)
dias_marcados_nao_sao_falta :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_marcado(pasta, Data{2026, 12, 14}, .Ferias)
    salvar_dia_marcado(pasta, Data{2026, 12, 15}, .Atestado)
    salvar_dia_marcado(pasta, Data{2026, 12, 16}, .Folga_Compensada)
    salvar_dia_encerrado(pasta, Data{2026, 12, 17}, Hora{17, 0, 0})  // 8h
    salvar_dia_marcado(pasta, Data{2026, 12, 22}, .Folga_Compensada) // futuro

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    ponto.primeiro_dia = Data{2026, 12, 14}
    marcar_dias_com_registro(&ponto.calendario, pasta)
    somar_horas_do_mes(&ponto)

    // Férias e atestado: 0. Folga compensada: -8h. Quinta: 0. Sexta 18 sem
    // registro: falta, -8h. A folga do dia 22 ainda não chegou.
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, -16 * SEGUNDOS_POR_HORA)
    testing.expect_value(t, ponto.calendario.extras_dias_anteriores, 0)

    testing.expect_value(t, ponto.calendario.abonos[14], Abono.Ferias)
    testing.expect_value(t, ponto.calendario.abonos[22], Abono.Folga_Compensada)
    testing.expect_value(t, ponto.calendario.abonos[17], Abono.Nenhum)
}

@(test)
marca_e_desmarca_um_dia :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, Data{2026, 12, 16})
    defer liberar_ponto_de_teste(&ponto)
    ponto.primeiro_dia = Data{2026, 12, 14}

    marcar_abono(&ponto, .Atestado)

    jornada: Jornada
    defer limpar_jornada(&jornada)
    testing.expect(t, carregar_jornada(caminho_do_dia(pasta, Data{2026, 12, 16}), &jornada))
    testing.expect_value(t, jornada.abono, Abono.Atestado)
    // Faltas nos dias úteis 14, 15, 17 e 18; o 16 tem atestado.
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, -4 * 8 * SEGUNDOS_POR_HORA)

    // Sem marcação, o arquivo some e o dia volta a ser falta.
    marcar_abono(&ponto, .Nenhum)
    testing.expect(t, !os.exists(caminho_do_dia(pasta, Data{2026, 12, 16})))
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, -5 * 8 * SEGUNDOS_POR_HORA)
}

@(test)
so_marca_a_partir_do_primeiro_dia :: proc(t: ^testing.T) {

    ponto := ponto_de_teste("", HOJE_DE_TESTE)

    // Sem nenhum dia salvo, vale a partir de hoje.
    testing.expect(t, !pode_marcar(&ponto, Data{2026, 12, 18}))
    testing.expect(t, pode_marcar(&ponto, HOJE_DE_TESTE))
    testing.expect(t, pode_marcar(&ponto, Data{2027, 1, 4}))

    ponto.primeiro_dia = Data{2026, 12, 10}
    testing.expect(t, !pode_marcar(&ponto, Data{2026, 12, 9}))
    testing.expect(t, pode_marcar(&ponto, Data{2026, 12, 10}))
}

@(test)
relatorio_mostra_a_marcacao :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_marcado(pasta, Data{2026, 12, 14}, .Ferias)
    salvar_dia_marcado(pasta, Data{2026, 12, 15}, .Folga_Compensada)

    ponto := ponto_de_teste(pasta, Data{2026, 12, 16})

    dias := dias_do_relatorio(&ponto)
    defer liberar_dias_do_relatorio(&dias)

    esperado :=
        BOM_UTF8 + CABECALHO_CSV +
        "14/12/2026;Segunda;;;;00:00:00;00:00:00;00:00:00;+00:00:00;Férias\n" +
        "15/12/2026;Terça;;;;00:00:00;08:00:00;00:00:00;-08:00:00;Folga compensada\n" +
        "Total;;;;;00:00:00;08:00:00;00:00:00;-08:00:00;\n"

    testing.expect_value(t, gerar_csv(dias[:]), esperado)
}

@(test)
arquivo_antigo_sem_abono_abre_sem_marcacao :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    caminho := caminho_do_dia(pasta, Data{2026, 12, 14})
    antigo := `{"estado": "Encerrada", "entrada": {"hora": 8, "minuto": 0, "segundo": 0}, "saida": {"hora": 17, "minuto": 0, "segundo": 0}, "pausas": []}`
    testing.expect_value(t, os.write_entire_file(caminho, transmute([]byte)antigo), nil)

    jornada: Jornada
    defer limpar_jornada(&jornada)
    testing.expect(t, carregar_jornada(caminho, &jornada))
    testing.expect_value(t, jornada.abono, Abono.Nenhum)
    testing.expect_value(t, jornada.saida, Hora{17, 0, 0})
}

@(test)
virada_carrega_o_dia_ja_marcado :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_marcado(pasta, Data{2026, 12, 21}, .Ferias)

    ponto := ponto_de_teste(pasta, Data{2026, 12, 20})
    defer liberar_ponto_de_teste(&ponto)
    ponto.hoje = Data{2026, 12, 20}

    virar_o_dia(&ponto, Data{2026, 12, 21})
    testing.expect_value(t, ponto.jornada_hoje.abono, Abono.Ferias)
}

@(test)
calcula_a_pascoa :: proc(t: ^testing.T) {
    testing.expect_value(t, pascoa(2000), Data{2000, 4, 23})
    testing.expect_value(t, pascoa(2019), Data{2019, 4, 21})
    testing.expect_value(t, pascoa(2024), Data{2024, 3, 31})
    testing.expect_value(t, pascoa(2025), Data{2025, 4, 20})
    testing.expect_value(t, pascoa(2026), Data{2026, 4, 5})
    testing.expect_value(t, pascoa(2027), Data{2027, 3, 28})
}

@(test)
feriados_moveis_podem_ser_desligados :: proc(t: ^testing.T) {

    ligados := CONFIGURACAO_PADRAO
    desligados := CONFIGURACAO_PADRAO
    desligados.feriados_moveis = false

    // 2026: Carnaval 16 e 17/02, Sexta-feira Santa 03/04, Corpus Christi 04/06.
    for d in ([]Data{{2026, 2, 16}, {2026, 2, 17}, {2026, 4, 3}, {2026, 6, 4}}) {
        testing.expect_value(t, carga_do_dia(d, ligados), 0)
        testing.expect_value(t, carga_do_dia(d, desligados), 8 * SEGUNDOS_POR_HORA)
    }

    // Quarta de Cinzas e o dia seguinte ao Corpus Christi são dias normais.
    testing.expect_value(t, carga_do_dia(Data{2026, 2, 18}, ligados), 8 * SEGUNDOS_POR_HORA)
    testing.expect_value(t, carga_do_dia(Data{2026, 6, 5}, ligados), 8 * SEGUNDOS_POR_HORA)
}

@(test)
carga_vem_da_configuracao :: proc(t: ^testing.T) {

    config := CONFIGURACAO_PADRAO
    config.carga_em_minutos[int(time.Weekday.Friday)] = 6 * MINUTOS_POR_HORA
    config.carga_em_minutos[int(time.Weekday.Saturday)] = 4 * MINUTOS_POR_HORA + 30

    testing.expect_value(t, carga_do_dia(Data{2026, 12, 18}, config), 6 * SEGUNDOS_POR_HORA)              // sexta
    testing.expect_value(t, carga_do_dia(Data{2026, 12, 19}, config), 4 * SEGUNDOS_POR_HORA + 30 * 60)    // sábado
    testing.expect_value(t, carga_do_dia(Data{2026, 12, 21}, config), 8 * SEGUNDOS_POR_HORA)              // segunda
}

@(test)
carrega_e_salva_a_configuracao :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    // Sem arquivo, vale o padrão.
    config, ok := carregar_configuracao(pasta)
    testing.expect(t, ok)
    testing.expect_value(t, config, CONFIGURACAO_PADRAO)

    config.feriados_moveis = false
    config.limite_almoco_em_minutos = 90
    config.carga_em_minutos[int(time.Weekday.Friday)] = 6 * MINUTOS_POR_HORA
    salvar_configuracao(config, pasta)

    lida, lida_ok := carregar_configuracao(pasta)
    testing.expect(t, lida_ok)
    testing.expect_value(t, lida, config)

    // Arquivo com só parte dos campos: o resto fica com o padrão.
    parcial := `{"limite_almoco_em_minutos": 45}`
    testing.expect_value(t, os.write_entire_file(caminho_da_configuracao(pasta), transmute([]byte)parcial), nil)

    lida, lida_ok = carregar_configuracao(pasta)
    testing.expect(t, lida_ok)
    testing.expect_value(t, lida.limite_almoco_em_minutos, 45)
    testing.expect_value(t, lida.carga_em_minutos, CONFIGURACAO_PADRAO.carga_em_minutos)
    testing.expect(t, lida.feriados_moveis)

    // Valor impossível não é aceito.
    invalida := `{"limite_almoco_em_minutos": -5}`
    testing.expect_value(t, os.write_entire_file(caminho_da_configuracao(pasta), transmute([]byte)invalida), nil)

    _, lida_ok = carregar_configuracao(pasta)
    testing.expect(t, !lida_ok)
}

@(test)
liga_e_desliga_abrir_ao_iniciar :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    // A pasta LaunchAgents pode ainda não existir.
    caminho := fmt.tprintf("%s/Library/LaunchAgents/%s.plist", pasta, IDENTIFICADOR_DO_APP)

    ligar_abrir_ao_iniciar(caminho)

    conteudo, erro := os.read_entire_file(caminho, context.temp_allocator)
    testing.expect_value(t, erro, nil)
    testing.expect(t, strings.contains(string(conteudo), "<string>/Applications/Ponto.app</string>"))
    testing.expect(t, strings.contains(string(conteudo), "<key>RunAtLoad</key>"))

    desligar_abrir_ao_iniciar(caminho)
    testing.expect(t, !os.exists(caminho))

    // Desligar de novo, sem o arquivo, não é erro.
    desligar_abrir_ao_iniciar(caminho)
}

@(test)
lembretes_seguem_a_configuracao :: proc(t: ^testing.T) {

    jornada := Jornada{estado = .Em_Pausa, entrada = Hora{8, 0, 0}}
    defer limpar_jornada(&jornada)
    append(&jornada.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}})

    regras := regras_de_teste(8 * SEGUNDOS_POR_HORA)
    regras.limite_almoco = 90 * SEGUNDOS_POR_MINUTO

    testing.expect_value(t, lembretes_de_agora(jornada, Hora{13, 29, 0}, regras), bit_set[Lembrete]{})
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{13, 30, 0}, regras), bit_set[Lembrete]{.Almoco_Longo})

    regras.ligados = {.Jornada_Completa}
    testing.expect_value(t, lembretes_de_agora(jornada, Hora{13, 30, 0}, regras), bit_set[Lembrete]{})

    config := CONFIGURACAO_PADRAO
    config.limite_almoco_em_minutos = 90
    testing.expect_value(t, texto_do_lembrete(.Almoco_Longo, config), "O almoço já passou de 90 minutos.")

    // As regras de hoje saem da configuração.
    ponto := ponto_de_teste("", HOJE_DE_TESTE)
    ponto.configuracao.lembrar_horas_completas = false
    testing.expect_value(t, regras_de_hoje(&ponto).ligados, bit_set[Lembrete]{.Almoco_Longo})
}

@(test)
salvar_a_configuracao_refaz_o_mes :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    salvar_dia_encerrado(pasta, Data{2026, 12, 18}, Hora{16, 0, 0})  // sexta, 7h

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    ponto.agente_de_login = fmt.tprintf("%s/agente.plist", pasta)
    marcar_dias_com_registro(&ponto.calendario, pasta)
    somar_horas_do_mes(&ponto)
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, -SEGUNDOS_POR_HORA)

    // Sexta passa a ter 6h: as mesmas 7h viram +1h.
    abrir_configuracao(&ponto)
    ponto.tela_de_configuracao.copia.carga_em_minutos[int(time.Weekday.Friday)] = 6 * MINUTOS_POR_HORA
    salvar_tela_de_configuracao(&ponto)

    testing.expect(t, !ponto.tela_de_configuracao.aberta)
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, SEGUNDOS_POR_HORA)

    lida, ok := carregar_configuracao(pasta)
    testing.expect(t, ok)
    testing.expect_value(t, lida.carga_em_minutos[int(time.Weekday.Friday)], 6 * MINUTOS_POR_HORA)

    // Abrir ao iniciar ficou desligado: nenhum agente gravado.
    testing.expect(t, !os.exists(ponto.agente_de_login))
}

@(test)
zera_o_dia_de_hoje :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    defer liberar_ponto_de_teste(&ponto)

    ponto.jornada_hoje = Jornada{estado = .Em_Pausa, entrada = Hora{8, 0, 0}}
    append(&ponto.jornada_hoje.pausas, Pausa{tipo = .Almoco, inicio = Hora{12, 0, 0}})
    salvar_jornada(ponto.jornada_hoje, caminho_do_dia(pasta, HOJE_DE_TESTE))

    iniciar_edicao(&ponto)
    ponto.edicao.confirmando_zerar = true
    zerar_dia(&ponto)

    testing.expect(t, !os.exists(caminho_do_dia(pasta, HOJE_DE_TESTE)))
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Nao_Iniciada)
    testing.expect_value(t, len(ponto.jornada_hoje.pausas), 0)
    testing.expect(t, !ponto.edicao.ativa)
    testing.expect(t, !ponto.edicao.confirmando_zerar)
    testing.expect(t, !ponto.calendario.dias_com_registro[HOJE_DE_TESTE.dia])
}

@(test)
dia_passado_zerado_volta_a_ser_falta :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    quinta :: Data{2026, 12, 17}
    salvar_dia_encerrado(pasta, quinta, Hora{17, 0, 0})  // 8h

    ponto := ponto_de_teste(pasta, quinta)
    defer liberar_ponto_de_teste(&ponto)
    ponto.primeiro_dia = quinta
    abrir_dia(&ponto, quinta.dia)
    marcar_dias_com_registro(&ponto.calendario, pasta)
    somar_horas_do_mes(&ponto)

    // Quinta com 8h e sexta 18 sem registro: -8h.
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, -8 * SEGUNDOS_POR_HORA)

    iniciar_edicao(&ponto)
    zerar_dia(&ponto)

    testing.expect(t, !os.exists(caminho_do_dia(pasta, quinta)))
    testing.expect_value(t, ponto.jornada_vista.estado, Estado.Nao_Iniciada)
    testing.expect_value(t, ponto.calendario.saldo_dias_anteriores, -16 * SEGUNDOS_POR_HORA)
}

@(test)
acao_de_hoje_segue_o_estado :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    defer liberar_ponto_de_teste(&ponto)

    // "Voltar ao trabalho" sem pausa aberta não pode fazer nada.
    registrar_acao_de_hoje(&ponto, .Voltar)
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Nao_Iniciada)
    testing.expect(t, !os.exists(caminho_do_dia(pasta, HOJE_DE_TESTE)))

    registrar_acao_de_hoje(&ponto, .Iniciar)
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Trabalhando)
    testing.expect(t, os.exists(caminho_do_dia(pasta, HOJE_DE_TESTE)))
    testing.expect_value(t, ponto.primeiro_dia, HOJE_DE_TESTE)

    registrar_acao_de_hoje(&ponto, .Almoco)
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Em_Pausa)
    testing.expect_value(t, ponto.jornada_hoje.pausas[0].tipo, Tipo_Pausa.Almoco)

    lida: Jornada
    defer limpar_jornada(&lida)
    testing.expect(t, carregar_jornada(caminho_do_dia(pasta, HOJE_DE_TESTE), &lida))
    testing.expect_value(t, lida.estado, Estado.Em_Pausa)
}

@(test)
acao_de_hoje_espera_a_edicao :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    defer liberar_ponto_de_teste(&ponto)

    ponto.jornada_hoje = Jornada{estado = .Trabalhando, entrada = Hora{8, 0, 0}}
    iniciar_edicao(&ponto)

    registrar_acao_de_hoje(&ponto, .Encerrar)
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Trabalhando)

    cancelar_edicao(&ponto)
}

@(test)
resumo_da_bandeja_em_minutos :: proc(t: ^testing.T) {

    sexta :: Data{2026, 12, 18}  // 8h

    ponto := ponto_de_teste("", sexta)
    defer liberar_ponto_de_teste(&ponto)
    ponto.hoje = sexta

    resumo := resumo_da_bandeja(&ponto, Hora{9, 0, 0})
    testing.expect_value(t, resumo, Resumo_Da_Bandeja{estado = .Nao_Iniciada, faltam = 8 * MINUTOS_POR_HORA})

    ponto.jornada_hoje = Jornada{estado = .Trabalhando, entrada = Hora{8, 0, 0}}
    resumo = resumo_da_bandeja(&ponto, Hora{11, 25, 59})
    testing.expect_value(t, resumo.trabalhadas, 3 * MINUTOS_POR_HORA + 25)
    testing.expect_value(t, resumo.faltam, 4 * MINUTOS_POR_HORA + 34)
    testing.expect_value(t, resumo.extras, 0)

    ponto.jornada_hoje.estado = .Encerrada
    ponto.jornada_hoje.saida = Hora{16, 10, 0}
    resumo = resumo_da_bandeja(&ponto, Hora{18, 0, 0})
    testing.expect_value(t, resumo.trabalhadas, 8 * MINUTOS_POR_HORA + 10)
    testing.expect_value(t, resumo.faltam, 0)
    testing.expect_value(t, resumo.extras, 10)

    // Num sábado não há carga: tudo é extra.
    ponto.hoje = Data{2026, 12, 19}
    resumo = resumo_da_bandeja(&ponto, Hora{18, 0, 0})
    testing.expect_value(t, resumo.extras, 8 * MINUTOS_POR_HORA + 10)
}

@(test)
textos_da_bandeja :: proc(t: ^testing.T) {

    testing.expect_value(t, titulo_da_bandeja(Resumo_Da_Bandeja{estado = .Nao_Iniciada}), "")
    testing.expect_value(t, titulo_da_bandeja(Resumo_Da_Bandeja{estado = .Em_Pausa, trabalhadas = 205}), " 03:25")

    linhas := linhas_do_resumo(Resumo_Da_Bandeja{estado = .Trabalhando, trabalhadas = 205, faltam = 275})
    testing.expect_value(t, len(linhas), 2)
    testing.expect_value(t, linhas[0], "Trabalhando · 03:25 trabalhadas")
    testing.expect_value(t, linhas[1], "Faltam 04:35")

    linhas = linhas_do_resumo(Resumo_Da_Bandeja{estado = .Encerrada, trabalhadas = 490, extras = 10, editando = true})
    testing.expect_value(t, len(linhas), 3)
    testing.expect_value(t, linhas[0], "Jornada encerrada · 08:10 trabalhadas")
    testing.expect_value(t, linhas[1], "Extras +00:10")
    testing.expect_value(t, linhas[2], "Em edição na janela")

    linhas = linhas_do_resumo(Resumo_Da_Bandeja{estado = .Nao_Iniciada})
    testing.expect_value(t, len(linhas), 1)
    testing.expect_value(t, linhas[0], "Jornada não iniciada")

    free_all(context.temp_allocator)
}

@(test)
atende_os_itens_da_bandeja :: proc(t: ^testing.T) {

    pasta := criar_pasta_de_teste(t)
    defer apagar_pasta_de_teste(t, pasta)

    ponto := ponto_de_teste(pasta, HOJE_DE_TESTE)
    defer liberar_ponto_de_teste(&ponto)

    testing.expect(t, !atender_item_da_bandeja(&ponto, SEM_PEDIDO))
    testing.expect(t, !atender_item_da_bandeja(&ponto, int(Acao_Da_Jornada.Iniciar)))
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Trabalhando)

    // Uma tag fora das ações não vira ação nenhuma.
    testing.expect(t, !atender_item_da_bandeja(&ponto, TAG_SAIR + 1))
    testing.expect_value(t, ponto.jornada_hoje.estado, Estado.Trabalhando)

    testing.expect(t, atender_item_da_bandeja(&ponto, TAG_SAIR))
}
