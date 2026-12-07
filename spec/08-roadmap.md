# 08 · Hoja de ruta

| Hito | Contenido | Estado |
|---|---|---|
| **M0 · Base** | Arquitectura Rust + Flutter, puente, sistema de diseño, mascota, spec, skill de implementación, pruebas y E2E en Xvfb, CI | ✅ |
| **M1 · Imagen de punta a punta** | Bienvenida, Prisma, Esconder y Revelar imagen con Libre y Clave, Bóveda en memoria | ✅ |
| **M2 · Archivos reales** | Elegir foto de la galería, exportar y compartir la imagen sellada, recibir archivos (share intent → `/inbox` → `/reveal`), bóveda persistente cifrada en el dispositivo, avisos de "qué sobrevive" por red social | ✅ |
| **M3 · Conexiones** | Identidad X25519 por dispositivo, Conectar por QR, Solicitud, candado *Solo para*, "De Ana ✓" | ⏳ |
| **M4 · Audio** | Portador audio (STFT-QIM), revelación con espectrograma, robustez a compresión de notas de voz | ⏳ |
| **M5 · Video y Tiempo** | Portador video, candado *Tiempo* (rompecabezas secuencial) | ⏳ |
| **M6 · Partes** | Flujo de juntar partes Shamir entre amigos | ⏳ (`shamir.rs` ✅) |
| **M7 · Pulido** | Vibración y sonido por fase, exportar la revelación como clip con la firma de la mascota, accesibilidad, i18n | ⏳ |

## Deuda conocida
- La imagen no sobrevive recortes ni redimensionado (sincronización en M4). M2 lo mitiga: la portada se prepara a 1280 px para que WhatsApp y Telegram no la achiquen, y la app avisa qué apps la rompen.
- iOS: las fotos se reciben con "Abrir en PixelVault" (archivos, documentos de chats). Recibir desde la app Fotos pide una Share Extension (M7).
- El APK de Android compila en CI (job `android`: Kotlin, manifiesto, plugins y motor Rust para arm64, armv7 y x86_64). Falta el E2E en emulador: la recepción nativa (`MainActivity`) y los selectores del sistema solo se prueban en un dispositivo. En iOS nada se compila todavía: `IncomingFilesPlugin` está escrito, pero nadie lo verificó.
