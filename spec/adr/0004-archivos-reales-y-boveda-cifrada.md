# ADR 0004 · Archivos reales y bóveda cifrada en el dispositivo

**Estado:** aceptada · 2026-12

## Contexto
En M2 la app pasa de trabajar con imágenes en memoria a trabajar con fotos de verdad. Eso trae cuatro decisiones que afectan el formato de lo que se comparte, lo que queda guardado en el celular y la promesa de "límites honestos":
1. Qué tamaño tiene la portada.
2. En qué formato sale el archivo.
3. Cómo se dice qué sobrevive en cada app.
4. Cómo se guarda la bóveda.

## Decisión
- **Portada a 1280 px como máximo, en Rust.** El motor (`codec::fit`) reduce la foto, la recorta a bloques 8×8 enteros y aplica la orientación EXIF. 1280 px cabe sin achicarse en WhatsApp (1600) y Telegram (1280), que son por donde más se comparte. Decodificar y redimensionar es procesamiento de señal, así que va en Rust, no en Dart.
- **Siempre PNG.** El archivo sellado se exporta y se guarda sin pérdida. Lo que cada app le haga después se mide, no se adivina.
- **"Qué sobrevive" se mide, no se promete.** Para cada app, el motor le aplica a la imagen sellada lo que le hace esa app y vuelve a leer la trama. La única suposición es la tabla de perfiles por app (`survival::PROFILES`).
- **Bóveda: archivos sellados con AES-256-GCM y la clave en el llavero.** La clave es aleatoria, de 256 bits, y vive en Keychain/Keystore. El cifrado lo hace el motor (`vault.rs`). Dart solo mueve bytes ya cifrados (`EncryptedStorage`). Se descartaron SQLite/SQLCipher (dependencia nativa pesada para unos pocos ítems) y `shared_preferences` (no sirve para archivos ni cifra).
- **Recibir sin paquetes de terceros para la intención.** Un canal propio, `pixelvault/incoming`:
  - Android: `MainActivity` con `SEND`/`VIEW`.
  - iOS: `IncomingFilesPlugin` sobre el ciclo de vida de escena de Flutter, más `CFBundleDocumentTypes`.
  - Así se evita una Share Extension (un target nuevo de Xcode) hasta que haga falta.
- **Puertas con doble implementación.** `VaultStorage` y `MediaPort` tienen versión de dispositivo y versión en memoria. Los E2E usan el motor real y la bóveda cifrada real. Solo simulan la galería y la hoja de compartir, que no existen en Xvfb.

## Consecuencias
- ➕ Lo que la app dice antes de compartir es verdad medida por el mismo código que luego revela.
- ➕ Robar los archivos de la app no sirve sin el llavero del dispositivo.
- ➕ Cero lógica de cifrado o de imagen en Dart. Los tests de Rust cubren el códec, la supervivencia y la bóveda.
- ➖ Fotos de más de 1280 px pierden resolución en el archivo sellado. Es aceptable para el uso previsto: compartir por chat.
- ➖ Instagram siempre achica la foto y rompe el mensaje. La app lo dice; la sincronización que lo resolvería es de M4.
- ➖ Si se pierde la clave del llavero (reinstalación en Android, copia restaurada sin llavero), la bóveda se pierde. Es coherente con "sin servidor ni copia en la nube".
- ➖ En iOS, recibir desde la app Fotos requiere una Share Extension (pendiente, M7). Hoy entra por "Abrir en…" desde Archivos y chats.
