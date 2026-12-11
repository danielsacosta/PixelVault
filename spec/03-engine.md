# 03 · Motor (Rust)

El motor vive en `engine/` y es un workspace con tres crates:

| Crate | Rol | Reglas |
|---|---|---|
| `pv_core` | Toda la lógica: contenedor, cifrado, ECC, portadores, Tiempo, Shamir | Sin I/O, sin red, sin FFI, sin `unsafe`. Determinista salvo sal, nonce y el primo de Tiempo. |
| `pv_video` | Archivos de video: MP4/H.264 de entrada y salida (OpenH264, `mp4`) | Solo decodifica y codifica. El portador de video es puro y vive en `pv_core::media::video`. |
| `pv_bridge` | Frontera con Dart (flutter_rust_bridge 2.13) | Solo traduce tipos y errores. Cero lógica. |

## Pipeline

```mermaid
flowchart LR
  M[mensaje] --> L{candado}
  M --> Y[carga útil<br/>tarjeta + mensaje] --> L
  L -->|Libre| C[contenedor v2]
  L -->|Clave| X[AES-256-GCM<br/>clave = Argon2id] --> C
  L -->|Solo para| S[X25519 + HKDF<br/>AES-256-GCM] --> C
  L -->|Tiempo| T[rompecabezas RSW<br/>AES-256-GCM] --> C
  C --> E[Reed-Solomon] --> F[trama<br/>largo con votos + datos] --> P{portador}
  P -->|foto| PI[DCT-QIM 8×8] --> O1[PNG sellado]
  P -->|audio| PA[código conv. 1/2<br/>QIM en energía de bandas] --> O2[WAV sellado]
  P -->|video| PV[DCT-QIM en Y<br/>1 de cada 3 cuadros] --> O3[MP4 sellado]
```

Revelar recorre el mismo camino al revés. Cada fase alimenta un contador real de la animación ([06-screens § Revelar](06-screens.md#3-revelar)):

| Fase de la UI | Etapa del motor | Dato que reporta |
|---|---|---|
| Escanear | lectura de bloques 8×8 | `blocks_read` |
| Extraer | bits por QIM | `bits_read` |
| Reparar | Reed-Solomon | `bytes_corrected` |
| Descifrar | AES-GCM | mensaje |

## Contenedor v2 ✅ (lee v1)

```text
offset  tamaño  campo
0       2       magia "PV"
2       1       versión (2; se sigue leyendo 1)
3       1       candado (0 Libre · 1 Clave · 2 Solo para · 3 Tiempo · 4 Partes)
4       1       largo de la pista H (0–255)
5       H       pista en UTF-8, en claro (se lee sin abrir)
5+H     4       largo del cuerpo L (big endian)
9+H     L       cuerpo (carga útil en claro si Libre; cifrada en otro caso)
9+H+L   4       CRC-32 de todo lo anterior
```
- Sobrecarga fija: 13 bytes + pista.
- Errores: magia ausente → `NotFound`; versión desconocida → `UnsupportedVersion(v)`; CRC o largos inválidos → `Corrupted`.
- **Compatibilidad:** una versión nueva del formato sube el byte de versión. Nunca se cambia el significado de un campo existente. En v1 el cuerpo abierto era el mensaje; en v2 es la carga útil de abajo. Se escribe solo v2 y se leen las dos.

### Carga útil (v2) ✅
`payload.rs`. Lo que queda al abrir el cuerpo:
```text
flags(1) [ llave pública(32) ‖ largo del nombre(1) ‖ nombre ]? ‖ mensaje UTF-8
```
- Bit 0 de `flags`: trae **tarjeta del remitente** (su llave pública X25519 y su nombre, máx. 40 bytes). La app la agrega cuando tienes nombre. Sobrecarga: 1 byte sin tarjeta, 34 + nombre con tarjeta.
- Bits desconocidos o largos imposibles → `Corrupted`.
- **Verificación:** con Libre o Clave, la tarjeta es solo lo que alguien escribió (`verified: false`, "Firmado como Ana"). Con Solo para, el motor exige que la llave de la tarjeta sea la del remitente autenticado por el candado (si no, `Corrupted`) y la marca `verified: true` ("De Ana ✓").

## Cifrado (candado Clave) ✅
- KDF: **Argon2id**, 19 MiB, 2 iteraciones, 1 hilo (parámetros recomendados por OWASP). Sal aleatoria de 16 bytes.
- Cifrado: **AES-256-GCM**, nonce aleatorio de 12 bytes. Cuerpo = `sal ‖ nonce ‖ texto cifrado + etiqueta`.
- Clave incorrecta o cuerpo alterado → `WrongKey` (GCM no distingue, a propósito).
- Las claves derivadas se borran de memoria (`zeroize`).
- Los tests usan `KdfParams::FAST` (solo bajo `cfg(test)`).

## Identidad y candado Solo para ✅
`identity.rs`. Cada celular tiene un secreto **X25519** (32 bytes, en el llavero) y comparte su llave pública. El candado sigue un patrón de una sola vía tipo Noise **X**: el remitente queda autenticado sin firmar nada aparte.
```text
cuerpo = E(32) ‖ enc_s(48) ‖ AES-GCM(k2, carga útil)
k1 = HKDF-SHA256(sal = E ‖ R, dh(e, R),            "PixelVault recipient v1 sender")
k2 = HKDF-SHA256(sal = E ‖ R, dh(e, R) ‖ dh(s, R),  "PixelVault recipient v1 message")
enc_s = AES-GCM(k1, S)   // la llave pública del remitente, cifrada
```
- `e/E` efímeros por secreto, `s/S` del remitente, `R` del destinatario. Las claves son nuevas cada vez, por eso los nonces son cero.
- Puntos de orden bajo (secreto compartido todo ceros) → `InvalidInput`. Las claves intermedias se borran (`Zeroizing`).
- Sobrecarga: `RECIPIENT_OVERHEAD` = 96 bytes.
- Otro destinatario: falla `k1` → **`NotForYou`**. Cuerpo alterado o truncado → `Corrupted`.
- Sellar Solo para exige un remitente (`InvalidInput` si no lo hay): siempre se sabe de quién es.

## Códigos de conexión ✅
`connect.rs`.
- **Código del QR:** `pixelvault:c1:` + base64url(llave pública(32) ‖ nombre UTF-8 ‖ CRC-32). Nombre de 1 a 40 bytes, sin espacios en los bordes ni caracteres de control. Un código mal formado o con CRC errado → `InvalidInput`.
- **QR:** `qr_matrix(texto)` → `(lado, módulos)` con el crate `qrcode`, corrección M. La app solo pinta los módulos.
- **Código de seguridad:** 12 dígitos de SHA-256(`"PixelVault safety v1"` ‖ llaves ordenadas), en tres grupos ("1234 5678 9012"). Es el mismo en los dos celulares y sirve para comprobar en persona que nadie cambió una llave.

## Corrección de errores ✅
`frame.rs`. La trama antepone el largo del contenedor, con cada bit repetido y voto por mayoría (hay que leerlo antes del RS). Dos perfiles:

| Perfil | Largo | Votos | Paridad RS por bloque de 255 | Portadores |
|---|---|---|---|---|
| `PLAIN` | u32 | 7 | 64 (corrige 32 bytes) | foto, video |
| `CODED` | u16 | 3 | 32 (corrige 16 bytes) | audio: los bits ya pasan por un código convolucional 1/2 (`conv.rs`, K = 7, Viterbi de decisión blanda) |

## Portador imagen ✅
- **DCT-QIM:** 1 bit por bloque de 8×8 de luminancia. El bit modula por cuantización (paso 28) los coeficientes de frecuencia media (2,1) y (1,2). El delta se suma por igual a R, G y B, así que el tono no cambia.
- Capacidad en bits: `(ancho/8) × (alto/8)`. Una foto de 640×480 lleva 4 800 bits (unos 600 bytes de trama).
- **Robustez verificada por tests:** sobrevive recompresión JPEG de calidad 90 (Libre) y 75 (Clave). Ver `pv_core/tests/compression.rs`.
- No sobrevive a recortes ni a redimensionado (sin sincronización; ver [08 § Deuda](08-roadmap.md#deuda-conocida)).

## Archivos de imagen ✅
`media/codec.rs`: bytes de archivo ↔ píxeles. Es puro: no toca el sistema de archivos.
- **Leer:** PNG, JPEG y WebP. Aplica la orientación EXIF (las fotos de celular suelen venir giradas). Rechaza más de 16 384 px por lado antes de reservar memoria. Lo ilegible da `UnreadableMedia`.
- **Preparar la portada** (`prepare_cover`): el lado largo queda en máx. **1280 px**, se recorta centrado a bloques 8×8 enteros y se vuelve opaca. Una foto grande (12–50 MP) primero se promedia por un factor entero (filtro de caja, barato y sin aliasing) y Lanczos3 solo da el último paso: se ve igual y tarda una fracción. 1280 cabe en WhatsApp (1600) y Telegram (1280), así que esas apps no la achican y la retícula de bloques no se rompe. Revelar **nunca** cambia el tamaño (`decode_image`).
- **Exportar:** siempre PNG (sin pérdida). Es el archivo que se comparte y el que guarda la bóveda.

## Qué sobrevive ✅
`survival.rs`: nada es una suposición sobre nuestro código. Para cada app, la imagen sellada pasa por lo mismo que le hace esa app y después se vuelve a leer la trama. Para leer la trama no hace falta la clave, así que sirve también con el candado Clave.

| Canal | Lado máximo | JPEG | Con una portada de 1280 px |
|---|---|---|---|
| WhatsApp (foto) | 1600 | calidad 75 | ✓ sobrevive |
| Telegram (foto) | 1280 | calidad 87 | ✓ sobrevive |
| Instagram | 1080 | calidad 75 | ✗ la achica |
| Correo, AirDrop o archivo | — | — | ✓ llega intacta |

- Veredictos: `Survives`, `Resized` (si la app la achica, no se simula: ya se sabe que rompe la retícula) y `Compressed` (se simuló y la trama no se pudo leer).
- Los perfiles son estimaciones públicas de cada app. Son la única suposición y viven en una sola tabla (`PROFILES`).
- Verificado por tests: `api::tests::survival_is_measured_per_channel`.

## Bóveda en el dispositivo ✅
`vault.rs`: cifra todo lo que la app guarda en disco.
- Clave aleatoria de 32 bytes (`new_key`). La guarda el llavero del sistema, nunca un archivo.
- AES-256-GCM con nonce aleatorio de 12 bytes y una etiqueta fija como datos asociados (`"PixelVault vault v1"`). Formato: `versión(1) ‖ nonce(12) ‖ cifrado+etiqueta`.
- Otra clave o un archivo alterado dan `WrongKey`. Un archivo truncado o de versión desconocida da `Corrupted`. Una clave de largo inválido da `InvalidInput`.

## Qué es cada archivo ✅
`media::kind(bytes)` mira los primeros bytes: PNG, JPEG y WebP son foto; WAV, MP3, FLAC, Ogg y AAC son audio; un MP4/M4A es video si tiene una pista `vide`, si no, audio. Lo demás es `None`. Recibir usa esto para saber con qué portador buscar.

## Portador audio ✅
`media/audio.rs` (portador) y `media/sound.rs` (archivos).
- **QIM sobre energía de bandas.** El tiempo se corta en bloques; en cada bloque, la energía (dB) de cada banda media se mueve a uno de dos retículos entrelazados de paso `step_db`. Se lee **relativa a bloques piloto** sin tocar (1 de cada 4), así que lo que un códec le hace a todo el espectro se cancela.
- **Dos disposiciones.** Sellar prueba `ROBUST` primero y `DENSE` si el mensaje no cabe. Revelar prueba las dos.

| Disposición | Bloque | Bandas | Paso | Sobrevive |
|---|---|---|---|---|
| `ROBUST` | 120 ms | 3 (300–2 800 Hz) | 7 dB | Notas de voz Opus (WhatsApp 16 kHz/16 kbps, Telegram 48 kHz/32 kbps) |
| `DENSE` | 80 ms | 8 (300–3 500 Hz) | 3 dB | Solo como archivo. Cabe unas 4 veces más |

- **Suave.** Las ganancias se aplican con una STFT Hann de 40 ms y 75 % de solape, en lazo cerrado (4 pasadas) hasta que cada banda cae en su punto. No hay clics. Una banda en silencio recibe un piso de ruido inaudible (−70 dBFS).
- **Independiente de la frecuencia de muestreo.** Bloques en ms y energías normalizadas por muestra: sobrevive el remuestreo de 44,1 kHz a 16 kHz.
- **Repartido.** Los bits se entrelazan en grupos de 16 bloques: un tramo callado daña pocos bits de muchos bytes, no bytes enteros.
- **Solo el tramo que lleva el mensaje.** Los bits ocupan el comienzo del clip (`frames_touched`: los grupos que tocan sus celdas, el piloto que cierra el último y el solape de la STFT). Sellar copia, escribe y verifica solo ese tramo y luego lo pega en el clip; lo demás no se toca ni se copia. Un clip de 10 minutos nunca se duplica en memoria.
- **Verificado al sellar.** Después de escribir, se vuelve a leer. Si ninguna disposición que cabe se puede leer (p. ej. un tono puro sin energía en las bandas), da `Unsupported("this clip cannot carry the message")`.
- **Archivos.** Lee WAV, MP3, AAC/M4A, FLAC, Ogg Vorbis (symphonia) y Ogg Opus (ropus, port exacto de libopus). Escribe siempre WAV PCM de 16 bits, sin pérdida. Más de **600 s** (10 minutos) da `TooLong { max_seconds: 600 }` antes de llenar la memoria. Si el archivo dice cuánto dura, la memoria se reserva una sola vez.
- **Remuestreo polifásico.** `resample` (sinc con ventana Hann, 48 coeficientes) calcula de antemano un núcleo por cada desfase fraccionario (`to/mcd` de ellos) y cada muestra de salida es un producto punto, sin trigonometría por muestra.
- **Espectrograma.** `audio_info` devuelve 64 × 16 niveles (0–255) para que la app lo dibuje.
- Verificado por tests: `pv_core/tests/voice_notes.rs` pasa voz y música sintéticas por el Opus real de cada app y revela lo que sale. Los tonos fijos en el borde de una banda y el clip que no puede llevar el mensaje se prueban en `media/audio.rs` y `api.rs`.

## Portador video ✅
`media/video.rs` (portador, puro) y el crate `pv_video` (MP4/H.264).
- **DCT-QIM sobre la luminancia (Y)** de **1 de cada 3 cuadros**, el mismo portador de la foto. La trama se reparte entre esos cuadros en orden y se junta antes del RS.
- **Sellar recodifica:** lado largo máx. **1280 px**, macrobloques enteros, derecho (se aplica la rotación con que graban los celulares), a **QP 16** (con QP ≥ 18 los fondos planos pierden bits en la zona muerta del cuantizador). Cada cuadro portador **que lleva bits** es **intra**; los demás cuadros, también los portadores que quedan después del mensaje, son **predichos**. Así sellar es más rápido y el archivo pesa una fracción (un clip de prueba de 10 s en 720p: de 9,3 MB a 1,9 MB).
- **Cola más liviana:** después del último cuadro con bits, un segundo codificador a **QP 24** (`TAIL`) sigue desde un cuadro clave. Tiene la misma tasa nominal que `SEAL`, así que escribe los mismos SPS y PPS y todo queda en un solo flujo con un solo encabezado. Si no coincidieran, se sigue con `SEAL` hasta el final. Un video de 2 minutos (640×360, `testsrc2`) baja de 31 MB a 18 MB. La pista de audio AAC se copia sin tocar. Antes de devolver el archivo, se vuelve a leer.
- **Decodificar:** OpenH264 sin vaciado automático (`Flush::NoFlush`), así que lee H.264 High con cuadros B. Los cuadros pasan de a uno (decodificar → escribir bits → codificar) y cada muestra se lee del archivo cuando el decodificador la pide (`Source::unit`; al abrir solo se guardan los tiempos): un video largo nunca está entero decodificado ni copiado en memoria.
- Más de **600 s** (10 minutos) da `TooLong { max_seconds: 600 }`. Lo ilegible da `UnreadableMedia`.
- **Póster:** `video_info` devuelve el primer cuadro (lado largo ≤ 640 px) para la vista previa.
- Verificado por tests: `pv_video/tests/real_files.rs` usa un MP4 de x264 High con cuadros B, rotación 90° y AAC (lo lee derecho, con su audio, y sella y revela). La rotación y la decodificación se compararon a mano contra ffmpeg (PSNR ≈ 31 dB).

## Qué sobrevive en audio y video ✅
Igual que con la foto, se mide de verdad:

| Canal | Audio (nota de voz) | Video |
|---|---|---|
| WhatsApp | Opus mono 16 kHz, 16 kbps | lado máx. 848 px, 1,2 Mbps |
| Telegram | Opus mono 48 kHz, 32 kbps | lado máx. 1280 px, 2,5 Mbps |
| Correo, AirDrop o archivo | intacto | intacto |

- Audio: el tramo del clip que lleva el mensaje (más un grupo de margen) pasa por el códec Opus real y se vuelve a buscar la trama (`VOICE_PROFILES`). El resto no cambia el veredicto: medir un clip de 10 minutos pasó de ~64 s a ~3 s. Con `ROBUST` sobrevive; con `DENSE`, no.
- Video: los cuadros portadores se recodifican como lo haría la app (control de tasa) y se vuelve a leer. Si la app lo achica, es `Resized`. Hoy el video sobrevive solo como archivo (`VIDEO_PROFILES`).

## Candado Tiempo ✅
`timelock.rs`: rompecabezas de Rivest–Shamir–Wagner (1996). Abrir exige `t` cuadrados modulares **seguidos**, `b = 2^(2^t) mod N`. Cada uno necesita el anterior: más núcleos no ayudan y sin los factores de `N` no hay atajo. Quien sella sí los conoce y calcula `b` al instante con `2^t mod φ(N)`. Sin servidor y sin reloj: el tiempo es el trabajo del celular que lo abre.
```text
cuerpo = t(8) ‖ largo(N)(2) ‖ N(256) ‖ AES-GCM(k, carga útil)
k = HKDF-SHA256(sal = N, ikm = b (256 bytes), "PixelVault time v1")
```
- `N` de **2048 bits**, nuevo por secreto (por eso el nonce es cero). Sobrecarga: `OVERHEAD` = 282 bytes.
- **Calibrado en el celular que sella:** `time_lock_squarings(segundos)` mide cuántos cuadrados hace en 250 ms y multiplica. El celular que abre puede ser más rápido o más lento.
- **Reanudable:** `time_lock_step(N, x, pasos)` avanza desde `x` (o desde 2). La app guarda `x` y lo hecho y sigue donde quedó.
- `inspect_*` devuelve el rompecabezas (`N`, `t`) sin abrir nada. Una solución errada da `WrongKey`.

## Candados
| Candado | Estado | Diseño |
|---|---|---|
| Libre | ✅ | Cuerpo en claro dentro del contenedor |
| Clave | ✅ | Pista en claro + Argon2id/AES-GCM |
| Solo para | ✅ | X25519 (efímera + remitente) → HKDF → AES-GCM; autentica al remitente ([§ Identidad](#identidad-y-candado-solo-para-)) |
| Tiempo | ✅ | Rompecabezas RSW (cuadrados seguidos mód. N de 2048 bits) → HKDF → AES-GCM; sin servidor ([§ Tiempo](#candado-tiempo-)) |
| Partes | 🟡 | `shamir.rs` ✅ (GF(256), k de n). Falta el flujo de juntar partes |

## API pública (`pv_core::api`)
Todo portador sigue el mismo camino: `seal_bits` convierte el mensaje en la trama, el portador la escribe; `read_bits` la encuentra y `open` la abre.
```rust
// Foto
message_capacity(w, h, LockKind, hint_bytes, sender_name_bytes) -> usize // bytes UTF-8 de mensaje
seal_image(&RgbaImage, message, &LockSpec, Option<&Sender>) -> Result<RgbaImage>
inspect_image(&RgbaImage) -> Result<Inspection>        // candado + pista (+ rompecabezas), sin abrir
reveal_image(&RgbaImage, &Unlock) -> Result<RevealOutput> // Unlock { password, identity, time }
prepare_cover · decode_image · encode_png · survival
// Audio (archivo → archivo WAV)
audio_info(&[u8]) -> Result<AudioInfo>                 // frecuencia, canales, duración, espectrograma
audio_message_capacity(&AudioInfo, LockKind, hint_bytes, sender_name_bytes) -> usize
seal_audio · inspect_audio · reveal_audio · audio_survival
// Video (pv_video: archivo → archivo MP4)
video_info · video_message_capacity · seal_video · inspect_video · reveal_video · video_survival
// Plan: lo que se escribe, antes de escribirlo (plan.rs)
plan_image(w, h, …) · plan_audio(&AudioInfo, …) · pv_video::plan_video(file, …) -> Result<SealPlan>
  // SealPlan { bits (trama), written (lo que va al portador: la trama, o su código convolucional en audio), map, layout }
  // CarrierMap::Blocks { columns, rows, frames } (foto: un bit por bloque 8×8 en orden de lectura; video: los cuadros 0, 3, 6…)
  // CarrierMap::Cells { block_ms, bands, pilot_every, chunk_blocks, cells } (audio: bloque y banda de cada bit escrito)
seal_image_with · seal_audio_with · pv_video::seal_video_with  // escriben exactamente esos bits
written_of(&CarrierMap, bits) -> Vec<u8>               // lo escrito a partir de lo leído
// RevealOutput.report trae bits y map: lo que se leyó y de dónde.
// AudioInfo trae además detail (40 ms × 16 bandas) y wave (mín/máx cada 20 ms); VideoInfo, strip (los 12 primeros cuadros, 160 px).
// Tiempo
time_lock_squarings(seconds) -> u64
time_lock_step(modulus, Option<x>, steps) -> Result<Vec<u8>>
// Otros
media::kind(&[u8]) -> Option<Kind>                     // foto, audio o video
identity_new · identity_public · connection_code · parse_connection_code · safety_code · qr_matrix
vault::{new_key, seal, open}
```
Errores: `CapacityExceeded`, `NotFound`, `Corrupted`, `WrongKey`, `NotForYou`, `UnsupportedVersion`, `Unsupported`, `InvalidInput`, `UnreadableMedia`, `TooLong { max_seconds }`.

## Puente (`pv_bridge::api::engine`)
Tipos planos (`Vec<u8>`, `u32`, `u64` → `BigInt` en Dart, `ImageData`, `AudioClip`, `VideoClip`, `TimePuzzle`, `ChannelSurvival`, `SealLock` con `Time { squarings }`, `UnlockWith`, `SealSender`, `RevealSender`, `ConnectionCard`, `QrMatrix`, `FileKind`, `SealPlan`, `CarrierLayout`; los campos nuevos de `AudioClip`, `VideoClip` y `RevealResult` son opcionales) y un `EngineError` con variantes con nombre. `message_capacity`, `audio_message_capacity`, `video_message_capacity`, `media_kind`, `vault_new_key`, `identity_new`, `identity_public`, `connection_code`, `parse_connection_code`, `safety_code` y `qr_matrix` son síncronas. El resto corre en el pool de hilos del puente y no bloquea la UI.

## Calidad
- `cargo fmt`, `cargo clippy -D warnings`, `cargo test` en verde.
- Cobertura de `pv_core` ≥ 90 % (`tool/coverage.sh rust`).
- Toda función pública lleva doc-comment; todo error nuevo, su test.
- Las dependencias se optimizan aun en debug (`[profile.dev.package."*"]`): Argon2 sin optimizar haría lentos la app debug y los E2E.
