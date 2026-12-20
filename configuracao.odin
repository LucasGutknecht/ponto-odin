package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:time"
import rl "vendor:raylib"

NOME_ARQUIVO_CONFIGURACAO :: "configuracao.json"

CARGA_PADRAO_EM_MINUTOS :: 8 * MINUTOS_POR_HORA
LIMITE_ALMOCO_PADRAO_EM_MINUTOS :: 60
MAXIMO_HORAS_NO_DIA :: 23
MAXIMO_LIMITE_ALMOCO :: 4 * MINUTOS_POR_HORA

CONFIGURACAO_PADRAO :: Configuracao{
    carga_em_minutos = {
        0,
        CARGA_PADRAO_EM_MINUTOS,
        CARGA_PADRAO_EM_MINUTOS,
        CARGA_PADRAO_EM_MINUTOS,
        CARGA_PADRAO_EM_MINUTOS,
        CARGA_PADRAO_EM_MINUTOS,
        0,
    },
    feriados_moveis = true,
    lembrar_almoco_longo = true,
    lembrar_horas_completas = true,
    limite_almoco_em_minutos = LIMITE_ALMOCO_PADRAO_EM_MINUTOS,
}

// "Abrir ao iniciar o Mac" é um LaunchAgent do usuário: o macOS roda o
// arquivo no login e abre o app. Não pede permissão, e o arquivo existir já
// diz se a opção está ligada.
CAMINHO_DO_APP :: "/Applications/Ponto.app"
IDENTIFICADOR_DO_APP :: "local.ponto"
AGENTE_DE_LOGIN :: `<?xml version="1.0" encoding="UTF-8"?>
<!DOCTYPE plist PUBLIC "-//Apple//DTD PLIST 1.0//EN" "http://www.apple.com/DTDs/PropertyList-1.0.dtd">
<plist version="1.0">
<dict>
    <key>Label</key>
    <string>` + IDENTIFICADOR_DO_APP + `</string>
    <key>ProgramArguments</key>
    <array>
        <string>/usr/bin/open</string>
        <string>` + CAMINHO_DO_APP + `</string>
    </array>
    <key>RunAtLoad</key>
    <true/>
</dict>
</plist>
`

// A tela lista de segunda a domingo; a configuração guarda na ordem do
// time.Weekday.
ORDEM_DOS_DIAS :: [DIAS_DA_SEMANA]time.Weekday{.Monday, .Tuesday, .Wednesday, .Thursday, .Friday, .Saturday, .Sunday}

BOTAO_CONFIGURACAO :: rl.Rectangle{BOTAO_RELATORIO.x - ESPACO_PEQUENO - LADO_BOTAO_CONFIGURACAO, MARGEM, LADO_BOTAO_CONFIGURACAO, LADO_BOTAO_CONFIGURACAO}
LADO_BOTAO_CONFIGURACAO :: 32

TITULO_DAS_SECOES_Y :: 70
LINHA_DOS_DIAS :: 100
ESPACO_ENTRE_DIAS :: 36
ALTURA_CAMPO :: 30
LARGURA_CAMPO :: 110
COLUNA_DAS_HORAS :: 110
COLUNA_DOS_MINUTOS :: COLUNA_DAS_HORAS + LARGURA_CAMPO + 30
DESLOCAMENTO_DO_TEXTO :: 5

COLUNA_DAS_OPCOES :: 430
LADO_CAIXA :: 24
COLUNA_DO_LIMITE :: COLUNA_DAS_OPCOES + 190
COR_DA_NOTA :: rl.GRAY

SEM_CAMPO :: -1
CAMPO_LIMITE_ALMOCO :: 2 * DIAS_DA_SEMANA

Configuracao :: struct {
    // Um valor por dia, na ordem do time.Weekday: domingo é o 0.
    carga_em_minutos: [DIAS_DA_SEMANA]int,
    feriados_moveis: bool,
    lembrar_almoco_longo: bool,
    lembrar_horas_completas: bool,
    limite_almoco_em_minutos: int,
}

Tela_De_Configuracao :: struct {
    aberta: bool,

    // O que o usuário mexe vai para a cópia; só o Salvar passa para o Ponto.
    copia: Configuracao,
    abrir_ao_iniciar: bool,
    app_instalado: bool,

    // O campo em que o usuário está digitando; os outros só mudam pelas setas.
    campo_em_edicao: int,
}

Campo_Numerico :: struct {
    id: int,
    caixa: rl.Rectangle,
    minimo, maximo: i32,
}

caminho_da_configuracao :: proc(pasta: string) -> string {
    return fmt.tprintf("%s/%s", pasta, NOME_ARQUIVO_CONFIGURACAO)
}

configuracao_valida :: proc(config: Configuracao) -> bool {

    for minutos in config.carga_em_minutos {
        if minutos < 0 || minutos > MAXIMO_HORAS_NO_DIA * MINUTOS_POR_HORA + MINUTOS_POR_HORA - 1 {
            return false
        }
    }

    return config.limite_almoco_em_minutos > 0 && config.limite_almoco_em_minutos <= MAXIMO_LIMITE_ALMOCO
}

// Sem arquivo, vale o padrão. O que faltar no arquivo também fica com o
// padrão, porque o JSON só preenche os campos que tem.
carregar_configuracao :: proc(pasta: string) -> (config: Configuracao, ok: bool) {

    config = CONFIGURACAO_PADRAO

    caminho: string
    caminho = caminho_da_configuracao(pasta)

    if !os.exists(caminho) {
        return config, true
    }

    dados, erro := os.read_entire_file(caminho, context.temp_allocator)
    if erro != nil {
        fmt.eprintln("Erro ao ler", caminho, "-", erro)
        return config, false
    }

    erro_json := json.unmarshal(dados, &config)
    if erro_json != nil {
        fmt.eprintln("Erro ao ler o JSON de", caminho, "-", erro_json)
        return config, false
    }

    if !configuracao_valida(config) {
        fmt.eprintln("Configuracao invalida em", caminho, "-", config)
        return config, false
    }

    return config, true
}

salvar_configuracao :: proc(config: Configuracao, pasta: string) {

    dados, erro_json := json.marshal(config, {pretty = true}, context.temp_allocator)
    if erro_json != nil {
        fmt.eprintln("Erro ao gerar o JSON da configuracao:", erro_json)
        return
    }

    gravar_arquivo(caminho_da_configuracao(pasta), dados)
}

ligar_abrir_ao_iniciar :: proc(caminho: string) {

    pasta, _ := os.split_path(caminho)

    erro := os.make_directory_all(pasta)
    if erro != nil {
        fmt.eprintln("Erro ao criar a pasta", pasta, "-", erro)
        return
    }

    gravar_arquivo(caminho, transmute([]byte)string(AGENTE_DE_LOGIN))
}

desligar_abrir_ao_iniciar :: proc(caminho: string) {

    if !os.exists(caminho) {
        return
    }

    erro := os.remove(caminho)
    if erro != nil {
        fmt.eprintln("Erro ao apagar", caminho, "-", erro)
    }
}

abrir_configuracao :: proc(ponto: ^Ponto) {
    ponto.tela_de_configuracao = Tela_De_Configuracao{
        aberta = true,
        copia = ponto.configuracao,
        abrir_ao_iniciar = os.exists(ponto.agente_de_login),
        app_instalado = os.exists(CAMINHO_DO_APP),
        campo_em_edicao = SEM_CAMPO,
    }
}

// A carga e os feriados mudam o banco de horas; por isso o mês é refeito.
salvar_tela_de_configuracao :: proc(ponto: ^Ponto) {

    tela: ^Tela_De_Configuracao
    tela = &ponto.tela_de_configuracao

    ponto.configuracao = tela.copia
    salvar_configuracao(ponto.configuracao, ponto.pasta)

    if tela.abrir_ao_iniciar {
        ligar_abrir_ao_iniciar(ponto.agente_de_login)
    } else {
        desligar_abrir_ao_iniciar(ponto.agente_de_login)
    }

    somar_horas_do_mes(ponto)
    tela.aberta = false
}

pediu_a_configuracao :: proc() -> bool {

    comando: bool
    comando = rl.IsKeyDown(.LEFT_SUPER) || rl.IsKeyDown(.RIGHT_SUPER)

    return comando && rl.IsKeyPressed(.COMMA)
}

desenhar_botao_configuracao :: proc(ponto: ^Ponto) {

    if rl.GuiButton(BOTAO_CONFIGURACAO, rl.GuiIconText(.ICON_GEAR, nil)) || pediu_a_configuracao() {
        abrir_configuracao(ponto)
    }
}

escrever_texto_pequeno :: proc(texto: string, posicao: rl.Vector2, cor: rl.Color) {
    rl.DrawTextEx(fonte_pequena, fmt.ctprintf("%s", texto), posicao, TAMANHO_FONTE_CALENDARIO, ESPACAMENTO_FONTE, cor)
}

// Um clique no número entra no modo de digitação; Enter ou um clique fora sai.
desenhar_campo :: proc(tela: ^Tela_De_Configuracao, campo: Campo_Numerico, valor: ^i32) {

    editando: bool
    editando = tela.campo_em_edicao == campo.id

    if rl.GuiSpinner(campo.caixa, nil, valor, campo.minimo, campo.maximo, editando) != 0 {
        tela.campo_em_edicao = SEM_CAMPO if editando else campo.id
    }
}

desenhar_carga_do_dia :: proc(tela: ^Tela_De_Configuracao, linha: int, dia: time.Weekday) {

    y: f32
    y = f32(LINHA_DOS_DIAS + linha * ESPACO_ENTRE_DIAS)

    nomes := NOMES_DOS_DIAS
    escrever_texto_pequeno(nomes[dia], {MARGEM, y + DESLOCAMENTO_DO_TEXTO}, rl.BLACK)

    minutos: ^int
    minutos = &tela.copia.carga_em_minutos[int(dia)]

    horas, resto: i32
    horas = i32(minutos^ / MINUTOS_POR_HORA)
    resto = i32(minutos^ % MINUTOS_POR_HORA)

    desenhar_campo(tela,
                   {2 * linha, {COLUNA_DAS_HORAS, y, LARGURA_CAMPO, ALTURA_CAMPO}, 0, MAXIMO_HORAS_NO_DIA},
                   &horas)
    escrever_texto_pequeno("h", {COLUNA_DAS_HORAS + LARGURA_CAMPO + 8, y + DESLOCAMENTO_DO_TEXTO}, rl.BLACK)

    desenhar_campo(tela,
                   {2 * linha + 1, {COLUNA_DOS_MINUTOS, y, LARGURA_CAMPO, ALTURA_CAMPO}, 0, MINUTOS_POR_HORA - 1},
                   &resto)
    escrever_texto_pequeno("min", {COLUNA_DOS_MINUTOS + LARGURA_CAMPO + 8, y + DESLOCAMENTO_DO_TEXTO}, rl.BLACK)

    minutos^ = int(horas) * MINUTOS_POR_HORA + int(resto)
}

desenhar_opcoes_gerais :: proc(tela: ^Tela_De_Configuracao) {

    escrever_texto_pequeno("Geral", {COLUNA_DAS_OPCOES, TITULO_DAS_SECOES_Y}, rl.DARKGRAY)

    // Sem o app em /Applications, o macOS não teria o que abrir no login.
    if !tela.app_instalado {
        rl.GuiDisable()
    }

    rl.GuiCheckBox({COLUNA_DAS_OPCOES, 100, LADO_CAIXA, LADO_CAIXA}, "Abrir ao iniciar o Mac", &tela.abrir_ao_iniciar)
    rl.GuiEnable()

    if !tela.app_instalado {
        escrever_texto_pequeno("Instale com macos/instalar.sh", {COLUNA_DAS_OPCOES, 128}, COR_DA_NOTA)
    }

    rl.GuiCheckBox({COLUNA_DAS_OPCOES, 160, LADO_CAIXA, LADO_CAIXA}, "Feriados móveis", &tela.copia.feriados_moveis)
    escrever_texto_pequeno("Carnaval, Paixão, Corpus Christi", {COLUNA_DAS_OPCOES, 188}, COR_DA_NOTA)
}

desenhar_opcoes_dos_lembretes :: proc(tela: ^Tela_De_Configuracao) {

    escrever_texto_pequeno("Lembretes", {COLUNA_DAS_OPCOES, 224}, rl.DARKGRAY)

    rl.GuiCheckBox({COLUNA_DAS_OPCOES, 254, LADO_CAIXA, LADO_CAIXA}, "Almoço longo", &tela.copia.lembrar_almoco_longo)

    escrever_texto_pequeno("Limite do almoço", {COLUNA_DAS_OPCOES, 292}, rl.BLACK)

    limite: i32
    limite = i32(tela.copia.limite_almoco_em_minutos)

    desenhar_campo(tela,
                   {CAMPO_LIMITE_ALMOCO, {COLUNA_DO_LIMITE, 287, LARGURA_CAMPO, ALTURA_CAMPO}, 1, MAXIMO_LIMITE_ALMOCO},
                   &limite)
    escrever_texto_pequeno("min", {COLUNA_DO_LIMITE + LARGURA_CAMPO + 8, 292}, rl.BLACK)

    tela.copia.limite_almoco_em_minutos = int(limite)

    rl.GuiCheckBox({COLUNA_DAS_OPCOES, 330, LADO_CAIXA, LADO_CAIXA}, "Horas do dia completas", &tela.copia.lembrar_horas_completas)
}

desenhar_configuracao :: proc(ponto: ^Ponto) {

    tela: ^Tela_De_Configuracao
    tela = &ponto.tela_de_configuracao

    rl.DrawTextEx(fonte_texto, "Configurações", {MARGEM, MARGEM}, TAMANHO_FONTE, ESPACAMENTO_FONTE, rl.BLACK)
    escrever_texto_pequeno("Horas por dia", {MARGEM, TITULO_DAS_SECOES_Y}, rl.DARKGRAY)

    ordem := ORDEM_DOS_DIAS
    for dia, linha in ordem {
        desenhar_carga_do_dia(tela, linha, dia)
    }

    desenhar_opcoes_gerais(tela)
    desenhar_opcoes_dos_lembretes(tela)

    if rl.GuiButton(PRIMEIRO_BOTAO, "Salvar") {
        salvar_tela_de_configuracao(ponto)
        return
    }

    botao: rl.Rectangle
    botao = PRIMEIRO_BOTAO
    botao.x += LARGURA_BOTAO + ESPACO_BOTAO

    if rl.GuiButton(botao, "Cancelar") {
        tela.aberta = false
    }
}
