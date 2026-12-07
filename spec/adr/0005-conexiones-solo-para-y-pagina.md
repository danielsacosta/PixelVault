# ADR 0005 · Conexiones, candado Solo para y una página sin scroll interno

**Estado:** aceptada · 2026-12

## Contexto
M3 agrega personas a una app que no tiene servidor ni cuentas. Hay que decidir cómo se identifica cada celular, cómo se sella algo que solo una persona puede abrir y cómo se sabe quién lo mandó. En el mismo hito se revisó la experiencia: algunas pantallas tenían scroll dentro de los elementos, volver a veces fallaba, la tipografía se veía alta y estirada, la animación de sellar y revelar tenía cortes y la mascota no aportaba.

## Decisión
- **Identidad = un par X25519 por celular.** El secreto vive en el llavero (`KeyName.identity`), aparte de la clave de la bóveda. No hay cuenta ni número de teléfono: tu identidad es tu llave pública y el nombre que elijas.
- **Conectar en persona con un QR.** El código lleva la llave pública y el nombre (`pixelvault:c1:…` con CRC-32). Para comprobar que nadie cambió una llave hay un código de seguridad de 12 dígitos, igual en los dos celulares. A distancia, el primer secreto lleva tu tarjeta y quien lo recibe puede aceptarte (Solicitud).
- **Solo para con remitente autenticado (patrón Noise X).** Una llave efímera y la del remitente se combinan con la del destinatario por HKDF. La llave del remitente va cifrada, así que solo el destinatario sabe quién es. Quien abre con éxito sabe que lo selló el dueño de esa llave, sin firmas aparte. Se descartaron:
  - Un sello anónimo (solo efímera), porque no prueba el origen.
  - Firmas Ed25519, porque piden una segunda llave por celular y revelan al remitente a cualquiera.
- **Contenedor v2 con carga útil.** El cuerpo abierto es `flags ‖ tarjeta? ‖ mensaje`. Con Libre o Clave la tarjeta es solo un dato ("Firmado como Ana"). Con Solo para el motor exige que coincida con el remitente autenticado ("De Ana ✓"). v1 se sigue leyendo.
- **Toda la criptografía en Rust** (`identity.rs`, `connect.rs`, `payload.rs`); el QR también se calcula en Rust. Dart pinta los módulos y guarda la lista de conexiones cifrada en la bóveda.
- **La cámara es una puerta** (`CodeScanner`), como `MediaPort`: `mobile_scanner` en el dispositivo y una versión en memoria para pruebas y E2E.
- **Una sola estructura de página (`PvPage`):** la vista completa es una sola página que se desplaza entera, con el encabezado y los botones adentro. Nada queda fijo y no hay scroll dentro de elementos. Con el teclado, la vista sube hasta mostrar el campo y sus botones.
- **Volver nunca falla:** `context.back()` hace `pop` o, si no hay nada detrás, va al Prisma. Un `PopScope` por página hace lo mismo con el gesto atrás del sistema.
- **Pixelify Sans** (OFL) reemplaza a DotGothic16. Es proporcional y más baja, y su interlineado va en múltiplos de 4.
- **Animación continua** (`CarrierView`): cada frame depende del progreso y de un reloj, con un bucle mientras el motor trabaja y un pulso al cerrar. No hay saltos al pausar ni cuando termina el motor.
- **Sin mascota.** Se quitó el código, los textos y la spec. Los estados vacíos usan íconos (`StatusMark`).

## Consecuencias
- ➕ Solo para da confidencialidad y origen probado sin servidores, y los secretos Libre y Clave pueden llevar un nombre sin prometer de más.
- ➕ Los E2E prueban el flujo real entre dos celulares con el motor real: sellar para Bea, que un tercero no lo abra y que Bea lo vea "De Ana ✓".
- ➕ Todas las pantallas se comportan igual. Lo que cabe no se mueve; lo que no cabe se desplaza como una sola página.
- ➖ Perder el llavero cambia tu identidad: tus conexiones tienen que volver a escanearte.
- ➖ Solo para gasta 96 bytes más la tarjeta (34 + nombre). En fotos chicas caben menos letras, y la app lo cuenta en vivo.
- ➖ No hay "secreto hacia adelante" por mensaje respecto al secreto del destinatario: si se filtra su llave, se pueden abrir los secretos que le mandaron. Es aceptable sin un servidor que reparta llaves de un solo uso.
- ➖ Escanear con la cámara solo se prueba en un dispositivo.
