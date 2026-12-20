package main

import "core:fmt"
import rl "vendor:raylib"

COR_FUNDO :: rl.Color{241, 241, 241, 204}

// A fonte vai dentro do executável, para o app não depender de ela estar
// instalada. Fira Code é monoespaçada: os dígitos do relógio não pulam.
FONTE_TTF :: #load("fontes/FiraCode-Regular.ttf")
ESPACAMENTO_FONTE :: 0

// ASCII visível mais o Latin-1, que tem todas as letras acentuadas do
// português (á, â, ã, ç, é, ê, í, ó, ô, õ, ú).
PRIMEIRO_ASCII :: 32
ULTIMO_ASCII :: 126
PRIMEIRO_LATIN1 :: 160
ULTIMO_LATIN1 :: 255
TAMANHO_FONTE :: 28
MARGEM :: 20
ESPACO_LINHA :: 36

TAMANHO_FONTE_BOTAO :: 20
LARGURA_BOTAO :: 220
ALTURA_BOTAO :: 44
ESPACO_BOTAO :: 20
PRIMEIRO_BOTAO :: rl.Rectangle{MARGEM, HEIGHT - MARGEM - ALTURA_BOTAO, LARGURA_BOTAO, ALTURA_BOTAO}
LIMITE_DO_TEXTO :: HEIGHT - MARGEM - ALTURA_BOTAO - MARGEM
BOTAO_EDITAR :: rl.Rectangle{CALENDARIO_X - MARGEM - LARGURA_BOTAO_EDITAR, MARGEM, LARGURA_BOTAO_EDITAR, 32}
LARGURA_BOTAO_EDITAR :: 100

LINHA_DOS_BOTOES :: HEIGHT - MARGEM - ALTURA_BOTAO

// Uma fonte por tamanho usado, para o texto sair nítido, sem escala. Ficam
// globais como a fonte do raygui (GuiSetFont): são carregadas uma vez no
// início e não precisam passar por todos os procedimentos de desenho.
fonte_texto: rl.Font
fonte_pequena: rl.Font

Visao_Jornada :: struct {
    titulo: cstring,
    agora: Hora,
    carga: int,
    limite_almoco: int,
    marca_destacada: int,
    cor_destaque: rl.Color,
}

linhas_que_cabem :: proc(y: i32) -> int {
    return int(LIMITE_DO_TEXTO - y - TAMANHO_FONTE) / ESPACO_LINHA + 1
}

escrever_linha :: proc(texto: cstring, y: ^i32, cor := rl.BLACK) {
    rl.DrawTextEx(fonte_texto, texto, {MARGEM, f32(y^)}, TAMANHO_FONTE, ESPACAMENTO_FONTE, cor)
    y^ += ESPACO_LINHA
}

desenhar_jornada :: proc(jornada: Jornada, visao: Visao_Jornada) {

    y: i32
    y = MARGEM

    escrever_linha(visao.titulo, &y)

    if jornada.estado == .Nao_Iniciada && jornada.abono != .Nenhum {
        nomes_dos_abonos := NOMES_DOS_ABONOS
        escrever_linha(fmt.ctprintf("%s", nomes_dos_abonos[jornada.abono]), &y, COR_DIA_MARCADO)
        return
    }

    if jornada.estado == .Nao_Iniciada && visao.carga == 0 {
        escrever_linha("Folga", &y)
        return
    }

    if jornada.estado == .Nao_Iniciada {
        escrever_linha("Jornada não iniciada", &y)
        return
    }

    trabalhados: int
    trabalhados = segundos_trabalhados(jornada, visao.agora)

    escrever_linha(fmt.ctprintf("Trabalhadas: %s", hora_texto(hora_de_segundos(trabalhados))), &y)

    if trabalhados < visao.carga {
        escrever_linha(fmt.ctprintf("Faltam: -%s", hora_texto(hora_de_segundos(visao.carga - trabalhados))),
                       &y,
                       rl.RED)
    }

    // DARKGREEN porque o GREEN do raylib quase some no fundo claro.
    if trabalhados > visao.carga {
        escrever_linha(fmt.ctprintf("Extras: +%s", hora_texto(hora_de_segundos(trabalhados - visao.carga))),
                       &y,
                       rl.DARKGREEN)
    }

    escrever_linha(fmt.ctprintf("Entrada: %s", hora_texto(jornada.entrada)), &y, cor_da_linha(visao, 0, 0))

    linhas_livres: int
    linhas_livres = linhas_que_cabem(y)

    if jornada.estado == .Encerrada {
        linhas_livres -= 1
    }

    // Quando as pausas não cabem, mostra só as mais recentes e resume as
    // anteriores numa linha, para a lista não passar por cima dos botões.
    primeira_pausa: int
    primeira_pausa = 0

    if len(jornada.pausas) > linhas_livres {
        primeira_pausa = len(jornada.pausas) - (linhas_livres - 1)
    }

    // A entrada é a marca 0; cada pausa tem uma ou duas marcas depois dela.
    marca: int
    marca = 1

    for pausa in jornada.pausas[:primeira_pausa] {
        marca += marcas_da_pausa(pausa)
    }

    if primeira_pausa > 0 {
        cor_do_resumo: rl.Color
        cor_do_resumo = rl.DARKGRAY

        if esta_destacada(visao, 1, marca - 1) {
            cor_do_resumo = visao.cor_destaque
        }

        escrever_linha(fmt.ctprintf("+%d pausas anteriores", primeira_pausa), &y, cor_do_resumo)
    }

    nomes_das_pausas := NOMES_DAS_PAUSAS

    for pausa in jornada.pausas[primeira_pausa:] {
        fim: string
        fim = "em andamento"

        if pausa.terminada {
            fim = hora_texto(pausa.fim)
        }

        ultima_marca: int
        ultima_marca = marca + marcas_da_pausa(pausa) - 1

        cor: rl.Color
        cor = cor_da_linha(visao, marca, ultima_marca)

        // A pausa aberta é sempre a última, a que almoco_passou_do_limite olha.
        if cor == rl.BLACK && !pausa.terminada && almoco_passou_do_limite(jornada, visao.agora, visao.limite_almoco) {
            cor = rl.RED
        }

        escrever_linha(fmt.ctprintf("%s: %s - %s",
                                    nomes_das_pausas[pausa.tipo],
                                    hora_texto(pausa.inicio),
                                    fim), &y, cor)

        marca = ultima_marca + 1
    }

    if jornada.estado == .Encerrada {
        escrever_linha(fmt.ctprintf("Saída: %s", hora_texto(jornada.saida)), &y, cor_da_linha(visao, marca, marca))
    }
}

desenhar_botoes :: proc(jornada: ^Jornada) -> (houve_acao: bool) {

    botao: rl.Rectangle
    botao = PRIMEIRO_BOTAO

    switch jornada.estado {
    case .Nao_Iniciada:
        if rl.GuiButton(botao, "Iniciar jornada") {
            iniciar_jornada(jornada)
            houve_acao = true
        }

    case .Trabalhando:
        if rl.GuiButton(botao, "Almoço") {
            iniciar_pausa(jornada, .Almoco)
            houve_acao = true
        }

        botao.x += LARGURA_BOTAO + ESPACO_BOTAO
        if rl.GuiButton(botao, "Parada") {
            iniciar_pausa(jornada, .Parada)
            houve_acao = true
        }

        botao.x += LARGURA_BOTAO + ESPACO_BOTAO
        if rl.GuiButton(botao, "Encerrar jornada") {
            encerrar_jornada(jornada)
            houve_acao = true
        }

    case .Em_Pausa:
        if rl.GuiButton(botao, "Voltar ao trabalho") {
            terminar_pausa(jornada)
            houve_acao = true
        }

    case .Encerrada:
        if rl.GuiButton(botao, "Reabrir jornada") {
            reabrir_jornada(jornada)
            houve_acao = true
        }
    }

    return
}

desenhar_botoes_dia_passado :: proc(ponto: ^Ponto) {

    if rl.GuiButton(PRIMEIRO_BOTAO, "Voltar para hoje") {
        ponto.dia_visto = ponto.hoje
        return
    }

    estado: Estado
    estado = ponto.jornada_vista.estado

    if estado != .Trabalhando && estado != .Em_Pausa {
        return
    }

    botao: rl.Rectangle
    botao = PRIMEIRO_BOTAO
    botao.x += LARGURA_BOTAO + ESPACO_BOTAO

    if rl.GuiButton(botao, "Registrar saída") {
        registrar_saida(ponto)
    }
}

montar_visao :: proc(ponto: ^Ponto) -> Visao_Jornada {

    jornada: ^Jornada
    jornada = jornada_em_tela(ponto)

    visao: Visao_Jornada
    visao = Visao_Jornada{
        carga = carga_com_abono(ponto.dia_visto, jornada.abono, ponto.configuracao),
        limite_almoco = ponto.configuracao.limite_almoco_em_minutos * SEGUNDOS_POR_MINUTO,
        marca_destacada = SEM_DESTAQUE,
        cor_destaque = rl.BLUE,
    }

    if ponto.dia_visto == ponto.hoje {
        visao.agora = get_hora_atual()
        visao.titulo = fmt.ctprintf("Agora: %s", hora_texto(visao.agora))
    } else {
        visao.agora = ultima_marcacao(jornada^)
        visao.titulo = fmt.ctprintf("Dia: %s", data_texto(ponto.dia_visto))
    }

    if ponto.edicao.ativa {
        visao.marca_destacada = ponto.edicao.indice

        if !horarios_em_ordem(jornada, limite_do_dia(ponto)) {
            visao.cor_destaque = rl.RED
        }
    }

    return visao
}

desenhar_dia :: proc(ponto: ^Ponto) {

    jornada: ^Jornada
    jornada = jornada_em_tela(ponto)

    desenhar_jornada(jornada^, montar_visao(ponto))

    if ponto.edicao.ativa {
        desenhar_edicao(ponto)
        return
    }

    if jornada.estado != .Nao_Iniciada && rl.GuiButton(BOTAO_EDITAR, "Editar") {
        iniciar_edicao(ponto)
        return
    }

    if jornada.estado == .Nao_Iniciada && pode_marcar(ponto, ponto.dia_visto) {
        desenhar_seletor_de_abono(ponto)
    }

    if ponto.dia_visto != ponto.hoje {
        desenhar_botoes_dia_passado(ponto)
        return
    }

    if desenhar_botoes(jornada) {
        salvar_jornada(jornada^, caminho_do_dia(ponto.pasta, ponto.hoje))
        marcar_dias_com_registro(&ponto.calendario, ponto.pasta)

        if ponto.primeiro_dia == (Data{}) {
            ponto.primeiro_dia = ponto.hoje
        }
    }
}

carregar_fonte :: proc(tamanho: i32) -> (fonte: rl.Font, ok: bool) {

    codigos: [dynamic]rune
    codigos = make([dynamic]rune, context.temp_allocator)

    for codigo in PRIMEIRO_ASCII..=ULTIMO_ASCII {
        append(&codigos, rune(codigo))
    }

    for codigo in PRIMEIRO_LATIN1..=ULTIMO_LATIN1 {
        append(&codigos, rune(codigo))
    }

    dados := FONTE_TTF
    fonte = rl.LoadFontFromMemory(".ttf", raw_data(dados), i32(len(dados)), tamanho, raw_data(codigos), i32(len(codigos)))

    if !rl.IsFontValid(fonte) {
        fmt.eprintln("Erro ao carregar a fonte no tamanho", tamanho)
        return fonte, false
    }

    return fonte, true
}

carregar_fontes :: proc() -> bool {

    ok: bool

    fonte_texto, ok = carregar_fonte(TAMANHO_FONTE)
    if !ok {
        return false
    }

    fonte_pequena, ok = carregar_fonte(TAMANHO_FONTE_CALENDARIO)
    if !ok {
        return false
    }

    rl.GuiSetFont(fonte_pequena)
    rl.GuiSetStyle(.DEFAULT, i32(rl.GuiDefaultProperty.TEXT_SPACING), ESPACAMENTO_FONTE)
    return true
}
