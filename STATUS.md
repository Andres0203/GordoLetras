# Estado

- Entrega: B01–B02, rama `feature/b01-b02-ltc-hdmi` (un PR; sin merge ni release).
- Sintético: pruebas de `GordoCore` en `Tests/`; resultado vigente en el CI del PR.
- macOS: compilación, pruebas y DMG mediante `.github/workflows/ci.yml`.
- Físico: **nada ejecutado todavía** (`docs/VALIDATION.md`, P1–P8).

## Límites conocidos
- Sin probar con SoundGrid ni hardware de audio o HDMI real.
- DMG firmado ad hoc, sin notarizar.
- Frame rate seleccionado manualmente; 29,97 y drop-frame no soportados (29,97 NDF es casi
  indistinguible de 30 en la adquisición: revisar «FPS medidos»).
- Las frases son sintéticas y fijas (900 frases, una cada 4 s desde el TC de origen).

## Siguiente acción
Ejecutar la validación física con el DMG de diagnóstico y corregir según resultados; después B03.
