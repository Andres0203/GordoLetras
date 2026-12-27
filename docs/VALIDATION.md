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
| L4 | Con la salida abierta, editar, guardar e importar | la salida no cambia hasta «Activar» |
| L5 | Exportar e importar en otro Mac | mismo contenido |
| L6 | Activar una canción de otro frame rate capturando | readquiere sin reiniciar la app |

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

Para P2–P3, activa antes la canción de prueba sintética del frame rate que midas.

Anota para cada prueba: commit, modelo de Mac, macOS, dispositivo, buffer, pantalla y CSV exportado.
Los CSV pueden contener nombres de equipos: no los subas al repositorio público.
