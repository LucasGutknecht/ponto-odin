// Gera o ícone do app (macos/icone.png). Rodar da raiz do projeto:
//     odin run macos/icone
package gerar_icone

import "core:fmt"
import "core:math"
import rl "vendor:raylib"

ARQUIVO :: "macos/icone.png"
TAMANHO :: 1024

// Desenha no dobro do tamanho e reduz no fim, para as bordas saírem suaves:
// a textura de desenho não tem antisserrilhado.
ESCALA :: 2
LADO :: TAMANHO * ESCALA

// Proporções da grade de ícones do macOS: o quadrado ocupa ~80% do ícone.
MARGEM_DO_QUADRADO :: 100 * ESCALA
ARREDONDAMENTO :: 0.45

RAIO_DO_MOSTRADOR :: 300 * ESCALA
DISTANCIA_DAS_MARCAS :: 255 * ESCALA
RAIO_DAS_MARCAS :: 18 * ESCALA
COMPRIMENTO_HORAS :: 150 * ESCALA
COMPRIMENTO_MINUTOS :: 200 * ESCALA
ESPESSURA_PONTEIRO :: 34 * ESCALA
RAIO_DO_CENTRO :: 30 * ESCALA

ROXO :: rl.Color{128, 0, 255, 255}
ROXO_ESCURO :: rl.Color{70, 0, 140, 255}

// 10h10, a hora clássica dos relógios de vitrine: os ponteiros abertos em V.
HORA_DO_ICONE :: 10
MINUTO_DO_ICONE :: 10

// O DrawCircleV do raylib usa poucos segmentos e o círculo grande sai
// facetado.
SEGMENTOS_DO_CIRCULO :: 256

desenhar_circulo :: proc(centro: rl.Vector2, raio: f32, cor: rl.Color) {
    rl.DrawCircleSector(centro, raio, 0, 360, SEGMENTOS_DO_CIRCULO, cor)
}

desenhar_ponteiro :: proc(centro: rl.Vector2, graus, comprimento: f32) {
    ponta := ponta_do_ponteiro(centro, graus, comprimento)
    rl.DrawLineEx(centro, ponta, ESPESSURA_PONTEIRO, ROXO_ESCURO)
    desenhar_circulo(ponta, ESPESSURA_PONTEIRO / 2, ROXO_ESCURO)
}

ponta_do_ponteiro :: proc(centro: rl.Vector2, graus, comprimento: f32) -> rl.Vector2 {
    radianos := graus * math.RAD_PER_DEG
    return centro + rl.Vector2{math.sin(radianos), -math.cos(radianos)} * comprimento
}

desenhar_icone :: proc() {

    centro := rl.Vector2{LADO / 2, LADO / 2}

    quadrado := rl.Rectangle{MARGEM_DO_QUADRADO, MARGEM_DO_QUADRADO, LADO - 2 * MARGEM_DO_QUADRADO, LADO - 2 * MARGEM_DO_QUADRADO}
    rl.DrawRectangleRounded(quadrado, ARREDONDAMENTO, 64, ROXO)
    desenhar_circulo(centro, RAIO_DO_MOSTRADOR, rl.WHITE)

    for hora in 0..<12 {
        desenhar_circulo(ponta_do_ponteiro(centro, f32(hora) * 30, DISTANCIA_DAS_MARCAS), RAIO_DAS_MARCAS, ROXO)
    }

    graus_das_horas: f32 = (HORA_DO_ICONE + MINUTO_DO_ICONE / 60.0) * 30
    graus_dos_minutos: f32 = MINUTO_DO_ICONE * 6

    desenhar_ponteiro(centro, graus_das_horas, COMPRIMENTO_HORAS)
    desenhar_ponteiro(centro, graus_dos_minutos, COMPRIMENTO_MINUTOS)
    desenhar_circulo(centro, RAIO_DO_CENTRO, ROXO_ESCURO)
}

main :: proc() {
    rl.SetConfigFlags({.WINDOW_HIDDEN})
    rl.InitWindow(100, 100, "icone")
    defer rl.CloseWindow()

    alvo := rl.LoadRenderTexture(LADO, LADO)
    defer rl.UnloadRenderTexture(alvo)

    rl.BeginTextureMode(alvo)
    rl.ClearBackground(rl.BLANK)
    desenhar_icone()
    rl.EndTextureMode()

    imagem := rl.LoadImageFromTexture(alvo.texture)
    defer rl.UnloadImage(imagem)

    // O OpenGL guarda a textura de cabeça para baixo.
    rl.ImageFlipVertical(&imagem)
    rl.ImageResize(&imagem, TAMANHO, TAMANHO)

    if !rl.ExportImage(imagem, ARQUIVO) {
        fmt.eprintln("Erro ao gravar", ARQUIVO)
        return
    }

    fmt.println("Icone gravado em", ARQUIVO)
}
