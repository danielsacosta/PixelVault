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
- **Un solo camino para los tres formatos.** `data/carriers.dart` (`extension Carriers on EngineGateway`) responde lo mismo para foto, audio y video: `inspectFile`, `revealFile`, `survivalOfFile` y `pictureOf` (la foto, el primer cuadro del video o el espectrograma del audio). Recibir y Revelar no preguntan por el formato; Esconder solo al elegir el archivo y al sellar. Las palabras que cambian con el formato ("la foto", "el audio") salen de `FormatWords` en `hide/domain/hide_flow.dart`.
- **Tiempo:** al sellar, `timeLockSquarings(segundos)` convierte la duración elegida en trabajo. Al revelar, `RevealController` avanza el rompecabezas en pasos de ~¼ s (`timeLockStep`), muestra el progreso (`reveal/domain/time_progress.dart`) y guarda `timeDone` y `timeX` en la bóveda cada 8 pasos y al salir. Si sales, sigue donde quedó. Con `--dart-define=PV_FAST_TIME=true` (E2E) cada minuto elegido es un segundo de trabajo.

## Composición
`lib/app/bootstrap.dart` → `buildApp({engine, identity, storage, media, scanner, vault, connections, settings})`:
- `main.dart`: `RustLib.init()` + `loadApp(engine: RustEngine(), keys: SecureKeyStore(), scanner: DeviceCodeScanner(), …)`.
- Tests de widget: `pumpPixelVault` → `buildApp(engine: FakeEngine(), …)` con todo en memoria.
- E2E: `loadApp` con el motor real, almacenamiento cifrado en una carpeta temporal y `MemoryCodeScanner`.

## Rutas (`app/routes.dart`)
| Ruta | Pantalla |
|---|---|
| `/onboarding` | Bienvenida (solo la primera vez) |
| `/` | Prisma (inicio) |
| `/hide/:format` | Esconder (`image` · `audio` · `video`) |
| `/reveal/:id` | Revelar un elemento de la bóveda |
| `/inbox` | Recibir: elige o recibe un archivo, verifica que guarda un secreto y abre `/reveal/:id` |
| `/vault` | Bóveda |
| `/connect` | Conectar: tu nombre y QR, tus conexiones y solicitudes |
| `/connect/scan` | Escanear un código; devuelve el texto leído con `pop` |
| `/request/:itemId` | Solicitud de quien te mandó un secreto con su tarjeta |
| `/hide/:format?to=<id>` | Esconder con Solo para y la conexión ya elegidos |

Transición única: fundido de 300 ms con `easeOutCubic`.

**Volver** (`extension SafeBack on BuildContext { back() }`): `pop` si hay algo detrás; si no, `go('/')`. Todas las pantallas lo usan, nunca `pop` suelto. Cada página va envuelta en un `PopScope` que hace lo mismo con el gesto atrás del sistema: una pantalla abierta con `go` o `replace` vuelve al Prisma en vez de cerrar la app.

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
| `MediaPort` (`data/media_port.dart`) | `DeviceMediaPort`: file_picker (`pick(format)`: imagen, audio, video o cualquiera), share_plus y el canal `pixelvault/incoming` | `MemoryMediaPort`: selecciones en cola, formatos pedidos (`asked`), compartidos registrados |
| `CodeScanner` (`data/code_scanner.dart`) | `DeviceCodeScanner`: cámara con mobile_scanner (permiso de cámara en Android e iOS) | `MemoryCodeScanner`: cada toque en `scanner-fake` "lee" el siguiente código en cola |

`main.dart` abre `EncryptedStorage` y llama a `loadApp`, que lee identidad, bóveda, conexiones y ajustes **antes del primer frame**. Así el router sabe si mostrar la bienvenida y la bóveda aparece completa.

## Persistencia
- **Bóveda:** `VaultNotifier` cambia el estado al instante y encola las escrituras en orden, así el índice en disco nunca retrocede. `VaultItem` guarda solo metadatos; el archivo (PNG, WAV o MP4 sellado, o lo que recibiste) se lee bajo demanda con `fileOf(id)`. Se comparte y guarda como `pixelvault-<id>.<png|wav|mp4>` (`fileName`).
- **Progreso de Tiempo:** `timeDone` (cuadrados hechos) y `timeX` (el valor al que llegó) se guardan en el índice cifrado con `setTimeProgress`. Solo sirven juntos.
- **Cifrado:** todo archivo se sella con `vaultSeal` del motor (AES-256-GCM) usando una clave aleatoria de 32 bytes que guarda el llavero del sistema (`SecureKeyStore`: Keychain en iOS, Keystore en Android). Sin la clave, los archivos no sirven.
- **Disposición en disco:** `vault/index.pv` (ítems), `vault/<id>.pv` (archivos), `vault/settings.pv` (ajustes y tu nombre), `vault/connections.pv` (conexiones). Se escribe a un `.tmp` y se renombra, así un cierre inesperado nunca deja un archivo a medias.
- **Clave perdida** (reinstalación o copia restaurada sin llavero): los archivos ya no se pueden abrir, así que se borran y la bóveda empieza vacía.
- **Identidad:** la primera vez se crea un secreto X25519 (`identityNew`) y se guarda en el llavero (`KeyName.identity`, aparte de la clave de la bóveda, `KeyName.vault`). La llave pública sale de ahí (`identityProvider`). Si se pierde el llavero, se crea otra y las conexiones tienen que volver a escanearte.
- **Conexiones:** `ConnectionsNotifier` (nombre, llave pública, fecha, en persona o a distancia), más nuevas primero, escrituras en orden como la bóveda. Agregar dice `added`, `already` o `self`.
- **Remitente y solicitudes:** al revelar, si el secreto trae tarjeta, `VaultItem` guarda `senderName`, `senderKey` y `verified`. Si quien lo mandó no es una conexión ni eres tú, la solicitud queda `pending` hasta que la aceptes o la descartes.
- **Duplicados:** recibir el mismo archivo dos veces abre el mismo ítem (huella FNV-1a, `fingerprintOf`).

## Recibir archivos de otras apps
- **Android:** `MainActivity` declara `SEND` y `VIEW` para `image/*`, `audio/*` y `video/*`. Lee el archivo (máx. 256 MiB) y lo entrega por `pixelvault/incoming`: `takeInitial` si abrió la app, o `file` si ya estaba abierta.
- **iOS:** `CFBundleDocumentTypes` (PNG, JPEG, WebP; WAV, MP3, M4A, AAC, Ogg; MP4, MOV) pone a PixelVault en "Abrir en…". Máx. 256 MiB. `IncomingFilesPlugin` (en `AppDelegate.swift`) recibe la URL por el ciclo de vida de escena de Flutter y la entrega por el mismo canal.
- **Dart:** `PixelVaultApp` escucha `MediaPort.incoming`, pasa el archivo a `InboxController.receive` y abre `/inbox`. `receive` pregunta al motor qué es (`mediaKind`) y busca el secreto con ese portador.
