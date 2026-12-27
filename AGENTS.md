# GordoLetras — instrucciones para agentes

Teleprompter profesional para macOS sincronizado por SMPTE LTC. Prioridad: fiabilidad en concierto.

## ADF
- Versión adoptada: `Andres0203/AI-Development-Framework` @ `1150535e20006b2a5fdc360fc9f2a2709f20d4d0`
  (candidata, autorizada por el propietario). Entrada: `ENTRYPOINT.md` en esa revisión. Solo lectura.
- Fases 01 y 02 aprobadas; fase 03 (construcción por bloques) autorizada. No repetir aprobaciones.

## Reglas del proyecto
- Swift, SwiftUI, AppKit; macOS 13 mínimo; Intel y Apple Silicon.
- El callback de audio no asigna memoria, no bloquea y no toca la interfaz.
- El motor temporal (`GordoCore`) no depende de la interfaz ni de Core Audio.
- Repositorio público: nada de letras reales, archivos HWP, datos privados ni credenciales.
- No declarar superadas pruebas no ejecutadas; separar sintético, compilación y físico.
- Sin merge ni release sin autorización explícita.

## Registro del trabajo
Mientras se trabaja, mantener al día los `.md`: `STATUS.md` (situación y bitácora), `ROADMAP.md`
(estado por bloque) y `docs/` cuando cambie el comportamiento. Actualizar junto al cambio que lo motiva
(petición del propietario).

## Comandos
- `swift build`, `swift test` (el núcleo también compila y se prueba en Linux).
- `scripts/build-dmg.sh` (macOS): app universal y DMG en `dist/`.

## Dónde mirar
`STATUS.md` (empezar aquí), `ROADMAP.md`, `docs/ARCHITECTURE.md`, `docs/LIBRARY.md`, `docs/LOG.md`,
`docs/VALIDATION.md`, `docs/design/STITCH_PROMPTS.md`.

## Relevo (para Codex u otro agente)

### Dónde está el trabajo
- `main` solo tiene el commit inicial. **Todo el código está en `feature/b03-library`**: trabaja sobre ella
  o sobre una rama creada desde ella.
- [PR #1](https://github.com/Andres0203/GordoLetras/pull/1): `feature/b01-b02-ltc-hdmi` → `main` (B01–B02).
- [PR #2](https://github.com/Andres0203/GordoLetras/pull/2): `feature/b03-library` → la rama del PR #1
  (B03, B04, robustez y lista de frases). Se integra después del #1. Ninguno tiene autorización de merge.

### Preferencias del propietario
- Responder en español, breve y sin tecnicismos innecesarios. Decide él los cambios de alcance y de diseño.
- Prueba en Mac real instalando el DMG; suele pedirlo comprimido en `.zip`.
- Equipo de show: MacBook Air M3. El MacBook Pro es de pruebas y uso personal.

### Preparar el entorno (Linux)
- Swift 6.0.3 y `libsqlite3-dev`. `swift test` cubre `GordoCore`; `Sources/GordoLetras` y `GordoAudio`
  **solo compilan en macOS**: en Linux como mucho `swiftc -frontend -parse`. La verdad la da el CI.
- El CI (`.github/workflows/ci.yml`) prueba en Apple Silicon e Intel y publica el DMG como artefacto
  `GordoLetras-diagnostic-dmg`. Las máquinas arm64 de GitHub a veces no se asignan y el trabajo se cancela.
- La prueba de arranque (`--smoke-test`) usa la pantalla virtual del CI, que da tiempos raros.

### Cuidados
- El repositorio es **público**. Las bases `.hwp`, los `.gordoletras`, los registros CSV y las grabaciones
  WAV del propietario contienen letras o datos de sus equipos: analizar fuera del repositorio. Para
  pruebas, datos sintéticos (`scripts/make-hiwire-fixture.py`, sin extensión `.hwp`).
- `Song`/`SongArchive` guardan texto plano; el formato de texto pedido (B05) exige versionar el formato.

