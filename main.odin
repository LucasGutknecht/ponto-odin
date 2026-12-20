package main

import "core:c/libc"
import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"
import "core:time"
import "core:time/datetime"
import rl "vendor:raylib"

WIDTH :: 760
HEIGHT :: 440
TITLE :: "Ponto"
NOME_PASTA :: "Ponto"

SEGUNDOS_POR_MINUTO :: 60
SEGUNDOS_POR_HORA :: 60 * SEGUNDOS_POR_MINUTO

CARGA_POR_DIA_DA_SEMANA :: [time.Weekday]int{
    .Sunday    = 0,
    .Monday    = 8 * SEGUNDOS_POR_HORA,
    .Tuesday   = 8 * SEGUNDOS_POR_HORA,
    .Wednesday = 8 * SEGUNDOS_POR_HORA,
    .Thursday  = 8 * SEGUNDOS_POR_HORA,
    .Friday    = 8 * SEGUNDOS_POR_HORA,
    .Saturday  = 0,
}

// Só os feriados nacionais de data fixa; os móveis (Sexta-feira Santa,
// Corpus Christi) mudam de dia a cada ano.
FERIADOS_FIXOS :: [?]Dia_Do_Ano{
    {1, 1}, {4, 21}, {5, 1}, {9, 7}, {10, 12}, {11, 2}, {11, 15}, {11, 20}, {12, 25},
}

// O almoço que passa disso vira lembrete e fica em vermelho na tela.
LIMITE_ALMOCO :: 1 * SEGUNDOS_POR_HORA

// Se o osascript emperrar, a tela não pode ficar travada esperando por ele.
ESPERA_DO_LEMBRETE :: 2 * time.Second
SOM_DO_LEMBRETE :: "Glass"

// Os textos vão dentro de um script AppleScript entre aspas; por isso não
// podem ter aspas.
TEXTOS_DOS_LEMBRETES :: [Lembrete]string{
    .Almoco_Longo     = "O almoço já passou de 1 hora.",
    .Jornada_Completa = "Você completou as horas do dia.",
}

// Os itens do seletor seguem a ordem do enum Abono.
OPCOES_DO_ABONO :: "Sem marcação;Férias;Atestado;Folga compensada"
SELETOR_DE_ABONO :: rl.Rectangle{MARGEM + LARGURA_BOTAO + ESPACO_BOTAO, LINHA_DOS_BOTOES, LARGURA_BOTAO, ALTURA_BOTAO}
COR_DIA_MARCADO :: rl.BLUE

NOMES_DOS_ABONOS :: [Abono]string{
    .Nenhum           = "",
    .Ferias           = "Férias",
    .Atestado         = "Atestado",
    .Folga_Compensada = "Folga compensada",
}

EXTENSAO_ARQUIVO :: ".json"
TAMANHO_NOME_ARQUIVO :: len("AAAA-MM-DD") + len(EXTENSAO_ARQUIVO)

FPS :: 60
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
ESPACO_PEQUENO :: 10
LARGURA_SETA :: 44
LARGURA_SPINNER :: 120
LARGURA_BOTAO_EDICAO :: 130
BOTAO_ANTERIOR :: rl.Rectangle{MARGEM, LINHA_DOS_BOTOES, LARGURA_SETA, ALTURA_BOTAO}
BOTAO_PROXIMO :: rl.Rectangle{BOTAO_ANTERIOR.x + LARGURA_SETA + ESPACO_PEQUENO, LINHA_DOS_BOTOES, LARGURA_SETA, ALTURA_BOTAO}
SPINNER_HORA :: rl.Rectangle{BOTAO_PROXIMO.x + LARGURA_SETA + ESPACO_BOTAO, LINHA_DOS_BOTOES, LARGURA_SPINNER, ALTURA_BOTAO}
SPINNER_MINUTO :: rl.Rectangle{SPINNER_HORA.x + LARGURA_SPINNER + ESPACO_PEQUENO, LINHA_DOS_BOTOES, LARGURA_SPINNER, ALTURA_BOTAO}
BOTAO_OK :: rl.Rectangle{SPINNER_MINUTO.x + LARGURA_SPINNER + ESPACO_BOTAO, LINHA_DOS_BOTOES, LARGURA_BOTAO_EDICAO, ALTURA_BOTAO}
BOTAO_CANCELAR :: rl.Rectangle{BOTAO_OK.x + LARGURA_BOTAO_EDICAO + ESPACO_PEQUENO, LINHA_DOS_BOTOES, LARGURA_BOTAO_EDICAO, ALTURA_BOTAO}

SEM_DESTAQUE :: -1
ULTIMO_HORARIO_DO_DIA :: Hora{23, 59, 59}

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

NOMES_DAS_PAUSAS :: [Tipo_Pausa]string{
    .Almoco = "Almoço",
    .Parada = "Parada",
}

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

Hora :: struct {
    hora, minuto, segundo: int
}

Data :: struct {
    ano, mes, dia: int
}

Dia_Do_Ano :: struct {
    mes, dia: int
}

// Dia sem batidas que não é falta. Férias e atestado não esperam horas; a
// folga compensada espera, e por isso gasta as horas do banco.
Abono :: enum {
    Nenhum,
    Ferias,
    Atestado,
    Folga_Compensada,
}

Lembrete :: enum {
    Almoco_Longo,
    Jornada_Completa,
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

Jornada :: struct {
    estado: Estado,
    entrada, saida: Hora,
    pausas: [dynamic]Pausa,
    abono: Abono,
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

Edicao :: struct {
    ativa: bool,
    indice: int,

    // Como a jornada estava antes de editar, para o Cancelar voltar a ela.
    copia: Jornada,
}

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

// Uma fonte por tamanho usado, para o texto sair nítido, sem escala. Ficam
// globais como a fonte do raygui (GuiSetFont): são carregadas uma vez no
// início e não precisam passar por todos os procedimentos de desenho.
fonte_texto: rl.Font
fonte_pequena: rl.Font

Dia_Do_Relatorio :: struct {
    data: Data,
    jornada: Jornada,
    trabalhados, carga, saldo: int,
    eh_hoje: bool,
}

Visao_Jornada :: struct {
    titulo: cstring,
    agora: Hora,
    carga: int,
    marca_destacada: int,
    cor_destaque: rl.Color,
}

get_tempo_local :: proc() -> ^libc.tm {

    agora: libc.time_t
    agora = libc.time(nil)

    return libc.localtime(&agora)
}

get_hora_atual :: proc() -> Hora {

    local: ^libc.tm
    local = get_tempo_local()

    return Hora{int(local.tm_hour), int(local.tm_min), int(local.tm_sec)}
}

get_data_atual :: proc() -> Data {

    local: ^libc.tm
    local = get_tempo_local()

    // O tm conta os anos a partir de 1900 e os meses a partir de 0.
    return Data{int(local.tm_year) + 1900, int(local.tm_mon) + 1, int(local.tm_mday)}
}

hora_texto :: proc(h: Hora) -> string {
    return fmt.tprintf("%02d:%02d:%02d",
                       h.hora,
                       h.minuto,
                       h.segundo)
}

em_segundos :: proc(h: Hora) -> int {
    return h.hora * SEGUNDOS_POR_HORA + h.minuto * SEGUNDOS_POR_MINUTO + h.segundo
}

hora_de_segundos :: proc(segundos: int) -> Hora {
    return Hora{segundos / SEGUNDOS_POR_HORA,
                segundos % SEGUNDOS_POR_HORA / SEGUNDOS_POR_MINUTO,
                segundos % SEGUNDOS_POR_MINUTO}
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

data_texto :: proc(d: Data) -> string {
    return fmt.tprintf("%02d/%02d/%04d",
                       d.dia,
                       d.mes,
                       d.ano)
}

caminho_do_dia :: proc(pasta: string, d: Data) -> string {
    return fmt.tprintf("%s/%04d-%02d-%02d%s",
                       pasta,
                       d.ano,
                       d.mes,
                       d.dia,
                       EXTENSAO_ARQUIVO)
}

dias_no_mes :: proc(ano, mes: int) -> int {

    ultimo, erro := datetime.last_day_of_month(ano, i8(mes))
    fmt.assertf(erro == nil, "mes invalido: %d/%d", mes, ano)

    return int(ultimo)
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

limpar_jornada :: proc(jornada: ^Jornada) {
    delete(jornada.pausas)
    jornada^ = {}
}

// Grava num arquivo temporário e só depois troca pelo definitivo, para que uma
// queda no meio da gravação não corrompa o dia já salvo.
salvar_jornada :: proc(jornada: Jornada, caminho: string) {

    dados, erro_json := json.marshal(jornada,
                                     {pretty = true, use_enum_names = true},
                                     context.temp_allocator)
    if erro_json != nil {
        fmt.eprintln("Erro ao gerar o JSON da jornada:", erro_json)
        return
    }

    temporario: string
    temporario = fmt.tprintf("%s.tmp", caminho)

    erro := os.write_entire_file(temporario, dados)
    if erro != nil {
        fmt.eprintln("Erro ao gravar", temporario, "-", erro)
        return
    }

    erro = os.rename(temporario, caminho)
    if erro != nil {
        fmt.eprintln("Erro ao renomear", temporario, "para", caminho, "-", erro)
    }
}

carregar_jornada :: proc(caminho: string, jornada: ^Jornada) -> bool {

    dados, erro := os.read_entire_file(caminho, context.temp_allocator)
    if erro != nil {
        fmt.eprintln("Erro ao ler", caminho, "-", erro)
        return false
    }

    erro_json := json.unmarshal(dados, jornada)
    if erro_json != nil {
        fmt.eprintln("Erro ao ler o JSON de", caminho, "-", erro_json)
        return false
    }

    return true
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

data_como_numero :: proc(d: Data) -> int {
    return d.ano * 10000 + d.mes * 100 + d.dia
}

eh_feriado :: proc(d: Data) -> bool {

    for feriado in FERIADOS_FIXOS {
        if feriado.mes == d.mes && feriado.dia == d.dia {
            return true
        }
    }

    return false
}

dia_da_semana :: proc(d: Data) -> time.Weekday {
    return time.weekday(time.datetime_to_time(d.ano, d.mes, d.dia, 0, 0, 0))
}

carga_do_dia :: proc(d: Data) -> int {

    if eh_feriado(d) {
        return 0
    }

    cargas := CARGA_POR_DIA_DA_SEMANA
    return cargas[dia_da_semana(d)]
}

carga_com_abono :: proc(d: Data, abono: Abono) -> int {

    if abono == .Ferias || abono == .Atestado {
        return 0
    }

    return carga_do_dia(d)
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

    return carga_do_dia(d) > 0
}

data_do_arquivo :: proc(nome: string) -> (d: Data, ok: bool) {

    if len(nome) != TAMANHO_NOME_ARQUIVO || !strings.has_suffix(nome, EXTENSAO_ARQUIVO) {
        return
    }

    d.ano = strconv.parse_int(nome[0:4], 10) or_return
    d.mes = strconv.parse_int(nome[5:7], 10) or_return
    d.dia = strconv.parse_int(nome[8:10], 10) or_return

    return d, true
}

// Devolve Data{} quando ainda não há nenhum dia salvo.
primeiro_dia_registrado :: proc(pasta: string) -> Data {

    arquivos, erro := os.read_all_directory_by_path(pasta, context.temp_allocator)
    if erro != nil {
        fmt.eprintln("Erro ao ler a pasta", pasta, "-", erro)
        return {}
    }

    primeiro: Data

    for arquivo in arquivos {
        d, ok := data_do_arquivo(arquivo.name)
        if !ok {
            continue
        }

        if primeiro == (Data{}) || data_como_numero(d) < data_como_numero(primeiro) {
            primeiro = d
        }
    }

    return primeiro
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
                calendario.saldo_dias_anteriores -= carga_do_dia(data)
            }
            continue
        }

        jornada: Jornada
        if !carregar_jornada(caminho_do_dia(ponto.pasta, data), &jornada) {
            continue
        }

        carga: int
        carga = carga_com_abono(data, jornada.abono)

        trabalhados: int
        trabalhados = segundos_trabalhados(jornada, ultima_marcacao(jornada))

        calendario.trabalhadas_dias_anteriores += trabalhados
        calendario.extras_dias_anteriores += horas_extras(trabalhados, carga)
        calendario.saldo_dias_anteriores += trabalhados - carga
        limpar_jornada(&jornada)
    }
}

// Os dias com registro e as faltas do mês mostrado no calendário, até hoje.
// Hoje entra com as horas até agora, do mesmo jeito que no resumo da tela.
dias_do_relatorio :: proc(ponto: ^Ponto) -> [dynamic]Dia_Do_Relatorio {

    dias: [dynamic]Dia_Do_Relatorio

    for dia in 1..=dias_no_mes(ponto.calendario.ano, ponto.calendario.mes) {
        item: Dia_Do_Relatorio
        item = Dia_Do_Relatorio{data = Data{ponto.calendario.ano, ponto.calendario.mes, dia}}
        item.carga = carga_do_dia(item.data)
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

        item.carga = carga_com_abono(item.data, item.jornada.abono)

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

almoco_passou_do_limite :: proc(jornada: Jornada, agora: Hora) -> bool {

    if jornada.estado != .Em_Pausa || len(jornada.pausas) == 0 {
        return false
    }

    pausa: Pausa
    pausa = jornada.pausas[len(jornada.pausas) - 1]

    if pausa.tipo != .Almoco {
        return false
    }

    return em_segundos(agora) - em_segundos(pausa.inicio) >= LIMITE_ALMOCO
}

// Continua valendo nas pausas depois de completar as horas, para não avisar de
// novo a cada volta do café.
completou_as_horas :: proc(jornada: Jornada, agora: Hora, carga: int) -> bool {

    if jornada.estado == .Encerrada || carga == 0 {
        return false
    }

    return segundos_trabalhados(jornada, agora) >= carga
}

lembretes_de_agora :: proc(jornada: Jornada, agora: Hora, carga: int) -> bit_set[Lembrete] {

    lembretes: bit_set[Lembrete]

    if almoco_passou_do_limite(jornada, agora) {
        lembretes += {.Almoco_Longo}
    }

    if completou_as_horas(jornada, agora, carga) {
        lembretes += {.Jornada_Completa}
    }

    return lembretes
}

// Notificação do macOS, que aparece mesmo com a janela atrás de outras.
mostrar_notificacao :: proc(texto: string) {

    when ODIN_OS != .Darwin {
        fmt.println("Lembrete:", texto)
        return
    }

    script: string
    script = fmt.tprintf(`display notification "%s" with title "%s" sound name "%s"`, texto, TITLE, SOM_DO_LEMBRETE)

    processo, erro := os.process_start({command = []string{"osascript", "-e", script}})
    if erro != nil {
        fmt.eprintln("Erro ao mostrar o lembrete -", erro)
        return
    }

    _, erro = os.process_wait(processo, ESPERA_DO_LEMBRETE)
    if erro == nil {
        return
    }

    fmt.eprintln("O lembrete nao respondeu e foi cancelado -", erro)
    _ = os.process_kill(processo)
    _, _ = os.process_wait(processo)
}

atualizar_lembretes :: proc(ponto: ^Ponto) {

    ativos: bit_set[Lembrete]
    ativos = lembretes_de_agora(ponto.jornada_hoje, get_hora_atual(), carga_com_abono(ponto.hoje, ponto.jornada_hoje.abono))

    textos := TEXTOS_DOS_LEMBRETES

    for lembrete in ativos - ponto.lembretes_ativos {
        mostrar_notificacao(textos[lembrete])
    }

    ponto.lembretes_ativos = ativos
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
        if cor == rl.BLACK && !pausa.terminada && almoco_passou_do_limite(jornada, visao.agora) {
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
        carga = carga_com_abono(ponto.dia_visto, jornada.abono),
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

saldo_texto :: proc(segundos: int) -> string {

    if segundos < 0 {
        return fmt.tprintf("-%s", hora_texto(hora_de_segundos(-segundos)))
    }

    return fmt.tprintf("+%s", hora_texto(hora_de_segundos(segundos)))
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
        carga_de_hoje = carga_com_abono(ponto.hoje, ponto.jornada_hoje.abono)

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
