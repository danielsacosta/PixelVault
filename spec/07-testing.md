# 07 · Pruebas y calidad

**Todo código lleva test.** Una funcionalidad no está hecha hasta que su prueba la verificó funcionando. El nivel de exigencia según el tamaño del cambio está en `.claude/skills/implement-skill/SKILL.md`.

## Pirámide

| Nivel | Dónde | Qué prueba | Velocidad |
|---|---|---|---|
| Unit Rust | `engine/crates/*/src` (`#[cfg(test)]`) y `pv_core/tests/` | Formato, cifrado, ECC, portadores, Shamir, robustez JPEG | segundos |
| Unit Dart | `app/test/{core,data,engine,features}` | Dominio puro, controladores con `ProviderContainer`, mapeos del puente | ms |
| Widget | `app/test/app/flows_test.dart`, `app/test/core/widgets_test.dart` | Pantallas y flujos completos con `FakeEngine` | segundos |
| E2E | `app/integration_test/` | La app real con el **motor Rust real**, en el dispositivo Android de Actions | minutos |
| Plataforma | `app/maestro/*.yaml` | El APK real como lo usa una persona: arranque, selectores, keystore, reinicio | minutos |

## Dos capas, dos comandos
| Capa | Dónde corre | Comando |
|---|---|---|
| **Código**: unit Rust y Dart, widget, cobertura, formato y lint | En la sesión | `tool/check.sh [rust\|dart]` (`tool/coverage.sh [rust]` solo las metas) |
| **Funcionalidad**: E2E y flujos Maestro sobre el APK real | Solo en el dispositivo Android de Actions ([abajo](#android)) | `tool/device.sh` |

No hay E2E ni emulador en la sesión: todo lo que prueba una funcionalidad de punta a punta corre en Actions.

### <a id="pre-push"></a>Hook `pre-push`
`.githooks/pre-push` corre `tool/check.sh` completo antes de cada `git push` y rechaza el push si algo falla. Así nada llega a la rama (ni al dispositivo de Actions) sin pasar las pruebas de código.
- Se activa por clon con `git config core.hooksPath .githooks`. En las sesiones de Claude lo hace solo el `SessionStart` de `.claude/settings.json`.
- Prueba exactamente lo que se sube: exige que lo empujado sea `HEAD` y que no haya cambios sin commit.
- Corre en cualquier rama; el trabajo se hace siempre en `main`.
- Antes de `tool/check.sh` corre `tool/guard.sh`, que siempre se ejecuta, aunque el commit ya haya pasado. Compara lo que se sube con lo que ya estaba en el remoto y rechaza el push si bajó el número de pruebas o asserts en los archivos de prueba tocados, si subieron los `skip`, `#[ignore]` o las supresiones de lint y cobertura, si se borró una prueba o si se debilitó lo que corre las pruebas: un paso menos en `check.sh`, una meta de `coverage.sh` más baja, un pre-push que ya no llama al guardia o a `check.sh`, una configuración de Claude sin el hook o sin la prohibición de sub-agentes, reglas de lint más laxas, menos casos en las pruebas del guardia o del hook, o un cambio al guardia mismo. Agregar o mejorar verificaciones pasa solo. El pre-push corre el guardia tal como está en el remoto, así que un commit no puede aflojarlo y usarlo en el mismo push. Solo pasa con el trailer `Pruebas-aprobadas: <motivo>`, que exige la aprobación explícita de la persona.
- Las metas de cobertura son constantes en `coverage.sh`: ninguna variable de entorno las baja.
- En la sesión, el hook `PreToolUse` `.claude/hooks/protect_tests.py` pide aprobación antes de editar pruebas existentes o esos archivos con el editor. Los comandos de Bash no piden aprobación: lo que cambien lo atrapa el guardia. `tool/check.sh tool` prueba el guardia y el hook.
- Un commit que ya pasó no se vuelve a probar (por ejemplo, al empujarlo de nuevo).
- Ignora las ramas de control del dispositivo (`device-*`) y el borrado de ramas.
- `--no-verify` no se usa.

Salida: una línea por paso (`✓`/`✗`). Si algo falla, se imprimen solo las líneas relevantes y la ruta del log completo en `.logs/`.

## Metas de cobertura
| Alcance | Mínimo |
|---|---|
| `pv_core` (líneas) | **90 %** |
| App Dart, total | **85 %** |
| Cualquier archivo Dart | **70 %** |

Fuera de la meta unitaria (cubiertos por E2E): código generado (`lib/src/rust/`, `*.freezed.dart`), `lib/engine/rust_engine.dart` (adaptador fino del puente; sus mapeos puros sí tienen unit test), `lib/data/device_code_scanner.dart` (la cámara, solo en dispositivo) y `lib/main.dart`.

Los E2E usan el motor real y la bóveda cifrada real en una carpeta temporal. Lo único simulado es `MemoryMediaPort` y `MemoryCodeScanner`, para que cada historia controle sus archivos y códigos; la galería, el selector y el keystore reales los cubren los flujos Maestro. Las identidades X25519, los códigos de conexión y el candado Solo para sí son los reales: un test sella en el celular de Ana, comprueba que un tercero no puede abrirlo y que el de Bea lo abre como "De Ana ✓" y la acepta. Los archivos que entran y salen por él son reales: PNG generados por el motor, un WAV generado en Dart (`integration_test/support/audio.dart`: acordes con armónicos y ruido suave, determinista) y un MP4 de verdad (`engine/crates/pv_video/tests/fixtures/high_bframes_rotated.mp4`: x264 High con cuadros B, rotación 90° y AAC). El audio se sella con Clave y se abre en otro celular; el video se sella y se revela; Tiempo se sella por "1 minuto" y se espera el trabajo real del motor.

## <a id="e2e"></a>E2E (`integration_test`)
Corren en el dispositivo de Actions con `tool/device.sh … "e2e[:tier[:nombre]]"` (`flutter drive --profile`).
- `PV_FAST_MOTION=true` acelera el movimiento 8× y apaga los bucles ambientales.
- `PV_FAST_TIME=true` hace que cada minuto de Tiempo sea un segundo de trabajo: el rompecabezas es el real, solo más corto.
- `PV_E2E=smoke|full` elige el nivel y `PV_E2E_ONLY` filtra por nombre.

### E2E amigable desde el diseño
1. **Keys estables:** todo elemento interactivo tiene una key en `PvKeys` desde que se crea. Nunca se busca por texto para actuar; el texto solo se usa para afirmar.
2. **Robots:** `integration_test/robots/app_robot.dart` expresa intenciones (`hide(format, …, password:, time:)`, `hideImage`, `unlock`, `revealAll`, `scan`, `sealForConnection`). Un test se lee como una historia de 5–10 líneas.
3. **Esperas por condición, no por tiempo:** `waitFor(key)` sondea frames cortos; nada de `sleep` ni `pumpAndSettle` con animaciones ambientales.
4. **Fallas baratas en tokens:** si una espera vence, el error trae una línea con los textos visibles (`screen: … | …`) en vez de un volcado del árbol de widgets.
5. **Un solo punto de composición:** `buildApp(engine: RustEngine())`, igual que producción.
6. **Niveles:** `PV_E2E=smoke` corre solo el test de humo; `full`, todo.

### Lecciones ya aprendidas
- La conexión de texto puede quedar vieja tras un envío: el robot desenfoca y toca el campo antes de `enterText`.
- Un `pump` dibuja un solo frame y go_router aplica el push en el siguiente: los helpers de widget test bombean varios frames cortos (`settle()`).
- Argon2 sin optimizar tarda segundos: las dependencias Rust se optimizan también en debug.
- Con el motor real, medir "qué sobrevive" tarda: el usuario puede salir antes. Los controladores `autoDispose` leen sus dependencias antes del primer `await` y revisan `ref.mounted` después de cada uno (tests de regresión en `hide_controller_test` y `reveal_controller_test`).
- En widget tests, un `Future.delayed(Duration.zero)` no se cumple hasta bombear frames: `FakeEngine` solo espera si tiene un retraso configurado.
- `FakeEngine` imita audio y video con archivos de bytes mágicos (`FakeEngine.audio()`, `FakeEngine.video()`, "FAUD"/"FVID") y Tiempo con un contador: la "solución" es el número de pasos dados. Así los tests de controlador cubren reanudar y guardar el progreso sin hacer aritmética de 2048 bits.
- H.264 cuantiza fuerte las zonas planas: con QP ≥ 18 un video de fondo liso perdía la mitad de los bits. Los cuadros portadores van a QP 16 y sellar vuelve a leer antes de devolver el archivo.

## Calidad de código
- **Rust:** `cargo fmt` (120 col), `cargo clippy --all-targets -D warnings`, sin `unsafe`, sin `unwrap()` fuera de tests.
- **Dart:** `flutter analyze` sin avisos con reglas estrictas (`strict-casts`, `strict-raw-types`, `prefer_final_locals`, `unawaited_futures`, `avoid_print`…), `dart format` a 160 col.
- Nombres que dicen qué hacen; comentarios que dicen **por qué**.
- Sin código muerto ni TODO sin hito en [08-roadmap](08-roadmap.md).

## Sin CI remoto
Nada corre en cada push ([ADR 0007](adr/0007-sin-ci-remoto.md)). Todo se verifica antes del commit, según el tamaño del cambio (skill `implement-skill`). Actions solo se usa como dispositivo Android bajo demanda.

## <a id="android"></a>Android real: Actions + Maestro
**Versión de referencia: Android 16 (API 36).** El dispositivo y todo flujo Maestro apuntan a esa versión. Cambiarla es una decisión de spec: se actualiza aquí y en `android-device.yml` a la vez.

`android-device.yml` ([ADR 0008](adr/0008-dispositivo-android-en-actions.md)) es un emulador Android 16 (API 36) con KVM en un runner de Actions. Se maneja desde la sesión con `tool/device.sh` y prueba el commit ya empujado.

`android-apk.yml` también se lanza solo a pedido, con `tool/release.sh`: compila el APK release para arm64, arm y x64 (firmado con la clave de depuración) y lo publica:
- **Prueba** (`tool/release.sh`): en el Release `apk`, marcado prerelease. Hay uno solo: cada build lo reemplaza. Es el que se pasa al teléfono para probar; la landing no lo muestra.
- **Versión** (`tool/release.sh version`): en un Release nuevo `v<versión de app/pubspec.yaml>`, marcado como el último, que nunca se borra. Si ese número ya existe, se niega: primero se sube la versión del pubspec. La landing ofrece el último y lista los anteriores.

`tool/release.sh get` baja el build de prueba actual a `.logs/apk/`. Los APK nunca se guardan en ramas.

| Comando | Qué hace |
|---|---|
| `tool/device.sh run "<palabras>"` | Lanza un runner, corre lo pedido y lo apaga (6–10 min) |
| `tool/device.sh start [min]` / `send "<palabras>"` / `stop` | Sesión: el dispositivo queda prendido; cada `send` recompila solo lo cambiado (1–3 min) |
| `tool/device.sh shot <ruta>` | Baja una captura del reporte a `.logs/device/` |

- **Palabras:** `smoke` (el APK pasa del splash) · `maestro` / `maestro:<flujo>` · `e2e[:tier[:nombre]]` (`integration_test` con `flutter drive --profile`; espacios del nombre como `_`). · `screenshots`: no es una prueba. Recorre la app con `app/maestro/readme/screenshots.yaml` en pantalla de teléfono (1080×2280) y con la barra de estado limpia, y deja las capturas en `shots/readme/` y los cuadros de las animaciones en `shots/frames/`. Son las del README (`.github/assets/screens/`). El logo, el banner y la foto del faro los genera `tool/gen_readme_assets.py` con los colores y la fuente de la app.
- **Reporte** (rama `device-results`, `result.md`): una línea ✓/✗ por paso con su tiempo y, si falla, el paso de Maestro, el error, los textos visibles (`screen:`), los errores de Flutter (`log:`) y la captura. Mientras corre, `now:` dice en qué paso va. Cada paso tiene un tiempo límite.
- **Galería:** antes de cada pedido se copia `pv-photo.png` a `Pictures/` y `Download/`.
- **Piezas:** `tool/device.sh` (sesión) · `tool/device-runner.sh` (bucle del runner) · `tool/device-steps.sh` (pasos; se recargan en cada pedido) · `app/maestro/*.yaml` (flujos).

### Maestro
- Un flujo por funcionalidad que toque la plataforma, corto: selecciona por `id:` y afirma por texto. `subflows/skip-onboarding.yaml` espera el primer frame y salta la bienvenida.
- Los `id` son los valores de `PvKeys`: los widgets base (`PvButton`, `IconSquare`, `BackSquare`, `HoldButton`, `PvField`) los exponen con `Semantics(identifier: semanticsId(key))`, que Android publica como resource-id.
- **Archivos sembrados** (`seed_media` en `tool/device-steps.sh`): `pv-photo.png` (galería), un audio de voz sintética de **5 minutos** (`pv-audio.wav`, ffmpeg `aevalsrc`) y un video H.264 High de **2 minutos** (`pv-video.mp4`, ffmpeg `testsrc2`). Son más largos que los límites anteriores (3 min y 1 min) a propósito: `hide-audio` y `hide-video` sellan con ellos en el APK real, desde el selector del sistema hasta "qué sobrevive".
- `HoldButton` se mantiene con un `swipe` lento desde el botón (`from: id:`, `direction: LEFT`, `duration` mayor que el tiempo de sellado): moverse no lo suelta y no depende del tamaño de pantalla.

## <a id="apk"></a>APK
Requisitos: Android SDK con plataforma 36, build-tools 36 y NDK 28.2.13676358, más `rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android`.

El dispositivo compila el APK con `tool/apk.sh [release|debug]` (release por defecto, firmado con la clave de debug mientras no haya una de release), que verifica que toda biblioteca que pide `libpv_bridge.so` venga en el APK o sea del sistema. Si falta una, `dlopen` falla en `RustLib.init()` y la app se queda en el splash.
- `openh264` es C++ y enlaza `libc++_shared.so`, que Android no trae: `app/android/app/build.gradle.kts` la copia del NDK para cada ABI.
- El script borra `GeneratedPluginRegistrant.java` antes de compilar: el que deja `flutter test` incluye `integration_test` y rompe el release.

## <a id="landing"></a>Landing
La landing (`app/lib/site/`) se prueba como el resto del Dart, en la sesión: `test/site/` cubre el PNG, las versiones, los medios de las demostraciones y la página en ancho de escritorio y de teléfono (sin desbordes). `.github/workflows/site.yml` solo compila y publica en GitHub Pages: al cambiar la landing, `core/` o `app/web/`, después de cada APK y a pedido. No es CI: no corre pruebas.
