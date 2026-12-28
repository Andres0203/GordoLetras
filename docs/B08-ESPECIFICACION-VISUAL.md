# Especificación visual B08

El diseño visual principal se aprobó el 27 de diciembre de 2026. Este documento reúne las decisiones vigentes y prevalece sobre los prompts y las maquetas anteriores. La implementación se revisa por separado al final. Todos los ejemplos son ficticios.

## Edit
- Setlist único (biblioteca y repertorio), ocultable desde Ventana, búsqueda incremental mediante lupa junto a +.
- Editor continuo estilo TextEdit: selección parcial y entre frases, formato enriquecido simultáneo, copiar/pegar, deshacer/rehacer, búsqueda y reemplazo. TC absoluto separado y legible. Los atributos locales explícitos prevalecen sobre el perfil global; los demás se heredan. Restablecer formato recupera herencia.
- Enter crea frase independiente; Shift+Enter salto interno en la misma frase. Filas sin TC ni texto (incluidos espacios/tabulaciones) no generan eventos, bloques, filas Live ni huecos HDMI. Texto sin TC queda pendiente de sincronización. TC sin texto: tratamiento como evento incompleto sin apagado accidental, propuesta pendiente.
- Timeline horizontal estilo DAW por canción, zoom y cabezal, pistas Letras, Indicaciones, Imágenes y Marcadores según disponibilidad real. Marcadores y Blank programados: conservar si ya implementados; si no, candidatos a v1.2. Inspector para configuración de eventos y triggers.
- Edición durante show: preparar cambios, confirmar mediante Aplicar a salida; descartar sin afectar salida activa. 

## Sincronización y desplazamiento
- Captura en Edit mediante espacio en modo explícito de captura: registrar TC y avanzar a siguiente frase con texto. Fuente LTC externa o referencia temporal interna para trabajo offline con reproducción en otro dispositivo. No incorporar audio interno ni exigir emisión de LTC audible.
- TC inicial editable, 25/30 fps, transporte interno; repetir captura. Propuesta técnica: reloj monotónico y cálculo entero por frames; verificar precisión.
- Desplazamiento positivo/negativo HH:MM:SS:FF de todos los eventos internos de canción (letras, indicaciones, imágenes y otros eventos temporales), o selección. Mantener distancias relativas; vista previa y deshacer recomendados. Rango de identificación independiente; no desplazarlo implícitamente al compensar conteo.
- Inicio, primera frase, fin de letras y fin de canción independientes. Identificar por rango, no por coincidencia exclusiva con primer frame. Activar al primer TC válido dentro del rango; sin demora artificial. Latencia real de adquisición/render no certificada.

## Live
- Barra superior compacta: nombre app, Edit/Live, TC monoespaciado, modo y estado de señal diferenciados. Timeline amplio siempre consultable; bloqueado por defecto. Autorizar edición permite ajustar bloques por frames y aplicar cambios explícitamente, sin alterar otros controles.
- Setlist: clic consulta sin alterar HDMI; doble clic o Activar canción entra en Manual y presenta título. No confundir canción consultada con activa.
- Control de letras continuo, toda la canción, TC absoluto a izquierda, texto completo con ajuste de línea, flecha y resaltado activo. Clic en frase activa salida Manual aunque timeline bloqueado. Preview HDMI coincide con salida efectiva. Desplazamiento visual no cambia salida; retorno visual automático tras inactividad (5 s y rango 2–30 s propuestos).
- Atajos Live fuera de campos de edición: arriba/anterior, abajo y espacio/siguiente, Inicio/título, Fin/cierre, Cmd+R/retorno a LTC. Navegación manual limitada a canción activa; avanzar tras última frase muestra cierre, nunca activa otra canción.
- Reloj independiente de LTC y canción, controles agrupados en Reloj, Remain/Elapsed, ocultarlo no lo detiene.
- Aprobado: recuperación LTC automática solo en Auto; Manual permanece hasta Cmd+R. Pérdida breve: Freewheel; prolongada: Hold. Estados LOCKED/FREEWHEEL/HOLD/NO LTC; verificar política exacta y duración contra motor existente.

- HDMI: reconexión automática de pantalla externa seleccionada, sin reiniciar show ni detener LTC, reloj o triggers. Restaurar presentación actual; nunca trasladar salida automáticamente al monitor del operador. Indicador compacto y menú de selección/prueba. Identificación de monitor y reconexión física pendientes de validación.

## Triggers
- Ocho globales de show, texto o imagen, clips estilo Resolume con nombre, miniatura y estado activo. Un activo a la vez; clic activa, segundo clic desactiva, otro reemplaza. Manual o duración configurable; restaurar composición al retirar. Sin integraciones externas.
- Composiciones: pantalla completa, pie, encabezado, desplazar letras arriba/abajo/izquierda/derecha para contenido complementario; respetar zonas permanentes salvo reemplazo explícito a pantalla completa. Ajuste de desplazamiento y transición propuestos.
- Mantener al cambiar de canción: opción individual, desactivada por defecto. Al identificar nueva canción retirar triggers no persistentes; persistentes hasta desactivación o expiración.
- Controles fijos separados: Standby, Blank Lyrics Only, Full Black. Standby y Full Black desactivan trigger sin resurrección automática y ocultan letras/reloj; reloj y LTC internos continúan. Blank Lyrics Only conserva reloj, información y trigger, oculta letras. Prioridad exacta en conflictos con trigger pantalla completa pendiente.
- Configuración desde Edit; Live dispara sin editar. Gestos de edición/reordenación y menús contextuales propuestos, pendientes.

## Editor de pantalla
- Ventana flotante independiente accesible desde Edit y Live. Preview de edición separado de salida real; cambios visuales preparados conjuntamente y confirmados con Aplicar a salida o descartados, sin abandonar Live.
- Preview HDMI 16:9 independiente; perfil global o excepción por canción visible. Prueba de salida separada de salida real: Letras, Blank Lyrics Only, Standby, Full Black.
- Letras: fuente, tamaño, alineación, márgenes, espaciado, colores activo/secundario, opacidad, fondo, indicaciones, corte/fundido/desplazamiento.
- Composición: encabezado y pie como componentes independientes, altura y fondo/transparencia ajustables; reloj relocatable y texto adicional, letras adaptadas al espacio restante. Tres zonas y formato independiente propuestos.
- Reloj: color, tamaño, ubicación; imagen Standby configurable. Organización exacta de pestañas pendiente.
- Título de canción en HDMI al inicio (sustituye decisión anterior de no mostrar título). Dos modalidades: hasta primera frase (predeterminada) o duración fija. Letras siempre prioritarias; título anclado al inicio de identificación, no al offset interno. Configuración global/excepción por canción. No repetir título por recuperación de LTC dentro de canción ni salto a mitad; selección manual de frase lo retira. Reglas de casos límite propuestas para validar.
- Fin de letras independiente de fin de canción. Tres modalidades: mantener última frase, ocultar letras, línea horizontal de cierre. Sin TC de cierre, mantener última frase hasta fin de canción. Personalización de línea (longitud, grosor, color) propuesta; línea es estado de presentación, no frase ficticia.
- Entre canciones: ocultar letras y mantener reloj/información permanente; usar triggers para intervenciones. No Standby automático. Retirar línea de cierre al finalizar rango.

## Presentación de letras HDMI
- Aprobado: modos de dos frases (activa y siguiente), tres frases (anterior, activa y siguiente) y desplazamiento continuo con vacíos instrumentales. Una frase y vista ampliada son opciones adicionales propuestas. Separar cantidad visible, animación y política de vacíos para permitir combinaciones.
- Animaciones seleccionables: corte, fundido cruzado, desplazamiento vertical, cilindro giratorio 3D sobre eje horizontal, desplazamiento con fundido y con escala. Frase activa frontal y legible; perspectiva y opacidad progresivas en cilindro. Duración configurable; interrumpir/reorientar animación al saltar TC o navegar manualmente, sin acumular retraso ni cambiar el TC de activación.
- Vacío instrumental automático: retirar únicamente las letras con la transición seleccionada, mantener fondo y espacio de lectura vacío, introducir siguientes frases con la misma transición. Conservar reloj, encabezado, pie, indicaciones y triggers. No activar Standby, Full Black ni el estado manual Blank Lyrics Only. Umbral de intervalo, permanencia de última frase y anticipación configurables por perfil. La anticipación no cambia la activación temporal de la frase.
- Excepción por frase: permitir desactivar vacío automático y ajustar manualmente el momento de desaparición, porque la separación entre inicios de frases no equivale a duración cantada. No convertir filas vacías del editor en eventos.
- Valores iniciales propuestos, sujetos a prueba: tres frases, desplazamiento vertical 350 ms, activa blanca 100%, anterior 40%, siguiente 65%, umbral 8 s, permanencia 2 s, anticipación 0 s, fondo negro. No son valores calibrados.
- Validar frases largas y multilínea, intervalos cortos/largos, salto LTC, selección manual, recuperación y coincidencia de preview con HDMI. El vacío automático no debe invalidar el control manual ni las prioridades explícitas de salida.

## Perfiles y menús aprobados
- Crear, guardar, duplicar y reutilizar perfiles de pantalla personalizados sin duplicar canciones ni alterar TC. Perfil global, excepción por canción y formato local selectivo. Guardar composición, tipografía, colores, márgenes, transiciones, reloj, títulos, cantidad de frases y política de vacíos.
- Menús nativos Archivo, Edición, Canción, Show, Configuración y Ventana. Archivo: proyecto, importación HiWire y copia de seguridad según capacidades existentes. Edición: operaciones de texto. Canción: información, captura y offset TC, título/cierre. Show: activación, retorno LTC, reloj y controles fijos. Configuración: audio/SMPTE, pantalla externa, editor, perfiles, triggers, apariencia y atajos. Ventana: modos, visibilidad de paneles y restauración. Comandos no implementados no amplían automáticamente alcance.

## Focus y estilo
- Distribución estructural Edit/Live/Focus aprobada. Todos los módulos redimensionables mediante divisores arrastrables horizontales y verticales, con mínimos funcionales, contenido adaptable y paneles ocultables. Preview conserva 16:9. Redimensionar Live no altera HDMI. Persistencia automática e independiente de tamaños y visibilidad para Edit, Live y Focus, y tamaño/posición del Editor de pantalla. Restaurar distribución desde Ventana. NSSplitView o equivalente recomendado.
- Conservar Focus accesible desde Ventana, no en selector principal; plegar paneles para ampliar edición. Edit/Live como modos principales.
- Controles macOS nativos, contraste de escenario, TC monoespaciado, temas claro/oscuro, paneles compactos. Identidad Studio Precision aprobada: Edit combina Studio Native y Precision DAW; Live Stage Control y Precision DAW; Focus minimalista; editor de pantalla nativo. SF Pro para interfaz, SF Mono para TC; salida HDMI con fuente independiente. Temas claro, oscuro y automático; densidades compacta, estándar y cómoda. Superficies sólidas, translucidez moderada en menús/ventanas auxiliares. Paleta oscura: #17191E, #23262D, #2D313A, #414753, #E9EDF3; clara: #F1F2F5, #FFFFFF, #E5E8ED, #C5CBD4, #20242B (fondo, panel, control, divisor, texto). Timeline: letras #438EC6, indicaciones #9872C7, imágenes #C19B5C, marcadores #E9C46A, cabezal #F5D66F. Estados: verde #48B981, ámbar #E4B34E, rojo #D95D63, selección azul #438EC6; distinguir modo y señal también mediante texto/iconos. Verificar contraste real en ambos temas; ajustar si es necesario. Distribución de menús aprobada. NSTextView/AppKit integrado en SwiftUI recomendado.
- Sin forma de onda, audio interno, remoto iPad ni Show Timeline.

## Actualización aprobada — 28 de diciembre de 2026

### Correcciones B08 pendientes de implementación o validación
- Setlist: seleccionar una canción no debe reiniciar el desplazamiento. Conservar posición y ancla visible por identidad estable, también al actualizar selección/estado activo. No confundir consulta con activación ni forzar desplazamiento por LTC.
- Importación HiWire: admitir canciones sin letra, sin TC o sin ambos; conservar datos originales y permitir editar letras, asignar TC y sincronizar posteriormente. Mostrar indicadores independientes «Sin letra» y «Sin TC». No inventar tiempos ni eliminar versiones. Las canciones incompletas no deben participar en identificación automática hasta cumplir los requisitos del motor. Distinguir TC de inicio de sincronización de frases; validar importación repetida sin pérdida ni duplicación accidental.
- Studio Liquid Glass sustituye el tratamiento de superficies de Studio Precision, conservando estructura y semántica. Intensidad inicial 65%, configurable 0–100%, temas sistema/claro/oscuro. Reforzar cristal en Setlist y selección; menús y ventanas flotantes con fondo difuminado y suficiente opacidad para impedir lectura del contenido posterior. Compatibilidad macOS 13; HDMI sin efectos decorativos.
- Identidad: fotografía aportada por el propietario como icono y splash de inicio; no publicar la fotografía en el repositorio público sin autorización específica.
- Acceso rápido junto al reloj en Live para cambiar el mensaje existente del cantante, sin abrir el editor de pantalla ni modificar el estilo, reloj, LTC o letras. Confirmar envío o limpiar; respetar estados de salida.
- Corregir recorte de segunda fila de clips, duplicación del nombre en barra superior y distinguir timeline consultado de canción en escena.

### Roadmap futuro — repertorio del show en HDMI (no implementar en B08)
- Dos o tres botones para enviar al cantante el setlist en el orden editable por el operador y distinguir canciones ya cantadas durante ese show.
- Propuesta para revisión futura: repertorio completo, pendientes y cantadas; estado por sesión de show, orden independiente de biblioteca, corrección manual de estado. No marcar como cantada por mera consulta o salto LTC. Definir criterio de ejecución, reinicio de sesión, repeticiones, presentación y prioridad HDMI antes de implementar.
- Mantener fuera del alcance actual; candidato a actualización posterior a v1.0.

La auditoría de fb973a7 que sigue es histórica; no certifica los builds posteriores ni las correcciones de esta sección.

## Contraste con el build funcional

Revisión de solo lectura de `feature/b08-workspaces` en `fb973a7` ([PR #6](https://github.com/Andres0203/GordoLetras/pull/6)). La [ejecución de CI](https://github.com/Andres0203/GordoLetras/actions/runs/52157518449) pasó en macOS Apple Silicon e Intel, generó el DMG universal y superó la prueba de arranque. Los estados de la tabla describen el código de ese commit. La validación física conjunta de B06–B08, la legibilidad en concierto y la latencia real siguen **no verificables** desde esta revisión.

| Requisito | Estado en `fb973a7` | Evidencia y diferencia |
|---|---|---|
| Edit, Live y Focus | Parcialmente implementado | `WorkspaceView` ofrece los tres espacios en el selector. Focus puede ocultar la biblioteca. Falta mover Focus a Ventana. Edit conserva su ventana de biblioteca adicional. |
| Paneles y estilo | Parcialmente implementado | `LibraryView` y `OperatorView` usan divisores horizontales entre paneles. Falta la red completa de divisores, la persistencia de la distribución, Restaurar distribución y el sistema aprobado de temas, densidades y paleta. La legibilidad visual requiere prueba. |
| Setlist único, lupa y consulta | Parcialmente implementado | `LibraryView` muestra biblioteca y `SetlistEditor` gestiona listas aparte. `OperatorView` selecciona canciones desde disparadores que entran en Manual. Falta unificar la lista, filtrar mientras se escribe, controlar su visibilidad desde Ventana y separar consulta de activación. |
| Editor continuo y formatos | Parcialmente implementado | `SongEditor` usa campos por frase y formato de frase completa. Hay edición, simulación y deshacer/rehacer. Faltan selección continua, atributos por fragmento, herencia selectiva, captura por espacio y tratamiento aprobado de frases sin TC. |
| Song Timeline | Parcialmente implementado | `SongEditor` ofrece zoom, cabezal, arrastre y ajuste por frames. `CueEditor` gestiona indicaciones e imágenes mediante un diálogo. Falta tenerlas como pistas en el timeline y mostrar el timeline en Live. |
| Blank programado | Implementado | `SongEditor` incluye **+ Blank** y muestra los bloques de texto vacío. `Song.timeline()` usa esas marcas para delimitar el tramo visible. Se conserva. **Blank Lyrics Only** opera manualmente sobre la salida. |
| Marcadores | Aplazado | El modelo `Song` tiene líneas e indicaciones con imagen opcional. El build revisado carece de una entidad y una pista de marcadores. Sigue como candidato a v1.2. |
| Captura, compensación y límites | Parcialmente implementado | Hay simulación, TC de inicio, 25/30 fps y desplazamiento por frames de frases seleccionadas. Falta captura de TC por frase y offset conjunto de eventos. `SongRange` deriva el fin de un Blank final. Los límites de identificación y de cierre requieren separación. |
| Edición durante el show | Aprobado pendiente de implementación | `AppModel.updateLock` activa la protección con captura o salida. `LibraryModel` bloquea guardado y edición del borrador durante Live. Faltan Autorizar edición, preparación durante el show y Aplicar a salida como operación conjunta. |
| Control de letras y recuperación del seguimiento | Parcialmente implementado | `PhraseListView` muestra la canción activa completa, TC, texto, flecha y resaltado. Centra la activa al cambiar. Clic y flechas permiten control Manual y ⌘R reanuda cuando hay referencia. Faltan pausa visual al explorar y retorno por inactividad. Los atajos de frase son ←/→ en este build. |
| LTC y modos de control | Parcialmente implementado | `ShowController` separa Auto de Manual, conserva la selección manual y condiciona ⌘R a la disponibilidad de referencia. El código contempla Freewheel, Hold y espera. Quedan por revisar etiquetas, tiempos reales y comportamiento con señal física. |
| Reloj del show | Parcialmente implementado | `ShowClock` ofrece Remain/Elapsed independiente y `OperatorView` lo muestra en una sección desplegable. Tiene color, tamaño y esquina configurables. Falta ubicar el botón en la barra compacta y asociar el reloj con encabezado o pie. |
| Ocho clips globales | Aprobado pendiente de implementación | Los disparadores existentes eligen canciones de un setlist. Las indicaciones e imágenes temporizadas pertenecen a la canción. Faltan los ocho clips de texto/imagen, exclusividad, duración, persistencia entre canciones, siete composiciones y configuración desde Edit. |
| Controles fijos | Parcialmente implementado | Standby, Blank Lyrics Only y Full Black existen. Full Black y Standby ocultan el reloj sin detenerlo. Al quitar Full Black puede volver el modo de salida anterior. Falta la interacción con clips y la prueba de regreso explícito a Letras. |
| Editor de pantalla y perfiles | Parcialmente implementado | `DisplayEditorView` tiene preview independiente de prueba, tres pestañas y perfil global o excepción por canción. Se abre en una hoja y se bloquea durante Live. Faltan ventana flotante, edición y confirmación durante el show, y gestión de perfiles con nombre y duplicación. |
| Encabezado, pie y presentación HDMI | Parcialmente implementado | Hay frase activa y siguiente configurable, corte, fundido y empuje vertical, además de indicaciones. Faltan regiones configurables, título, cierre, frase anterior, resto de transiciones, ajustes de vacío instrumental y excepciones por frase. |
| Reconexión HDMI | Parcialmente implementado | `OutputSupervisor` oculta la salida al perder la pantalla seleccionada y pide restaurarla cuando vuelve. No elige otra automáticamente. La identidad del monitor y el resultado físico siguen pendientes. |
| Menús nativos | Parcialmente implementado | `AppMain` declara ventanas de operador y biblioteca. Existen atajos de operación. Falta la estructura de comandos aprobada y verificar que los atajos no interfieran con campos de edición. |

### Decisiones vigentes y propuestas

Las revisiones más recientes aprueban la herencia selectiva de formato, los menús nativos descritos arriba, el título de entrada en HDMI y el editor de pantalla flotante. Estas decisiones sustituyen las propuestas anteriores sobre herencia y estructura de menús, y la indicación anterior de omitir siempre el título en HDMI.

Siguen pendientes el evento de TC sin texto, los valores exactos del retorno visual, los parámetros de desplazamiento y transición de clips, sus gestos de edición y reordenación, la prioridad entre Blank Lyrics Only y un clip a pantalla completa, la división de encabezado/pie en zonas, la organización final de pestañas, los casos límite del título, la personalización de la línea de cierre, las vistas de una frase o ampliada y los valores iniciales de presentación. Cada uno es **propuesta pendiente de aprobación**. Se mantienen aplazados los marcadores y la simultaneidad de clips. Los bloques Blank programados ya existen.

### Criterios de aceptación para la prueba conjunta

1. **Intervención.** Con timeline bloqueado y LTC avanzando, pulsar una frase anterior o posterior. Comprobar que entra en Manual y coinciden fila, preview y HDMI, excepto cuando un control de salida o clip los oculta. Recorrer frases con los atajos aprobados. Con referencia válida, ⌘R devuelve el control al LTC.
2. **Seguimiento visual.** Desplazarse sin seleccionar frases. El seguimiento visual se suspende mientras se explora y se recupera tras la inactividad. HDMI y el modo Auto/Manual conservan su comportamiento. Probar también en Manual e interrumpir la espera con otro desplazamiento. Evaluar tiempos exactos una vez aprobados.
3. **Edición segura.** Con el show en curso, autorizar un ajuste en Live y preparar otro desde Edit. Verificar que HDMI conserva los valores anteriores hasta **Aplicar a salida**, que incorpora el lote conjuntamente. Al **Descartar**, se recuperan los valores anteriores. LTC, reloj, clips y control manual siguen operativos.
4. **Ocho clips.** Lanzar, sustituir, retirar y dejar expirar un clip. Verificar que solo hay uno activo y que vuelve la composición original. Probar las siete composiciones con texto e imagen y el cambio de canción con un clip persistente y otro no persistente.
5. **Controles fijos.** Con un clip activo, Blank Lyrics Only mantiene reloj, información y clip. Standby y Full Black lo desactivan. Al volver a Letras se recupera la frase según el modo vigente y el clip desactivado queda apagado. Verificar que reloj y LTC continúan durante ambos estados.
6. **Composición y apariencia.** Probar frases largas y multilínea, con y sin encabezado y pie, reloj en ambas regiones y los cuatro desplazamientos. Verificar reserva de espacio, ausencia de superposiciones y recortes, contraste en claro y oscuro y recuperación de la composición. Redimensionar y volver a abrir cada espacio para comprobar la persistencia.
7. **Pantalla y rangos.** Alternar perfil global y excepción, confirmar cambios desde la ventana flotante y comprobar que **Prueba de salida** afecta solo al preview. Probar inicio, título, primera frase, cierre, vacíos y salida al final del rango, incluidos saltos y recuperación de LTC. Desconectar y volver a conectar HDMI con el reloj en marcha y verificar que la salida vuelve solo a la pantalla elegida.
