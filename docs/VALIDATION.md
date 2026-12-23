# Validación

Tres niveles de evidencia que no se sustituyen entre sí:

| Nivel | Qué demuestra | Dónde |
|---|---|---|
| Sintético | Lógica y decodificación con señales LTC generadas por el encoder de libltc | `swift test` (CI) |
| Compilación macOS | Compila en arm64 e Intel; la app empaquetada arranca | CI |
| Físico | Latencia, error visual, estabilidad y desconexiones reales | **Pendiente** |

El «error de software» que muestra la app es la diferencia entre el inicio de la frase y el instante de
presentación *previsto*. **No** incluye el retardo real de la pantalla.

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

Anota para cada prueba: commit, modelo de Mac, macOS, dispositivo, buffer, pantalla y CSV exportado.
Los CSV pueden contener nombres de equipos: no los subas al repositorio público.
