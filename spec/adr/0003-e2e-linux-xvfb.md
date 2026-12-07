# ADR 0003 · E2E en Linux desktop con Xvfb

**Estado:** aceptada · 2026-12

## Contexto
Las sesiones de desarrollo corren en contenedores sin `/dev/kvm`, así que un emulador Android no arranca o es inusablemente lento. Igual se quiere verificar cada funcionalidad de punta a punta con el motor real.

## Decisión
- Los E2E (`integration_test`) corren sobre el target **Linux desktop** dentro de **Xvfb**, con el motor Rust real, ventana tamaño teléfono y `PV_FAST_MOTION`.
- Los tests usan keys estables, robots y esperas por condición. Al fallar, imprimen una línea con lo visible.
- El emulador Android se añade en CI, donde hay KVM.

## Consecuencias
- ➕ E2E reproducibles en cualquier contenedor Linux en ~1 min con build caliente.
- ➕ Mismo Dart y mismo Rust que en móvil.
- ➖ No cubre detalles de plataforma móvil (permisos, share intents): esos van al emulador en CI.
