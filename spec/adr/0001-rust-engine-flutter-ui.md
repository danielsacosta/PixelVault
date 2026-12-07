# ADR 0001 · Motor en Rust, interfaz en Flutter

**Estado:** aceptada · 2026-12

## Contexto
PixelVault cifra y esconde datos en el dispositivo, sin servidor. La lógica crítica (formato, criptografía, procesamiento de señal) debe ser rápida, segura en memoria, auditable y idéntica en Android e iOS. La interfaz es muy animada y pixel art.

## Decisión
- Toda la lógica de negocio vive en Rust (`pv_core`), sin I/O ni FFI.
- Flutter dibuja la interfaz y orquesta. Habla con Rust mediante flutter_rust_bridge 2 (`pv_bridge`), compilado por cargokit en el build de Flutter.
- Dart solo conoce la interfaz `EngineGateway`.

## Consecuencias
- ➕ Una sola implementación criptográfica, testeada con `cargo test` sin dispositivos.
- ➕ La UI se prueba con `FakeEngine` en milisegundos.
- ➖ El build necesita la toolchain de Rust. Mitigado con cargokit y documentado en el README.
- ➖ Regenerar el puente al cambiar la API (`flutter_rust_bridge_codegen generate`).
