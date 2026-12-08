# ADR 0006 · Audio, video y el candado Tiempo

**Estado:** aceptada · 2026-12

## Contexto
M4 y M5 llevan el secreto a audios y videos y agregan un candado que se abre con tiempo. Hay que decidir:
- Dónde esconder bits que sobrevivan una nota de voz.
- Cómo leer y escribir video sin un framework del sistema.
- Cómo hacer que algo tarde en abrirse sin servidor ni reloj confiable.
- Cómo hace la app para no ramificar todo por formato.

## Decisión
- **Audio: QIM sobre energía de bandas, relativa a pilotos.** Una nota de voz (Opus, 16 kbps) destruye la fase y los detalles finos, pero conserva la envolvente espectral. Por eso cada bit mueve la energía (dB) de una banda media en un bloque de 120 ms, medida contra bloques piloto sin tocar: lo que el códec le hace a todo el espectro se cancela. Se descartaron:
  - LSB y eco, porque no sobreviven ningún códec con pérdida.
  - Espectro ensanchado (spread spectrum), porque da muy pocos bits por segundo para un mensaje con candado.
  - QIM sobre la fase, porque Opus no la conserva.
- **Código convolucional 1/2 con Viterbi blando** antes del portador de audio. Las energías vuelven como medidas con ruido; la decisión blanda recupera mucho más que votar copias al mismo costo. Va con un RS más liviano (perfil `CODED`).
- **Dos disposiciones de audio.** `ROBUST` (3 bandas, 7 dB) sobrevive notas de voz; `DENSE` (8 bandas, 3 dB) da 4 veces más espacio, solo como archivo. Sellar usa la primera que cabe y que se vuelve a leer; si ninguna se lee, lo dice en vez de entregar un archivo roto.
- **STFT Hann de 40 ms con 75 % de solape.** Con 50 % de solape y ventana rectangular, un tono fijo cerca del borde de una banda se filtraba a la vecina y daba vuelta bits. Con Hann y 75 %, el error que queda lo corrigen Viterbi y RS.
- **Medir "qué sobrevive" con los códecs reales.** El clip pasa por Opus (ropus, port exacto de libopus) con los ajustes de cada app; el video, por H.264 con el control de tasa de cada app. Igual que con la foto, nada es una suposición sobre nuestro código.
- **Video: el portador de la foto en 1 de cada 3 cuadros.** Esos cuadros se codifican intra y a QP 16. Con QP ≥ 18, los fondos planos pierden bits en la zona muerta del cuantizador. Reutilizar DCT-QIM 8×8 deja un solo portador probado para imagen y video.
- **Video en Rust con OpenH264 y `mp4`, en un crate aparte (`pv_video`).** Así `pv_core` sigue sin C ni I/O. Se decodifica sin vaciado automático, para leer H.264 High con cuadros B. La rotación del celular se aplica al sellar y el audio AAC se copia sin tocar. Se descartó usar MediaCodec y VideoToolbox, porque serían dos implementaciones nativas sin poder probarlas en Linux ni en los E2E.
- **Tiempo: rompecabezas de Rivest–Shamir–Wagner.** Abrir exige `t` cuadrados modulares seguidos módulo un `N` de 2048 bits, nuevo por secreto. No se puede paralelizar ni acortar sin los factores, que solo conoce quien sella. `t` se calibra midiendo este celular durante 250 ms. El trabajo es reanudable (`time_lock_step`) y la app guarda el progreso cifrado en la bóveda. Se descartaron:
  - Un reloj o un servidor de tiempo, porque romperían "sin servidores" y se pueden falsear.
  - Hashes encadenados con una clave escondida, porque el creador también tendría que hacer todo el trabajo.
- **Un solo camino en la app** (`Carriers` sobre `EngineGateway`). `inspectFile`, `revealFile`, `survivalOfFile` y `pictureOf` responden lo mismo para los tres formatos. Recibir pregunta al motor qué es el archivo (`media_kind`). Las palabras que cambian con el formato salen de una extensión (`FormatWords`).

## Consecuencias
- ➕ Un audio sellado se manda como nota de voz por WhatsApp o Telegram y se abre del otro lado. Está medido con el códec real en tests y en la pantalla.
- ➕ Tiempo funciona sin red, sin cuentas y sin confiar en el reloj del celular. Salir no pierde el trabajo.
- ➕ Los E2E sellan y revelan un WAV, un MP4 real (cuadros B, rotado, con AAC) y un secreto con Tiempo, todo con el motor real.
- ➖ El video hoy sobrevive solo como archivo: WhatsApp lo achica y Telegram lo recomprime.
- ➖ Sellar un video lo recodifica: el archivo cambia de tamaño y de calidad (QP 16 en los cuadros portadores, que pesan más).
- ➖ Tiempo depende de la velocidad del celular que abre, y solo avanza con la app abierta.
- ➖ OpenH264 compilado desde la fuente no trae la licencia de patentes de Cisco. Hay que resolverlo antes de publicar en tiendas ([08 § Deuda](../08-roadmap.md#deuda-conocida)).
- ➖ El motor pesa más: symphonia, ropus, rustfft, OpenH264, `mp4` y num-bigint-dig.
