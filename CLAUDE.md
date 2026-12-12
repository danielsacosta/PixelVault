# CLAUDE.md · PixelVault

App móvil que esconde mensajes cifrados dentro de imágenes, audios y videos. Sin servidor y sin cuentas. Motor en Rust e interfaz en Flutter.

## Antes de cualquier cambio
1. **Sigue la skill `implement-skill`** (`.claude/skills/implement-skill/SKILL.md`). Mide el cambio (XS–XL) y cumple el nivel de pruebas, cobertura y E2E de ese tamaño. Es obligatoria, incluso para arreglos de una línea.
2. **Lee la spec** (`spec/`). Es la fuente de verdad: si el código y la spec no coinciden, corrige uno de los dos en el mismo cambio.
   - Producto y principios → `spec/01-vision.md`
   - Capas, carpetas y dependencias permitidas → `spec/02-architecture.md`
   - Formato, cifrado y portadores → `spec/03-engine.md`
   - Estado, navegación y convenciones → `spec/04-app.md`
   - Color, tipografía, página y movimiento → `spec/05-design-system.md`
   - Pantallas, criterios de aceptación y keys E2E → `spec/06-screens.md`
   - Pruebas (código en la sesión, funcionalidades en Android en Actions) → `spec/07-testing.md`
   - Hitos y estado → `spec/08-roadmap.md`

## Estructura
- `engine/crates/pv_core`: toda la lógica de negocio (Rust puro). `engine/crates/pv_bridge`: solo FFI.
- `app/lib/{app,core,engine,data,features/<f>/{domain,application,presentation}}`: Flutter.
- `app/lib/site/`: la landing en Flutter web (GitHub Pages, `.github/workflows/site.yml`). Solo usa `core/`, nunca el motor.
- `app/lib/src/rust/`: generado, no se edita. Para regenerar: `cd app && flutter_rust_bridge_codegen generate`.
- `tool/`: `check.sh`, `coverage.sh`, `apk.sh`, `device.sh` (+ `device-runner.sh`, `device-steps.sh`), `release.sh`.
- `app/maestro/`: flujos Maestro sobre el APK real.

## Comandos (salida corta; úsalos en vez de las herramientas directas)
```bash
export PATH=/opt/flutter/bin:$HOME/.cargo/bin:$PATH
tool/check.sh [rust|dart|tool]  # formato + lint + tests + metas de cobertura (el pre-push lo corre completo, tras tool/guard.sh)
tool/device.sh run|start|send|stop # funcionalidades: Android 16 en Actions, Maestro + E2E (skill §7b)
tool/release.sh [version|get]   # APK: prueba en el Release `apk` (o versión v<pubspec>), baja a .logs/apk/
```
Los logs completos quedan en `.logs/`: léelos con `grep` o `tail`, nunca enteros.
El hook `pre-push` (`.githooks/`) rechaza el push si `tool/check.sh` falla: corrige y vuelve a empujar, nunca `--no-verify`. Se activa con `git config core.hooksPath .githooks` (en las sesiones de Claude, solo).

## Reglas innegociables
- La lógica de negocio, el cifrado y el procesamiento de señal van solo en Rust. Dart solo ve `EngineGateway`.
- Si una prueba falla se arregla el código, nunca la prueba. Editar una prueba existente pide aprobación (hook) y el pre-push rechaza solo pruebas debilitadas (`tool/guard.sh`; el resto sube automático); `Pruebas-aprobadas: <motivo>` solo con aprobación explícita de la persona.
- Todo código lleva tests. Una funcionalidad está hecha solo cuando se verificó funcionando en Android (`tool/device.sh`, según su tamaño). No hay E2E ni emulador en la sesión.
- Todo widget interactivo tiene una key en `PvKeys`. El movimiento pasa por `PvMotion`. Los valores visuales salen de `PvColors`, `PvType` y `PvSpace`.
- Textos de la UI en español, en segunda persona y cortos. Nada por debajo de 14 px.
- Toda pantalla usa `PvPage`: toda la vista es una sola página que se desplaza entera (nada fijo arriba ni abajo, ningún scroll dentro de un elemento). Para volver, `context.back()` (nunca `pop` suelto).
- Se trabaja siempre en la rama `main` (commits y push directo, sin ramas de trabajo).
- Sin servidores, telemetría ni cuentas.
- **Prohibido usar sub-agentes** en este proyecto (la herramienta `Agent`/`Task` está denegada en `.claude/settings.json`). Todo el trabajo se hace directamente.
- Material se importa desde `package:material_ui/material_ui.dart` (no `flutter/material.dart`).
- Commits a nombre del autor del proyecto (`Daniel-Santiago-Acosta-1013`), sin líneas `Co-Authored-By`, `Claude-Session` ni ninguna mención a Claude.
- Licencia GNU GPL 3.0 (`GPL-3.0-only`): los archivos nuevos no necesitan cabecera, pero el código de terceros debe tener una licencia compatible con la GPL 3.0 y declararse en `NOTICE`.
