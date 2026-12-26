# Prompts para Google Stitch (B08)

Derivados de la sección B08 de [ROADMAP.md](../../ROADMAP.md), que manda si algo difiere. Según su
procedimiento, se generan **después de validar B01–B02**. Ningún prompt se ha probado en Stitch.

## Cómo usarlos
1. Abre una sesión nueva en Stitch y elige el formato de escritorio o web.
2. Pega el prompt 01 completo. Cuando te convenza, pide la versión clara con el prompt de abajo.
3. Haz lo mismo con 02, 03 y 04, en la misma sesión para que mantengan el estilo. Cada uno ya incluye
   el bloque común.
4. Con las cuatro pantallas, usa 05 y 06.
5. Evalúa composición, legibilidad, ergonomía y seguridad operativa, y tráelas para aprobación.

El código que genere Stitch no se usa: las maquetas son referencia para SwiftUI y AppKit.

## Versión clara (después de cada pantalla)
```text
Genera la versión en apariencia clara de esta misma pantalla. Conserva la composición, los textos y los colores semánticos; ajusta los tonos para mantener contraste alto. La vista previa HDMI sigue con fondo negro.
```

## 01 — Edit
```text
Diseña una pantalla de alta fidelidad de una aplicación de escritorio para macOS (1440×900), no una web ni una app móvil.

Producto: GordoLetras, teleprompter profesional de letras para conciertos, sincronizado por timecode SMPTE. La usa un operador durante el show; el cantante ve las letras en una pantalla HDMI aparte.

Lenguaje visual propio, sin copiar ninguna aplicación:
- integración con macOS, elegante y consistente (como un editor de audio nativo);
- precisión temporal, edición gráfica y buen aprovechamiento del espacio (como una estación de audio digital);
- claridad operativa, controles directos y fiabilidad en directo (como un software de control de espectáculos).

Estilo: tipografía SF Pro; SF Mono para todos los valores de tiempo; iconos SF Symbols; transparencias moderadas; timeline con superficies sólidas; bordes discretos; alta densidad de información sin saturar; controles compactos; contraste alto; estados inequívocos, distinguidos también con texto o icono y no solo por color.

Colores semánticos: letras #438EC6, indicaciones #9872C7, imágenes #C19B5C, marcadores #E9C46A, playhead #F5D66F.

No incluyas: audio interno, forma de onda, control remoto, iPad, timeline de todo el show ni varias salidas HDMI.

Textos de la interfaz en español. Usa solo contenido inventado. Canciones: «Abre el telón», «Noche de fiesta», «Camino a casa», «El último brindis». Frases: «Ya prendieron las luces», «Esta noche cantamos», «Hasta que salga el sol», «Levanten las manos».

Apariencia: oscura, pensada para un escenario sin luz.

PANTALLA: espacio de trabajo «Edit», para preparar una canción. Selector de espacios Edit / Live / Focus arriba, con Edit activo.
- Barra superior: transporte (reproducir, pausa, ir al inicio) y timecode SMPTE grande (00:20:12:08, 30 fps).
- Izquierda: biblioteca y setlist.
- Centro: inspector de la selección y vista previa de la salida HDMI.
- Derecha: panel «Lyrics Control» con la frase activa y las próximas.
- Abajo, a lo ancho: Song Timeline horizontal con pistas Letras, Indicaciones, Imágenes y Marcadores; bloques de frases arrastrables; bloques «Blank»; playhead; control de zoom; un bloque seleccionado con tiradores de ajuste.
- Debajo del timeline: Lyrics Editor en forma de lista (TC y texto), con barra de formato: negrita, cursiva, tamaño, todo mayúsculas y color de texto.
- Panel de disparadores, compacto.
Todos los paneles se pueden redimensionar, plegar y ocultar.
```

## 02 — Live
```text
Diseña una pantalla de alta fidelidad de una aplicación de escritorio para macOS (1440×900), no una web ni una app móvil.

Producto: GordoLetras, teleprompter profesional de letras para conciertos, sincronizado por timecode SMPTE. La usa un operador durante el show; el cantante ve las letras en una pantalla HDMI aparte.

Lenguaje visual propio, sin copiar ninguna aplicación:
- integración con macOS, elegante y consistente (como un editor de audio nativo);
- precisión temporal, edición gráfica y buen aprovechamiento del espacio (como una estación de audio digital);
- claridad operativa, controles directos y fiabilidad en directo (como un software de control de espectáculos).

Estilo: tipografía SF Pro; SF Mono para todos los valores de tiempo; iconos SF Symbols; transparencias moderadas; timeline con superficies sólidas; bordes discretos; alta densidad de información sin saturar; controles compactos; contraste alto; estados inequívocos, distinguidos también con texto o icono y no solo por color.

Colores semánticos: letras #438EC6, indicaciones #9872C7, imágenes #C19B5C, marcadores #E9C46A, playhead #F5D66F.

No incluyas: audio interno, forma de onda, control remoto, iPad, timeline de todo el show ni varias salidas HDMI.

Textos de la interfaz en español. Usa solo contenido inventado. Canciones: «Abre el telón», «Noche de fiesta», «Camino a casa», «El último brindis». Frases: «Ya prendieron las luces», «Esta noche cantamos», «Hasta que salga el sol», «Levanten las manos».

Apariencia: oscura, pensada para un escenario sin luz.

PANTALLA: espacio de trabajo «Live», para operar durante el concierto. La prioridad es la seguridad: NO puede haber ningún control que permita cambiar textos, tiempos ni configuración.
- Arriba: estado de sincronización muy visible (Locked), timecode grande, modo Auto/Manual y estado de la conexión HDMI.
- Izquierda: setlist, con la canción activa y la siguiente claramente distintas. Cambiar de canción exige una acción explícita.
- Centro: vista previa grande de la salida HDMI y, debajo, diagnóstico (nivel de entrada, fps, pérdidas de señal).
- Derecha: «Lyrics Control» con la frase activa destacada y las próximas.
- Sin botones de anterior y siguiente: las frases se cambian con las teclas de flecha o haciendo clic en una frase del Lyrics Control. Muestra esa ayuda de forma discreta.
- Control grande: Resincronizar.
- La vista previa incluye el reloj de la pantalla externa en una esquina.
- Control compacto «Reloj del show»: modo «Remain» o «Elapsed», campo para escribir a mano el tiempo restante, iniciar y detener.
- Panel de disparadores en dos grupos: «Globales» y «Del setlist».
- Standby (con imagen personalizada) y Full Black, separados del resto para no pulsarlos por error.
```

## 03 — Focus
```text
Diseña una pantalla de alta fidelidad de una aplicación de escritorio para macOS (1440×900), no una web ni una app móvil.

Producto: GordoLetras, teleprompter profesional de letras para conciertos, sincronizado por timecode SMPTE. La usa un operador durante el show; el cantante ve las letras en una pantalla HDMI aparte.

Lenguaje visual propio, sin copiar ninguna aplicación:
- integración con macOS, elegante y consistente (como un editor de audio nativo);
- precisión temporal, edición gráfica y buen aprovechamiento del espacio (como una estación de audio digital);
- claridad operativa, controles directos y fiabilidad en directo (como un software de control de espectáculos).

Estilo: tipografía SF Pro; SF Mono para todos los valores de tiempo; iconos SF Symbols; transparencias moderadas; timeline con superficies sólidas; bordes discretos; alta densidad de información sin saturar; controles compactos; contraste alto; estados inequívocos, distinguidos también con texto o icono y no solo por color.

Colores semánticos: letras #438EC6, indicaciones #9872C7, imágenes #C19B5C, marcadores #E9C46A, playhead #F5D66F.

No incluyas: audio interno, forma de onda, control remoto, iPad, timeline de todo el show ni varias salidas HDMI.

Textos de la interfaz en español. Usa solo contenido inventado. Canciones: «Abre el telón», «Noche de fiesta», «Camino a casa», «El último brindis». Frases: «Ya prendieron las luces», «Esta noche cantamos», «Hasta que salga el sol», «Levanten las manos».

Apariencia: oscura, pensada para un escenario sin luz.

PANTALLA: espacio de trabajo «Focus», una variante de Edit (no de Live) para ajustar tiempos con precisión.
- El Song Timeline ocupa la mayor parte de la pantalla, con las pistas Letras, Indicaciones, Imágenes y Marcadores, regla de tiempo por frames y playhead.
- Debajo: Lyrics Editor, con barra de formato (negrita, cursiva, tamaño, todo mayúsculas y color).
- Inspector contextual estrecho: inicio, fin y duración del bloque en SF Mono, con ajuste de ±1 frame.
- Paneles secundarios plegados en barras finas.
- Muestra una selección múltiple de tres bloques, controles de zoom y navegación, y el botón «Insertar Blank».
```

## 04 — Display Editor
```text
Diseña una pantalla de alta fidelidad de una aplicación de escritorio para macOS (1440×900), no una web ni una app móvil.

Producto: GordoLetras, teleprompter profesional de letras para conciertos, sincronizado por timecode SMPTE. La usa un operador durante el show; el cantante ve las letras en una pantalla HDMI aparte.

Lenguaje visual propio, sin copiar ninguna aplicación:
- integración con macOS, elegante y consistente (como un editor de audio nativo);
- precisión temporal, edición gráfica y buen aprovechamiento del espacio (como una estación de audio digital);
- claridad operativa, controles directos y fiabilidad en directo (como un software de control de espectáculos).

Estilo: tipografía SF Pro; SF Mono para todos los valores de tiempo; iconos SF Symbols; transparencias moderadas; timeline con superficies sólidas; bordes discretos; alta densidad de información sin saturar; controles compactos; contraste alto; estados inequívocos, distinguidos también con texto o icono y no solo por color.

Colores semánticos: letras #438EC6, indicaciones #9872C7, imágenes #C19B5C, marcadores #E9C46A, playhead #F5D66F.

No incluyas: audio interno, forma de onda, control remoto, iPad, timeline de todo el show ni varias salidas HDMI.

Textos de la interfaz en español. Usa solo contenido inventado. Canciones: «Abre el telón», «Noche de fiesta», «Camino a casa», «El último brindis». Frases: «Ya prendieron las luces», «Esta noche cantamos», «Hasta que salga el sol», «Levanten las manos».

Apariencia: oscura, pensada para un escenario sin luz.

PANTALLA: «Display Editor», editor visual de lo que verá el cantante.
- Centro: vista previa independiente 16:9 de la salida HDMI, sobre fondo negro. Las letras tienen prioridad absoluta y NUNCA aparece el nombre de la canción.
- Panel de ajustes a la derecha, agrupado: tipografía, tamaño, alineación, márgenes, espaciado y número de líneas visibles; color de la frase activa; color y opacidad de las secundarias; fondo; desplazamiento «Fluido» o «Por líneas»; transición «Corte» o «Fundido»; indicaciones inferiores visibles u ocultas (al ocultarlas, las letras ocupan ese espacio); imagen de Standby.
- Grupo «Reloj del show» (tiempo del show completo, no de la canción): modo «Remain» (cuenta atrás desde un tiempo escrito a mano) o «Elapsed» (corre hacia delante), nunca calculado a partir de las canciones; iniciar, detener, visible u oculto, color, sentido «Progresivo» o «Regresivo», posición y tamaño. La vista previa lo muestra en una esquina sin restar prioridad a las letras.
- Selector «Configuración global» / «Excepción para esta canción», marcando qué valores cambian en la excepción.
- Botones de prueba: «Blank Lyrics Only» (quita solo las letras) y «Full Black».
```

## 05 — Estados
```text
Usando el mismo diseño de la pantalla Live, crea una lámina con nueve variantes pequeñas y rotuladas: sin señal LTC (Waiting); pérdida temporal de sincronización; Freewheel y Hold; operación manual; HDMI desconectado; Standby; Full Black; biblioteca vacía; canción sin timeline.
En cada una debe entenderse de un vistazo qué ocurre y qué puede hacer el operador. Full Black y Standby no deben confundirse.
```

## 06 — Componentes
```text
Crea una lámina de componentes reutilizables con el estilo de las pantallas anteriores, con sus estados normal, activo, deshabilitado y de alerta: botones y controles de transporte, indicadores de sincronización, selector de dispositivo, campo SMPTE, panel redimensionable, inspector contextual, lista de canciones, bloques de timeline, disparadores, menú contextual, vista previa HDMI y controles de edición temporal, barra de formato de texto y reloj de la pantalla externa.
```
