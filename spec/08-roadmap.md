# 08 · Hoja de ruta

| Hito | Contenido | Estado |
|---|---|---|
| **M0 · Base** | Arquitectura Rust + Flutter, puente, sistema de diseño, mascota, spec, skill de implementación, pruebas y E2E en Xvfb, CI | ✅ |
| **M1 · Imagen de punta a punta** | Bienvenida, Prisma, Esconder y Revelar imagen con Libre y Clave, Bóveda en memoria | ✅ |
| **M2 · Archivos reales** | Elegir foto de la galería, exportar y compartir la imagen sellada, recibir archivos (share intent → `/reveal`), bóveda persistente cifrada en el dispositivo, avisos de "qué sobrevive" por red social | ⏳ |
| **M3 · Conexiones** | Identidad X25519 por dispositivo, Conectar por QR, Solicitud, candado *Solo para*, "De Ana ✓" | ⏳ |
| **M4 · Audio** | Portador audio (STFT-QIM), revelación con espectrograma, robustez a compresión de notas de voz | ⏳ |
| **M5 · Video y Tiempo** | Portador video, candado *Tiempo* (rompecabezas secuencial) | ⏳ |
| **M6 · Partes** | Flujo de juntar partes Shamir entre amigos | ⏳ (`shamir.rs` ✅) |
| **M7 · Pulido** | Vibración y sonido por fase, exportar la revelación como clip con la firma de la mascota, accesibilidad, i18n | ⏳ |

## Deuda conocida
- Las portadas de Esconder son procedurales (`data/demo_cover.dart`) hasta M2.
- La imagen no sobrevive recortes ni redimensionado (sincronización en M2/M4).
- E2E en emulador Android pendiente en CI.
