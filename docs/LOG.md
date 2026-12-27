# Log para diagnosticar la entrada (SoundGrid)

Botón «Exportar log… (⌘E)», en el cuadro «Diagnóstico» de la ventana de operador. Al salir de la app se
guarda además una copia en `~/Library/Application Support/GordoLetras/Logs/`. Si la app se cierra de
forma inesperada, lo no exportado se pierde.

| `kind` | Qué indica |
|---|---|
| `device` | un dispositivo de entrada aparece, desaparece o cambia de muestreo, buffer o canales |
| `network` | una interfaz `en…` cambia de enlace o velocidad, o suma errores o descartes |
| `gap` | el audio llegó con un salto de tiempo (máximo una línea por segundo) |
| `overrun`, `overload` | bloques perdidos en la app o sobrecarga de Core Audio |
| `signal` | la entrada se queda muda y cuándo vuelve |
| `sync` | cambios de estado del LTC |
| `song` | salto LTC confirmado entre dos canciones identificadas, sin títulos ni letras |
| `status` | resumen cada 10 s de captura |

La app solo ve lo que llega al Mac: no conoce el estado interno de la red SoundGrid ni de otros equipos.

## Audio de los fallos
Si la sincronización pasa más de 1,5 s en Hold **con señal en la entrada**, la app guarda el canal de LTC
(unos 5 s antes y 15 s después) en `~/Library/Application Support/GordoLetras/Captures/`:
`fallo-<fecha>.wav` y `fallo-<fecha>-bloques.csv` (cómo llegó cada bloque). Botón «Mostrar audio de
fallos…». Máximo 10 por sesión; no se borran solos. Un stop o un silencio no graban nada.

Solo se graba el canal elegido para el LTC.

El log contiene nombres de equipos y pantallas (no direcciones IP ni MAC, ni letras ni títulos). No lo
subas al repositorio.
