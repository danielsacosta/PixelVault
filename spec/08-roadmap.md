# 08 · Hoja de ruta

| Hito | Contenido | Estado |
|---|---|---|
| **M0 · Base** | Arquitectura Rust + Flutter, puente, sistema de diseño, spec, skill de implementación, pruebas y E2E | ✅ |
| **M1 · Imagen de punta a punta** | Bienvenida, Prisma, Esconder y Revelar imagen con Libre y Clave, Bóveda en memoria | ✅ |
| **M2 · Archivos reales** | Elegir foto de la galería, exportar y compartir la imagen sellada, recibir archivos (share intent → `/inbox` → `/reveal`), bóveda persistente cifrada en el dispositivo, avisos de "qué sobrevive" por red social | ✅ |
| **M3 · Conexiones** | Identidad X25519 por dispositivo, Conectar por QR, Solicitud, candado *Solo para* con remitente autenticado ("De Ana ✓"), contenedor v2 con tarjeta del remitente. Además: página sin scroll interno con acciones fijas, volver que nunca falla, tipografía Pixelify Sans, animación continua de sellar y revelar, sin mascota ([ADR 0005](adr/0005-conexiones-solo-para-y-pagina.md)) | ✅ |
| **M4 · Audio** | Portador audio (QIM en energía de bandas de la STFT + código convolucional), revelación con espectrograma, sobrevive notas de voz Opus de WhatsApp y Telegram (medido con el códec real) ([ADR 0006](adr/0006-audio-video-y-tiempo.md)) | ✅ |
| **M5 · Video y Tiempo** | Portador video (DCT-QIM en 1 de cada 3 cuadros, MP4/H.264 con OpenH264), candado *Tiempo* (rompecabezas RSW de 2048 bits, reanudable) | ✅ |
| **M5.1 · Clips largos y animación por formato** | Audio y video de hasta 10 minutos; sellar y medir solo sobre el tramo que lleva el mensaje, remuestreo polifásico, cuadros clave solo donde hay bits y cola a QP 24; cargador por formato; animación propia de audio (bandas, pilotos, cabezal) y video (cinta, ventanilla, cuadros clave) ([ADR 0009](adr/0009-clips-largos-y-animacion-por-formato.md)) | ✅ |
| **M5.2 · Animación fiel al motor** | El motor calcula el plan antes de escribir (`SealPlan`, `CarrierMap`) y escribe exactamente esos bits; al revelar devuelve lo leído y de dónde. Las animaciones dibujan esos bits en su lugar: la foto con sus bloques 8×8, la onda y el espectrograma reales del audio, los cuadros reales del video, y el texto conectado al medio por una cinta de bits ([ADR 0010](adr/0010-animacion-fiel-al-motor.md)) | ✅ |
| **M5.3 · Landing** | Sitio en Flutter web con la misma animación de la app y las versiones para descargar, en [GitHub Pages](https://danielsacosta.github.io/PixelVault/) ([ADR 0012](adr/0012-landing-en-flutter-web.md)). Rediseño con el movimiento de las webs del autor y versiones con número ([ADR 0013](adr/0013-landing-v2-y-versiones.md)) | ✅ |
| **M6 · Partes** | Flujo de juntar partes Shamir entre amigos | ⏳ (`shamir.rs` ✅) |
| **M7 · Pulido** | Vibración y sonido por fase, exportar la revelación como clip, accesibilidad, i18n | ⏳ |

## Deuda conocida
- Escanear con la cámara (`DeviceCodeScanner`) solo se prueba en un teléfono físico: el emulador no tiene cámara y los E2E leen los códigos con `MemoryCodeScanner`.
- Si se pierde el llavero, la identidad cambia y las conexiones tienen que volver a escanearte. No hay copia de seguridad de la identidad (sin servidores).
- La imagen y el video no sobreviven recortes ni redimensionado (no hay sincronización de la retícula). M2 lo mitiga: la portada se prepara a 1280 px para que WhatsApp y Telegram no la achiquen, y la app avisa qué apps la rompen.
- iOS: fotos, audios y videos se reciben con "Abrir en PixelVault" (archivos, documentos de chats). Recibir desde la app Fotos pide una Share Extension (M7).
- El APK de Android compila y arranca (`tool/apk.sh`, probado en un emulador Android 16: Kotlin, manifiesto, plugins y motor Rust para arm64, armv7 y x86_64). Se prueba en un Android real bajo demanda (`tool/device.sh`, Maestro): arranque, Conectar, reinicio con datos y esconder en una foto elegida con el selector del sistema. Aún sin cubrir: compartir hacia la app (`MainActivity`) y la cámara del escáner. En iOS nada se compila todavía: `IncomingFilesPlugin` está escrito, pero nadie lo verificó.
- **Video en redes:** hoy sobrevive solo como archivo. WhatsApp lo achica (848 px) y Telegram lo recomprime con control de tasa, y los bits de los cuadros portadores no aguantan. Haría falta un portador más grueso (bloques de 16×16 o en movimiento) a costa de capacidad.
- **Audio denso:** la disposición `DENSE` (4× de espacio) solo llega intacta como archivo; las notas de voz la borran. La app usa `ROBUST` siempre que el mensaje cabe.
- **Tiempo depende del celular:** se calibra en el que sella. Uno el doble de rápido lo abre en la mitad del tiempo; uno más lento tarda más. Y solo avanza con la app abierta (sin trabajo en segundo plano).
- **H.264 y patentes:** OpenH264 se compila desde la fuente (BSD-2). La licencia de patentes de Cisco cubre solo su binario oficial. Antes de publicar en tiendas hay que decidir: usar ese binario, el códec del sistema (MediaCodec / VideoToolbox) o revisar la situación legal.
- **Videos largos y pesados:** el archivo elegido entra entero en memoria (selector → Dart → motor), y el sellado sale en memoria hacia la bóveda. Un video de 10 minutos grabado en 1080p (≈ 1,2 GB) puede no caber en un celular. Haría falta pasar rutas de archivo en vez de bytes por todo el camino (selector, puente, `pv_video`, bóveda cifrada por partes). Hoy los videos de chats y los clips en 720p o menos caben de sobra.
