# ADR 0008 · Dispositivo Android bajo demanda en GitHub Actions

**Estado:** aceptada · 2026-12 · ajusta [ADR 0007](0007-sin-ci-remoto.md)

## Contexto
Las sesiones en la nube no tienen KVM: un emulador por software tarda ~8 min en arrancar y la interfaz se traba. Los E2E en Linux desktop no ven lo propio de Android (bibliotecas nativas, selectores, keystore, arranque): el bug del splash ([commit d0a0d00](../07-testing.md#apk)) pasó todos los tests. Los runners de GitHub Actions sí tienen KVM.

## Decisión
- Sigue sin haber CI: nada corre en cada push. `android-device.yml` solo se lanza a pedido (`workflow_dispatch`), desde la sesión con `tool/device.sh`.
- El runner es un **dispositivo**: compila el APK del commit pedido, arranca un emulador Android 16 (API 36, una versión actual) con KVM y corre lo pedido. En modo sesión queda prendido y atiende pedidos nuevos: la sesión escribe en la rama `device-request`, el runner responde en `device-results` con un reporte corto, capturas y logs.
- Las pruebas de plataforma usan **Maestro** (CLI gratuita, flujos YAML en `app/maestro/`) sobre el APK real. Los E2E de `integration_test` corren ahí (`e2e`).
- Es el **único** lugar de pruebas de punta a punta: se quitaron los E2E en Linux desktop con Xvfb ([ADR 0003](0003-e2e-linux-xvfb.md)) y el emulador local por software. En la sesión solo se prueba el código (`tool/check.sh`).
- Los pasos de un pedido (`tool/device-steps.sh`) se leen del commit bajo prueba: se corrigen sin reiniciar la sesión.

## Consecuencias
- ➕ Android real en el ciclo agéntico: probar, leer el reporte, corregir y volver a probar en 1–3 min con build caliente.
- ➕ Sin servidores propios ni cuentas nuevas: solo Actions del repo.
- ➖ Consume minutos de Actions: las sesiones tienen límite de tiempo y se cierran al terminar.
- ➖ Dos ramas de control (`device-request`, `device-results`) que no son historia del proyecto.
