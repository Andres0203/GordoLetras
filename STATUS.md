# Estado

- Entrega: B01–B02, rama `feature/b01-b02-ltc-hdmi`, [PR #1](https://github.com/Andres0203/GordoLetras/pull/1)
  (sin merge ni release).
- Sintético: pruebas de `GordoCore` en `Tests/`; resultado vigente en el CI del PR.
- macOS (`49000a3`): Intel compila y pasa 30 pruebas; DMG universal generado y arranque comprobado en
  Intel con la secuencia de frases esperada. Pruebas en Apple Silicon **no ejecutadas** desde la corrección:
  GitHub no asignó máquina arm64 (superadas en `d03a03c`). Vigente: checks del PR.
- DMG a usar: artefacto `GordoLetras-diagnostic-dmg` de la
  [ejecución 51247761943](https://github.com/Andres0203/GordoLetras/actions/runs/51247761943). No usar
  el de `d03a03c`.
- Físico: el propietario informa que el DMG «funciona»; sin detalle todavía, así que P1–P8
  (`docs/VALIDATION.md`) siguen **sin registrarse como superadas**.

## Límites conocidos
- Las horas erróneas de `CVDisplayLink` se han visto en la pantalla virtual del CI, al abrir la salida.
  Falta saber si ocurre en hardware real: revisar entradas `display` en el diagnóstico exportado.
- Sin probar con SoundGrid ni hardware de audio o HDMI real.
- DMG firmado ad hoc, sin notarizar.
- Frame rate seleccionado manualmente; 29,97 y drop-frame no soportados (29,97 NDF es casi
  indistinguible de 30 en la adquisición: revisar «FPS medidos»).
- La escritura de la biblioteca ocurre en el hilo principal; no medido su efecto con la salida activa.

## B03 — biblioteca y persistencia
Rama `feature/b03-library`, PR contra `feature/b01-b02-ltc-hdmi`. Alcance aprobado por el propietario.
Uso, formato y archivos: `docs/LIBRARY.md`.

- Hecho: crear, renombrar, borrar y activar canciones; pegado `HH:MM:SS:FF texto`; guardado atómico con
  respaldo y recuperación; exportar/importar; canción de prueba sintética (sustituye a las frases fijas).
- Sintético: 50 pruebas en Linux (Swift 6.0.3).
- macOS (`eff2662`): Intel compila y pasa las pruebas; DMG universal generado y arranque comprobado en
  Intel. Apple Silicon en cola por falta de máquinas. Vigente: checks del PR #2.
- Físico y manual de la interfaz (L1–L6): **no ejecutado**.

### Decisiones tomadas al implementar (revisables)
- Los TC de las frases son los del LTC (absolutos); el TC de inicio delimita la canción.
- Guardar la canción activa no cambia la salida hasta volver a activarla.
- No se puede borrar la canción activa.

## Datos para B04 (HiWire)
El propietario compartió una base de HiWire (no está en el repositorio). Observado en ese archivo:
- `.hwp` es SQLite (Core Data): tablas `ZSONG`, `ZARTIST`, `ZSETLIST`, `ZSETLISTSONG`.
- `ZTEXT` y `ZTIMELINE` son `bplist` de `NSKeyedArchiver`. La línea de tiempo es una cadena
  `línea,tipo,segundos;…`; la línea cuenta desde 0 (incluidas las vacías) y los segundos son TC absoluto,
  en ese archivo múltiplos de 1/30. El significado de `tipo` (0, 5, 9) está sin determinar.
- La mayoría de canciones no tienen tiempos por línea, solo una entrada inicial o ninguna.
- Segunda base (2026-12-26): 75 canciones, 44 con tiempos por línea, convertidas fuera del repositorio e
  importadas sin avisos con `SongLibrary` en Linux. Vistos además `tipo` = 1, algún tiempo fuera de la
  rejilla de 1/30 (redondeado) y `ZMARKERS` con índices de línea (sin usar). La biblioteca no tiene setlists.
- Se convirtió una canción a `.gordoletras` fuera del repositorio; validada con `SongArchive` y LTC
  sintético. Sin probar en Mac ni con Ableton.

## Siguiente acción
Revisión del PR de B03 por el propietario y prueba L1–L6 en un Mac.

Quedan aparcados:
- Resultado oficial de las pruebas físicas P1–P8.
- Pruebas en Apple Silicon posteriores a la corrección, si el CI del PR #1 no las muestra en verde.
- Decisión sobre el merge del PR #1 (no autorizado todavía).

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
