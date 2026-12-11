# ADR 0011 · Licencia GNU GPL 3.0

**Estado:** aceptada · 2026-12

## Contexto
PixelVault se publicó bajo Apache 2.0, que permite tomar el código y distribuir versiones cerradas. En una app de cifrado, poder revisar el código de cualquier versión que se distribuya es parte de la confianza.

## Decisión
- El proyecto pasa a la **GNU General Public License, versión 3** (`GPL-3.0-only`). `LICENSE` lleva el texto oficial de la FSF; `NOTICE`, el README y `engine/Cargo.toml` lo declaran.
- Las dependencias siguen siendo compatibles: MIT, BSD de 2 y 3 cláusulas, Apache 2.0 y MPL 2.0 se pueden combinar con la GPL 3.0. La fuente Pixelify Sans sigue bajo la SIL OFL 1.1.
- El código de terceros que se agregue debe ser compatible con la GPL 3.0.

## Consecuencias
- ➕ Toda versión modificada que se distribuya debe publicar su código bajo la misma licencia.
- ➖ Las versiones publicadas antes de este cambio siguen bajo Apache 2.0 para quien ya las tenga.
- ➖ La GPL 3.0 es incompatible con los términos de la App Store de Apple; publicar ahí pediría una excepción del autor o una licencia aparte.
