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
| `status` | resumen cada 10 s de captura |

La app solo ve lo que llega al Mac: no conoce el estado interno de la red SoundGrid ni de otros equipos.

El log contiene nombres de equipos y pantallas (no direcciones IP ni MAC, ni letras ni títulos). No lo
subas al repositorio.
