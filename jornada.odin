package main

NOMES_DAS_PAUSAS :: [Tipo_Pausa]string{
    .Almoco = "Almoço",
    .Parada = "Parada",
}

Tipo_Pausa :: enum {
    Almoco,
    Parada,
}

Pausa :: struct {
    tipo: Tipo_Pausa,
    inicio, fim: Hora,
    terminada: bool,
}

Estado :: enum {
    Nao_Iniciada,
    Trabalhando,
    Em_Pausa,
    Encerrada,
}

// O que o usuário pode fazer com o dia de hoje, na tela e na bandeja.
Acao_Da_Jornada :: enum {
    Iniciar,
    Almoco,
    Parada,
    Encerrar,
    Voltar,
    Reabrir,
}

NOMES_DAS_ACOES :: [Acao_Da_Jornada]cstring{
    .Iniciar = "Iniciar jornada",
    .Almoco = "Almoço",
    .Parada = "Parada",
    .Encerrar = "Encerrar jornada",
    .Voltar = "Voltar ao trabalho",
    .Reabrir = "Reabrir jornada",
}

// A ordem do enum é a ordem dos botões na tela e dos itens na bandeja.
ACOES_DO_ESTADO :: [Estado]bit_set[Acao_Da_Jornada]{
    .Nao_Iniciada = {.Iniciar},
    .Trabalhando = {.Almoco, .Parada, .Encerrar},
    .Em_Pausa = {.Voltar},
    .Encerrada = {.Reabrir},
}

Jornada :: struct {
    estado: Estado,
    entrada, saida: Hora,
    pausas: [dynamic]Pausa,
    abono: Abono,
}

// Intervalos ainda abertos (jornada ou pausa sem fim) contam até `agora`.
segundos_trabalhados :: proc(jornada: Jornada, agora: Hora) -> int {

    if jornada.estado == .Nao_Iniciada {
        return 0
    }

    fim: Hora
    fim = agora

    if jornada.estado == .Encerrada {
        fim = jornada.saida
    }

    total: int
    total = em_segundos(fim) - em_segundos(jornada.entrada)

    for pausa in jornada.pausas {
        fim_pausa: Hora
        fim_pausa = agora

        if pausa.terminada {
            fim_pausa = pausa.fim
        }

        total -= em_segundos(fim_pausa) - em_segundos(pausa.inicio)
    }

    return total
}

// Num dia passado que não foi encerrado não existe "agora"; o tempo conta até
// a última batida registrada.
ultima_marcacao :: proc(jornada: Jornada) -> Hora {

    if jornada.estado == .Encerrada {
        return jornada.saida
    }

    if len(jornada.pausas) == 0 {
        return jornada.entrada
    }

    ultima: Pausa
    ultima = jornada.pausas[len(jornada.pausas) - 1]

    if ultima.terminada {
        return ultima.fim
    }

    return ultima.inicio
}

iniciar_jornada :: proc(jornada: ^Jornada) {
    jornada.entrada = get_hora_atual()
    jornada.estado = .Trabalhando
}

iniciar_pausa :: proc(jornada: ^Jornada, tipo: Tipo_Pausa) {

    pausa: Pausa
    pausa = Pausa{tipo = tipo, inicio = get_hora_atual()}

    append(&jornada.pausas, pausa)
    jornada.estado = .Em_Pausa
}

terminar_pausa :: proc(jornada: ^Jornada) {

    pausa: ^Pausa
    pausa = &jornada.pausas[len(jornada.pausas) - 1]

    pausa.fim = get_hora_atual()
    pausa.terminada = true
    jornada.estado = .Trabalhando
}

encerrar_jornada :: proc(jornada: ^Jornada) {
    jornada.saida = get_hora_atual()
    jornada.estado = .Encerrada
}

// Desfaz um encerramento feito por engano: a saída é apagada, então o tempo
// desde ela volta a contar como trabalhado.
reabrir_jornada :: proc(jornada: ^Jornada) {
    jornada.saida = {}
    jornada.estado = .Trabalhando
}

executar_acao :: proc(jornada: ^Jornada, acao: Acao_Da_Jornada) {

    switch acao {
    case .Iniciar:
        iniciar_jornada(jornada)
    case .Almoco:
        iniciar_pausa(jornada, .Almoco)
    case .Parada:
        iniciar_pausa(jornada, .Parada)
    case .Encerrar:
        encerrar_jornada(jornada)
    case .Voltar:
        terminar_pausa(jornada)
    case .Reabrir:
        reabrir_jornada(jornada)
    }
}

limpar_jornada :: proc(jornada: ^Jornada) {
    delete(jornada.pausas)
    jornada^ = {}
}

horas_extras :: proc(trabalhados, carga: int) -> int {
    return max(0, trabalhados - carga)
}

// Enquanto o dia não acaba, o que falta ainda não é débito; só o extra já
// feito entra no banco.
saldo_de_hoje :: proc(jornada: Jornada, agora: Hora, carga: int) -> int {

    trabalhados: int
    trabalhados = segundos_trabalhados(jornada, agora)

    if jornada.estado == .Encerrada {
        return trabalhados - carga
    }

    return horas_extras(trabalhados, carga)
}
