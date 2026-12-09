# ADR 0007 · Sin CI remoto: todo se verifica en local

**Estado:** aceptada · 2026-12 · reemplaza la parte de CI de [ADR 0003](0003-e2e-linux-xvfb.md) · ajustada por [ADR 0008](0008-dispositivo-android-en-actions.md) (Actions solo como dispositivo Android bajo demanda)

## Contexto
El ciclo de desarrollo vive en `CLAUDE.md`, la skill `implement-skill` y `spec/`. Cada cambio ya pasa `tool/check.sh` y los E2E de su tamaño antes del commit. Un workflow de GitHub Actions repetía lo mismo después del push y no aportaba información nueva.

## Decisión
- No hay GitHub Actions ni otro CI remoto. Se borró `.github/workflows/`.
- La verificación es obligatoria: `tool/check.sh` para el código y, para las funcionalidades, el dispositivo de Actions (`tool/device.sh`) (ver [07-testing](../07-testing.md#apk)).
- Lo propio del móvil se prueba en un dispositivo Android bajo demanda en Actions ([ADR 0008](0008-dispositivo-android-en-actions.md)), nunca en cada push.

## Consecuencias
- ➕ Una sola fuente del ciclo: la skill. Nada que mantener en dos lugares.
- ➖ Nadie verifica de nuevo después del push: la disciplina de la skill es la única red.
