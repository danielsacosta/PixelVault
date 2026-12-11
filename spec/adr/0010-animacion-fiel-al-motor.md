# ADR 0010 · La animación dibuja lo que el motor escribe

**Estado:** aceptada · 2026-12

## Contexto
Las animaciones de sellar y revelar se veían bien, pero eran una ilustración: los bits salían "de la nada", no eran los del mensaje, no caían donde el motor los escribe, el audio no mostraba su onda real y el video no mostraba sus cuadros. Para una app cuyo valor es la confianza, la animación tiene que ser una vista honesta del proceso.

## Decisión
- **Plan antes de escribir.** El motor separa calcular de escribir: `plan_image`, `plan_audio` y `plan_video` devuelven la trama (`bits`), lo que de verdad va al portador (`written`; en audio, el código convolucional) y el mapa de posiciones (`CarrierMap`). `seal_*_with` escribe exactamente ese plan; una prueba por portador comprueba que lo planeado es lo que se escribe y lo que se vuelve a leer.
- **Revelar devuelve lo leído y de dónde** (`report.bits`, `report.map`, `written_of`).
- **El medio real en pantalla:** el audio trae su onda (`wave`) y un espectrograma fino (`detail`); el video, sus primeros cuadros (`strip`). Son datos de vista previa, sin lógica: la posición de cada bit la decide solo el motor.
- **La app no calcula posiciones de bits por su cuenta:** las lee del mapa. Sin plan no dibuja bits.
- **El texto y el medio, conectados:** una cinta de bits (`BitTape`) sale del mensaje y cada bit vuela a su posición registrada por el portador (`BitLink`, `BitStage`); al revelar, al revés.
- **Se escribe mientras mantienes:** el plan se calcula al abrir el paso; la escritura empieza al mantener, así la animación y el trabajo van juntos.
- Los campos nuevos del puente son opcionales para no romper el contrato con lo ya probado.

## Consecuencias
- ➕ Lo que ves es lo que pasa: los mismos bits, en el mismo orden y en el mismo lugar.
- ➕ El audio y el video se reconocen: su onda y sus cuadros.
- ➖ Si escribir falla, el plan se vuelve a calcular al reintentar (con el candado *Tiempo*, eso incluye volver a preparar el rompecabezas).
- ➖ `VideoInfo` decodifica 12 cuadros más al abrir (160 px, poco costo).
