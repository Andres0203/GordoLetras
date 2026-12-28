# Ayuda de GordoLetras

## Primeros pasos
- Crea canciones en **Edit** con **+**, o impórtalas con **Archivo › Importar HiWire o canciones…**
- En **Live**, abre **Conexiones**: elige dispositivo, canal y frame rate (25 o 30), pulsa **Iniciar captura**, elige la pantalla y pulsa **Abrir salida**.
- La pantalla externa debe estar en modo extendido, no en espejo.
- **Esc** con la ventana de salida seleccionada, o **Cerrar salida**, la cierran.

## Edit: canciones y letras
- A la izquierda está el Setlist, en el centro el editor, a la derecha el Inspector y abajo la línea de tiempo.
- **Enter** crea una frase nueva. **Shift+Enter** añade una línea dentro de la misma frase.
- Selecciona texto para aplicar negrita, cursiva, subrayado, fuente, tamaño, color o alineación. **Heredar formato** vuelve al del perfil de pantalla.
- Una frase **Sin TC** se guarda como pendiente y no sale a pantalla.
- **⌘F** busca y reemplaza.

### Guardar y aplicar
- **Guardar** (⌘S) guarda la canción sin cambiar lo que está en la salida.
- **Aplicar a salida** (⌘↩) guarda y hace efectivos los cambios en la canción que está en escena.
- Con la captura o la salida activas solo está disponible **Aplicar a salida** (⌘S o clic).
- **Descartar** recupera la última versión guardada.

### Activar una canción
- Haz **doble clic** en la canción del Setlist, en Edit o en Live. Queda en modo Manual.
- Un solo clic solo la consulta. Con cambios sin guardar, el doble clic no los descarta.

## Tiempos y sincronización
- **Capturar TC**: actívalo, elige fuente **Interna** o **LTC** y pulsa **Espacio** para marcar cada frase.
- **Compensar TC…** desplaza los tiempos y ajusta el inicio y el fin de identificación y el fin de letras.
- En la línea de tiempo puedes arrastrar bloques. **+ Blank** añade un momento sin letra.
- Para que **Auto** reconozca una canción por LTC, debe terminar con un Blank o tener un fin de identificación.

## Live
- Arriba: señal LTC, modo, conexiones, reloj, ayuda, Editor de pantalla y diagnóstico.
- **Control de letras**: un clic en una frase la pone en pantalla y pasa a **Manual**.
- **Autorizar edición**, sobre la línea de tiempo, permite ajustar tiempos. No cambia la salida hasta **Aplicar a salida**.
- **Auto** sigue el LTC. **Manual** se mantiene hasta pulsar **⌘R** o **Resincronizar**.

### Estados de la señal
- **LOCKED**: se recibe LTC.
- **FREEWHEEL**: corte breve; las letras siguen avanzando.
- **HOLD**: se perdió la señal; la pantalla se queda donde estaba.
- **NO LTC**: todavía no hay señal.

## Atajos de teclado en Live
- **← ↑**: frase anterior.
- **→ ↓ Espacio**: frase siguiente.
- **Inicio**: título. **Fin**: cierre.
- **⌘R**: volver al LTC. **⌘B**: Full Black. **⌘E**: exportar el registro.
- Las teclas de los disparadores las eliges tú. No actúan mientras escribes en un campo.

## Disparadores
- Son ocho clips de texto o imagen, comunes a todo el show.
- Pulsa **•••** sobre un disparador para editarlo: nombre, texto, imagen, tecla, posición, fondo, opacidad y duración.
- La tecla puede ser una letra o un número. Si ya la usa otro disparador, pasa al último que guardes.
- Un clic lo lanza, otro clic lo retira y lanzar otro lo sustituye.
- **Mantener al cambiar de canción** lo conserva cuando cambia la canción.

## Controles de salida
- **Letras**: vuelve a mostrar las letras.
- **Standby**: muestra la imagen de espera. Retira el disparador activo y oculta el reloj.
- **Blank Lyrics Only**: oculta solo las letras; mantiene reloj, indicaciones y disparador.
- **Full Black**: todo en negro. Retira el disparador activo.

## Imagen de Standby
- Pulsa el botón con el icono de imagen y **+** junto a **Standby**, o usa **Configuración › Imagen de Standby…**, o el Editor de pantalla.
- Cárgala antes del show: no se puede cambiar con la captura o la salida activas.

## Reloj
- **Reloj en salida** lo muestra u oculta en la pantalla con un clic. El botón de al lado lo inicia o pausa.
- El reloj de la barra superior abre los ajustes: **Elapsed** (tiempo transcurrido) o **Remain** (cuenta atrás). Para una cuenta atrás, escribe minutos y segundos y pulsa **Preparar**.
- Color, tamaño y esquina se cambian en el Editor de pantalla.

## Editor de pantalla
- Define tipografía, tamaño, colores, márgenes, animaciones, encabezado, pie, título, cierre y vacíos instrumentales.
- El **Perfil global** sirve para todas las canciones; una **Excepción** afecta a una sola.
- Nada cambia en la salida hasta **Aplicar a salida**. Puedes guardar perfiles con nombre.

## Ventana y distribución
- Arrastra los divisores para cambiar tamaños.
- El menú **Ventana** muestra u oculta paneles, abre **Focus** y tiene **Restaurar distribución**.
- **Configuración** permite elegir apariencia clara, oscura o automática y la densidad.

## Copias y problemas
- En Edit, **Acciones del Setlist › Exportar todo…** crea una copia de la biblioteca.
- Importar nunca sobrescribe un archivo `.gordoletras`: las repetidas entran como copia (V1, V2).
- Si algo falla en la sincronización, exporta el registro con **⌘E** y anota la hora.
