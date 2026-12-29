# Estado

El PR #6 incorpora la fotografía oficial de B08 en el icono de la app y del volumen del DMG.
El splash usa la fotografía completa y lee la versión y compilación del paquete. La transición se
gestiona en la ventana principal y el arranque del motor LTC conserva su ruta independiente.
Queda pendiente comprobar en un Mac que el icono aparece en Finder, Dock y ⌘Tab y que el splash
solo se muestra al iniciar.

B07 en `feature/b07-stage-controls` (PR #5). B08 en curso en `feature/b08-workspaces`. Por indicación del operador, las pruebas físicas de B06, B07 y B08 se harán juntas al terminar B08.

B06 en `feature/b06-song-identification`, desde `feature/b05-song-timeline` ([PR #3](https://github.com/Andres0203/GordoLetras/pull/3)). En fase 03 de ADF-Standard.

## Qué hace la app hoy
- Lee LTC (25/30 fps NDF) por Core Audio y muestra las letras en la pantalla elegida (B01–B02).
- Biblioteca en disco con respaldo, `.gordoletras` e importación de HiWire `.hwp` (B03–B04).
- Auto identifica la canción y la frase por LTC absoluto, incluidos saltos de canción. Un solapamiento
  muestra los candidatos y requiere una elección manual.
- Lyrics Control destaca y centra la frase activa. Elegir canción, hacer clic en una frase o usar ← →
  deja el control en Manual hasta ⌘R. La biblioteca protege la edición durante Live.
- Con señal que llega pero no se decodifica, sigue hasta 12 s; con silencio, Hold.
- Log exportable (⌘E) y grabación del canal LTC alrededor de un fallo (`docs/LOG.md`).

## Validación
| Nivel | Estado |
|---|---|
| Sintético | 88 pruebas en Linux (Swift 6.0.3) |
| macOS | CI de B06 en GitHub Actions, en Intel y Apple Silicon |
| Físico, MacBook Air M3 (macOS 26.0.1, SoundGrid) | unos 16 min sin fallos, build `45e59ff`, sin pantalla externa |
| Físico, MacBook Pro (macOS 27.3, SoundGrid) | episodios de audio dañado ligados a sobrecargas de Core Audio |
| P1–P8 y L1–L6 (`docs/VALIDATION.md`) | **sin registrar como superadas** |

Sin probar en ningún Mac: importación `.hwp`, lista de frases, pantalla externa y reconexiones.

## Siguiente acción
1. El propietario prueba en el Air el DMG vigente: importar `.hwp`, lista de frases y una prueba del largo
   de un concierto con la pantalla externa.
2. Continúa B08. Reservar la sesión de pruebas físicas de B06–B08 para el cierre de B08.

## Pendiente de decisión
- Merge de los PR.
- Reloj del show: si lo inicia y detiene el operador (propuesto) y dónde se configura (`ROADMAP.md` B08 §9).
- Licencia del código propio.

## Límites conocidos
- La causa de las sobrecargas del MacBook Pro no está aislada (ajustes del driver, macOS, adaptador o el uso
  del equipo). Waves advierte de cortes con su driver en Apple Silicon.
- Durante el aguante con señal dañada, una fuente que falle emitiendo ruido fuerte avanzaría las letras.
- El frame rate de recepción se elige en el operador. Auto consulta las canciones guardadas a esos fps.
  29,97 y drop-frame siguen fuera de alcance.
- Auto requiere un Blank final para delimitar el rango. Las canciones sin cierre se pueden operar en Manual.
- La biblioteca escribe en disco en el hilo principal; sin medir con la salida activa.
- DMG firmado ad hoc, sin notarizar.

## Datos de HiWire (formato deducido)
- `.hwp` es SQLite (Core Data): `ZSONG`, `ZARTIST`, `ZSETLIST`, `ZSETLISTSONG`.
- `ZTEXT` y `ZTIMELINE` son `bplist` de `NSKeyedArchiver`. La línea de tiempo es `línea,tipo,segundos;…`;
  la línea cuenta desde 0 (incluidas las vacías) y los segundos son TC absoluto. `tipo` (0, 1, 5, 9) y
  `ZMARKERS` sin determinar y sin usar.
- Bases del propietario: 75 canciones (44 con tiempos) y 66 (1 con tiempos).

## Bitácora
### 2026-12-23
- Implementados B01–B02; 29 pruebas sintéticas superadas en Linux (Swift 6.0.3).
- El primer push falló (403, sin acceso de Claude a GitHub); resuelto por el propietario.
- Primer CI en macOS: falló porque la firma del IOProc en C no declaraba punteros no nulos como
  `AudioDeviceIOProc`. Corregido en `83e27fd`; Intel pasa.
- Pruebas en macOS superadas en ambas arquitecturas (`fab57f3`).
- El trabajo del DMG se canceló por falta de máquinas arm64 en GitHub. Pasa a `macos-15-intel`
  (sigue generando binario universal); el arranque del paquete se comprueba solo en Intel.
- La prueba de arranque reveló un fallo grave: `CVDisplayLink` entregó horas de presentación absurdas
  (−72 s a +353 s) y la salida mostró frases equivocadas. Ahora se validan (`PresentationClock`) y la
  prueba de arranque falla si la secuencia de frases no es la esperada.
- Corrección confirmada en macOS (`49000a3`): 4 actualizaciones de salida, las esperadas; error de
  software en el cambio de frase 28 ms en máquina virtual (no es medida física).
- Apple Silicon: el trabajo de `ec11a8d` y su reintento se cancelaron por capacidad de GitHub. Pendiente
  relanzar «Tests (macos-15)» cuando haya máquinas, antes de aceptar la entrega.
- El propietario instala el DMG, informa que funciona y pide avanzar. Siguiente bloque: B03.
- B03 implementado. Al hacerlo se detectó que cambiar de canción con el mismo número de frase no habría
  redibujado la salida; corregido (`contentRevision`) y cubierto por pruebas.
- El propietario aporta el brief de identidad gráfica y maquetas; incorporado en `ROADMAP.md` (B08). Sin
  cambios de interfaz. Las maquetas en Google Stitch van después de validar B01–B02.
- Ajustes del propietario al diseño (formato de texto, reloj externo, cambio de frase con teclas y clic):
  `ROADMAP.md` B08 §9 y prompts de Stitch. Sin cambios en la app.
- El propietario define que el reloj externo cuenta el show completo.
- Reloj del show: Remain con tiempo escrito a mano y Elapsed libre; sin cálculo desde las canciones.
- Primera prueba del propietario en Mac: la importación de `.gordoletras` no funciona. Causa probable: el
  panel pedía un tipo «conforme a JSON» que los archivos no tienen. Corregido y cubierto en la prueba de
  arranque; pendiente de confirmar en su Mac.
- `93488f1`: CI en verde en Apple Silicon e Intel; DMG generado y prueba de arranque superada, incluida la
  del tipo de archivo. El propietario instala el DMG anterior y abre la app; la importación corregida está
  sin probar en su Mac.
- El propietario informa que el archivo sigue en gris al importar (sin confirmar con qué versión). Se quita
  el filtro de tipos del panel de importación; pendiente de confirmar en su Mac.
- El propietario pide importar de más de una vez: el panel admite varios archivos. Pendiente en su Mac.
- El propietario pide un log exportable para conflictos de SoundGrid: ampliado el diagnóstico (`docs/LOG.md`).
  Sin probar en un Mac ni con SoundGrid.
- Primer registro del propietario con SoundGrid (48 kHz, buffer 512, 30 fps, build `53a2f43`, macOS 27.3):
  importa, activa canción y engancha LTC. Unos 4,5 min con 20 pérdidas, casi todas breves o ante cambios de
  posición; un hueco de unos 7 s en Hold con el TC avanzando, ráfagas Freewheel/Locked cada ~0,25 s y
  5 sobrecargas de Core Audio en un mismo instante. Causa sin determinar (el log de esa versión no registra
  red ni audio). No cuenta como P1 superada.
- Segundo registro con SoundGrid (build `a1d1e90`, 48 kHz, buffer 512, 30 fps): 2 min 16 s de reproducción
  continua en Locked, sin frames rechazados ni perdidos, sin saltos de audio, sobrecargas ni errores en las
  interfaces según macOS. Las pérdidas posteriores corresponden a cambios de canción del propietario. SoundGrid
  marcó dos errores al principio (texto no registrado) sin efecto visible en el log. Salida HDMI sin abrir.
  No sustituye a P1–P8.
- Tercer registro con SoundGrid (build `a1d1e90`, unos 20 min): cuatro episodios iguales. Ráfaga de
  sobrecargas de Core Audio y salto de tiempo, unos 7 s en Hold con señal presente y frames rechazados, y
  cerca de 1 s de Freewheel/Locked; unos 9,5 s de afectación cada vez. Fuera de ellos, estable.
  Simulación sintética (no versionada): un corte de 121 ms o 120 ms de señal basura se recuperan en ~0,15 s,
  así que el corte solo no explica los 7 s. Hipótesis sin confirmar: el audio entregado tras la sobrecarga
  no es decodificable durante ese tiempo. Pendiente capturar la entrada en el momento del fallo.
- El propietario: Ableton corre en otro Mac; los dos errores de SoundGrid salen al iniciar la captura.
  Se añade grabación del canal LTC en cada fallo (`docs/LOG.md`) para reproducirlo. Prioridad: resolver esto
  antes de seguir con bloques nuevos.
- La prueba de arranque falló en CI con una hora de presentación 218 ms adelantada, que provocó un retroceso
  de frase. El margen aceptado pasa de +250 a +100 ms.
- Grabaciones de dos fallos (build `725067f`, no versionadas): el audio entregado a la app trae empalmes,
  sobre todo en fronteras de 128 muestras, durante unos 9 s tras la sobrecarga; libltc baja a 0–7 frames/s.
  Reproducido con el código de la app en Linux (Hold 6,7 y 7,1 s), también con marcas de tiempo ideales.
  Waves advierte de cortes intermitentes al grabar o reproducir con su driver en Apple Silicon
  (https://www.waves.com/support/tech-specs/system-requirements); falta saber qué Mac es. Sin confirmar con
  una grabación independiente. Propuesta pendiente de decisión: seguir corriendo hasta ~12 s cuando hay
  señal pero no se decodifica.
- El propietario aprueba seguir corriendo con señal dañada (12 s) e informa que HiWire funciona sin problemas
  por SoundGrid (sin detalle de si en el mismo Mac ni con el mismo LTC). Implementado; sin probar en su Mac.
- Con las dos grabaciones reales reproducidas en Linux, el código nuevo no pasa a Hold ni salta (antes
  6,7 y 7,1 s en Hold y dos saltos de ~0,2 s por audio repetido).
- HiWire recibe el mismo LTC en otro Mac (MacBook Air M3) sin problemas. Los fallos se han visto en el
  MacBook Pro con GordoLetras; falta cruzar equipo y programa para saber cuál de los dos influye.
- Prueba simultánea (build `45e59ff`, mismo LTC, unos 16 min). MacBook Air M3 (macOS 26.0.1, SoundGrid 64
  canales, latencia 64): sin sobrecargas, saltos de tiempo ni frames perdidos. MacBook Pro (macOS 27.3,
  48 canales, latencia 32): un episodio de 6 sobrecargas y audio dañado unos 10 s, con la misma firma de
  empalmes; la app aguantó en Freewheel sin Hold ni saltos y el TC coincidió con el del Air. El daño es local
  del Pro. Candidatos sin aislar: ajustes del driver, versión de macOS, adaptador de red.
- El propietario confirma que el MacBook Air M3 es el equipo de show; el MacBook Pro es de pruebas y uso
  personal. Los fallos del Pro dejan de bloquear. Pendiente en el Air: prueba larga con pantalla externa.
- B04 implementado (importador `.hwp`). Contra las dos bases del propietario, fuera del repositorio: 75 y 66
  canciones sin avisos; la actual coincide canción por canción con la conversión previa. Sin probar en Mac.
- El propietario indica que las sobrecargas del Pro coincidieron con estar usándolo para conversar.
- El propietario pide lista de frases con un clic (sin botones de anterior y siguiente) y documentación para
  que Codex pueda continuar. Hecho; la lista está sin probar en Mac.

### B05 — Song Timeline y Lyrics Editor
- Edición local por frames, Blank, selección múltiple, formato por frase, historial y simulación.
  Guardado v2 con lectura v1. Limitaciones de HiWire y guía de uso en docs/LIBRARY.md.
- Swift 6.0.3 Linux, 74 pruebas superadas. Compilación de SwiftUI y DMG universal en GitHub Actions.
- Acceso restaurado tras el 403. PR #3 abierto. Pendiente validar físicamente el
  DMG en Mac con arrastre, selección, edición, guardado, reactivación y bloqueo Live.
  Siguen pendientes todas las validaciones físicas previas, incluidos P1–P8 y L1–L6.
- Revisión de B05 y correcciones autorizadas por el propietario: la frase grande se reduce en vez de
  cortarse (área de texto ampliada hacia abajo), las vistas previas usan la misma composición, los
  espacios sobrantes ya no bloquean guardar ni editar, deshacer agrupa la escritura continua y «Dividir»
  muestra el corte. 79 pruebas en Linux. Sin probar en pantalla.

### Rendimiento del editor B05
- Tras el aviso de clics lentos, la regla ajusta la densidad de marcas al zoom y conserva la escala
  por frames. Arrastrar el cabezal en la regla deja fijo el desplazamiento. La simulación actualiza
  el cabezal solo mientras reproduce y busca la frase activa por orden temporal.
- Una muestra del proceso en macOS 27.3 (build `65a5141`) registró en 548 de 1091 muestras del hilo
  principal la reconstrucción de marcas de `NSSlider`. El deslizador del cabezal ahora es continuo
  y redondea su valor al frame más cercano, sin solicitar una marca nativa por frame.
- El operador confirma que los clics ya no bloquean la app y que la interfaz responde con fluidez.
  Queda pendiente medir el consumo de CPU tras la corrección y completar las validaciones físicas
  previstas para B05 y los bloques anteriores.
- Una segunda muestra en el mismo macOS (build `07d4c42`) no registró reconstrucción de marcas
  del deslizador en ninguna de las 1387 muestras del hilo principal. La huella máxima reportada
  bajó de 317,9 MB a 101,3 MB entre las dos sesiones. La muestra no mide el consumo global de CPU
  ni sustituye las validaciones de LTC y HDMI.

### B06 — Identificación automática y Lyrics Control
- Rangos por TC de inicio y Blank final, con fin exclusivo y soporte de medianoche. Se usa la posición
  de SyncEngine a tiempo de presentación para seleccionar canción y frase. La biblioteca conserva su orden.
- La lista y el preview muestran la misma versión que la salida. Manual se conserva tras cambios de
  LTC, solapamientos, pérdida y recuperación de señal. Las pruebas físicas de este bloque y de los
  anteriores siguen pendientes.
- La rama B06 incorpora la corrección del deslizador validada por el operador en B05.

### B07 — Controles de salida
- Standby con imagen local y Blank Lyrics Only. Full Black tiene prioridad y al quitarlo vuelve
  el modo anterior. Lyrics Control y LTC siguen avanzando durante ambos modos.
- Pendiente la validación física de B07.
- B07 añade una pista de indicaciones de texto por canción, con edición por frames, simulación,
  salida y archivos v3 cuando hay indicaciones. Los v1 y v2 siguen siendo legibles.
- Las indicaciones pueden incluir una imagen por intervalo. Se guardan dentro de la canción y se muestran
  en simulación y HDMI. Con texto visible, la imagen baja de intensidad para facilitar la lectura.
- Los setlists se guardan localmente y presentan disparadores de canción en el orden definido por
  el operador. Se pueden accionar durante Live. La edición de los setlists queda protegida durante Live.

### B08 — Espacios de trabajo y pantalla
- La ventana principal ofrece Live, Edit y Focus. Edit muestra la biblioteca y el editor.
  Focus permite ocultar la biblioteca para ampliar el timeline. Live conserva los controles de operación.
- El editor de pantalla tiene preview independiente, escala de texto, margen lateral, fondo y visibilidad
  de indicaciones. Guarda ajustes globales locales y bloquea cambios mientras la salida o la captura están activas.
- Añadidos tipografía, alineación, espaciado, colores, frase siguiente, transición y perfiles por canción.
  El reloj del show ofrece Elapsed y Remain, inicio y pausa manuales y ajustes globales de posición, tamaño y color.
  Sigue pendiente la aprobación gráfica definitiva de las maquetas y la sesión física conjunta B06–B08.

### B08 — Revisión de la especificación aprobada

- Referencia de implementación: especificación visual en `205dfb7`. El PR #6 incorpora editor
  continuo, captura y compensación por frames, edición autorizada en Live, clips, perfiles reutilizables,
  compositor compartido, transiciones y distribuciones persistentes.
- La aceptación conjunta de B06–B08 queda pendiente en el Mac del operador con HDMI y SoundGrid.
  Los tiempos de retorno visual y parámetros de clips que siguen en propuesta no se consideran calibrados.

### B08.1 — Corrección visual

- Live integra estado, reloj y conexiones en la barra superior. La botonera queda bajo el preview
  y el diagnóstico se consulta bajo demanda. Edit prioriza el documento y separa el TC en una regla nativa.
  Ambos conservan el timeline a todo el ancho inferior.
- Se distinguen homónimos por ID en Setlist. Las importaciones de archivos pueden conservar copias
  separadas y HiWire mantiene el espacio interior. Las capturas muestran una canción seleccionada
  en Edit distinta de la que está activa con el mismo título. No se modifica el repertorio existente.
- La coherencia visual se revisa con ventanas de macOS renderizadas con contenido de ensayo.
  La reconexión HDMI y la prueba larga con SoundGrid siguen reservadas al Mac del operador.
- Segunda pasada de B08.1 sobre las capturas de `ad4a1d7`: la regla de TC pintaba encima del editor
  (texto, cabecera y formato invisibles desde macOS 14) y la regla del timeline de Live se estiraba hasta
  descuadrar las pistas. Corregidos ambos, con disparadores con miniatura, controles fijos con texto y
  acciones de guardado encima del timeline.
- Sin confirmar: el origen de las canciones repetidas, los espacios anchos y el bloque único en Edit
  requiere el proyecto del operador. No se modifica el repertorio.

### B08.2 — Comentarios de la primera prueba del DMG B08.1
- Doble clic activa la canción (Edit y Live); **Aplicar a salida** siempre disponible en Edit; reloj en
  salida con un clic; más tipografías; edición rápida (•••) y teclas para los disparadores; acceso a la
  imagen de Standby; ayuda dentro de la app (`docs/AYUDA.md`).
- La edición de disparadores desde Live cambia lo indicado en la especificación (solo desde Edit), a
  petición del propietario.
- Decisión del propietario: los disparadores se quedan bajo el preview, no en la barra inferior de las
  maquetas. En Edit el timeline sigue abajo, según las instrucciones escritas de B08.1.
- Sin probar en físico.

### Ajustes de operación tras B08.2

- Se conserva el mapeo individual incorporado en B08.2. La ayuda describe los atajos y separa el color
  de los botones del fondo y el formato de texto de los clips en HDMI.
- El reloj admite horas, minutos y segundos, formato numérico y mensaje personalizable. Composición
  enumera todas las animaciones, incluye una prueba en el preview y añade el modo de frases fijas
  con resaltado por color.

### Ajuste del movimiento de letras y del Editor de pantalla

- El compositor usa un recorrido ascendente lineal tipo créditos y diferencia fundido, desplazamiento
  lateral, escala y cilindro. La duración del recorrido vertical se guarda por separado.
- Los ajustes de cada pestaña del Editor de pantalla se desplazan debajo del preview. Validación visual
  pendiente en el Mac del operador.

### Ajustes operativos de la prueba B08

- Control de letras adaptable. Composición de reloj con mensaje en el lado opuesto, Remain editable
  en marcha, resaltado de frase independiente y recorrido continuo sincronizado por SMPTE.
- Indicaciones personalizables por doble clic y desplazables en Edit y Live autorizado. Se añade
  importación masiva y limpieza confirmada de duplicados o biblioteca completa.
- Ventanas con Aplicar y Aplicar y cerrar, ayuda buscable y revisión del acabado nativo. Validación
  visual, velocidad del recorrido con una señal física y latencia HDMI pendientes en el Mac del operador.

### B08.2 · Studio Liquid Glass

- Identidad de operador con intensidad persistente, cuatro presets, materiales nativos y alternativa
  sólida para Reducir transparencia. Ver [especificación B08](docs/B08-ESPECIFICACION-VISUAL.md).
- Borrado individual desde Edit, menú contextual para indicaciones e imágenes, historial del borrador
  en el menú Edición y splash de un segundo.
- Sigue pendiente revisar Liquid Glass nativo en macOS 26 y la sesión física conjunta B06–B08.

### B08.3 · Refinamiento Liquid Glass y mensaje rápido

- Materiales independientes para Setlist, barra superior, Control de letras, popovers y Editor de
  pantalla. Live distingue consulta de canción en escena y reserva espacio para los ocho clips.
- Mensaje rápido para la sesión sobre el compositor existente. La prueba de arranque comprueba
  formato, reloj, prioridad de salida y continuidad del desplazamiento.
- La legibilidad sobre otras aplicaciones y la salida HDMI física quedan para el Mac del operador.

### B08.4 · Setlist e importación

- El Setlist deja de depender de la identidad del borrador en Edit. Las filas conservan su UUID y
  la selección consultada de Live sigue separada de la canción en escena.
- HiWire conserva registros vacíos, sin TC y parcialmente sincronizados. El formato v6 distingue
  un TC de inicio ausente de un TC de frase y protege las ediciones al reimportar. Las canciones
  incompletas quedan fuera de identificación automática.
- La gestión futura del repertorio del show queda aplazada. La validación física sigue pendiente.

### B08.4 · Arranque en macOS 26

- El build `5137c57` abortó en macOS 26.0.1 durante el cálculo de restricciones de la
  ventana principal. Los ajustes del Setlist y de ventanas se aplican después del montaje,
  y los divisores solo se mueven cuando hay una posición guardada distinta.
- En macOS 26.0.x los controles flotantes usan el material translúcido de compatibilidad.
  CI abre el paquete mediante Launch Services en Live y Edit. La reproducción del fallo
  y la validación del nuevo build en macOS 26.0.1 quedan pendientes.
- El propietario volvió a observar el mismo cierre con `9b4079e` en macOS 26.0.1.
  En macOS 26.0.x los divisores de Edit, Live y Focus pasan a una distribución SwiftUI
  que asigna tamaños explícitos a los paneles, con arrastre y restauración de posiciones.
  CI fuerza también esta distribución al probar el arranque y el desplazamiento del Setlist.

### Auditoría tras la prueba en macOS 26

El propietario informó de que en el MacBook Air con macOS 26 ya no podía cambiar el tamaño de ventanas y
paneles. `--check-resizing` abre la app empaquetada en el CI, arrastra los separadores, redimensiona la
ventana y escribe en un campo, en Live y Edit, con paneles nativos y de compatibilidad.

Corregido:
- Paneles de compatibilidad (macOS 26.0): al agrandar la ventana el área principal no crecía; la altura y
  anchura extra iban al último panel. Ahora se guarda el tamaño de cada panel lateral y crece el principal.
- Separador de compatibilidad: medía 5 puntos, sin cursor de redimensionar. Ahora es un control AppKit de
  8 puntos, con tirador visible y cursor.
- Live: las flechas cambiaban de frase en la salida aunque se estuviera escribiendo en un campo.
- Live: no se podía aplicar el ajuste de la primera frase en canciones sin TC de inicio. Sigue bloqueado si la
  canción tiene indicaciones o imágenes, que se cuentan desde esa frase y se desplazarían con ella.
- Editor de pantalla: aplicar un borrador antiguo podía deshacer el mostrar u ocultar reloj hecho en Live.
- Un mensaje guardado en el Editor de pantalla no se veía si antes se había usado el mensaje rápido.

Pendiente: en Edit, mover la primera frase de una canción sin TC de inicio desplaza sus indicaciones e
imágenes, y no permite adelantarla.

Límites: el CI prueba macOS 15 y 26.7, no 26.0.x; los paneles de compatibilidad se fuerzan allí. No está
confirmado qué versión de macOS tiene el equipo ni que el fallo observado fuera este. Pendiente la prueba
física. Sin revisar a fondo: captura de audio, decodificación LTC y motor de sincronización (sin cambios).

### Sesiones

Petición del propietario: Abrir, Guardar, Guardar como y Abrir reciente. Decisión suya: la sesión incluye
canciones y setlists además de configuración y disparadores, y al abrirla reemplaza lo cargado, con copia
automática previa. Formato `.gordosesion` (lista de propiedades binaria; `SessionFile`). La fuente de tiempo
(LTC o simulación) y «mostrar timecode en la salida» no se guardan: la app arranca siempre en LTC. El
archivo no se abre con doble clic desde el Finder. Pendiente la prueba física de los menús y paneles.

