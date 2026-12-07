# 06 · Pantallas

Cada pantalla corresponde a un tablero del lienzo de diseño. **Criterios de aceptación (CA)** = lo que los tests verifican. **Keys** = `PvKeys` que usan los E2E.

## 0 · Bienvenida ✅
`/onboarding` · `features/onboarding/` · solo la primera vez.
- Cuatro escenas: la foto que guarda un secreto (mascota curiosa) → escribir y desaparecer (tímida) → elegir candado (reposo) → revelar (feliz).
- Indicador de progreso de 4 segmentos; "Saltar" siempre visible.
- **CA:** Siguiente avanza una escena; al final "Esconder mi primer secreto" abre Esconder imagen y "Ir al prisma" va al inicio; Saltar va al inicio; terminar marca `onboardingDone`.
- **Keys:** `onboarding`, `onboarding-next`, `onboarding-skip`, `onboarding-start`.

## 1 · Prisma (inicio) ✅
`/` · `features/home/`.
- Encabezado simétrico: logo PIXELVAULT + botón Conectar.
- Centro: el prisma con halo de 36 píxeles en órbita (ambiental). Tocar el prisma abre tres pétalos: imagen, audio, video. Solo imagen está disponible; los otros dicen "Pronto".
- Hasta 4 secretos sin abrir orbitan en las diagonales; tocar uno lo revela.
- La mascota flota bajo el prisma.
- Abajo: Revelar y Bóveda.
- **CA:** prisma → pétalo imagen abre `/hide/image`; Bóveda abre `/vault`; Conectar abre "Muy pronto".
- **Keys:** `home`, `prism`, `petal-image|audio|video`, `home-reveal`, `home-vault`, `home-connect`.

## 2 · Esconder ✅ (imagen)
`/hide/:format` · `features/hide/`. **Tres gestos, sin formularios.**
1. **Escribir.** Campo de texto y "Te quedan N letras" (capacidad real del motor). Sin texto, o pasado de la capacidad, no se avanza.
2. **Girar el candado.** Carrusel circular ‹ › con Libre, Clave, Solo para, Tiempo, Partes. Los no disponibles se ven pero dicen "· pronto" y no dejan avanzar. Clave pide **pista** (se ve sin abrir) y **respuesta**.
3. **Mantener para sellar.** El texto se codifica letra a letra mientras mantienes; la vista previa se ilumina en ondas; la mascota se desvanece. Si sueltas, se pausa.
- **Sellado:** "Se ve igual que antes, pero ahora guarda tu secreto." Botones Ver en la bóveda / Volver al prisma. El resultado entra a la bóveda como "Tú".
- **CA:** mensaje vacío o largo bloquea; Clave sin respuesta bloquea; sellar llama al motor una vez; error de capacidad muestra "El mensaje no cabe en este archivo.".
- **Keys:** `hide`, `hide-message`, `hide-next`, `lock-prev`, `lock-next`, `lock-name`, `lock-hint`, `lock-password`, `seal-hold`, `sealed`, `sealed-home`.

## 3 · Revelar ✅ (imagen) · 4 audio ⏳ · 5 video ⏳
`/reveal/:id` · `features/reveal/`.
- Al entrar, el motor inspecciona: si es Clave, muestra "Pista: …", el campo de clave y Abrir. Clave errónea: "Esa no es la clave.".
- **Mantener para revelar** recorre 4 fases solapadas con barra de pasos, contador real y una frase:

| Fase | Ventana de `p` | Contador | Imagen · Audio · Video |
|---|---|---|---|
| 1 | 0,00–0,24 | Bloque n de N | Escanear · Escuchar · Leer |
| 2 | 0,20–0,48 | Bits n de N | Extraer · Separar · Apilar |
| 3 | 0,46–0,70 | Bytes reparados | Reparar |
| 4 | 0,68–0,96 | Letras n de N | Descifrar |

- **Honestidad:** la animación no pasa de `p = 0,68` hasta que el motor respondió. Nunca se muestra una letra que no se descifró.
- Al terminar: mensaje completo, la mascota brilla, "Ver otra vez".
- "!" explica las cuatro fases del formato.
- **CA:** sin clave correcta no hay mensaje; con la clave correcta, al mantener aparece el texto exacto; archivo sin secreto → "Este archivo no guarda ningún secreto.".
- **Keys:** `reveal`, `reveal-key`, `reveal-key-submit`, `reveal-error`, `reveal-hold`, `reveal-message`, `reveal-replay`.

## 6 · Bóveda ✅
`/vault` · `features/vault/`. **Un mural**, no una lista de archivos.
- Contadores: secretos y sin abrir. Cuadrícula de 2 columnas, más nuevo primero; los sin abrir llevan un punto de acento.
- Vacía: mascota dormida, "Aún no hay secretos aquí." y "Esconder uno".
- **CA:** tocar un elemento abre `/reveal/:id`; abrirlo lo marca como abierto.
- **Keys:** `vault`, `vault-item-<i>`, `vault-empty`.

## 7 · Conectar ⏳ · 8 Solicitud ⏳ · 9 Partes ⏳
Hoy muestran "Muy pronto" con la mascota curiosa (`coming-soon`).
- **Conectar:** QR en persona o invitar a distancia mandando un primer secreto. Intercambia claves públicas X25519.
- **Solicitud:** quien te mandó su primer secreto pide conexión; aceptas o no.
- **Partes:** juntar k de n partes Shamir en un celular para abrir.
