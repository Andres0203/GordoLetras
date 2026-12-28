# Espacios de trabajo y salida (B08)

- **Edit** reúne Setlist, editor continuo, timeline y configuración de disparadores.
- **Live** reúne Setlist, conexiones LTC/HDMI, salida efectiva, Control de letras, timeline y ocho
  clips globales. Consulta una canción con un clic y actívala con doble clic o «Activar canción».
- **Focus** está en **Ventana** y abre el editor con paneles plegados sin tocar el transporte.

Ventana permite ocultar los paneles y restaurar la distribución. Los divisores nativos conservan sus
posiciones por espacio. Configuración permite elegir apariencia clara, oscura o automática y densidad.

## Edición durante el show

En Edit, el borrador queda separado de la salida hasta **Aplicar a salida**. En Live, **Autorizar edición**
habilita el arrastre y el ajuste por frames en el timeline de la canción activa. **Descartar** restaura
los tiempos guardados. Un cambio de canción invalida la autorización de la anterior. El control manual
sigue disponible con un clic, con flechas o espacio, y **⌘R** devuelve el control al LTC.

La lista de letras puede explorarse a mano. Tras una pausa vuelve a seguir la frase actual.
El intervalo de 5 s es un valor de prueba pendiente de confirmación.

## Editor de pantalla

La ventana independiente permite preparar un perfil global o una excepción para una canción,
copiar el borrador como perfil con nombre y reutilizarlo. **Aplicar a salida** publica el borrador.
**Descartar** recupera el perfil guardado. Los controles de prueba actúan sobre un preview independiente.

El preview de Live y HDMI usan el mismo compositor. El perfil configura tipografía, escala,
márgenes, alineación, colores, opacidad secundaria y transiciones, además de encabezado, pie, título,
cierre de letras y vacíos instrumentales. El formato explícito de un fragmento prevalece sobre el perfil
para sus atributos. Las transiciones son visuales y dejan al LTC determinar la frase.

En **Composición**, elige un estilo y pulsa **Probar siguiente frase**. Cada pestaña tiene su propio
espacio desplazable debajo del preview y de la prueba de salida.

- **Desplazamiento vertical** hace subir una frase mientras entra la siguiente por debajo, como
  créditos de cine. El recorrido es lineal y su duración se ajusta entre 600 y 2400 ms (1200 ms
  de partida). Un salto o un nuevo cue que interrumpe el recorrido muestra la frase vigente de inmediato.
- **Fundido cruzado** cambia la opacidad en el sitio. **Desplazamiento con fundido** entra de lado
  con fundido. **Desplazamiento con escala** amplía la frase entrante al subir.
- **Cilindro 3D** gira las frases con perspectiva. **Corte** actúa al instante.
- **Desplazamiento continuo · SMPTE** sustituye al antiguo modo de frases fijas. La siguiente frase
  asciende según la fracción transcurrida entre los inicios SMPTE y llega a su posición al activarse.
  En Manual la frase queda quieta hasta volver a LTC. El resaltado de la frase activa se configura
  por separado en Letras y puede usarse con cualquier estilo.

## Clips y reloj

Configura los ocho clips globales de texto o imagen desde Edit y dispáralos desde Live. Un clic activa
el clip, un segundo clic lo retira y otro clip lo sustituye. Un clip temporizado se retira al vencer.
Standby y Full Black retiran el clip. Blank Lyrics Only mantiene el clip, el reloj y las indicaciones.

En Live, **Reloj** da acceso a Elapsed y Remain. Cambiar las horas, los minutos o los segundos en
Remain actualiza inmediatamente el restante y conserva el estado de marcha o pausa. El mensaje del
reloj ocupa el lado opuesto de la misma franja. El reloj sigue contando
al cambiar de canción o perder LTC. El perfil de reloj controla visibilidad, posición, tamaño y color.
Standby y Full Black lo ocultan mientras siguen activos.

## Validación física pendiente

Verificar la reconexión HDMI a la pantalla elegida, latencia de transiciones y cambios bajo carga con
SoundGrid, tamaños de paneles, legibilidad con textos largos, navegación por teclado y coincidencia
entre monitor externo y preview. Consultar [validación](VALIDATION.md).

## B08.2

La ayuda de uso está en [AYUDA.md](AYUDA.md) y se incluye en la app. Desde Live se puede editar cada
disparador (•••) y asignarle una tecla. **Reloj en salida** muestra u oculta el reloj con un clic.
