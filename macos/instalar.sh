#!/usr/bin/env bash
# Monta o Ponto.app em build/ e instala em /Applications.
# Rodar de novo depois de cada mudança para atualizar o app.
set -euo pipefail

RAIZ="$(cd "$(dirname "$0")/.." && pwd)"
CONSTRUCAO="$RAIZ/build"
APP="$CONSTRUCAO/Ponto.app"
DESTINO="/Applications/Ponto.app"
IDENTIFICADOR="local.ponto"
LSREGISTER="/System/Library/Frameworks/CoreServices.framework/Frameworks/LaunchServices.framework/Support/lsregister"

montar_icone() {
    local iconset="$CONSTRUCAO/icone.iconset"
    rm -rf "$iconset"
    mkdir -p "$iconset"

    for tamanho in 16 32 128 256 512; do
        local dobro=$((tamanho * 2))
        sips -z "$tamanho" "$tamanho" "$RAIZ/macos/icone.png" --out "$iconset/icon_${tamanho}x${tamanho}.png" > /dev/null
        sips -z "$dobro" "$dobro" "$RAIZ/macos/icone.png" --out "$iconset/icon_${tamanho}x${tamanho}@2x.png" > /dev/null
    done

    iconutil -c icns "$iconset" -o "$APP/Contents/Resources/icone.icns"
}

# Só substitui um Ponto.app que seja este app, nunca outro com o mesmo nome.
conferir_destino() {
    if [[ ! -e "$DESTINO" ]]; then
        return
    fi

    local existente
    existente="$(defaults read "$DESTINO/Contents/Info" CFBundleIdentifier 2> /dev/null || true)"

    if [[ "$existente" != "$IDENTIFICADOR" ]]; then
        echo "Erro: $DESTINO já existe e não é este app (identificador: '${existente}')." >&2
        exit 1
    fi
}

conferir_destino

rm -rf "$APP"
mkdir -p "$APP/Contents/MacOS" "$APP/Contents/Resources"

odin build "$RAIZ" -o:speed -vet -out:"$APP/Contents/MacOS/ponto"
cp "$RAIZ/macos/Info.plist" "$APP/Contents/Info.plist"
montar_icone

# Assinatura ad hoc: o macOS em Apple Silicon não abre app sem assinatura.
codesign --force --deep --sign - "$APP"

rm -rf "$DESTINO"
cp -R "$APP" "$DESTINO"

# Avisa o Launch Services, para o Spotlight e o Raycast acharem o app já.
"$LSREGISTER" -f "$DESTINO"

echo "Instalado em $DESTINO"
