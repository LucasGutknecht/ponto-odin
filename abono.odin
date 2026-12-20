package main

import "core:fmt"
import "core:os"
import rl "vendor:raylib"

// Os itens do seletor seguem a ordem do enum Abono.
OPCOES_DO_ABONO :: "Sem marcação;Férias;Atestado;Folga compensada"
SELETOR_DE_ABONO :: rl.Rectangle{MARGEM + LARGURA_BOTAO + ESPACO_BOTAO, LINHA_DOS_BOTOES, LARGURA_BOTAO, ALTURA_BOTAO}

NOMES_DOS_ABONOS :: [Abono]string{
    .Nenhum           = "",
    .Ferias           = "Férias",
    .Atestado         = "Atestado",
    .Folga_Compensada = "Folga compensada",
}

// Dia sem batidas que não é falta. Férias e atestado não esperam horas; a
// folga compensada espera, e por isso gasta as horas do banco.
Abono :: enum {
    Nenhum,
    Ferias,
    Atestado,
    Folga_Compensada,
}

carga_com_abono :: proc(d: Data, abono: Abono, config: Configuracao) -> int {

    if abono == .Ferias || abono == .Atestado {
        return 0
    }

    return carga_do_dia(d, config)
}

// Marcar um dia só faz sentido a partir do primeiro dia registrado: antes
// dele nenhum dia conta como falta.
pode_marcar :: proc(ponto: ^Ponto, d: Data) -> bool {

    inicio: Data
    inicio = ponto.primeiro_dia

    if inicio == (Data{}) {
        inicio = ponto.hoje
    }

    return data_como_numero(d) >= data_como_numero(inicio)
}

// Sem marcação, o dia volta a não ter arquivo, como se nunca tivesse sido
// tocado; assim volta a contar como falta.
marcar_abono :: proc(ponto: ^Ponto, abono: Abono) {

    jornada: ^Jornada
    jornada = jornada_em_tela(ponto)
    jornada.abono = abono

    caminho: string
    caminho = caminho_do_dia(ponto.pasta, ponto.dia_visto)

    if abono != .Nenhum {
        salvar_jornada(jornada^, caminho)
    } else if os.exists(caminho) {
        erro := os.remove(caminho)
        if erro != nil {
            fmt.eprintln("Erro ao apagar", caminho, "-", erro)
        }
    }

    if ponto.primeiro_dia == (Data{}) {
        ponto.primeiro_dia = ponto.hoje
    }

    marcar_dias_com_registro(&ponto.calendario, ponto.pasta)
    somar_horas_do_mes(ponto)
}

desenhar_seletor_de_abono :: proc(ponto: ^Ponto) {

    jornada: ^Jornada
    jornada = jornada_em_tela(ponto)

    escolhido: i32
    escolhido = i32(jornada.abono)

    rl.GuiComboBox(SELETOR_DE_ABONO, OPCOES_DO_ABONO, &escolhido)

    if Abono(escolhido) != jornada.abono {
        marcar_abono(ponto, Abono(escolhido))
    }
}
