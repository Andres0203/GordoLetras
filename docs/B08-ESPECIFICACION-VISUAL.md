# Especificación visual B08

Estado: diseño visual principal aprobado, 2026-12-27; detalles pendientes y contraste con build indicados al final. No certifica implementación ni autoriza merge. Las propuestas pendientes no son requisitos cerrados. Ejemplos ficticios exclusivamente.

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
- Distribución estructural Edit/Live/Focus aprobada. Todos los módulos redimensionables mediante divisores arrastrables horizontales y verticales, con mínimos funcionales, contenido adaptable y paneles ocultables. Preview conserva 16:9. Redimensionar Live no altera HDMI. Persistencia automática e independiente de tamaños y visibilidad para Edit, Live y Focus, y tamaño/posición del Editor de pantalla. Restaurar distribución desde Ventana. NSSplitView o equivalente recomendado; implementación actual no verificada.
- Conservar Focus accesible desde Ventana, no en selector principal; plegar paneles para ampliar edición. Edit/Live como modos principales.
- Controles macOS nativos, contraste de escenario, TC monoespaciado, temas claro/oscuro, paneles compactos. Identidad Studio Precision aprobada: Edit combina Studio Native y Precision DAW; Live Stage Control y Precision DAW; Focus minimalista; editor de pantalla nativo. SF Pro para interfaz, SF Mono para TC; salida HDMI con fuente independiente. Temas claro, oscuro y automático; densidades compacta, estándar y cómoda. Superficies sólidas, translucidez moderada en menús/ventanas auxiliares. Paleta oscura: #17191E, #23262D, #2D313A, #414753, #E9EDF3; clara: #F1F2F5, #FFFFFF, #E5E8ED, #C5CBD4, #20242B (fondo, panel, control, divisor, texto). Timeline: letras #438EC6, indicaciones #9872C7, imágenes #C19B5C, marcadores #E9C46A, cabezal #F5D66F. Estados: verde #48B981, ámbar #E4B34E, rojo #D95D63, selección azul #438EC6; distinguir modo y señal también mediante texto/iconos. Verificar contraste real en ambos temas; ajustar si es necesario. Distribución de menús aprobada. NSTextView/AppKit integrado en SwiftUI recomendado, no verificado.
- Sin forma de onda, audio interno, remoto iPad ni Show Timeline.

## Validación y pendientes
- Verificar build B08 real y clasificar implementado/parcial/pendiente/diferido/no verificado antes de implementar. No se ha auditado código en este avance.
- Validar selección y formato entre frases, herencia, filas vacías, captura offline/externa, offsets sin alterar identificación, límites temporales, títulos y cierres, triggers persistentes, navegación manual y coherencia HDMI, cambios preparados durante Live, pérdida/recuperación LTC y atajos sin interferencia con edición.
- Revisar acabado claro/oscuro, funcionamiento de menús, persistencia de distribuciones y conflictos de prioridad; verificar política de recuperación LTC aprobada y cerrar demás propuestas explícitas. Las funcionalidades nuevas respecto al build deben identificarse y planificarse, no asumirse implementadas.

## Evolución aprobada B08.2 · Studio Liquid Glass

Studio Liquid Glass conserva la distribución y el comportamiento de Studio Precision. La interfaz
del operador usa superficies ahumadas, profundidad de grafito y azul petróleo en oscuro, y mineral
y azul glaciar en claro. Las barras y ventanas auxiliares usan un material por superficie. El editor
de letras y las pistas mantienen fondos estables. Los colores semánticos identifican los estados
y las pistas. El preview y la composición HDMI conservan su presentación independiente.

**Configuración → Apariencia** reúne tema Sistema, Claro y Oscuro, intensidad persistente de 0 a 100
y restauración de valores predeterminados. Los presets son Studio (0 %), Sutil (35 %), Glass (65 %)
e Intenso (100 %). El valor inicial es Glass. Los controles flotantes usan Liquid Glass nativo
en macOS 26 con SDK compatible. Ventura, Sonoma y Sequoia usan materiales SwiftUI. Reducir
transparencia aplica superficies sólidas y Reducir movimiento desactiva las animaciones decorativas.

El splash conserva la fotografía oficial y muestra el nombre y la versión durante un segundo.
La acción Eliminar canción en Edit pide confirmación y se protege durante el show. El historial
del borrador incluye texto, formato, tiempos e indicaciones. El menú contextual permite borrar
la indicación o la imagen de su pista y conservar el otro contenido de un bloque compartido.

### B08.3 · Materiales por componente y mensaje rápido

El Setlist aplica un solo material translúcido a su contenedor y una cápsula a la fila seleccionada.
La flecha verde «En escena» indica la canción activa. Live identifica el timeline en consulta y
mantiene visibles las dos filas de disparadores. El timeline conserva un fondo estable.

Las ventanas flotantes añaden difusión detrás de la ventana y un velo de alto contraste. Los
popover usan material esmerilado. Los menús del sistema conservan la presentación nativa de macOS.
La intensidad regula la contribución del material y la superficie de lectura por componente.

El botón de mensaje junto al reloj sustituye temporalmente el texto del mensaje HDMI durante
la sesión. Respeta el formato configurado y funciona con el reloj oculto. Standby, Full Black y
un trigger a pantalla completa tienen prioridad. Blank Lyrics Only conserva el mensaje.

### B08.4 · Setlist e importación incompleta

Se aplican las correcciones de Setlist e importación aprobadas en la revisión documental
`563779f`. La identidad de la lista se mantiene al cambiar de canción y durante
actualizaciones de escena. Las marcas «Sin letra», «Sin TC» y «TC parcial» se muestran por separado
del TC de inicio. HiWire conserva el registro original de cada versión, incluidas las marcas sin
frase asignable. El orden editable del repertorio del show y el seguimiento de canciones
interpretadas quedan aplazados.
