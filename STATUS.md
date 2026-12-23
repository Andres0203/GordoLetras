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
- Las frases son sintéticas y fijas (900 frases, una cada 4 s desde el TC de origen).

## Siguiente acción
B03 en la rama `feature/b03-library`, creada sobre la de B01–B02, en otra conversación.

Quedan aparcados, sin bloquear B03:
- Resultado oficial de las pruebas físicas P1–P8.
- Pruebas en Apple Silicon posteriores a la corrección, si el CI del PR #1 no las muestra en verde.
- Decisión sobre el merge del PR #1 (no autorizado todavía).

## B03 — alcance propuesto (pendiente de confirmar por el propietario)
- Objetivo: canciones guardadas en el Mac en lugar de las frases sintéticas.
- Incluye: crear, renombrar, borrar y activar canciones; título, TC de inicio, frame rate y frases con
  tiempos; entrada pegando texto (`HH:MM:SS:FF texto`); guardado atómico con respaldo; exportar e
  importar en formato propio; pruebas.
- Excluye: importador HiWire (B04), Song Timeline y editor definitivo (B05), identificación (B06).
- Aceptación: persiste al reiniciar; un archivo dañado no impide abrir y se recupera el respaldo;
  cambiar de canción exige acción explícita; sin letras reales en el repositorio.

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
