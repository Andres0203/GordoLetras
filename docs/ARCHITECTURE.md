# Arquitectura (B01–B06)

```
Core Audio HAL ── IOProc en C ──► ring SPSC ──► cola de decodificación ──► ShowController
                  (CRTAudio)      (CRTAudio)    (GordoAudio.Capture)       (GordoCore)
                                                                               │
                        CVDisplayLink de la pantalla de destino ◄──────────────┘
                        └─► capas Core Animation (ventana AppKit)    SwiftUI (operador)
```

| Módulo | Contenido | Plataforma |
|---|---|---|
| `CRTAudio` | Ring sin bloqueos e IOProc | C; IOProc solo macOS |
| `ThirdParty/libltc` | libltc 1.3.2 como biblioteca dinámica | portable |
| `GordoCore` | Decodificación, máquina de estados, canciones y biblioteca, frases, simulación, operador, diagnóstico, supervisores | portable |
| `GordoAudio` | Enumeración, propiedades, listeners y captura HAL | macOS |
| `GordoLetras` | Ventanas de operador y biblioteca (SwiftUI) y salida HDMI (AppKit + Core Animation) | macOS |

## Tiempo real
El callback solo copia el canal elegido y la marca de tiempo al ring: sin memoria dinámica, bloqueos,
runtime de Swift ni interfaz. Si el ring se llena, descarta el bloque y lo cuenta.

## Modelo temporal
- Cada frame se fecha con el reloj de host de su última muestra, menos la latencia declarada del
  dispositivo y del stream y el ajuste manual de entrada.
- La salida se evalúa en el instante de presentación previsto por `CVDisplayLink` más la
  compensación de salida (retardo del proyector o pantalla).
- La hora prevista por `CVDisplayLink` solo se acepta entre −50 y +100 ms de la actual; si no, se usa
  la última antelación válida y se registra en el diagnóstico.
- El motor no lee ningún reloj: el tiempo se le pasa como parámetro y por eso es comprobable.

## Estados
| Estado | Entrada | Posición |
|---|---|---|
| Waiting | arranque o reinicio | ninguna |
| Locked | 3 frames consecutivos coherentes (±10 % de cadencia) | sigue al LTC |
| Freewheel | más de 1,5 frames + 1 buffer sin frame válido | continúa a velocidad 1 |
| Hold | más del freewheel (200 ms) desde el último frame, o dispositivo perdido | congelada |

- Si tras el último frame válido **sigue llegando señal** (al menos −50 dBFS y no más de 12 dB por debajo
  del LTC que había) pero no se puede decodificar, sigue en Freewheel hasta 12 s (ajustable; 0 lo desactiva).
  Con silencio, Hold como siempre. Mientras aguanta, un salto de menos de 1 s exige medio segundo de frames coherentes, porque el driver puede
  repetir audio de hace una fracción de segundo. Contrapartida: una fuente que falle emitiendo ruido fuerte avanzará las
  letras esos segundos.
- En Freewheel basta un frame que coincida con la predicción. Desde Hold, o ante un salto, se exigen 3.
- Se rechazan frames drop-frame, invertidos o fuera de rango.
- Con buffers grandes la ventana efectiva nunca es menor que el retardo normal de entrega.

## Manual, simulación y negro
Elegir canción, usar las flechas o hacer clic en una frase pasa a Manual. El LTC se sigue decodificando y
los cambios de posición o señal conservan la elección. Solo «Resincronizar» (⌘R) vuelve a Auto.
Se rechaza en Waiting y Hold cuando la fuente es LTC. Con referencia válida, Auto evalúa el TC en ese
instante y puede quedar sin canción si está fuera de rango o hay solapamiento. Full Black es
independiente. La simulación usa el reloj interno y la canción elegida, cuya línea de tiempo puede
recorrer tras ⌘R con la fuente Simulación.

## Identificación y presentación (B06)
- El repertorio de canciones guardadas se prepara al cargar o modificar la biblioteca. Cada canción
  utiliza la `PhraseTimeline` relativa al inicio. El rango absoluto de Auto comprende desde el inicio
  inclusivo hasta el último Blank exclusivo. Los extremos se comparan como frames SMPTE a la tasa
  de recepción configurada. Un rango puede cruzar medianoche. Con rangos incompletos solo se habilita Manual.
- `ShowController` consulta ese repertorio con la posición de `SyncEngine` en el instante de render.
  Una coincidencia carga su timeline, varias muestran los candidatos y cero dejan la salida en blanco.
  La búsqueda usa el TC absoluto y no depende del orden de biblioteca. Una confirmación de salto de
  SyncEngine entre dos canciones inequívocas incrementa el contador de saltos entre canciones.
- El resultado de coincidencia es independiente de Waiting, Locked, Freewheel y Hold. Freewheel
  consulta el TC previsto, Hold el TC congelado. Al recuperar la señal se usa el TC readquirido.
  La selección manual conserva su versión, incluido el estilo de frase y el índice, hasta intervención del operador.
- El snapshot del operador entrega canción, frases y render juntos. HDMI evalúa el mismo controlador en
  su instante de presentación. La revisión de contenido redibuja el cambio entre canciones aunque
  coincida el índice, y evita que un clic tardío afecte a la canción que acaba de entrar.
- El fps de recepción gobierna el decodificador. Una elección manual incluso de otra tasa no reinicia
  la captura. La edición y la escritura en disco se gestionan en el hilo principal. Durante captura
  solicitada o salida abierta (incluida reconexión), Live bloquea las mutaciones de la biblioteca.

## Importador HiWire
`HiWireProject` copia el `.hwp` a una carpeta temporal y lo lee con el SQLite del sistema. Los textos son
`NSKeyedArchiver`; se leen con un lector propio de `bplist00` (`BinaryPlist`), que no instancia clases
indicadas por el archivo. Las pruebas usan un proyecto sintético (`scripts/make-hiwire-fixture.py`).

## Desconexiones
- Audio: se detiene la captura, el estado pasa a Hold y se conserva la selección; nunca se sustituye
  por otro dispositivo. Al volver, se reinicia y readquiere. Cambios de frecuencia o buffer reinician.
- HDMI: la ventana se oculta (no migra a otra pantalla) y se reabre cuando vuelve la misma pantalla.

## libltc y licencia
LGPL-3.0-or-later, enlazada dinámicamente e incluida con sus textos en el bundle. Las muestras se
normalizan antes de decodificar porque libltc trabaja internamente con 8 bits.
El repositorio no declara todavía licencia para el código propio (decisión pendiente del propietario).

## Edición local B05
SongEditor trabaja con SongLine en el borrador de LibraryModel. El historial guarda estados del
borrador y el reloj usa systemUptime. El desplazamiento respecto al inicio se calcula en frames
módulo un día y se valida dentro de medio día. El archivo conserva el TC absoluto. Al activar,
Song.timeline aplica las mayúsculas y propaga LineStyle por Phrase y RenderState. OutputView aplica
fuente, escala y color en el hilo principal. No cambia el reloj de presentación ni la captura.
