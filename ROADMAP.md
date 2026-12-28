# Roadmap aprobado

| Bloque | Contenido | Estado |
|---|---|---|
| B01 | Motor LTC y Core Audio | Implementado; validación física pendiente |
| B02 | HDMI y sincronización física | Implementado; validación física pendiente |
| B03 | Biblioteca y persistencia | Implementado; prueba en Mac pendiente |
| B04 | Importador HiWire | Implementado; prueba en Mac pendiente |
| B05 | Song Timeline y Lyrics Editor | PR #3 abierto. Validación física pendiente |
| B06 | Identificación automática y Lyrics Control | Implementado en `feature/b06-song-identification`. Validación física pendiente |
| B07 | Cues, imágenes, Blank, Triggers y Standby | Implementado. Validación física pendiente al cerrar B08 |
| B08 | Workspace y Display Editor | Implementación funcional en PR #6. Studio Liquid Glass, refinamiento B08.3, mensaje rápido y correcciones B08.4 de Setlist e importación en [especificación B08](docs/B08-ESPECIFICACION-VISUAL.md). Validación física conjunta y aprobación gráfica pendientes; [maquetas pendientes](#b08--identidad-gráfica-y-maquetas-de-diseño) |
| B09 | Estabilidad y recuperación | Pendiente |
| B10 | DMG y validación en concierto | Pendiente |

Audio interno, forma de onda, relojes configurables, control remoto iPad y diseño visual definitivo
quedan fuera de B01–B02.

## B08 — Identidad gráfica y maquetas de diseño

La identidad conceptual está aprobada. Las maquetas de alta fidelidad y su refinamiento definitivo están
pendientes. Los detalles gráficos menores no deben bloquear el desarrollo funcional de B03–B07.

### 1. Identidad gráfica aprobada

La fotografía oficial se usa en el icono de macOS, el volumen del DMG y el splash de inicio.
Studio Precision sigue siendo la identidad visual de Edit, Live y Focus.

Nombre provisional: GordoLetras. Posible nombre futuro: Versa.

Combinar tres lenguajes visuales:

- Native Studio — Logic Pro: integración visual con macOS, elegancia y consistencia.
- Precision DAW — Ableton Live: precisión temporal, edición gráfica, organización y aprovechamiento del
  espacio.
- Show Control — QLab: claridad operativa, controles directos y fiabilidad durante conciertos.

No copiar literalmente ninguna de estas aplicaciones.

Características aprobadas:

- Apariencia clara y oscura.
- Paleta de colores personalizable.
- Tres workspaces: Edit, Live y Focus.
- Paneles redimensionables, plegables y ocultables.
- Inspector central.
- Lyrics Control en el panel derecho.
- Song Timeline horizontal estilo DAW.
- Lyrics Editor debajo del timeline, exclusivamente en los workspaces de edición.

### 2. Dirección visual para las maquetas

Utilizar como punto de partida:

- SF Pro para interfaz y SF Mono para valores temporales.
- Iconografía SF Symbols.
- Transparencias moderadas.
- Superficies sólidas en el timeline.
- Bordes discretos y separación visual precisa.
- Alta densidad informativa sin saturación.
- Animaciones funcionales y discretas.
- Contraste elevado para escenarios oscuros.
- Controles compactos y estados operativos inequívocos.

Estas características son recomendaciones de diseño que deberán concretarse durante la evaluación de las
maquetas.

### 3. Paleta semántica inicial

| Elemento | Color orientativo |
|---|---|
| Letras | `#438EC6` |
| Indicaciones | `#9872C7` |
| Imágenes | `#C19B5C` |
| Marcadores | `#E9C46A` |
| Playhead | `#F5D66F` |

Todos los colores serán personalizables. Esta paleta no constituye una identidad cromática definitiva.

### 4. Maquetas para Google Stitch

Prompts listos para usar: [docs/design/STITCH_PROMPTS.md](docs/design/STITCH_PROMPTS.md).

Generar cuatro pantallas de alta fidelidad, cada una en apariencia clara y oscura.

#### Maqueta 01 — Edit

- Barra superior de transporte y SMPTE.
- Biblioteca y setlist a la izquierda.
- Inspector y previsualización HDMI en el centro.
- Lyrics Control a la derecha.
- Song Timeline horizontal.
- Pistas de letras, indicaciones, imágenes y marcadores.
- Bloques de frases arrastrables.
- Bloques Blank.
- Playhead, zoom, selección y ajuste temporal.
- Lyrics Editor debajo del timeline.
- Panel de disparadores.

#### Maqueta 02 — Live

- Setlist a la izquierda.
- Inspector central de diagnóstico y previsualización HDMI.
- Lyrics Control a la derecha.
- Frase activa y frases próximas.
- Controles anterior y siguiente.
- Operación automática y manual.
- Resincronización explícita.
- Panel de disparadores globales y por setlist.
- Standby con imagen personalizada.
- Full Black.
- Estado de conexión HDMI.
- Estados Waiting, Locked, Freewheel, Hold y Manual.

No incluir controles que permitan modificar accidentalmente textos, tiempos o configuraciones durante el
concierto.

#### Maqueta 03 — Focus

- Máxima superficie disponible para Song Timeline.
- Lyrics Editor debajo del timeline.
- Inspector contextual.
- Paneles secundarios plegables.
- Edición precisa de bloques y posiciones temporales.
- Selección múltiple.
- Zoom y navegación temporal.
- Edición por frames.
- Inserción de bloques Blank.

Focus es una variante del workspace de edición, no de Live.

#### Maqueta 04 — Display Editor

Editor visual de la salida HDMI con previsualización independiente. Incluir:

- Tipografía.
- Tamaño de letras.
- Alineación.
- Márgenes.
- Espaciado.
- Número de líneas visibles.
- Color de frase activa.
- Color y opacidad de frases secundarias.
- Fondo.
- Desplazamiento fluido o por líneas.
- Configuración global y excepciones por canción.
- Indicaciones inferiores ocultables.
- Imagen Standby.
- Transiciones por corte o fundido.
- Blank Lyrics Only y Full Black.

Las letras tienen prioridad absoluta. Los elementos ocultos deben liberar espacio. No mostrar el nombre de
la canción en la salida del cantante.

### 5. Componentes reutilizables

Diseñar un sistema visual coherente para:

- Botones y controles de transporte.
- Indicadores de sincronización.
- Selectores de dispositivo.
- Campos SMPTE.
- Paneles redimensionables.
- Inspector contextual.
- Listas de canciones.
- Bloques del timeline.
- Disparadores.
- Menús contextuales.
- Previsualización HDMI.
- Controles de edición temporal.

### 6. Estados adicionales

Representar visualmente:

- Ausencia de señal LTC.
- Pérdida temporal de sincronización.
- Freewheel y Hold.
- Operación manual.
- HDMI desconectado.
- Standby.
- Full Black.
- Biblioteca vacía.
- Canción sin timeline.

### 7. Restricciones del MVP

Conservar la revisión 02.1 aprobada.

No incorporar en las maquetas del MVP:

- Audio interno.
- Forma de onda.
- Control remoto iPad.
- Show Timeline.
- Múltiples salidas HDMI.

Estas funcionalidades permanecen aplazadas. El reloj configurable deja de estarlo (ver §9). El diseño Remote iPad se retomará cuando corresponda.

### 8. Procedimiento de diseño

1. Validar el núcleo técnico B01–B02.
2. Abrir una nueva sesión de Google Stitch.
3. Utilizar esta sección como brief de diseño.
4. Generar las cuatro maquetas en claro y oscuro.
5. Evaluar composición, legibilidad, ergonomía y seguridad operativa.
6. Refinar los componentes reutilizables.
7. Presentar las maquetas al propietario para aprobación visual definitiva.
8. Implementar la identidad gráfica en B08, conservando la arquitectura nativa macOS.

No utilizar código web generado por Stitch como sustituto de SwiftUI y AppKit. Las maquetas constituyen
referencias visuales para la implementación nativa.

### 9. Ajustes del propietario (2026-12-23)

Prevalecen sobre los puntos anteriores.

1. **Editor de texto:** el Lyrics Editor ofrece el formato básico de un editor de texto: negrita, cursiva,
   tamaño, todo mayúsculas y color. Bloque propuesto: B05; exige ampliar el formato de canción de B03,
   que hoy guarda texto plano.
2. **Reloj en la pantalla externa:** configurable en color y en sentido, progresivo o regresivo. Deja de
   estar aplazado. Bloque propuesto: B08 (Display Editor). Cuenta el **show completo**, no cada canción. Dos modos: *Remain*
   descuenta un tiempo que el operador escribe a mano; *Elapsed* simplemente corre hacia delante. Ninguno se
   calcula a partir de las canciones cargadas. Propuesta por confirmar: el operador lo inicia y lo detiene.
   Sin definir: posición y tamaño.
3. **Cambio de frase:** sin botones «Anterior» y «Siguiente». Se usan las teclas de flecha y el clic sobre
   la frase. Hecho en la interfaz técnica: lista de frases, un clic o ← →.
