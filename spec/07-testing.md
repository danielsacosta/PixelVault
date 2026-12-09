# 07 · Pruebas y calidad

**Todo código lleva test.** Una funcionalidad no está hecha hasta que su prueba la verificó funcionando. El nivel de exigencia según el tamaño del cambio está en `.claude/skills/implement-skill/SKILL.md`.

## Pirámide

| Nivel | Dónde | Qué prueba | Velocidad |
|---|---|---|---|
| Unit Rust | `engine/crates/*/src` (`#[cfg(test)]`) y `pv_core/tests/` | Formato, cifrado, ECC, portadores, Shamir, robustez JPEG | segundos |
| Unit Dart | `app/test/{core,data,engine,features}` | Dominio puro, controladores con `ProviderContainer`, mapeos del puente | ms |
| Widget | `app/test/app/flows_test.dart`, `app/test/core/widgets_test.dart` | Pantallas y flujos completos con `FakeEngine` | segundos |
| E2E | `app/integration_test/` | La app real con el **motor Rust real** en un escritorio virtual | ~1 min |

## Comandos

```bash
tool/check.sh            # fmt + clippy + tests + cobertura (Rust y Dart)
tool/check.sh rust|dart  # solo una mitad
tool/coverage.sh [rust]  # solo las metas de cobertura
tool/e2e.sh smoke        # E2E mínimo: arranque y navegación
tool/e2e.sh full ["filtro"]  # todos los E2E, o los que coinciden
```
Salida: una línea por paso (`✓`/`✗`). Si algo falla, se imprimen solo las líneas relevantes y la ruta del log completo en `.logs/`.

## Metas de cobertura
| Alcance | Mínimo |
|---|---|
| `pv_core` (líneas) | **90 %** |
| App Dart, total | **85 %** |
| Cualquier archivo Dart | **70 %** |

Fuera de la meta unitaria (cubiertos por E2E): código generado (`lib/src/rust/`, `*.freezed.dart`), `lib/engine/rust_engine.dart` (adaptador fino del puente; sus mapeos puros sí tienen unit test), `lib/data/device_code_scanner.dart` (la cámara, solo en dispositivo) y `lib/main.dart`.

Los E2E usan el motor real y la bóveda cifrada real en una carpeta temporal. Lo único simulado es `MemoryMediaPort` y `MemoryCodeScanner`: en un escritorio virtual no hay galería, hoja de compartir ni cámara. Las identidades X25519, los códigos de conexión y el candado Solo para sí son los reales: un test sella en el celular de Ana, comprueba que un tercero no puede abrirlo y que el de Bea lo abre como "De Ana ✓" y la acepta. Los archivos que entran y salen por él son reales: PNG generados por el motor, un WAV generado en Dart (`integration_test/support/audio.dart`: acordes con armónicos y ruido suave, determinista) y un MP4 de verdad (`engine/crates/pv_video/tests/fixtures/high_bframes_rotated.mp4`: x264 High con cuadros B, rotación 90° y AAC). El audio se sella con Clave y se abre en otro celular; el video se sella y se revela; Tiempo se sella por "1 minuto" y se espera el trabajo real del motor.

## <a id="e2e"></a>E2E en este entorno (sin KVM)
Los contenedores en la nube no tienen `/dev/kvm`, así que no corre un emulador Android. En su lugar:
- La app se compila para **Linux desktop** (mismo Dart, mismo Rust vía cargokit) y corre en **Xvfb**, un servidor X virtual: `xvfb-run flutter test integration_test -d linux`.
- La ventana es de tamaño teléfono (412×915) para ejercitar el layout móvil.
- `PV_FAST_MOTION=true` acelera el movimiento 8× y apaga los bucles ambientales.
- `PV_FAST_TIME=true` hace que cada minuto de Tiempo sea un segundo de trabajo: el rompecabezas es el real, solo más corto.
- Dependencias del sistema: `xvfb clang cmake ninja-build pkg-config libgtk-3-dev libsecret-1-dev (`libsecret` lo pide `flutter_secure_storage` en Linux)`.
- Lo propio del móvil (permisos, recepción nativa, selectores) se prueba a mano en un dispositivo.

### E2E amigable desde el diseño
1. **Keys estables:** todo elemento interactivo tiene una key en `PvKeys` desde que se crea. Nunca se busca por texto para actuar; el texto solo se usa para afirmar.
2. **Robots:** `integration_test/robots/app_robot.dart` expresa intenciones (`hide(format, …, password:, time:)`, `hideImage`, `unlock`, `revealAll`, `scan`, `sealForConnection`). Un test se lee como una historia de 5–10 líneas.
3. **Esperas por condición, no por tiempo:** `waitFor(key)` sondea frames cortos; nada de `sleep` ni `pumpAndSettle` con animaciones ambientales.
4. **Fallas baratas en tokens:** si una espera vence, el error trae una línea con los textos visibles (`screen: … | …`) en vez de un volcado del árbol de widgets.
5. **Un solo punto de composición:** `buildApp(engine: RustEngine())`, igual que producción.
6. **Niveles:** `PV_E2E=smoke` corre solo el test de humo; `full`, todo.

### Lecciones ya aprendidas
- En escritorio, la conexión de texto puede quedar vieja tras un envío: el robot desenfoca y toca el campo antes de `enterText`.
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
No hay GitHub Actions ([ADR 0007](adr/0007-sin-ci-remoto.md)). Todo se verifica en local antes del commit, según el tamaño del cambio (skill `implement-skill`).

## <a id="apk"></a>APK
Requisitos: Android SDK con plataforma 36, build-tools 36 y NDK 28.2.13676358, más `rustup target add aarch64-linux-android armv7-linux-androideabi x86_64-linux-android`.

`tool/apk.sh [release|debug]` compila el APK (release por defecto, firmado con la clave de debug mientras no haya una de release) y verifica que toda biblioteca que pide `libpv_bridge.so` venga en el APK o sea del sistema. Si falta una, `dlopen` falla en `RustLib.init()` y la app se queda en el splash.
- `openh264` es C++ y enlaza `libc++_shared.so`, que Android no trae: `app/android/app/build.gradle.kts` la copia del NDK para cada ABI.
- El script borra `GeneratedPluginRegistrant.java` antes de compilar: el que deja `flutter test` incluye `integration_test` y rompe el release.
- Sin KVM, el APK se puede probar en un emulador x86_64 por software (`ANDROID_I_WANT_MY_TCG=yes emulator -avd … -accel off`): arranca en ~5 min y sirve para revisar el inicio y los flujos básicos.
