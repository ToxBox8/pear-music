#!/usr/bin/env python3
"""Logos de terceros (docs/legal/marcas-terceros.md): de los SVG OFICIALES de shared/design/marcas-terceros/ a vectores de
Android, copiando el trazado tal cual (viewBox, `d` y la regla de relleno). Nada se dibuja ni se retoca a mano: si una
marca publica una versión nueva, se cambia su SVG y se vuelve a ejecutar.

    python3 shared/design/gen_marcas.py          # escribe apps/android/app/src/main/res/drawable/marca_*.xml
    python3 shared/design/gen_marcas.py --check  # sólo comprueba que están al día (sale con 1 si no)
"""
import hashlib
import re
import sys
from pathlib import Path

RAIZ = Path(__file__).resolve().parents[2]
ORIGEN = RAIZ / "shared/design/marcas-terceros"
DESTINO = RAIZ / "apps/android/app/src/main/res/drawable"

# drawable → (SVG oficial, color de relleno del propio archivo). Negro para fondos claros, blanco para oscuros: lo que
# dice cada guía (Apple Music Identity Guidelines, «Black icon / White icon»; Spotify Design Guidelines).
MARCAS = {
    "marca_apple_music_negro": ("Apple_Music_Icon_blk_sm_073120.svg", "#FF000000"),
    "marca_apple_music_blanco": ("Apple_Music_Icon_wht_sm_073120.svg", "#FFFFFFFF"),
    # Las de color (bloque N): `None` = los colores del propio SVG, sin tocar.
    "marca_apple_music_color": ("Apple_Music_Icon_RGB_sm_073120.svg", None),
    "marca_spotify_verde": ("Spotify_Primary_Logo_Green_RGB.svg", None),
    "marca_spotify_negro": ("Spotify_Primary_Logo_Black_RGB.svg", "#FF000000"),
    "marca_spotify_blanco": ("Spotify_Primary_Logo_White_RGB.svg", "#FFFFFFFF"),
}


def argb(hexa: str) -> str:
    return "#FF" + hexa.lstrip("#").upper()


def degradados(texto: str) -> dict:
    """Los `<linearGradient>` del SVG en coordenadas del dibujo: id → (x1, y1, x2, y2, [(posición, color)])."""
    salida = {}
    for attrs, dentro in re.findall(r"<linearGradient\b([^>]*)>(.*?)</linearGradient>", texto, re.S):
        a = dict(re.findall(r'([\w:]+)="([^"]*)"', attrs))
        if a.get("gradientUnits") != "userSpaceOnUse":
            raise SystemExit("degradado que este script no copia")
        m = [1, 0, 0, 1, 0, 0]
        if "gradientTransform" in a:
            m = [float(v) for v in re.fullmatch(r"matrix\(([^)]+)\)", a["gradientTransform"]).group(1).split()]
        def punto(x, y):
            return m[0] * x + m[2] * y + m[4], m[1] * x + m[3] * y + m[5]
        paradas = [(float(o), argb(c)) for o, c in re.findall(r'offset="([^"]+)"\s+style="stop-color:(#[0-9A-Fa-f]{6})"', dentro)]
        if len(paradas) < 2:
            raise SystemExit("degradado sin colores")
        salida[a["id"]] = (*punto(float(a["x1"]), float(a["y1"])), *punto(float(a["x2"]), float(a["y2"])), paradas)
    return salida


def camino(relleno, par: str, d: str) -> list[str]:
    """Un `<path>` con un color plano o con el degradado del archivo."""
    if isinstance(relleno, str):
        return [f'    <path android:fillColor="{relleno}" android:fillType="{par}" android:pathData="{d}" />']
    x1, y1, x2, y2, paradas = relleno
    return [
        f'    <path android:fillType="{par}" android:pathData="{d}">',
        '        <aapt:attr name="android:fillColor">',
        f'            <gradient android:type="linear" android:startX="{x1:g}" android:startY="{y1:g}" android:endX="{x2:g}" android:endY="{y2:g}">',
        *(f'                <item android:offset="{o:g}" android:color="{c}" />' for o, c in paradas),
        "            </gradient>",
        "        </aapt:attr>",
        "    </path>",
    ]


def vector(nombre: str, archivo: str, color: str | None) -> str:
    texto = (ORIGEN / archivo).read_text(encoding="utf-8")
    # Sin parser XML (son archivos de fuera): sólo se leen el viewBox, los `d` y el estilo, y se exige que no haya
    # nada más que dibuje (ni <image>, ni <use>, ni transformaciones) para no copiar algo a medias.
    if re.search(r"<(image|use|polygon|rect|circle|ellipse|line|polyline|text)\b|\btransform=", texto):
        raise SystemExit(f"{archivo}: tiene piezas que este script no copia")
    x, y, w, h = (float(v) for v in re.search(r'viewBox="([^"]+)"', texto).group(1).split())
    if x or y:
        raise SystemExit(f"{archivo}: viewBox que no empieza en 0 0")
    caminos = re.findall(r'<path\b[^>]*?\sd="([^"]+)"', texto, re.S)
    if not caminos:
        raise SystemExit(f"{archivo}: sin <path>")
    # La regla de relleno: la del estilo del archivo (Apple usa evenodd); si no dice nada, la de SVG (nonzero).
    estilo = " ".join(re.findall(r"<style[^>]*>(.*?)</style>", texto, re.S))
    par = "evenOdd" if "evenodd" in estilo else "nonZero"
    # De qué color va cada trazado: el fijo de la lista o, en los de color, el de su clase en el propio archivo.
    rellenos = [color] * len(caminos)
    if color is None:
        grados = degradados(texto)
        clases = {n: re.search(r"fill:\s*([^;}]+)", c).group(1) for n, c in re.findall(r"\.([\w-]+)\s*\{([^}]*)\}", estilo)}
        rellenos = []
        for etiqueta in re.findall(r"<path\b[^>]*>", texto, re.S):
            f = clases[re.search(r'\bclass="([^"]+)"', etiqueta).group(1)]
            ref = re.fullmatch(r"url\(#([^)]+)\)", f)
            rellenos.append(grados[ref.group(1)] if ref else argb(f))
    aapt = ' xmlns:aapt="http://schemas.android.com/aapt"' if any(not isinstance(r, str) for r in rellenos) else ""
    huella = hashlib.sha256((ORIGEN / archivo).read_bytes()).hexdigest()
    lineas = [
        '<?xml version="1.0" encoding="utf-8"?>',
        f"<!-- GENERADO por shared/design/gen_marcas.py desde shared/design/marcas-terceros/{archivo}",
        f"     (sha256 {huella}). No se edita a mano: logo oficial, ver docs/legal/marcas-terceros.md. -->",
        '<vector xmlns:android="http://schemas.android.com/apk/res/android"' + aapt,
        f'    android:width="{w / max(w, h) * 24:.2f}dp" android:height="{h / max(w, h) * 24:.2f}dp"',
        f'    android:viewportWidth="{w:g}" android:viewportHeight="{h:g}">',
    ]
    for c, relleno in zip(caminos, rellenos, strict=True):
        lineas += camino(relleno, par, re.sub(r"\s+", " ", c).strip())
    lineas.append("</vector>")
    return "\n".join(lineas) + "\n"


def main() -> int:
    comprobar = "--check" in sys.argv
    mal = 0
    for nombre, (archivo, color) in MARCAS.items():
        nuevo = vector(nombre, archivo, color)
        destino = DESTINO / f"{nombre}.xml"
        if comprobar:
            if not destino.exists() or destino.read_text(encoding="utf-8") != nuevo:
                print(f"desfasado: {destino.relative_to(RAIZ)}")
                mal = 1
        else:
            destino.write_text(nuevo, encoding="utf-8")
            print(f"escrito: {destino.relative_to(RAIZ)}")
    return mal


if __name__ == "__main__":
    sys.exit(main())
