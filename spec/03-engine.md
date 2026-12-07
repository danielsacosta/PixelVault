# 03 · Motor (Rust)

El motor vive en `engine/` y es un workspace con dos crates:

| Crate | Rol | Reglas |
|---|---|---|
| `pv_core` | Toda la lógica: contenedor, cifrado, ECC, portadores, Shamir | Sin I/O, sin red, sin FFI, sin `unsafe`. Determinista salvo sal y nonce. |
| `pv_bridge` | Frontera con Dart (flutter_rust_bridge 2.13) | Solo traduce tipos y errores. Cero lógica. |

## Pipeline

```mermaid
flowchart LR
  M[mensaje] --> L{candado}
  M --> Y[carga útil<br/>tarjeta + mensaje] --> L
  L -->|Libre| C[contenedor v2]
  L -->|Clave| X[AES-256-GCM<br/>clave = Argon2id] --> C
  L -->|Solo para| S[X25519 + HKDF<br/>AES-256-GCM] --> C
  C --> E[Reed-Solomon<br/>RS 255,191] --> F[trama<br/>longitud ×7 + datos] --> P[portador<br/>DCT-QIM 8×8]
  P --> O[imagen sellada]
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
- Reed-Solomon RS(255, 191): 64 bytes de paridad por bloque, corrige hasta 32 bytes por bloque.
- La trama antepone el largo del contenedor (u32) con cada bit repetido 7 veces y voto por mayoría.

## Portador imagen ✅
- **DCT-QIM:** 1 bit por bloque de 8×8 de luminancia. El bit modula por cuantización (paso 28) los coeficientes de frecuencia media (2,1) y (1,2). El delta se suma por igual a R, G y B, así que el tono no cambia.
- Capacidad en bits: `(ancho/8) × (alto/8)`. Una foto de 640×480 lleva 4 800 bits (unos 600 bytes de trama).
- **Robustez verificada por tests:** sobrevive recompresión JPEG de calidad 90 (Libre) y 75 (Clave). Ver `pv_core/tests/compression.rs`.
- No sobrevive a recortes ni a redimensionado (⏳ sincronización, M4).

## Archivos de imagen ✅
`media/codec.rs`: bytes de archivo ↔ píxeles. Es puro: no toca el sistema de archivos.
- **Leer:** PNG, JPEG y WebP. Aplica la orientación EXIF (las fotos de celular suelen venir giradas). Rechaza más de 16 384 px por lado antes de reservar memoria. Lo ilegible da `UnreadableMedia`.
- **Preparar la portada** (`prepare_cover`): el lado largo queda en máx. **1280 px** (Lanczos3), se recorta centrado a bloques 8×8 enteros y se vuelve opaca. 1280 cabe en WhatsApp (1600) y Telegram (1280), así que esas apps no la achican y la retícula de bloques no se rompe. Revelar **nunca** cambia el tamaño (`decode_image`).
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

## Portadores audio y video ⏳
`media/audio.rs` y `media/video.rs` devuelven `Unsupported`. Plan:
- Audio: QIM sobre magnitudes de la STFT en bandas medias (la animación muestra el espectrograma).
- Video: 1 de cada 3 cuadros lleva parte del secreto; los cuadros se combinan antes del RS.

## Candados
| Candado | Estado | Diseño |
|---|---|---|
| Libre | ✅ | Cuerpo en claro dentro del contenedor |
| Clave | ✅ | Pista en claro + Argon2id/AES-GCM |
| Solo para | ✅ | X25519 (efímera + remitente) → HKDF → AES-GCM; autentica al remitente ([§ Identidad](#identidad-y-candado-solo-para-)) |
| Tiempo | ⏳ M5 | Rompecabezas de tiempo secuencial (cuadrados repetidos); sin servidor |
| Partes | 🟡 | `shamir.rs` ✅ (GF(256), k de n). Falta el flujo de juntar partes |

## API pública (`pv_core::api`)
```rust
message_capacity(w, h, LockKind, hint_bytes, sender_name_bytes) -> usize // bytes UTF-8 de mensaje
capacity_image(w, h) -> usize                          // Libre, sin tarjeta
seal_image(&RgbaImage, message, &LockSpec, Option<&Sender>) -> Result<RgbaImage>
inspect_image(&RgbaImage) -> Result<Inspection>        // candado + pista, sin abrir
reveal_image(&RgbaImage, password, identity) -> Result<RevealOutput> // .sender: Option<SenderInfo>
identity_new() -> [u8; 32] · identity_public(&secret) -> Result<[u8; 32]>
connection_code · parse_connection_code · safety_code · qr_matrix
prepare_cover(&[u8]) -> Result<RgbaImage>              // foto elegida → portada (≤ 1280 px)
decode_image(&[u8]) -> Result<RgbaImage>               // archivo recibido → píxeles exactos
encode_png(&RgbaImage) -> Result<Vec<u8>>
survival(&RgbaImage) -> Result<Vec<(Channel, Verdict)>>
vault::{new_key, seal, open}                           // cifrado de la bóveda
```
Errores: `CapacityExceeded`, `NotFound`, `Corrupted`, `WrongKey`, `NotForYou`, `UnsupportedVersion`, `Unsupported`, `InvalidInput`, `UnreadableMedia`.

## Puente (`pv_bridge::api::engine`)
Tipos planos (`Vec<u8>` RGBA, `u32`, `ImageData`, `ChannelSurvival`, `SealLock::Recipient`, `SealSender`, `RevealSender`, `ConnectionCard`, `QrMatrix`) y un `EngineError` con variantes con nombre. `message_capacity`, `vault_new_key`, `identity_new`, `identity_public`, `connection_code`, `parse_connection_code`, `safety_code` y `qr_matrix` son síncronas. El resto corre en el pool de hilos del puente y no bloquea la UI.

## Calidad
- `cargo fmt`, `cargo clippy -D warnings`, `cargo test` en verde.
- Cobertura de `pv_core` ≥ 90 % (`tool/coverage.sh rust`).
- Toda función pública lleva doc-comment; todo error nuevo, su test.
- Las dependencias se optimizan aun en debug (`[profile.dev.package."*"]`): Argon2 sin optimizar haría lentos la app debug y los E2E.
