# 01 · Visión

> Esconde lo que importa dentro de lo cotidiano. Imagen, audio o video. Todo pasa en tu celular: sin servidor, sin cuentas.

## Qué es
PixelVault es una app móvil (Android e iOS) que **esconde mensajes cifrados dentro de archivos comunes**. El archivo se ve y se oye igual, y se comparte por cualquier app: WhatsApp, correo, AirDrop. Quien lo recibe lo abre con PixelVault y **ve cómo aparece el secreto**, paso a paso.

## Principios (no negociables)
1. **Sin servidor.** Esconder, cifrar y revelar ocurre en el dispositivo. No hay backend, telemetría ni cuentas.
2. **Nada sale sin cifrar.** Salvo el candado *Libre*, el mensaje va siempre cifrado con criptografía estándar (AES-256-GCM, Argon2id).
3. **Verificable.** El formato es abierto ([03-engine](03-engine.md)) y el código es abierto.
4. **Límites honestos.** La app dice cuánto cabe antes de sellar y, antes de compartir, qué sobrevive en cada app (medido, no supuesto). No promete autodestrucción: una copia del archivo siempre puede existir.
5. **La animación es la explicación.** Cada revelación muestra fases reales (escanear, extraer, reparar, descifrar) con contadores reales. Sirve igual a la persona curiosa y a la técnica.
6. **Simple primero.** Todo cabe alrededor del prisma. Sin pestañas, sin formularios: esconder es escribir, girar el candado y mantener.
7. **Sin gamificación vacía.** Sin puntos, niveles, rachas ni insignias. Lo que engancha es el secreto.

## Para quién
- Personas que quieren mandar algo privado de forma divertida: una sorpresa, una nota, una clave.
- Grupos de amigos que juegan a esconder y revelar (candado *Partes*).
- Personas técnicas que quieren una herramienta de esteganografía honesta y auditable.

## Glosario
| Término | Significado |
|---|---|
| **Secreto** | El mensaje que se esconde. |
| **Portador** | El archivo que lo lleva: imagen, audio o video. |
| **Sellar** | Cifrar el secreto y esconderlo en el portador. |
| **Revelar** | Extraerlo, reparar errores y descifrarlo. |
| **Candado** | Cómo se protege: Libre, Clave, Solo para, Tiempo, Partes. |
| **Bóveda** | Los secretos que hiciste o recibiste, en el dispositivo. |
| **Conexión** | Otra persona cuya identidad guardaste en persona o con un primer secreto. |
| **Prisma** | El logo y el centro de la pantalla de inicio. |

## Lo que no es
- No es un mensajero: no transporta archivos.
- No es una bóveda en la nube: no hay copia fuera del celular.
- No es anonimato fuerte: protege el contenido, no oculta que dos personas se escriben.
