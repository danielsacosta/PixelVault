# ADR 0002 · Imagen: DCT-QIM + Reed-Solomon

**Estado:** aceptada · 2026-12

## Contexto
Las imágenes se comparten por apps que recomprimen en JPEG. Esconder en el bit menos significativo (LSB) no sobrevive ni una recompresión.

## Decisión
- Un bit por bloque 8×8 de luminancia, por cuantización (QIM, paso 28) de dos coeficientes DCT de frecuencia media.
- Reed-Solomon RS(255,191) sobre el contenedor y largo con repetición ×7.

## Consecuencias
- ➕ Sobrevive JPEG de calidad 75–90 (tests en `pv_core/tests/compression.rs`).
- ➖ Capacidad baja: unos 600 bytes en 640×480. Suficiente para mensajes cortos, que es el uso previsto.
- ➖ No sobrevive recortes ni redimensionado (pendiente).
