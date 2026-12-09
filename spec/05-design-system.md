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
Una sola fuente pixelada y proporcional: **Pixelify Sans** (OFL, `app/assets/fonts/`). Todo va en peso regular, fácil de leer; solo los contadores grandes (`display`) van en seminegrita. La jerarquía va con tamaño y color. Reemplazó a DotGothic16, que se veía alta y estirada ([ADR 0005](adr/0005-conexiones-solo-para-y-pagina.md)).
Escala: **28 · 24 · 20 · 17 · 15 · 14** (`display`, `title`, `heading`, `body`, `label`, `caption`). Interlineado en múltiplos de 4 (32 · 28 · 24 · 24 · 20 · 20) y espaciado de letra 0,2: el ritmo vertical cae en la retícula de 4 px.
**Sin microtextos:** nada por debajo de 14 px, sin mayúsculas diminutas. La jerarquía va con tamaño y color.

## Espacio (`PvSpace`)
`xs 4 · s 8 · m 12 · l 20 · xl 28` · objetivo táctil mínimo `touch 44`.

## El píxel como firma
- **Esquinas en escalón** de 4 px (`PixelClipper`, `PixelBox`). Nada de radios curvos.
- **Íconos** en retícula 8×8, sin curvas ni contornos (`PixelIcons`).
- **Logo:** prisma 5×5 en escalera; la diagonal de luz es el mensaje que se separa de la imagen.
  - **Ícono de Android:** el mismo prisma (blanco `ink` + escalones `accent`) sobre `bg`, ícono adaptativo vectorial (API 26+) y PNG por densidad. Se genera con `tool/gen_launcher_icon.py`; `test/core/launcher_icon_test.dart` verifica la geometría.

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
| `PvPage` + `PvHeader` | La página de cada pantalla (ver abajo) |
| `PvField` | Campo de texto de una o varias líneas |
| `PixelQr` | Código QR en módulos cuadrados, con zona tranquila |
| `StatusMark` | Ícono grande en una caja (vacío, error, buscando) |

## <a id="pagina"></a>Página (`PvPage`)
Toda pantalla es **una sola página** que se desplaza entera. Nunca hay un scroll dentro de un elemento, y nada queda fijo arriba ni abajo.
- **Orden:** encabezado (volver, título, acciones; una línea de 44 px), cuerpo (imagen, textos, campos) y, al final, los botones.
- **Si cabe, no se mueve nada:** el cuerpo ocupa el espacio que sobra y los botones quedan al pie de la pantalla.
- **Si no cabe:** se desplaza la página completa, con el encabezado y los botones adentro. La imagen tiene alto fijo y el texto se ve completo.
- **Con el teclado:** al escribir en un campo, la vista entera sube hasta que se ven el campo y los botones de abajo (sin tapar el campo).
- **Texto:** la app entera usa `PvType.body` por defecto, también en hojas y diálogos, así que nunca aparece el estilo de depuración de Flutter (subrayado amarillo).

## <a id="movimiento"></a>Movimiento (`core/motion/`)
Se mueve al ritmo del dato: continuo, en orden y sin cortes.
1. **Una sola línea de tiempo.** Cada animación es función de un progreso `p ∈ [0,1]`. Las fases se solapan (`segment`).
2. **Cada cosa viene de algún lado.** Los bits salen del bloque leído, las letras de esos bytes.
3. **Curvas suaves** (`smooth`, `easeInOut`). Lo pixelado es la forma, no el movimiento.
4. **Duraciones:** revelar ≈ 9 s manteniendo, sellar ≈ 3,2 s, hojas y botones 300–500 ms.
4b. **Sin cortes al sellar y revelar** (`CarrierView`, `CarrierPainter`): la foto se dibuja con una retícula de 16 columnas y cada frame es función de `p` (lo que llevas mantenido) y de un reloj continuo `t`, así que nunca se congela:
   - **Sellar:** un velo cubre la foto, un cabezal recorre los bloques en serpentina escribiendo bits que vuelan hacia ellos, y una franja diagonal cierra el sello.
   - **Revelar:** una línea escanea, los bits bajan, los bloques dañados se reparan y el texto se descifra desde el centro.
   - Mientras el motor trabaja, un bucle suave (`working`) sigue moviéndose; al terminar, un pulso cierra (`done`). Al soltar, frena suave y no retrocede.
4c. **Cada formato tiene su animación** (`CarrierKind`), dibujada con lo que el motor hace de verdad. Las fases, el ritmo y los trazos (`Strokes`) son los mismos; cambia el portador:
   - **Foto** (`CarrierPainter`): lo de arriba, sobre los bloques 8×8.
   - **Audio** (`SoundPainter`), sobre el espectrograma: se oscurece lo que no es voz y quedan enmarcadas las **tres bandas** donde va el mensaje (300–2 700 Hz), con su retículo punteado. Al sellar, un cabezal de reproducción recorre el tiempo; detrás, cada bloque sube o baja un poco (el bit lleva su energía al retículo) y los bits llegan en arco desde el texto. Uno de cada cuatro bloques es **piloto**: queda punteado en arena, sin tocar. Cierra una onda que recorre las bandas. Al revelar: Escuchar (cabezal con medidor de nivel), Separar (los pilotos se encienden y cada bloque suelta su bit), Reparar y Descifrar (desde el centro, las tres bandas se pliegan en una sola línea).
   - **Video** (`FilmPainter`), sobre el primer cuadro: una cinta con perforaciones pasa por una ventanilla. Uno de cada tres cuadros es portador: al cruzar la ventanilla, sus bloques se escriben en serpentina y queda marcado ■ (cuadro clave). Cuando el mensaje ya entró, el resto pasa marcado □ (predicho), como lo codifica el motor. Al revelar: Leer (la ventanilla escanea cada portador), Apilar (los portadores salen de la cinta y se apilan), Reparar y Descifrar (la pila se disuelve desde el centro).
4d. **Cargador** (`PreparingView`): mientras se abre el archivo elegido, el recuadro muestra un bucle propio del formato (la foto que se revela por bloques en una onda diagonal, niveles que suben y bajan bajo un cabezal, una cinta que rueda por su ventanilla) y una frase corta con tres puntos. No hay porcentaje inventado: dura lo que dura el trabajo.
5. **Mantener para actuar** (`HoldDriver`): acelera al mantener, frena suave al soltar, **nunca retrocede**.
6. **Tacto:** vibración corta por fase, clic seco al abrir (⏳).
6b. **Transiciones de estado** (como abrir el prisma): un solo `AnimationController` de 0 a 1 maneja todo, con fases solapadas (`segment`); se puede revertir en cualquier momento y cada elemento vuelve desde donde estaba.
7. **Modo prueba:** `--dart-define=PV_FAST_MOTION=true` acelera 8× y apaga los bucles ambientales para que los frames se asienten en E2E.

## Sin mascota
La mascota se quitó en M3: no aportaba valor ([ADR 0005](adr/0005-conexiones-solo-para-y-pagina.md)). Los estados vacíos y de error usan `StatusMark` con un ícono, y la animación de sellar y revelar es la protagonista.
