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
```

## Puente (`pv_bridge::api::engine`)
Tipos planos (`Vec<u8>` RGBA, `u32`) y un `EngineError` con variantes con nombre. `capacity_image` es síncrona; el resto corre en el pool de hilos del puente y no bloquea la UI.

## Calidad
- `cargo fmt`, `cargo clippy -D warnings`, `cargo test` en verde.
- Cobertura de `pv_core` ≥ 90 % (`tool/coverage.sh rust`).
- Toda función pública lleva doc-comment; todo error nuevo, su test.
- Las dependencias se optimizan aun en debug (`[profile.dev.package."*"]`): Argon2 sin optimizar haría lentos la app debug y los E2E.
