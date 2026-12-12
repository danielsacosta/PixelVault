# 06 · Pantallas

Cada pantalla corresponde a un tablero del lienzo de diseño. **Criterios de aceptación (CA)** = lo que los tests verifican. **Keys** = `PvKeys` que usan los E2E.

**Reglas comunes:**
- Todas usan `PvPage` ([05 § Página](05-design-system.md#pagina)): la vista completa es una sola página que se desplaza entera, sin nada fijo y sin scroll dentro de elementos. Con el teclado abierto, la vista sube hasta mostrar el campo y sus botones.
- **Volver nunca falla:** `context.back()` regresa si hay algo detrás y, si no (la pantalla se abrió con `go` o `replace`), va al Prisma. El gesto atrás del sistema hace lo mismo y solo cierra la app desde el Prisma.

## 0 · Bienvenida ✅
`/onboarding` · `features/onboarding/` · solo la primera vez.
- Cuatro escenas, cada una con la animación real en bucle: la foto que guarda un secreto (quieta) → escribir y desaparecer (sellar) → elegir candado ("Libre, con clave, solo para alguien o con tiempo. En partes, pronto.") → revelar.
- Indicador de progreso de 4 segmentos; "Saltar" siempre visible.
- **CA:** Siguiente avanza una escena; al final "Esconder mi primer secreto" abre Esconder imagen y "Ir al prisma" va al inicio; Saltar va al inicio; terminar marca `onboardingDone`.
- **Keys:** `onboarding`, `onboarding-next`, `onboarding-skip`, `onboarding-start`.

## 1 · Prisma (inicio) ✅
`/` · `features/home/`.
- Encabezado simétrico: logo PIXELVAULT + botón Conectar, con un contador de solicitudes pendientes (`home-connect-badge`).
- Centro: el prisma con halo de 36 píxeles en órbita (ambiental). Tocar el prisma abre tres pétalos: imagen, audio y video. Cada uno abre Esconder con su formato.
- **Abrir y cerrar** es una sola animación continua (~0,76 s), reversible a mitad de camino sin saltos: el prisma toma aire y separa su diagonal de luz escalón por escalón, el halo se enciende con una onda que baja desde arriba, los secretos en órbita entran al prisma en espiral, los tres pétalos salen del centro uno tras otro, en curva y con una estela de píxeles, y se asientan con un leve rebote; los textos de abajo se cruzan con un fundido. Cada pétalo se puede tocar desde que va a mitad de su camino (nunca mientras se cierra).
- Hasta 4 secretos sin abrir orbitan en las diagonales; tocar uno lo revela.
- Abajo: Revelar y Bóveda.
- **CA:** prisma → pétalo imagen, audio o video abre `/hide/image|audio|video`; Revelar abre `/inbox`; Bóveda abre `/vault`; Conectar abre `/connect`. Los secretos en órbita dicen "Tuyo" o "Nuevo".
- **Keys:** `home`, `prism`, `petal-image|audio|video`, `home-reveal`, `home-vault`, `home-connect`, `home-connect-badge`.

## 2 · Esconder ✅ (imagen, audio y video)
`/hide/:format` · `features/hide/`. **Tres gestos, sin formularios.**
0. **El archivo.** El recuadro de arriba (alto fijo de 196 px; nunca se mueve con el texto) dice "Elegir foto", "Elegir audio" o "Elegir video", con su ícono. Al tocarlo se abre el selector de ese tipo y, ya elegido, pasa a decir "Cambiar …":
   - **Mientras se abre:** el recuadro muestra el cargador del formato ([05 § Movimiento](05-design-system.md#movimiento), 4d) y "Preparando la foto", "Leyendo el audio" o "Leyendo el video" (`hide-loading`).
   - **Foto:** se prepara en el motor (≤ 1280 px) y se ve en el recuadro.
   - **Audio:** se dibuja su **espectrograma** en bloques de píxeles (`Spectrogram`: tiempo a lo ancho, bandas graves abajo, más fuerte más brillante).
   - **Video:** se ve su primer cuadro.
   - Si no se puede leer: "No podemos abrir esa foto. Prueba con otra." / "No podemos abrir ese audio. Prueba con otro.". Demasiado largo (más de 10 minutos, en audio y en video): "Ese audio dura más de 10 minutos. Recórtalo y vuelve a intentar." / "Ese video dura más de 10 minutos. …".
1. **Escribir.** Campo de texto y "Te quedan N letras" (capacidad real del motor para esa foto, en bytes UTF-8, descontando la pista y la tarjeta del remitente). Si tienes nombre: "Va firmado como Ana.". Sin archivo: "Toca el recuadro para elegir la foto." (o "el audio", "el video"). Sin archivo, sin texto, o pasado de la capacidad, no se avanza.
2. **Girar el candado.** Carrusel circular ‹ › con Libre, Clave, Solo para, Tiempo, Partes. Los no disponibles se ven pero dicen "· pronto" y no dejan avanzar. Clave pide **pista** (se ve sin abrir) y **respuesta**. **Solo para** muestra tus conexiones como fichas; sin conexiones: "Primero conéctate con alguien: escanea su código." y un botón Conectar. Desde Conectar (`/hide/image?to=<id>`) llega con Solo para y la persona ya elegidos. **Tiempo** muestra cuatro fichas (1 minuto · 1 hora · 1 día · 1 semana; por defecto 1 hora) y "Quien lo abra espera 1 hora con la app abierta, en un celular como el tuyo. Nadie puede apurarlo.". El celular que sella mide su velocidad y la convierte en trabajo. Partes sigue "· pronto". Si el mensaje no cabe con el candado elegido, no se avanza.
3. **Mantener para sellar.** Animación continua propia de cada formato ([05 § Movimiento](05-design-system.md#movimiento), 4b–4c). En la foto: velo, cabezal en serpentina, bits que vuelan a los bloques y la franja que cierra. En el audio: las tres bandas de voz, el cabezal de reproducción y los pilotos. En el video: la cinta que pasa por la ventanilla y los cuadros clave. Si sueltas, se pausa sin retroceder; mientras el motor trabaja sigue moviéndose y dice "Guardando el mensaje dentro de la foto…" (o "del audio", "del video"). En el video agrega "Si el video es largo, tarda un poco más."
- **Sellado.** "Se ve igual que antes, pero ahora guarda tu secreto. Ya está en tu bóveda." (audio: "Suena igual que antes, …") o, con Solo para, "Solo el celular de Bea puede abrirlo.". El archivo sellado (PNG, WAV o MP4) entra a la bóveda como tuyo ("Para Bea"). Si el motor no logra que el clip lleve el mensaje: "Este audio no puede llevar este mensaje. Prueba con uno más corto o con otro audio.".
  - **Qué sobrevive:** una celda por app con ✓/✗ y un veredicto corto. Foto: WhatsApp, Telegram, Instagram, Archivo (Sobrevive · La achica · La comprime · Llega intacta). Audio y video: WhatsApp, Telegram, Archivo (Sobrevive · Lo achica · Lo comprime · Llega intacto). Debajo, "Donde no sobrevive, mándala como archivo." (o "mándalo"). Lo mide el motor de verdad; mientras mide dice "Probando cada app…". El "!" explica cómo se mide en ese formato.
  - Pie: **Compartir** (abre la hoja del sistema con el archivo) y una fila Guardar · Bóveda · Inicio. **Guardar** pregunta dónde guardarlo y confirma "Guardada. Compártela como archivo para que llegue intacta." (audio y video: "Guardado. Compártelo como archivo para que llegue intacto.").
- **Salir a mitad de camino:** si sales mientras el motor sella o mide, el secreto sellado igual queda en la bóveda y la app no falla.
- **CA:** sin archivo, mensaje vacío o largo bloquea; Clave sin respuesta bloquea; sellar llama al motor una vez; error de capacidad muestra "El mensaje no cabe en este archivo."; compartir y guardar entregan el mismo archivo (`.png`, `.wav`, `.mp4`) que guarda la bóveda; Tiempo sella con el trabajo que este celular hace en el tiempo elegido.
- **Keys:** `hide`, `hide-pick`, `hide-loading`, `hide-message`, `hide-next`, `lock-prev`, `lock-next`, `lock-name`, `lock-hint`, `lock-password`, `lock-to-<i>`, `lock-connect`, `lock-time-<i>`, `seal-hold`, `seal-tape` (el mensaje y su cinta de bits), `seal-count` ("Tu mensaje cifrado son N bits. Mantén para escribirlos." → "Bit i de N. Si sueltas, se pausa." → "Los N bits están dentro."), `sealed`, `survival-<canal>` (`whatsApp`, `telegram`, `instagram`, `direct`), `sealed-share`, `sealed-save`, `sealed-notice`, `sealed-vault`, `sealed-home`.

## 3 · Revelar ✅ (imagen, audio y video)
`/reveal/:id` · `features/reveal/`.
- El recuadro muestra la foto, el primer cuadro del video o el espectrograma del audio.
- Al entrar, el motor inspecciona: si es Clave, muestra "Pista: …", el campo de clave y Abrir. Clave errónea: "Esa no es la clave.".
- **Tiempo:** el celular hace el trabajo solo, con la animación en espera. Un bloque (`reveal-time`) dice "Abriendo con tiempo", el porcentaje, una barra y "Falta 40 minutos. Si sales, sigue donde quedó.". El progreso se guarda en la bóveda: al volver, sigue donde quedó. Al terminar, el bloque se va y se revela como cualquier otro.
- **Mantener para revelar** recorre 4 fases solapadas con barra de pasos, contador real y una frase:

| Fase | Ventana de `p` | Contador | Imagen · Audio · Video |
|---|---|---|---|
| 1 | 0,00–0,24 | Bloque n de N | Escanear · Escuchar · Leer |
| 2 | 0,20–0,48 | Bits n de N | Extraer · Separar · Apilar |
| 3 | 0,46–0,70 | Bytes reparados | Reparar |
| 4 | 0,68–0,96 | Letras n de N | Descifrar |

- **Honestidad:** la animación no pasa de `p = 0,68` hasta que el motor respondió. Nunca se muestra una letra que no se descifró.
- Animación continua propia de cada formato (foto: escaneo, bits que bajan, bloques que se reparan y texto que se descifra desde el centro; audio: escuchar, separar de los pilotos, reparar y plegar las bandas; video: leer en la ventanilla, apilar, reparar y disolver la pila); mientras espera al motor sigue en bucle y al terminar cierra con un pulso.
- Al terminar: mensaje completo y "Ver otra vez".
- "!" explica las cuatro fases del formato.
- **Origen** bajo la foto: "Tu secreto" / "Tu secreto para Bea" / "Te llegó un secreto" / **"De Ana" + Verificado** (Solo para: el motor probó que lo selló Ana) / "Firmado como Ana" (el nombre viene en la tarjeta, pero un candado Libre o Clave no lo prueba).
- Si quien lo mandó no es una conexión, al terminar aparece "Ana quiere conectar contigo" (`reveal-request`), que abre la Solicitud.
- Un Solo para que no es tuyo: "Este secreto es para otra persona.". Tu propia copia de un Solo para: "Lo sellaste para Bea. Solo su celular puede abrirlo.".
- Encabezado: volver, **Compartir** (otra vez el mismo archivo), **Borrar** y "!". Borrar pide confirmar: "Se borra de tu celular. Las copias que ya compartiste siguen existiendo.". Al confirmar, vuelve a la pantalla anterior.
- **CA:** sin clave correcta no hay mensaje; con la clave correcta, al mantener aparece el texto exacto; archivo sin secreto → "Este archivo no guarda ningún secreto."; borrar solo ocurre después de confirmar y quita el archivo del disco; Tiempo no abre antes de terminar el trabajo, y al salir y volver no lo empieza de nuevo.
- **Keys:** `reveal`, `reveal-key`, `reveal-key-submit`, `reveal-error`, `reveal-hold`, `reveal-message`, `reveal-tape` (la cinta de bits leídos que se convierte en el texto), `reveal-replay`, `reveal-share`, `reveal-delete`, `reveal-delete-confirm`, `reveal-from`, `reveal-request`, `reveal-time`.

## 3b · Recibir ✅
`/inbox` · `features/inbox/`. Va entre "tengo un archivo" y la revelación.
- **Entradas:** Revelar en el Prisma (abre el selector de archivos: foto, audio o video), o un archivo que otra app comparte con PixelVault (se abre solo, aunque la app estuviera cerrada). El motor dice qué es cada archivo y lo busca con su portador.
- Mientras busca: "Buscando el secreto…". Si lo encuentra, guarda el archivo en la bóveda como recibido y **reemplaza** esta pantalla por `/reveal/:id`. El mismo archivo dos veces abre el mismo secreto.
- Si no se puede abrir, la pantalla lo dice claro, con "Elegir otro archivo":

| Motivo | Frase |
|---|---|
| No hay secreto | "Este archivo no guarda ningún secreto." |
| No es una foto, audio o video legible | "No podemos abrir ese archivo. Prueba con una foto, un audio o un video." |
| Demasiado largo | "Ese archivo es demasiado largo para guardar un secreto." |
| Dañado | "El secreto está demasiado dañado para abrirlo." |
| Versión más nueva | "Este secreto es de una versión más nueva. Actualiza la app." |
| Solo para otra persona | "Este secreto es para otra persona." |

- Si cancelas el selector, vuelve al Prisma. Un archivo sin secreto nunca entra a la bóveda.
- **Keys:** `inbox`, `inbox-error`, `inbox-retry`.

## 6 · Bóveda ✅
`/vault` · `features/vault/`. **Un mural**, no una lista de archivos.
- Contadores: secretos y sin abrir. Cuadrícula de 2 columnas, más nuevo primero; los sin abrir llevan un punto de acento.
- Vacía: "Aún no hay secretos aquí." y "Esconder uno" en el pie.
- Cada tarjeta dice "Tuyo", "Para Bea", "Recibido" o "De Ana" (con ✓ si está verificado). La bóveda se guarda cifrada en el celular y sigue ahí al reabrir la app ([04-app § Persistencia](04-app.md#persistencia)).
- **CA:** tocar un elemento abre `/reveal/:id`; abrirlo lo marca como abierto; al reiniciar la app los secretos y su estado siguen ahí.
- **Keys:** `vault`, `vault-item-<i>`, `vault-empty`.

## 7 · Conectar ✅
`/connect` · `features/connect/`.
- **Sin nombre:** "¿Cómo te llamas?" y un campo. El nombre (máx. 40 bytes, sin caracteres de control) va en tu código y en la tarjeta de tus secretos. Errores: "Escribe tu nombre.", "Ese nombre es muy largo.".
- **Con nombre:** tu QR (`pixelvault:c1:` + llave pública + nombre), tu nombre y "Que escanee este código".
- **Quieren conectar:** los secretos recibidos de alguien nuevo; cada uno abre su Solicitud.
- **Tus conexiones:** nombre, "En persona" o "A distancia" y el código de seguridad de 12 dígitos. Tocar la fila o el candado abre Esconder con Solo para; la papelera quita la conexión después de confirmar.
- **Pie:** Escanear (abre `/connect/scan`) e Invitar (abre Esconder: el secreto lleva tu tarjeta).
- Al escanear: "Listo: ya puedes mandarle secretos a Bea. Que escanee tu código también." · "Ya estás conectado con Bea." · "Ese es tu propio código." · "Ese código no es de PixelVault.".
- **CA:** sin nombre no hay QR; un código válido agrega la conexión una sola vez; tu propio código y uno ajeno no agregan nada; quitar pide confirmar y persiste.
- **Keys:** `connect`, `connect-name`, `connect-name-save`, `connect-qr`, `connect-scan`, `connect-invite`, `connect-notice`, `connect-item-<i>`, `connect-send-<i>`, `connect-remove-<i>`, `connect-remove-confirm`, `connect-request-<i>`.

## 7b · Escanear ✅
`/connect/scan`. La cámara (`CodeScanner`) en un marco con esquinas; el primer código leído vuelve a Conectar. Volver sin leer no cambia nada. **Keys:** `scanner` (en pruebas, `scanner-fake`).

## 8 · Solicitud ✅
`/request/:itemId`. "Ana quiere conectar contigo", por qué ("Te mandó un secreto con su nombre…") y el **código de seguridad** para compararlo en persona. Sin nombre propio, lo pide antes de aceptar. **Aceptar** guarda a Ana como conexión "A distancia"; **Ahora no** la descarta. Las dos vuelven atrás y quitan la solicitud. Si el secreto ya no existe: "Esta solicitud ya no existe.".
- **Keys:** `request`, `request-safety`, `request-accept`, `request-decline`.

## 9 · Partes ⏳
Juntar k de n partes Shamir en un celular para abrir (M6). El candado Partes se ve en el carrusel con "· pronto".

## 10 · Landing (web) ✅
`app/lib/site/`, publicada en [https://danielsacosta.github.io/PixelVault/](https://danielsacosta.github.io/PixelVault/) por `.github/workflows/site.yml` ([ADR 0012](adr/0012-landing-en-flutter-web.md)). No es una pantalla de la app: es una página web hecha con el mismo Flutter, la misma paleta, la misma letra y los mismos pintores.
- **Una sola página que se desplaza entera** (`PvScaffold` + un solo `SingleChildScrollView`). No usa `PvPage` porque esa se mide por intrínsecos y esta página es demasiado larga para eso. Es la única excepción a "nada fijo arriba": como en las webs de su autor, la barra (72 px, translúcida y desenfocada, con borde al bajar) flota sobre la página. Hasta 1 200 px de ancho; desde 920 px, dos columnas. Tipos y márgenes crecen con la ventana (`site_theme.dart`).
- **Secciones:** barra (prisma, enlaces a las secciones desde 1 100 px, "Código", "Descargar" desde 480 px), titular con "Descargar para Android" (el APK de la última versión; sin versiones, "Ver versiones") y "Ver el código", una frase cuyas palabras se encienden al bajar, Cómo funciona (lista de 3 pasos), Tres portadores (chips Foto · Audio · Video que bajan a su tarjeta; tres tarjetas que se apilan), Por qué confiar (lista de 6), Preguntas (5, se abren y cierran), Descargar (panel con la última versión, "ÚLTIMA", y "Versiones anteriores") y pie (licencia, GitHub).
- **Movimiento al bajar** (`scroll_fx.dart`, el de las webs de su autor en pixel): lo que entra en pantalla sube 28 px y aparece; el titular se va con parallax; anillos de píxeles que respiran; las tarjetas se fijan una bajo otra, cada una se encoge y oscurece al quedar tapada (solo con la ventana de 560 px o más). Con "reducir movimiento" todo queda quieto y en su sitio, y las demostraciones solo corren mientras se ven.
- **Demostraciones** (`DemoStage`): la animación real de sellar y revelar (`CarrierView`, `BitTape`, `BitStage`) en bucle de 16 s: escribe, descansa, lee, descansa. Las imágenes (un paisaje en pixel art y su película) y la frase hablada se generan en Dart (`DemoMedia`, `png.dart`); los bits son 240 bits uniformes derivados del mensaje de ejemplo y se ubican con la geometría del motor (`DemoPlans`). La landing nunca carga el motor.
- **Versiones:** se leen de la API de GitHub al compilar (`PV_RELEASES`), no desde el navegador de quien visita. Solo cuentan las versiones con número (`v1.0.0`); los borradores y las prereleases (el build de prueba `apk`) se omiten, y lo ilegible también.
- **Sin terceros al abrirla:** CanvasKit y la fuente van en el mismo sitio (`--no-web-resources-cdn`).
- **Keys:** `site-nav`, `site-download`, `site-source`, `site-releases`, `site-carrier-<photo|audio|video>`, `site-release-<tag>`, `site-faq-<i>`, `site-section-<steps|carriers|trust|faq|downloads|footer|nav-steps|nav-carriers|nav-trust|nav-faq|nav-download|nav-code|footer-license|footer-code>`.
