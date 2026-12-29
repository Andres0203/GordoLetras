# Biblioteca de canciones (B03–B06)

## Uso
1. En la ventana de operador, «Biblioteca…» (⌘L).
2. «Nueva», escribe título, TC de inicio y frame rate, pega las frases y «Guardar» (⌘S).
3. Añade un Blank final para usar Auto, o usa «Seleccionar en Manual» para operar la canción a mano.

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

## Identificación y selección (B06)
- Configura en el operador los fps de la señal LTC (25 o 30 NDF). En Auto, cada canción guardada de
  esa tasa se identifica desde su TC de inicio hasta el Blank final, con el fin excluido. El inicio
  puede preceder a la primera frase. Los Blank intermedios dejan la salida vacía dentro de la canción.
- Si hay dos o más rangos en el mismo TC, la salida Auto queda en negro y el operador ofrece las
  canciones coincidentes. Elige una para continuar en Manual. Un TC fuera de los rangos deja negro y
  se indica aparte del estado de señal. Se puede recibir LTC en Locked entre canciones.
- Las canciones sin frases o sin cierre explícito se pueden elegir a mano. Para usar Auto, guarda un
  timeline con tiempos definitivos y añade un Blank final. En HiWire, sustituye primero los tiempos
  provisionales de las canciones «(sin tiempos)».
- Selecciona cualquier canción guardada desde el operador o desde Biblioteca. Se muestra la frase
  correspondiente al LTC si existe y es de la misma tasa, o la primera frase si está disponible. En
  Lyrics Control, un clic o ← → cambian de frase. La lista centra la frase activa y conserva las
  anteriores y siguientes para navegar.
- El modo Manual mantiene la canción y la frase ante saltos, pérdida y recuperación de LTC. ⌘R
  vuelve a Auto si hay una referencia activa (Locked o Freewheel). Full Black se conserva al cambiar
  de canción o modo. En Biblioteca enfocada, los atajos de operación no actúan.
- Guardar mantiene la versión que está en Manual hasta elegirla de nuevo. Seleccionar un borrador en
  la lista no activa la canción. Al reabrir, se recupera la última elección manual en el editor y el
  operador empieza en Auto. La canción en escena está protegida contra el borrado.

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
Extensión `.gordoletras` (JSON, `format: "gordoletras.songs"`, `version: 2`), con una canción o toda la
biblioteca. Se pueden elegir varios archivos a la vez. Cada archivo se importa entero o nada, nunca sobrescribe (una canción repetida entra como copia) y
admite hasta 10 MB.

Los archivos exportados contienen las letras: no los subas al repositorio.

## Edición B05

- Arrastra un bloque o usa ⌘ clic sobre varios bloques o sus TC en la lista. Cambia el frame relativo
  de la primera frase seleccionada o pulsa ±1 f. El grupo conserva las distancias y no cruza otros TC.
  La regla y el deslizador mueven el cabezal. Usa el desplazamiento horizontal y Zoom para ampliar.
- El TC de la lista es absoluto. El frame 0 corresponde al inicio de la canción. Cambiar inicio o fps
  conserva las etiquetas SMPTE y exige que sean válidas a la nueva tasa. No convierte automáticamente
  los tiempos. Se admiten 25 y 30 fps NDF.
- «Simular» recorre el borrador sin audio. El visor sigue al cabezal. Hay diez segundos de margen
  después del último bloque para editar. El Blank final también delimita el rango de Auto.
- Escribe debajo de la regla. Añadir inserta en el cabezal o, si ya está ocupado, a mitad del intervalo
  (dos segundos después para el último). Vaciar una frase crea un Blank. Eliminar quita la marca.
  Dividir usa el número de caracteres indicado y la mitad del intervalo temporal. Unir conserva el
  primer TC y requiere dos frases consecutivas con igual estilo. Deshacer y Rehacer conservan hasta
  100 cambios del borrador; escribir seguido en una frase o arrastrar el color cuenta como un cambio.
  Los espacios sobrantes y líneas vacías se recortan al guardar o editar. Cambiar de canción o descartar reinicia el historial.
- La captura o una salida abierta bloquean la edición. La activación de canciones guardadas sigue
  disponible. La selección del borrador es independiente del control manual de la canción en escena.
- v2 añade a cada línea un objeto `style` con `bold`, `italic`, `uppercase`, `size` (8–200) y `rgb`
  (entero sRGB de 24 bits). Se lee v1 con blanco, negrita y tamaño base 28. Las versiones anteriores
  de la app no leen v2. Las mayúsculas son visuales. El tamaño se escala con la altura de salida.
  Una frase que no quepa al tamaño elegido se reduce hasta caber, en la salida y en las vistas previas.
  Una frase admite un solo estilo. El pegado masivo se desactiva con estilos personalizados.
- HiWire conserva el tratamiento de tiempos de B04. El lector extrae texto, sin interpretar los
  atributos internos de NSKeyedArchiver. El aviso de actualización permite importar solo las nuevas
  para proteger ediciones y estilos. Conserva el original para recuperar atributos no compatibles.

## Indicaciones temporizadas (B07)

En el Lyrics Editor, abre «Indicaciones…» y añade una indicación en el cabezal. Cada una tiene
texto de una línea (hasta 120 caracteres), una imagen o ambos, y un intervalo en frames relativos al inicio de la
canción, con fin exclusivo. Los intervalos de una canción no pueden solaparse. Aplica los cambios
al borrador y guarda la canción. Cambiar el inicio o los fps mantiene los números de frame
relativos, por lo que cambia la posición SMPTE de las indicaciones.

La simulación y la salida muestran la indicación al pie. Blank Lyrics Only conserva la
indicación. Standby y Full Black la ocultan. El control manual de letras no mueve las indicaciones,
que siguen la referencia temporal de la canción seleccionada cuando está disponible.

Las canciones con indicaciones se exportan en formato v3. Los archivos sin indicaciones se siguen
escribiendo en v2. Se pueden leer v1 y v2. Las versiones anteriores de GordoLetras necesitan una
actualización para abrir archivos v3.

Adjunta la imagen desde el menú de la fila. La app crea una copia JPEG de hasta 500 kB y
1280 píxeles en su lado mayor. El límite por canción es 5 MB de imágenes. La imagen forma
parte del archivo de canción y sigue disponible si se mueve el original. Blank Lyrics Only
conserva la imagen, igual que la indicación. Standby y Full Black la ocultan.

## Disparadores del setlist (B07)

En la ventana de operador, abre «Editar setlists…». Crea una lista, añade canciones guardadas
y ordénalas con las flechas. Los setlists se guardan en este Mac. Seleccionar uno cambia el grupo
de disparadores visible. Al pulsar una canción se pone en escena en Manual. Usa ⌘R para devolver
el control al LTC. Auto sigue consultando toda la biblioteca.

Los disparadores globales Standby, Blank Lyrics Only y Full Black están disponibles con cualquier
setlist. Durante Live puedes usar los disparadores y cambiar de setlist. Su edición queda bloqueada.

## B08. Texto enriquecido y captura

El editor es un documento continuo. Enter abre otra frase y Shift+Enter añade una línea dentro de la
misma frase. Las frases que todavía no tienen TC se guardan como pendientes y quedan fuera de la
salida. En modo **Capturar TC**, espacio asigna el TC interno o el LTC válido a la frase y pasa a la
siguiente frase con texto. En **TC y rango…** puedes separar los límites de identificación, el fin de
letras y la compensación de eventos.

Los archivos con atributos por fragmento, frases pendientes, rango independiente o excepciones de
vacío usan v4. Se siguen leyendo v1–v3 y las canciones que solo necesitan v2/v3 se siguen escribiendo
en esos formatos.

### Operaciones en bloque del Setlist

**Importar todo…** lee respaldos completos, varios archivos o los archivos compatibles del primer nivel
de una carpeta. El diálogo de HiWire sigue controlando las actualizaciones. **Eliminar duplicados…**
agrupa únicamente coincidencias completas de nombre, formato, tiempos, letras e indicaciones. Se conserva
la copia activa o seleccionada cuando pertenece al grupo, y las listas guardadas pasan a usar el ejemplar
conservado. **Eliminar todo…** vacía la biblioteca completa tras confirmar. Ambos borrados se bloquean
durante el show o con un borrador pendiente.

El formato SongArchive v5 se usa si alguna indicación tiene tipografía, color o tamaño personalizado.
Los archivos v1–v4 siguen siendo legibles y conservan su versión de exportación si no usan ese formato.

### Importación incompleta · B08.4

HiWire admite canciones sin letra, sin marcas, con ambos datos ausentes o con TC parcial. Los
rótulos del Setlist separan el estado de las letras y sus marcas del TC de inicio. Un valor de
inicio vacío se puede guardar. Las frases sin marca quedan pendientes en el editor y se pueden
sincronizar con captura o añadiendo sus tiempos. La identificación automática requiere letras
sin pendientes y los límites válidos del motor.

El formato v6 conserva registros originales de HiWire, incluidas marcas sin frase, y distingue
un inicio sin asignar de 00:00:00:00. Se siguen leyendo las versiones v1–v5. Al repetir HiWire se
compara el registro de origen, incluso si se editaron las letras después. Las revisiones del origen
se importan por separado, y las canciones antiguas con UUID coincidente se protegen. Los títulos
iguales no se usan para reemplazar canciones.
