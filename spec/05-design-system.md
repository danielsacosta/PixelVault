# 05 · Sistema de diseño

Traducción en código de la hoja **"Marca y reglas"** del lienzo de diseño. Implementado en `app/lib/core/`.

## Esencia
- **Personalidad:** seria, precisa y discreta, con calidez en los detalles. Una herramienta bien hecha, no un juguete.
- <a id="voz"></a>**Voz:** frases cortas, en segunda persona. Cero jerga en la capa principal: *Esconder*, *Revelar*, *Clave*.
  - ✅ "Nadie ve el secreto hasta que tú lo decides."
  - ❌ "¡Wow! ¡Encripta tus fotos con IA!"
- **Sin pestañas.** Todo gira alrededor del prisma.
- **Botón "!"** (`InfoButton`): toda explicación (cómo funciona, qué hace un candado) vive en una hoja inferior. La pantalla queda limpia.

## Color (`PvColors`) — 90 % neutro
| Token | Hex | Uso |
|---|---|---|
| `bg` | `#0E0D12` | Fondo (grafito) |
| `grid` | `#1B1924` | Retícula de puntos del fondo |
| `surface1` | `#17151E` | Tarjetas y campos |
| `surface2` | `#1F1C29` | Íconos, celdas, botón secundario |
| `surface3` | `#2C2838` | Líneas, pistas de progreso |
| `ink` | `#EDEBF2` | Texto principal |
| `inkMuted` | `#A9A4B8` | Texto de apoyo |
| `accent` | `#A493FF` | **Único acento:** acción y "abierto" |
| `accentLight` / `accentDim` | `#C6BCFF` / `#6A5FB0` | Brillos y sombras del acento |
| `sand` | `#C9C2B0` | Ilustración y avisos suaves |

## Tipografía (`PvType`)
Una sola fuente pixelada: **DotGothic16** (OFL, `app/assets/fonts/`).
Escala: **28 · 24 · 20 · 17 · 15 · 14** (`display`, `title`, `heading`, `body`, `label`, `caption`).
**Sin microtextos:** nada por debajo de 14 px, sin mayúsculas diminutas. La jerarquía va con tamaño y color.

## Espacio (`PvSpace`)
`xs 4 · s 8 · m 12 · l 20 · xl 28` · objetivo táctil mínimo `touch 44`.

## El píxel como firma
- **Esquinas en escalón** de 4 px (`PixelClipper`, `PixelBox`). Nada de radios curvos.
- **Íconos** en retícula 8×8, sin curvas ni contornos (`PixelIcons`).
- **Logo:** prisma 5×5 en escalera; la diagonal de luz es el mensaje que se separa de la imagen.

## Widgets atómicos (`core/design/widgets/`)
| Widget | Para qué |
|---|---|
| `PixelBox` | Caja base con esquinas en escalón |
| `PvButton` | Botón primario/secundario, 60/52 px de alto, etiqueta en una línea |
| `HoldButton` | Mantener para actuar; expone progreso continuo |
| `BackSquare` | Volver |
| `IconSquare` | Acción secundaria de 44×44 con un ícono (compartir, borrar) |
| `InfoButton` + `showInfoSheet` | El "!" y su hoja inferior |
| `showConfirmSheet` | Confirmar algo que no se puede deshacer (borrar) |
| `PixelIcon` | Ícono 8×8 |
| `PvScaffold` | Fondo con retícula + área segura |

## <a id="movimiento"></a>Movimiento (`core/motion/`)
Se mueve al ritmo del dato: continuo, en orden y sin cortes.
1. **Una sola línea de tiempo.** Cada animación es función de un progreso `p ∈ [0,1]`. Las fases se solapan (`segment`).
2. **Cada cosa viene de algún lado.** Los bits salen del bloque leído, las letras de esos bytes.
3. **Curvas suaves** (`smooth`, `easeInOut`). Lo pixelado es la forma, no el movimiento.
4. **Duraciones:** revelar ≈ 9 s manteniendo, sellar ≈ 3,2 s, hojas y botones 300–500 ms.
5. **Mantener para actuar** (`HoldDriver`): acelera al mantener, frena suave al soltar, **nunca retrocede**.
6. **Tacto:** vibración corta por fase, clic seco al abrir (⏳).
7. **Modo prueba:** `--dart-define=PV_FAST_MOTION=true` acelera 8× y apaga los bucles ambientales para que los frames se asienten en E2E.

## La mascota
Un fantasmita de sábana en pixel art. Su nombre interno es **Vix**, solo para el equipo: **la app nunca muestra su nombre**.
- **Dibujo:** 24×20 en vista de tres cuartos. Contorno violeta oscuro `#4A3F78`, cuerpo niebla con pliegues lavanda y volumen suave hacia la derecha. **Sin mejillas ni boca:** todo lo dicen los ojos ovalados con brillo interior.
- **Estados** (`VixMood`):

| Estado | Cuándo |
|---|---|
| `idle` | En reposo, flotando bajo el prisma |
| `curious` | Llega algo nuevo, elegir candado, pantallas "pronto" |
| `shy` | Al sellar se desvanece |
| `shine` | Brilla con el mensaje abierto |
| `happy` | Celebrar: sellado, conectar, juntar partes |
| `sleep` | Bóveda vacía, nada nuevo |

- **Discreto:** aparece en momentos clave y nunca tapa contenido ni botones.
- **Firma:** cerrará los clips exportados de cada revelación (⏳).
- Implementación: `core/mascot/vix_sprite.dart` (sprite como datos + `CustomPainter`).
