# Validación

Tres niveles de evidencia que no se sustituyen entre sí:

| Nivel | Qué demuestra | Dónde |
|---|---|---|
| Sintético | Lógica y decodificación con señales LTC generadas por el encoder de libltc | `swift test` (CI) |
| Compilación macOS | Compila en arm64 e Intel; la app empaquetada arranca | CI |
| Físico | Latencia, error visual, estabilidad y desconexiones reales | **Pendiente** |

El «error de software» que muestra la app es la diferencia entre el inicio de la frase y el instante de
presentación *previsto*. **No** incluye el retardo real de la pantalla.

## Biblioteca (B03)
La lógica (formato de pegado, persistencia, respaldo, importación, activación) es portable y se prueba
de forma sintética. Las ventanas solo se compilan en CI: **nadie las ha usado todavía**. Pendiente en un
Mac:

| # | Prueba | Criterio |
|---|---|---|
| L1 | Crear, pegar, guardar, renombrar y borrar canciones sintéticas | sin errores; cambios visibles |
| L2 | Cerrar y reabrir la app | mismas canciones y misma canción activa |
| L3 | Dañar un `.json` a mano y abrir | abre, avisa y recupera el respaldo |
| L4 | Con la salida abierta, intentar editar, guardar e importar | operaciones bloqueadas |
| L5 | Exportar e importar en otro Mac | mismo contenido |
| L6 | Elegir en Manual una canción de otro frame rate durante captura | mantiene Locked a la tasa configurada |

## Observaciones de campo (no sustituyen al protocolo)
| Equipo | Resultado |
|---|---|
| MacBook Air M3, macOS 26.0.1, SoundGrid 64 canales | unos 16 min, LTC de Ableton, sin sobrecargas ni frames perdidos |
| MacBook Pro, macOS 27.3, SoundGrid 48 canales | sobrecargas de Core Audio con audio empalmado unos 10 s; con `45e59ff` sin Hold |

## Protocolo físico pendiente

| # | Prueba | Criterio |
|---|---|---|
| P1 | SoundGrid Driver como entrada: aparece, canal correcto, nivel, Hz y buffer coherentes | Locked estable |
| P2 | Adquisición y recuperación a 25 y 30 fps (grabar vídeo de fuente LTC y pantalla; cortar y restaurar 20 veces) | ≤ 250 ms |
| P3 | Error visual: activar TC en salida, filmar a ≥120 fps junto a la referencia LTC, ajustar compensación de salida y medir ≥100 cambios | p95 ≤ 1 frame |
| P4 | Cuatro horas continuas; exportar diagnóstico al final | sin caídas, saltos ni overruns inesperados |
| P5 | Desconectar/reconectar SoundGrid 5 veces | Hold, sin cierre, readquisición |
| P6 | Desconectar/reconectar HDMI 5 veces | ventana oculta y restaurada en la misma pantalla |
| P7 | Mac Intel y Apple Silicon; macOS 13 | P1–P3 en ambos |
| P8 | Buffers de 64 a 2048 muestras | Locked estable |

Para P2–P3, guarda la canción sintética al frame rate que midas y usa Auto con el mismo ajuste de fps.

Anota para cada prueba: commit, modelo de Mac, macOS, dispositivo, buffer, pantalla y CSV exportado.
Los CSV pueden contener nombres de equipos: no los subas al repositorio público.

## B06 en equipo real (pendiente)
- Cargar canciones de prueba en orden de biblioteca distinto del SMPTE. Saltar hacia delante y atrás
  con LTC y verificar canción, frase, preview y salida HDMI.
- Reproducir un TC válido fuera de los rangos y otro en una zona superpuesta. Verificar Locked en ambos,
  salida Auto en negro y candidatos solo en el segundo. Elegir un candidato en Manual.
- Usar clic y flechas, saltar de canción, cortar y recuperar LTC. Verificar que Manual conserva la
  frase, que ⌘R se rechaza en Hold y que vuelve a la coincidencia actual cuando se recupera la señal.
- Abrir la biblioteca durante captura y con la salida abierta. Verificar bloqueo de edición, importación,
  guardado y borrado. Elegir una canción guardada sin timeline y comprobar que no aparece texto residual.

### B07 — Controles de salida (pendiente)
- Cargar una imagen de Standby antes de Live, reiniciar la aplicación y comprobar que sigue disponible.
- Con HDMI abierto, conmutar Standby y Blank Lyrics Only mientras avanza el LTC. Comprobar el preview,
  la salida y el regreso a la frase actual.
- Activar Full Black desde Standby y comprobar que desaparece la imagen. Al quitar Full Black, debe volver.
- Durante Live, comprobar que se pueden accionar los controles y que el selector de imagen queda bloqueado.

### Sesión física B06–B08

Las comprobaciones físicas de B06, B07 y B08 se ejecutarán juntas al finalizar B08.
Para B07, comprobar también una transición entre dos indicaciones con imágenes distintas,
la persistencia al exportar e importar una canción y la prioridad de texto durante la salida.
Comprobar también que el orden del setlist persiste al reiniciar, que un disparador selecciona
la canción en Manual y que ⌘R devuelve el control al LTC.

### B08 — Primera comprobación (pendiente)
- Cambiar entre Edit, Live y Focus con un borrador abierto. Verificar que se conserva y que los atajos
  de operación actúan en Live.
- Cambiar escala, márgenes, fondo y visibilidad de indicaciones en el Editor de pantalla.
  Comparar el preview de Live con HDMI y verificar la persistencia tras reiniciar.
- Comprobar que Full Black se mantiene negro con un fondo personalizado y que el editor de pantalla
  queda bloqueado durante la captura o la salida.
- Preparar Remain con un tiempo corto y comprobar inicio, pausa, reanudación y detención al llegar a cero.
  Probar Elapsed al cambiar de canción y con LTC desconectado. Comprobar visibilidad, posición y color en HDMI.
- Cambiar con LTC entre una canción con perfil propio y otra con perfil global. Comparar el preview y HDMI
  con las transiciones de corte, fundido y desplazamiento fluido. Verificar Full Black durante cada transición.

### B08. Validación física conjunta de B06–B08

- Importar canciones sintéticas o material local de ensayo. Comprobar formato parcial, captura a
  25/30 fps y compensación sin cambiar el rango de identificación.
- En plena captura, explorar la lista, saltar a una frase con un clic, usar Inicio y Fin y volver a
  LTC con ⌘R. Autorizar cambios de tiempos y alternar Aplicar y Descartar vigilando HDMI y el reloj.
- Probar clips manuales, temporizados y persistentes entre canciones. Verificar las siete composiciones
  con reloj e información fija, y las prioridades de Letras, Standby, Blank Lyrics Only y Full Black.
- Validar títulos, cierres, anticipación, vacíos y todas las transiciones con frases largas y saltos
  LTC. Cambiar de perfil y verificar el preview frente a la salida. Desconectar y reconectar HDMI.
- Verificar búsqueda, atajos sin conflicto con campos de texto, restauración de la distribución,
  perfiles y apariencia clara/oscura. Medir fluidez durante un ensayo largo con SoundGrid.
