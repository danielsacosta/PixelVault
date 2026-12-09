# PixelVault · Especificación

Fuente de verdad del producto y del código. Si el código y la spec no coinciden, uno de los dos está mal: se corrige en el mismo cambio.

| # | Documento | Qué responde |
|---|---|---|
| 01 | [Visión](01-vision.md) | Qué es PixelVault, para quién y qué nunca será |
| 02 | [Arquitectura](02-architecture.md) | Capas, carpetas, dependencias permitidas, cómo crece |
| 03 | [Motor (Rust)](03-engine.md) | Formato del contenedor, cifrado, corrección de errores, portadores |
| 04 | [App (Flutter)](04-app.md) | Estado, navegación, puente con Rust, convenciones Dart |
| 05 | [Sistema de diseño](05-design-system.md) | Color, tipografía, píxel, página, movimiento |
| 06 | [Pantallas](06-screens.md) | Cada pantalla: propósito, comportamiento, criterios de aceptación, keys E2E |
| 07 | [Pruebas y calidad](07-testing.md) | Pirámide de pruebas, cobertura, Android real en Actions, APK |
| 08 | [Hoja de ruta](08-roadmap.md) | Hitos, estado de cada pieza |
| — | [Decisiones (ADR)](adr/) | Por qué se eligió cada cosa importante |

**Diseño visual de referencia:** el lienzo "PixelVault — Diseño mobile pixel art" (pantallas 0–9 y la hoja "Marca y reglas"). La spec traduce ese diseño a reglas verificables; ante una duda visual, manda el lienzo.

## Cómo se usa
- **Antes de implementar:** lee la sección que tocas y sus criterios de aceptación.
- **Al implementar:** sigue `.claude/skills/implement-skill/SKILL.md` (niveles XS–XL, ciclo código → test → cobertura → E2E).
- **Al terminar:** actualiza la spec si cambió el comportamiento, y el estado en [08-roadmap](08-roadmap.md).

Estados usados en toda la spec: ✅ hecho · 🟡 parcial · ⏳ planeado.
