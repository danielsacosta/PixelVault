# 0013 · Landing con movimiento al bajar y versiones con número

**Estado:** aceptada · 2026-12-12

## Contexto
La primera landing ([ADR 0012](0012-landing-en-flutter-web.md)) era correcta pero plana, y ofrecía el Release `apk`, que se reemplaza en cada build y se llama como su commit. Las webs del autor (su portafolio y Bloqui) tienen un estilo más cuidado: barra translúcida, aparición al entrar en pantalla, palabras que se encienden al bajar, tarjetas que se apilan, listas con reglas, preguntas que se abren y un panel de descarga con la última versión y "todas las versiones".

## Decisión
- La landing toma ese movimiento y esa composición, en pixel: anillos de píxeles, cajas `PixelBox`, la misma paleta y letra. Todo el movimiento al bajar vive en `app/lib/site/scroll_fx.dart`, medido sobre el `ScrollController` de la página; las fórmulas son las mismas de esas webs (`scrollProgress`, `wordLight`, `StackGeometry`).
- La barra flota sobre la página: es la única excepción a "nada fijo arriba", y solo en la web.
- Las versiones llevan número, como en Bloqui: `tool/release.sh version` publica `v<versión del pubspec>` y la marca como la última; nunca se borra. El Release `apk` sigue como build de prueba, marcado prerelease, y la landing lo omite.

## Consecuencias
- Publicar una versión pide subir antes `version:` en `app/pubspec.yaml`; si el número ya existe, el script se niega.
- Con "reducir movimiento" o una ventana de menos de 560 px de alto, las tarjetas no se apilan y nada se anima.
