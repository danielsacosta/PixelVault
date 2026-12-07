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
| `/inbox` | Recibir: elige o recibe un archivo, verifica que guarda un secreto y abre `/reveal/:id` |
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

## Composición con el dispositivo
`buildApp` recibe, además del motor, dos puertas al teléfono. Las dos tienen una versión en memoria para tests:

| Puerta | En la app | En tests y E2E |
|---|---|---|
| `VaultStorage` (`data/storage.dart`) | `EncryptedStorage`: archivos cifrados en la carpeta privada de la app | `MemoryStorage` (widget) · `EncryptedStorage` en carpeta temporal (E2E) |
| `MediaPort` (`data/media_port.dart`) | `DeviceMediaPort`: file_picker, share_plus y el canal `pixelvault/incoming` | `MemoryMediaPort`: selecciones en cola, compartidos registrados |

`main.dart` abre `EncryptedStorage` y llama a `loadApp`, que lee bóveda y ajustes **antes del primer frame**. Así el router sabe si mostrar la bienvenida y la bóveda aparece completa.

## Persistencia
- **Bóveda:** `VaultNotifier` cambia el estado al instante y encola las escrituras en orden, así el índice en disco nunca retrocede. `VaultItem` guarda solo metadatos; el archivo (PNG sellado o imagen recibida) se lee bajo demanda con `fileOf(id)`.
- **Cifrado:** todo archivo se sella con `vaultSeal` del motor (AES-256-GCM) usando una clave aleatoria de 32 bytes que guarda el llavero del sistema (`SecureKeyStore`: Keychain en iOS, Keystore en Android). Sin la clave, los archivos no sirven.
- **Disposición en disco:** `vault/index.pv` (ítems), `vault/<id>.pv` (archivos), `vault/settings.pv` (ajustes). Se escribe a un `.tmp` y se renombra, así un cierre inesperado nunca deja un archivo a medias.
- **Clave perdida** (reinstalación o copia restaurada sin llavero): los archivos ya no se pueden abrir, así que se borran y la bóveda empieza vacía.
- **Duplicados:** recibir el mismo archivo dos veces abre el mismo ítem (huella FNV-1a, `fingerprintOf`).

## Recibir archivos de otras apps
- **Android:** `MainActivity` declara `SEND` y `VIEW` para `image/*`. Lee el archivo (máx. 64 MiB) y lo entrega por `pixelvault/incoming`: `takeInitial` si abrió la app, o `file` si ya estaba abierta.
- **iOS:** `CFBundleDocumentTypes` (PNG, JPEG, WebP) pone a PixelVault en "Abrir en…". `IncomingFilesPlugin` (en `AppDelegate.swift`) recibe la URL por el ciclo de vida de escena de Flutter y la entrega por el mismo canal.
- **Dart:** `PixelVaultApp` escucha `MediaPort.incoming`, pasa el archivo a `InboxController.receive` y abre `/inbox`.
