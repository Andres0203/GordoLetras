# Arquitectura (B01–B04)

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
Anterior/siguiente y el clic en una frase pasan a Manual y tienen prioridad sobre el LTC. Solo «Resincronizar» vuelve a Auto,
y se rechaza en Waiting u Hold. Full Black es independiente del modo. La simulación usa un reloj
interno, sin audio.

## Canciones
`Song` (TC absolutos) se convierte al activarla en una `PhraseTimeline` relativa a su TC de inicio.
`ShowController.activate` cambia canción, origen y frame rate en un solo paso y sube
`contentRevision`, para que la salida se redibuje aunque el número de frase no cambie. El show guarda la
versión activada; la biblioteca puede cambiar sin tocar la salida. La escritura en disco ocurre en el
hilo principal, nunca en el de audio. Formato y archivos: [LIBRARY.md](LIBRARY.md).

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
