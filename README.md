<div align="center">

<img src=".github/assets/banner.png" alt="PixelVault: esconde lo que importa dentro de lo cotidiano" width="100%">

<p>
  <b>Esconde mensajes cifrados dentro de una foto, un audio o un video.</b><br>
  El archivo se ve y suena igual, y viaja por cualquier app. Todo pasa en tu celular: sin servidor, sin cuentas.
</p>

<p><sub>Open-source steganography app: AES-256-GCM encrypted messages hidden in photos, audio and video. Rust engine, Flutter UI, fully offline.</sub></p>

<p>
  <a href="https://github.com/danielsacosta/PixelVault/releases/tag/apk"><img alt="Descargar APK" src="https://img.shields.io/badge/descargar-APK-A493FF?style=for-the-badge&logo=android&logoColor=0E0D12&labelColor=EDEBF2"></a>
</p>

<p>
  <img alt="Motor en Rust" src="https://img.shields.io/badge/motor-Rust-A493FF?style=flat-square&logo=rust&logoColor=white&labelColor=1F1C29">
  <img alt="App en Flutter" src="https://img.shields.io/badge/app-Flutter-A493FF?style=flat-square&logo=flutter&logoColor=white&labelColor=1F1C29">
  <img alt="Android e iOS" src="https://img.shields.io/badge/plataformas-Android%20·%20iOS-A493FF?style=flat-square&logo=android&logoColor=white&labelColor=1F1C29">
  <img alt="Cifrado AES-256-GCM" src="https://img.shields.io/badge/cifrado-AES--256--GCM-C6BCFF?style=flat-square&labelColor=1F1C29">
  <img alt="Sin servidor" src="https://img.shields.io/badge/servidor-ninguno-C6BCFF?style=flat-square&labelColor=1F1C29">
  <a href="LICENSE"><img alt="Licencia Apache 2.0" src="https://img.shields.io/badge/licencia-Apache%202.0-C9C2B0?style=flat-square&labelColor=1F1C29"></a>
  <a href="https://github.com/danielsacosta/PixelVault/stargazers"><img alt="Estrellas" src="https://img.shields.io/github/stars/danielsacosta/PixelVault?style=flat-square&color=C9C2B0&labelColor=1F1C29"></a>
</p>

<p>
  <a href="#cómo-funciona">Cómo funciona</a> ·
  <a href="#por-qué-confiar">Por qué confiar</a> ·
  <a href="#descargar">Descargar</a> ·
  <a href="#desarrollo">Desarrollo</a> ·
  <a href="#contribuir">Contribuir</a>
</p>

<img src=".github/assets/screens/home.png" width="23%" alt="El prisma: elige foto, audio o video">
<img src=".github/assets/screens/write.png" width="23%" alt="Escribe tu secreto">
<img src=".github/assets/screens/sealed.png" width="23%" alt="Sellado y qué sobrevive en cada app">
<img src=".github/assets/screens/reveal.png" width="23%" alt="Revelar el mensaje">

</div>

## Cómo funciona

Tres gestos, sin formularios.

| | | |
|:---:|:---:|:---:|
| <img src=".github/assets/screens/write.png" width="240" alt="Escribir"> | <img src=".github/assets/screens/lock.png" width="240" alt="Girar el candado"> | <img src=".github/assets/screens/seal.png" width="240" alt="Mantener para sellar"> |
| **1 · Escribe** tu secreto. La app te dice cuántas letras caben en ese archivo. | **2 · Gira el candado:** libre, con clave, solo para alguien o con tiempo. | **3 · Mantén para sellar.** El mensaje se cifra y se reparte dentro del archivo. |

Quien lo recibe lo abre desde **Revelar** y mantiene el dedo: ve cómo se escanea, se extrae, se repara y se descifra letra por letra. **La animación es la explicación:** cada fase es real, con los contadores del motor.

### Foto, audio y video

| | | |
|:---:|:---:|:---:|
| <img src=".github/assets/screens/sealed.png" width="240" alt="Foto sellada"> | <img src=".github/assets/screens/audio.png" width="240" alt="Audio con su espectrograma"> | <img src=".github/assets/screens/video.png" width="240" alt="Video con su primer cuadro"> |
| **Foto.** El mensaje vive en las frecuencias de la imagen. Antes de compartir, la app mide si sobrevive a WhatsApp, Telegram e Instagram. | **Audio** de hasta 10 minutos, con su espectrograma. Sobrevive a las notas de voz de WhatsApp y Telegram. | **Video** MP4 (H.264) de hasta 10 minutos. El mensaje viaja en los cuadros clave. |

Cada formato tiene su propia animación de sellado y revelado, y todo lo sellado queda en tu **Bóveda**, cifrada en el celular.

## Por qué confiar

- **Sin servidor.** Nada sale de tu dispositivo. Sin cuentas ni telemetría.
- **Criptografía estándar.** AES-256-GCM con claves derivadas por Argon2id. "Solo para" usa la llave pública de tu contacto, y "De Ana ✓" lo verifica el motor.
- **Resiste la compresión.** DCT-QIM en la imagen, QIM sobre las bandas de energía en el audio y cuadros clave en el video, con corrección de errores Reed-Solomon y código convolucional. Se prueba contra los códecs reales: JPEG, Opus y H.264.
- **Formato abierto.** El contenedor está documentado byte a byte en [`spec/03-engine.md`](spec/03-engine.md).
- **Límites honestos.** La app dice cuánto cabe y dónde no sobrevive. No promete autodestrucción: una copia del archivo siempre puede existir.

## Descargar

**Android:** baja el APK desde el [Release `apk`](https://github.com/danielsacosta/PixelVault/releases/tag/apk). Siempre es la última versión de `main`, para arm64, arm y x64. Al instalarlo, permite "instalar apps de origen desconocido".

iOS compila desde el código. Todavía no hay versión en tiendas.

## Arquitectura

```mermaid
flowchart LR
  UI["Flutter<br/>pantallas · animación"] --> GW["EngineGateway"]
  GW --> BR["pv_bridge<br/>flutter_rust_bridge"]
  BR --> CORE["pv_core (Rust)<br/>cifrado · Reed-Solomon · DCT-QIM · audio · Shamir"]
  BR --> VID["pv_video (Rust)<br/>OpenH264 · MP4"]
```

Toda la lógica sensible vive en **Rust**. **Flutter** dibuja y orquesta. Detalle en [`spec/02-architecture.md`](spec/02-architecture.md).

```
engine/   Motor Rust (pv_core, pv_video, pv_bridge)
app/      App Flutter (features por carpeta, E2E en integration_test/, Maestro en maestro/)
spec/     Especificación: visión, arquitectura, motor, diseño, pantallas, pruebas, hoja de ruta
tool/     check.sh · coverage.sh · guard.sh · apk.sh · device.sh · release.sh
```

## Desarrollo

**Requisitos:** Flutter 3.50+, Rust estable (`rustup`).

```bash
git clone https://github.com/danielsacosta/PixelVault && cd PixelVault
git config core.hooksPath .githooks   # pre-push: guardia de pruebas + tool/check.sh
cd app && flutter pub get
flutter run                           # Android o iOS conectado (Rust se compila solo vía cargokit)
```

Verificar:

```bash
tool/check.sh                                # formato, lint, tests y cobertura (Rust + Dart), en local
tool/device.sh run "smoke maestro e2e:full"  # la app real en Android 16 (GitHub Actions + Maestro)
tool/release.sh                              # compila el APK y lo publica en el Release `apk`
```

**Calidad:** cobertura mínima del 90 % en el motor y del 85 % en la app, pruebas de punta a punta sobre el APK real en un emulador Android 16, y un guardia en el pre-push que rechaza cualquier cambio que debilite las pruebas.

## Estado

| | |
|---|---|
| ✅ | Foto de punta a punta: esconder y revelar con candado Libre o Clave, bóveda cifrada y bienvenida |
| ✅ | Tus fotos reales, compartir y guardar, "qué sobrevive" medido por app, recibir archivos de otras apps |
| ✅ | Conexiones por QR, "Solo para" que solo su celular abre y "De Ana ✓" verificado por el motor |
| ✅ | Audio de hasta 10 minutos que sobrevive a las notas de voz de WhatsApp y Telegram |
| ✅ | Video MP4/H.264 de hasta 10 minutos, y el candado Tiempo: tarda en abrirse lo que elijas, sin servidores |
| ⏳ | Candado Partes · pulido |

Hoja de ruta completa en [`spec/08-roadmap.md`](spec/08-roadmap.md).

## Contribuir

1. Lee [`spec/`](spec/README.md): es la fuente de verdad.
2. Sigue el proceso de [`implement-skill`](.claude/skills/implement-skill/SKILL.md): mide tu cambio (XS–XL) y cumple su nivel de pruebas, cobertura y E2E.
3. `tool/check.sh` (local) y `tool/device.sh` (Android en Actions) en verde antes de abrir el PR.

Todo código lleva tests. Ninguna funcionalidad se da por hecha sin verificarla funcionando en un Android real.

## Licencia

[Apache 2.0](LICENSE). La fuente Pixelify Sans se distribuye bajo la [SIL Open Font License 1.1](app/assets/fonts/OFL.txt). El motor usa OpenH264, Symphonia, ropus y otras bibliotecas con licencias compatibles. Ver [`NOTICE`](NOTICE).

<div align="center"><sub>Hecho con Rust y Flutter.</sub></div>
