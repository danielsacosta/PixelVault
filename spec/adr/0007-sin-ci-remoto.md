# ADR 0007 · Sin CI remoto: todo se verifica en local

**Estado:** aceptada · 2026-12 · reemplaza la parte de CI de [ADR 0003](0003-e2e-linux-xvfb.md)

## Contexto
El ciclo de desarrollo vive en `CLAUDE.md`, la skill `implement-skill` y `spec/`. Cada cambio ya pasa `tool/check.sh` y los E2E de su tamaño antes del commit. Un workflow de GitHub Actions repetía lo mismo después del push y no aportaba información nueva.

## Decisión
- No hay GitHub Actions ni otro CI remoto. Se borró `.github/workflows/`.
- La verificación es local y obligatoria: `tool/check.sh`, `tool/e2e.sh` y, cuando toca Android, `flutter build apk` (ver [07-testing](../07-testing.md#apk)).
- Lo propio del móvil (permisos, recepción nativa, selectores) se prueba a mano en un dispositivo.

## Consecuencias
- ➕ Una sola fuente del ciclo: la skill. Nada que mantener en dos lugares.
- ➖ Nadie verifica de nuevo después del push: la disciplina de la skill es la única red.
