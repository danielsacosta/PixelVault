# 08 · Hoja de ruta

| Hito | Contenido | Estado |
|---|---|---|
| **M0 · Base** | Arquitectura Rust + Flutter, puente, sistema de diseño, spec, skill de implementación, pruebas y E2E en Xvfb, CI | ✅ |
| **M1 · Imagen de punta a punta** | Bienvenida, Prisma, Esconder y Revelar imagen con Libre y Clave, Bóveda en memoria | ✅ |
| **M2 · Archivos reales** | Elegir foto de la galería, exportar y compartir la imagen sellada, recibir archivos (share intent → `/inbox` → `/reveal`), bóveda persistente cifrada en el dispositivo, avisos de "qué sobrevive" por red social | ✅ |
| **M3 · Conexiones** | Identidad X25519 por dispositivo, Conectar por QR, Solicitud, candado *Solo para* con remitente autenticado ("De Ana ✓"), contenedor v2 con tarjeta del remitente. Además: página sin scroll interno con acciones fijas, volver que nunca falla, tipografía Pixelify Sans, animación continua de sellar y revelar, sin mascota ([ADR 0005](adr/0005-conexiones-solo-para-y-pagina.md)) | ✅ |
| **M4 · Audio** | Portador audio (STFT-QIM), revelación con espectrograma, robustez a compresión de notas de voz | ⏳ |
| **M5 · Video y Tiempo** | Portador video, candado *Tiempo* (rompecabezas secuencial) | ⏳ |
| **M6 · Partes** | Flujo de juntar partes Shamir entre amigos | ⏳ (`shamir.rs` ✅) |
| **M7 · Pulido** | Vibración y sonido por fase, exportar la revelación como clip, accesibilidad, i18n | ⏳ |

## Deuda conocida
- Escanear con la cámara (`DeviceCodeScanner`) solo se prueba en un dispositivo: en Xvfb no hay cámara y los E2E leen los códigos con `MemoryCodeScanner`.
- Si se pierde el llavero, la identidad cambia y las conexiones tienen que volver a escanearte. No hay copia de seguridad de la identidad (sin servidores).
- La imagen no sobrevive recortes ni redimensionado (sincronización en M4). M2 lo mitiga: la portada se prepara a 1280 px para que WhatsApp y Telegram no la achiquen, y la app avisa qué apps la rompen.
- iOS: las fotos se reciben con "Abrir en PixelVault" (archivos, documentos de chats). Recibir desde la app Fotos pide una Share Extension (M7).
- El APK de Android compila en CI (job `android`: Kotlin, manifiesto, plugins y motor Rust para arm64, armv7 y x86_64). Falta el E2E en emulador: la recepción nativa (`MainActivity`) y los selectores del sistema solo se prueban en un dispositivo. En iOS nada se compila todavía: `IncomingFilesPlugin` está escrito, pero nadie lo verificó.
