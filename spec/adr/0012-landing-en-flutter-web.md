# ADR 0012 · La landing, en Flutter web y en GitHub Pages

**Estado:** aceptada · 2026-12

## Contexto
El proyecto necesitaba una página pública: qué es PixelVault, cómo funciona y dónde bajar cada versión. Una página en HTML aparte duplicaría colores, letra y, sobre todo, la animación de sellar, que es lo que mejor explica la app.

## Decisión
- **Flutter web, en el mismo paquete de la app** (`app/lib/site/`, entrada `lib/site/main.dart`, plataforma `app/web/`). Usa `core/` tal cual: `PvColors`, `PvType`, Pixelify Sans, `PixelBox`, `PvButton`, el prisma y los pintores de `CarrierView`. Nunca importa `features/`, `data/` ni el motor.
- **Demostraciones sin motor:** las imágenes y el audio de ejemplo se generan en Dart puro; los bits se ubican con la geometría del motor (`DemoPlans`). La regla de honestidad se mantiene: se presentan como ejemplo y caen donde el motor los escribiría.
- **Versiones al compilar:** `site.yml` pide `GET /releases` con el token de Actions y lo pasa como `PV_RELEASES`. Se recompila después de cada APK (`workflow_run` de `android-apk`), al cambiar la landing y a pedido. Quien visita no le pide nada a GitHub ni a ningún tercero (`--no-web-resources-cdn`).
- **GitHub Pages** con `actions/deploy-pages` (fuente: GitHub Actions).

## Consecuencias
- ➕ Una sola fuente de diseño: cambiar un token o la animación cambia la app y la landing.
- ➕ Sin servidores ni telemetría, como la app.
- ➖ La primera carga pesa lo que pesa Flutter web (CanvasKit, unos MB); por eso el `index.html` muestra el prisma mientras carga.
- ➖ Un buscador ve poco texto: `index.html` lleva título, descripción y tarjeta para redes, y el README enlaza el sitio.
- ➖ `flutter create --platforms=web` agregó `app/web/` y `package:web` a la app; el APK no los usa.
