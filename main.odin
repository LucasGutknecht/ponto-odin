package main

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

WIDTH :: 800
HEIGHT :: 440
TITLE :: "Ponto"
NOME_PASTA :: "Ponto"

FPS :: 60

Ponto :: struct {
    pasta: string,
    hoje, dia_visto: Data,
    jornada_hoje, jornada_vista: Jornada,
    calendario: Calendario,
    edicao: Edicao,
    configuracao: Configuracao,
    tela_de_configuracao: Tela_De_Configuracao,

    // Onde fica o LaunchAgent de "Abrir ao iniciar o Mac".
    agente_de_login: string,

    // A partir dele o dia útil sem registro conta como falta; Data{} enquanto
    // nenhum dia foi salvo.
    primeiro_dia: Data,

    // Texto que o botão do relatório mostra por alguns segundos depois do clique.
    aviso_do_relatorio: cstring,
    aviso_ate: f64,

    // Os lembretes de hoje que estão valendo. Um lembrete só avisa quando
    // entra aqui, e não a cada quadro.
    lembretes_ativos: bit_set[Lembrete],
}

iniciar_ponto :: proc(ponto: ^Ponto) -> bool {

    pasta_pessoal, erro_pessoal := os.user_home_dir(context.temp_allocator)
    if erro_pessoal != nil {
        fmt.eprintln("Erro ao achar a pasta pessoal do usuario -", erro_pessoal)
        return false
    }

    ponto.agente_de_login = fmt.aprintf("%s/Library/LaunchAgents/%s.plist", pasta_pessoal, IDENTIFICADOR_DO_APP)

    dados_do_usuario, erro := os.user_data_dir(context.allocator)
    if erro != nil {
        fmt.eprintln("Erro ao achar a pasta de dados do usuario -", erro)
        return false
    }
    defer delete(dados_do_usuario)

    ponto.pasta = fmt.aprintf("%s/%s", dados_do_usuario, NOME_PASTA)

    erro = os.make_directory_all(ponto.pasta)
    if erro != nil {
        fmt.eprintln("Erro ao criar a pasta", ponto.pasta, "-", erro)
        return false
    }

    ok: bool
    ponto.configuracao, ok = carregar_configuracao(ponto.pasta)
    if !ok {
        return false
    }

    ponto.hoje = get_data_atual()
    ponto.dia_visto = ponto.hoje
    ponto.calendario = Calendario{ano = ponto.hoje.ano, mes = ponto.hoje.mes}
    ponto.primeiro_dia = primeiro_dia_registrado(ponto.pasta)

    caminho: string
    caminho = caminho_do_dia(ponto.pasta, ponto.hoje)

    // Se o arquivo de hoje existe mas não abre, para aqui em vez de começar
    // um dia vazio que seria salvo por cima dele no primeiro clique.
    if os.exists(caminho) && !carregar_jornada(caminho, &ponto.jornada_hoje) {
        return false
    }

    marcar_dias_com_registro(&ponto.calendario, ponto.pasta)
    somar_horas_do_mes(ponto)
    return true
}

encerrar_ponto :: proc(ponto: ^Ponto) {
    limpar_jornada(&ponto.jornada_hoje)
    limpar_jornada(&ponto.jornada_vista)
    limpar_jornada(&ponto.edicao.copia)
    delete(ponto.pasta)
    delete(ponto.agente_de_login)
}

desenhar_tela_principal :: proc(ponto: ^Ponto) {

    // Com a confirmação aberta, nenhum outro botão pode responder ao clique.
    if ponto.edicao.confirmando_zerar {
        rl.GuiLock()
    }

    desenhar_dia(ponto)

    dia_clicado: int
    dia_clicado = desenhar_calendario(ponto)

    // Trocar de dia no meio de uma edição faria o OK salvar no dia errado.
    if dia_clicado != 0 && !ponto.edicao.ativa {
        abrir_dia(ponto, dia_clicado)
    }

    desenhar_resumo_do_mes(ponto)

    if !ponto.edicao.ativa {
        desenhar_botao_relatorio(ponto)
        desenhar_botao_configuracao(ponto)
    }

    rl.GuiUnlock()

    // Por último, para ficar por cima de tudo.
    if ponto.edicao.confirmando_zerar {
        desenhar_confirmacao_de_zerar(ponto)
    }
}

// A bandeja pode pedir uma ação que o estado de agora não permite, ou com uma
// edição aberta na janela, que o Cancelar desfaria.
registrar_acao_de_hoje :: proc(ponto: ^Ponto, acao: Acao_Da_Jornada) {

    jornada: ^Jornada
    jornada = &ponto.jornada_hoje

    acoes_do_estado := ACOES_DO_ESTADO

    if ponto.edicao.ativa || acao not_in acoes_do_estado[jornada.estado] {
        return
    }

    executar_acao(jornada, acao)
    salvar_jornada(jornada^, caminho_do_dia(ponto.pasta, ponto.hoje))
    marcar_dias_com_registro(&ponto.calendario, ponto.pasta)

    if ponto.primeiro_dia == (Data{}) {
        ponto.primeiro_dia = ponto.hoje
    }
}

atualizar_ponto :: proc(ponto: ^Ponto) {

    data_atual: Data
    data_atual = get_data_atual()

    // No meio de uma edição, a virada espera o OK ou o Cancelar para não
    // salvar a edição de ontem no arquivo de hoje.
    if data_atual != ponto.hoje && !ponto.edicao.ativa {
        virar_o_dia(ponto, data_atual)
    }

    atualizar_lembretes(ponto)
}

desenhar_quadro :: proc(ponto: ^Ponto) {

    rl.BeginDrawing()
    rl.ClearBackground(COR_FUNDO)

    if ponto.tela_de_configuracao.aberta {
        desenhar_configuracao(ponto)
    } else {
        desenhar_tela_principal(ponto)
    }

    rl.EndDrawing()

    // Os textos da tela usam a memória temporária; sem liberar a cada
    // quadro, ela cresce 60 vezes por segundo até fechar a janela.
    free_all(context.temp_allocator)
}

main :: proc() {
    rl.InitWindow(WIDTH, HEIGHT, TITLE)
    defer rl.CloseWindow()

    deixar_o_mac_encerrar()
    rl.GuiSetStyle(.DEFAULT, i32(rl.GuiDefaultProperty.TEXT_SIZE), TAMANHO_FONTE_BOTAO)

    if !carregar_fontes() {
        return
    }
    defer rl.UnloadFont(fonte_texto)
    defer rl.UnloadFont(fonte_pequena)

    ponto: Ponto
    if !iniciar_ponto(&ponto) {
        return
    }
    defer encerrar_ponto(&ponto)

    bandeja: Bandeja
    criar_bandeja(&bandeja)

    for {
        // Fechar a janela só esconde o app: o Ponto continua na barra de menus.
        if rl.WindowShouldClose() {
            esconder_app()
        }

        if atender_item_da_bandeja(&ponto, pegar_item_pedido()) {
            break
        }

        // Escondido, ninguém vê a tela: basta acordar o suficiente para o
        // menu da bandeja abrir sem demora.
        rl.SetTargetFPS(FPS_ESCONDIDO if app_escondido() else FPS)

        atualizar_ponto(&ponto)
        atualizar_bandeja(&bandeja, resumo_da_bandeja(&ponto, get_hora_atual()))
        desenhar_quadro(&ponto)
    }
}
