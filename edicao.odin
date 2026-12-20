package main

import "core:fmt"
import rl "vendor:raylib"

ESPACO_PEQUENO :: 10
LARGURA_SETA :: 44
LARGURA_SPINNER :: 120
LARGURA_BOTAO_EDICAO :: 110
BOTAO_ANTERIOR :: rl.Rectangle{MARGEM, LINHA_DOS_BOTOES, LARGURA_SETA, ALTURA_BOTAO}
BOTAO_PROXIMO :: rl.Rectangle{BOTAO_ANTERIOR.x + LARGURA_SETA + ESPACO_PEQUENO, LINHA_DOS_BOTOES, LARGURA_SETA, ALTURA_BOTAO}
SPINNER_HORA :: rl.Rectangle{BOTAO_PROXIMO.x + LARGURA_SETA + ESPACO_BOTAO, LINHA_DOS_BOTOES, LARGURA_SPINNER, ALTURA_BOTAO}
SPINNER_MINUTO :: rl.Rectangle{SPINNER_HORA.x + LARGURA_SPINNER + ESPACO_PEQUENO, LINHA_DOS_BOTOES, LARGURA_SPINNER, ALTURA_BOTAO}
BOTAO_OK :: rl.Rectangle{SPINNER_MINUTO.x + LARGURA_SPINNER + ESPACO_BOTAO, LINHA_DOS_BOTOES, LARGURA_BOTAO_EDICAO, ALTURA_BOTAO}
BOTAO_CANCELAR :: rl.Rectangle{BOTAO_OK.x + LARGURA_BOTAO_EDICAO + ESPACO_PEQUENO, LINHA_DOS_BOTOES, LARGURA_BOTAO_EDICAO, ALTURA_BOTAO}
BOTAO_ZERAR :: rl.Rectangle{BOTAO_CANCELAR.x + LARGURA_BOTAO_EDICAO + ESPACO_BOTAO, LINHA_DOS_BOTOES, LARGURA_BOTAO_EDICAO, ALTURA_BOTAO}

LARGURA_CONFIRMACAO :: 500
ALTURA_CONFIRMACAO :: 190
CAIXA_DE_CONFIRMACAO :: rl.Rectangle{(WIDTH - LARGURA_CONFIRMACAO) / 2, (HEIGHT - ALTURA_CONFIRMACAO) / 2, LARGURA_CONFIRMACAO, ALTURA_CONFIRMACAO}
LARGURA_BOTAO_CONFIRMACAO :: 160
BOTAO_CONFIRMAR_ZERAR :: rl.Rectangle{CAIXA_DE_CONFIRMACAO.x + LARGURA_CONFIRMACAO / 2 - LARGURA_BOTAO_CONFIRMACAO - ESPACO_PEQUENO, CAIXA_DE_CONFIRMACAO.y + ALTURA_CONFIRMACAO - MARGEM - ALTURA_BOTAO, LARGURA_BOTAO_CONFIRMACAO, ALTURA_BOTAO}
BOTAO_DESISTIR_DE_ZERAR :: rl.Rectangle{CAIXA_DE_CONFIRMACAO.x + LARGURA_CONFIRMACAO / 2 + ESPACO_PEQUENO, BOTAO_CONFIRMAR_ZERAR.y, LARGURA_BOTAO_CONFIRMACAO, ALTURA_BOTAO}
OPACIDADE_DO_FUNDO :: 0.4

// Opaca: a COR_FUNDO tem transparência e deixaria a tela aparecer por trás.
COR_DA_CAIXA :: rl.RAYWHITE

SEM_DESTAQUE :: -1
ULTIMO_HORARIO_DO_DIA :: Hora{23, 59, 59}

Edicao :: struct {
    ativa: bool,
    indice: int,

    // Como a jornada estava antes de editar, para o Cancelar voltar a ela.
    copia: Jornada,

    // A caixa "Zerar o dia?" está aberta e trava o resto da tela.
    confirmando_zerar: bool,
}

// Hoje um horário não pode passar de agora; num dia passado, só do fim do dia.
limite_do_dia :: proc(ponto: ^Ponto) -> Hora {

    if ponto.dia_visto == ponto.hoje {
        return get_hora_atual()
    }

    return ULTIMO_HORARIO_DO_DIA
}

marcas_da_pausa :: proc(pausa: Pausa) -> int {

    if pausa.terminada {
        return 2
    }

    return 1
}

// Todos os horários batidos, na ordem em que aconteceram.
marcacoes :: proc(jornada: ^Jornada) -> [dynamic]^Hora {

    lista: [dynamic]^Hora
    lista = make([dynamic]^Hora, context.temp_allocator)

    if jornada.estado == .Nao_Iniciada {
        return lista
    }

    append(&lista, &jornada.entrada)

    for &pausa in jornada.pausas {
        append(&lista, &pausa.inicio)

        if pausa.terminada {
            append(&lista, &pausa.fim)
        }
    }

    if jornada.estado == .Encerrada {
        append(&lista, &jornada.saida)
    }

    return lista
}

horarios_em_ordem :: proc(jornada: ^Jornada, limite: Hora) -> bool {

    anterior: int
    anterior = 0

    for marca in marcacoes(jornada) {
        if em_segundos(marca^) < anterior {
            return false
        }

        anterior = em_segundos(marca^)
    }

    return anterior <= em_segundos(limite)
}

iniciar_edicao :: proc(ponto: ^Ponto) {

    jornada: ^Jornada
    jornada = jornada_em_tela(ponto)

    // Copiar o struct dividiria o mesmo array de pausas com a jornada; sem um
    // array próprio, o Cancelar não teria o que restaurar.
    copia: Jornada
    copia = jornada^
    copia.pausas = nil
    append(&copia.pausas, ..jornada.pausas[:])

    ponto.edicao = Edicao{ativa = true, indice = len(marcacoes(jornada)) - 1, copia = copia}
}

confirmar_edicao :: proc(ponto: ^Ponto) {

    salvar_jornada(jornada_em_tela(ponto)^, caminho_do_dia(ponto.pasta, ponto.dia_visto))

    limpar_jornada(&ponto.edicao.copia)
    ponto.edicao = {}

    marcar_dias_com_registro(&ponto.calendario, ponto.pasta)
    somar_horas_do_mes(ponto)
}

cancelar_edicao :: proc(ponto: ^Ponto) {

    jornada: ^Jornada
    jornada = jornada_em_tela(ponto)

    limpar_jornada(jornada)
    jornada^ = ponto.edicao.copia
    ponto.edicao = {}
}

// O arquivo do dia é apagado: ele volta a ser um dia sem registro, que num dia
// útil passado conta como falta. Uma marcação de férias ou folga vai junto.
zerar_dia :: proc(ponto: ^Ponto) {

    if !apagar_arquivo(caminho_do_dia(ponto.pasta, ponto.dia_visto)) {
        ponto.edicao.confirmando_zerar = false
        return
    }

    limpar_jornada(jornada_em_tela(ponto))
    limpar_jornada(&ponto.edicao.copia)
    ponto.edicao = {}

    marcar_dias_com_registro(&ponto.calendario, ponto.pasta)
    somar_horas_do_mes(ponto)
}

desenhar_confirmacao_de_zerar :: proc(ponto: ^Ponto) {

    rl.DrawRectangle(0, 0, WIDTH, HEIGHT, rl.Fade(rl.BLACK, OPACIDADE_DO_FUNDO))
    rl.DrawRectangleRec(CAIXA_DE_CONFIRMACAO, COR_DA_CAIXA)
    rl.DrawRectangleLinesEx(CAIXA_DE_CONFIRMACAO, 2, rl.DARKGRAY)

    x: f32
    x = CAIXA_DE_CONFIRMACAO.x + MARGEM

    rl.DrawTextEx(fonte_texto, "Zerar o dia?", {x, CAIXA_DE_CONFIRMACAO.y + MARGEM}, TAMANHO_FONTE, ESPACAMENTO_FONTE, rl.BLACK)

    escrever_texto_pequeno(fmt.tprintf("Apaga entrada, pausas e saída de %s.", data_texto(ponto.dia_visto)),
                           {x, CAIXA_DE_CONFIRMACAO.y + 66},
                           rl.BLACK)
    escrever_texto_pequeno("Isso não pode ser desfeito.", {x, CAIXA_DE_CONFIRMACAO.y + 92}, rl.RED)

    if rl.GuiButton(BOTAO_CONFIRMAR_ZERAR, "Zerar dia") {
        zerar_dia(ponto)
        return
    }

    if rl.GuiButton(BOTAO_DESISTIR_DE_ZERAR, "Cancelar") {
        ponto.edicao.confirmando_zerar = false
    }
}

ajustar_marca :: proc(marca: ^Hora) {

    hora: i32
    hora = i32(marca.hora)

    minuto: i32
    minuto = i32(marca.minuto)

    rl.GuiSpinner(SPINNER_HORA, nil, &hora, 0, 23, false)
    rl.GuiSpinner(SPINNER_MINUTO, nil, &minuto, 0, 59, false)

    // Um horário ajustado à mão não tem segundos.
    if int(hora) != marca.hora || int(minuto) != marca.minuto {
        marca^ = Hora{int(hora), int(minuto), 0}
    }
}

desenhar_edicao :: proc(ponto: ^Ponto) {

    jornada: ^Jornada
    jornada = jornada_em_tela(ponto)

    marcas: [dynamic]^Hora
    marcas = marcacoes(jornada)

    edicao: ^Edicao
    edicao = &ponto.edicao

    if rl.GuiButton(BOTAO_ANTERIOR, "<") && edicao.indice > 0 {
        edicao.indice -= 1
    }

    if rl.GuiButton(BOTAO_PROXIMO, ">") && edicao.indice < len(marcas) - 1 {
        edicao.indice += 1
    }

    ajustar_marca(marcas[edicao.indice])

    if !horarios_em_ordem(jornada, limite_do_dia(ponto)) {
        rl.GuiDisable()
    }

    if rl.GuiButton(BOTAO_OK, "OK") {
        confirmar_edicao(ponto)
    }

    rl.GuiEnable()

    if rl.GuiButton(BOTAO_CANCELAR, "Cancelar") {
        cancelar_edicao(ponto)
        return
    }

    if rl.GuiButton(BOTAO_ZERAR, "Zerar dia") {
        edicao.confirmando_zerar = true
    }
}

esta_destacada :: proc(visao: Visao_Jornada, primeira_marca, ultima_marca: int) -> bool {
    return visao.marca_destacada >= primeira_marca && visao.marca_destacada <= ultima_marca
}

cor_da_linha :: proc(visao: Visao_Jornada, primeira_marca, ultima_marca: int) -> rl.Color {

    if esta_destacada(visao, primeira_marca, ultima_marca) {
        return visao.cor_destaque
    }

    return rl.BLACK
}

// A saída esquecida começa na última batida do dia, para os horários já
// estarem em ordem, e a edição abre nela para o usuário pôr a hora certa.
// Se uma pausa ficou aberta, ela também é fechada e a edição começa pelo fim
// dela. Como a edição guarda a cópia antes disso, o Cancelar desfaz tudo.
registrar_saida :: proc(ponto: ^Ponto) {

    jornada: ^Jornada
    jornada = &ponto.jornada_vista

    iniciar_edicao(ponto)

    primeira_marca_nova: int
    primeira_marca_nova = len(marcacoes(jornada))

    ultima: Hora
    ultima = ultima_marcacao(jornada^)

    if jornada.estado == .Em_Pausa {
        pausa: ^Pausa
        pausa = &jornada.pausas[len(jornada.pausas) - 1]

        pausa.fim = ultima
        pausa.terminada = true
    }

    jornada.saida = ultima
    jornada.estado = .Encerrada
    ponto.edicao.indice = primeira_marca_nova
}
