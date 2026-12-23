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
`STATUS.md`, `ROADMAP.md`, `docs/ARCHITECTURE.md`, `docs/VALIDATION.md`.
