<div align="center">

# ▚ PIXELVAULT

**Esconde lo que importa dentro de lo cotidiano.**

Mensajes cifrados dentro de una foto, un audio o un video.
El archivo se ve igual y viaja por cualquier app. Todo pasa en tu celular: sin servidor, sin cuentas.

![Rust](https://img.shields.io/badge/motor-Rust-A493FF?style=flat-square&logo=rust&logoColor=white)
![Flutter](https://img.shields.io/badge/app-Flutter-A493FF?style=flat-square&logo=flutter&logoColor=white)
![Android · iOS](https://img.shields.io/badge/plataformas-Android%20·%20iOS-1F1C29?style=flat-square)
![Sin servidor](https://img.shields.io/badge/servidor-ninguno-1F1C29?style=flat-square)
[![Licencia](https://img.shields.io/badge/licencia-Apache%202.0-1F1C29?style=flat-square)](LICENSE)

</div>

---

## Cómo se siente

| 1 · Escribe | 2 · Gira el candado | 3 · Mantén para sellar | 4 · Quien lo recibe, revela |
|---|---|---|---|
| Tu secreto, en pocas palabras. | Libre, con clave, solo para alguien, con tiempo o en partes. | El mensaje se cifra y se reparte entre los píxeles, el sonido o los cuadros. | Mantiene el dedo y ve aparecer cada letra: escanear → extraer → reparar → descifrar. |

La animación **es** la explicación: cada fase es real, con contadores reales del motor.

## Por qué confiar

- **Sin servidor.** Nada sale de tu dispositivo. Sin cuentas ni telemetría.
- **Criptografía estándar.** AES-256-GCM con claves derivadas por Argon2id.
- **Resiste la compresión.** El mensaje vive en las frecuencias de la imagen (DCT-QIM) con corrección de errores Reed-Solomon. Probado contra recompresión JPEG.
- **Formato abierto.** El contenedor está documentado byte a byte en [`spec/03-engine.md`](spec/03-engine.md).
- **Límites honestos.** La app dice cuánto cabe. No promete autodestrucción: una copia del archivo siempre puede existir.

## Arquitectura

```mermaid
flowchart LR
  UI["Flutter<br/>pantallas · animación"] --> GW["EngineGateway"]
  GW --> BR["pv_bridge<br/>flutter_rust_bridge"]
  BR --> CORE["pv_core (Rust)<br/>cifrado · Reed-Solomon · DCT-QIM · Shamir"]
```

Toda la lógica sensible vive en **Rust**. **Flutter** dibuja y orquesta. Detalle en [`spec/02-architecture.md`](spec/02-architecture.md).

```
engine/   Motor Rust (pv_core + pv_bridge)
app/      App Flutter (features por carpeta, E2E en integration_test/)
spec/     Especificación: visión, arquitectura, motor, diseño, pantallas, pruebas
tool/     check.sh · coverage.sh · apk.sh · device.sh
```

## Empezar

**Requisitos:** Flutter 3.50+, Rust estable (`rustup`).

```bash
git clone https://github.com/danielsacosta/pixelvault && cd pixelvault
git config core.hooksPath .githooks   # pre-push: tool/check.sh antes de cada push
cd app && flutter pub get
flutter run                 # Android o iOS conectado (Rust se compila solo vía cargokit)
```

Verificar todo:

```bash
tool/check.sh               # código: formato, lint, tests y cobertura (Rust + Dart), en local
tool/device.sh run "smoke maestro e2e:full"  # la app en Android 16 (GitHub Actions + Maestro)
```

## Estado

| | |
|---|---|
| ✅ | Imagen de punta a punta: esconder y revelar con candado Libre o Clave, bóveda, bienvenida |
| ✅ | Tus fotos reales, compartir y guardar, "qué sobrevive" medido por app, recibir archivos de otras apps, bóveda cifrada en el celular |
| ✅ | Conexiones por QR, "Solo para" que solo su celular abre y "De Ana ✓" verificado por el motor |
| ✅ | Audio que sobrevive notas de voz de WhatsApp y Telegram, con su espectrograma |
| ✅ | Video (MP4/H.264) y el candado Tiempo: tarda en abrirse lo que elijas, sin servidores |
| ⏳ | Partes · pulido |

Hoja de ruta completa en [`spec/08-roadmap.md`](spec/08-roadmap.md).

## Contribuir

1. Lee [`spec/`](spec/README.md): es la fuente de verdad.
2. Sigue el proceso de [`implement-skill`](.claude/skills/implement-skill/SKILL.md): mide tu cambio (XS–XL) y cumple su nivel de pruebas, cobertura y E2E.
3. `tool/check.sh` (local) y `tool/device.sh` (Android en Actions) en verde antes de abrir el PR.

Todo código lleva test. Ninguna funcionalidad se da por hecha sin verificarla funcionando.

## Licencia

[Apache 2.0](LICENSE). La fuente Pixelify Sans se distribuye bajo la [SIL Open Font License 1.1](app/assets/fonts/OFL.txt). El motor usa OpenH264, Symphonia, ropus y otras bibliotecas con licencias compatibles. Ver [`NOTICE`](NOTICE).
