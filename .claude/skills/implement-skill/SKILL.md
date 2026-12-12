---
name: implement-skill
description: Proceso obligatorio para implementar cualquier cosa en PixelVault (motor Rust o app Flutter), desde un arreglo de una línea hasta la app completa. Mide el cambio (XS, S, M, L, XL) y fija el nivel de pruebas, cobertura, E2E, calidad y documentación que le corresponde. Úsala antes de escribir código: funcionalidades, arreglos, refactors, pantallas nuevas, operaciones nuevas del motor.
---

# Implement skill · PixelVault

Todo cambio sigue el mismo ciclo. Lo único que cambia es la profundidad, y eso lo decide el tamaño.

```
1 Medir → 2 Leer la spec → 3 Test primero → 4 Código → 5 Test → 6 Cobertura (local) → 7 La app en Android, en Actions, según tamaño → 8 Spec y docs → 9 Commit
```

## 1 · Mide el cambio

| Tamaño | Qué es | Ejemplos |
|---|---|---|
| **XS** | Arreglo mínimo, ≤ 20 líneas, un archivo, sin comportamiento nuevo | errata, color, off-by-one, texto |
| **S** | Arreglo o ajuste pequeño dentro de una funcionalidad | una validación, un mensaje de error nuevo, ajustar un widget |
| **M** | Funcionalidad pequeña o cambio que cruza capas dentro de una funcionalidad | una opción de candado en la UI, un estado nuevo de pantalla, un campo nuevo del motor |
| **L** | Funcionalidad grande: pantalla nueva, operación nueva del motor, portador nuevo | pantalla Conectar, portador de audio, bóveda persistente |
| **XL** | Transversal o toda la app | cambio de arquitectura, versión nueva del formato, un hito de `spec/08-roadmap.md` |

Si dudas, toma el tamaño siguiente. Es mejor partir un L o XL en pasos M que se puedan verificar por separado.

## 2 · Lee antes de escribir
- **XS–S:** la sección de la spec de la pantalla o módulo que tocas (`spec/06-screens.md` o `spec/03-engine.md`).
- **M:** además `spec/02-architecture.md` (dependencias permitidas) y `spec/04-app.md`.
- **L–XL:** toda la carpeta `spec/`, y un ADR nuevo en `spec/adr/` si decides algo difícil de revertir.

## 3–5 · Test → código → test (siempre)
- Escribe o actualiza primero el test **que falla** para el comportamiento que quieres. En un XS, el test que reproduce el bug.
- Pon la lógica en la capa **pura**: Rust `pv_core`, o Dart `domain/`. Los widgets y controladores quedan delgados.
- Dónde va cada test:

| Qué cambió | Test obligatorio |
|---|---|
| `pv_core` | `#[cfg(test)]` en el módulo; si afecta la robustez, `pv_core/tests/` |
| `pv_bridge` | Test de traducción de errores y tipos en `api/engine.rs` |
| `domain/` (Dart) | Test unitario en `test/features/` |
| `application/` | Test con `ProviderContainer` y `FakeEngine` |
| `presentation/` o flujo | Test de widget en `test/app/flows_test.dart` (o un archivo hermano) con `pumpPixelVault` |
| `core/design` | Test de widget en `test/core/` |
| Función nueva del puente | Método en `EngineGateway`, `RustEngine` **y** `FakeEngine`, más un test de mapeo |

- **Amigable con E2E desde la primera línea:** todo widget interactivo lleva una key en `PvKeys`; el movimiento lo maneja `PvMotion` (respeta `PV_FAST_MOTION`); nada de duraciones ni colores literales.

## 6 · Cobertura
`tool/check.sh` la exige: `pv_core` ≥ 90 %, Dart ≥ 85 % en total y ≥ 70 % por archivo. Un cambio nunca baja la cobertura de los archivos que toca.

## 7 · Pruebas según el tamaño: código en local, la app en Actions

Dos capas y nada más:
- **Código → siempre en local** (la sesión): tests unitarios y de widget, cobertura, formato y lint con `tool/check.sh`. Nunca se corren en Actions ni se crean workflows para eso. **El hook `pre-push` (`.githooks/pre-push`) lo corre solo en cada `git push`**: si algo falla, el push se rechaza; corrige lo que dice y vuelve a hacer push. Nunca uses `--no-verify`. Mientras iteras, corre `tool/check.sh <mitad>` para no esperar al push.
- **Las pruebas no se debilitan.** Si una prueba falla, se arregla el código, no la prueba. Dos defensas lo hacen cumplir:
  - El hook de Claude (`.claude/hooks/protect_tests.py`) pide aprobación a la persona antes de editar una prueba existente, un módulo `#[cfg(test)]`, un flujo Maestro o un archivo que corre las pruebas (`check.sh`, `coverage.sh`, los hooks, la configuración de lint). Crear pruebas nuevas es libre y los comandos de Bash nunca piden aprobación.
  - El guardia del pre-push (`tool/guard.sh`) mira el resultado final, sin importar cómo se hizo el cambio, y rechaza el push solo si las pruebas se debilitan: menos pruebas o asserts, más `skip`/`#[ignore]`/supresiones, un archivo de prueba borrado, una meta de cobertura más baja, un paso menos en `check.sh`, un pre-push que ya no corre el guardia o un cambio al guardia mismo. Agregar o mejorar verificaciones pasa solo: los push siguen siendo automáticos. Juzga el guardia que ya estaba subido, no el del commit.
  - Solo si la persona lo aprobó en la conversación (la prueba estaba mal), el commit lleva `Pruebas-aprobadas: <motivo>`. Nunca lo agregues por tu cuenta.
- **La app → siempre en Actions**: emular, instalar el APK y probar las funcionalidades de punta a punta (Maestro y E2E) solo con `tool/device.sh` (§7b). En la sesión no hay E2E ni emulador.

| Tamaño | Código (`tool/check.sh`) | Funcionalidad en Android (`tool/device.sh`, §7b) |
|---|---|---|
| **XS** | La mitad que tocaste (`rust` o `dart`) | Ninguna, salvo que toque un flujo o lo nativo → `smoke` |
| **S** | La mitad que tocaste | Si toca UI o lo nativo → `maestro:<flujo afectado>` |
| **M** | Todo | `maestro:<flujo afectado>` y, si cambió la lógica del flujo, `e2e:full:<test>`; si el flujo es nuevo, agrega el paso al flujo Maestro o al robot |
| **L** | Todo | Flujo Maestro nuevo y/o test E2E nuevo (robot + 5–10 líneas) + `smoke maestro e2e:full` |
| **XL** | Todo | `smoke maestro e2e:full` + revisar todo `integration_test/` y `app/maestro/` |

"Lo nativo": `android/` (Gradle, manifiesto, Kotlin), plugins, bibliotecas nativas del motor, selectores, compartir, keystore, permisos y el arranque (`main.dart`).

## 7b · Android real: Actions + Maestro, en bucle
**Siempre se trabaja en `main`**: commits y push van directo a `main`, sin ramas de trabajo. Para probar en el dispositivo hay que hacer push primero: el push pasa por el hook `pre-push` (que corre en cualquier rama), así que lo que llega a `main` y al dispositivo ya pasó las pruebas de código.

Un emulador con KVM en GitHub Actions corre el APK real (motor Rust para Android, keystore, selectores del sistema) y Maestro lo maneja como una persona. Se maneja desde la sesión con `tool/device.sh` (`spec/07-testing.md#android`). Siempre prueba el commit **ya empujado** a `main`.

| Comando | Para qué | Tiempo |
|---|---|---|
| `tool/device.sh run "<palabras>"` | Una verificación suelta | 6–10 min |
| `tool/device.sh start [min]` | Abrir una sesión: el dispositivo queda prendido | ~3–6 min |
| `tool/device.sh send "<palabras>"` | Probar en la sesión abierta | 1–3 min con build caliente |
| `tool/device.sh stop` | Cerrar la sesión (siempre al terminar) | segundos |

Palabras: `smoke` · `maestro` (todos los flujos) · `maestro:<flujo>` · `e2e[:tier[:nombre_con_guiones_bajos]]`.

**Bucle (proporcional al problema):**
1. Elige el modo: un solo chequeo → `run`. Algo que probablemente haya que iterar (flujo nuevo, bug nativo) → `start` y luego `send`.
2. Empuja el commit y pide **solo lo afectado** (`maestro:<flujo>`), no todo.
3. Si falla, lee en este orden y detente en cuanto entiendas la causa:
   1. El reporte que imprime el comando: paso fallido, error, `screen:` (textos visibles) y `log:` (errores de Flutter).
   2. `tool/device.sh shot <ruta>` y mira la captura, solo si el texto no alcanza.
   3. El log de la ruta que da el reporte (`raw logs/…`), con `grep`, nunca entero.
4. Corrige la causa (app, flujo o paso del dispositivo), haz commit, empuja y vuelve a pedir **lo mismo**. `tool/device-steps.sh` se recarga en cada pedido: arreglar un paso del dispositivo no pide reiniciar la sesión.
5. Con lo afectado en verde, una sola corrida amplia según el tamaño (tabla de §7) para descartar regresiones.
6. `tool/device.sh stop`.

**Límites:** si tras 3 intentos la causa sigue sin estar clara, detente y reporta lo que sabes (paso, error, captura) en vez de seguir probando a ciegas. No dejes sesiones abiertas: consumen minutos de Actions.

**APK para el teléfono:** `tool/release.sh` compila en Actions el commit empujado (~15 min), lo publica en el Release `apk` de GitHub (prerelease de prueba, uno solo, cada build reemplaza al anterior) y lo baja a `.logs/apk/`. `tool/release.sh version` publica en cambio una versión `v<pubspec>` que queda para siempre y sale en la landing: solo cuando la persona lo pide. `tool/release.sh get` solo baja el actual. Nunca se guardan APK en ramas.

**Flujos Maestro** (`app/maestro/*.yaml`): uno por funcionalidad que toque la plataforma, corto, seleccionando por `id:` (el valor de `PvKeys`, expuesto como `Semantics(identifier:)`) y afirmando por texto. Si un widget interactivo no tiene `identifier`, agrégalo con `semanticsId(PvKeys.x)`.

### Eficiencia de tokens (obligatoria)
- Usa los scripts de `tool/`: imprimen una línea por paso y, si algo falla, solo las líneas relevantes. **No** corras `flutter test` ni `cargo test` sueltos con salida detallada hacia el contexto.
- Lee el log completo (`.logs/*.log`) solo si el resumen no alcanza, y entonces con `grep` o `tail`, nunca entero.
- Para iterar sobre un test de código: `flutter test ruta/al/archivo_test.dart --plain-name "nombre"`. Sobre una funcionalidad: `tool/device.sh send "maestro:<flujo>"` o `"e2e:full:<nombre>"`.
- Un E2E que vence su espera ya imprime `screen: …` con los textos visibles: úsalo antes de agregar trazas.
- Quita cualquier traza temporal (`print`) antes de terminar.

## 8 · Spec y documentación
- **XS:** nada, salvo que la spec estuviera mal.
- **S–M:** actualiza los criterios de aceptación y las keys de la pantalla o módulo si cambiaron.
- **L:** sección de la spec + estado en `spec/08-roadmap.md` + README si lo ven los usuarios.
- **XL:** todo lo anterior + un ADR.

## 9 · Definición de hecho
- [ ] Push a `main` aceptado por el hook `pre-push` (guardia de pruebas ✓ y `tool/check.sh` completo ✓)
- [ ] Android real según el tamaño ✓ (y la sesión cerrada)
- [ ] El comportamiento nuevo tiene un test que fallaría sin el cambio
- [ ] Keys en `PvKeys` para cada elemento interactivo nuevo
- [ ] Sin colores, tamaños ni duraciones literales; sin `print`, sin `unwrap()` fuera de tests, sin código muerto
- [ ] Spec actualizada según el tamaño
- [ ] Commit pequeño en modo imperativo: `feat(hide): …`, `fix(engine): …`, `test(e2e): …`, `docs(spec): …`

## Reglas duras
- La lógica de negocio, el cifrado y el procesamiento de señal van **solo** en Rust (`pv_core`).
- Solo `lib/engine/rust_engine.dart` importa `lib/src/rust/`. Nunca edites código generado a mano: regenéralo con `flutter_rust_bridge_codegen generate`.
- Nunca saltes, borres ni debilites un test para quedar en verde. Si un test está mal, corrígelo y explica por qué.
- Toda pantalla usa `PvPage` (una sola página que se desplaza entera, sin nada fijo ni scroll dentro de elementos) y vuelve con `context.back()`.
- Sin servidores, telemetría ni cuentas (`spec/01-vision.md`).
- Sin sub-agentes (bloqueados en `.claude/settings.json`).
