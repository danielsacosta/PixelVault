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
  L -->|Libre| C[contenedor v1]
  L -->|Clave| X[AES-256-GCM<br/>clave = Argon2id] --> C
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

## Contenedor v1 ✅

```text
offset  tamaño  campo
0       2       magia "PV"
2       1       versión (1)
3       1       candado (0 Libre · 1 Clave · 2 Solo para · 3 Tiempo · 4 Partes)
4       1       largo de la pista H (0–255)
5       H       pista en UTF-8, en claro (se lee sin abrir)
5+H     4       largo del cuerpo L (big endian)
9+H     L       cuerpo (texto en claro si Libre; cifrado en otro caso)
9+H+L   4       CRC-32 de todo lo anterior
```
- Sobrecarga fija: 13 bytes + pista.
- Errores: magia ausente → `NotFound`; versión desconocida → `UnsupportedVersion(v)`; CRC o largos inválidos → `Corrupted`.
- **Compatibilidad:** una versión nueva del formato sube el byte de versión. Nunca se cambia el significado de un campo existente.

## Cifrado (candado Clave) ✅
- KDF: **Argon2id**, 19 MiB, 2 iteraciones, 1 hilo (parámetros recomendados por OWASP). Sal aleatoria de 16 bytes.
- Cifrado: **AES-256-GCM**, nonce aleatorio de 12 bytes. Cuerpo = `sal ‖ nonce ‖ texto cifrado + etiqueta`.
- Clave incorrecta o cuerpo alterado → `WrongKey` (GCM no distingue, a propósito).
- Las claves derivadas se borran de memoria (`zeroize`).
- Los tests usan `KdfParams::FAST` (solo bajo `cfg(test)`).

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
| Solo para | ⏳ M3 | X25519 efímero → HKDF → AES-GCM con la clave pública de la conexión |
| Tiempo | ⏳ M5 | Rompecabezas de tiempo secuencial (cuadrados repetidos); sin servidor |
| Partes | 🟡 | `shamir.rs` ✅ (GF(256), k de n). Falta el flujo de juntar partes |

## API pública (`pv_core::api`)
```rust
capacity_image(width, height) -> usize                 // bytes útiles de mensaje
seal_image(&RgbaImage, message, &LockSpec) -> Result<RgbaImage>
inspect_image(&RgbaImage) -> Result<Inspection>        // candado + pista, sin abrir
reveal_image(&RgbaImage, Option<&str>) -> Result<RevealOutput>
prepare_cover(&[u8]) -> Result<RgbaImage>              // foto elegida → portada (≤ 1280 px)
decode_image(&[u8]) -> Result<RgbaImage>               // archivo recibido → píxeles exactos
encode_png(&RgbaImage) -> Result<Vec<u8>>
survival(&RgbaImage) -> Result<Vec<(Channel, Verdict)>>
vault::{new_key, seal, open}                           // cifrado de la bóveda
```
Errores: `CapacityExceeded`, `NotFound`, `Corrupted`, `WrongKey`, `UnsupportedVersion`, `Unsupported`, `InvalidInput`, `UnreadableMedia`.

## Puente (`pv_bridge::api::engine`)
Tipos planos (`Vec<u8>` RGBA, `u32`, `ImageData`, `ChannelSurvival`) y un `EngineError` con variantes con nombre. `capacity_image` y `vault_new_key` son síncronas. El resto corre en el pool de hilos del puente y no bloquea la UI.

## Calidad
- `cargo fmt`, `cargo clippy -D warnings`, `cargo test` en verde.
- Cobertura de `pv_core` ≥ 90 % (`tool/coverage.sh rust`).
- Toda función pública lleva doc-comment; todo error nuevo, su test.
- Las dependencias se optimizan aun en debug (`[profile.dev.package."*"]`): Argon2 sin optimizar haría lentos la app debug y los E2E.
