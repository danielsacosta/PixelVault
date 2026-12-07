# 04 · App (Flutter)

Flutter 3.50 · Dart 3.14 · Material desde `package:material_ui` (el `flutter/material.dart` está obsoleto en 3.50).

## Librerías
| Uso | Paquete | Por qué |
|---|---|---|
| Estado | `flutter_riverpod` 3 | Notifiers testeables sin widgets, overrides para tests |
| Navegación | `go_router` 18 | Rutas declarativas y deep links (los secretos recibidos abrirán `/reveal/:id`) |
| Puente | `flutter_rust_bridge` 2.13 + `rust_builder` (cargokit) | Compila Rust en el build de Flutter para cada plataforma |
| Tipos del puente | `freezed` (solo generado) | Enums con datos del lado Dart |
| Tests | `flutter_test`, `integration_test` | Oficiales |

## Flujo de datos

```mermaid
sequenceDiagram
  participant W as Pantalla
  participant C as Controller (Notifier)
  participant D as Dominio (puro)
  participant G as EngineGateway
  participant R as Repositorio
  W->>C: intención (setMessage, seal…)
  C->>D: nuevo estado = estado.regla()
  C->>G: await sealImage(…)
  G-->>C: PvImage | EngineFailure
  C->>R: vault.add(…)
  C-->>W: estado inmutable → rebuild
```

- Las pantallas **no** tienen lógica: leen estado y mandan intenciones.
- Los controladores son `NotifierProvider.autoDispose.family` cuando dependen de un parámetro de ruta (`format`, `itemId`).
- El dominio son clases inmutables con `copyWith` y getters derivados (`canAdvance`, `remaining`).
- Los errores del motor llegan como `EngineFailure(kind)`; el controlador los traduce a frases cortas en español.

## Composición
`lib/app/bootstrap.dart` → `buildApp({required EngineGateway engine, bool onboardingDone})`:
- `main.dart`: `RustLib.init()` + `buildApp(engine: RustEngine())`.
- Tests de widget: `buildApp(engine: FakeEngine())`.
- E2E: `buildApp(engine: RustEngine())` con el motor real.

## Rutas (`app/routes.dart`)
| Ruta | Pantalla |
|---|---|
| `/onboarding` | Bienvenida (solo la primera vez) |
| `/` | Prisma (inicio) |
| `/hide/:format` | Esconder (`image` · `audio` · `video`) |
| `/reveal/:id` | Revelar un elemento de la bóveda |
| `/vault` | Bóveda |
| `/connect` · `/request` · `/parts` | Próximamente |

Transición única: fundido de 300 ms con `easeOutCubic`.

## Convenciones
- Archivos `snake_case.dart`, una clase pública principal por archivo.
- Texto de UI en español, en segunda persona, corto ([05-design-system § Voz](05-design-system.md#voz)).
- Nada de colores, tamaños o duraciones literales en pantallas: todo sale de `PvColors`, `PvType`, `PvSpace`, `PvMotion`.
- Todo elemento interactivo lleva una key de `PvKeys`.
- `flutter analyze` sin avisos (reglas estrictas en `analysis_options.yaml`), `dart format` a 160 columnas.
- Prohibido `print` (lint `avoid_print`).

## Persistencia
Hoy la bóveda y los ajustes viven en memoria (los repositorios exponen la API definitiva). M2 ([08-roadmap](08-roadmap.md)) los persiste cifrados en el dispositivo sin cambiar la API.
