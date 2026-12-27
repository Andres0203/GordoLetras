# Biblioteca de canciones (B03)

## Uso
1. En la ventana de operador, «Biblioteca…» (⌘L).
2. «Nueva», escribe título, TC de inicio y frame rate, pega las frases y «Guardar» (⌘S).
3. «Activar». Sin canción activa la salida queda en negro.

Para ensayar o medir sin letras, «Canción de prueba sintética» crea una canción de 900 frases, una cada
4 s desde `00:00:02:00`.

## Formato de pegado
```
01:00:05:00 primera frase
segunda línea de la misma frase
01:00:09:12 segunda frase
01:00:14:00
```
- `HH:MM:SS:FF` es el TC **tal como llega por LTC**, no relativo al inicio de la canción.
- Una línea sin TC continúa la frase anterior; un TC solo deja la pantalla en blanco.
- Las líneas vacías se ignoran. La última frase permanece hasta una línea en blanco con TC.
- Los TC deben ir en orden creciente, entre el TC de inicio y 12 horas después (se admite cruzar
  medianoche). Drop-frame (`;`) no está soportado.
- Una línea que parezca un TC mal escrito da error con su número: nunca se muestra como letra.

## Activación
- Solo «Activar» cambia la canción en pantalla; seleccionar, guardar o importar no lo hacen.
- Guardar la canción activa no altera la salida hasta «Volver a activar».
- Activar vuelve a modo Auto y conserva Full Black. Si cambia el frame rate, se reinicia la
  sincronización y la captura.
- La canción activa se recupera al reiniciar la app. No se puede borrar mientras está activa.
- En la ventana de operador, la lista muestra todas las frases: un clic o ← → cambian de frase y pasan a
  Manual; «Resincronizar» (⌘R) vuelve a Auto.
- Con la ventana de biblioteca enfocada, los atajos de operación (←, →, ⌘R, ⌘B) no actúan.

## Importar de HiWire (B04)
«Importar…» reconoce también un proyecto `.hwp` de HiWire. Antes de guardar muestra cuántas canciones son
nuevas, distintas o iguales, y pregunta si actualizar las que ya existen. Se trabaja sobre una copia: el
`.hwp` no se modifica. Cierra HiWire antes de importar para llevarte los últimos cambios.

| Canción en HiWire | En GordoLetras |
|---|---|
| con un tiempo por línea | TC absolutos; las líneas sin tiempo van con la frase anterior |
| con una sola marca o ninguna | «(sin tiempos)»: frases de hasta 2 líneas aparcadas desde `23:00:00`, para pasarlas a mano |

- El frame rate se deduce de los tiempos (25 o 30).
- Una canción se reconoce por su identificador de HiWire o, si no, por un título que solo tenga una guardada.
- No se importan setlists, marcadores, fuentes ni colores.
- El formato no está documentado por HiWire: se dedujo de dos archivos reales.

## Archivos
En `~/Library/Application Support/GordoLetras/Songs/`, un archivo por canción:

| Archivo | Contenido |
|---|---|
| `<id>.json` | versión actual |
| `<id>.json.bak` | versión anterior (copia de la actual si es nueva) |
| `<id>.json.damaged` | archivo dañado apartado al recuperar el respaldo |

Se escribe en un temporal, se sincroniza y se renombra. Si `<id>.json` falta o está dañado, se restaura
el respaldo y se avisa. Si fallan los dos, se avisa, se omite esa canción y no se toca nada. Un archivo
de una versión de formato más nueva tampoco se toca.

## Exportar e importar
Extensión `.gordoletras` (JSON, `format: "gordoletras.songs"`, `version: 1`), con una canción o toda la
biblioteca. Se pueden elegir varios archivos a la vez. Cada archivo se importa entero o nada, nunca sobrescribe (una canción repetida entra como copia) y
admite hasta 10 MB.

Los archivos exportados contienen las letras: no los subas al repositorio.
