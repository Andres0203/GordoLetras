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

### TC y rango

**TC y rango…**, en Edit → Eventos, define cuándo LTC identifica la canción y cuándo termina la presentación de letras. **Compensación de eventos** mueve juntas las frases, indicaciones e imágenes en HH:MM:SS:FF y conserva el rango de identificación. Aplicar deja el cambio en el borrador.

### Indicaciones e imágenes

Arrastra un bloque por la pista para moverlo sin cambiar su duración. Haz doble clic para editar los frames, el texto, la tipografía, el color o el tamaño. En Live primero pulsa **Autorizar edición** y confirma los cambios con **Aplicar a salida**.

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
- Las teclas de los disparadores las eliges tú.
- Mientras escribes en un campo, las flechas, Espacio y esas teclas solo escriben.

## Disparadores
- Son ocho clips de texto o imagen, comunes a todo el show.
- Pulsa **•••** sobre un disparador para editarlo: nombre, texto, imagen, tecla, posición, fondo, opacidad y duración.
- La tecla puede ser una letra o un número. Si ya la usa otro disparador, pasa al último que guardes.
- Un clic lo lanza, otro clic lo retira y lanzar otro lo sustituye.
- **Mantener al cambiar de canción** lo conserva cuando cambia la canción.

- **Formato del texto en HDMI** ajusta tamaño, color, alineación y posición vertical. El tamaño se calcula respecto a la pantalla completa y se reduce para que el contenido quepa en su región.
- **Color del botón en Live** identifica el clip en la botonera. **Fondo** configura el color de la región en HDMI.
- En **Tecla (letra o número)** puedes asignar, por ejemplo, `1` al clip 1 y `2` al clip 2. El botón **…** de cada clip en Live abre su configuración. La tecla aparece en la casilla. Los atajos de clips se ignoran mientras escribes y en Full Black o Standby.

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
- El reloj de la barra superior abre los ajustes: **Elapsed** (tiempo transcurrido) o **Remain** (cuenta atrás). Para una cuenta atrás, escribe las horas, minutos y segundos restantes. Se ajusta automáticamente, incluso si está contando.
- **Formato** alterna entre HH:MM:SS, MM:SS y Automático. MM:SS muestra los minutos totales si hay horas.
- **Formato y mensaje…** abre **Editor de pantalla → Reloj**. Allí se ajustan el color, tamaño y esquina del reloj, y el mensaje que se muestra en el extremo opuesto de la misma franja. El mensaje tiene tipografía, tamaño, negrita, cursiva y color propios.
- Si el mensaje del reloj y el texto del encabezado o pie comparten la misma franja, el texto del encabezado o pie queda en el centro de la franja.

## Editor de pantalla
- **Letras** configura tipografía, tamaño, alineación, colores y frases secundarias. **Composición** reúne el desplazamiento y las animaciones, márgenes, fondo, indicaciones, título, cierre y vacíos instrumentales.
- En **Composición → Desplazamiento y animación de letras**, elige corte, fundido cruzado, desplazamiento vertical, cilindro 3D, desplazamiento con fundido, desplazamiento con escala o **Desplazamiento continuo · SMPTE**. En continuo, la siguiente frase llega a la posición de lectura al entrar su TC. Menos tiempo entre frases produce un recorrido más rápido. **Probar SMPTE** permite comparar velocidades en el preview.
- En **Letras**, activa **Resaltar la frase activa en todos los estilos** y elige su color. **Aplicar** mantiene abierta la ventana, y **Aplicar y cerrar** guarda y la cierra.
- El **Perfil global** sirve para todas las canciones; una **Excepción** afecta a una sola.
- Nada cambia en la salida hasta **Aplicar a salida**. Puedes guardar perfiles con nombre.

## Ventana y distribución
- Arrastra los divisores para cambiar tamaños; el cursor cambia al pasar por encima. En macOS 26.0 se ven
  como una línea con un tirador.
- El menú **Ventana** muestra u oculta paneles, abre **Focus** y tiene **Restaurar distribución**.
- **Configuración** permite elegir apariencia clara, oscura o automática y la densidad.

## Sesiones
- El menú **Archivo**, o el botón de carpeta arriba a la izquierda, tiene **Abrir sesión…** (⌘O), **Abrir reciente**, **Guardar sesión** (⌥⌘S) y **Guardar sesión como…** (⇧⌘S).
- Una sesión (archivo `.gordosesion`) guarda canciones, setlists, los ocho disparadores, la imagen de Standby, los perfiles de pantalla, el reloj, la entrada, la salida y la distribución de la ventana.
- **Abrir reemplaza** todo eso. Antes se guarda una copia de lo que había en `Library/Application Support/GordoLetras/Backups`.
- No se puede abrir con la captura o la salida activas. Guardar sí se puede durante el show.
- La app sigue guardando sola tu trabajo. El archivo de sesión solo cambia cuando lo guardas.
- **⌘S** en Edit sigue guardando la canción, no la sesión.

## Copias y problemas
- En Edit, **Acciones del Setlist › Exportar todo…** crea una copia de la biblioteca.
- Importar nunca sobrescribe un archivo `.gordoletras`: las repetidas entran como copia (V1, V2).
- Si algo falla en la sincronización, exporta el registro con **⌘E** y anota la hora.

## Limpiar o importar el Setlist

En Edit, abre **Acciones del Setlist**. **Importar todo…** admite varios archivos, un respaldo completo o los archivos compatibles de una carpeta. **Eliminar duplicados…** solicita confirmación y elimina solo copias idénticas de contenido, tiempos y estilos. **Eliminar todo…** solicita confirmación para borrar toda la biblioteca, sin importar el texto de búsqueda. Las acciones de borrado se protegen durante el show o si hay un borrador sin guardar.

## Studio Liquid Glass y edición

- Abre **Configuración → Apariencia** para cambiar el tema o la intensidad. **Glass** es el valor inicial. Reducir transparencia del sistema aplica fondos sólidos.
- En Edit, usa **⌘Z** para deshacer y **⇧⌘Z** para rehacer. **⌘X**, **⌘C**, **⌘V** y **⌘A** funcionan en los campos de texto.
- En el Setlist de Edit, haz clic derecho sobre una canción y elige **Eliminar canción…**. Se pide confirmación. La eliminación se protege durante el show.
- En el timeline, haz clic derecho sobre una indicación y elige **Borrar indicación**. Si el bloque comparte imagen y texto, la imagen permanece en su pista. En Live, la acción requiere autorizar edición y aplicar a salida.

### Mensaje rápido en Live

Pulsa el icono de mensaje junto al reloj. **Enviar a pantalla** o **Enter** muestran el texto con el
formato configurado en el Editor de pantalla. **Limpiar** retira el mensaje. **Escape** cierra el
popover y descarta la edición. El cambio dura la sesión y el reloj sigue contando. Standby y Full
Black ocultan el mensaje. Blank Lyrics Only lo conserva.
