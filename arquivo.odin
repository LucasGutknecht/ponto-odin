package main

import "core:encoding/json"
import "core:fmt"
import "core:os"
import "core:strconv"
import "core:strings"

EXTENSAO_ARQUIVO :: ".json"
TAMANHO_NOME_ARQUIVO :: len("AAAA-MM-DD") + len(EXTENSAO_ARQUIVO)

caminho_do_dia :: proc(pasta: string, d: Data) -> string {
    return fmt.tprintf("%s/%04d-%02d-%02d%s",
                       pasta,
                       d.ano,
                       d.mes,
                       d.dia,
                       EXTENSAO_ARQUIVO)
}

salvar_jornada :: proc(jornada: Jornada, caminho: string) {

    dados, erro_json := json.marshal(jornada,
                                     {pretty = true, use_enum_names = true},
                                     context.temp_allocator)
    if erro_json != nil {
        fmt.eprintln("Erro ao gerar o JSON da jornada:", erro_json)
        return
    }

    gravar_arquivo(caminho, dados)
}

// Não ter o arquivo já é o resultado esperado; só um erro de verdade falha.
apagar_arquivo :: proc(caminho: string) -> bool {

    if !os.exists(caminho) {
        return true
    }

    erro := os.remove(caminho)
    if erro != nil {
        fmt.eprintln("Erro ao apagar", caminho, "-", erro)
        return false
    }

    return true
}

// Grava num arquivo temporário e renomeia por cima do original: se a luz cair
// no meio, o arquivo antigo continua inteiro.
gravar_arquivo :: proc(caminho: string, dados: []byte) -> bool {

    temporario: string
    temporario = fmt.tprintf("%s.tmp", caminho)

    erro := os.write_entire_file(temporario, dados)
    if erro != nil {
        fmt.eprintln("Erro ao gravar", temporario, "-", erro)
        return false
    }

    erro = os.rename(temporario, caminho)
    if erro != nil {
        fmt.eprintln("Erro ao renomear", temporario, "para", caminho, "-", erro)
        return false
    }

    return true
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
