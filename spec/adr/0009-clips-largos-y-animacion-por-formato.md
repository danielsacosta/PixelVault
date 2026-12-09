# ADR 0009 · Clips de hasta 10 minutos y una animación por formato

**Estado:** aceptada · 2026-12

## Contexto
- Los audios de más de unos minutos no terminaban de sellarse. El límite era 3 minutos en audio y 1 en video, y aun dentro de ese límite medir "qué sobrevive" pasaba el clip entero dos veces por Opus, con un remuestreo que calculaba senos y cosenos en cada muestra. En el celular eso tardaba minutos.
- Elegir una foto, un audio o un video solo decía "Abriendo…".
- Sellar y revelar audio y video usaban la animación de la foto, que no dice nada de cómo se esconde el mensaje en un sonido o en una película.

## Decisión
- **Límite de 10 minutos** (600 s) en audio y video, igual en el motor y en la app.
- **El mensaje vive al comienzo del clip, así que solo se trabaja ahí.** `Layout::frames_touched` dice qué tramo tocan los bits (grupos enteros, piloto de cierre y solape de la STFT). Sellar copia, escribe y verifica ese tramo y lo pega; medir las notas de voz pasa por Opus solo ese tramo más un grupo de margen. Lo que viene después no puede cambiar el resultado.
- **Remuestreo polifásico**: un núcleo por desfase, calculado una vez. Da el mismo resultado que el directo (diferencia < 10⁻⁴, probado).
- **Video:** son cuadros clave solo los portadores que llevan bits. Después del mensaje, un segundo codificador a QP 24 sigue desde un cuadro clave, y se usa solo si escribe los mismos SPS/PPS (un solo flujo). Las muestras se leen del archivo cuando hacen falta, no se copian todas al abrir.
- **Foto:** antes de Lanczos3, un promedio por bloques enteros.
- **Animación por formato** (`CarrierKind`). La de audio muestra lo que hace el portador: tres bandas de voz, el retículo, un bloque piloto de cada cuatro y un cabezal en el tiempo. La de video muestra una cinta, uno de cada tres cuadros portador y los cuadros clave. Las fases, la línea de tiempo `p` y las reglas de honestidad son las de la foto.
- **Cargador por formato** sin porcentaje: el motor no reporta progreso al abrir y un número inventado rompería la regla de honestidad de las animaciones.

## Consecuencias
- ➕ Medir un audio de 10 minutos bajó de ~64 s a ~3 s y sellarlo, de 1,7 s a 1 s (en el servidor de desarrollo). Un video sellado pesa una fracción de lo que pesaba (10 s en 720p: de 9,3 MB a 1,9 MB).
- ➕ El formato no cambia: los archivos sellados antes se siguen leyendo igual, y los nuevos se leen con el mismo lector.
- ➕ Cada formato se reconoce por su animación, y lo que se mueve es lo que hace el motor.
- ➖ El video sellado sigue pesando más que el original en la parte del mensaje (QP 16) y la cola se recodifica (QP 24): no es una copia exacta.
- ➖ Un video de 10 minutos en alta resolución puede no caber en memoria, porque todo el camino pasa bytes y no rutas ([08 § Deuda](../08-roadmap.md#deuda-conocida)).
