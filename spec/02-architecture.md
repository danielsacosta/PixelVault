# 02 · Arquitectura

## Vista general

```mermaid
flowchart TB
  subgraph App["app/ · Flutter (Dart)"]
    UI["features/*/presentation<br/>pantallas y widgets"] --> APP["features/*/application<br/>controladores Riverpod"]
    APP --> DOM["features/*/domain<br/>reglas puras"]
    APP --> DATA["data/<br/>repositorios"]
    APP --> GW["engine/EngineGateway<br/>(interfaz)"]
    UI --> CORE["core/<br/>diseño · página · movimiento · keys"]
  end
  GW -->|RustEngine| BR["engine/crates/pv_bridge<br/>flutter_rust_bridge"]
  GW -.->|FakeEngine en tests| FK[(memoria)]
  BR --> CORE_RS["engine/crates/pv_core<br/>cifrado · ECC · portadores · Tiempo"]
  BR --> VID["engine/crates/pv_video<br/>MP4 · H.264"]
  VID --> CORE_RS
```

**Regla de oro:** toda la lógica de negocio sensible (formato, cifrado, corrección de errores, portadores) vive en **Rust**. Flutter solo dibuja, orquesta y guarda estado de UI.

## Repositorio

```
.
├── engine/                     Rust workspace
│   └── crates/
│       ├── pv_core/            Motor puro: sin I/O, sin FFI, 100 % testeable
│       ├── pv_video/           Archivos de video: MP4/H.264 (OpenH264, mp4)
│       └── pv_bridge/          Capa FFI: tipos planos + flutter_rust_bridge
├── app/                        Flutter (Android, iOS; Linux para E2E)
│   ├── lib/
│   │   ├── main.dart           Arranque: inicia Rust y llama a bootstrap
│   │   ├── app/                Composición: bootstrap, router, rutas, MaterialApp
│   │   ├── core/               Transversal y sin estado de negocio
│   │   │   ├── design/         tokens, tema, widgets atómicos (PixelBox, PvButton, PvPage…)
│   │   │   ├── motion/         progreso, curvas, HoldDriver, CarrierView (sellar/revelar)
│   │   │   └── testing/        PvKeys: keys estables para E2E
│   │   ├── engine/             EngineGateway + RustEngine + FakeEngine + provider
│   │   ├── data/               Bóveda, ajustes, conexiones, identidad, almacenamiento cifrado,
│   │   │                       llavero, MediaPort y CodeScanner
│   │   ├── site/               Landing en Flutter web (GitHub Pages): no es parte de la app
│   │   ├── features/<f>/       Una carpeta por funcionalidad
│   │   │   ├── domain/         Estado inmutable y reglas puras
│   │   │   ├── application/    Notifier que conecta dominio, motor y datos
│   │   │   └── presentation/   Pantallas y widgets propios de la feature
│   │   └── src/rust/           Generado por flutter_rust_bridge (no editar)
│   ├── test/                   Unit + widget (espeja lib/)
│   ├── integration_test/       E2E con el motor real + robots
│   └── rust_builder/           Plugin cargokit que compila pv_bridge
├── spec/                       Esta especificación
├── tool/                       check.sh · coverage.sh · apk.sh · device.sh
├── .claude/skills/             implement-skill
└── CLAUDE.md                   Guía para sesiones de Claude
```

## Dependencias permitidas (de arriba hacia abajo, nunca al revés)

| Capa | Puede importar | Nunca importa |
|---|---|---|
| `presentation` | application, domain, core, `app/routes.dart` | `src/rust`, otra feature¹ |
| `application` | domain, data, engine (interfaz) | presentation, `src/rust` |
| `domain` | `engine/engine_gateway.dart` (tipos), core/motion | Flutter widgets, Riverpod, data |
| `data` | engine (tipos) | features |
| `engine/rust_engine.dart` | `src/rust` | — es el **único** archivo que toca el puente |
| `core` | Flutter, material_ui | features, data, engine |
| `site` | core, tipos de `engine/engine_gateway.dart`, `package:web` (solo `site/main.dart`) | features, data, `src/rust`, `rust_engine.dart`: la landing nunca carga el motor |
| `pv_bridge` | pv_core, pv_video | — |
| `pv_video` | pv_core, openh264, mp4 | lógica de portador, cifrado (los toma de pv_core) |
| `pv_core` | crates puros (aes-gcm, argon2, reed-solomon, rustfft, symphonia, ropus, num-bigint-dig…) | FFI, I/O, red |

¹ Si dos features necesitan lo mismo, se sube a `core/` (UI) o `data/` (estado).

## Principios
- **Atómico.** Un archivo, una responsabilidad. Widgets de diseño pequeños y combinables (`PixelBox` → `PvButton` → `HoldButton`).
- **Lógica pura primero.** Toda regla vive en una función o clase inmutable sin Flutter (`HideState`, `revealFrame`, `HoldDriver`) y se prueba en milisegundos.
- **Un solo punto de composición.** `buildApp(engine:)` arma la app para producción, tests de widget y E2E. Cambiar el motor es cambiar un argumento.
- **Puertas tipadas.** Dart ve `EngineGateway` y `EngineFailure`; nunca excepciones de FFI ni enums generados.
- **E2E desde el diseño.** Todo elemento interactivo tiene una key en `PvKeys` desde el primer commit. El movimiento obedece a `PV_FAST_MOTION`.

## Cómo crece
| Necesito… | Hago… |
|---|---|
| Una pantalla nueva | `features/<f>/{domain,application,presentation}` + ruta en `routes.dart`/`router.dart` + keys en `PvKeys` + sección en [06-screens](06-screens.md) |
| Una operación nueva del motor | Función en `pv_core::api` con tests → envoltura en `pv_bridge::api` → `flutter_rust_bridge_codegen generate` → método en `EngineGateway`, `RustEngine` y `FakeEngine` |
| Un portador nuevo | Módulo en `pv_core/src/media/` que escriba y lea bits (como `image`, `audio`, `video`); `seal_bits`/`read_bits`/`open` hacen el resto. Si el formato de archivo necesita C, va en un crate aparte (como `pv_video`). En Dart: una rama en `data/carriers.dart` y en `mediaKind` |
| Un candado nuevo | Variante en `LockKind`/`LockSpec`, lógica en `pv_core`, opción en `lockOptions` con `available: true` |
| Persistencia | Otra implementación de `VaultStorage` en `data/` ([04-app § Persistencia](04-app.md#persistencia)) |
| Acceso a archivos del teléfono | Método nuevo en `MediaPort`, en `DeviceMediaPort` y en `MemoryMediaPort` |
| Otro sensor (cámara, etc.) | Una puerta como `CodeScanner`: interfaz en `data/`, versión real (excluida de cobertura) y versión en memoria para tests y E2E |

## Regenerar el puente
```bash
cd app && flutter_rust_bridge_codegen generate   # lee flutter_rust_bridge.yaml
```
