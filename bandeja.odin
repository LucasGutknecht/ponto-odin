package main

import "base:intrinsics"
import "core:fmt"
import NS "core:sys/darwin/Foundation"
import objc "core:sys/darwin/ObjectiveC"
import AK "vendor:darwin/AppKit"

NOME_DA_CLASSE_DO_ALVO :: "PontoAlvoDaBandeja"
SELETOR_DO_ITEM :: "escolheuItem:"
CLASSE_DO_DELEGADO_DO_GLFW :: "GLFWApplicationDelegate"
SELETOR_DE_ENCERRAR :: "applicationShouldTerminate:"

// Tipos dos métodos no formato do Objective-C: void(self, _cmd, sender) e
// NSUInteger(self, _cmd, sender).
TIPOS_DO_ITEM :: "v@:@"
TIPOS_DE_ENCERRAR :: "Q@:@"

// NSVariableStatusItemLength: a largura acompanha o ícone e o texto.
LARGURA_VARIAVEL :: -1

FPS_ESCONDIDO :: 10

SEM_PEDIDO :: -1
TAG_ABRIR :: len(Acao_Da_Jornada)
TAG_SAIR :: TAG_ABRIR + 1

// Nomes de SF Symbols, desenhados na cor da barra de menus.
SIMBOLOS_DOS_ESTADOS :: [Estado]string{
    .Nao_Iniciada = "clock",
    .Trabalhando = "play.circle",
    .Em_Pausa = "pause.circle",
    .Encerrada = "checkmark.circle",
}

NOMES_DOS_ESTADOS :: [Estado]string{
    .Nao_Iniciada = "Jornada não iniciada",
    .Trabalhando = "Trabalhando",
    .Em_Pausa = "Em pausa",
    .Encerrada = "Jornada encerrada",
}

// O AppKit avisa o clique numa procedure "c", que não tem como receber o
// Ponto: ela só anota a tag do item, e o laço principal atende o pedido.
item_pedido := SEM_PEDIDO

Bandeja :: struct {
    item: ^AK.StatusItem,
    menu: ^AK.Menu,
    alvo: objc.id,

    // O menu só é refeito quando o que ele mostra muda.
    mostrado: Resumo_Da_Bandeja,
    montada: bool,
}

// Em minutos, para o menu mudar no máximo uma vez por minuto.
Resumo_Da_Bandeja :: struct {
    estado: Estado,
    trabalhadas: int,
    faltam: int,
    extras: int,
    editando: bool,
}

Item_Do_Menu :: struct {
    titulo: string,
    tag: int,
    ativo: bool,
}

resumo_da_bandeja :: proc(ponto: ^Ponto, agora: Hora) -> Resumo_Da_Bandeja {

    jornada: Jornada
    jornada = ponto.jornada_hoje

    trabalhados: int
    trabalhados = segundos_trabalhados(jornada, agora)

    carga: int
    carga = carga_com_abono(ponto.hoje, jornada.abono, ponto.configuracao)

    return Resumo_Da_Bandeja{
        estado = jornada.estado,
        trabalhadas = trabalhados / SEGUNDOS_POR_MINUTO,
        faltam = max(0, carga - trabalhados) / SEGUNDOS_POR_MINUTO,
        extras = horas_extras(trabalhados, carga) / SEGUNDOS_POR_MINUTO,
        editando = ponto.edicao.ativa,
    }
}

horas_e_minutos :: proc(minutos: int) -> string {
    return fmt.tprintf("%02d:%02d", minutos / MINUTOS_POR_HORA, minutos % MINUTOS_POR_HORA)
}

// Antes de começar o dia, só o ícone; depois, as horas trabalhadas ao lado.
titulo_da_bandeja :: proc(resumo: Resumo_Da_Bandeja) -> string {

    if resumo.estado == .Nao_Iniciada {
        return ""
    }

    return fmt.tprintf(" %s", horas_e_minutos(resumo.trabalhadas))
}

// A situação do dia, que o menu mostra acima das ações.
linhas_do_resumo :: proc(resumo: Resumo_Da_Bandeja) -> [dynamic]string {

    nomes_dos_estados := NOMES_DOS_ESTADOS

    linhas: [dynamic]string
    linhas = make([dynamic]string, context.temp_allocator)

    if resumo.estado == .Nao_Iniciada {
        append(&linhas, nomes_dos_estados[.Nao_Iniciada])
    } else {
        append(&linhas, fmt.tprintf("%s · %s trabalhadas",
                                    nomes_dos_estados[resumo.estado],
                                    horas_e_minutos(resumo.trabalhadas)))
    }

    if resumo.faltam > 0 {
        append(&linhas, fmt.tprintf("Faltam %s", horas_e_minutos(resumo.faltam)))
    } else if resumo.extras > 0 {
        append(&linhas, fmt.tprintf("Extras +%s", horas_e_minutos(resumo.extras)))
    }

    if resumo.editando {
        append(&linhas, "Em edição na janela")
    }

    return linhas
}

pegar_item_pedido :: proc() -> int {

    tag: int
    tag = item_pedido

    item_pedido = SEM_PEDIDO
    return tag
}

atender_item_da_bandeja :: proc(ponto: ^Ponto, tag: int) -> (sair: bool) {

    switch tag {
    case SEM_PEDIDO:
        return false
    case TAG_ABRIR:
        mostrar_app()
        return false
    case TAG_SAIR:
        return true
    }

    if tag >= 0 && tag < len(Acao_Da_Jornada) {
        registrar_acao_de_hoje(ponto, Acao_Da_Jornada(tag))
    }

    return false
}

item_escolhido :: proc "c" (self: objc.id, seletor: objc.SEL, item: ^AK.MenuItem) {
    item_pedido = int(item->tag())
}

encerrar_agora :: proc "c" (self: objc.id, seletor: objc.SEL, app: objc.id) -> AK.ApplicationTerminateReply {
    return .Now
}

// O GLFW cancela todo pedido do Mac para encerrar o app (⌘Q, desligar, sair
// da conta) e só avisa a janela, que agora apenas se esconde. Sem esta troca, o
// Ponto nunca encerraria e travaria o desligamento. Encerrar na hora não perde
// nada, porque o dia é salvo a cada ação.
deixar_o_mac_encerrar :: proc() {

    delegado: objc.Class
    delegado = objc.objc_lookUpClass(CLASSE_DO_DELEGADO_DO_GLFW)

    seletor: objc.SEL
    seletor = objc.sel_registerName(SELETOR_DE_ENCERRAR)

    if delegado == nil || objc.class_getInstanceMethod(delegado, seletor) == nil {
        fmt.eprintln("Não achei", CLASSE_DO_DELEGADO_DO_GLFW, "- o ⌘Q vai só esconder a janela")
        return
    }

    objc.class_replaceMethod(delegado, seletor, auto_cast encerrar_agora, TIPOS_DE_ENCERRAR)
}

esconder_app :: proc() {
    AK.Application.sharedApplication()->hide(nil)
}

mostrar_app :: proc() {

    app: ^AK.Application
    app = AK.Application.sharedApplication()

    app->unhide(nil)
    app->activateIgnoringOtherApps(true)
}

app_escondido :: proc() -> bool {
    return AK.Application.sharedApplication()->isHidden()
}

// A cópia é do NSString: o texto do Odin pode ser liberado logo depois.
texto_do_mac :: proc(texto: string) -> ^NS.String {
    return NS.alloc(NS.String)->initWithBytes(raw_data(texto), NS.UInteger(len(texto)), NS.UTF8StringEncoding)
}

// Os itens do menu chamam um método deste objeto, que repassa a tag.
criar_alvo :: proc() -> objc.id {

    classe: objc.Class
    classe = objc.objc_allocateClassPair(objc.objc_lookUpClass("NSObject"), NOME_DA_CLASSE_DO_ALVO, 0)

    objc.class_addMethod(classe, objc.sel_registerName(SELETOR_DO_ITEM), auto_cast item_escolhido, TIPOS_DO_ITEM)
    objc.objc_registerClassPair(classe)

    return intrinsics.objc_send(objc.id, classe, "new")
}

criar_bandeja :: proc(bandeja: ^Bandeja) {

    bandeja.alvo = criar_alvo()
    bandeja.item = AK.StatusBar.systemStatusBar()->statusItemWithLength(LARGURA_VARIAVEL)
    bandeja.item->button()->setImagePosition(.Left)

    bandeja.menu = NS.alloc(AK.Menu)->initWithTitle(NS.AT("Ponto"))
    bandeja.menu->setAutoenablesItems(false)
    bandeja.item->setMenu(bandeja.menu)
}

atualizar_bandeja :: proc(bandeja: ^Bandeja, resumo: Resumo_Da_Bandeja) {

    if bandeja.montada && resumo == bandeja.mostrado {
        return
    }

    // O ícone do SF Symbol volta "autorelease"; fora do laço de eventos do
    // AppKit, sem um pool ele nunca seria liberado.
    NS.scoped_autoreleasepool()

    mostrar_icone(bandeja, resumo)
    montar_menu(bandeja, resumo)

    bandeja.mostrado = resumo
    bandeja.montada = true
}

mostrar_icone :: proc(bandeja: ^Bandeja, resumo: Resumo_Da_Bandeja) {

    simbolos_dos_estados := SIMBOLOS_DOS_ESTADOS
    nomes_dos_estados := NOMES_DOS_ESTADOS

    simbolo := texto_do_mac(simbolos_dos_estados[resumo.estado])
    defer simbolo->release()

    descricao := texto_do_mac(nomes_dos_estados[resumo.estado])
    defer descricao->release()

    titulo := texto_do_mac(titulo_da_bandeja(resumo))
    defer titulo->release()

    botao: ^AK.StatusBarButton
    botao = bandeja.item->button()

    botao->setImage(AK.Image.imageWithSystemSymbolName_accessibilityDescription(simbolo, descricao))
    botao->setTitle(titulo)
}

montar_menu :: proc(bandeja: ^Bandeja, resumo: Resumo_Da_Bandeja) {

    acoes_do_estado := ACOES_DO_ESTADO
    nomes_das_acoes := NOMES_DAS_ACOES

    bandeja.menu->removeAllItems()

    for linha in linhas_do_resumo(resumo) {
        adicionar_item(bandeja, Item_Do_Menu{titulo = linha, tag = SEM_PEDIDO})
    }

    bandeja.menu->addItem(AK.MenuItem.separatorItem())

    for acao in acoes_do_estado[resumo.estado] {
        adicionar_item(bandeja, Item_Do_Menu{
            titulo = string(nomes_das_acoes[acao]),
            tag = int(acao),
            ativo = !resumo.editando,
        })
    }

    bandeja.menu->addItem(AK.MenuItem.separatorItem())

    adicionar_item(bandeja, Item_Do_Menu{titulo = "Abrir o Ponto", tag = TAG_ABRIR, ativo = true})
    adicionar_item(bandeja, Item_Do_Menu{titulo = "Sair", tag = TAG_SAIR, ativo = true})
}

adicionar_item :: proc(bandeja: ^Bandeja, dados: Item_Do_Menu) {

    titulo := texto_do_mac(dados.titulo)
    defer titulo->release()

    item := NS.alloc(AK.MenuItem)->initWithTitle(titulo, objc.sel_registerName(SELETOR_DO_ITEM), NS.AT(""))
    defer item->release()

    item->setTarget(bandeja.alvo)
    item->setTag(NS.Integer(dados.tag))
    item->setEnabled(dados.ativo)

    bandeja.menu->addItem(item)
}
