package main

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

WIDTH :: 760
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
}

main :: proc() {
    rl.InitWindow(WIDTH, HEIGHT, TITLE)
    defer rl.CloseWindow()

    rl.SetTargetFPS(FPS)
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

    for !rl.WindowShouldClose() {
        data_atual: Data
        data_atual = get_data_atual()

        // No meio de uma edição, a virada espera o OK ou o Cancelar para não
        // salvar a edição de ontem no arquivo de hoje.
        if data_atual != ponto.hoje && !ponto.edicao.ativa {
            virar_o_dia(&ponto, data_atual)
        }

        atualizar_lembretes(&ponto)

        rl.BeginDrawing()
        rl.ClearBackground(COR_FUNDO)

        desenhar_dia(&ponto)

        dia_clicado: int
        dia_clicado = desenhar_calendario(&ponto)

        // Trocar de dia no meio de uma edição faria o OK salvar no dia errado.
        if dia_clicado != 0 && !ponto.edicao.ativa {
            abrir_dia(&ponto, dia_clicado)
        }

        desenhar_resumo_do_mes(&ponto)

        if !ponto.edicao.ativa {
            desenhar_botao_relatorio(&ponto)
        }

        rl.EndDrawing()

        // Os textos da tela usam a memória temporária; sem liberar a cada
        // quadro, ela cresce 60 vezes por segundo até fechar a janela.
        free_all(context.temp_allocator)
    }
}
