---
name: implement-skill
description: Proceso obligatorio para implementar cualquier cosa en PixelVault (motor Rust o app Flutter), desde un arreglo de una línea hasta la app completa. Mide el cambio (XS, S, M, L, XL) y fija el nivel de pruebas, cobertura, E2E, calidad y documentación que le corresponde. Úsala antes de escribir código: funcionalidades, arreglos, refactors, pantallas nuevas, operaciones nuevas del motor.
---

# Implement skill · PixelVault

Todo cambio sigue el mismo ciclo. Lo único que cambia es la profundidad, y eso lo decide el tamaño.

```
1 Medir → 2 Leer la spec → 3 Test primero → 4 Código → 5 Test → 6 Cobertura → 7 E2E según tamaño → 8 Spec y docs → 9 Commit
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

## 7 · E2E según el tamaño

| Tamaño | Local | E2E |
|---|---|---|
| **XS** | `tool/check.sh rust` o `dart` (la mitad que tocaste) | Ninguno, salvo que toque un flujo → `tool/e2e.sh smoke` |
| **S** | `tool/check.sh <mitad>` | `tool/e2e.sh smoke` si toca UI |
| **M** | `tool/check.sh` | `tool/e2e.sh full "<test afectado>"`; si el flujo es nuevo, agrega un paso al robot |
| **L** | `tool/check.sh` | Test E2E nuevo para la funcionalidad (robot + test de 5–10 líneas) + `tool/e2e.sh full` |
| **XL** | `tool/check.sh` | `tool/e2e.sh full` + revisar todo `integration_test/` + `flutter build apk` en local |

Los E2E corren en este entorno sin emulador: Linux desktop + Xvfb + motor Rust real (`spec/07-testing.md#e2e`). El primer build tarda unos 40 s; los siguientes son más rápidos.

### Eficiencia de tokens (obligatoria)
- Usa los scripts de `tool/`: imprimen una línea por paso y, si algo falla, solo las líneas relevantes. **No** corras `flutter test` ni `cargo test` sueltos con salida detallada hacia el contexto.
- Lee el log completo (`.logs/*.log`) solo si el resumen no alcanza, y entonces con `grep` o `tail`, nunca entero.
- Para iterar sobre un test: `tool/e2e.sh full "nombre"` o `flutter test ruta/al/archivo_test.dart --plain-name "nombre"`.
- Un E2E que vence su espera ya imprime `screen: …` con los textos visibles: úsalo antes de agregar trazas.
- Quita cualquier traza temporal (`print`) antes de terminar.

## 8 · Spec y documentación
- **XS:** nada, salvo que la spec estuviera mal.
- **S–M:** actualiza los criterios de aceptación y las keys de la pantalla o módulo si cambiaron.
- **L:** sección de la spec + estado en `spec/08-roadmap.md` + README si lo ven los usuarios.
- **XL:** todo lo anterior + un ADR.

## 9 · Definición de hecho
- [ ] `tool/check.sh` (o su mitad en XS/S) todo ✓
- [ ] E2E según el tamaño ✓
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
